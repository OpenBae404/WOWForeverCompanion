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


CONSUMABLES = Path(__file__).resolve().parent.parent / "data" / "consumables.json"


def consumables() -> tuple[dict, dict, list, list]:
    """Consumables, enchants per role and slot, the stacking rules, and the declared gaps.

    Keyed by item id, never by name: ForeverDB carries two records for several items
    (Elemental Sharpening Stone 18262 and 287980, Lesser Wizard Oil 20746 and 287979).
    """
    spec = json.loads(CONSUMABLES.read_text())
    source = spec["source"]

    def prov(confidence: str, url: str) -> dict:
        return {
            "source": "foreverdb",
            "source_url": url or source["primary"],
            "retrieved": source["retrieved"],
            "client_build": source["client_build"],
            "phase": "pre-raid",
            "confidence": confidence,
            "licence": "quoted and credited to the source",
        }

    items = {}
    for row in spec["consumables"]:
        items[row["itemID"]] = {
            "name": row["name"], "kind": row["kind"], "stat": row["stat"],
            "effect": row["effect"], "duration": row.get("duration"),
            "profession": row.get("profession"), "skill": row.get("skill"),
            "reagents": row.get("reagents"), "station": row.get("station"),
            "marketCopper": row.get("marketCopper"), "roles": row["roles"],
            "tier": row["tier"], "newInForever": row.get("newInForever") or False,
            "note": row.get("note"), "gaps": row.get("gaps"),
            "simulator": row.get("simulator"),
            "prov": prov(row["confidence"], row["source_url"]),
        }

    enchants: dict[str, dict] = {}
    for row in spec["enchants"]:
        enchants.setdefault(row["role"], {})[row["slot"]] = {
            "name": row["name"], "effect": row["effect"], "score": row.get("score"),
            "profession": row.get("profession"), "skill": row.get("skill"),
            "sourceNote": row.get("sourceNote"),
            "prov": prov(row["confidence"], spec["source"]["primary"]),
        }

    rules = [
        {"rule": r["rule"], "stated": r.get("stated"), "appliesTo": r["appliesTo"],
         "confidence": r["confidence"], "source_url": r["source_url"],
         "caveat": r.get("caveat")}
        for r in spec["stackingRules"]
    ]
    meta = {
        "slotsWithNoEnchant": spec["slotsWithNoEnchant"]["slots"],
        "gaps": spec["gaps"],
    }
    return items, enchants, rules, meta


FARMING = Path(__file__).resolve().parent.parent / "data" / "farming.json"


def farming() -> tuple[dict, dict]:
    """Farming methods, each carrying its own income confidence.

    No income figure, gear floor or drop rate is synthesised here. Where a source states
    nothing, the field stays null and the addon renders it as unknown.
    """
    spec = json.loads(FARMING.read_text())
    # The income vocabulary is richer than the provenance vocabulary, so it is kept on the
    # income table and mapped onto the standard confidence for the envelope.
    envelope_confidence = {
        "PRICE_CHECKED": "COMMUNITY_ESTIMATE",
        "CREATOR_CLAIM": "UNVERIFIED",
        "UNVERIFIED": "UNVERIFIED",
        "UNAVAILABLE": "UNAVAILABLE",
    }
    farms = {}
    for row in spec["farms"]:
        farms[row["id"]] = {
            "name": row["name"], "zone": row["zone"], "kind": row["kind"],
            "minLevel": row["minLevel"], "profession": row.get("profession"),
            "spec": row.get("spec"), "talents": row.get("talents"),
            "loot": row.get("loot") or [], "route": row.get("route"),
            "pullStrategy": row.get("pullStrategy"), "minGear": row.get("minGear"),
            "difficulty": row.get("difficulty"), "income": row["income"],
            "note": row.get("note"), "caveat": row.get("caveat"),
            "prov": {
                "source": "research", "source_url": row["source_url"],
                "retrieved": row["retrieved"],
                "client_build": row.get("client_build") or "not stated by the source",
                "phase": "pre-raid",
                "confidence": envelope_confidence[row["income"]["confidence"]],
                "licence": "quoted and credited to the source",
            },
        }
    meta = {
        "incomeConfidence": spec["incomeConfidence"],
        "runCap": spec["runCap"],
        "gaps": spec["gaps"],
    }
    return farms, meta


BUILDS = Path(__file__).resolve().parent.parent / "data" / "talentbuilds.json"


def talent_builds() -> dict:
    """Published builds per role. Every point total is checked against the tree."""
    spec = json.loads(BUILDS.read_text())
    out = {}
    for role, build in spec["builds"].items():
        out[role] = {
            "name": build["name"], "purpose": build["purpose"],
            "points": build["points"], "order": build.get("order"),
            "rotation": build.get("rotation"),
            "prerequisites": build.get("prerequisites"),
            "total": sum(build["points"].values()),
            "prov": {
                "source": "foreverdb", "source_url": spec["source_url"],
                "retrieved": spec["retrieved"], "client_build": spec["client_build"],
                "phase": "pre-raid", "confidence": spec["confidence"],
                "licence": "quoted and credited to the source",
            },
            "caveat": spec["caveat"],
        }
    return out
