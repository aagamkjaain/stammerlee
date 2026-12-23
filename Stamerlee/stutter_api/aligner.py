"""Character-level forced alignment for Prolonged Speech using torchaudio WAV2VEC2_ASR_BASE_960H.

Evaluates whether a speaker eases smoothly into the opening sound of each target
word by:
1. Checking audio energy (RMS) to reject silent recordings early.
2. Running greedy CTC decoding and comparing collapsed character sequences to
   confirm the speaker actually uttered the expected ``target_text``.
3. Running ``torchaudio.functional.forced_align`` to obtain frame-accurate token
   spans and measuring word-onset duration across the initial 1-2 phonemes.
"""

from __future__ import annotations

from difflib import SequenceMatcher
from functools import lru_cache
from pathlib import Path
import re
from typing import Any

import torch
import torchaudio

from src.data.audio_utils import load_audio_ffmpeg


@lru_cache(maxsize=1)
def load_aligner_resources():
    """Load and cache the pretrained Wav2Vec2 ASR bundle, label vocab, and device."""
    bundle = torchaudio.pipelines.WAV2VEC2_ASR_BASE_960H
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    model = bundle.get_model().to(device)
    model.eval()
    labels = bundle.get_labels()
    dictionary = {c: i for i, c in enumerate(labels)}
    return model, labels, dictionary, bundle.sample_rate, device


def _normalize_words(text: str) -> list[str]:
    """Strip non-alphabetic characters and split uppercase target text into words."""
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
    """Collapse consecutive duplicate CTC tokens and blanks (id=0) into readable text.

    Args:
        log_probs: Tensor of shape ``(1, num_frames, vocab_size)``.
        labels: Tuple mapping token IDs to characters (``'|'`` denotes word boundary).
    """
    pred_ids = torch.argmax(log_probs[0], dim=-1).tolist()
    chars: list[str] = []
    prev_id = -1
    for idx in pred_ids:
        # Skip repeated frames of the same token and CTC blank token (index 0).
        if idx != prev_id and idx != 0 and 0 <= idx < len(labels):
            ch = labels[idx]
            chars.append(" " if ch == "|" else ch)
        prev_id = idx
    return " ".join("".join(chars).split())


def align_prolonged_speech(audio_path: str | Path, target_text: str) -> dict[str, Any]:
    """Run CTC forced alignment on audio against target_text and measure vowel prolongation.

    Returns a dictionary containing per-word durations, ``max_vowel_ms``,
    ``avg_vowel_ms``, a boolean ``is_prolonged`` flag (threshold >= 240 ms), a
    4.0-9.8 fluency/prolongation score, and user-facing coaching feedback.
    """
    words = _normalize_words(target_text)
    if not words:
        raise ValueError("target_text must contain at least one alphabetical word.")

    model, labels, dictionary, sample_rate, device = load_aligner_resources()
    samples = load_audio_ffmpeg(audio_path, target_sr=sample_rate)
    if samples.size == 0:
        raise ValueError("Audio file contains no samples.")

    # Reject near-silent recordings before running Wav2Vec2 inference.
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

    # waveform shape: (1, num_samples); log_probs shape: (1, num_frames, vocab_size)
    waveform = torch.from_numpy(samples).unsqueeze(0).to(device)
    with torch.inference_mode():
        emission, _ = model(waveform)
        log_probs = torch.log_softmax(emission, dim=-1)

    # Verify the spoken audio roughly matches target_text before forced alignment;
    # repeat-collapsing ensures stretched speech ("DAAAIRY") still matches "DAIRY".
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
    # CTC forced_align requires at least one emission frame per target character.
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
    all_onset_ms: list[float] = []
    total_word_ms = 0.0

    for word, spans in zip(words, word_spans):
        word_start = spans[0].start
        word_end = spans[-1].end
        word_ms = max(0.0, (word_end - word_start) * ms_per_frame)
        total_word_ms += word_ms

        # Measure front-of-word progression across the initial sound (first 1-2 phonemes)
        # including CTC blank frames emitted while the speaker eases into the start.
        onset_end_idx = min(2, len(spans) - 1)
        onset_end_frame = spans[onset_end_idx].start if onset_end_idx > 0 else spans[0].end
        onset_ms = max(0.0, (onset_end_frame - spans[0].start) * ms_per_frame)
        all_onset_ms.append(onset_ms)

        # 240 ms onset threshold distinguishes intentional gentle prolongation from normal speech.
        word_prolonged = onset_ms >= 240.0
        word_results.append(
            {
                "word": word.lower(),
                "duration_ms": round(word_ms, 1),
                "onset_ms": round(onset_ms, 1),
                "is_prolonged": word_prolonged,
            }
        )

    max_onset_ms = max(all_onset_ms, default=0.0)
    avg_onset_ms = sum(all_onset_ms) / len(all_onset_ms) if all_onset_ms else 0.0
    is_prolonged = max_onset_ms >= 240.0

    # Map max_onset_ms onto [5.0, 9.8] (saturating at 420 ms) with a floor of 4.0.
    onset_ratio = min(max_onset_ms / 420.0, 1.0)
    score = round(min(9.8, max(4.0, 5.0 + 4.8 * onset_ratio)), 1)

    if is_prolonged:
        feedback = "Great start! Smooth slow progression."
    elif max_onset_ms >= 150.0:
        feedback = "Almost there — ease a bit slower into the start."
    else:
        feedback = "Too fast at the start — stretch the opening sound."

    return {
        "target_text": " ".join(w.lower() for w in words),
        "word_count": len(word_results),
        "total_word_ms": round(total_word_ms, 1),
        "max_vowel_ms": round(max_onset_ms, 1),
        "avg_vowel_ms": round(avg_onset_ms, 1),
        "is_prolonged": is_prolonged,
        "score": score,
        "feedback": feedback,
        "words": word_results,
    }
