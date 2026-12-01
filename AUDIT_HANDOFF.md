# AUDIT_HANDOFF

The single file an independent reviewer should read first. It states what is built, what is not,
what is assumed, and what has actually been tested — including what has *not*.

**Repository:** <https://github.com/OpenBae404/ForeverCompanion> (private)
**First live test done 2026-12-01** — the addon loads and runs on build `71139`. Two P0 defects
found that offline testing could not see. See `docs/live-tests/2026-12-01-alpha1.md`.
**Last updated:** 2026-12-01 · **Branch:** `main` · **Release:** `v0.1.0-alpha.3` (pre-release)
**Phase:** 2 (functional MVP), alpha.2, **partially verified in game**

Reproduce every claim in §8 with `./tools/check.sh`. CI runs the same script on every push and
pull request, so the Actions tab is an independent record of the test results below.

---

## 0. Since the last handoff

**Round 3 — interface overhaul (alpha.3).** A design system (`UI/Theme.lua`, `UI/Widgets.lua`),
a navigation shell with all fourteen planned modules, the Character & Gear panel with a
feature-detected 3D model and slot ring, a gear planner with thirteen counted filters and saved
lists, and progression, professions and settings panels. Filter and list logic live in
`Modules/` as pure functions so they are unit-tested: 247 engine assertions now, up from 181.
Seven modules have no data yet and say exactly which dataset they are waiting for.
See `UI_DESIGN.md`. Compliance re-audited for the new widget and item APIs
(`BLIZZARD_COMPLIANCE.md` §3a); `C_EquipmentSet` is deliberately unused because it can change
what the player wears.


**Round 2 — the first live test happened.** The addon initialised, rendered, loaded all eleven
data modules, scanned a level 60 deDE Skyborne Druid and produced recommendations. Four findings,
two of them P0, all four fixed in alpha.2:

- **F011:** the pipeline was stamping the dataset *build's* phase onto every acquisition row, so
  Naxxramas, Blackwing Lair and Ahn'Qiraj loot was recommended during pre-raid. Phase is now
  derived from the item's own source zone, cited per entry; 14,058 rows are `unknown`.
- **F012:** `UnitClass`'s localised first return was used as a data key, so on a German client
  **every equipment proficiency check was skipped.** Now keyed by numeric class id and failing
  closed.
- **F013:** the profession scanner used the wrong API and listed every skill line the client
  knows. A second bug surfaced while fixing it: `GetProfessions()` returns nils between values.
- **F014:** the dashboard did not show what each recommendation rested on.

**What this says about the test suite:** 136 offline assertions passed while both P0s were live.
Neither was findable offline — one needed a German locale, the other a level 60 character whose
best-scoring items are raid loot. The stub now defaults to `"Druidin"` and the five reported
items are named in a regression test, so neither can come back silently.

### Still unverified after live test 1
SavedVariables across a cold restart · inventory accuracy against the bags · automatic
talent-based role inference (the role was pinned by hand) · behaviour under combat restriction ·
bank access · item tooltips · memory and load time.


- **Round 1 review evaluated:** 10 findings, 8 accepted, 2 accepted with changes, 1 rejected.
  Full reasoning in `REVIEW_FINDINGS.md`. Each accepted fix has a regression test.
- **Scoring model replaced for level 60.** Research prompted by findings F008/F009 found that
  ForeverDB publishes numeric per-point stat weights per Druid spec. Four profiles now use the
  source's own numbers; only the three levelling profiles still derive from an ordering.
  **This removes the single most contestable decision in the project for level 60 characters.**
- **Profiles are level-scoped** and the engine refuses to extrapolate; gaps are declared data.
- **Feral cat DPS now exists** at level 60.
- **Compliance audit done** (`BLIZZARD_COMPLIANCE.md`). One real defect found and fixed: the
  restriction gate failed *open*. `tools/check_compliance.py` is in CI.
