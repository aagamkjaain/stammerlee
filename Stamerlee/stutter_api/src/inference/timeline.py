"""Sliding-window generation, frame-level probability pooling, and event extraction.

Converts a 1D audio waveform into overlapping classification windows, aggregates
per-window multi-label probabilities onto a uniform frame timeline, and applies
thresholding, median smoothing, gap merging, and cross-class NMS deduplication.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Literal

import numpy as np
from scipy.ndimage import median_filter

from src.config import STUTTER_CLASSES
from src.data.audio_utils import pad_or_crop


@dataclass
class WindowPrediction:
    """Classifier probabilities for a single sliding window."""

    start_sec: float
    end_sec: float
    probs: np.ndarray  # shape: (num_classes,)


def generate_sliding_windows(
    waveform: np.ndarray,
    sample_rate: int = 16000,
    window_sec: float = 3.0,
    hop_sec: float = 0.75,
    vad_segments: list[tuple[float, float]] | None = None,
) -> list[tuple[float, float, np.ndarray]]:
    """Slide a `window_sec` window with `hop_sec` hop across `waveform`, padding the tail.

    If `vad_segments` is provided, windows that do not overlap any speech segment are skipped.
    """
    total_samples = len(waveform)
    duration_sec = total_samples / sample_rate
    if total_samples == 0:
        return []

    win_samples = int(round(window_sec * sample_rate))
    hop_samples = max(1, int(round(hop_sec * sample_rate)))

    windows: list[tuple[float, float, np.ndarray]] = []
    start_sample = 0
    while start_sample < total_samples:
        end_sample = start_sample + win_samples
        start_sec = start_sample / sample_rate
        end_sec = min(duration_sec, end_sample / sample_rate)

        chunk = waveform[start_sample : min(end_sample, total_samples)]
        if len(chunk) < win_samples:
            if len(chunk) > 0:
                # Wrap-pad short tail chunks instead of zero-padding so Wav2Vec2
                # feature norms do not drop abruptly at the end of the recording.
                chunk = np.pad(chunk, (0, win_samples - len(chunk)), mode="wrap")
            else:
                chunk = pad_or_crop(chunk, win_samples)

        # Skip pure-silence windows when VAD segments are supplied
        keep = True
        if vad_segments is not None:
            keep = any(
                min(start_sec + window_sec, seg_end) > max(start_sec, seg_start)
                for seg_start, seg_end in vad_segments
            )

        if keep:
            windows.append((start_sec, start_sec + window_sec, chunk))

        if end_sample >= total_samples:
            break
        start_sample += hop_samples

    return windows


def windows_to_frame_timeline(
    predictions: list[WindowPrediction],
    duration_sec: float,
    frame_resolution_sec: float = 0.1,
    aggregation: Literal["mean", "max"] = "mean",
    num_classes: int = len(STUTTER_CLASSES),
) -> tuple[np.ndarray, np.ndarray]:
    """Project overlapping window probabilities onto a uniform frame-level timeline.

    Returns:
        frame_times: 1D array of frame center times in seconds, shape (num_frames,)
        frame_probs: 2D array of probabilities, shape (num_frames, num_classes)
    """
    if duration_sec <= 0:
        return np.zeros(0, dtype=np.float32), np.zeros((0, num_classes), dtype=np.float32)

    num_frames = max(1, int(np.ceil(duration_sec / frame_resolution_sec)))
    frame_times = (np.arange(num_frames, dtype=np.float32) + 0.5) * frame_resolution_sec

    if aggregation == "max":
        frame_probs = np.zeros((num_frames, num_classes), dtype=np.float32)
        for pred in predictions:
            s_idx = max(0, int(np.floor(pred.start_sec / frame_resolution_sec)))
            e_idx = min(num_frames, int(np.ceil(pred.end_sec / frame_resolution_sec)))
            if e_idx > s_idx:
                frame_probs[s_idx:e_idx] = np.maximum(frame_probs[s_idx:e_idx], pred.probs)
        return frame_times, frame_probs

    # Default: mean pooling across overlapping windows (guards against 0-count frames).
    prob_sum = np.zeros((num_frames, num_classes), dtype=np.float32)
    counts = np.zeros((num_frames, 1), dtype=np.float32)
    for pred in predictions:
        s_idx = max(0, int(np.floor(pred.start_sec / frame_resolution_sec)))
        e_idx = min(num_frames, int(np.ceil(pred.end_sec / frame_resolution_sec)))
        if e_idx > s_idx:
            prob_sum[s_idx:e_idx] += pred.probs[None, :]
            counts[s_idx:e_idx] += 1.0

    frame_probs = np.divide(
        prob_sum,
        np.maximum(counts, 1.0),
        out=np.zeros_like(prob_sum),
        where=counts > 0,
    )
    return frame_times, frame_probs


def extract_events_from_timeline(
    frame_probs: np.ndarray,
    duration_sec: float,
    classes: list[str] = STUTTER_CLASSES,
    thresholds: dict[str, float] | None = None,
    frame_resolution_sec: float = 0.1,
    median_filter_frames: int = 3,
    min_event_duration_sec: float = 0.2,
    merge_gap_sec: float = 0.15,
) -> list[dict]:
    """Threshold, median-filter, and merge positive frames into stutter events.

    Returns a list of events sorted by start_sec:
        [{"type": str, "start_sec": float, "end_sec": float, "confidence": float}, ...]
    """
    if frame_probs.shape[0] == 0:
        return []

    thresholds = thresholds or {}
    events: list[dict] = []
    num_frames = frame_probs.shape[0]

    for cls_idx, cls_name in enumerate(classes):
        thr = float(thresholds.get(cls_name, 0.5))
        probs = frame_probs[:, cls_idx]
        active = (probs >= thr).astype(np.int32)

        if median_filter_frames > 1 and num_frames >= median_filter_frames:
            # Smooth isolated single-frame spikes/dropouts while preserving event edges.
            active = median_filter(active, size=median_filter_frames, mode="nearest")

        # Extract contiguous positive runs
        raw_spans: list[tuple[int, int]] = []
        in_span = False
        span_start = 0
        for i, val in enumerate(active):
            if val == 1 and not in_span:
                in_span = True
                span_start = i
            elif val == 0 and in_span:
                in_span = False
                raw_spans.append((span_start, i))
        if in_span:
            raw_spans.append((span_start, num_frames))

        # Merge same-class spans separated by <= merge_gap_sec
        max_gap_frames = int(round(merge_gap_sec / frame_resolution_sec))
        merged_spans: list[tuple[int, int]] = []
        for s, e in raw_spans:
            if merged_spans and (s - merged_spans[-1][1]) <= max_gap_frames:
                prev_s, _ = merged_spans[-1]
                merged_spans[-1] = (prev_s, e)
            else:
                merged_spans.append((s, e))

        # Filter out brief blips shorter than min_event_duration_sec and compute mean confidence
        for s, e in merged_spans:
            start_sec = round(s * frame_resolution_sec, 2)
            end_sec = round(min(duration_sec, e * frame_resolution_sec), 2)
            if (end_sec - start_sec) < min_event_duration_sec:
                continue
            conf = float(np.mean(probs[s:e]))
            events.append(
                {
                    "type": cls_name,
                    "start_sec": start_sec,
                    "end_sec": end_sec,
                    "confidence": round(conf, 3),
                }
            )

    # Cross-class NMS: keep the highest-confidence label when events overlap >= 50% of min duration.
    events.sort(key=lambda ev: (-ev["confidence"], ev["start_sec"]))
    deduped: list[dict] = []
    for ev in events:
        overlaps_higher = False
        for kept in deduped:
            inter = max(0.0, min(ev["end_sec"], kept["end_sec"]) - max(ev["start_sec"], kept["start_sec"]))
            min_dur = max(1e-6, min(ev["end_sec"] - ev["start_sec"], kept["end_sec"] - kept["start_sec"]))
            if inter / min_dur >= 0.5:
                overlaps_higher = True
                break
        if not overlaps_higher:
            deduped.append(ev)

    deduped.sort(key=lambda ev: (ev["start_sec"], -ev["confidence"]))
    return deduped
