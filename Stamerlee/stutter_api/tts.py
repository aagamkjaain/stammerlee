"""Kokoro ONNX text-to-speech helper for Dial Scene.

Lazily downloads the Kokoro v1.0 ONNX model and voice pack on first use, caches
the runtime instance in memory, and synthesizes speech directly to in-memory WAV bytes.
"""

from __future__ import annotations

import io
import shutil
import urllib.request
from pathlib import Path
from typing import TYPE_CHECKING, Optional

import soundfile as sf

if TYPE_CHECKING:
    from kokoro_onnx import Kokoro

try:
    from kokoro_onnx import Kokoro as _KokoroRuntime
except ImportError:
    _KokoroRuntime = None  # type: ignore[assignment,misc]

_CHECKPOINTS_DIR = Path(__file__).resolve().parent / "checkpoints"
_MODEL_PATH = _CHECKPOINTS_DIR / "kokoro-v1.0.onnx"
_VOICES_PATH = _CHECKPOINTS_DIR / "voices-v1.0.bin"
_KOKORO_MODEL_URL = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx"
_KOKORO_VOICES_URL = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin"

_kokoro_instance: Optional["Kokoro"] = None


def _download_if_missing(target: Path, url: str) -> None:
    """Download ``url`` to ``target`` atomically if ``target`` is absent or empty."""
    if target.exists() and target.stat().st_size > 0:
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    # Write to a .tmp file first so an interrupted download never corrupts the cache.
    tmp_path = target.with_suffix(target.suffix + ".tmp")
    with urllib.request.urlopen(url, timeout=300) as resp, open(tmp_path, "wb") as out:
        shutil.copyfileobj(resp, out)
    tmp_path.replace(target)


def ensure_kokoro_checkpoints() -> None:
    """Download Kokoro ONNX model and voice pack if missing locally."""
    _download_if_missing(_MODEL_PATH, _KOKORO_MODEL_URL)
    _download_if_missing(_VOICES_PATH, _KOKORO_VOICES_URL)


def _get_kokoro() -> "Kokoro":
    """Return the singleton Kokoro ONNX runtime, downloading checkpoints if needed."""
    global _kokoro_instance
    if _KokoroRuntime is None:
        raise RuntimeError("kokoro-onnx is not installed. Run: pip install kokoro-onnx soundfile")
    ensure_kokoro_checkpoints()
    if _kokoro_instance is None:
        _kokoro_instance = _KokoroRuntime(str(_MODEL_PATH), str(_VOICES_PATH))
    return _kokoro_instance


def synthesize_wav_bytes(
    text: str,
    voice: str = "af_heart",
    speed: float = 1.0,
    lang: str = "en-us",
) -> bytes:
    """Synthesize speech with Kokoro ONNX and return WAV bytes.

    Args:
        text: Non-empty input text to synthesize.
        voice: Kokoro voice identifier (e.g. ``"af_heart"``).
        speed: Playback speed multiplier (1.0 = normal).
        lang: Phonemizer language code (default ``"en-us"``).
    """
    clean_text = (text or "").strip()
    if not clean_text:
        raise ValueError("Text must not be empty.")
    kokoro = _get_kokoro()
    # samples is a 1D float32 numpy array at Kokoro's native sample_rate (24 kHz).
    samples, sample_rate = kokoro.create(clean_text, voice=voice, speed=speed, lang=lang)
    buf = io.BytesIO()
    sf.write(buf, samples, sample_rate, format="WAV")
    return buf.getvalue()
