"""Stat profiles -> emitted scoring profiles. Two methods, and the difference is recorded.

published-weights
    The source gives numeric per-point weights. They are used as given:
    score = sum(weight[stat] * value[stat]). Nothing of ours enters the arithmetic.

stat-ordering
    The source gives only an ordering. A declared rank factor is divided by the stat's
    measured median magnitude among comparable items, which is what makes "1 hit" and
    "50 healing power" comparable without inventing an exchange rate. Strictly weaker
    evidence; the emitted profile says so and the UI repeats it.

Every profile carries the level range its source covers. The engine refuses to score outside
it (REVIEW_FINDINGS F001). Ranges that nothing covers are emitted as declared gaps, so the UI
can say "no in-scope profile" instead of quietly using the wrong one.
"""

from __future__ import annotations

import json
import statistics
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data" / "statprofiles.json"
BAND_SIZE = 10
MAX_LEVEL = 60
PUBLISHED = "published-weights"
ORDERING = "stat-ordering"


def load() -> dict:
    return json.loads(DATA.read_text())


def band(level: int) -> int:
    return min(level, MAX_LEVEL) // BAND_SIZE * BAND_SIZE


def scales(items: dict) -> dict:
    """band -> stat -> median magnitude among items in that band carrying the stat.

    Only the ordering method needs these. `armor` is folded in as a stat so armour pieces
    compare with stat pieces. A band with fewer than 5 observations of a stat inherits the
    nearest band that has one; a stat nothing observes is absent, and the engine skips it.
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
        out[b] = {
            stat: round(statistics.median(values), 3)
            for stat, values in sorted(buckets[b].items())
            if len(values) >= 5
        }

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


def _map_stats(names: dict, source_keys) -> tuple[dict, list[str]]:
    """Source wording -> dataset keys. Returns (mapped, unrecognised)."""
    mapped, unknown = {}, []
    for key in source_keys:
        dataset_key = names.get(key.lower())
        if dataset_key:
            mapped[key] = dataset_key
        else:
            unknown.append(key)
    return mapped, unknown


def profiles(spec: dict) -> dict:
    """profile id -> emitted record."""
    names = {k: v for k, v in spec["statNames"].items() if not k.startswith("_")}
    factors = spec["rankFactors"]
    out: dict[str, dict] = {}

    for profile in spec["profiles"]:
        method = profile["method"]
        if method == PUBLISHED:
            mapped, unknown = _map_stats(names, profile["weights"])
            if unknown:
                raise ValueError(f"{profile['id']}: unmapped stat names {unknown}")
            weights = {mapped[k]: v for k, v in profile["weights"].items()}
        elif method == ORDERING:
            mapped, unknown = _map_stats(names, profile["priority"])
            if unknown:
                raise ValueError(f"{profile['id']}: unmapped stat names {unknown}")
            weights = {
                mapped[stat]: factors[min(i, len(factors) - 1)]
                for i, stat in enumerate(profile["priority"])
            }
        else:
            raise ValueError(f"{profile['id']}: unknown method {method!r}")

        record = {
            "role": profile["role"],
            "label": profile["label"],
            "classID": profile["classID"],
            "method": method,
            "minLevel": profile["levels"]["min"],
            "maxLevel": profile["levels"]["max"],
            "scope": profile["scope"],
            "weights": weights,
            "quoted": profile["quoted"],
            "unmapped": profile.get("unmapped") or {},
            "notes": profile["notes"],
            "caveat": profile["source_caveat"],
            "prov": {
                "source": profile["source"],
                "source_url": profile["source_url"],
                "retrieved": profile["retrieved"],
                "client_build": profile["client_build"],
                "phase": "pre-raid",
                "confidence": profile["confidence"],
                "licence": "stat weights quoted and credited to the source",
            },
        }
        if profile.get("bearArmorMultiplier"):
            record["bearArmorMultiplier"] = profile["bearArmorMultiplier"]
        out[profile["id"]] = record
    return out


def gaps(spec: dict) -> list[dict]:
    """Level ranges and roles nothing published covers. Emitted so the UI can name them."""
    return [
        {
            "id": gap["id"],
            "role": gap["role"],
            "minLevel": gap["levels"]["min"],
            "maxLevel": gap["levels"]["max"],
            "reason": gap["reason"],
        }
        for gap in spec["gaps"]
    ]


TALENTS = Path(__file__).resolve().parent.parent / "data" / "talents.json"


def talents() -> dict:
    """The verified talent tree, keyed by class id, ready to emit.

    Read from a live client dump, not guessed. Forever puts all three Druid specs in ONE
    Traits tree, so a role can never be inferred from a tree name — node id and spell id are
    the stable identifiers, and the spec grouping comes from the node's own x position.
    """
    spec = json.loads(TALENTS.read_text())
    out = {}
    for class_id, entry in spec["classes"].items():
        nodes = {}
        by_spell = {}
        for node in entry["nodes"]:
            nodes[node["nodeID"]] = {
                "spellID": node["spellID"],
                "spec": node["spec"],
                "tier": node["tier"],
                "maxRanks": node["maxRanks"],
                "name": node["name"],
            }
            if node["spellID"]:
                by_spell[node["spellID"]] = node["nodeID"]
        out[int(class_id)] = {
            "class": entry["class"],
            "treeID": entry["treeID"],
            "configType": entry["configType"],
            "maxPoints": entry["maxPoints"],
            "specs": entry["specs"],
            "nodes": nodes,
            "bySpell": by_spell,
            "prov": {
                "source": spec["source"]["method"],
                "source_url": spec["source"]["englishNames"],
                "retrieved": spec["source"]["collected"],
                "client_build": f"1.60.1.{spec['source']['clientBuild']}",
                "phase": "pre-raid",
                "confidence": spec["source"]["confidence"],
                "licence": "talent structure read from the user's own client",
            },
        }
    keystones = {}
    for key, value in spec["roleKeystones"].items():
        if key.startswith("_") or not isinstance(value, dict):
            continue
        keystones[key] = {
            "names": value["names"],
            "note": value["note"],
            "confidence": spec["roleKeystones"]["confidence"],
            "source_url": spec["roleKeystones"]["source_url"],
            "retrieved": spec["roleKeystones"]["retrieved"],
        }
    return out, keystones
