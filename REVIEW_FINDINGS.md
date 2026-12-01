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

## Round 1 — GPT static review at commit `19672532`, 2026-12-01

Ten findings evaluated. **Eight accepted, two accepted with changes, one rejected.** Every
accepted fix has a regression test that fails without it.

The round's most valuable outcome was not a fix but a research result the review forced:
chasing P0-002 and P1-004 turned up that ForeverDB **publishes numeric stat weights per spec at
level 60**, which replaces our rank-factor heuristic for level 60 characters entirely. That
answers the core of P0-002 with evidence rather than with a better heuristic.

### F001 — stat priorities applied outside the level range their source covers
- **Checkpoint:** C4 · **Reviewer:** GPT · **Date:** 2026-12-01 · **Maps to:** P0-001
- **Claim:** priorities sourced for level 20-30 dungeon content were being applied to
  higher-level characters; scope should be enforced programmatically.
- **Reproduction:** confirmed by reading `Gear.Score`. `scope` existed as prose in the data and
  was never consulted. A level 60 druid got the levelling ordering.
- **Evaluation:** correct, and the worst kind of bug this project can have — it is silent
  extrapolation, which `CLAUDE.md` rule 1 exists to prevent. The scope field was documentation
  pretending to be a control.
- **Status:** **accepted**
- **Action:** every profile now declares `levels {min,max}`. `Gear.ProfileFor(role, level)`
  picks only a profile whose source covers that level; `Gear.Score` and `Gear.Report` refuse
  outside it and name the range. Ranges nothing covers are emitted as declared gaps
  (`Data/StatGaps.lua`) with a written reason, and the UI shows the reason instead of a score.
  `validate_profiles` fails the build if two profiles for one role overlap, so the engine can
  never have to guess. Tests: `test_gear.lua` F001 block, `test_statweights.py`
  `test_overlapping_level_ranges_for_one_role_are_rejected`.

### F002 — Classic-derived data should be opt-in
- **Maps to:** P1-002 · **Status:** **accepted with changes**
- **Claim:** Classic-derived items should be opt-in rather than shown by default.
- **Evaluation:** the risk is real — 4,851 of 11,633 equippable items carry Classic-filled
  stats. But hiding them by default trades one silent error for another: the player stops being
  told about items they can actually obtain, and the omission is invisible. The brief's
  requirement (§17) is *separation and labelling*, which is met, not suppression.
- **What was done instead:** kept on by default, and made the dependency impossible to miss —
  `Gear.ClassicDerivedCount` counts how many of a report's recommendations rest on
  Classic-derived stats and the Gear tab states the number, every such row stays marked, and
  `/fc classic off` turns them off in one command. If the reviewer still disagrees, the change
  is one default.
- **Action:** `Gear.ClassicDerivedCount`, `L.CLASSIC_COUNT`, `handlers.classic`.

### F003 — an owned upgrade below the candidate limit was missed
- **Maps to:** P1-001 · **Status:** **accepted**
- **Claim:** `Gear.Report` only inspected the top-ranked candidates, so an owned item that
  ranks below the limit is never reported as equippable now.
- **Reproduction:** a real bug. With `limit = 3`, an owned chest ranked 20th in the dataset was
  invisible, even though the player could equip it immediately.
- **Evaluation:** correct and user-visible. It defeats one of the alpha's stated purposes.
- **Action:** `Gear.OwnedForSlot` scores **every** item in bags, bank and equipped for the
  slot, independently of the global ranking, and `Gear.Report` takes its owned upgrade from
  that list. Test: `test_gear.lua` takes the *lowest*-ranked candidate from a 30-deep list,
  puts it in the bags, and asserts it is reported.

### F004 — an owned item was filtered out by the acquisition check
- **Maps to:** P1-001 (second half) · **Status:** **accepted**
- **Claim:** availability filtering should not apply to an item already owned.
- **Evaluation:** correct, and it was a second path to the same user-visible failure: an owned
  item whose source data is unknown was dropped by `requireObtainable`, although acquisition is
  irrelevant for something in your bags.
- **Action:** `Gear.Candidates` keeps a candidate when `owned` is true regardless of
  availability.

### F005 — the Bear Form armour multiplier
- **Maps to:** P1-003 · **Status:** **accepted**
- **Claim:** "increased by 180%" implies a multiplier of 2.8, not 1.8.
- **Evidence checked:** the source says *"Bear Form adds 180% armor from items"* and *"Bear Form
  raises the armor from your items by 180%"* — https://foreverdb.net/class/Druid/pve, retrieved
  2026-12-01, build 1.60.1.71139. Both readings are an increase **of** 180%, so x2.8.
- **Evaluation:** the reviewer's arithmetic is right and our 1.8 was wrong. Note the finding
  only matters for the ordering-based profile: the published level 60 weights price armour at
  0.15 themselves, so applying a multiplier there would count armour **twice**. The engine now
  applies it to the ordering method only.
- **Still unverified:** the multiplier has not been checked against the game. Tracked as
  `AUDIT_HANDOFF.md` assumption A5. Dire Bear Form (level 40) has its own, unstated multiplier
  and is not modelled.
- **Action:** multiplier moved into the data as `bearArmorMultiplier: 2.8`, applied only for
  `method == "stat-ordering"`. Tests assert the value, the arithmetic, and its absence from the
  level 60 profile.

