"""Source rows -> canonical records carrying the provenance envelope (DATA_SCHEMA.md)."""

from __future__ import annotations

import json
from pathlib import Path

from .schema import Provenance
from .sources import gblaku

INSTANCES = json.loads((Path(__file__).resolve().parent.parent / "data" / "instances.json")
                       .read_text())

# Content phases. `current` is the phase the dataset is built for; anything later is not
# obtainable yet and the gear engine must exclude it from "available now" (brief §17).
PHASES = [
    {"id": "pre-raid", "name": "Launch / pre-raid", "opens": "2026-11-04"},
    {"id": "raid-1", "name": "First raid tier", "opens": "2026-12-09"},
]
CURRENT_PHASE = "pre-raid"
# Not a phase: a marker for content we cannot place. Carried through so the addon can say
# "unknown" instead of treating it as available (review finding F011).
UNKNOWN_PHASE = "unknown"
VALID_PHASES = {p["id"] for p in PHASES} | {UNKNOWN_PHASE}

SOURCE_KINDS = {"drop", "vendor", "quest", "crafted", "container", "object"}
FACTIONS = {"Alliance", "Horde", "Both", "unknown"}
GATES = {"faction", "open", "unknown"}

# Which acquisition kinds a faction restriction can actually gate.
#
# `npcs.friendly_to` records which faction an NPC is FRIENDLY TO. That decides whether you can
# trade with a vendor; it says nothing about whether you can kill something and loot it.
# Verified against the dataset (review finding F018): every hostile boss — Herod, Ebonroc,
# Ragnaros, Onyxia, Baron Rivendare, Battleguard Sartura — has `friendly_to = NULL`, while the
# drop sources that do carry a side are NPCs like Sentinel Amarassan, which a Horde player can
# kill precisely because it is Alliance-friendly. Treating that as "Horde cannot have this"
# inverted the meaning.
FACTION_GATED_KINDS = {"vendor"}          # you cannot trade with someone hostile to you
OPEN_KINDS = {"drop", "container", "object", "crafted"}  # anyone can kill, open or craft


def _prov(build: str, retrieved: str, confidence: str, phase: str = CURRENT_PHASE) -> dict:
    return Provenance(
        source=gblaku.SOURCE,
        source_url=gblaku.BASE,
        retrieved=retrieved,
        client_build=build,
        phase=phase,
        confidence=confidence,
        licence=gblaku.LICENCE,
    ).as_dict()


def phase_for_source(kind: str, zone: str | None) -> tuple[str, str]:
    """Which content phase an acquisition row belongs to, and why.

    Derived from the zone the item actually comes from, never from the dataset's build. A
    Classic Era raid that nothing confirms for Forever is `unknown`, not `pre-raid`.
    """
    if zone:
        for rule in INSTANCES["zones"]:
            if rule["match"].lower() in zone.lower():
                return rule["phase"], rule["note"]
    elif kind in INSTANCES["unknownIfZoneMissing"]["kinds"]:
        return UNKNOWN_PHASE, INSTANCES["unknownIfZoneMissing"]["note"]
    return INSTANCES["defaultPhase"], INSTANCES["defaultNote"]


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


def eligibility_for_source(kind, source_id, npc_factions, quest_restrictions):
    """How an acquisition route is gated. Returns (gate, faction, classOnly).

    gate is one of:
      "faction"  the route is restricted to a faction, named in `faction`
      "open"     anyone can use it: a kill, a container, an object, a craft
      "unknown"  we cannot say, and the addon must not pretend otherwise

    Read from the dataset's own tables, never inferred from a zone name (F016), and applied
    only where the field actually means eligibility (F018).
    """
    if kind in FACTION_GATED_KINDS:
        if source_id is None:
            return "unknown", "unknown", None
        faction = npc_factions.get(source_id)
        if faction is None or faction == "unknown":
            return "unknown", "unknown", None
        if faction == "Both":
            return "open", "Both", None
        return "faction", faction, None

    if kind == "quest":
        rule = quest_restrictions.get(source_id) if source_id is not None else None
        if not rule:
            return "unknown", "unknown", None
        faction, classes = rule["faction"], rule["classes"]
        if faction == "unknown":
            return "unknown", "unknown", classes
        if faction == "Both":
            return ("open" if not classes else "faction"), "Both", classes
        return "faction", faction, classes

    if kind in OPEN_KINDS:
        # Lootable or craftable by anyone. This is a statement about the game, not a guess:
        # a hostile creature does not check your faction before dropping loot.
        return "open", "Both", None

    return "unknown", "unknown", None


