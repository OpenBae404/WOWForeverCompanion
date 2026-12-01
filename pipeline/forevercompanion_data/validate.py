"""Hard gate. A build that fails any check emits nothing (TEST_PLAN.md §Offline)."""

from __future__ import annotations

from .normalize import (CURRENT_PHASE, FACTION_GATED_KINDS, FACTIONS, GATES,
                        OPEN_KINDS, SOURCE_KINDS, VALID_PHASES)
from .schema import CONFIDENCE, ENVELOPE_FIELDS


class ValidationError(Exception):
    pass


def _check_envelope(where: str, rec: dict, errors: list[str]) -> None:
    prov = rec.get("prov")
    if not isinstance(prov, dict):
        errors.append(f"{where}: no provenance envelope")
        return
    for field in ENVELOPE_FIELDS:
        if not prov.get(field):
            errors.append(f"{where}: provenance field {field} missing or empty")
    if prov.get("confidence") not in CONFIDENCE:
        errors.append(f"{where}: unknown confidence {prov.get('confidence')!r}")


def validate(forever: dict, classic: dict, srcs: dict, prof: dict, build: str) -> list[str]:
    errors: list[str] = []

    if not forever:
        errors.append("no Forever-sourced items: refusing to emit an empty dataset")

    overlap = set(forever) & set(classic)
    if overlap:
        errors.append(
            f"{len(overlap)} items appear in both the Forever and Classic-derived sets "
            f"(e.g. {sorted(overlap)[:3]})"
        )

    for bucket, label, want in ((forever, "item", None), (classic, "classic-item", "CLASSIC_DERIVED")):
        for item_id, rec in bucket.items():
            where = f"{label} {item_id}"
            _check_envelope(where, rec, errors)
            if want and rec.get("prov", {}).get("confidence") != want:
                errors.append(f"{where}: must be {want}")
            if rec.get("prov", {}).get("client_build") != build:
                errors.append(f"{where}: client_build does not match the manifest build")
            if not rec.get("name"):
                errors.append(f"{where}: no name")
            if rec.get("invType", 0) <= 0:
                errors.append(f"{where}: not equippable but present in the gear dataset")

    known = set(forever) | set(classic)
    for item_id, rows in srcs.items():
        if item_id not in known:
            errors.append(f"source rows for unknown item {item_id}")
        for i, rec in enumerate(rows):
            where = f"source {item_id}[{i}]"
            _check_envelope(where, rec, errors)
            if rec["kind"] not in SOURCE_KINDS:
                errors.append(f"{where}: unknown kind {rec['kind']!r}")
            if rec.get("chance") == 0:
                errors.append(f"{where}: drop chance 0 — absent must stay absent, not zero")
            phase = rec.get("prov", {}).get("phase")
            if phase not in VALID_PHASES:
                errors.append(f"{where}: phase {phase!r} is not one of {sorted(VALID_PHASES)}")
            if not rec.get("phaseNote"):
                errors.append(f"{where}: no reason recorded for its phase")
            if rec.get("faction") not in FACTIONS:
                errors.append(f"{where}: faction {rec.get('faction')!r} is not one of "
                              f"{sorted(FACTIONS)}")
            gate = rec.get("gate")
            if gate not in GATES:
                errors.append(f"{where}: gate {gate!r} is not one of {sorted(GATES)}")
            # F018: a kill or a container is not faction-gated. `npcs.friendly_to` says who an
            # NPC is friendly to, which decides trading, not looting.
            if rec["kind"] in OPEN_KINDS and gate == "faction":
                errors.append(
                    f"{where}: a {rec['kind']} row is faction-gated. friendly_to records who "
                    "an NPC is friendly to, not who may loot it (F018)")
            if gate == "faction" and rec.get("faction") in (None, "unknown"):
                errors.append(f"{where}: gated by faction but no faction named")

    phases: dict[str, int] = {}
    for rows in srcs.values():
        for rec in rows:
            phase = rec.get("prov", {}).get("phase")
            phases[phase] = phases.get(phase, 0) + 1
    factions: dict[str, int] = {}
    for rows in srcs.values():
        for rec in rows:
            factions[rec.get("faction")] = factions.get(rec.get("faction"), 0) + 1
    gated = {}
    for rows in srcs.values():
        for rec in rows:
            if rec.get("gate") == "faction":
                gated[rec.get("faction")] = gated.get(rec.get("faction"), 0) + 1
    for side in ("Alliance", "Horde"):
        if not gated.get(side):
            errors.append(
                f"no acquisition row is gated to {side}: the faction classifier did nothing, "
                "which is how an Alliance vendor was recommended to a Horde character (F016)")

    off_current = sum(n for phase, n in phases.items() if phase != CURRENT_PHASE)
    if off_current == 0:
        errors.append(
            "every acquisition row landed in the current phase: the zone classifier did "
            "nothing, which is how raid loot was recommended during pre-raid (F011)")

    if not prof:
        errors.append("no proficiency data: the gear engine cannot filter by class")

    return errors


