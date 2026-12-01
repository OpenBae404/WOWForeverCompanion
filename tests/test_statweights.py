from forevercompanion_data import statweights, validate


def spec():
    return statweights.load()


def test_curated_file_loads_with_both_methods():
    methods = {p["method"] for p in spec()["profiles"]}
    assert methods == {"published-weights", "stat-ordering"}


def test_every_profile_declares_scope_source_levels_and_caveat():
    for p in spec()["profiles"]:
        for field in ("scope", "source_url", "retrieved", "client_build", "source_caveat",
                      "levels", "quoted"):
            assert field in p, f"{p['id']} missing {field}"
        assert 1 <= p["levels"]["min"] <= p["levels"]["max"] <= 60


def test_published_weights_are_passed_through_unchanged():
    out = statweights.profiles(spec())["druid-restoration-60"]
    assert out["method"] == "published-weights"
    # quoted: "mana per 5 sec 1.8, healing 1, spell power 1, ..."
    assert out["weights"]["mp5"] == 1.8
    assert out["weights"]["healing"] == 1.0


def test_ordering_profiles_get_decaying_rank_factors():
    out = statweights.profiles(spec())["druid-restoration-dungeon"]
    assert out["method"] == "stat-ordering"
    assert out["weights"]["healing"] == 1.0
    assert out["weights"]["spirit"] == 0.8
    assert out["weights"]["crit"] < out["weights"]["intellect"]


def test_the_bear_multiplier_is_data_and_only_on_the_ordering_profile():
    profiles = statweights.profiles(spec())
    # "raises the armor from your items by 180%" -> x2.8, not x1.8 (review finding F005)
    assert profiles["druid-feral-tank-dungeon"]["bearArmorMultiplier"] == 2.8
    assert "bearArmorMultiplier" not in profiles["druid-feral-tank-60"]


def test_unmapped_source_stats_are_recorded_not_dropped_silently():
    balance = statweights.profiles(spec())["druid-balance-60"]
    assert any("Arcane Damage Done" in k for k in balance["unmapped"])


def test_an_unknown_stat_name_fails_the_build():
    broken = spec()
    broken["profiles"][0]["weights"] = {"vibes": 1.0}
    try:
        statweights.profiles(broken)
    except ValueError as exc:
        assert "unmapped stat names" in str(exc)
    else:
        raise AssertionError("an unmapped stat name must fail the build")


def test_gaps_are_declared_with_reasons():
    gaps = statweights.gaps(spec())
    assert gaps
    for gap in gaps:
        assert len(gap["reason"]) > 20
        assert 1 <= gap["minLevel"] <= gap["maxLevel"] <= 60


def test_scales_are_measured_medians_per_band():
    items = {
        i: {"reqLevel": 25, "stats": {"healing": v}, "armor": 100}
        for i, v in enumerate([10, 12, 14, 16, 18], start=1)
    }
    out = statweights.scales(items)
    assert out[20]["healing"] == 14
    assert out[20]["armor"] == 100


def test_a_stat_seen_fewer_than_five_times_is_not_scaled():
    assert statweights.scales({1: {"reqLevel": 25, "stats": {"healing": 10}}}) == {20: {}}


def _scales():
    return {
        band: {s: 1.0 for s in ("hit", "spell_power", "crit", "intellect", "spirit",
                                "stamina", "armor", "agility", "defense", "strength",
                                "dodge", "mp5", "healing")}
        for band in (20, 30)
    }


def test_a_well_formed_profile_set_passes():
    s = spec()
    assert validate.validate_profiles(
        statweights.profiles(s), statweights.gaps(s), _scales()) == []


def test_scored_profile_without_a_source_url_is_rejected():
    s = spec()
    profiles = statweights.profiles(s)
    profiles["druid-balance-60"]["prov"]["source_url"] = "none"
    errors = validate.validate_profiles(profiles, statweights.gaps(s), _scales())
    assert any("without a source URL" in e for e in errors)


def test_overlapping_level_ranges_for_one_role_are_rejected():
    s = spec()
    profiles = statweights.profiles(s)
    profiles["druid-restoration-dungeon"]["maxLevel"] = 60
    errors = validate.validate_profiles(profiles, statweights.gaps(s), _scales())
    assert any("both cover levels" in e for e in errors)


def test_a_profile_with_no_weights_is_rejected():
    s = spec()
    profiles = statweights.profiles(s)
    profiles["druid-balance-60"]["weights"] = {}
    errors = validate.validate_profiles(profiles, statweights.gaps(s), _scales())
    assert any("no weights" in e for e in errors)


def test_an_insane_level_range_is_rejected():
    s = spec()
    profiles = statweights.profiles(s)
    profiles["druid-balance-60"]["minLevel"] = 70
    errors = validate.validate_profiles(profiles, statweights.gaps(s), _scales())
    assert any("not a sane" in e for e in errors)


def test_ordering_stat_without_a_measured_scale_is_rejected():
    s = spec()
    errors = validate.validate_profiles(
        statweights.profiles(s), statweights.gaps(s), {20: {"hit": 1.0}})
    assert any("no measured scale" in e for e in errors)
