from forevercompanion_data import normalize

BUILD = "1.60.1.71139"
WHEN = "2026-12-01"


def item_row(**over):
    row = {
        "id": 7717,
        "name": "Ravager",
        "quality": 3,
        "item_level": 42,
        "required_level": 37,
        "item_class": "Weapon",
        "subclass": "Two-Handed Axe",
        "slot": "Two-Hand",
        "inventory_type": 17,
        "class_mask": -1,
        "is_unique": 0,
        "bonding": "Binds when picked up",
        "speed": 3.5,
        "min_damage": 104,
        "max_damage": 157,
        "dps": 37.29,
        "dps_approx": 1,
        "agility": 0,
        "strength": 12,
        "estimated": 0,
    }
    row.update(over)
    return row


def test_classic_derived_items_are_separated_and_labelled():
    forever, classic = normalize.items(
        [item_row(), item_row(id=1, estimated=1)], BUILD, WHEN
    )
    assert set(forever) == {7717}
    assert set(classic) == {1}
    assert classic[1]["prov"]["confidence"] == "CLASSIC_DERIVED"
    assert forever[7717]["prov"]["confidence"] == "HIGH_CONFIDENCE"


def test_zero_stats_are_dropped_not_stored_as_zero():
    forever, _ = normalize.items([item_row()], BUILD, WHEN)
    assert forever[7717]["stats"] == {"strength": 12}


def test_drop_chance_absent_stays_absent():
    rows = [
        {"item_id": 7717, "kind": "drop", "source_id": 3, "name": "Herod",
         "zone": "Scarlet Monastery", "min_level": 40, "max_level": 40,
         "extra": None, "chance": None},
    ]
    out = normalize.sources(rows, BUILD, WHEN)
    assert out[7717][0]["chance"] is None
    assert out[7717][0]["prov"]["confidence"] == "HIGH_CONFIDENCE"


def test_reported_drop_chance_is_a_community_estimate():
    rows = [
        {"item_id": 7717, "kind": "drop", "source_id": 3, "name": "Herod",
         "zone": None, "min_level": None, "max_level": None,
         "extra": None, "chance": 25.0},
    ]
    out = normalize.sources(rows, BUILD, WHEN)
    assert out[7717][0]["prov"]["confidence"] == "COMMUNITY_ESTIMATE"


def test_unknown_source_kind_is_dropped():
    rows = [{"item_id": 1, "kind": "wishful-thinking", "source_id": None, "name": None,
             "zone": None, "min_level": None, "max_level": None, "extra": None,
             "chance": None}]
    assert normalize.sources(rows, BUILD, WHEN) == {}


def test_phase_comes_from_the_zone_not_from_the_build():
    """F011: a raid zone must not inherit the dataset build's phase."""
    assert normalize.phase_for_source("drop", "Durotar")[0] == "pre-raid"
    assert normalize.phase_for_source("drop", "Onyxia's Lair (raid)")[0] == "raid-1"
    # A Classic Era raid nothing confirms for Forever is unknown, never available now.
    for zone in ("Naxxramas", "Blackwing Lair (raid)", "Ahn'Qiraj Temple (raid)",
                 "Molten Core (raid)", "Zul'Gurub (raid)"):
        assert normalize.phase_for_source("drop", zone)[0] == "unknown", zone


def test_every_phase_carries_a_written_reason():
    for kind, zone in (("drop", "Durotar"), ("drop", "Naxxramas"), ("drop", None),
                       ("vendor", None)):
        phase, note = normalize.phase_for_source(kind, zone)
        assert note and len(note) > 10, (kind, zone, phase)


def test_a_drop_with_no_zone_cannot_be_placed():
    assert normalize.phase_for_source("drop", None)[0] == "unknown"
    # A vendor or quest is launch content and stays available.
    assert normalize.phase_for_source("vendor", None)[0] == "pre-raid"
    assert normalize.phase_for_source("quest", None)[0] == "pre-raid"


def test_source_rows_carry_their_derived_phase():
    rows = [
        {"item_id": 1, "kind": "drop", "source_id": 1, "name": "Ebonroc",
         "zone": "Blackwing Lair (raid)", "min_level": 63, "max_level": 63,
         "extra": None, "chance": None},
    ]
    out = normalize.sources(rows, BUILD, WHEN)
    assert out[1][0]["prov"]["phase"] == "unknown"
    assert out[1][0]["phaseNote"]


