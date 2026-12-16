"""Character-level forced alignment for Prolonged Speech using torchaudio WAV2VEC2_ASR_BASE_960H."""

from __future__ import annotations

from difflib import SequenceMatcher
from functools import lru_cache
from pathlib import Path
import re
from typing import Any

import torch
import torchaudio

from src.data.audio_utils import load_audio_ffmpeg

VOWELS = {"A", "E", "I", "O", "U"}


@lru_cache(maxsize=1)
def load_aligner_resources():
    bundle = torchaudio.pipelines.WAV2VEC2_ASR_BASE_960H
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    model = bundle.get_model().to(device)
    model.eval()
    labels = bundle.get_labels()
    dictionary = {c: i for i, c in enumerate(labels)}
    return model, labels, dictionary, bundle.sample_rate, device


def _normalize_words(text: str) -> list[str]:
    cleaned = re.sub(r"[^A-Z\s]", " ", text.upper())
    return [w for w in cleaned.split() if w]


def _collapse_repeats(text: str) -> str:
    """Collapse consecutive identical letters so stretched speech ('DAAAIRY') matches 'DAIRY'."""
    out: list[str] = []
    for ch in text:
        if not out or out[-1] != ch:
            out.append(ch)
    return "".join(out)


def _greedy_ctc_decode(log_probs: torch.Tensor, labels: tuple[str, ...]) -> str:
    pred_ids = torch.argmax(log_probs[0], dim=-1).tolist()
    chars: list[str] = []
    prev_id = -1
    for idx in pred_ids:
        if idx != prev_id and idx != 0 and 0 <= idx < len(labels):
            ch = labels[idx]
            chars.append(" " if ch == "|" else ch)
        prev_id = idx
    return " ".join("".join(chars).split())


def align_prolonged_speech(audio_path: str | Path, target_text: str) -> dict[str, Any]:
    """Run CTC forced alignment on audio against target_text and measure vowel prolongation."""
    words = _normalize_words(target_text)
    if not words:
        raise ValueError("target_text must contain at least one alphabetical word.")

    model, labels, dictionary, sample_rate, device = load_aligner_resources()
    samples = load_audio_ffmpeg(audio_path, target_sr=sample_rate)
    if samples.size == 0:
        raise ValueError("Audio file contains no samples.")

    rms = float((samples ** 2).mean() ** 0.5)
    if rms < 0.002:
        return {
            "target_text": " ".join(w.lower() for w in words),
            "word_count": len(words),
            "total_word_ms": 0.0,
            "max_vowel_ms": 0.0,
            "avg_vowel_ms": 0.0,
            "is_prolonged": False,
            "score": 4.0,
            "feedback": "No voice detected — tap the mic and speak clearly.",
            "words": [],
        }

    waveform = torch.from_numpy(samples).unsqueeze(0).to(device)
    with torch.inference_mode():
        emission, _ = model(waveform)
        log_probs = torch.log_softmax(emission, dim=-1)

    decoded_text = _greedy_ctc_decode(log_probs.cpu(), labels)
    target_joined = " ".join(words)
    collapsed_target = _collapse_repeats(target_joined.replace(" ", ""))
    collapsed_decoded = _collapse_repeats(decoded_text.replace(" ", ""))
    similarity = SequenceMatcher(None, collapsed_target, collapsed_decoded).ratio()

    if not collapsed_decoded or similarity < 0.45:
        spoken_preview = decoded_text.lower() if decoded_text else "unclear speech"
        return {
            "target_text": target_joined.lower(),
            "word_count": len(words),
            "total_word_ms": 0.0,
            "max_vowel_ms": 0.0,
            "avg_vowel_ms": 0.0,
            "is_prolonged": False,
            "score": 4.0,
            "feedback": f"Heard \"{spoken_preview}\" — please say \"{target_joined.lower()}\".",
            "words": [],
        }

    transcript = "|".join(words)
    target_indices = [dictionary[c] for c in transcript if c in dictionary]
    if not target_indices:
        raise ValueError("No alignable characters found in target_text.")
    if log_probs.size(1) < len(target_indices):
        raise ValueError("Recording was too short to align — please speak a little longer.")

    targets = torch.tensor([target_indices], dtype=torch.int32)
    aligned_tokens, scores = torchaudio.functional.forced_align(
        log_probs.cpu(), targets, blank=0
    )
    token_spans = torchaudio.functional.merge_tokens(
        aligned_tokens[0], scores[0], blank=0
    )

    # Split merged token spans on '|' separator into per-word spans
    word_spans: list[list[Any]] = [[]]
    for span in token_spans:
        ch = labels[span.token] if 0 <= span.token < len(labels) else ""
        if ch == "|":
            if word_spans[-1]:
                word_spans.append([])
        else:
            word_spans[-1].append(span)
    word_spans = [ws for ws in word_spans if ws]

    num_frames = log_probs.size(1)
    audio_sec = waveform.size(1) / float(sample_rate)
    ms_per_frame = (audio_sec / max(num_frames, 1)) * 1000.0

    word_results: list[dict[str, Any]] = []
    all_vowel_ms: list[float] = []
    total_word_ms = 0.0

    for word, spans in zip(words, word_spans):
        word_start = spans[0].start
        word_end = spans[-1].end
        word_ms = max(0.0, (word_end - word_start) * ms_per_frame)
        total_word_ms += word_ms

        vowel_ms_in_word: list[float] = []
        for idx, span in enumerate(spans):
            ch = labels[span.token] if 0 <= span.token < len(labels) else ""
            if ch in VOWELS:
                # In CTC alignment, held vowels emit blank frames until the next phoneme.
                end_frame = spans[idx + 1].start if idx + 1 < len(spans) else span.end
                dur_ms = max(0.0, (end_frame - span.start) * ms_per_frame)
                vowel_ms_in_word.append(dur_ms)
                all_vowel_ms.append(dur_ms)

        word_max_vowel = max(vowel_ms_in_word, default=0.0)
        word_prolonged = word_max_vowel >= 240.0
        word_results.append(
            {
                "word": word.lower(),
                "duration_ms": round(word_ms, 1),
                "max_vowel_ms": round(word_max_vowel, 1),
                "is_prolonged": word_prolonged,
            }
        )

    max_vowel_ms = max(all_vowel_ms, default=0.0)
    avg_vowel_ms = sum(all_vowel_ms) / len(all_vowel_ms) if all_vowel_ms else 0.0
    is_prolonged = max_vowel_ms >= 240.0

    vowel_ratio = min(max_vowel_ms / 420.0, 1.0)
    score = round(min(9.8, max(4.0, 5.0 + 4.8 * vowel_ratio)), 1)

    if is_prolonged:
        feedback = "Great stretch! Smooth vowel prolongation."
    elif max_vowel_ms >= 150.0:
        feedback = "Almost there — hold the vowel sound a little longer."
    else:
        feedback = "Too fast — try stretching the vowels slowly."

    return {
        "target_text": " ".join(w.lower() for w in words),
        "word_count": len(word_results),
        "total_word_ms": round(total_word_ms, 1),
        "max_vowel_ms": round(max_vowel_ms, 1),
        "avg_vowel_ms": round(avg_vowel_ms, 1),
        "is_prolonged": is_prolonged,
        "score": score,
        "feedback": feedback,
        "words": word_results,
    }
