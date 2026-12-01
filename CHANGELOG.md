# CHANGELOG

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added — 2026-12-01
- Phase 0 research: `RESEARCH.md`, `API_COMPATIBILITY.md`, `DATA_SOURCES.md`, `DATA_SCHEMA.md`
- Phase 1 architecture and plan: `ARCHITECTURE.md`, `PROJECT_PLAN.md`, `TEST_PLAN.md`,
  `THEORYCRAFTING.md` (intentionally unpopulated)
- Repository scaffold for the addon, the data pipeline and the tests

### Findings that changed the design
- Forever is a **retail** client (interface `16001`, `WOW_PROJECT_CAMELOT`), not a Classic client
- No combat log and no measurable performance → the gear engine is a weighted-score engine only
- Current health and power are secret even out of combat → the addon is an out-of-combat advisor
- `GetSpecialization` does not exist → role is inferred from `C_Traits`
- `GetRealmName()` is empty → character data is keyed by `UnitGUID`