def assert_valid(*args) -> None:
    errors = validate(*args)
    if errors:
        head = "\n  ".join(errors[:25])
        more = f"\n  ... and {len(errors) - 25} more" if len(errors) > 25 else ""
        raise ValidationError(f"{len(errors)} validation error(s):\n  {head}{more}")


def validate_profiles(profiles: dict, gaps: list, scales: dict) -> list[str]:
    """A scoring profile must be fully sourced, level-scoped, and unambiguous for its role."""
    errors: list[str] = []
    if not scales:
        errors.append("no stat scales: an ordering cannot be turned into a score")

    for pid, rec in profiles.items():
        where = f"profile {pid}"
        _check_envelope(where, rec, errors)
        method = rec.get("method")
        if method not in ("published-weights", "stat-ordering"):
            errors.append(f"{where}: unknown method {method!r}")
        if not rec.get("weights"):
            errors.append(f"{where}: no weights")
        if not rec.get("quoted"):
            errors.append(f"{where}: nothing quoted from the source")
        if not rec.get("caveat"):
            errors.append(f"{where}: no source caveat recorded")
        if not str(rec.get("prov", {}).get("source_url", "")).startswith("http"):
            errors.append(f"{where}: scored profile without a source URL")
        lo, hi = rec.get("minLevel"), rec.get("maxLevel")
        if not isinstance(lo, int) or not isinstance(hi, int) or not 1 <= lo <= hi <= 60:
            errors.append(f"{where}: level range {lo}-{hi} is not a sane 1..60 range")
        if method == "stat-ordering":
            # Only the ordering method divides by a measured magnitude, so only it needs one.
            missing = [s for s in rec["weights"]
                       if not any(s in row for row in scales.values())]
            if missing:
                errors.append(f"{where}: no measured scale for {missing}")
        for stat, weight in (rec.get("weights") or {}).items():
            if not isinstance(weight, (int, float)) or weight <= 0:
                errors.append(f"{where}: weight for {stat} is {weight!r}")

    # Two profiles for one role must not cover the same level, or the engine would have to
    # guess which the source meant.
    by_role: dict[str, list] = {}
    for pid, rec in profiles.items():
        by_role.setdefault(rec.get("role"), []).append((pid, rec))
    for role, entries in by_role.items():
        for i in range(len(entries)):
            for j in range(i + 1, len(entries)):
                a_id, a = entries[i]
                b_id, b = entries[j]
                if a["minLevel"] <= b["maxLevel"] and b["minLevel"] <= a["maxLevel"]:
                    errors.append(
                        f"role {role}: {a_id} and {b_id} both cover levels "
                        f"{max(a['minLevel'], b['minLevel'])}-"
                        f"{min(a['maxLevel'], b['maxLevel'])}"
                    )

    for gap in gaps:
        for field in ("id", "role", "minLevel", "maxLevel", "reason"):
            if not gap.get(field):
                errors.append(f"gap {gap.get('id')!r}: missing {field}")
    return errors


