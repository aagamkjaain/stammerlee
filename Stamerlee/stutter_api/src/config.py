"""Configuration loading and shared constants."""

from __future__ import annotations

from pathlib import Path
from typing import Any
import yaml

STUTTER_CLASSES: list[str] = [
    "Block",
    "Prolongation",
    "SoundRep",
    "WordRep",
    "Interjection",
]

QUALITY_TAGS: list[str] = [
    "DifficultToUnderstand",
    "Unintelligible",
    "Music",
    "NoSpeech",
    "PoorAudioQuality",
]

CLASS_COLORS: dict[str, str] = {
    "Block": "#e74c3c",        # Red
    "Prolongation": "#e67e22", # Orange
    "SoundRep": "#9b59b6",     # Purple
    "WordRep": "#3498db",      # Blue
    "Interjection": "#2ecc71", # Green
}


def load_config(config_path: str | Path = "config.yaml") -> dict[str, Any]:
    """Load YAML configuration from disk."""
    path = Path(config_path)
    if not path.exists():
        raise FileNotFoundError(f"Config file not found: {path}")
    with path.open("r", encoding="utf-8") as f:
        return yaml.safe_load(f)
