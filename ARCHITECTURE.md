# ARCHITECTURE

Three components, as the brief §16 sets out. The addon is the product; the pipeline makes its
data; the companion app is optional convenience.

```
  ┌─ A. addon/ForeverCompanion ──────────────────────────────┐
  │  Scanner ──► CharacterProfile (SavedVariables, by GUID)  │
  │                     │                                    │
  │  Data/*.lua ───► Engines ──► UI (ScrollBox + Settings)    │
  │  (generated)     gear · plan · farm · craft · consum.     │
  └──────────────────────────────────────────────────────────┘
          ▲
          │ generated, versioned, provenance-stamped
  ┌─ B. pipeline/ (Python) ──────────────────────────────────┐
  │  fetch ─► normalize ─► validate ─► resolve ─► emit Lua   │
  │   │ cache (ETag)        schema      conflicts   manifest │
  │   └── gblaku-kb · ForeverDB · Everloot · Questie         │
  └──────────────────────────────────────────────────────────┘
          ▲
  ┌─ C. companion/ (CLI first) ─────────────────────────────┐
  │  run pipeline · diff manifest · install to WTF · rollback│
  └─────────────────────────────────────────────────────────┘
```

## A. In-game addon

Lua 5.1, interface `16001`, retail API surface. No external library embedding in the MVP (Ace3 and
friends are unverified on Forever; `ericosg/wow-forever-addons` found the retail UI toolkit
sufficient).

```
addon/ForeverCompanion/
  ForeverCompanion.toc
  Core/
    Init.lua          namespace, client guard, SavedVariables, migrations
    Events.lua        event registry, restriction gate
    Restrictions.lua  issecretvalue / C_Secrets / C_RestrictedActions wrappers
    Util.lua          slot tables, class/role maps, formatting
  Modules/
    Scanner.lua       character scan → profile          (brief §4)
    Role.lua          infer role from C_Traits points   (brief §4, §11)
    Gear.lua          scoring, set evaluation, BiS      (brief §6)
    Plan.lua          prioritized next actions          (brief §13)
    Instances.lua     dungeon/raid ranking by upgrades  (brief §7)
    Professions.lua   recipes, shopping lists           (brief §8)
    Consumables.lua   per-role prep checklists          (brief §9)
    Farm.lua          farm ranking + session tracker    (brief §10)
    Tooltip.lua       upgrade markers on item tooltips  (brief §14)
  Data/               generated — see DATA_SCHEMA.md §2
  Locale/             enUS.lua, deDE.lua
  Media/
```

### Three rules the whole addon obeys

1. **Out of combat only.** `Core/Restrictions.lua` is the single gate. Any engine that wants
   character state asks the scanner; the scanner refuses while
   `C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)` and re-runs on
   `PLAYER_REGEN_ENABLED`. This is forced by the platform (`RESEARCH.md` §3.1).
2. **Display, do not decide, on anything possibly secret.** Every API return crosses
   `Restrictions.Safe(v)` before it reaches logic or SavedVariables.
3. **Key by `UnitGUID("player")`.** `GetRealmName()` is empty on Forever and name parsing is
   broken (`RESEARCH.md` §3.4).

### Role inference (`Modules/Role.lua`)
Forever has no `GetSpecialization`. Role is derived: read the active `C_Traits` config of type
`Enum.TraitConfigType.CamelotCombat`, sum ranks per tree, and take the dominant tree — then refine
Druid Feral into *Feral DPS* vs *Feral Tank* with a small set of keystone-node checks. The user can
pin a role; the inferred value is only a default. Nothing in the addon changes talents.

### Gear engine (`Modules/Gear.lua`)
Weighted score only. No simulation — the platform has no combat log and no measurable output
(`RESEARCH.md` §3.2). Pipeline:
`candidates(slot, role, filters) → filter by phase/obtainability/proficiency/unique →
score(item, weights) → set-level pass for set bonuses, caps and unique-equipped → rank`.
Output always separates **"equip this now, you already own it"** from **"acquire this"**.
Every number shown is labelled a score; `UNAVAILABLE` stats render `[?]`.

### Persistence
`SavedVariables: ForeverCompanionDB` (account) + `SavedVariablesPerCharacter:
ForeverCompanionCharDB` (per-character cache). Works as of build 1.60.1.70009; the beta bug that
broke it is fixed (`RESEARCH.md` §3.6) — **re-verify in game before trusting it**.

## B. Pipeline (`pipeline/`, Python 3.11+)

Deterministic and reproducible. No LLM in the data path — the brief §16B forbids LLM text as a
source of truth. Claude's role is choosing and judging sources, which lands in `RESEARCH.md` and
`THEORYCRAFTING.md` as prose with citations, not in the dataset.

```
pipeline/forevercompanion_data/
  sources/        one module per source; fetch + cache + declare licence/confidence
  normalize.py    source rows → canonical records with the provenance envelope
  validate.py     schema + cross-reference checks; refuses to emit on failure
  resolve.py      conflict resolution + discrepancy report
  emit_lua.py     canonical records → Lua modules + Manifest.lua
  cli.py          `fc-data fetch|build|verify|report`
```

- On-disk HTTP cache in `pipeline/.cache/` keyed by URL and ETag; `--offline` builds from cache
  only, so a build is reproducible without the network.
- `validate.py` is a hard gate: an item source referencing an unknown item, a row missing
  provenance, or a phase-future item marked obtainable all fail the build.
- `emit_lua.py` writes a byte-stable Lua table (sorted keys) so a diff shows real data change.

## C. Companion (`companion/`, CLI first)

`fc-companion update` → run pipeline → diff `Manifest.lua` → show changelog → copy
`addon/ForeverCompanion` into the game's `_forever_/Interface/AddOns/` → keep the previous version
for rollback. A GUI is Phase 5 and optional. **The addon must be fully functional without it**, so
releases ship with the generated data already inside.

No process memory reading, no injection, no network interception, no automation of gameplay. API
keys live in the environment, never in the addon or SavedVariables.

## Build / test

| Command | Does |
|---|---|
| `python -m forevercompanion_data.cli fetch` | populate cache |
| `python -m forevercompanion_data.cli build` | emit `addon/ForeverCompanion/Data/*.lua` |
| `python -m forevercompanion_data.cli verify` | schema + cross-reference + phase checks |
| `pytest` | pipeline unit tests |
| `luacheck addon/` | Lua lint against the Forever globals list |
| `luac -p` / `lua -p` | Lua syntax gate |

Lua unit tests for the engines run under plain Lua 5.1 with a stub WoW API, so scoring and
planning are testable offline. In-game checks are in `TEST_PLAN.md`.
