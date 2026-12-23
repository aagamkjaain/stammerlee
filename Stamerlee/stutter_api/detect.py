"""CLI and library entry point for end-to-end stutter detection, ASR alignment, and reporting.

Pipeline stages:
1. Decode input audio to 16 kHz mono float32 via ffmpeg/soundfile.
2. Optionally filter silence using Silero VAD (falling back to full audio if empty/unavailable).
3. Slice audio into overlapping sliding windows and run multi-label StutterClassifier inference.
4. Aggregate window probabilities onto a uniform frame-level timeline and extract events.
5. Transcribe speech with word-level timestamps using the configured ASR backend.
6. Align acoustic events to words, fuse transcript repetitions, and build the final payload.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from functools import lru_cache
import json
from pathlib import Path
from typing import Any

import numpy as np
import torch

from src.config import STUTTER_CLASSES, load_config
from src.data.audio_utils import get_speech_segments_vad, load_audio_ffmpeg
from src.inference.alignment import align_events_to_words
from src.inference.asr import create_asr_backend
from src.inference.reporting import (
    build_result_payload,
    format_console_report,
    save_annotated_waveform_plot,
)
from src.inference.timeline import (
    WindowPrediction,
    extract_events_from_timeline,
    generate_sliding_windows,
    windows_to_frame_timeline,
)
from src.models.classifier import load_checkpoint


@dataclass
class PipelineResources:
    """Pre-loaded classifier, thresholds, ASR backend, and target device."""

    model: torch.nn.Module
    classes: list[str]
    thresholds: dict[str, float]
    asr: Any
    device: torch.device


def _resolve_device(device_str: str = "auto") -> torch.device:
    """Resolve 'auto' to the best available accelerator (CUDA -> MPS -> CPU)."""
    if device_str == "auto":
        return torch.device(
            "cuda" if torch.cuda.is_available() else ("mps" if torch.backends.mps.is_available() else "cpu")
        )
    return torch.device(device_str)


@lru_cache(maxsize=2)
def load_pipeline_resources(
    model_path: str,
    config_path: str = "config.yaml",
    thresholds_path: str | None = None,
    device_str: str = "auto",
) -> PipelineResources:
    """Load and cache classifier weights, per-class thresholds, and ASR backend in memory.

    Cached with ``lru_cache(maxsize=2)`` so repeated API requests reuse the loaded
    models without re-reading checkpoints from disk.
    """
    cfg = load_config(config_path)
    device = _resolve_device(device_str)
    model, ckpt = load_checkpoint(model_path, device=device)
    classes = ckpt.get("classes", cfg.get("classes", STUTTER_CLASSES))

    # Initialize per-class decision thresholds from config default, then override from JSON if present.
    thresholds: dict[str, float] = {
        c: float(cfg["evaluation"].get("default_threshold", 0.5)) for c in classes
    }
    thr_file = Path(thresholds_path or cfg["evaluation"].get("thresholds_path", ""))
    if thr_file.exists():
        with thr_file.open("r", encoding="utf-8") as f:
            thresholds.update(json.load(f))

    asr = create_asr_backend(cfg["inference"]["asr"])
    return PipelineResources(
        model=model,
        classes=classes,
        thresholds=thresholds,
        asr=asr,
        device=device,
    )


def run_detection_pipeline(
    audio_path: str | Path,
    model_path: str | Path,
    cfg: dict[str, Any],
    thresholds_path: str | Path | None = None,
    device_str: str = "auto",
    resources: PipelineResources | None = None,
) -> tuple[dict[str, Any], np.ndarray, int]:
    """Run the full stutter detection + ASR + alignment pipeline on an audio file.

    Args:
        audio_path: Path to the input audio file.
        model_path: Path to the trained ``StutterClassifier`` checkpoint.
        cfg: Parsed ``config.yaml`` dictionary.
        thresholds_path: Optional override path for per-class probability thresholds JSON.
        device_str: Compute device specifier (``"auto"``, ``"cuda"``, ``"mps"``, or ``"cpu"``).
        resources: Optional pre-loaded ``PipelineResources`` to avoid reloading models.

    Returns:
        Tuple of ``(result_payload, waveform_1d, sample_rate)``.
    """
    data_cfg = cfg["data"]
    inf_cfg = cfg["inference"]
    sample_rate = int(data_cfg.get("sample_rate", 16000))

    if resources is not None:
        device = resources.device
        model = resources.model
        classes = resources.classes
        thresholds = resources.thresholds
        asr = resources.asr
    else:
        device = _resolve_device(device_str)
        model, ckpt = load_checkpoint(model_path, device=device)
        classes = ckpt.get("classes", cfg.get("classes", STUTTER_CLASSES))
        thresholds = {c: float(cfg["evaluation"].get("default_threshold", 0.5)) for c in classes}
        thr_file = Path(thresholds_path or cfg["evaluation"].get("thresholds_path", ""))
        if thr_file.exists():
            with thr_file.open("r", encoding="utf-8") as f:
                thresholds.update(json.load(f))
        asr = None

    # 1. Load audio via ffmpeg -> 16 kHz mono float32 waveform of shape (num_samples,)
    waveform = load_audio_ffmpeg(audio_path, target_sr=sample_rate)
    duration_sec = len(waveform) / sample_rate

    # Optional Silero VAD (fall back to full audio if VAD finds no segments or errors)
    vad_segments = None
    if inf_cfg.get("use_vad", True):
        try:
            detected_vad = get_speech_segments_vad(
                waveform,
                sample_rate=sample_rate,
                threshold=float(inf_cfg.get("vad_threshold", 0.3)),
            )
            if detected_vad:
                vad_segments = detected_vad
            else:
                print("[INFO] Silero VAD found no segments above threshold; processing full audio.")
        except Exception as exc:
            print(f"[WARN] Silero VAD skipped ({exc}); processing full audio.")

    # 2. Sliding windows + batched classifier inference
    windows = generate_sliding_windows(
        waveform,
        sample_rate=sample_rate,
        window_sec=float(inf_cfg.get("window_sec", 3.0)),
        hop_sec=float(inf_cfg.get("hop_sec", 0.75)),
        vad_segments=vad_segments,
    )

    predictions: list[WindowPrediction] = []
    batch_size = 16
    with torch.no_grad():
        for i in range(0, len(windows), batch_size):
            batch_wins = windows[i : i + batch_size]
            # batch_tensor shape: (B, window_samples); probs shape: (B, num_classes)
            batch_tensor = torch.stack([torch.from_numpy(w[2]).float() for w in batch_wins]).to(device)
            probs = torch.sigmoid(model(batch_tensor)).cpu().numpy()
            for (w_start, w_end, _), p in zip(batch_wins, probs):
                predictions.append(WindowPrediction(start_sec=w_start, end_sec=w_end, probs=p))

    # 3. Window probs -> frame timeline -> events
    frame_res = float(inf_cfg.get("frame_resolution_sec", 0.1))
    _, frame_probs = windows_to_frame_timeline(
        predictions=predictions,
        duration_sec=duration_sec,
        frame_resolution_sec=frame_res,
        aggregation=inf_cfg.get("aggregation", "mean"),
        num_classes=len(classes),
    )
    raw_events = extract_events_from_timeline(
        frame_probs=frame_probs,
        duration_sec=duration_sec,
        classes=classes,
        thresholds=thresholds,
        frame_resolution_sec=frame_res,
        median_filter_frames=int(inf_cfg.get("median_filter_frames", 3)),
        min_event_duration_sec=float(inf_cfg.get("min_event_duration_sec", 0.2)),
        merge_gap_sec=float(inf_cfg.get("merge_gap_sec", 0.15)),
    )

    # 4. ASR with word timestamps
    if asr is None:
        asr = create_asr_backend(inf_cfg["asr"])
    transcript = asr.transcribe(waveform, sample_rate=sample_rate)

    # 5. Align events to words + transcript repetition fusion
    align_cfg = inf_cfg.get("alignment", {})
    aligned_events = align_events_to_words(
        events=raw_events,
        transcript=transcript,
        min_iou_or_overlap=float(align_cfg.get("min_iou_or_overlap", 0.15)),
        detect_repetitions=bool(align_cfg.get("detect_transcript_repetitions", True)),
        repetition_confidence=float(align_cfg.get("repetition_confidence", 0.75)),
    )

    result = build_result_payload(audio_path, duration_sec, aligned_events, transcript)
    return result, waveform, sample_rate


def main() -> None:
    """Parse CLI arguments, execute the detection pipeline, and print/save outputs."""
    parser = argparse.ArgumentParser(description="Detect stuttering in an audio file.")
    parser.add_argument("--audio", required=True, help="Path to input audio (.ogg, .opus, .wav, .mp3, .m4a)")
    parser.add_argument("--model", default="checkpoints/best.pt", help="Path to trained checkpoint")
    parser.add_argument("--config", default="config.yaml", help="Path to config.yaml")
    parser.add_argument("--thresholds", default=None, help="Optional path to thresholds.json")
    parser.add_argument("--out", default=None, help="Optional path to save JSON output")
    parser.add_argument("--plot", default=None, help="Optional path to save annotated waveform PNG")
    parser.add_argument("--device", default="auto", help="cuda, mps, cpu, or auto")
    args = parser.parse_args()

    cfg = load_config(args.config)
    result, waveform, sr = run_detection_pipeline(
        audio_path=args.audio,
        model_path=args.model,
        cfg=cfg,
        thresholds_path=args.thresholds,
        device_str=args.device,
    )

    print(format_console_report(result))

    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        with out_path.open("w", encoding="utf-8") as f:
            json.dump(result, f, indent=2)
        print(f"\nSaved JSON report to {out_path}")

    if args.plot:
        plot_path = save_annotated_waveform_plot(waveform, sr, result, args.plot)
        print(f"Saved annotated waveform plot to {plot_path}")


if __name__ == "__main__":
    main()
