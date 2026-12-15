"""PyTorch Dataset and audio augmentations for 3-second stutter clips."""

from __future__ import annotations

from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
import torch
from torch.utils.data import Dataset

from src.config import STUTTER_CLASSES
from src.data.audio_utils import load_audio_ffmpeg, pad_or_crop


class StutterClipDataset(Dataset):
    """Dataset of 3-second 16 kHz mono audio clips with 5-class multi-label targets."""

    def __init__(
        self,
        manifest_df: pd.DataFrame,
        classes: list[str] = STUTTER_CLASSES,
        sample_rate: int = 16000,
        clip_duration_sec: float = 3.0,
        augment: bool = False,
        aug_cfg: dict[str, Any] | None = None,
        seed: int = 42,
    ) -> None:
        self.df = manifest_df.reset_index(drop=True)
        self.classes = classes
        self.sample_rate = sample_rate
        self.target_samples = int(round(sample_rate * clip_duration_sec))
        self.augment = augment
        self.aug_cfg = aug_cfg or {}
        self.rng = np.random.default_rng(seed)

        self.label_cols = [f"label_{c}" for c in self.classes]
        self.labels = self.df[self.label_cols].values.astype(np.float32)
        self.paths = [Path(p) for p in self.df["audio_path"].tolist()]

    def __len__(self) -> int:
        return len(self.df)

    def _apply_augmentations(self, wav: np.ndarray) -> np.ndarray:
        """Apply light noise, gain, speed perturbation (±5%), and SpecAugment-style time masking."""
        cfg = self.aug_cfg

        # 1. Speed perturbation (±5%)
        if self.rng.random() < cfg.get("speed_prob", 0.3):
            rate = float(self.rng.uniform(cfg.get("speed_min", 0.95), cfg.get("speed_max", 1.05)))
            if abs(rate - 1.0) > 1e-3:
                old_len = len(wav)
                new_len = max(1, int(round(old_len / rate)))
                x_old = np.linspace(0.0, 1.0, old_len, endpoint=False)
                x_new = np.linspace(0.0, 1.0, new_len, endpoint=False)
                wav = np.interp(x_new, x_old, wav).astype(np.float32)
                wav = pad_or_crop(wav, self.target_samples)

        # 2. Random gain (dB)
        if self.rng.random() < cfg.get("gain_prob", 0.5):
            gain_db = float(self.rng.uniform(cfg.get("gain_db_min", -6.0), cfg.get("gain_db_max", 6.0)))
            wav = wav * (10.0 ** (gain_db / 20.0))

        # 3. Light additive Gaussian noise at target SNR
        if self.rng.random() < cfg.get("noise_prob", 0.5):
            rms = float(np.sqrt(np.mean(wav ** 2) + 1e-9))
            snr_db = float(self.rng.uniform(cfg.get("noise_snr_db_min", 15.0), cfg.get("noise_snr_db_max", 30.0)))
            noise_rms = rms / (10.0 ** (snr_db / 20.0))
            noise = self.rng.normal(0.0, noise_rms, size=wav.shape).astype(np.float32)
            wav = wav + noise

        # 4. SpecAugment-style time masking (zero out 1-2 short time spans)
        if self.rng.random() < cfg.get("spec_augment_prob", 0.5):
            max_frames = int(cfg.get("time_mask_max_frames", 15))
            # 1 frame ~= 20 ms at wav2vec2 stride (320 samples @ 16 kHz)
            frame_samples = int(0.02 * self.sample_rate)
            num_masks = int(self.rng.integers(1, 3))
            for _ in range(num_masks):
                width = int(self.rng.integers(1, max(2, max_frames))) * frame_samples
                if width < len(wav):
                    start = int(self.rng.integers(0, len(wav) - width))
                    wav[start : start + width] = 0.0

        return np.clip(wav, -1.0, 1.0).astype(np.float32)

    def __getitem__(self, idx: int) -> dict[str, torch.Tensor]:
        wav = load_audio_ffmpeg(self.paths[idx], target_sr=self.sample_rate)
        wav = pad_or_crop(wav, self.target_samples)

        # Peak-normalize gently if non-silent
        peak = float(np.max(np.abs(wav)))
        if peak > 1e-4:
            wav = wav / max(peak, 1.0)

        if self.augment:
            wav = self._apply_augmentations(wav)

        return {
            "input_values": torch.from_numpy(wav).float(),
            "labels": torch.from_numpy(self.labels[idx]).float(),
        }
