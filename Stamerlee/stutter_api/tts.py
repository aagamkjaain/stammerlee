"""Text-to-Speech synthesis for Dial Scene using Kokoro-82M ONNX."""

from __future__ import annotations

from functools import lru_cache
import io
import os
from pathlib import Path
import shutil
import urllib.request

from kokoro_onnx import Kokoro
import soundfile as sf

DEFAULT_KOKORO_MODEL_PATH = os.getenv("KOKORO_MODEL_PATH", "checkpoints/kokoro-v1.0.onnx")
DEFAULT_KOKORO_VOICES_PATH = os.getenv("KOKORO_VOICES_PATH", "checkpoints/voices-v1.0.bin")

KOKORO_MODEL_URL = os.getenv(
    "KOKORO_MODEL_URL",
    "https://huggingface.co/speaches-ai/Kokoro-82M-v1.0-ONNX-int8/resolve/main/model.onnx",
)
KOKORO_VOICES_URL = os.getenv(
    "KOKORO_VOICES_URL",
    "https://huggingface.co/speaches-ai/Kokoro-82M-v1.0-ONNX-int8/resolve/main/voices.bin",
)


def _ensure_file(path_str: str, url: str) -> Path:
    target = Path(path_str)
    if target.exists() and target.stat().st_size > 0:
        return target
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target.with_suffix(target.suffix + ".tmp")
    with urllib.request.urlopen(url, timeout=300) as resp, open(tmp_path, "wb") as out:
        shutil.copyfileobj(resp, out)
    tmp_path.replace(target)
    return target


@lru_cache(maxsize=1)
def load_tts_resources() -> Kokoro:
    model_path = _ensure_file(DEFAULT_KOKORO_MODEL_PATH, KOKORO_MODEL_URL)
    voices_path = _ensure_file(DEFAULT_KOKORO_VOICES_PATH, KOKORO_VOICES_URL)
    return Kokoro(str(model_path), str(voices_path))


def synthesize_wav_bytes(text: str, voice: str = "af_heart", speed: float = 1.0) -> bytes:
    cleaned = text.strip()
    if not cleaned:
        raise ValueError("Text must not be empty.")
    kokoro = load_tts_resources()
    samples, sample_rate = kokoro.create(cleaned, voice=voice, speed=speed, lang="en-us")
    buf = io.BytesIO()
    sf.write(buf, samples, sample_rate, format="WAV", subtype="PCM_16")
    return buf.getvalue()
