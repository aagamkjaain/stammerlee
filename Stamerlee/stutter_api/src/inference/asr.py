"""Swappable ASR backends with word-level timestamps for disfluent speech.

Provides a common ``ASRBackend`` interface over:
- ``FasterWhisperASR``: CTranslate2-backed Whisper with a disfluent ``initial_prompt``
  to discourage the decoder from silently cleaning up repetitions and fillers.
- ``Wav2Vec2CTCASR``: Verbatim CTC acoustic decoding without an external language model.
- ``WhisperXASR``: Whisper transcription followed by Wav2Vec2 forced alignment.
"""

from __future__ import annotations

from abc import ABC, abstractmethod
from typing import Any

import numpy as np


class ASRBackend(ABC):
    """Abstract interface for word-timestamped speech recognition."""

    @abstractmethod
    def transcribe(
        self,
        waveform: np.ndarray,
        sample_rate: int = 16000,
    ) -> list[dict[str, Any]]:
        """Transcribe 16 kHz mono float32 waveform into word dicts:
        [{"word": str, "start": float, "end": float}, ...]
        """


class FasterWhisperASR(ASRBackend):
    """faster-whisper backend with disfluent initial_prompt to preserve repetitions/fillers."""

    def __init__(
        self,
        model_size: str = "base",
        language: str = "en",
        initial_prompt: str = "Um, I I I was, uh, going to the the store, and I— I couldn't say it.",
        device: str = "auto",
        compute_type: str = "auto",
    ) -> None:
        from faster_whisper import WhisperModel

        if device == "auto":
            import torch

            # faster-whisper / CTranslate2 supports cuda and cpu (not mps directly)
            device = "cuda" if torch.cuda.is_available() else "cpu"
        if compute_type == "auto":
            # Use float16 on GPU for speed, int8 quantization on CPU.
            compute_type = "float16" if device == "cuda" else "int8"

        self.language = language
        self.initial_prompt = initial_prompt
        self.model = WhisperModel(model_size, device=device, compute_type=compute_type)

    def transcribe(
        self,
        waveform: np.ndarray,
        sample_rate: int = 16000,
    ) -> list[dict[str, Any]]:
        """Transcribe a 16 kHz mono float32 waveform into word-timestamped dicts."""
        # condition_on_previous_text=False prevents hallucination loops across disfluent pauses.
        segments, _ = self.model.transcribe(
            waveform,
            language=self.language,
            word_timestamps=True,
            initial_prompt=self.initial_prompt,
            condition_on_previous_text=False,
            vad_filter=True,
            vad_parameters={"min_silence_duration_ms": 250},
        )
        words: list[dict[str, Any]] = []
        for seg in segments:
            if not seg.words:
                continue
            for w in seg.words:
                text = w.word.strip()
                if text:
                    words.append(
                        {
                            "word": text,
                            "start": round(float(w.start), 2),
                            "end": round(float(w.end), 2),
                        }
                    )
        return words


class Wav2Vec2CTCASR(ASRBackend):
    """Verbatim CTC ASR backend using HuggingFace Wav2Vec2ForCTC (no LM cleanup)."""

    def __init__(
        self,
        model_name: str = "facebook/wav2vec2-base-960h",
        device: str = "auto",
    ) -> None:
        import torch
        from transformers import Wav2Vec2ForCTC, Wav2Vec2Processor

        if device == "auto":
            if torch.cuda.is_available():
                device = "cuda"
            elif torch.backends.mps.is_available():
                device = "mps"
            else:
                device = "cpu"

        self.device = device
        self.processor = Wav2Vec2Processor.from_pretrained(model_name)
        self.model = Wav2Vec2ForCTC.from_pretrained(model_name).to(device)
        self.model.eval()

    def transcribe(
        self,
        waveform: np.ndarray,
        sample_rate: int = 16000,
    ) -> list[dict[str, Any]]:
        """Run greedy CTC decoding and map character runs between '|' separators to words."""
        import torch

        inputs = self.processor(
            waveform, sampling_rate=sample_rate, return_tensors="pt", padding=True
        )
        with torch.no_grad():
            # logits shape: (1, num_frames, vocab_size)
            logits = self.model(inputs.input_values.to(self.device)).logits
        pred_ids = torch.argmax(logits, dim=-1)[0].cpu().tolist()

        # Frame-level CTC decoding into word timestamps using uniform frame duration.
        duration_sec = len(waveform) / sample_rate
        sec_per_frame = duration_sec / max(len(pred_ids), 1)
        blank_id = self.processor.tokenizer.pad_token_id
        sep_token = "|"

        words: list[dict[str, Any]] = []
        cur_chars: list[str] = []
        cur_start: float | None = None
        prev_id = None

        for idx, tok_id in enumerate(pred_ids):
            # Collapse consecutive duplicate token IDs and skip CTC blank tokens.
            if tok_id != prev_id and tok_id != blank_id:
                tok = self.processor.tokenizer.convert_ids_to_tokens(tok_id)
                t_sec = idx * sec_per_frame
                if tok == sep_token:
                    if cur_chars and cur_start is not None:
                        words.append(
                            {
                                "word": "".join(cur_chars).lower(),
                                "start": round(cur_start, 2),
                                "end": round(t_sec, 2),
                            }
                        )
                        cur_chars = []
                        cur_start = None
                else:
                    if cur_start is None:
                        cur_start = t_sec
                    cur_chars.append(tok)
            prev_id = tok_id

        # Flush trailing word if the utterance did not end with a '|' separator.
        if cur_chars and cur_start is not None:
            words.append(
                {
                    "word": "".join(cur_chars).lower(),
                    "start": round(cur_start, 2),
                    "end": round(duration_sec, 2),
                }
            )
        return words