- **Alpha released:** `v0.1.0-alpha.1`, a 644 KB ZIP of conventional addon files.
- **Still zero in-game verification.** `docs/LIVE_TEST.md` is the checklist; it is the only
  thing standing between this and real confidence.

## 1. One-paragraph status

ForeverCompanion is an out-of-combat character progression advisor for *World of Warcraft:
Forever*. Phase 0 (research), Phase 1 (architecture) and the first half of Phase 2 (functional
MVP) are done. A Python pipeline turns a public Forever dataset into provenance-stamped Lua
modules; the addon scans the character, infers its role from the talent trees, and ranks gear per
slot. Everything is verified offline — 40 pipeline tests, 82 engine assertions against the real
generated dataset, a static addon check and a Lua syntax gate. **Nothing has been run inside the
game client.** Every platform claim in `RESEARCH.md` comes from third-party repositories, not
from our own observation.

## 2. Implemented

| Area | State | Where |
|---|---|---|
| Data pipeline: fetch → normalize → validate → emit Lua | working, reproducible, `--offline` capable | `pipeline/forevercompanion_data/` |
| Provenance envelope on every data row | enforced by a hard validation gate | `schema.py`, `validate.py` |
| `CLASSIC_DERIVED` separation | 4,851 rows in their own file, never mixed | `normalize.py`, `Data/ItemsClassic.lua` |
| Generated dataset (build `1.60.1.71139`) | 6,782 Forever + 4,851 Classic-derived equippable items, 39,450 acquisition rows over 9,224 items, 4,330 distinct sources | `addon/ForeverCompanion/Data/` |
| Addon bootstrap, SavedVariables + numbered migrations | written, **never run in game** | `Core/Init.lua` |
| Restriction / secret-value gate | written, unit-tested against a stub | `Core/Restrictions.lua` |
| Character scanner | written, **never run in game** | `Modules/Scanner.lua` |
| Role inference from `C_Traits` | written, tested on fixtures; **the live `C_Traits` shape is unverified** | `Modules/Role.lua` |
| Gear scoring, filters, equip-now vs acquire, top upgrades | working, tested against the real dataset | `Modules/Gear.lua` |
| Stat profiles: 4 published-weight (level 55-60) + 3 ordering (level 20-35) + 3 declared gaps | each with URL, date, build, level range, verbatim quote and the source's caveat | `pipeline/data/statprofiles.json`, `THEORYCRAFTING.md` |
| Level-scope enforcement, three-state availability, set-level conflict pass, owned-item evaluation | working, regression-tested | `Modules/Gear.lua` |
| Compliance checks in CI | working, verified to bite | `tools/check_compliance.py`, `BLIZZARD_COMPLIANCE.md` |
| UI: Dashboard + Gear tabs, item tooltips, provenance footer | written, **never rendered** | `UI/` |
| Slash commands `/fc`, `bis`, `scan`, `role`, `debug` | written, **never run** | `Core/Commands.lua` |
| Static addon check (LuaJIT bytecode: global writes, dead Classic APIs) | working | `tools/check_addon.py` |
| enUS + partial deDE localization | enUS complete for shipped strings; deDE partial with visible fallback | `Locale/` |

## 3. Not implemented

Everything below is scoped in `PROJECT_PLAN.md` and deliberately absent, not forgotten.

- **Phase 3:** progression planner (`Plan.lua`), dungeon ranking by upgrades held, readiness
  score, multi-role gear profiles, talent/build advisor, reputation and attunement planners.
- **Phase 4:** professions and recipes, shopping lists net of owned materials, consumable prep
  profiles, farm ranking, farming session tracker.
- **Phase 5:** the other eight classes (only Druid has sourced weights and tree mappings),
  instance/raid database, companion CLI, TomTom integration, performance pass, full deDE.
- **Not planned, platform-closed:** any simulation, any measured DPS/HPS, anything derived from
  the combat log, any in-combat advice. See §6.
- **Bank scanning** is a stub: the bank is only readable with its frame open, so the scanner
  records `_partial.bank` and the UI says "not scanned" rather than reporting an empty bank.
