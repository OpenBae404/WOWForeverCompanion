# TEST_PLAN

Three layers, kept visibly separate per brief §18: **offline** (pytest / Lua stubs), **mocked**
(stubbed WoW API), **live** (in game, by hand, recorded with build + date).

## Offline — pipeline (`pytest`)
- schema: every emitted row carries a complete provenance envelope; a row without one fails
- confidence vocabulary is closed; an unknown value fails
- cross-reference: every `ItemSources` entry points at a known item; every recipe's reagents exist
- phase filter: an item whose `phase` is later than the current phase is never `obtainable`
- `CLASSIC_DERIVED` rows land in their own file and never in the Forever-sourced file
- conflict resolution emits a discrepancy record and picks the documented winner
- determinism: two builds from the same cache produce byte-identical Lua
- `--offline` build succeeds with the network unavailable
- emitted Lua parses (`luac -p`)
- counts match the source's own `meta.json`

## Mocked — addon engines (Lua 5.1 + stub API)
- gear scoring: known fixture items rank in the stated order for a given weight set
- set-level pass: set bonus, unique-equipped, and a stat cap each change the chosen set
- proficiency filter: a Druid is never offered a sword or mail
- equipped vs owned vs acquire: an owned upgrade appears under "equip now", not "acquire"
- role inference: fixture trait-point distributions map to Feral DPS / Feral Tank / Resto / Balance
- scanner: empty bags, no professions, level 1, missing item data, and a `_partial` bank each
  render without error and without fabricating zeros
- restriction gate: the scanner refuses to run while a restriction is flagged, and re-runs after
- secret guard: a `secretwrap`-style stub value never reaches logic or SavedVariables
- SavedVariables: fresh install, upgrade from the previous version, and a hand-corrupted value
- localization: every `L["key"]` used exists in enUS; deDE gaps fall back visibly, not blankly

## Live — in game (record build and date for each)
Blocking checks before the MVP is called done:
1. The addon loads on the live client with no Lua error; `/fc` opens.
2. SavedVariables survive `/reload`, a clean logout, and a cold restart.
3. The scanned profile matches the character sheet by hand on every field.
4. `C_Traits` role inference is correct for Feral, Restoration and Balance.
5. No taint or blocked-action error when opening the UI during and after combat.
6. Bag and bank reads return full item data; `_partial` is set honestly when they do not.
7. A tooltip upgrade marker appears on a known upgrade and not on a known downgrade.
8. Entering combat with the UI open produces no error.

Probe questions still open are in `API_COMPATIBILITY.md` §Open and `RESEARCH.md` §8.

## Performance budget
- addon memory after a full scan: under 15 MB
- full character scan: under 250 ms, and never during combat
- UI open to first paint: under 100 ms
- generated data modules: load lazily per tab, not at `ADDON_LOADED`