def sources(rows, build: str, retrieved: str, npc_factions=None,
            quest_restrictions=None) -> dict:
    """item id -> list of acquisition records."""
    npc_factions = npc_factions or {}
    quest_restrictions = quest_restrictions or {}
    out: dict[int, list] = {}
    for row in rows:
        kind = row["kind"]
        if kind not in SOURCE_KINDS:
            continue
        chance = row.get("chance")
        zone = row.get("zone") or None
        phase, phase_note = phase_for_source(kind, zone)
        gate, faction, class_only = eligibility_for_source(
            kind, row.get("source_id"), npc_factions, quest_restrictions)
        rec = {
            "kind": kind,
            "sourceID": row.get("source_id") or None,
            "name": row.get("name") or None,
            "zone": zone,
            "minLevel": row.get("min_level") or None,
            "maxLevel": row.get("max_level") or None,
            "extra": row.get("extra") or None,
            # A drop chance from a Classic world database is a community estimate, never a
            # measured Forever figure. Absent stays absent: no fabricated 0.
            "chance": chance if chance else None,
            "phaseNote": phase_note,
            "gate": gate,
            "faction": faction,
            "classOnly": class_only,
            "prov": _prov(
                build,
                retrieved,
                "COMMUNITY_ESTIMATE" if chance else "HIGH_CONFIDENCE",
                phase=phase,
            ),
        }
        out.setdefault(row["item_id"], []).append(rec)
    return out


# Professions the addon can advise on. Anything else is carried but not surfaced.
PRIMARY_PROFESSIONS = {
    "Leatherworking", "Blacksmithing", "Tailoring", "Engineering", "Alchemy", "Enchanting",
}
SECONDARY_PROFESSIONS = {"Cooking", "First Aid", "Fishing"}
GATHERING_PROFESSIONS = {"Skinning", "Mining", "Herbalism"}
KNOWN_PROFESSIONS = PRIMARY_PROFESSIONS | SECONDARY_PROFESSIONS | GATHERING_PROFESSIONS


def recipes(rows, build: str, retrieved: str) -> dict:
    """spell id -> crafting record.

    What this knows: which profession casts the spell and what item it makes.
    What it does NOT know, and must therefore report as unavailable: reagents, the skill
    level required, and where the recipe is taught or drops. Those live in ForeverDB's
    profession endpoint, which needs an API key.
    """
    out: dict[int, dict] = {}
    for row in rows:
        profession = row["profession"]
        if profession not in KNOWN_PROFESSIONS:
            # Class spells such as Conjure Food are recorded as "crafted" by the source.
            # They are not professions and must not appear in a crafting advisor.
            continue
        spell_id = row["spellID"]
        if spell_id is None:
            continue
        record = out.setdefault(spell_id, {
            "spellID": spell_id,
            "profession": profession,
            "recipe": row["recipe"],
            "makes": [],
            # Stated as unavailable rather than left absent, so the UI says so out loud.
            "reagents": None,
            "skillRequired": None,
            "taughtBy": None,
            "prov": _prov(build, retrieved, "HIGH_CONFIDENCE"),
        })
        if row["itemID"] not in record["makes"]:
            record["makes"].append(row["itemID"])
    return out
