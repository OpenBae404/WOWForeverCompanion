# THEORYCRAFTING

**Status: empty on purpose.** The brief forbids inventing stat weights, and no Forever-specific
weights have been sourced yet. This file fills in Phase 2/3 from cited sources, and the gear
engine reads only what is written here.

## Rules
1. Every weight set carries `source_url`, `retrieved`, `client_build`, `phase`, `confidence`.
2. No weight is derived, interpolated, or guessed by us. If a source gives weights for level 60
   raid Feral only, we do not extrapolate to level 42 leveling Feral — we mark that profile
   `UNAVAILABLE` and the UI says so.
3. Classic Era / SoD weights are never reused as Forever weights, even as a placeholder.
4. The UI shows the citation next to the score, and the user can edit any weight.

## Candidate sources (to read in Phase 2)
- ForeverDB class guides, PvE/PvP pages, talent calculators, tier lists, gear planner, DPS
  simulator — `https://foreverdb.net/class/Druid` and siblings. Requires reading the site; the
  API's `classes` endpoint may expose it structurally.
- Class Discords and community guides, treated as `COMMUNITY_ESTIMATE`.

## Open questions
| Question | Why it matters |
|---|---|
| Feral DPS weights at 60, pre-raid | the primary MVP target |
| Feral Tank weights, and whether Forever changed druid tanking (armor/dodge caps) | second MVP target |
| Restoration dungeon vs raid weights (mp5 vs throughput split) | user's main healing role |
| Balance weights and whether spell hit/crit caps differ on Forever | third role |
| Weapon damage vs stat trade-off for Feral (Forever may have changed the feral attack-power conversion) | changes the whole weapon ranking |
| Stat caps and diminishing returns on Forever | brief §6 requires them |
| Buff/consumable stacking rules on Forever | brief §9; must not be assumed from Classic |
| Legacy perks' effect on stat value | Forever-only system, no Classic analogue |
