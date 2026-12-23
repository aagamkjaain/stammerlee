"""FastAPI REST API for iOS and mobile clients to analyze audio for stuttering.

Exposes endpoints for:
- ``GET /health``: Liveness check and active model path reporting.
- ``POST /analyze``: End-to-end stutter detection, ASR transcription, and word alignment.
- ``POST /align-prolonged``: Character-level CTC forced alignment for prolonged-speech scoring.
- ``POST /tts``: Neural text-to-speech synthesis via Kokoro ONNX.
"""

from __future__ import annotations

from contextlib import asynccontextmanager
import os
from pathlib import Path
import shutil
import tempfile
from typing import Any
import urllib.request

from fastapi import FastAPI, File, Form, HTTPException, Response, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
import uvicorn

from aligner import align_prolonged_speech, load_aligner_resources
from detect import load_pipeline_resources, run_detection_pipeline
from src.config import load_config
from tts import ensure_kokoro_checkpoints, synthesize_wav_bytes

DEFAULT_MODEL_PATH = os.getenv("STUTTER_MODEL_PATH", "checkpoints/best.pt")
DEFAULT_MODEL_URL = os.getenv(
    "STUTTER_MODEL_URL",
    "https://huggingface.co/aagamkjaain/stamerlee-stutter-detector/resolve/main/best.pt",
)
DEFAULT_CONFIG_PATH = os.getenv("STUTTER_CONFIG_PATH", "config.yaml")
ALLOWED_EXTENSIONS = {".wav", ".mp3", ".m4a", ".ogg", ".opus", ".aac", ".flac"}


def ensure_model_checkpoint(model_path: str = DEFAULT_MODEL_PATH) -> None:
    """Download best.pt from Hugging Face if it isn't present locally.

    Streams to a temporary ``.pt.tmp`` file first and atomically renames it on
    completion so a partial/interrupted download never leaves a corrupt checkpoint.
    """
    target = Path(model_path)
    # Skip download when a non-empty checkpoint already exists on disk.
    if target.exists() and target.stat().st_size > 0:
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target.with_suffix(".pt.tmp")
    with urllib.request.urlopen(DEFAULT_MODEL_URL, timeout=300) as resp, open(tmp_path, "wb") as out:
        shutil.copyfileobj(resp, out)
    tmp_path.replace(target)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    """Preload classifier, thresholds, and ASR backend once at startup.

    Set ``STUTTER_SKIP_PRELOAD=1`` (e.g. during unit tests or lightweight CLI imports)
    to defer checkpoint downloads and model initialization.
    """
    if os.getenv("STUTTER_SKIP_PRELOAD", "0") != "1":
        ensure_model_checkpoint(DEFAULT_MODEL_PATH)
        ensure_kokoro_checkpoints()
        load_pipeline_resources(DEFAULT_MODEL_PATH, DEFAULT_CONFIG_PATH)
        load_aligner_resources()
    yield


app = FastAPI(
    title="Speech Stutter Detection API",
    version="1.0.0",
    description="Upload voice recordings (.m4a, .wav, .mp3, .ogg, .opus) to detect stutter timestamps, types, and affected words.",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict[str, str]:
    """Health check endpoint."""
    return {"status": "ok", "model_path": DEFAULT_MODEL_PATH}


@app.post("/analyze")
async def analyze_audio(file: UploadFile = File(...)) -> dict[str, Any]:
    """Analyze an uploaded audio sample and return stutter timestamps, types, and words.

    Validates the file extension and non-empty payload, writes the upload to a
    temporary file preserving its extension (so ffmpeg can infer the container format),
    runs the detection pipeline, and always cleans up the temporary file.
    """
    # Strip any directory components from the client-supplied filename.
    filename = Path(file.filename or "recording.m4a").name
    suffix = Path(filename).suffix.lower() or ".m4a"
    if suffix not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=400,
            detail=f"Unsupported audio format '{suffix}'. Supported: {sorted(ALLOWED_EXTENSIONS)}",
        )

    payload_bytes = await file.read()
    if not payload_bytes:
        raise HTTPException(status_code=400, detail="Uploaded audio file is empty.")

    tmp_path: Path | None = None
    try:
        # Persist upload to disk because ffmpeg and soundfile decode from a file path.
        with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
            tmp.write(payload_bytes)
            tmp_path = Path(tmp.name)

        cfg = load_config(DEFAULT_CONFIG_PATH)
        resources = load_pipeline_resources(DEFAULT_MODEL_PATH, DEFAULT_CONFIG_PATH)
        result, _, _ = run_detection_pipeline(
            audio_path=tmp_path,
            model_path=DEFAULT_MODEL_PATH,
            cfg=cfg,
            resources=resources,
        )
        # Restore the original upload filename instead of the temporary file name.
        result["file"] = filename
        return result
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Audio analysis failed: {exc}") from exc
    finally:
        if tmp_path is not None and tmp_path.exists():
            tmp_path.unlink(missing_ok=True)


@app.post("/align-prolonged")
async def align_prolonged(
    file: UploadFile = File(...),
    target_text: str = Form(...),
) -> dict[str, Any]:
    """Force-align uploaded audio against target_text and measure vowel prolongation.

    Returns per-word onset durations, prolongation flags, and coaching feedback.
    """
    filename = Path(file.filename or "recording.m4a").name
    suffix = Path(filename).suffix.lower() or ".m4a"
    if suffix not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=400,
            detail=f"Unsupported audio format '{suffix}'. Supported: {sorted(ALLOWED_EXTENSIONS)}",
        )

    payload_bytes = await file.read()
    if not payload_bytes:
        raise HTTPException(status_code=400, detail="Uploaded audio file is empty.")

    tmp_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
            tmp.write(payload_bytes)
            tmp_path = Path(tmp.name)

        return align_prolonged_speech(tmp_path, target_text)
    except ValueError as exc:
        # Surface validation errors (e.g. empty/non-alphabetic target_text or too-short audio) as 400.
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Forced alignment failed: {exc}") from exc
    finally:
        if tmp_path is not None and tmp_path.exists():
            tmp_path.unlink(missing_ok=True)


class TTSRequest(BaseModel):
    """Request payload for the Kokoro text-to-speech endpoint."""

    text: str
    voice: str = "af_heart"
    speed: float = 1.0


@app.post("/tts")
async def text_to_speech(req: TTSRequest) -> Response:
    """Synthesize natural speech audio (WAV) using Kokoro ONNX."""
    try:
        wav_bytes = synthesize_wav_bytes(text=req.text, voice=req.voice, speed=req.speed)
        return Response(content=wav_bytes, media_type="audio/wav")
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"TTS failed: {exc}") from exc


if __name__ == "__main__":
    uvicorn.run(
        "api:app",
        host=os.getenv("HOST", "0.0.0.0"),
        port=int(os.getenv("PORT", "8000")),
    )
