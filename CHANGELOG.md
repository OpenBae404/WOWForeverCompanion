# CHANGELOG

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0-alpha.3] — 2026-12-01

Interface overhaul. The engine is unchanged except where the UI needed it; this release is
about making the thing usable.

### Added
- **A real design system.** `UI/Theme.lua` (colour tokens, Blizzard quality colours through
  `C_Item.GetItemQualityColor`, backdrops, icons) and `UI/Widgets.lua` (Panel, TabStrip,
  SearchBox, FilterBar, Scroller, ItemRow, SlotButton, ProgressBar, Field, Section, Button).
  Every panel is built from these, so no panel hand-rolls a row.
- **Navigation shell** with all fourteen planned modules in a left column, a header carrying the
  character line, and an adjustable UI scale (0.70-1.40) that persists.
- **Character & Gear panel**: the player's own 3D model with equipment slots laid out around it,
  quality-coloured slot borders, item levels, badges for owned-versus-acquire, native tooltips
  per slot showing current against recommended, drag to rotate and wheel to zoom. The model
  widget is **feature-detected** — widget types are strings, not globals, so presence cannot be
  confirmed offline — and falls back to an equipment grid that says why.
- **Specialisation selector**: Balance, Feral DPS, Feral Tank and Restoration as clickable tabs.
  No slash command needed. It changes which stat profile scores the recommendations and
  **nothing else** — never talents, never equipment.
- **Gear planner**: per slot, current against recommended with alternatives, stat deltas,
  weighted score difference, acquisition source with drop chance, confidence, availability and
  reputation requirement. **Thirteen filters** (all, missing, owned, in bags, crafted, dungeon,
  quest, vendor, reputation, obtainable now, not confirmed, Forever data, budget) each showing
  its own count, plus free-text search.
- **Saved gear lists** per profile, seeded from the engine's own picks, with per-list progress.
- **Progression panel**: slot counts with the arithmetic shown, and recommended acquisitions
  grouped by where they come from so one trip can cover several slots.
- **Professions panel**: the character's real skill levels as progress bars.
- **Settings panel**: Classic-derived toggle, role reset, full data provenance per file, and the
  restriction gate's live state.
- `Modules/Filters.lua` and `Modules/Lists.lua` — the filter predicates and saved-list handling
  as pure logic, unit-tested without a frame.
- `UI_DESIGN.md`: the design system, the module inventory and the rules for adding a panel.
- German strings for navigation, specialisations, filters, progression and settings.

### Changed
- Seven modules that have no data yet render their name, "Not built yet", and **the specific
  dataset they are waiting for**, rather than an empty table that reads as a bug.
- `/fc gear`, `/fc planner`, `/fc progress`, `/fc craft`, `/fc settings` open their module
  directly. `/fc bis` still works and opens the planner.
- Escape is handled on the frame rather than through `UISpecialFrames`, which is not guaranteed
  on this client.

### Tests
52 pipeline tests and **247** engine assertions. `test_filters.lua` proves the filters
partition the candidate pool exactly and that every filter has a label and a tooltip string;
`test_lists.lua` covers naming, trimming, per-profile isolation and progress counting.

## [0.1.0-alpha.2] — 2026-12-01

Fixes the four findings from the first live test. **Install this over alpha.1.**

### Fixed
- **Raid loot was recommended during the pre-raid phase** (F011). The pipeline stamped the
  *dataset build's* phase onto every acquisition row, so all 39,450 of them compared equal to
  the current phase and every item read as obtainable. Content phase is now derived from the
  zone the item actually comes from, classified in `pipeline/data/instances.json` with a cited
  reason per entry. Onyxia's Lair, Barrow Deeps and Hyjal Summit are the first raid tier;
  Molten Core, Blackwing Lair, both Ahn'Qiraj raids, Naxxramas and Zul'Gurub are **unknown**,
  because nothing confirms them for Forever. 14,058 rows are now unknown and 2,126 items are no
  longer offered. The build fails if every row lands in the current phase.
