# CLAUDE.md — ForeverCompanion

Guidance for Claude Code working in this repository.

## The one fact that breaks everything else

**WoW Forever is a RETAIL client, not a Classic client.** Interface `16001`,
`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`. `GetItemInfo`, `GetSpellInfo`, `UnitAura`,
`GetTalentInfo`, `GetContainerItemInfo`, `CombatLogGetCurrentEventInfo` and friends **do not
exist**. Use `C_Item`, `C_Spell`, `C_UnitAuras`, `C_Traits`, `C_Container`. Read
`API_COMPATIBILITY.md` before writing a single line of Lua. Do not pattern-match from Classic
addons.

## Hard rules

1. **Never invent game data.** No item IDs, drop rates, stat weights, talent IDs, gold-per-hour
   figures or API functions. A missing value is `UNAVAILABLE` and renders `[?]`. If you cannot cite
   it, do not ship it.
2. **Every data row carries its provenance envelope** (`DATA_SCHEMA.md` §1). The validator rejects
   rows without one, and that gate is not to be loosened.
3. **Classic-derived data stays labelled `CLASSIC_DERIVED` and lives in its own file.** 5,013 of
   22,839 known items are in this state. Never present one as Forever truth.
4. **No simulation, no measured DPS/HPS.** The platform has no combat log. Gear output is a
   weighted score, always labelled as such.
5. **Out of combat only.** All scanning goes through `Core/Restrictions.lua`. Never read auras,
   cooldowns, health or power for logic. Guard with `issecretvalue` before any branch or any write
   to SavedVariables.
6. **Key character data by `UnitGUID("player")`.** `GetRealmName()` returns `""` on Forever and
   name parsing is broken.
7. **No API key in the addon, the repository or SavedVariables.** Environment only.
8. **Generated files are generated.** Never hand-edit `addon/ForeverCompanion/Data/*.lua`; change
   the pipeline.
9. **No automation of gameplay**, no memory reading, no injection, no restricted-API bypass. Do not
   overwrite the user's settings or change their talents.

## Before claiming something works

Offline, mocked and live are three different claims (`TEST_PLAN.md`). Say which one you ran.
Nothing in `RESEARCH.md` has been verified in game yet — do not write prose that implies it has.

## Checks

```bash
cd pipeline && python -m forevercompanion_data.cli verify && pytest ../tests
luacheck addon/   # if available
```

## Style

Lua 5.1 (no `goto`, no integer division, no `bit32`). `local ADDON, ns = ...` at the top of every
file; the only globals an addon may create are its SavedVariables, `SLASH_*`, `BINDING_*` and
TOC-named functions. Nothing but definitions at file scope. Python 3.11+, standard library first.
