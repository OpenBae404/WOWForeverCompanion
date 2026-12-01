# ForeverCompanion

A character progression advisor for **World of Warcraft: Forever**. It reads your actual
character — level, gear, bags, talents, Legacy, professions, gold, reputations — and tells you what
to equip, what to farm, where to go, what to craft and what to do next.

**Status: 0.1.0-alpha.1 — installable, offline-verified, never run in the game.**
Download the ZIP from the releases page, then follow [`docs/LIVE_TEST.md`](docs/LIVE_TEST.md).
Druid only; see `AUDIT_HANDOFF.md` for what works and what does not.

## What it is, and is not

It **is** an out-of-combat advisor: gear scoring and BiS lists, a prioritized progression plan,
dungeon ranking by how many upgrades each one holds for you, profession and crafting advice,
consumable checklists, and ranked gold farming.

It **is not** a simulator. Forever's client gives addons no combat log and makes health, power,
auras and cooldowns secret during combat, so no addon can measure or simulate DPS or HPS. Every
number ForeverCompanion shows for gear is a **weighted score** against a cited stat-weight set,
and it is labelled as one. See `RESEARCH.md` §3.

It never automates gameplay, never reads game memory, and never changes your talents or settings.

## Layout

| Path | What |
|---|---|
| `addon/ForeverCompanion/` | the in-game addon (Lua, interface `16001`) |
| `pipeline/` | Python data pipeline: fetch → normalize → validate → emit Lua |
| `tests/` | pipeline and engine tests |
| `docs/` | research notes and data-quality reports |

## Documents

| File | What |
|---|---|
| `RESEARCH.md` | what Forever's client actually is, what it closes off, and what already exists |
| `API_COMPATIBILITY.md` | the API surface, the dead globals, the replacement table, the secret-value rules |
| `DATA_SOURCES.md` | every source, its access terms and its licence obligations |
| `DATA_SCHEMA.md` | the provenance envelope, the confidence vocabulary, the character profile |
| `ARCHITECTURE.md` | the three components and the rules the addon obeys |
| `PROJECT_PLAN.md` | decisions taken, decisions needing you, the phased backlog |
| `THEORYCRAFTING.md` | stat weights — deliberately empty until sourced |
| `TEST_PLAN.md` | offline / mocked / live test layers |
| `AUDIT_HANDOFF.md` | **the reviewer's entry point**: status, gaps, assumptions, what was and was not tested |
| `REVIEW_FINDINGS.md` | the independent-review log and the eight review checkpoints |
| `CONTRIBUTING.md` | branch, pull-request and checkpoint workflow |
| `BLIZZARD_COMPLIANCE.md` | the account-safety audit: what was checked, what was changed, what the residual risks are |
| `docs/LIVE_TEST.md` | install steps and the in-game checklist |
| `THIRD_PARTY_NOTICES.md` | attribution and licence obligations |

## Checks

```bash
./tools/check.sh
```

Runs the addon static check, a Lua syntax gate over every file, the pipeline tests, data
validation and the engine tests under LuaJIT. The same script runs in CI. The latest local run is
saved under `docs/test-results/`.

## Build the data

```bash
cd pipeline
python -m forevercompanion_data.cli fetch      # populate the HTTP cache
python -m forevercompanion_data.cli build      # emit addon/ForeverCompanion/Data/*.lua
python -m forevercompanion_data.cli verify     # schema + cross-reference + phase checks
```

`build --offline` works from the cache alone, so a build is reproducible without the network.
A ForeverDB API key, if you have one, goes in the environment as `FOREVERDB_API_KEY` — never in
the repository and never in the addon.

## Install

Copy `addon/ForeverCompanion/` into your Forever client's
`_forever_/Interface/AddOns/` folder and relaunch (returning to character select may not be enough
for the client to see a new addon folder — unverified). Then `/fc` in game.

## Credits

Game data from [ForeverDB.net](https://foreverdb.net), [Everloot](https://everloot.app)
(CC BY-SA 4.0) and [wow-forever-kb](https://github.com/gBlaku/wow-forever-kb). Platform knowledge
from [ericosg/wow-forever-addons](https://github.com/ericosg/wow-forever-addons) and
[Thunderz96/forever-addon-kit](https://github.com/Thunderz96/forever-addon-kit). Full terms in
`THIRD_PARTY_NOTICES.md`.

Code GPL-3.0. Unofficial fan project; not affiliated with Blizzard Entertainment.
