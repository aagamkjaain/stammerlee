"""Kokoro ONNX text-to-speech helper for Dial Scene."""

from __future__ import annotations

import io
from pathlib import Path
from typing import Optional

import soundfile as sf

try:
    from kokoro_onnx import Kokoro
except ImportError:
    Kokoro = None  # type: ignore[assignment,misc]

_CHECKPOINTS_DIR = Path(__file__).resolve().parent / "checkpoints"
_MODEL_PATH = _CHECKPOINTS_DIR / "kokoro-v1.0.onnx"
_VOICES_PATH = _CHECKPOINTS_DIR / "voices-v1.0.bin"

_kokoro_instance: Optional["Kokoro"] = None


def _get_kokoro() -> "Kokoro":
    global _kokoro_instance
    if Kokoro is None:
        raise RuntimeError("kokoro-onnx is not installed. Run: pip install kokoro-onnx soundfile")
    if not _MODEL_PATH.exists() or not _VOICES_PATH.exists():
        raise FileNotFoundError(
            f"Kokoro checkpoints missing in {_CHECKPOINTS_DIR} "
            "(expected kokoro-v1.0.onnx and voices-v1.0.bin)."
        )
    if _kokoro_instance is None:
        _kokoro_instance = Kokoro(str(_MODEL_PATH), str(_VOICES_PATH))
    return _kokoro_instance


def synthesize_wav_bytes(
    text: str,
    voice: str = "af_heart",
    speed: float = 1.0,
    lang: str = "en-us",
) -> bytes:
    """Synthesize speech with Kokoro ONNX and return WAV bytes."""
    clean_text = (text or "").strip()
    if not clean_text:
        raise ValueError("Text must not be empty.")
    kokoro = _get_kokoro()
    samples, sample_rate = kokoro.create(clean_text, voice=voice, speed=speed, lang=lang)
    buf = io.BytesIO()
    sf.write(buf, samples, sample_rate, format="WAV")
    return buf.getvalue()
