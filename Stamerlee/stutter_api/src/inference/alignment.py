"""Word-level alignment, transcript repetition detection, and nearest-neighbor fallback.

Bridges the acoustic stutter classifier's time-interval events with word-timestamped
ASR transcripts by:
1. Matching acoustic events to overlapping ASR words via IoU and min-duration overlap.
2. Filtering out false positives that fall purely in leading/trailing silence.
3. Attaching nearest-neighbor word context for silent events (e.g., Blocks) with no
   overlapping ASR words.
4. Detecting consecutive word repetitions and hyphenated sub-word restarts in the
   transcript and fusing them with overlapping acoustic predictions.
"""

from __future__ import annotations

import re
from typing import Any


_PUNCT_RE = re.compile(r"[^\w'-]+")


def _normalize_token(word: str) -> str:
    """Lowercase and strip punctuation/edge hyphens so 'the,' and 'the' compare equal."""
    return _PUNCT_RE.sub("", word.lower()).strip("-' ")


def compute_interval_overlap_score(
    a_start: float,
    a_end: float,
    b_start: float,
    b_end: float,
) -> tuple[float, float]:
    """Return ``(iou, overlap_over_min_duration)`` between two ``[start, end]`` intervals.

    Using ``overlap_over_min_duration`` alongside IoU handles short words embedded inside
    multi-second acoustic stutter windows, where IoU alone would be artificially small.
    """
    inter = max(0.0, min(a_end, b_end) - max(a_start, b_start))
    if inter <= 0.0:
        return 0.0, 0.0
    a_dur = max(1e-6, a_end - a_start)
    b_dur = max(1e-6, b_end - b_start)
    union = a_dur + b_dur - inter
    iou = inter / max(union, 1e-6)
    overlap_min = inter / min(a_dur, b_dur)
    return iou, overlap_min


def find_nearest_words(
    event_start: float,
    event_end: float,
    transcript: list[dict[str, Any]],
) -> dict[str, dict[str, Any] | None]:
    """Find the closest preceding and following words for an event with no overlapping words."""
    prev_word: dict[str, Any] | None = None
    next_word: dict[str, Any] | None = None

    for w in transcript:
        if w["end"] <= event_start:
            if prev_word is None or w["end"] > prev_word["end"]:
                prev_word = w
        elif w["start"] >= event_end:
            if next_word is None or w["start"] < next_word["start"]:
                next_word = w

    return {"prev": prev_word, "next": next_word}


def detect_transcript_repetitions(
    transcript: list[dict[str, Any]],
    confidence: float = 0.75,
) -> list[dict[str, Any]]:
    """Detect consecutive repeated words or hyphenated sub-word fragments in the transcript.

    Scans adjacent ASR word tokens for two patterns:
    - Exact normalized word runs (2+ tokens) -> ``WordRep`` event.
    - Hyphen-terminated prefix followed by a word starting with that prefix
      (e.g. ``"st-"`` + ``"stutter"``) -> ``SoundRep`` event.
    """
    if len(transcript) < 2:
        return []

    rep_events: list[dict[str, Any]] = []
    i = 0
    while i < len(transcript) - 1:
        tok_i = _normalize_token(transcript[i]["word"])
        if not tok_i:
            i += 1
            continue

        # Check consecutive identical words (e.g., "the the", "I I I")
        j = i + 1
        while j < len(transcript) and _normalize_token(transcript[j]["word"]) == tok_i:
            j += 1

        if j - i >= 2:
            matched_words = transcript[i:j]
            rep_events.append(
                {
                    "type": "WordRep",
                    "start_sec": round(float(matched_words[0]["start"]), 2),
                    "end_sec": round(float(matched_words[-1]["end"]), 2),
                    "confidence": round(confidence, 3),
                    "words": matched_words,
                    "source": "transcript_repetition",
                }
            )
            i = j
            continue

        # Check hyphenated sub-word restart (e.g., "w- was" or "st- stutter")
        raw_i = transcript[i]["word"].strip().lower()
        tok_next = _normalize_token(transcript[i + 1]["word"])
        if raw_i.endswith("-") and len(tok_i) >= 1 and tok_next.startswith(tok_i):
            matched_words = [transcript[i], transcript[i + 1]]
            rep_events.append(
                {
                    "type": "SoundRep",
                    "start_sec": round(float(matched_words[0]["start"]), 2),
                    "end_sec": round(float(matched_words[-1]["end"]), 2),
                    "confidence": round(confidence, 3),
                    "words": matched_words,
                    "source": "transcript_fragment",
                }
            )
            i += 2
            continue

        i += 1

    return rep_events


def align_events_to_words(
    events: list[dict[str, Any]],
    transcript: list[dict[str, Any]],
    min_iou_or_overlap: float = 0.15,
    detect_repetitions: bool = True,
    repetition_confidence: float = 0.75,
) -> list[dict[str, Any]]:
    """Attach overlapping ASR words to each stutter event and fuse transcript repetitions.

    If a stutter event has no overlapping ASR word (common for silent Blocks or
    Prolongations), `words` is set to [] and `nearest_words` + `note` are populated.
    """
    aligned: list[dict[str, Any]] = []

    first_word_start = min(float(w["start"]) for w in transcript) if transcript else None
    last_word_end = max(float(w["end"]) for w in transcript) if transcript else None

    for ev in events:
        ev_start = float(ev["start_sec"])
        ev_end = float(ev["end_sec"])
        matched_words: list[dict[str, Any]] = []

        for w in transcript:
            iou, overlap_min = compute_interval_overlap_score(
                ev_start, ev_end, float(w["start"]), float(w["end"])
            )
            if max(iou, overlap_min) >= min_iou_or_overlap:
                matched_words.append(w)

        # Ignore acoustic detections purely in leading/trailing silence outside all spoken words
        if not matched_words and first_word_start is not None and last_word_end is not None:
            if ev_end <= first_word_start or ev_start >= last_word_end:
                continue

        item = {
            "type": ev["type"],
            "start_sec": ev_start,
            "end_sec": ev_end,
            "confidence": float(ev["confidence"]),
            "words": matched_words,
            "source": ev.get("source", "acoustic_model"),
        }

        if not matched_words:
            item["nearest_words"] = find_nearest_words(ev_start, ev_end, transcript)
            item["note"] = (
                "No ASR word overlapped this region (typical for silent blocks or prolongations); "
                "nearest neighbouring words reported."
            )

        aligned.append(item)

    if detect_repetitions and transcript:
        rep_events = detect_transcript_repetitions(
            transcript, confidence=repetition_confidence
        )
        for rep in rep_events:
            # Fuse with an existing acoustic WordRep/SoundRep event if overlap >= 20% of min duration.
            fused = False
            for existing in aligned:
                if existing["type"] == rep["type"]:
                    _, overlap_min = compute_interval_overlap_score(
                        existing["start_sec"],
                        existing["end_sec"],
                        rep["start_sec"],
                        rep["end_sec"],
                    )
                    if overlap_min >= 0.2:
                        existing["confidence"] = round(
                            max(existing["confidence"], rep["confidence"]), 3
                        )
                        existing["source"] = "acoustic_model+transcript"
                        # Prefer the transcript words if the acoustic event had none.
                        if not existing["words"]:
                            existing["words"] = rep["words"]
                            existing.pop("nearest_words", None)
                            existing.pop("note", None)
                        fused = True
                        break
            if not fused:
                aligned.append(rep)

    aligned.sort(key=lambda e: (e["start_sec"], -e["confidence"]))
    return aligned
