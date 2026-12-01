"""Stat priorities -> comparable weights, without inventing any magnitude.

A guide gives an *ordering* ("Healing Power, Spirit, Intellect, mp5, Crit, Stamina"), not
weights. Turning an ordering into a score needs two numbers per stat:

  rank factor   declared in pipeline/data/statpriorities.json, disclosed in the UI, editable
                by the user. This is the only judgement in the chain.
  stat scale    the median magnitude of that stat among comparable items in the dataset.
                Measured, not chosen.

score(item) = sum over stats of rankFactor[stat] * value[stat] / scale[stat][band]

Dividing by the observed magnitude is what makes "1 hit" and "50 healing power" comparable
without anyone guessing an exchange rate. The method and its limits are in THEORYCRAFTING.md.
"""

from __future__ import annotations

import json
import statistics
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data" / "statpriorities.json"
BAND_SIZE = 10
MAX_LEVEL = 60


def load() -> dict:
    return json.loads(DATA.read_text())


def band(level: int) -> int:
    return min(level, MAX_LEVEL) // BAND_SIZE * BAND_SIZE


def scales(items: dict) -> dict:
    """band -> stat -> median magnitude among items in that band that carry the stat.

    `armor` is folded in as a stat so armour pieces are comparable with stat pieces.
    A band with fewer than 5 observations of a stat falls back to the nearest lower band
    that has one; if none does, the stat is absent and the gear engine must skip it.
    """
    buckets: dict[int, dict[str, list[float]]] = {}
    for rec in items.values():
        b = band(rec.get("reqLevel") or rec.get("ilvl") or 0)
        bucket = buckets.setdefault(b, {})
        values = dict(rec.get("stats") or {})
        if rec.get("armor"):
            values["armor"] = rec["armor"]
        for stat, value in values.items():
            if value:
                bucket.setdefault(stat, []).append(abs(float(value)))

    out: dict[int, dict[str, float]] = {}
    for b in sorted(buckets):
        out[b] = {}
        for stat, values in sorted(buckets[b].items()):
            if len(values) >= 5:
                out[b][stat] = round(statistics.median(values), 3)

    # fill sparse bands downwards, then upwards, so every band can score every known stat
    known = sorted({s for row in out.values() for s in row})
    bands = sorted(out)
    for stat in known:
        last = None
        for b in bands:
            if stat in out[b]:
                last = out[b][stat]
            elif last is not None:
                out[b][stat] = last
        last = None
        for b in reversed(bands):
            if stat in out[b]:
                last = out[b][stat]
            elif last is not None:
                out[b][stat] = last
    return out


def weights(spec: dict) -> dict:
    """profile id -> {role, label, factors{stat: rankFactor}, provenance fields}."""
    factors = spec["rankFactors"]
    out: dict[str, dict] = {}
    for profile in spec["profiles"]:
        ordering = profile["priority"]
        out[profile["id"]] = {
            "role": profile["role"],
            "label": profile["label"],
            "classID": profile["classID"],
            "scope": profile["scope"],
            "method": spec["method"],
            "factors": {
                stat: factors[i] if i < len(factors) else factors[-1]
                for i, stat in enumerate(ordering)
            },
            "notes": profile["notes"],
            "caveat": profile["source_caveat"],
            "prov": {
                "source": profile["source"],
                "source_url": profile["source_url"] or "none",
                "retrieved": profile["retrieved"],
                "client_build": profile["client_build"],
                "phase": "pre-raid",
                "confidence": profile["confidence"],
                "licence": "quoted stat ordering, credited to the source",
            },
        }
    return out
