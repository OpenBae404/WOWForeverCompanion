import pytest

from forevercompanion_data import validate
from forevercompanion_data.schema import Provenance

BUILD = "1.60.1.71139"


def prov(**over):
    base = dict(
        source="gblaku-kb",
        source_url="https://gblaku.github.io/wow-forever-kb/",
        retrieved="2026-12-01",
        client_build=BUILD,
        phase="pre-raid",
        confidence="HIGH_CONFIDENCE",
        licence="unlicensed-upstream",
    )
    base.update(over)
    return Provenance(**base).as_dict()


def item(item_id=1, **over):
    rec = {"id": item_id, "name": "Thing", "invType": 17, "prov": prov()}
    rec.update(over)
    return rec


def source_row(**over):
    rec = {"kind": "drop", "sourceID": 3, "name": "Herod", "zone": "SM",
           "minLevel": 40, "maxLevel": 40, "extra": None, "chance": 25.0,
           "phaseNote": "dungeon content, available since launch",
           "gate": "open", "faction": "Both", "classOnly": None,
           "prov": prov(confidence="COMMUNITY_ESTIMATE")}
    rec.update(over)
    return rec


def base():
    # One row off the current phase, because the classifier is required to classify
    # something: a dataset where every row is "available now" is how raid loot was
    # recommended during pre-raid (F011).
    return (
        {1: item()},
        {2: item(2, prov=prov(confidence="CLASSIC_DERIVED"))},
        # One row per faction and one off-phase, because both classifiers are required to
        # have classified something: a dataset where everything is "available to everyone" is
        # how raid loot (F011) and Alliance vendors (F016) reached a Horde character.
        {1: [source_row(),
             source_row(kind="vendor", gate="faction", faction="Alliance"),
             source_row(kind="vendor", gate="faction", faction="Horde"),
             source_row(zone="Naxxramas", phaseNote="not confirmed for Forever",
                        prov=prov(phase="unknown"))]},
        {11: {"name": "Druid", "weapons": ["Staff"], "armor": {"Leather": 1}}},
    )


def test_a_well_formed_dataset_passes():
    assert validate.validate(*base(), BUILD) == []


def test_empty_dataset_is_refused():
    assert any("empty dataset" in e for e in validate.validate({}, {}, {}, {}, BUILD))