- **Enchants** are not in the dataset yet, so "missing enchants" (brief §5) is absent.
- **No stat caps and no diminishing returns.** No Forever values are published. Scoring is
  linear and the UI says so.

## 4. Architectural decisions a reviewer should check

Full list with rationale in `PROJECT_PLAN.md` §Decisions. The load-bearing ones:

1. **Forever is a retail client.** Interface `16001`, detected by
   `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`, never by a numeric build threshold. If this is wrong,
   nothing works. Evidence: two independent third-party repositories.
2. **Out-of-combat only.** All scanning passes `Core/Restrictions.lua`, which refuses while any
   `Enum.AddOnRestrictionType` is active and retries on `PLAYER_REGEN_ENABLED`.
3. **Weighted score, never a performance figure.** Forced by §6.
4. **Scoring method:** `Σ rankFactor[stat] × value[stat] / measuredScale[band][stat]`. The
   ordering is quoted; the scale is measured from the dataset; the rank factor is the single
   declared judgement, user-editable. **This is the most contestable decision in the project and
   the one most worth attacking.** See `THEORYCRAFTING.md`.
5. **Consume existing databases, do not re-datamine.** Everloot and ForeverDB already do that
   job. No Everloot code is vendored (AGPL-3.0 would propagate); its `observed/` data is usable
   under CC BY-SA 4.0 with attribution.
6. **Key character data by `UnitGUID`.** `GetRealmName()` returns `""` on Forever.
7. **Role is inferred, not read.** `GetSpecialization` does not exist.
8. **`CLASSIC_DERIVED` is a confidence value, not a footnote**, stored in separate files.
9. **GPL-3.0** for our code, chosen for compatibility with Questie- and AllTheThings-derived data.

## 5. Known bugs and limitations

| Item | Severity | Detail |
|---|---|---|
| Nothing is verified in game | **blocking** | The addon has never been loaded by the client. It may fail at `ADDON_LOADED`. |
| `Role.FERAL_TANK_NODES` / `FERAL_DPS_NODES` are empty | medium | Bear-versus-cat is now a user choice (`/fc role feral-dps`) rather than a guess. A live `C_Traits` node dump would make it automatic. |
| **No recommendations at all at levels 36-54** | high, by design | Nothing published covers that range. Declared as a gap with a written reason; the engine refuses to extrapolate. |
| Feral cat DPS below level 55 and all PvP weights score nothing | high, by design | Declared gaps. The UI states the reason. |
| The level 60 Feral DPS weight set covers only 4 stats | medium | From ForeverDB's simulator; it undervalues crit, haste and weapon damage, and the source does not say cat or bear. |
| No stat caps, diminishing returns, set bonuses or whole-set optimisation | high | Caps are blocked on unpublished Forever numbers. Set optimisation needs item-set ingestion; Phase 3. |
| The Blizzard policy text was never read | high, process | It redirects to a Battle.net login. Its clauses are deliberately not quoted. `BLIZZARD_COMPLIANCE.md` §2. |
| 7,500 Forever items are hidden in the client | high, external | No public dataset has their stats. BiS lists are provisional by construction. |
| 4,851 of 11,633 equippable items have Classic-filled stats | high, external | Flagged `CLASSIC_DERIVED`, shown in the UI, togglable. |
| 2,409 items have no known source | medium | They are excluded from "acquire" lists when `requireObtainable` is set. |
| No stat caps or diminishing returns | medium | Linear scoring overvalues hit near its cap. |
| `gblaku/wow-forever-kb` has no licence | medium, legal | Fine for development; must be resolved before any public release. See `THIRD_PARTY_NOTICES.md`. |
| Bank contents stale/unread | medium | See §3. |
| `UI/` panels have no automated test | medium | The filter and saved-list logic is unit-tested in `Modules/`; the panels themselves are syntax-checked only. A frame-level stub was judged not worth its cost. |
| Seven modules are stubs | high, by design | Dungeons, gold farming, recipes, talents, consumables, enchants, reputation and shopping. Each names the dataset it needs. `UI_DESIGN.md` has the inventory. |
| The 3D model is unverified in game | medium | Widget types cannot be confirmed from an API dump. It is feature-detected and falls back to a grid, but neither path has been seen running. |
| `INV_TYPES_FOR_SLOT` is hand-written | medium | The inventory-type → slot map was written from retail knowledge, not read from the client. A wrong entry silently drops or misplaces candidates. **Worth reviewing.** |
| Ring and trinket slots are scored independently | low | Slot 11 and 12 can both recommend the same item; unique-equipped is stored but not yet enforced across slots. |
| deDE is partial | low | Missing keys fall back to enUS; an untranslated key renders `[KEY]`. |

