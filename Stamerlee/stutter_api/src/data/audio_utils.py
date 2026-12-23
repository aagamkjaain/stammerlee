"""Audio decoding (via ffmpeg/soundfile), resampling, padding/cropping, and Silero VAD."""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path
from typing import Optional

import numpy as np
import soundfile as sf


def check_ffmpeg_available() -> bool:
    """Return True if ffmpeg binary is available on PATH."""
    return shutil.which("ffmpeg") is not None


def load_audio_ffmpeg(
    audio_path: str | Path,
    target_sr: int = 16000,
) -> np.ndarray:
    """Decode any audio file (.wav, .mp3, .m4a, .ogg, .opus, etc.) to 16 kHz mono float32.

    Uses soundfile for fast WAV reading when sample rate already matches, and falls back
    to ffmpeg subprocess for all other formats or sample rates.
    """
    path = Path(audio_path)
    if not path.exists():
        raise FileNotFoundError(f"Audio file not found: {path}")

    # Fast path for WAV files whose sample rate already matches target_sr.
    # always_2d=True guarantees (num_samples, num_channels) so mean(axis=1) yields mono.
    if path.suffix.lower() == ".wav":
        try:
            data, sr = sf.read(str(path), dtype="float32", always_2d=True)
            if sr == target_sr:
                return data.mean(axis=1)
        except Exception:
            pass

    if not check_ffmpeg_available():
        raise RuntimeError(
            "ffmpeg is required to decode non-WAV or non-16kHz audio files. "
            "Install it via `brew install ffmpeg` (macOS) or `apt-get install ffmpeg` (Linux)."
        )

    # Stream raw 32-bit float little-endian mono PCM to stdout to avoid temp WAV files.
    cmd = [
        "ffmpeg",
        "-nostdin",
        "-threads",
        "0",
        "-i",
        str(path),
        "-f",
        "f32le",
        "-acodec",
        "pcm_f32le",
        "-ac",
        "1",
        "-ar",
        str(target_sr),
        "-loglevel",
        "error",
        "pipe:1",
    ]
    proc = subprocess.run(cmd, capture_output=True, check=False)
    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="replace")
        raise RuntimeError(f"ffmpeg failed to decode {path}: {err}")

    audio = np.frombuffer(proc.stdout, dtype=np.float32).copy()
    return audio


def pad_or_crop(waveform: np.ndarray, target_samples: int) -> np.ndarray:
    """Pad with trailing zeros or center-crop a 1D waveform to exactly ``target_samples``.

    Args:
        waveform: 1D float32 audio array of shape ``(num_samples,)``.
        target_samples: Desired output length in samples.
    """
    length = waveform.shape[0]
    if length == target_samples:
        return waveform
    if length < target_samples:
        pad_width = target_samples - length
        return np.pad(waveform, (0, pad_width), mode="constant", constant_values=0.0)
    # Center-crop if longer so the middle of the window is preserved.
    start = (length - target_samples) // 2
    return waveform[start : start + target_samples]


def get_speech_segments_vad(
    waveform: np.ndarray,
    sample_rate: int = 16000,
    threshold: float = 0.5,
) -> list[tuple[float, float]]:
    """Run Silero VAD on a 16 kHz mono waveform and return ``[(start_sec, end_sec), ...]``."""
    # Lazy-import torch and silero_vad so callers that only decode audio avoid startup cost.
    import torch
    from silero_vad import get_speech_timestamps, load_silero_vad

    model = load_silero_vad()
    wav_tensor = torch.from_numpy(waveform).float()
    timestamps = get_speech_timestamps(
        wav_tensor,
        model,
        sampling_rate=sample_rate,
        threshold=threshold,
        return_seconds=True,
    )
    return [(float(seg["start"]), float(seg["end"])) for seg in timestamps]


def clip_audio_segment_ffmpeg(
    input_path: str | Path,
    output_path: str | Path,
    start_sec: float,
    end_sec: float,
    target_sr: int = 16000,
) -> bool:
    """Extract a [start_sec, end_sec] clip as 16 kHz mono WAV using ffmpeg."""
    if not check_ffmpeg_available():
        raise RuntimeError("ffmpeg is required to clip podcast episodes.")

    out = Path(output_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    # Enforce a 0.1s floor so zero-length or inverted bounds do not fail ffmpeg.
    duration = max(0.1, end_sec - start_sec)

    cmd = [
        "ffmpeg",
        "-y",
        "-ss",
        f"{start_sec:.3f}",
        "-t",
        f"{duration:.3f}",
        "-i",
        str(input_path),
        "-ac",
        "1",
        "-ar",
        str(target_sr),
        "-acodec",
        "pcm_s16le",
        "-loglevel",
        "error",
        str(out),
    ]
    proc = subprocess.run(cmd, capture_output=True, check=False)
    return proc.returncode == 0 and out.exists()