def test_missing_provenance_fails():
    forever, classic, srcs, prof = base()
    del forever[1]["prov"]
    assert any("no provenance envelope" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_classic_item_must_be_labelled_classic_derived():
    forever, classic, srcs, prof = base()
    classic[2]["prov"] = prov()
    assert any("must be CLASSIC_DERIVED" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_item_in_both_sets_fails():
    forever, classic, srcs, prof = base()
    classic[1] = item(1, prov=prov(confidence="CLASSIC_DERIVED"))
    assert any("both the Forever and Classic-derived sets" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_source_for_unknown_item_fails():
    forever, classic, srcs, prof = base()
    srcs[999] = [source_row()]
    assert any("unknown item 999" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_zero_drop_chance_fails():
    forever, classic, srcs, prof = base()
    srcs[1] = [source_row(chance=0)]
    assert any("must stay absent, not zero" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_an_unknown_phase_value_is_rejected():
    forever, classic, srcs, prof = base()
    srcs[1] = [source_row(prov=prov(phase="someday"))]
    assert any("is not one of" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_a_row_without_a_recorded_phase_reason_is_rejected():
    forever, classic, srcs, prof = base()
    srcs[1] = [source_row(phaseNote=None)]
    assert any("no reason recorded for its phase" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_a_dataset_where_nothing_is_classified_is_rejected():
    """F011's root cause: every row stamped with the build's phase, so all looked available."""
    forever, classic, srcs, prof = base()
    srcs[1] = [source_row()]
    assert any("the zone classifier did" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_build_mismatch_fails():
    forever, classic, srcs, prof = base()
    forever[1]["prov"] = prov(client_build="1.60.1.00000")
    assert any("client_build does not match" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_non_equippable_item_fails():
    forever, classic, srcs, prof = base()
    forever[1]["invType"] = 0
    assert any("not equippable" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_missing_proficiency_fails():
    forever, classic, srcs, _ = base()
    assert any("no proficiency data" in e for e in
               validate.validate(forever, classic, srcs, {}, BUILD))


def test_assert_valid_raises():
    with pytest.raises(validate.ValidationError):
        validate.assert_valid({}, {}, {}, {}, BUILD)


def test_an_unknown_faction_value_is_rejected():
    forever, classic, srcs, prof = base()
    srcs[1] = [source_row(faction="Neutralish")]
    assert any("is not one of" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_a_faction_gated_kill_is_rejected():
    """F018: friendly_to decides trading, not looting."""
    forever, classic, srcs, prof = base()
    srcs[1] = srcs[1] + [source_row(kind="drop", gate="faction", faction="Alliance")]
    assert any("not who may loot it" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_a_gate_without_a_faction_is_rejected():
    forever, classic, srcs, prof = base()
    srcs[1] = srcs[1] + [source_row(kind="vendor", gate="faction", faction="unknown")]
    assert any("no faction named" in e for e in
               validate.validate(forever, classic, srcs, prof, BUILD))


def test_a_dataset_with_no_faction_split_is_rejected():
    """F016's root cause: nothing was faction-classified, so every source looked usable."""
    forever, classic, srcs, prof = base()
    srcs[1] = [source_row(faction="Both"), source_row(zone="Naxxramas",
               phaseNote="not confirmed", prov=prov(phase="unknown"), faction="Both")]
    errors = validate.validate(forever, classic, srcs, prof, BUILD)
    assert any("faction classifier did nothing" in e for e in errors)


def _recipe(**over):
    rec = {"spellID": 1, "profession": "Leatherworking", "recipe": "Boots", "makes": [100],
           "reagents": None, "skillRequired": None, "taughtBy": None, "prov": prov()}
    rec.update(over)
    return rec


def test_a_well_formed_recipe_set_passes():
    assert validate.validate_recipes({1: _recipe()}, {100: item(100)}) == []


def test_an_empty_recipe_set_is_rejected():
    assert any("no recipes" in e for e in validate.validate_recipes({}, {}))


def test_a_recipe_that_makes_nothing_is_rejected():
    errors = validate.validate_recipes({1: _recipe(makes=[])}, {})
    assert any("makes nothing" in e for e in errors)


def test_a_recipe_naming_a_non_profession_is_rejected():
    errors = validate.validate_recipes({1: _recipe(profession="Arcane")}, {})
    assert any("is not a profession" in e for e in errors)


def test_a_recipe_with_invented_detail_is_rejected():
    """No source for reagents has been ingested, so a value there is fabricated."""
    errors = validate.validate_recipes({1: _recipe(reagents=["Leather x4"])}, {})
    assert any("no source for it has been ingested" in e for e in errors)


# Farming -------------------------------------------------------------------------------------

def farm(**over):
    rec = {
        "name": "Winterspring frostsabers", "zone": "Winterspring", "kind": "open-world",
        "minLevel": 55, "profession": {"name": "Skinning", "skill": None},
        "spec": None, "loot": ["Frostsaber Leather"], "route": "grind loop",
        "income": {"low": 29.8, "typical": 58.0, "high": 99.9,
                   "confidence": "PRICE_CHECKED", "verdict": "True",
                   "creatorClaim": "50 to 60 gold per hour"},
        "prov": prov(confidence="COMMUNITY_ESTIMATE"),
    }
    rec.update(over)
    return rec


def meta():
    return {"incomeConfidence": {"PRICE_CHECKED": "re-priced"},
            "runCap": {"stated": "x"}, "gaps": [{"reason": "world buff timers"}]}


def test_optional_profession_must_say_why():
    """A profession marked optional changes the income, not the access. Saying so without
    saying why would make the distinction unauditable, and the readiness check reads it."""
    optional = farm(profession={"name": "Enchanting", "skill": None, "optional": True})
    errors = validate.validate_farming({"brd": optional}, meta())
    assert any("optional but no note" in e for e in errors)

    documented = farm(profession={"name": "Enchanting", "skill": None, "optional": True,
                                  "note": "Optional, but the income depends on disenchanting."})
    assert validate.validate_farming({"brd": documented}, meta()) == []


def test_income_figure_needs_a_quoted_claim():
    bare = farm(income={"typical": 90.0, "confidence": "PRICE_CHECKED"})
    assert validate.validate_farming({"x": bare}, meta()) != []