- **On a German client every equipment proficiency check was skipped** (F012). `UnitClass`'s
  first return is localised — `"Druidin"` — and it was used as the key into an
  English-keyed table, so the lookup returned nil. The scanner now stores the canonical token
  and numeric class id separately from the display name, `Proficiency.lua` is keyed by class id,
  and the check **fails closed**: no proficiency table means equipment is refused, not allowed.
- **The profession list showed every skill line the client knows**, including internal `[DNT]`
  entries at 0/0 (F013). Now reads `GetProfessions()` / `GetProfessionInfo()`, filters internal
  and deprecated names, and reports nothing rather than everything when the API is absent.
  Also fixed: `GetProfessions()` returns nils between values, so professions after an empty
  slot were being dropped.
- **The dashboard did not show what each recommendation rested on** (F014). Every top-upgrade
  row now states whether its stats come from the Forever client or from Classic data, whether
  the item is obtainable now, and why not when it is not.

### Added
- 18 missing German strings, so a deDE client no longer falls back to English mid-sentence.
- `Gear.LastExcludedCount`, surfaced in the UI, so a short list is explained.
- `docs/live-tests/2026-12-01-alpha1.md`: the first live-test record.

### Tests
52 pipeline tests and **181** engine assertions. The Lua stub now returns the German female
class name by default and models the real profession API, so both P0s stay fixed. The five
items reported from the live client are named individually in a regression test.

## [0.1.0-alpha.1] — 2026-12-01

First installable build. Offline-verified only; nothing has run in the game.

### Added
- **Published stat weights.** Research prompted by review finding F008 found that ForeverDB
  publishes numeric per-point stat weights per Druid spec at level 60. Four profiles now score
  with the source's own numbers (`score = Σ weight × value`) instead of our heuristic. Three
  levelling profiles still derive from a stat *ordering* and say so in the UI.