def assert_profiles_valid(profiles: dict, gaps: list, scales: dict) -> None:
    errors = validate_profiles(profiles, gaps, scales)
    if errors:
        raise ValidationError("\n  ".join(["profile validation failed:"] + errors))


def validate_recipes(recipes: dict, items: dict) -> list[str]:
    """A recipe must name a known profession, make a known item, and be honest about gaps."""
    from .normalize import KNOWN_PROFESSIONS

    errors: list[str] = []
    if not recipes:
        errors.append("no recipes were ingested")
    for spell_id, rec in recipes.items():
        where = f"recipe {spell_id}"
        _check_envelope(where, rec, errors)
        if rec["profession"] not in KNOWN_PROFESSIONS:
            errors.append(f"{where}: {rec['profession']!r} is not a profession")
        if not rec["makes"]:
            errors.append(f"{where}: makes nothing")
        # These are not yet ingested. They must stay explicitly unavailable, never be
        # filled with a plausible-looking guess.
        for field in ("reagents", "skillRequired", "taughtBy"):
            if rec[field] is not None:
                errors.append(
                    f"{where}: {field} is set, but no source for it has been ingested")
    return errors


def validate_talents(talents: dict, keystones: dict) -> list[str]:
    """The talent tree must match what the live dump actually showed."""
    errors: list[str] = []
    if not talents:
        errors.append("no talent data")
    for class_id, entry in talents.items():
        where = f"talents for class {class_id}"
        _check_envelope(where, entry, errors)
        nodes = entry["nodes"]
        if not nodes:
            errors.append(f"{where}: no nodes")
        by_spec: dict[str, int] = {}
        for node_id, node in nodes.items():
            if node["spec"] not in entry["specs"]:
                errors.append(f"{where}: node {node_id} has spec {node['spec']!r}")
            if not node["name"]:
                errors.append(f"{where}: node {node_id} has no English name")
            if not node["spellID"]:
                errors.append(f"{where}: node {node_id} has no spell id")
            if not 1 <= node["tier"] <= 7:
                errors.append(f"{where}: node {node_id} tier {node['tier']} is outside 1-7")
            by_spec[node["spec"]] = by_spec.get(node["spec"], 0) + 1
        # The live dump showed exactly these sizes, and they match the published tree sizes.
        if class_id == 11 and by_spec != {"balance": 16, "feral": 20, "restoration": 16}:
            errors.append(
                f"{where}: spec sizes {by_spec} do not match the observed 16/20/16")
        if len(entry["bySpell"]) != len(nodes):
            errors.append(f"{where}: spell ids are not unique across nodes")

    names = {node["name"] for entry in talents.values() for node in entry["nodes"].values()}
    for role, keystone in keystones.items():
        for name in keystone["names"]:
            if name not in names:
                errors.append(f"keystone {role}: {name!r} is not a talent in the tree")
        if not keystone.get("source_url", "").startswith("http"):
            errors.append(f"keystone {role}: no source URL")
    return errors


CONSUMABLE_TIERS = {"budget", "standard", "max"}
CONSUMABLE_ROLES = {"balance", "feral-dps", "feral-tank", "restoration"}


