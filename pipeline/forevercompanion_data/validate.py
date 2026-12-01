"""Hard gate. A build that fails any check emits nothing (TEST_PLAN.md §Offline)."""

from __future__ import annotations

from .normalize import CURRENT_PHASE, PHASES, SOURCE_KINDS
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
    phase_ids = {p["id"] for p in PHASES}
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
            if phase not in phase_ids:
                errors.append(f"{where}: unknown phase {phase!r}")
            if phase != CURRENT_PHASE:
                errors.append(f"{where}: future-phase row in the obtainable dataset")

    if not prof:
        errors.append("no proficiency data: the gear engine cannot filter by class")

    return errors


def assert_valid(*args) -> None:
    errors = validate(*args)
    if errors:
        head = "\n  ".join(errors[:25])
        more = f"\n  ... and {len(errors) - 25} more" if len(errors) > 25 else ""
        raise ValidationError(f"{len(errors)} validation error(s):\n  {head}{more}")


def validate_weights(weights: dict, scales: dict) -> list[str]:
    """A weight profile is either fully sourced, or declared UNAVAILABLE with no factors."""
    errors: list[str] = []
    if not scales:
        errors.append("no stat scales: an ordering cannot be turned into a score")
    for pid, rec in weights.items():
        _check_envelope(f"weights {pid}", rec, errors)
        conf = rec.get("prov", {}).get("confidence")
        factors = rec.get("factors") or {}
        if conf == "UNAVAILABLE":
            if factors:
                errors.append(f"weights {pid}: UNAVAILABLE profile must carry no factors")
            continue
        if not factors:
            errors.append(f"weights {pid}: no factors but confidence is {conf}")
        if rec.get("prov", {}).get("source_url") in (None, "", "none"):
            errors.append(f"weights {pid}: scored profile without a source URL")
        if not rec.get("caveat"):
            errors.append(f"weights {pid}: no source caveat recorded")
        unknown = [s for s in factors if not any(s in row for row in scales.values())]
        if unknown:
            errors.append(f"weights {pid}: no measured scale for {unknown}")
    return errors


def assert_weights_valid(weights: dict, scales: dict) -> None:
    errors = validate_weights(weights, scales)
    if errors:
        raise ValidationError("\n  ".join(["weight validation failed:"] + errors))
