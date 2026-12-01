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

## v0.2.0 — the next milestone

Acceptance criteria are the user's: critical data and eligibility findings resolved or
explicitly blocked with a justified limitation; a professional, non-overlapping interface;
current-content correctness; multi-specialisation support. **Not met yet.** Progress:

| # | Item | State |
|---|---|---|
| D1 | Content phase per source zone | **done** (F011) |
| D2 | Faction eligibility per source | **done** (F016) |
| D3 | Class restriction per source | **done** (F016) |
| D4 | Class proficiency keyed by id, failing closed | **done** (F012) |
| D5 | Row layout without overlap | **done** (F017) |
| D6 | Reputation requirement surfaced | partial — shown per item; not yet checked against the character's standing |
| D13 | Three-state source eligibility | **done** (F018) |
| D14 | Item-level restrictions, separate from source-level | **not started** |
| D15 | Raid-dependency and PvP-rank gates | **not started** |
| D7 | Quest prerequisites and chains | **not started** — needs quest-chain ingestion |
| D8 | Crafting recipe and material availability | **not started** — needs the profession dataset |
| D9 | PvP rank requirements | **not started** |
| D10 | Stat weights cross-checked against a second source | **not started** — compare our level 60 ranking against ForeverDB's own BiS picks per slot |
| D11 | Automatic talent recognition by verified node id | **done for Druid** — all 52 nodes mapped from a live dump; locale-independent; Feral cat/bear from published keystones at community confidence |
| D16 | A Feral dump, to verify the cat/bear split | **awaiting one dump while you are in a Feral spec** |
| D12 | Equipped items that cannot be read | **not started** — needs `C_Item.RequestLoadItemDataByID` warming |
| U1 | Two-column layout, model and score left, actions right | **done** (round 9) |
| U2 | "BiS owned" progress with a segmented bar | **done** (round 9), **corrected** round 10 (RC1-P1-3): six target states, and only slots with a known target count toward the total |
| U3 | Expandable detail rows | widget exists, unused |
| U4 | Resizable window | **not started** |
| F1 | Gold farming module with evidence | **done** (round 9); session tracker **rebuilt** round 10 (RC1-P0-1, RC1-P0-2) on event-driven observation and an explicit accounting model |
| F2 | Professions and crafting advisor | **partial** — 2,310 recipes ingested (592 Leatherworking, 132 Cooking, 32 First Aid); craftable upgrades per role working. Reagents, skill levels and recipe sources still absent and reported as such |
| F5 | Known-recipe scanning from the trade skill window | **not started** — `Knows()` is three-state and reports unknown until scanned |
| F3 | Consumables and enchants | **done** (round 8) |
| F4 | Talent builds per role | **done** (round 9) — four published builds, each reconciling to exactly 51 points against the live tree |
| P1 | Memory: 45.5 MB live baseline | **not started** — candidate indexing and lazy data loading |
| D17 | Market prices for raw materials | **blocked** — no Forever auction endpoint and no scan data. The vendor sell price read from the client is used as a labelled floor instead (round 10) |
| D18 | Separating a repair from a vendor purchase | **blocked** — no client event distinguishes them; reported as "spent at a vendor" |
| B1 | Build identity in every diagnostic | **done** (round 10, RC1-P2) — `tools/package.sh` stamps the commit; `/fc debug` and `/fc export` lead with it |
| F6 | Progression planner: one "what should I do next?" view | **next increment** — the reviewer's own first priority |
| D11b | Which session events this client accepts | **probed at runtime** — `/fc debug` reports accepted, refused and fired; nothing is assumed |

The order is deliberate: eligibility and phase correctness first, because a beautiful interface
over wrong recommendations is worse than a plain one over right ones.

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