## 6. Platform limits that are not our choice

Established in `RESEARCH.md` §3 from third-party live-client observation:

- `C_CombatLog.IsCombatLogRestricted()` is **always true**. No addon on Forever can read the
  combat log.
- `UnitHealth` and `UnitPower` are **secret even out of combat**. There is no legal
  `if UnitHealth("player") < x`.
- Auras, cooldowns and unit stats go secret during **any** fight, open-world included.
- The Encounter Journal does not exist.
- Blizzard publishes no Forever auction API.

Consequence: no simulation, no measured DPS/HPS, no rotation assistance, no combat-log-derived
farm metrics. A reviewer asking for any of those should be pointed here.

## 7. Unverified game data and assumptions

Marked so a reviewer can attack them in priority order.

| # | Assumption | Why it matters | How to settle it |
|---|---|---|---|
| A1 | SavedVariables persist on the current build (beta bug fixed in 1.60.1.70009) | every persistent feature | load the addon, `/fc scan`, `/reload`, cold restart |
| A2 | `C_Traits` exposes the Camelot combat config via `C_ClassTalents.GetActiveConfigID` and tree names match `Role.TREE_PROFILES` | role inference | `/fc debug` on a live Druid |
| A3 | `C_Item.GetItemInfo` returns full stats for bag/bank items without `RequestLoadItemDataByID` warming | scanner completeness | observe after a cold login |
| A4 | `INV_TYPES_FOR_SLOT` is correct for Forever | gear candidate filtering | compare against a live character's slots |
| A5 | Bear Form multiplies item armor by **2.8** ("raises ... by 180%"), and only the ordering profile should apply it | bear scoring at levels 20-35 | compare the character sheet in and out of Bear Form |
| A11 | ForeverDB's published level 60 weights are usable as per-point weights in a Pawn-style sum | all level 60 scoring | compare our ranking against ForeverDB's own BiS page per slot |
| A12 | The level 60 Feral simulator weights describe cat, not bear, damage | cat recommendations | the source does not say; ask ForeverDB or compare with its feral BiS picks |
| A6 | ForeverDB's Druid stat orderings are usable guidance at the player's actual level | all scoring | they are the source's own words, scoped to levels 20–30 |
| A7 | `C_TradeSkillUI.GetAllProfessionTradeSkillLines` exists and enumerates professions on Forever | profession scan | `/fc debug` |
| A8 | Drop chances in the dataset, which originate from vmangos' Classic database, resemble Forever's | acquisition effort | cross-check against Everloot's 3-install figures |
| A9 | `GameTooltip:SetItemByID` works for items the client has not cached | tooltips | hover an unowned item |
| A10 | A Forever build of TomTom exists | waypoints (Phase 5) | search the addon sites |

## 8. Tests — what passed, what was not run

`./tools/check.sh` runs everything below. Latest local run, 2026-12-01:

