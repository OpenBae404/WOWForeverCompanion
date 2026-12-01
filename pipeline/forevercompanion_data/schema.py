"""The provenance envelope and the confidence vocabulary (DATA_SCHEMA.md §1)."""

from __future__ import annotations

from dataclasses import dataclass, asdict

CONFIDENCE = (
    "VERIFIED",
    "HIGH_CONFIDENCE",
    "COMMUNITY_ESTIMATE",
    "UNVERIFIED",
    "CLASSIC_DERIVED",
    "OUTDATED",
    "UNAVAILABLE",
)

ENVELOPE_FIELDS = (
    "source",
    "source_url",
    "retrieved",
    "client_build",
    "phase",
    "confidence",
    "licence",
)


@dataclass(frozen=True)
class Provenance:
    source: str
    source_url: str
    retrieved: str
    client_build: str
    phase: str
    confidence: str
    licence: str

    def __post_init__(self) -> None:
        if self.confidence not in CONFIDENCE:
            raise ValueError(f"unknown confidence {self.confidence!r}")
        for f in ENVELOPE_FIELDS:
            if not getattr(self, f):
                raise ValueError(f"provenance field {f} is empty")

    def as_dict(self) -> dict:
        return asdict(self)
