"""Swappable pretrained speech encoder + mean-pooled multi-label classifier.

Wraps any Hugging Face ``AutoModel`` speech backbone (Wav2Vec2, WavLM, HuBERT),
applies masked temporal mean pooling over ``last_hidden_state``, and projects to
multi-label stutter logits (trained with BCEWithLogitsLoss).
"""

from __future__ import annotations

from pathlib import Path
from typing import Any
import urllib.request

import torch
import torch.nn as nn
from transformers import AutoConfig, AutoModel

from src.config import STUTTER_CLASSES


class StutterClassifier(nn.Module):
    """Fine-tunable speech encoder (Wav2Vec2 / WavLM / HuBERT) with multi-label head."""

    def __init__(
        self,
        encoder_name: str = "facebook/wav2vec2-base",
        num_classes: int = len(STUTTER_CLASSES),
        hidden_dim: int = 256,
        dropout: float = 0.2,
        freeze_feature_extractor: bool = True,
        pretrained: bool = True,
    ) -> None:
        super().__init__()
        self.encoder_name = encoder_name
        self.num_classes = num_classes
        self.hidden_dim = hidden_dim
        self.dropout_p = dropout

        if pretrained:
            self.encoder = AutoModel.from_pretrained(encoder_name)
        else:
            # Build architecture from config without downloading weights (e.g. before load_state_dict).
            cfg = AutoConfig.from_pretrained(encoder_name)
            self.encoder = AutoModel.from_config(cfg)

        # Optionally freeze the CNN feature extractor to stabilize fine-tuning and cut memory.
        if freeze_feature_extractor and hasattr(self.encoder, "freeze_feature_encoder"):
            self.encoder.freeze_feature_encoder()
        elif freeze_feature_extractor and hasattr(self.encoder, "feature_extractor"):
            for param in self.encoder.feature_extractor.parameters():
                param.requires_grad = False

        encoder_dim = self.encoder.config.hidden_size
        self.classifier = nn.Sequential(
            nn.LayerNorm(encoder_dim),
            nn.Dropout(dropout),
            nn.Linear(encoder_dim, hidden_dim),
            nn.GELU(),
            nn.Dropout(dropout),
            nn.Linear(hidden_dim, num_classes),
        )

    def forward(
        self,
        input_values: torch.Tensor,
        attention_mask: torch.Tensor | None = None,
    ) -> torch.Tensor:
        """Forward pass returning raw logits of shape ``(batch_size, num_classes)``.

        Args:
            input_values: 16 kHz mono waveform tensor of shape ``(batch_size, num_samples)``.
            attention_mask: Optional sample-level mask of shape ``(batch_size, num_samples)``.
        """
        outputs = self.encoder(input_values=input_values, attention_mask=attention_mask)
        hidden = outputs.last_hidden_state  # (B, T, D)

        if attention_mask is not None and hasattr(self.encoder, "_get_feature_vector_attention_mask"):
            # Downsample sample-level mask to match CNN encoder frame length T.
            feat_mask = self.encoder._get_feature_vector_attention_mask(
                hidden.shape[1], attention_mask
            )
            mask = feat_mask.unsqueeze(-1).to(hidden.dtype)  # (B, T, 1)
            pooled = (hidden * mask).sum(dim=1) / mask.sum(dim=1).clamp(min=1e-6)
        else:
            pooled = hidden.mean(dim=1)  # (B, D)

        return self.classifier(pooled)


def save_checkpoint(
    path: str | Path,
    model: StutterClassifier,
    classes: list[str],
    epoch: int,
    val_macro_f1: float,
    extra: dict[str, Any] | None = None,
) -> None:
    """Save model weights and architecture metadata to disk."""
    out = Path(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "model_state_dict": model.state_dict(),
        "encoder_name": model.encoder_name,
        "num_classes": model.num_classes,
        "hidden_dim": model.hidden_dim,
        "dropout": model.dropout_p,
        "classes": classes,
        "epoch": epoch,
        "val_macro_f1": val_macro_f1,
        "extra": extra or {},
    }
    torch.save(payload, out)


DEFAULT_BEST_RELEASE_URL = (
    "https://github.com/aagamkjaain/dataset/releases/download/v1.0.0/best.pt"
)


def load_checkpoint(
    path: str | Path,
    device: str | torch.device = "cpu",
    pretrained_encoder: bool = False,
) -> tuple[StutterClassifier, dict[str, Any]]:
    """Load StutterClassifier from a saved checkpoint (auto-downloading best.pt if missing)."""
    # Auto-download default best.pt release weights if absent on disk.
    ckpt_path = Path(path)
    if not ckpt_path.exists() and ckpt_path.name == "best.pt":
        ckpt_path.parent.mkdir(parents=True, exist_ok=True)
        print(f"Checkpoint not found locally; downloading {DEFAULT_BEST_RELEASE_URL} -> {ckpt_path} ...")
        urllib.request.urlretrieve(DEFAULT_BEST_RELEASE_URL, ckpt_path)

    # weights_only=False is required because the checkpoint stores metadata dicts alongside tensors.
    ckpt = torch.load(ckpt_path, map_location=device, weights_only=False)
    model = StutterClassifier(
        encoder_name=ckpt["encoder_name"],
        num_classes=ckpt.get("num_classes", len(ckpt.get("classes", STUTTER_CLASSES))),
        hidden_dim=ckpt.get("hidden_dim", 256),
        dropout=ckpt.get("dropout", 0.2),
        freeze_feature_extractor=False,
        pretrained=pretrained_encoder,
    )
    model.load_state_dict(ckpt["model_state_dict"])
    model.to(device)
    model.eval()
    return model, ckpt
