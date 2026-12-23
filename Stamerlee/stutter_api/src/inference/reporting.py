"""Output formatting: JSON payload, human-readable console report, and waveform plot."""

from __future__ import annotations

from collections import Counter
from pathlib import Path
from typing import Any

import numpy as np

from src.config import CLASS_COLORS


def build_result_payload(
    audio_path: str | Path,
    duration_sec: float,
    events: list[dict[str, Any]],
    transcript: list[dict[str, Any]],
) -> dict[str, Any]:
    """Build the structured JSON output matching the project specification."""
    by_type = dict(Counter(ev["type"] for ev in events))
    # Guard against zero-duration inputs when computing events-per-minute.
    duration_min = max(duration_sec / 60.0, 1e-6)
    stutter_rate_per_min = round(len(events) / duration_min, 1)

    return {
        "file": Path(audio_path).name,
        "duration_sec": round(float(duration_sec), 2),
        "summary": {
            "stutter_events": len(events),
            "stutter_rate_per_min": stutter_rate_per_min,
            "by_type": by_type,
        },
        "events": events,
        "transcript": transcript,
    }


def format_console_report(result: dict[str, Any]) -> str:
    """Format a human-readable summary and event-by-event report."""
    summary = result["summary"]
    lines = [
        f"=== Stutter Analysis Report: {result['file']} ===",
        f"Duration: {result['duration_sec']:.2f}s | "
        f"Events: {summary['stutter_events']} | "
        f"Rate: {summary['stutter_rate_per_min']:.1f} events/min",
        f"By Type: {summary['by_type'] or 'None detected'}",
        "",
        "Detected Events:",
    ]

    if not result["events"]:
        lines.append("  (No stutter events detected)")
    else:
        for idx, ev in enumerate(result["events"], start=1):
            words_str = " ".join(w["word"] for w in ev.get("words", []))
            if words_str:
                detail = f'words="{words_str}"'
            else:
                nearest = ev.get("nearest_words", {})
                prev_w = nearest.get("prev", {}).get("word") if nearest.get("prev") else None
                next_w = nearest.get("next", {}).get("word") if nearest.get("next") else None
                detail = f"words=[] (between prev={prev_w!r}, next={next_w!r})"

            lines.append(
                f"  {idx:2d}. [{ev['start_sec']:6.2f}s - {ev['end_sec']:6.2f}s] "
                f"{ev['type']:<13s} conf={ev['confidence']:.2f} | {detail}"
            )

    transcript_text = " ".join(w["word"] for w in result.get("transcript", []))
    lines.extend(["", "Transcript:", f"  {transcript_text or '(empty)'}"])
    return "\n".join(lines)


def save_annotated_waveform_plot(
    waveform: np.ndarray,
    sample_rate: int,
    result: dict[str, Any],
    output_path: str | Path,
) -> Path:
    """Save an annotated waveform plot with color-coded stutter regions and word labels."""
    import matplotlib

    # Force headless Agg backend so plotting works inside API/Docker servers without a display.
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Patch

    out = Path(output_path)
    out.parent.mkdir(parents=True, exist_ok=True)

    times = np.arange(len(waveform), dtype=np.float32) / sample_rate
    fig, ax = plt.subplots(figsize=(14, 4.5), dpi=150)

    # Downsample waveform to <= ~20k points for fast rendering on long recordings.
    step = max(1, len(waveform) // 20000)
    ax.plot(times[::step], waveform[::step], color="#34495e", linewidth=0.5, alpha=0.8)

    seen_types: set[str] = set()
    for ev in result.get("events", []):
        ev_type = ev["type"]
        color = CLASS_COLORS.get(ev_type, "#95a5a6")
        seen_types.add(ev_type)
        ax.axvspan(ev["start_sec"], ev["end_sec"], color=color, alpha=0.30)

        label_words = " ".join(w["word"] for w in ev.get("words", []))
        label = f"{ev_type}" + (f": {label_words}" if label_words else "")
        mid_x = 0.5 * (ev["start_sec"] + ev["end_sec"])
        ax.text(
            mid_x,
            0.88,
            label,
            transform=ax.get_xaxis_transform(),
            ha="center",
            va="top",
            fontsize=7.5,
            rotation=20,
            bbox={"boxstyle": "round,pad=0.2", "facecolor": color, "alpha": 0.75, "edgecolor": "none"},
            color="white",
        )

    ax.set_title(f"Stutter Detection — {result['file']} ({result['duration_sec']:.1f}s)")
    ax.set_xlabel("Time (seconds)")
    ax.set_ylabel("Amplitude")
    ax.set_xlim(0, max(result["duration_sec"], 0.1))
    ax.set_ylim(-1.05, 1.05)

    if seen_types:
        handles = [
            Patch(facecolor=CLASS_COLORS.get(t, "#95a5a6"), alpha=0.5, label=t)
            for t in sorted(seen_types)
        ]
        ax.legend(handles=handles, loc="lower right", ncol=len(handles), fontsize=8)

    plt.tight_layout()
    fig.savefig(out)
    plt.close(fig)
    return out