### F006 — equipment compatibility
- **Maps to:** P1-005 · **Status:** **accepted**
- **Reproduction:** three real defects in `INV_TYPES_FOR_SLOT` and `Gear.Usable`:
  ranged inventory types (15, 25, 26) were accepted as main-hand candidates; shields (14) were
  accepted in the off hand with no proficiency gate, so **a Druid could be recommended a
  shield**; and only `Cloth/Leather/Mail/Plate` were gated, leaving `Shield` and `Idol`
  ungated.
- **Evaluation:** correct. This was the finding most likely to produce a visibly absurd
  recommendation.
- **Action:** the slot map was rewritten with per-slot comments; `GATED_ARMOR_SUBCLASSES` now
  includes Shield, Idol, Libram, Totem and Sigil; `Gear.Usable` takes the slot and refuses an
  off-hand weapon unless the class can dual wield (`DUAL_WIELD_CLASSES`, written with its
  source: vanilla rules); and `Gear.ResolveConflicts` runs a set-level pass so a two-handed
  main hand blocks the off hand and a unique-equipped item is never recommended in both halves
  of a ring or trinket pair. Tests cover each case, including that a bow is not a main-hand
  candidate and a Druid is never offered a shield.

### F007 — availability treated unknown provenance as obtainable
- **Maps to:** P1-006 · **Status:** **accepted**
- **Claim:** `Gear.Obtainable` returned true when provenance was missing, and compared phases
  by equality rather than cumulatively.
- **Reproduction:** both confirmed by reading the function. `if not current or not prov or
  prov.phase == current then return true end` — a missing envelope returned *obtainable*, which
  inverts this project's own rule that absence is `UNAVAILABLE`.
- **Evaluation:** correct on both counts. The equality bug is latent today, because every row is
  `pre-raid`, but it would have made every pre-raid item vanish the moment the phase advanced —
  eight days away.
- **Action:** replaced with `Gear.Availability` returning `"confirmed" | "future" | "unknown"`.
  Unknown is never obtainable. Phases compare by index through `Util.PhaseIndex`, so content
  unlocked earlier stays unlocked. The Gear tab shows a non-confirmed state next to the item.

### F008 — scoring method does not model caps, sets or item interactions
- **Maps to:** P0-002 · **Status:** **accepted with changes**
- **Claim:** median normalisation is a heuristic, not evidence of relative stat value; and the
  engine ignores stat caps, diminishing returns, set bonuses and item interactions.
- **Evaluation:** both halves are right, and the first half is the more important. It is also
  what the research this finding prompted has now largely removed: ForeverDB publishes
  **numeric stat weights** per Druid spec at level 60, so for level 60 characters the engine no
  longer normalises anything — `score = Σ weight × value`, with the source's own numbers.
  Four profiles now use published weights; three levelling profiles still use the ordering
  method and say so in the UI, because an ordering is all their source gives.
- **Deferred, with reasons:** stat caps and diminishing returns need Forever-specific numbers
  nobody has published — the engine stays linear and the UI says so. Set-bonus and whole-set
  optimisation needs item-set data the pipeline does not yet ingest, and is Phase 3 work on
  `phase/3-progression-planner`. Sensitivity testing of unstable rankings is accepted in
  principle and not yet written.
- **Not accepted:** "never present a heuristic ranking as definitive BiS" — already honoured.
  No UI string says BiS; the tab is "Gear", every number is labelled a score, and the method,
  scope, source URL and the source's own caveat are shown beneath every recommendation.

### F009 — Feral Cat and Restoration Raid had no usable profile
- **Maps to:** P1-004 · **Status:** **accepted**
- **Evaluation:** correct, and it blocked one of the user's two main roles.
- **Action, from research prompted by this finding:** Feral **melee DPS at level 60 is now
  sourced** from ForeverDB's simulator (`1 attack power = 1`: hit 3.72, Agility 2.49, Strength
  2.4) and is selectable with `/fc role feral-dps`, because the Feral tree covers bear and cat
  and the client offers no way to tell which the player means. Its limits are recorded: the
  source does not say cat or bear, and the set covers only four stats, so it undervalues crit,
  haste and weapon damage. Restoration at level 60 is now a published weight set, which the
  source does not split between dungeon and raid — so we do not split it either. Cat DPS below
  level 55 and all PvP weights remain **declared gaps** with written reasons.

### F010 — repository visibility discrepancy
- **Status:** **rejected as a discrepancy** (the observation itself was accurate)
- **Claim:** `WOWForeverCompanion` is public, which conflicts with an earlier report that the
  redundant repository had been made private.
- **Evidence:** both states were real, in sequence. The repository was created by another of the
  user's own sessions at 14:56 UTC and was public. It was set to private during this session at
  roughly 15:02 UTC as a precaution, the user then confirmed it was theirs and asked for it to
  be made public again, and it was. The user subsequently asked for the Phase 2 code to be
  pushed there as well, so its contents are public **by the owner's decision**.
- **Evaluation:** not a discrepancy and not a leak — a timeline. No credential was ever in
  either repository; the tree was scanned before each push.
- **Action:** none on the repositories. Recorded here so the sequence is on the record.

## Round 1 — what was deferred

| Item | Where it goes |
|---|---|
| Stat caps and diminishing returns | blocked: no published Forever numbers |
| Whole-set optimisation and set bonuses | `phase/3-progression-planner`; needs item-set ingestion |
| Sensitivity tests for unstable rankings | `phase/3-progression-planner` |
| Level 36-54 and PvP profiles | declared gaps; blocked on sources |
| Reading the Blizzard policy text | `BLIZZARD_COMPLIANCE.md` §2; needs an authenticated session |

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
