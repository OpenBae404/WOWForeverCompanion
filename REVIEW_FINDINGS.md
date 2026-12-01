# REVIEW_FINDINGS

The log of independent review. One entry per finding, with our evaluation and what we did.

Findings are **evaluated, not accepted.** A reviewer's claim is treated exactly like any other
source: it must cite something checkable. A finding that cannot be reproduced, or that rests on
Classic Era or Retail behaviour rather than Forever behaviour, is recorded as **rejected** with
the reason. Agreeing with a confident reviewer who is wrong would put fabricated game data into
the addon, which is the one thing this project must not do.

## How a finding is handled

1. **Reproduce it.** If it is about data: `cd pipeline && python -m forevercompanion_data.cli
   report`, or a query against the source. If it is about code: a failing test first.
2. **Check the source.** Forever-specific evidence with a URL, a date and a client build, or an
   in-game observation. Classic Era, Season of Discovery and Retail behaviour do not settle a
   Forever question (`RESEARCH.md` §2).
3. **Decide:** `accepted`, `accepted-with-changes`, `rejected`, or `deferred` with a reason.
4. **Record it below**, then fix it on a feature branch with a test that would have caught it.

## Status vocabulary

| Status | Means |
|---|---|
| `open` | logged, not yet evaluated |
| `accepted` | reproduced and fixed as described |
| `accepted-with-changes` | the problem is real, the proposed fix was not taken; says why |
| `rejected` | not reproducible, or the evidence does not apply to Forever |
| `deferred` | real, out of the current phase; linked to the `PROJECT_PLAN.md` item |

## Review checkpoints

Each checkpoint is a tagged commit on `main` plus a request for review. See `CONTRIBUTING.md`
for the mechanics. Repository: <https://github.com/OpenBae404/ForeverCompanion> (private).

| # | Checkpoint | State | Reviewed at |
|---|---|---|---|
| C1 | Research and technical feasibility | **ready for review** | commit `4416d49`, tag `checkpoint/c1-research` |
| C2 | Architecture and data schema | **ready for review** | same commit; `ARCHITECTURE.md`, `DATA_SCHEMA.md` |
| C3 | Initial functional MVP | **ready for review (offline only)** | commit `6d46f90`, tag `checkpoint/c3-mvp` |
| C4 | BiS and gear optimization | partially ready — engine built, weights sourced for 3 of 5 Druid roles | `Modules/Gear.lua`, `THEORYCRAFTING.md` |
| C5 | Gold farming and crafting | not started (Phase 4) | — |
| C6 | Talent and consumable recommendations | not started (Phase 3/4, needs the ForeverDB key) | — |
| C7 | Full integration | not started (Phase 5) | — |
| C8 | Release readiness | not started (Phase 6); blocked on the licence question in `AUDIT_HANDOFF.md` §5 | — |

**Start with `AUDIT_HANDOFF.md`.** §9 lists where review is most valuable and §7 lists every
unverified assumption, in priority order.

## Findings

_None yet. The first entry will be added when the first review arrives._

<!--
Template — copy for each finding:

### F001 — <one-line claim>
- **Checkpoint:** C<n>
- **Reviewer:** <who>
- **Date:** YYYY-MM-DD
- **Claim:** what the reviewer says is wrong.
- **Evidence given:** their citation, verbatim or linked.
- **Reproduction:** exactly what we ran, and what came back.
- **Evaluation:** our reading of it, including whether the evidence is Forever-specific.
- **Status:** open | accepted | accepted-with-changes | rejected | deferred
- **Action:** commit or branch that resolves it, and the test that now covers it.
-->