def validate_consumables(items: dict, enchants: dict, rules: list, meta: dict) -> list[str]:
    """Consumables must be sourced, tiered, role-scoped and honest about what is unknown."""
    errors: list[str] = []
    if not items:
        errors.append("no consumables")
    for item_id, row in items.items():
        where = f"consumable {item_id} ({row['name']})"
        _check_envelope(where, row, errors)
        if row["tier"] not in CONSUMABLE_TIERS:
            errors.append(f"{where}: tier {row['tier']!r} is not one of {sorted(CONSUMABLE_TIERS)}")
        if not row["roles"]:
            errors.append(f"{where}: belongs to no role")
        for role in row["roles"]:
            if role not in CONSUMABLE_ROLES:
                errors.append(f"{where}: unknown role {role!r}")
        if not row["effect"]:
            errors.append(f"{where}: no effect text quoted from the source")

    for role, slots in enchants.items():
        if role not in CONSUMABLE_ROLES:
            errors.append(f"enchants: unknown role {role!r}")
        for slot, row in slots.items():
            where = f"enchant {role}/{slot}"
            _check_envelope(where, row, errors)
            if not row["effect"]:
                errors.append(f"{where}: no effect quoted")
            if slot in meta["slotsWithNoEnchant"]:
                errors.append(
                    f"{where}: the source states this slot has no enchant, kit or arcanum")

    # The two unknowns must stay unknown. Claiming the Classic Era elixir rule, or that a
    # temporary weapon buff coexists with the enchant, would be fabricated game knowledge.
    stated = {r["rule"]: r for r in rules}
    for rule in ("elixir-stacking", "oil-or-stone-with-enchant"):
        row = stated.get(rule)
        if not row:
            errors.append(f"stacking rule {rule} is missing")
        elif row["confidence"] != "UNAVAILABLE" or row["stated"] is not None:
            errors.append(
                f"stacking rule {rule}: no source states this, so it must stay UNAVAILABLE")
    if not meta["gaps"]:
        errors.append("no consumable gaps declared, which cannot be right")
    return errors


INCOME_CONFIDENCE = {"PRICE_CHECKED", "CREATOR_CLAIM", "UNVERIFIED", "UNAVAILABLE"}


def validate_farming(farms: dict, meta: dict) -> list[str]:
    """A farm may not carry an income figure without a confidence that justifies it."""
    errors: list[str] = []
    if not farms:
        errors.append("no farming methods")
    for farm_id, row in farms.items():
        prof = row.get("profession")
        # A profession marked optional changes the income, not the access. Saying so without
        # saying why would make the distinction unauditable.
        if prof and prof.get("optional") and not prof.get("note"):
            errors.append(f"farm {farm_id}: profession is optional but no note says why")
    for farm_id, row in farms.items():
        where = f"farm {farm_id}"
        _check_envelope(where, row, errors)
        income = row["income"]
        if income["confidence"] not in INCOME_CONFIDENCE:
            errors.append(f"{where}: income confidence {income['confidence']!r} is unknown")
        has_figure = any(income.get(k) is not None for k in ("low", "typical", "high"))
        if has_figure and income["confidence"] == "UNAVAILABLE":
            errors.append(
                f"{where}: carries an income figure but is marked UNAVAILABLE")
        if not has_figure and income["confidence"] != "UNAVAILABLE":
            errors.append(
                f"{where}: claims {income['confidence']} but states no figure")
        # A figure must trace to something. Inventing one is the failure this guards.
        if has_figure and not income.get("creatorClaim") and not income.get("verdict"):
            errors.append(f"{where}: an income figure with no quoted claim behind it")
        if not row["route"]:
            errors.append(f"{where}: no route")
        if not row["zone"]:
            errors.append(f"{where}: no zone")
    if not meta.get("gaps"):
        errors.append("no farming gaps declared")
    if meta.get("runCap", {}).get("confidence") == "VERIFIED":
        errors.append("the dungeon run cap is community-sourced and cannot be VERIFIED")
    return errors


def validate_talent_builds(builds: dict, talents: dict) -> list[str]:
    """A build must spend the tree's own point budget on talents the tree actually has."""
    errors: list[str] = []
    druid = talents.get(11)
    if not druid:
        errors.append("no Druid tree to check builds against")
        return errors
    names = {node["name"]: node for node in druid["nodes"].values()}
    for role, build in builds.items():
        where = f"build {role}"
        _check_envelope(where, build, errors)
        if build["total"] != druid["maxPoints"]:
            errors.append(
                f"{where}: spends {build['total']} points, the tree allows "
                f"{druid['maxPoints']}")
        for name, rank in build["points"].items():
            node = names.get(name)
            if not node:
                errors.append(f"{where}: {name!r} is not a talent in the tree")
            elif rank > node["maxRanks"]:
                errors.append(
                    f"{where}: {name} at {rank} exceeds its maximum of {node['maxRanks']}")
    return errors
