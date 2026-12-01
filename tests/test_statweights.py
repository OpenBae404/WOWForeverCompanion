from forevercompanion_data import statweights, validate


def spec():
    return statweights.load()


def test_curated_file_loads_and_declares_its_method():
    s = spec()
    assert s["method"] == "rank-factor / observed-stat-scale"
    assert s["rankFactors"][0] == 1.0


def test_every_profile_declares_scope_source_and_caveat():
    for p in spec()["profiles"]:
        for field in ("scope", "source_url", "retrieved", "client_build", "source_caveat"):
            assert field in p, f"{p['id']} missing {field}"


def test_unavailable_profiles_carry_no_ordering():
    for p in spec()["profiles"]:
        if p["confidence"] == "UNAVAILABLE":
            assert p["priority"] == [], f"{p['id']} claims an ordering it cannot cite"


def test_rank_factors_are_applied_in_order():
    w = statweights.weights(spec())["druid-restoration"]
    assert w["factors"]["healing"] == 1.0
    assert w["factors"]["spirit"] == 0.8
    assert w["factors"]["crit"] < w["factors"]["intellect"]


def test_feral_dps_scores_nothing():
    w = statweights.weights(spec())["druid-feral-dps"]
    assert w["factors"] == {}
    assert w["prov"]["confidence"] == "UNAVAILABLE"


def test_scales_are_measured_medians_per_band():
    items = {
        i: {"reqLevel": 25, "stats": {"healing": v}, "armor": 100}
        for i, v in enumerate([10, 12, 14, 16, 18], start=1)
    }
    out = statweights.scales(items)
    assert out[20]["healing"] == 14
    assert out[20]["armor"] == 100


def test_a_stat_seen_fewer_than_five_times_is_not_scaled():
    items = {1: {"reqLevel": 25, "stats": {"healing": 10}}}
    assert statweights.scales(items) == {20: {}}


def test_scored_profile_without_a_source_url_is_rejected():
    w = statweights.weights(spec())
    w["druid-balance"]["prov"]["source_url"] = "none"
    errors = validate.validate_weights(w, {20: {"hit": 10, "spell_power": 2, "crit": 14,
                                                "intellect": 3, "spirit": 2}})
    assert any("without a source URL" in e for e in errors)


def test_unavailable_profile_with_factors_is_rejected():
    w = statweights.weights(spec())
    w["druid-feral-dps"]["factors"] = {"agility": 1.0}
    errors = validate.validate_weights(w, {20: {"agility": 2}})
    assert any("must carry no factors" in e for e in errors)


def test_factor_without_a_measured_scale_is_rejected():
    w = statweights.weights(spec())
    errors = validate.validate_weights(w, {20: {"hit": 10}})
    assert any("no measured scale" in e for e in errors)