- **Feral cat DPS at level 60**, from ForeverDB's simulator, selectable with `/fc role
  feral-dps`. The Feral tree covers bear and cat and the client cannot tell them apart, so it
  is a manual choice.
- **Level-scoped profiles.** Each declares the level range its source covers; the engine
  refuses outside it. Ranges nothing covers are emitted as declared gaps with written reasons
  (`Data/StatGaps.lua`) — levels 36-54, cat DPS below 55, and all PvP.
- `BLIZZARD_COMPLIANCE.md` and `tools/check_compliance.py`, wired into CI.
- `docs/LIVE_TEST.md`: install steps and an 18-item in-game checklist.
- `/fc export` diagnostics, `/fc classic on|off`, `/fc role <role|clear>`.
- `Restrictions.Describe()`, surfaced in the UI footer and both debug commands.

### Fixed
- **The restriction gate failed open.** `IsSecret` and `AnyActive` both answered
  "unrestricted" when their API was missing. They now fail closed, and `issecrettable` is
  checked too. The one genuine account-safety defect found in the compliance audit.
- **An owned upgrade ranked below the candidate limit was never reported** (F003), and an owned
  item with unknown source data was filtered out by the acquisition check (F004). Owned items
  are now scored independently of the global ranking.
- **Availability treated unknown provenance as obtainable** and compared content phases by
  equality (F007). Now three-state — `confirmed` / `future` / `unknown` — with unknown never
  obtainable, and phases compared by index so content unlocked earlier stays unlocked.
- **A Druid could be recommended a shield**, and ranged weapons were main-hand candidates
  (F006). The slot map was rewritten, Shield and Idol are now proficiency-gated, off-hand
  weapons require dual wield, a two-handed main hand blocks the off hand, and a unique-equipped
  item is never recommended in both halves of a ring or trinket pair.
- **The Bear Form armour multiplier was 1.8 where the source's wording means 2.8** (F005), and
  it is now applied only to the ordering method — the published weights price armour themselves.
- Stat priorities were applied outside the level range their source covers (F001).

### Known limitations
`AUDIT_HANDOFF.md` §5 and §7. The big ones: never run in game; no stat caps or diminishing
returns; no set-bonus or whole-set optimisation; no recommendations at levels 36-54; the
Blizzard policy text could not be retrieved without logging in.

## [Unreleased] — working toward v0.2.0

### Fixed (round 10 — the session tracker, and three figures that claimed too much)
- **The session tracker was wired to nothing** (RC1-P0-1). `RecordLoot` and `RecordCost` were
  defined and never called, and no file registered a loot or money event, so a session measured
  elapsed time and a wallet delta and nothing else — and because nothing wrote to `session.loot`,
  the "still in bags" figure was structurally zero. `Modules/Ledger.lua` now observes. It
  registers every candidate event through `pcall`, because the event list for interface 16001 is
  not documented anywhere citable, and reports which the client **accepted**, which it
  **refused** and which have **fired**. A tracker showing zeroes because nothing is wired now
  looks nothing like one showing zeroes because nothing moved. Loot is captured by diffing bag
  contents, not by parsing chat, so it is locale-independent.
- **Expenses were subtracted from a figure that already contained them** (RC1-P0-2). Realised
  gold was current money minus starting money, which includes everything spent; repairs and
  purchases were then subtracted from it again. The accounting model is now explicit — start
  money, end money, net cash movement, coin looted, taken at a vendor, spent at a vendor, travel,
  attributable farming revenue, recorded expenses, mail/trade/auction, unclassified, unsold loot,
  estimated economic profit — and a wallet delta is never called gross revenue. Two tests guard
  the arithmetic: `netCash == endMoney - startMoney`, and every classified bucket sums back to
  the wallet delta.
- **Repairs are no longer reported as a figure of their own.** Money spent at a vendor covers
  both a repair and a purchase and no client event distinguishes them, so the bucket is called
  "spent at a vendor" and the panel says why there is no repair line. The reviewer asked for a
  repair figure; inventing a classification is the one thing this project must not do.
- **Inventory valuation could double-count, and priced almost nothing** (RC1-P1-1). The old
  `min(bag count, session loot)` claimed 10 as unsold loot in the reviewer's own example — hold
  20, loot 10, sell 10, end at 20 — although the sale was already in the wallet. A bag baseline
  is taken at session start and attribution is now `min(looted, held now − held at start)`, which
  gives 0 there. `Modules/Prices.lua` is the single price lookup: a cited market price where a
  source published one, otherwise the **vendor sell price read from the client**, otherwise
  unpriced and counted as unpriced. Every farm in the dataset produces leather, silk or ore and
  not one of those has a consumables row, so the entire output of the advisor used to value at
  zero. The two kinds of price are never summed into one unlabelled figure.
- **The READY state was unreachable** (RC1-P1-2). `Readiness` appended a gear unknown whether or
  not a gear requirement existed, and any unknown forced the verdict to unknown. Readiness is now
  reported per dimension — level, profession, specialisation, combat readiness — each with its own
  state and reason. The overall verdict covers the requirements a source states; combat readiness
  sits beside it and stays **unknown**, because no source states a gear floor and no addon can
  judge whether a character survives a pull.
- **A specialisation is a recommendation, not a requirement.** No source states that another spec
  cannot run a method, so a mismatch is a note and never blocks, and the reason string says so.
- **Readiness is judged against the active specialisation** from the talent tree, not against the
  gear-planning profile selected in the Gear tab.
- **An optional profession no longer blocks.** The BRD farm's Enchanting requirement is marked
  optional in the data because the source states it affects the income, not the access.
  `validate_farming` fails the build if an optional profession carries no note saying why.
- **"No upgrade found" was counted as "you own the best item"** (RC1-P1-3). `Gear.SlotTargetState`
  returns one of six states — target equipped, target owned, target missing, blocked, unknown,
  not applicable — and the segmented bar colours each slot by state. The denominator counts only
  slots where a target is actually known; a blocked off hand and a slot with no data are reported
  as "undetermined" rather than as progress.
- **Ranking puts evidence before figures.** A price-checked range outranks a commercial-guide
  figure, never the reverse.

### Added (round 10)
- `Modules/Ledger.lua`, `Modules/Prices.lua`, `Scanner.ReadBags` as a public reading.
- **Build identity** (RC1-P2). The TOC is `0.2.0-rc2` and carries `X-Build-Commit` and
  `X-Build-Label`. `tools/package.sh <label>` stamps the real short commit — plus `-dirty` when
  the tree differs — into the copy it zips, and never touches the tree, so a working copy
  honestly reads `unknown`. `ns.BuildID()` renders `version+commit (label)`, and `/fc debug` and
  `/fc export` both lead with it. `/fc debug` also reports the accepted, refused and fired
  session events and which item-info shape the price lookup found.
- 40 English and 48 German strings for the new accounting, readiness and target-state lines.

### Tests (round 10)
70 pipeline tests and **709** engine assertions. `test_farming.lua` drives `Ledger.Handle` with
real event sequences — loot, vendor sale, repair, mail payout, an unexplained outflow, a negative
net — rather than calling the recorders it used to call directly. The stub grew a mutable purse,
real bag contents, vendor sell prices, and the ability to **refuse** an event name, so the
refused-event path is covered offline.

### Added (round 9 — the interface and two functional modules)
- **Two-column Character & Gear.** Left: the player's model with the equipment ring, a
  current/target toggle, gear score against the target, and a **segmented ownership bar** with
  one cell per slot. Right: upgrades grouped by where they are, then the compact gear list.
- **Visual talent tree.** Three columns, seven tiers, all 52 nodes drawn from the live-client
  mapping with native spell icons. Border colour compares your allocation against the
  published build: gold = spent, green = matches, orange = fewer, red = more. Read-only.
- **Published Druid builds** for all four roles, quoted from ForeverDB with its own caveat
  that they were "planned from the client data: level 60 has never been playable in the beta".
  `validate_talent_builds` checks each against the live tree: **all four spend exactly 51
  points and every talent name exists**, which is an independent cross-check of the node map.
- **Gold farming advisor.** Seven methods with route, pull strategy, loot, profession and
  source. Income carries its own confidence: three farms are ForeverDB **price-checked**
  ranges with a verdict, two are commercial-guide figures at `UNVERIFIED`, two state nothing
  and show "no income figure is stated". The build **fails** if a figure appears without a
  quoted claim behind it, or if a farm claims a confidence while stating no figure.
- **Personalised farming readiness**, three-state. A farm whose gear floor no source states can
  never read "ready" — it reads "unknown" and names what is missing.
- **Manual farming session tracker.** Start, stop, reset. Money delta, loot, repairs,
  consumables, gross/net/estimated per hour, and a history. **Realised gold and held inventory
  are kept apart**, and held value counts at most what the session actually looted, so selling
  loot later cannot be double counted. It automates nothing.

### Fixed (round 9)
- Role inference consumes **cached snapshots only** and never triggers a live read (F024).
- `Dominant` **refuses a tie** instead of picking a tree alphabetically.
- Nodes the client would not let us read are counted, and an allocation with unreadable nodes
  is never reported `VERIFIED`.
- `emit_lua` shadowed the client-build parameter with a loop variable, putting a table into
  `Manifest.clientBuild`. Caught by the existing provenance tests.

### Added (round 8 — consumables and enchants)
- **25 consumables and 30 enchants**, researched and quoted with source URL, retrieval date
  and client build: buff food, elixirs, flasks, potions and weapon oils, plus the recommended
  enchant per slot for Balance, Feral tank and Restoration.
- Three preparation profiles — budget, standard, maximum — with an **inventory-aware
  checklist** and the market cost of what is missing, counting unpriced items separately
  rather than treating them as free.
- **Stacking rules as stated, and the two that nothing states kept explicitly unknown.** There
  is no battle-elixir / guardian-elixir concept anywhere in Forever's data, so the Classic Era
  rule is **not** assumed; nor is it assumed that a weapon oil coexists with a permanent
  enchant. The build fails if either is ever marked anything but `UNAVAILABLE`.
- Consumables and Enchants are now real panels, not stubs.

### Fixed (round 8)
- **`Talents.lua` read the live API without the restriction gate** (F021). Now gated,
  validated, and the UI reads a snapshot taken while reading was safe. A dual-spec switch
  invalidates it through the talent-config events.
- **The ambiguous-Feral branch was unreachable** (F022): it tested `describe.role`, which is
  nil in exactly the ambiguous case it was written for. Now tested on the spec, and it no
  longer silently defaults to tank — it asks. Labels normalise, so `feral-cat` means
  `feral-dps`.
- **The profession advisor matched a localised name** (F023), so a German client got no
  craftable upgrades at all. Now keyed by skill line id. This is the third bug of this exact
  shape.

### Added (round 7 — talent recognition)
- **The Druid talent tree, read from a live client.** Forever puts all three specs in **one**
  Traits tree (id `1089`, 52 nodes, 51-point currency `3820`, config type 4), not three. Spec
  grouping comes from each node's own x position: 16 Balance / 20 Feral / 16 Restoration,
  an exact match for the published tree sizes. All 52 nodes carry node id, spell id, tier,
  max ranks and an English name, matched through the German name the client returned.
- `Modules/Talents.lua`: locale-independent recognition. `Spent` measures points per spec from
  `C_Traits`, counting points on unmapped nodes separately so a partial map is visible rather
  than skewing the result. `Describe` reports the spec it **measures**, and `LabelMatches`
  flags a dump whose operator label disagrees with its data — which the first real dump did.
- `Role.Infer` now measures the allocation first and falls back to tree names only when it
  cannot. Tree names are localised, which is the F012 trap.
- Sanitised regression fixture from the real dump, replayed by `test_talents.lua`.

### Known from the live dump
- The dump labelled `feral-cat` is a **Restoration** build (40 Resto / 11 Balance / 0 Feral).
  Forever has dual spec, so a dump captures the active spec group only.
- Feral cat versus bear is implemented from **published builds**, at `COMMUNITY_ESTIMATE`, and
  returns `UNAVAILABLE` rather than guessing when neither keystone set is present.

### Added (round 6)
- **Crafting advisor (Workstream C).** 2,310 recipes ingested — 592 Leatherworking, 471
  Tailoring, 506 Blacksmithing, 272 Engineering, 196 Alchemy, 132 Cooking, 82 Enchanting,
  32 First Aid. `Modules/Professions.lua` cross-references the character's own professions
  against the recipe set and ranks craftable items that would beat what they currently wear,
  per role. Class spells recorded as "crafted" by the source (Conjure Food, Create Soulstone)
  are excluded — they are not professions.
- **Reagents, required skill and where a recipe is taught are deliberately absent.** They are
  not in the ingested dataset, so they are `nil`, the UI says so, and the build **fails** if
  any of them is ever set without a source behind it.
- Known-recipe status is three-state: a recipe set that was never scanned reads *unknown*,
  never "you do not know this".

### Changed (round 6)
- `/fc talents dump <label>` now accumulates layouts instead of overwriting. Identical layouts
  update in place; a different layout under the same label is kept under its own key.
  `/fc talents list` shows what has been collected. **No talent reset is needed** — dump
  whichever spec you happen to be in, whenever.
- The talent dump validates every API table before indexing or iterating it, checks secrecy
  before reading, **refuses outright** when the client cannot report secrecy or restriction
  state, and records an `incomplete` list of anything it could not read.

### Fixed (round 5)
- **Unknown eligibility was being reported as confirmed** (F018a). `SourceReachable` returned
  true for an unknown faction, so the item read as obtainable — and 30,355 of 39,450 rows
  carried unknown faction. A character with no recorded faction skipped the check entirely.
  Eligibility is now genuinely three-state, availability gained an `unverified` state with its
  own filter, and a missing character faction yields unknown rather than eligible.
- **The NPC faction field was applied to kills** (F018b). `npcs.friendly_to` records who an NPC
  is *friendly to*, which decides trading, not looting — verified against the dataset, where
  every hostile boss carries `friendly_to = NULL` and the drop sources that do carry a side are
  Alliance-friendly NPCs a Horde player can kill. Vendors are faction-gated; kills, containers,
  objects and crafts are open. The build now fails if any kill is faction-gated.

### Added (round 5)
- `/fc talents dump` and `Modules/TalentDump.lua`: a read-only diagnostic recording node ids,
  active and maximum ranks, entries, definitions and **spell ids** per talent tree. Refuses
  under any restriction, stores nothing secret. Instructions in `docs/TALENT_DUMP.md`.

### Fixed
- **Alliance sources were recommended to a Horde character** (F016). Faction eligibility was
  not modelled at all. The dataset already carried the answer — `npcs.friendly_to` and
  `quests.faction` / `quests.classes` — and the pipeline ignored it. Every acquisition row now
  carries a faction and any class restriction, read from those tables: 100% of vendor rows and
  86% of drop rows join to the NPC table. `Gear.Availability` takes the character and returns
  `confirmed`, `future`, `faction`, `class` or `unknown`. The build fails if no row is
  Alliance-only and none is Horde-only.
- **Overlapping text in every list** (F017). The score column and the detail line were both
  anchored to the right edge and ran through each other. `W.ItemRow` is now a fixed
  three-column layout that clips instead of wrapping, with the long detail moved to the
  tooltip. Tab and filter labels no longer overflow their buttons. The UI-scale label no longer
  renders on top of its own buttons. Window grown to 1120x680.

### Added
- A "wrong faction/class" filter, so blocked items are visible rather than silently dropped.
- `Gear.SourceReachable` and `Gear.ClassName`; the class comparison uses the English name
  resolved from the class id, never the localised one.
- `test_eligibility.lua` (18 assertions) and faction tests in the pipeline suite.

### Known
Confirmed from the live recording: the 3D character model **does** render on Forever.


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

### Added — 2026-12-01 (review workflow)
- Private GitHub repository at `OpenBae404/ForeverCompanion`, `main` as the default branch
- `AUDIT_HANDOFF.md` — the reviewer's entry point: status, gaps, ten unverified assumptions in
  priority order, what passed and what was never run, and where review is worth most
- `REVIEW_FINDINGS.md` — the review log, the evaluate-don't-accept rule, and the eight checkpoints
- `CONTRIBUTING.md` — branches, pull requests, checkpoint tags and the non-negotiable rules
- `.github/workflows/checks.yml` — CI running the same `tools/check.sh` as locally
- `.github/pull_request_template.md` — forces the offline-versus-in-game distinction
- Checkpoint tags `checkpoint/c1-research`, `checkpoint/c2-architecture`, `checkpoint/c3-mvp`

### Fixed — 2026-12-01
- `tools/check.sh` resolved the interpreter relatively, so it broke from inside `pipeline/`
  (`../python3: No such file or directory`), and validated data with `--offline` against a cache
  a fresh clone does not have. Found by CI's first run (PR #1).

### Findings that changed the design
- Forever is a **retail** client (interface `16001`, `WOW_PROJECT_CAMELOT`), not a Classic client
- No combat log and no measurable performance → the gear engine is a weighted-score engine only
- Current health and power are secret even out of combat → the addon is an out-of-combat advisor
- `GetSpecialization` does not exist → role is inferred from `C_Traits`
- `GetRealmName()` is empty → character data is keyed by `UnitGUID`
