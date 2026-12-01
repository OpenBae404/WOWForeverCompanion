# PROJECT_PLAN

## Decisions taken in Phase 0

| # | Decision | Why |
|---|---|---|
| D1 | Write as a **retail (Midnight-era) addon**, interface `16001`, detect with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` | Forever is a retail client; every Classic idiom is dead (`RESEARCH.md` §2) |
| D2 | **Out-of-combat advisor only.** No in-combat features at all in the MVP | Secret values + no combat log make in-combat advice unbuildable (`RESEARCH.md` §3.1–3.2) |
| D3 | **Weighted scores, never simulated or measured performance** | Platform cannot measure; brief §6 forbids presenting a score as DPS |
| D4 | **Consume existing databases, own the reasoning.** Do not re-datamine | Everloot and ForeverDB already do the database job well (`RESEARCH.md` §4) |
| D5 | MVP data backbone = `gblaku-kb` (keyless, daily, build-stamped). ForeverDB added as soon as the user supplies a key | Unblocks all of Phase 2 today |
| D6 | **No Everloot code vendored** (AGPL-3.0). Its `observed/` data may be used with attribution + CC BY-SA 4.0 share-alike on our data files | Keeps our code licence ours; respects theirs |
| D7 | Project licence **GPL-3.0** for code | Compatible with Questie (GPLv3) and AllTheThings (GPL-3.0) derived data; conventional for WoW addons |
| D8 | `CLASSIC_DERIVED` is a first-class confidence value, stored in separate files and marked in the UI | 5,013 of 22,839 items are Classic-filled, 7,500 still hidden |
| D9 | Role is **inferred from `C_Traits`**, user-overridable | `GetSpecialization` does not exist |
| D10 | No embedded Ace3 or other library in the MVP | Unverified on Forever; retail UI toolkit suffices |

## Decisions that need the user

| # | Question | Blocking |
|---|---|---|
| U1 | **Accepted 2026-12-01: the user will create the free key.** Set `FOREVERDB_API_KEY` in the environment when it arrives. Create a **ForeverDB API key** (free tier, Battle.net login, approval). Needed for spells, talents, professions, consumables, guides, and the patch-change detector. Free tier obliges a visible credit link in the UI — fine, already planned. | Phase 2 class/consumable data; Phase 3 talents. Phase 2 gear MVP is **not** blocked. |
| U2 | Public release intent. If ForeverCompanion is to be published, `gblaku-kb` needs an explicit licence from its author, and the Everloot attribution/share-alike terms must be honoured in the release artifact. If it stays private, neither is urgent. | Release only |
| U3 | Confirm GPL-3.0 (D7) is acceptable. | Release only |

## Phase 0 — Research and discovery · **DONE 2026-12-01**
`RESEARCH.md`, `API_COMPATIBILITY.md`, `DATA_SOURCES.md`, `DATA_SCHEMA.md`, `ARCHITECTURE.md`.
Verdict: everything in the brief is buildable except measured performance and anything
combat-log-derived.

## Phase 1 — Architecture and contracts · **DONE 2026-12-01**
Repository structure, data contracts, provenance envelope, confidence vocabulary, backlog below.

## Phase 2 — Functional MVP · **in progress**
Done offline: P2-1 … P2-8 below are implemented and verified by `tools/check.sh`
(40 pipeline tests, 82 engine assertions against the real dataset, addon static check, Lua
syntax gate). **Nothing is verified in game yet** — that is the blocking item.

Acceptance: *on a live Horde Druid, `/fc` opens, shows the real character, and names the three
highest-value obtainable upgrades per role with a correct source for each.*

| ID | Task | Verify |
|---|---|---|
| P2-1 | Pipeline: fetch + normalize + validate `gblaku-kb` items / sources / quests / proficiency | `cli verify` passes; row counts match `api/meta.json` |
| P2-2 | Emit `Items.lua`, `ItemSources.lua`, `Manifest.lua` | `luac -p` clean; byte-stable across two builds |
| P2-3 | `Core/` bootstrap: client guard, SavedVariables + migration, restriction gate | loads in game, `/fc` responds, DB survives `/reload` |
| P2-4 | `Modules/Scanner.lua`: class, race, faction, level, equipped, bags, gold, professions, traits | profile matches the character sheet by hand-check |
| P2-5 | `Modules/Role.lua`: infer Druid role from trait points | Feral / Resto / Balance each detected on a real character |
| P2-6 | `Modules/Gear.lua`: score, compare equipped, rank candidates, phase + proficiency filters | Lua unit tests on fixtures; no future-phase item in "available now" |
| P2-7 | Minimal UI: Dashboard + BiS tabs, ScrollBox list, native tooltips, `/fc` + `/fc bis` | opens, scrolls, tooltips render, no taint errors |
| P2-8 | Provenance panel reading `Manifest.lua`, with ForeverDB / Everloot / kb credits | visible, counts correct |

## Phase 3 — Progression
Multi-role gear profiles · talent and build advisor (needs U1) · progression planner (`Plan.lua`)
· dungeon ranking by upgrade count · readiness score with a transparent breakdown.

## Phase 4 — Economy
Professions and recipes · shopping lists net of owned materials · consumable prep profiles
(budget / standard / max) · farm ranking · farming session tracker (money delta + loot events;
**no** combat-log kill counting).

## Phase 5 — Expansion
All nine classes · full instance database · companion CLI · optional integrations (TomTom if a
Forever build exists) · deDE localization · performance pass.

## Phase 6 — Validation
Independent architecture review · independent code review · data verification against a second
source · compliance review against Blizzard's addon policy · live client smoke test.

## Known limitations, stated up front
- No DPS/HPS simulation or measurement. Ever. The platform closes it.
- 7,500 Forever items are still hidden in the client; BiS lists are provisional by construction.
- 5,013 items carry Classic-derived stats and are marked as such.
- Gold-per-hour figures for farms the player has not run are community estimates.
- No Blizzard auction API for Forever; prices need the player's own scans or Everloot's.
- Nothing in `RESEARCH.md` has been verified by us inside the game yet.