class WhisperXASR(ASRBackend):
    """WhisperX backend for forced-aligned word timestamps (requires `whisperx` package)."""

    def __init__(
        self,
        model_size: str = "base",
        language: str = "en",
        device: str = "auto",
        compute_type: str = "auto",
    ) -> None:
        try:
            import whisperx  # type: ignore
        except ImportError as exc:
            raise ImportError(
                "whisperx is not installed. Install it or switch inference.asr.backend to 'faster-whisper'."
            ) from exc

        import torch

        if device == "auto":
            device = "cuda" if torch.cuda.is_available() else "cpu"
        if compute_type == "auto":
            compute_type = "float16" if device == "cuda" else "int8"

        self._whisperx = whisperx
        self.device = device
        self.language = language
        self.model = whisperx.load_model(model_size, device, compute_type=compute_type, language=language)

    def transcribe(
        self,
        waveform: np.ndarray,
        sample_rate: int = 16000,
    ) -> list[dict[str, Any]]:
        """Transcribe with Whisper and refine word timestamps using WhisperX alignment."""
        result = self.model.transcribe(waveform, batch_size=16)
        align_model, metadata = self._whisperx.load_align_model(
            language_code=self.language, device=self.device
        )
        aligned = self._whisperx.align(
            result["segments"], align_model, metadata, waveform, self.device
        )
        words: list[dict[str, Any]] = []
        for seg in aligned.get("segments", []):
            for w in seg.get("words", []):
                if "start" in w and "end" in w:
                    words.append(
                        {
                            "word": str(w["word"]).strip(),
                            "start": round(float(w["start"]), 2),
                            "end": round(float(w["end"]), 2),
                        }
                    )
        return words


def create_asr_backend(asr_cfg: dict[str, Any]) -> ASRBackend:
    """Factory for creating the configured ASR backend."""
    backend = asr_cfg.get("backend", "faster-whisper").lower()
    if backend == "faster-whisper":
        return FasterWhisperASR(
            model_size=asr_cfg.get("model_size", "base"),
            language=asr_cfg.get("language", "en"),
            initial_prompt=asr_cfg.get(
                "initial_prompt",
                "Um, I I I was, uh, going to the the store, and I— I couldn't say it.",
            ),
            device=asr_cfg.get("device", "auto"),
            compute_type=asr_cfg.get("compute_type", "auto"),
        )
    if backend == "wav2vec2-ctc":
        return Wav2Vec2CTCASR(
            model_name=asr_cfg.get("ctc_model_name", "facebook/wav2vec2-base-960h"),
            device=asr_cfg.get("device", "auto"),
        )
    if backend == "whisperx":
        return WhisperXASR(
            model_size=asr_cfg.get("model_size", "base"),
            language=asr_cfg.get("language", "en"),
            device=asr_cfg.get("device", "auto"),
            compute_type=asr_cfg.get("compute_type", "auto"),
        )
    raise ValueError(f"Unsupported ASR backend: {backend}")
