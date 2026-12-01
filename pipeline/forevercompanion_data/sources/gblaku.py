"""gblaku/wow-forever-kb: keyless static Forever item, source, quest and proficiency data.

Licence: the repository publishes none (see THIRD_PARTY_NOTICES.md). Its upstreams are the
Forever client DB2 tables via wago.tools, Questie (GPL-3.0) and vmangos (GPL-2.0). Rows whose
stats the client still hides are filled from vmangos' Classic data; the source flags those with
`estimated = 1` and we carry them as CLASSIC_DERIVED.
"""

from __future__ import annotations

import json
import sqlite3
from pathlib import Path

from .. import http

SOURCE = "gblaku-kb"
BASE = "https://gblaku.github.io/wow-forever-kb/"
META_URL = BASE + "api/meta.json"
DB_URL = BASE + "wow_forever.db"
LICENCE = "unlicensed-upstream (see THIRD_PARTY_NOTICES.md)"

# Item columns we carry. Anything not listed is deliberately dropped.
STAT_COLUMNS = (
    "agility", "strength", "stamina", "intellect", "spirit",
    "attack_power", "ranged_attack_power", "hit", "crit", "haste",
    "spell_power", "healing", "spell_damage", "mp5",
    "defense", "dodge", "parry", "block", "block_value", "bonus_armor",
    "fire_res", "frost_res", "nature_res", "shadow_res", "arcane_res",
)


def fetch_all(*, offline: bool = False) -> tuple[Path, dict]:
    """Return (sqlite path, meta dict)."""
    meta_path = http.fetch(META_URL, "gblaku-meta.json", offline=offline)
    db_path = http.fetch(DB_URL, "gblaku-wow_forever.db", offline=offline)
    return db_path, json.loads(meta_path.read_text())


def _connect(db_path: Path) -> sqlite3.Connection:
    conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row
    return conn


def equippable_items(db_path: Path):
    """Yield visible, equippable items (armour and weapons with an inventory slot)."""
    with _connect(db_path) as conn:
        rows = conn.execute(
            "SELECT * FROM visible_items "
            "WHERE item_class IN ('Weapon', 'Armor') AND inventory_type > 0 "
            "ORDER BY id"
        )
        for row in rows:
            yield dict(row)


def item_sources(db_path: Path, item_ids: set[int]):
    """Yield acquisition rows for the given items."""
    with _connect(db_path) as conn:
        for row in conn.execute("SELECT * FROM item_sources ORDER BY item_id, kind, source_id"):
            if row["item_id"] in item_ids:
                yield dict(row)


# The dataset names classes in English. The addon must key by class ID, because
# UnitClass()'s first return is localised ("Druidin" on a German client) and a name lookup
# silently returns nil there, skipping every proficiency check (review finding F012).
CLASS_IDS = {
    "Warrior": 1, "Paladin": 2, "Hunter": 3, "Rogue": 4, "Priest": 5,
    "Shaman": 7, "Mage": 8, "Warlock": 9, "Druid": 11,
}


# npcs.friendly_to -> the faction that can interact with the NPC. The dataset's own vocabulary.
FRIENDLY_TO_FACTION = {"A": "Alliance", "H": "Horde", "AH": "Both"}


def npc_factions(db_path: Path) -> dict:
    """NPC id -> faction, from the dataset's own `npcs.friendly_to`.

    Every vendor row and 86% of drop rows join to this table, so faction eligibility is read
    from authoritative data rather than guessed from a zone name (review finding F016).
    """
    out: dict[int, str] = {}
    with _connect(db_path) as conn:
        for row in conn.execute("SELECT id, friendly_to FROM npcs"):
            out[row["id"]] = FRIENDLY_TO_FACTION.get(row["friendly_to"] or "", "unknown")
    return out


def quest_restrictions(db_path: Path) -> dict:
    """Quest id -> {faction, classes}. Both come straight from the quest table."""
    out: dict[int, dict] = {}
    with _connect(db_path) as conn:
        for row in conn.execute("SELECT id, faction, classes FROM quests"):
            out[row["id"]] = {
                "faction": row["faction"] if row["faction"] in ("Alliance", "Horde", "Both")
                else "unknown",
                "classes": row["classes"] or None,
            }
    return out


def recipes(db_path: Path):
    """Crafting routes: the spell that makes an item, and which profession casts it.

    The dataset records a crafted row as profession in `name`, the crafting spell in
    `source_id`, and "<Recipe name>; learned from recipe" in `extra`. Reagents, skill
    requirements and where a recipe is taught are NOT in this dataset — those need
    ForeverDB's profession endpoint, and are reported as unavailable rather than guessed.
    """
    with _connect(db_path) as conn:
        rows = conn.execute(
            "SELECT item_id, source_id, name, extra FROM item_sources "
            "WHERE kind = 'crafted' ORDER BY source_id, item_id"
        )
        for row in rows:
            recipe_name = None
            if row["extra"]:
                recipe_name = row["extra"].split(";")[0].strip() or None
            yield {
                "spellID": row["source_id"],
                "itemID": row["item_id"],
                "profession": row["name"],
                "recipe": recipe_name,
            }


def proficiency(db_path: Path) -> dict:
    """Class ID -> {name, weapons: [...], armor: {type: from_level}}."""
    out: dict[int, dict] = {}

    def bucket(class_name: str):
        class_id = CLASS_IDS.get(class_name)
        if class_id is None:
            raise ValueError(f"no class id for {class_name!r}; refusing to emit a partial table")
        return out.setdefault(class_id, {"name": class_name, "weapons": [], "armor": {}})

    with _connect(db_path) as conn:
        for row in conn.execute(
            "SELECT class, subclass FROM proficiency ORDER BY class, subclass"
        ):
            bucket(row["class"])["weapons"].append(row["subclass"])
        for row in conn.execute(
            "SELECT class, armor, from_level FROM armor_proficiency ORDER BY class, armor"
        ):
            bucket(row["class"])["armor"][row["armor"]] = row["from_level"]
    return out
