"""fc-data: fetch | build | verify | report."""

from __future__ import annotations

import argparse
import json
import sys

from . import emit_lua, normalize, statweights, validate
from .sources import gblaku
from . import http


def _load(offline: bool):
    db_path, meta = gblaku.fetch_all(offline=offline)
    build = meta["client_build"]
    retrieved = http.retrieved("gblaku-wow_forever.db") or meta["generated_utc"][:10]

    forever, classic = normalize.items(gblaku.equippable_items(db_path), build, retrieved)
    known = set(forever) | set(classic)
    srcs = normalize.sources(
        gblaku.item_sources(db_path, known), build, retrieved,
        npc_factions=gblaku.npc_factions(db_path),
        quest_restrictions=gblaku.quest_restrictions(db_path))
    prof = gblaku.proficiency(db_path)
    recipes = normalize.recipes(gblaku.recipes(db_path), build, retrieved)
    return forever, classic, srcs, prof, build, meta, recipes


def cmd_fetch(args) -> int:
    _, meta = gblaku.fetch_all(offline=False)
    print(f"cached build {meta['client_build']} generated {meta['generated_utc']}")
    print(json.dumps(meta["counts"], indent=2))
    return 0


def cmd_verify(args) -> int:
    forever, classic, srcs, prof, build, _, recipes = _load(args.offline)
    spec = statweights.load()
    profiles = statweights.profiles(spec)
    gaps = statweights.gaps(spec)
    scales = statweights.scales({**forever, **classic})
    errors = validate.validate(forever, classic, srcs, prof, build)
    errors += validate.validate_profiles(profiles, gaps, scales)
    errors += validate.validate_recipes(recipes, forever)
    talents, keystones = statweights.talents()
    errors += validate.validate_talents(talents, keystones)
    errors += validate.validate_consumables(*statweights.consumables())
    errors += validate.validate_farming(*statweights.farming())
    errors += validate.validate_talent_builds(statweights.talent_builds(), talents)
    print(
        f"build {build}: {len(forever)} Forever items, {len(classic)} Classic-derived, "
        f"{sum(len(v) for v in srcs.values())} source rows over {len(srcs)} items, "
        f"{len(prof)} classes"
    )
    if errors:
        for e in errors[:25]:
            print(f"  FAIL {e}", file=sys.stderr)
        if len(errors) > 25:
            print(f"  ... and {len(errors) - 25} more", file=sys.stderr)
        return 1
    print("verify: ok")
    return 0


def cmd_build(args) -> int:
    forever, classic, srcs, prof, build, meta, recipes = _load(args.offline)
    validate.assert_valid(forever, classic, srcs, prof, build)
    spec = statweights.load()
    profiles = statweights.profiles(spec)
    gaps = statweights.gaps(spec)
    scales = statweights.scales({**forever, **classic})
    talents, keystones = statweights.talents()
    consumables = statweights.consumables()
    farming = statweights.farming()
    builds = statweights.talent_builds()
    validate.assert_profiles_valid(profiles, gaps, scales)
    build_errors = validate.validate_talent_builds(builds, talents)
    if build_errors:
        raise validate.ValidationError("\n  ".join(["build validation failed:"] + build_errors))
    farm_errors = validate.validate_farming(*farming)
    if farm_errors:
        raise validate.ValidationError("\n  ".join(["farm validation failed:"] + farm_errors))
    consumable_errors = validate.validate_consumables(*consumables)
    if consumable_errors:
        raise validate.ValidationError("\n  ".join(["consumable validation failed:"]
                                                   + consumable_errors))
    talent_errors = validate.validate_talents(talents, keystones)
    if talent_errors:
        raise validate.ValidationError("\n  ".join(["talent validation failed:"]
                                                   + talent_errors))
    recipe_errors = validate.validate_recipes(recipes, forever)
    if recipe_errors:
        raise validate.ValidationError("\n  ".join(["recipe validation failed:"]
                                                   + recipe_errors))
    manifest = emit_lua.emit(
        forever, classic, srcs, prof, normalize.PHASES, build, meta, profiles, gaps, scales,
        recipes=recipes, talents=talents, keystones=keystones, consumables=consumables, farming=farming, builds=builds
    )
    for name, info in manifest["files"].items():
        print(f"  {name:20} {info['rows']:>7} rows  {info['bytes'] / 1024:>8.0f} KiB")
    print(f"build {build} -> {emit_lua.ADDON_DATA}")
    return 0


def cmd_report(args) -> int:
    forever, classic, srcs, prof, build, meta, recipes = _load(args.offline)
    by_conf: dict[str, int] = {}
    for rec in list(forever.values()) + list(classic.values()):
        c = rec["prov"]["confidence"]
        by_conf[c] = by_conf.get(c, 0) + 1
    kinds: dict[str, int] = {}
    phases: dict[str, int] = {}
    chanceless = 0
    for rows in srcs.values():
        for rec in rows:
            kinds[rec["kind"]] = kinds.get(rec["kind"], 0) + 1
            phase = rec["prov"]["phase"]
            phases[phase] = phases.get(phase, 0) + 1
            if rec["chance"] is None:
                chanceless += 1

    # Items with no acquisition row in the current phase cannot be obtained now.
    unobtainable = 0
    for item_id, rows in srcs.items():
        if not any(r["prov"]["phase"] == normalize.CURRENT_PHASE for r in rows):
            unobtainable += 1
    print(f"client build       {build}")
    print(f"source counts      {meta['counts']}")
    print(f"items by confidence {by_conf}")
    print(f"source rows by kind {kinds}")
    print(f"source rows by phase {phases}")
    gates: dict[str, int] = {}
    gated_sides: dict[str, int] = {}
    for rows in srcs.values():
        for rec in rows:
            gates[rec["gate"]] = gates.get(rec["gate"], 0) + 1
            if rec["gate"] == "faction":
                gated_sides[rec["faction"]] = gated_sides.get(rec["faction"], 0) + 1
    print(f"source rows by eligibility gate {gates}")
    print(f"faction-gated rows by side {gated_sides}")
    by_profession: dict[str, int] = {}
    for rec in recipes.values():
        by_profession[rec["profession"]] = by_profession.get(rec["profession"], 0) + 1
    print(f"recipes by profession {dict(sorted(by_profession.items()))}")
    print(f"items with no source in the current phase (not obtainable now) {unobtainable}")
    print(f"source rows with no drop chance (rendered [?]) {chanceless}")
    print(f"items with no known source at all  "
          f"{len((set(forever) | set(classic)) - set(srcs))}")
    return 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(prog="fc-data")
    parser.add_argument("--offline", action="store_true", help="build from the cache only")
    sub = parser.add_subparsers(dest="cmd", required=True)
    for name, fn, help_ in (
        ("fetch", cmd_fetch, "populate the HTTP cache"),
        ("build", cmd_build, "emit the addon's Lua data modules"),
        ("verify", cmd_verify, "schema, cross-reference and phase checks"),
        ("report", cmd_report, "data quality report"),
    ):
        p = sub.add_parser(name, help=help_)
        p.set_defaults(func=fn)
    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
