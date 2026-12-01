# CHANGELOG

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added — 2026-12-01
- Phase 0 research: `RESEARCH.md`, `API_COMPATIBILITY.md`, `DATA_SOURCES.md`, `DATA_SCHEMA.md`
- Phase 1 architecture and plan: `ARCHITECTURE.md`, `PROJECT_PLAN.md`, `TEST_PLAN.md`,
  `THEORYCRAFTING.md` (intentionally unpopulated)
- Repository scaffold for the addon, the data pipeline and the tests

### Added — 2026-12-01 (Phase 2, part 1)
- Addon skeleton: TOC at `Interface: 16001`, `Core/` bootstrap with numbered SavedVariables
  migrations, the restriction gate, enUS + partial deDE localization
- `Modules/Scanner.lua` — out-of-combat character scan, keyed by `UnitGUID`, recording what it
  could not read in `_partial` rather than reporting zeros
- `Modules/Role.lua` — role inferred from `C_Traits` spent points, user-pinnable
- `Modules/Gear.lua` — weighted scoring, proficiency and phase filters, equip-now versus acquire,
  top upgrades across slots; applies Forever's 180% Bear Form item-armor multiplier
- `UI/` — window with Dashboard and Gear tabs, native item tooltips, provenance footer carrying
  the required ForeverDB credit
- `Core/Commands.lua` — `/fc`, `/fc bis`, `/fc scan`, `/fc role`, `/fc debug`, addon compartment
- Sourced Druid stat priorities for Balance, Feral tank and Restoration, quoted with URL, date
  and client build; Feral cat DPS and raid Restoration declared `UNAVAILABLE` rather than guessed
- `pipeline/statweights.py` — turns a quoted ordering into comparable weights by dividing a
  declared rank factor by the stat's measured magnitude in the dataset
- `tools/check_addon.py` — static checks using LuaJIT bytecode to find global writes and dead
  Classic API use; `tools/check.sh` runs every offline check
- `tests/lua/` — engine tests under LuaJIT against the real generated dataset

### Fixed
- `Restrictions.Scrub` tested table-ness before secret-ness, so a secret *table* would have been
  walked into instead of dropped. Found by the new Lua tests.

### Findings that changed the design
- Forever is a **retail** client (interface `16001`, `WOW_PROJECT_CAMELOT`), not a Classic client
- No combat log and no measurable performance → the gear engine is a weighted-score engine only
- Current health and power are secret even out of combat → the addon is an out-of-combat advisor
- `GetSpecialization` does not exist → role is inferred from `C_Traits`
- `GetRealmName()` is empty → character data is keyed by `UnitGUID`
