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
