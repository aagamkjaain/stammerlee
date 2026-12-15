"""SEP-28k CSV parsing, filtering, group splitting, and class statistics."""

from __future__ import annotations

from pathlib import Path
from typing import Iterable

import numpy as np
import pandas as pd

from src.config import STUTTER_CLASSES


def clip_filename(row: pd.Series) -> str:
    """Build canonical clip filename matching Apple SEP-28k convention."""
    show = str(row["Show"]).strip()
    ep_id = str(row["EpId"]).strip()
    clip_id = str(row["ClipId"]).strip()
    return f"{show}_{ep_id}_{clip_id}.wav"


def parse_sep28k_labels(
    labels_csv: str | Path,
    classes: list[str] = STUTTER_CLASSES,
    vote_threshold: int = 2,
    drop_quality_tags: Iterable[str] = (
        "Unintelligible",
        "NoSpeech",
        "Music",
        "PoorAudioQuality",
    ),
) -> pd.DataFrame:
    """Parse SEP-28k_labels.csv into binary multi-label targets and drop noisy clips.

    A stutter class is positive if annotator votes >= `vote_threshold`.
    A clip is dropped if any tag in `drop_quality_tags` has votes >= `vote_threshold`
    (or >= 1 if the column is binary 0/1; SEP-28k uses 0-3 annotator votes, so >= 2
    drops clips where at least 2 annotators flagged the quality issue).
    """
    df = pd.read_csv(labels_csv)
    df.columns = [c.strip() for c in df.columns]

    # Normalize string IDs
    for col in ("Show", "EpId", "ClipId"):
        if col in df.columns:
            df[col] = df[col].astype(str).str.strip()

    # Drop clips flagged with poor quality / non-speech tags
    drop_mask = pd.Series(False, index=df.index)
    for tag in drop_quality_tags:
        if tag in df.columns:
            drop_mask = drop_mask | (pd.to_numeric(df[tag], errors="coerce").fillna(0) >= vote_threshold)

    initial_count = len(df)
    df = df.loc[~drop_mask].copy()
    dropped_count = initial_count - len(df)

    # Convert vote counts to binary multi-label targets
    for cls in classes:
        if cls not in df.columns:
            raise ValueError(f"Expected class column '{cls}' not found in {labels_csv}")
        votes = pd.to_numeric(df[cls], errors="coerce").fillna(0)
        df[f"label_{cls}"] = (votes >= vote_threshold).astype(int)

    df["clip_filename"] = df.apply(clip_filename, axis=1)
    df.attrs["initial_count"] = initial_count
    df.attrs["dropped_quality_count"] = dropped_count
    return df


def split_by_group(
    df: pd.DataFrame,
    group_col: str = "Show",
    val_ratio: float = 0.15,
    test_ratio: float = 0.15,
    seed: int = 42,
) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    """Split DataFrame into train/val/test without group leakage (by Show or EpId).

    Uses greedy bin-packing by group size so that split proportions are close to
    (1 - val_ratio - test_ratio, val_ratio, test_ratio) while keeping every
    group strictly in a single split.
    """
    if group_col not in df.columns:
        raise ValueError(f"Group column '{group_col}' not found in DataFrame.")

    rng = np.random.default_rng(seed)
    group_sizes = df.groupby(group_col).size().reset_index(name="count")
    # Shuffle groups with equal/similar sizes deterministically, then sort descending
    perm = rng.permutation(len(group_sizes))
    group_sizes = group_sizes.iloc[perm].sort_values("count", ascending=False).reset_index(drop=True)

    total = len(df)
    targets = {
        "train": total * (1.0 - val_ratio - test_ratio),
        "val": total * val_ratio,
        "test": total * test_ratio,
    }
    counts = {"train": 0, "val": 0, "test": 0}
    group_to_split: dict[str, str] = {}

    for _, row in group_sizes.iterrows():
        grp = row[group_col]
        cnt = int(row["count"])
        # Assign to the split with the largest relative deficit
        best_split = max(
            counts.keys(),
            key=lambda s: (targets[s] - counts[s]) / max(targets[s], 1.0),
        )
        group_to_split[grp] = best_split
        counts[best_split] += cnt

    splits = df[group_col].map(group_to_split)
    train_df = df.loc[splits == "train"].reset_index(drop=True)
    val_df = df.loc[splits == "val"].reset_index(drop=True)
    test_df = df.loc[splits == "test"].reset_index(drop=True)
    return train_df, val_df, test_df


def compute_class_distribution(
    df: pd.DataFrame,
    classes: list[str] = STUTTER_CLASSES,
) -> dict[str, dict[str, float]]:
    """Return positive count, negative count, positive rate, and pos_weight per class."""
    total = max(len(df), 1)
    stats: dict[str, dict[str, float]] = {}
    for cls in classes:
        col = f"label_{cls}"
        pos = int(df[col].sum()) if col in df.columns else 0
        neg = len(df) - pos
        pos_weight = float(neg / max(pos, 1))
        stats[cls] = {
            "positive": pos,
            "negative": neg,
            "positive_pct": round(100.0 * pos / total, 2),
            "pos_weight": round(pos_weight, 3),
        }
    return stats