| Suite | Result |
|---|---|
| addon static check (`tools/check_addon.py`) | **pass** — 22 Lua files, Interface 16001, no disallowed global writes, no dead Classic API calls |
| Lua syntax gate (`luajit -bl`, every file) | **pass** |
| pipeline tests (`pytest`) | **pass** — 52 tests |
| data validation (`cli verify`) | **pass** — 6,782 / 4,851 / 39,450 rows |
| addon engine tests (`luajit tests/lua/run.lua`) | **pass** — 247 assertions against the real generated dataset |
| CI (`.github/workflows/checks.yml`) | **pass** on `main` — the same script as locally, on a fresh clone |
| **in-game smoke tests** | **partially run, 2026-12-01.** Load, UI, scan, dataset, recommendations, slash commands and restriction detection confirmed on build `71139`. SavedVariables persistence, inventory accuracy, automatic role inference, combat behaviour, bank, tooltips and performance remain open. |
| UI rendering | **not tested.** Syntax-checked only. |
| `deDE` strings in the client | **not tested.** |
| multi-character / multi-role SavedVariables | **not tested in game.** |
| performance budget (`TEST_PLAN.md` §Performance) | **not measured.** The dataset is 4.5 MB of Lua; load time and memory are unknown. |

Bugs these checks have found so far:

1. `Restrictions.Scrub` tested table-ness before secret-ness, so a secret *table* would have been
   recursed into instead of dropped. Found by the engine tests; fixed in the Phase 2 commit.
2. `tools/check.sh` used the interpreter as a relative path from inside `pipeline/`, and ran data
   validation with `--offline` against a cache that a fresh clone does not have. Found by CI's
   first run; fixed in PR #1.

## 9. Where independent review is most valuable

In descending order of expected value:

1. **The scoring method** (`THEORYCRAFTING.md`, `pipeline/statweights.py`,
   `Modules/Gear.lua:G.Score`). Is dividing a declared rank factor by a measured stat median a
   defensible way to turn an ordering into a score? Where does it rank items wrongly? The hit-cap
   problem is the obvious attack.
2. **`INV_TYPES_FOR_SLOT`** (`Core/Util.lua`) — hand-written, silently wrong if an entry is off.
3. **The `CLASSIC_DERIVED` boundary.** Does anything Classic-derived leak into a place the UI
   presents as Forever truth? Reproduce with `cli report`.
4. **Research claims in `RESEARCH.md`.** Every one is third-party. Check the citations;
   especially §2 (retail client), §3.2 (no combat log) and §3.6 (SavedVariables fixed).
5. **Licence exposure** (`THIRD_PARTY_NOTICES.md`): the unlicensed `wow-forever-kb` dependency,
   the AGPL boundary with Everloot, the ForeverDB attribution obligation.
6. **Validation completeness** (`pipeline/validate.py`). What invalid dataset would pass?
7. **The secret-value discipline** (`Core/Restrictions.lua`, every `Safe()` call site). A missed
   guard is a Lua error in combat.
8. **Pipeline determinism.** Two builds from one cache must be byte-identical; is the test
   actually proving it?

How to reproduce anything: `./tools/check.sh`; `cd pipeline && python -m
forevercompanion_data.cli report` for the data-quality numbers.

## 10. Recommended next steps

1. **Load the addon in game and run the eight blocking checks** in `TEST_PLAN.md` §Live. Until
   then every claim above is theoretical. Settle A1, A2, A4, A7 at the same time.
2. **Dump `C_Traits` on a live Druid** and fill `Role.FERAL_TANK_NODES` / `FERAL_DPS_NODES`, so
   bear and cat stop sharing a profile.
3. **Measure load time and memory** against the `TEST_PLAN.md` budget; make
   `Items`/`ItemSources` load on demand if the 4.5 MB dataset costs too much.
4. **Add the ForeverDB source** once the key exists: spells, talent trees, professions,
   consumables, and the `liveClient` patch-change detector. Check whether the `/bis/...` pages
   are reachable through the API — they already carry the 2xxxxx-range Forever items the keyless
   dataset lacks.
5. **Source level-60 and cat-DPS stat orderings**, then remove the two `UNAVAILABLE` profiles.
6. **Enforce unique-equipped across ring and trinket pairs.**
7. **Add enchants to the dataset** to close brief §5's "missing enchants".