NPCS = {10: "Alliance", 11: "Horde", 12: "Both"}
QUESTS = {99: {"faction": "Alliance", "classes": "Paladin"},
          98: {"faction": "Both", "classes": None},
          97: {"faction": "Both", "classes": "Druid"}}


def test_a_vendor_is_faction_gated_because_you_cannot_trade_with_an_enemy():
    assert normalize.eligibility_for_source("vendor", 10, NPCS, QUESTS) == (
        "faction", "Alliance", None)
    assert normalize.eligibility_for_source("vendor", 12, NPCS, QUESTS) == (
        "open", "Both", None)
    # An NPC we do not know is unknown, never assumed usable by everyone (F018).
    assert normalize.eligibility_for_source("vendor", 404, NPCS, QUESTS) == (
        "unknown", "unknown", None)


def test_a_kill_is_never_faction_gated():
    """F018: `npcs.friendly_to` says who an NPC is friendly to, not who may loot it.

    Verified against the dataset: every hostile boss carries friendly_to = NULL, while the
    drop sources that do carry a side are NPCs a player of the other faction can kill.
    """
    for kind in ("drop", "container", "object", "crafted"):
        gate, faction, classes = normalize.eligibility_for_source(kind, 10, NPCS, QUESTS)
        assert gate == "open", kind
        assert classes is None


def test_quest_eligibility_comes_from_the_quest_table():
    assert normalize.eligibility_for_source("quest", 99, NPCS, QUESTS) == (
        "faction", "Alliance", "Paladin")
    assert normalize.eligibility_for_source("quest", 98, NPCS, QUESTS) == (
        "open", "Both", None)
    # Shared by faction but limited by class is still a gate.
    assert normalize.eligibility_for_source("quest", 97, NPCS, QUESTS) == (
        "faction", "Both", "Druid")
    assert normalize.eligibility_for_source("quest", 404, NPCS, QUESTS) == (
        "unknown", "unknown", None)


def test_source_rows_carry_their_gate_faction_and_class_restriction():
    rows = [{"item_id": 1, "kind": "quest", "source_id": 99, "name": "A quest",
             "zone": "Elwynn Forest", "min_level": 10, "max_level": 12,
             "extra": None, "chance": None}]
    out = normalize.sources(rows, BUILD, WHEN, npc_factions={}, quest_restrictions=QUESTS)
    assert out[1][0]["gate"] == "faction"
    assert out[1][0]["faction"] == "Alliance"
    assert out[1][0]["classOnly"] == "Paladin"


def test_recipes_keep_only_real_professions():
    """Class spells such as Conjure Food are recorded as 'crafted' and are not professions."""
    rows = [
        {"spellID": 1, "itemID": 100, "profession": "Leatherworking", "recipe": "Boots"},
        {"spellID": 1, "itemID": 101, "profession": "Leatherworking", "recipe": "Boots"},
        {"spellID": 2, "itemID": 200, "profession": "Arcane", "recipe": "Conjure Food"},
        {"spellID": 3, "itemID": 300, "profession": "Cooking", "recipe": "Stew"},
    ]
    out = normalize.recipes(rows, BUILD, WHEN)
    assert set(out) == {1, 3}
    assert out[1]["makes"] == [100, 101]
    assert out[3]["profession"] == "Cooking"


def test_recipe_gaps_stay_empty():
    rows = [{"spellID": 1, "itemID": 100, "profession": "Leatherworking", "recipe": "Boots"}]
    rec = normalize.recipes(rows, BUILD, WHEN)[1]
    # Not ingested from any source yet; must not be filled with a plausible guess.
    assert rec["reagents"] is None
    assert rec["skillRequired"] is None
    assert rec["taughtBy"] is None
    assert rec["prov"]["client_build"] == BUILD


def test_a_recipe_without_a_spell_id_is_dropped():
    rows = [{"spellID": None, "itemID": 100, "profession": "Cooking", "recipe": "Stew"}]
    assert normalize.recipes(rows, BUILD, WHEN) == {}
