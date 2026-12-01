"""Source rows -> canonical records carrying the provenance envelope (DATA_SCHEMA.md)."""

from __future__ import annotations

from .schema import Provenance
from .sources import gblaku

# Content phases. `current` is the phase the dataset is built for; anything later is not
# obtainable yet and the gear engine must exclude it from "available now" (brief §17).
PHASES = [
    {"id": "pre-raid", "name": "Launch / pre-raid", "opens": "2026-11-04"},
    {"id": "raid-1", "name": "First raid tier", "opens": "2026-12-09"},
]
CURRENT_PHASE = "pre-raid"

SOURCE_KINDS = {"drop", "vendor", "quest", "crafted", "container", "object"}


def _prov(build: str, retrieved: str, confidence: str) -> dict:
    return Provenance(
        source=gblaku.SOURCE,
        source_url=gblaku.BASE,
        retrieved=retrieved,
        client_build=build,
        phase=CURRENT_PHASE,
        confidence=confidence,
        licence=gblaku.LICENCE,
    ).as_dict()


def _stats(row: dict) -> dict:
    return {k: row[k] for k in gblaku.STAT_COLUMNS if row.get(k)}


def items(rows, build: str, retrieved: str) -> tuple[dict, dict]:
    """Split into (forever_sourced, classic_derived) keyed by item id.

    `estimated = 1` means the live client still hides the item's stats and the source filled
    them from vmangos' Classic data. Those never mix with client-sourced rows.
    """
    forever: dict[int, dict] = {}
    classic: dict[int, dict] = {}
    for row in rows:
        is_classic = bool(row.get("estimated"))
        rec = {
            "id": row["id"],
            "name": row["name"],
            "quality": row["quality"],
            "ilvl": row["item_level"],
            "reqLevel": row["required_level"] or 0,
            "itemClass": row["item_class"],
            "subclass": row["subclass"],
            "slot": row["slot"],
            "invType": row["inventory_type"],
            "classMask": row["class_mask"] if row["class_mask"] is not None else -1,
            "unique": bool(row.get("is_unique")),
            "binding": row.get("bonding") or None,
            "armor": row.get("armor") or None,
            "speed": row.get("speed") or None,
            "minDmg": row.get("min_damage") or None,
            "maxDmg": row.get("max_damage") or None,
            "dps": row.get("dps") or None,
            "dpsApprox": bool(row.get("dps_approx")),
            "setID": row.get("item_set") or None,
            "reqRep": row.get("required_reputation") or None,
            "sell": row.get("sell_price_copper") or None,
            "buy": row.get("buy_price_copper") or None,
            "effects": row.get("effects") or None,
            "stats": _stats(row),
            "prov": _prov(
                build, retrieved, "CLASSIC_DERIVED" if is_classic else "HIGH_CONFIDENCE"
            ),
        }
        (classic if is_classic else forever)[rec["id"]] = rec
    return forever, classic


def sources(rows, build: str, retrieved: str) -> dict:
    """item id -> list of acquisition records."""
    out: dict[int, list] = {}
    for row in rows:
        kind = row["kind"]
        if kind not in SOURCE_KINDS:
            continue
        chance = row.get("chance")
        rec = {
            "kind": kind,
            "sourceID": row.get("source_id") or None,
            "name": row.get("name") or None,
            "zone": row.get("zone") or None,
            "minLevel": row.get("min_level") or None,
            "maxLevel": row.get("max_level") or None,
            "extra": row.get("extra") or None,
            # A drop chance from a Classic world database is a community estimate, never a
            # measured Forever figure. Absent stays absent: no fabricated 0.
            "chance": chance if chance else None,
            "prov": _prov(
                build,
                retrieved,
                "COMMUNITY_ESTIMATE" if chance else "HIGH_CONFIDENCE",
            ),
        }
        out.setdefault(row["item_id"], []).append(rec)
    return out
