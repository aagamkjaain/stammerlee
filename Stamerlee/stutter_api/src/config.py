"""Configuration loading and shared constants for stutter classes, quality tags, and plot colors."""

from __future__ import annotations

from pathlib import Path
from typing import Any
import yaml

# Canonical multi-label stutter event classes predicted by StutterClassifier.
STUTTER_CLASSES: list[str] = [
    "Block",
    "Prolongation",
    "SoundRep",
    "WordRep",
    "Interjection",
]

# Dataset clip-level quality/exclusion annotations (used during training/curation).
QUALITY_TAGS: list[str] = [
    "DifficultToUnderstand",
    "Unintelligible",
    "Music",
    "NoSpeech",
    "PoorAudioQuality",
]

# Hex colors used when rendering annotated waveform plots.
CLASS_COLORS: dict[str, str] = {
    "Block": "#e74c3c",        # Red
    "Prolongation": "#e67e22", # Orange
    "SoundRep": "#9b59b6",     # Purple
    "WordRep": "#3498db",      # Blue
    "Interjection": "#2ecc71", # Green
}


def load_config(config_path: str | Path = "config.yaml") -> dict[str, Any]:
    """Load and parse YAML configuration from disk, raising FileNotFoundError if missing."""
    path = Path(config_path)
    if not path.exists():
        raise FileNotFoundError(f"Config file not found: {path}")
    with path.open("r", encoding="utf-8") as f:
        return yaml.safe_load(f)
