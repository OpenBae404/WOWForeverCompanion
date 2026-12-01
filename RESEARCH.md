# RESEARCH — World of Warcraft: Forever addon platform

Phase 0 findings. Every row carries its source, the date it was established, and a confidence
label from `DATA_SCHEMA.md` (`VERIFIED` / `HIGH_CONFIDENCE` / `COMMUNITY_ESTIMATE` /
`UNVERIFIED` / `OUTDATED` / `UNAVAILABLE`).

**Research date:** 2026-12-01
**Live client build at research time:** `1.60.1.71139` (ForeverDB and gBlaku/wow-forever-kb both
report this build; kb dataset generated 2026-11-30T19:11:12Z)
**Nothing in this file was verified by me inside the game client.** Everything is third-party
evidence. In-game verification is the open task tracked in `TEST_PLAN.md` §Live.

---

## 1. What the game is

| Fact | Value | Confidence | Source |
|---|---|---|---|
| Product | *World of Warcraft: Forever* — Blizzard's "Classic+" take on vanilla Azeroth, announced BlizzCon 2026 | HIGH_CONFIDENCE | [Wikipedia](https://en.wikipedia.org/wiki/World_of_Warcraft:_Forever), Polygon, PC Gamer, Windows Central (2026-09) |
| Launch date | 2026-11-04 | HIGH_CONFIDENCE | Everloot README ("WoW: Forever launched on 2026-11-04") |
| Level cap | 60 | HIGH_CONFIDENCE | ericosg/wow-forever-addons `kb/01-forever-essentials.md` §1 |
| Classes | the nine classic classes (no Death Knight / Monk / DH / Evoker) | HIGH_CONFIDENCE | ForeverDB class index lists exactly Druid, Hunter, Mage, Paladin, Priest, Rogue, Shaman, Warlock, Warrior |
| Races | classic races **plus Skyborne** | HIGH_CONFIDENCE | kb/01-forever-essentials.md §1 |
| Expansion constant | `LE_EXPANSION_LEVEL_CURRENT = 0` | HIGH_CONFIDENCE | same |
| Forever-only systems | **Legacy** perks, swing timer, experience presets, gamepad UI | HIGH_CONFIDENCE | same, §3 |
| Current content state | raids (Onyxia's Lair, Barrow Deeps, Hyjal Summit per ForeverDB article index) **open 2026-12-09** — eight days after this research | COMMUNITY_ESTIMATE | ForeverDB article `wow-forever-raids-open-9-december-everything-to-prepare` |

**Consequence for this project:** at research time the game is in its *pre-raid* window. "Pre-Raid
BiS" is the live, relevant target; "Raid BiS" is future-phase and must be filtered out of
"obtainable now" per the brief §17.

---

## 2. The single most important technical finding

**Forever is a retail client, not a Classic client.**

`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` (value 18). Game type `camelot` (alias `forever`), family
`mainline`. Blizzard's own statement (2026-09-15) is that it shares "the vast majority of APIs
available in 12.1.5". TOC interface number is **`16001`**.

Confidence: **VERIFIED by two independent third parties** —
`Thunderz96/forever-addon-kit` (beta, build 1.60.1.69893, captured 6,045 globals / 11,417 frames /
269 namespaces into `data/forever_api.json`) and `ericosg/wow-forever-addons`
(`kb/01-forever-essentials.md`, checked against `wow-ui-source` at 1.60.1.71091, probed live in
client 2026-11-25). Both repos independently publish `## Interface: 16001`.

Everything an experienced Classic addon developer knows about the API is wrong here. The brief's
premise ("Classic-style addon") must be inverted: **write a Midnight-era retail addon, subtract
retail-only systems, add the classic ones.**

### Dead globals (no shim)
`GetItemInfo`, `GetItemCount`, `GetContainerItemInfo`, `GetSpellInfo`, `GetSpellCooldown`,
`UnitAura` / `UnitBuff` / `UnitDebuff`, `GetTalentInfo`, `GetNumTalentTabs`, `GetNumSkillLines`,
`GetQuestLogTitle`, `IsAddOnLoaded`, `GetAddOnMetadata`, `SendAddonMessage`,
`CombatLogGetCurrentEventInfo`, `GetMouseFocus`, `EasyMenu`, `InterfaceOptions_AddCategory`.

Replacements: `C_Item`, `C_Container`, `C_Spell`, `C_UnitAuras`, `C_Traits` /
`C_SpecializationInfo`, `C_SkillInfo`, `C_QuestLog`, `C_AddOns`, `C_ChatInfo`, `GetMouseFoci`,
`MenuUtil`, `Settings`. Several return **tables** where the old global returned a tuple.

### The version-check trap
Retail addons commonly test `select(4, GetBuildInfo()) >= 100000` to mean "modern client". Forever
answers `16001`, so such addons take the Classic path and break. Detect Forever with
`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`, never with a numeric threshold.

---

## 3. Restrictions that delete features from the brief

### 3.1 Secret values ("addon disarmament") — affects §12, partially §4
In restricted contexts APIs return opaque *secret values*. Arithmetic, comparison, `#`, table-key
use, indexing, or `if secretBoolean` on one raises a Lua error. They may be concatenated, stored,
and handed to specific widget setters. **Written to SavedVariables as `nil`.**

Observed (open world, 2026-11-25, build 71091, ericosg probe):

| Value | Out of combat | In combat |
|---|---|---|
| `UnitHealth("player")`, `UnitPower("player")` | **secret** | secret |
| `UnitHealthMax("player")` | readable | readable |
| auras, cooldowns, unit stats | readable | **secret** |
| `UnitName`, `UnitGUID`, `UnitLevel("target")` | readable | readable |

**Every open-world fight activates the `Combat` restriction**, not only instances.

Consequence: ForeverCompanion is an out-of-combat advisor. That is a good fit — gear, talents,
professions, planning and farming review all happen out of combat. It must never read auras or
cooldowns during combat, and must guard with `issecretvalue` / `C_Secrets.Should*BeSecret()`
before any branch.

### 3.2 No combat log — kills part of §10 and all of §6's "measured DPS"
`C_CombatLog.IsCombatLogRestricted()` returns true at all times. There is no insecure
`GetCurrentEventInfo`. Registering `COMBAT_LOG_EVENT_UNFILTERED` is reported to raise a
blocked-action error (exact behaviour UNVERIFIED).

Consequence:
- **No addon-side DPS/HPS simulation or measurement is possible.** The brief §6 already forbids
  presenting a gear score as a measured DPS gain; the platform now forbids measuring at all.
  Everything the gear engine outputs is a **weighted score**, labelled as such.
- The farming session tracker (§10) cannot count kills from the combat log. It can use
  `UNIT_DIED` / `PARTY_KILL`, loot events, `C_DamageMeter` (built-in, loads on Forever), and money
  deltas. Gold/hour from money deltas and loot events is sound; kills-per-hour is approximate.

### 3.3 No `GetSpecialization` — affects §4, §5, §6, §11
Retail specializations do not exist. Talents are the retail **Traits** system with classic-shaped
trees: `Enum.TraitConfigType.CamelotCombat = 4`. Dual spec exists via
`C_SpecializationInfo.GetActiveSpecGroup` / `SetActiveSpecGroup`. **Legacy** has no namespace of
its own: it is `C_Traits` trees `1187/1188/1189` plus `C_MajorFactions` faction `2802`, panel
`ToggleLegacySystemUI`, unlocked at level 25.

Consequence: "Feral / Resto / Balance" is **not** a client-reported value. ForeverCompanion must
infer the active role from the player's spent trait points, and let the user override it. This is
a core piece of design work, not a lookup.

### 3.4 Names have surnames, not realms — affects any player keying
`UnitName` returns `name, surname`, separator is a space. `GetRealmName()` returns the **empty
string**. A server change around 2026-11-21 removed realm names from sender strings and broke
BigWigs, ElvUI and Details. **Key all character data by `UnitGUID("player")`.**

### 3.5 `C_Something ~= nil` proves nothing
Only ~10 globals were removed versus retail, so `C_MythicPlus`, `C_EncounterJournal`, `C_Housing`
etc. are non-nil although the systems do not exist. Feature-detect by behaviour or
`C_GameRules.IsGameRuleActive`. **The Encounter Journal is absent** — the brief §7's boss/loot
database cannot be read from the client and must be shipped as data.

### 3.6 SavedVariables — resolved, previously fatal
Beta builds wrote SavedVariables and never read them back (forever-bugs #74). **Fixed in build
1.60.1.70009.** Current builds persist normally; `LoadSavedVariablesFirst: 1` is available.
Confidence: HIGH_CONFIDENCE (`forever-addon-kit` README and `wow-forever-addons`
`kb/research/forever-platform.md` line 154 both record the fix; ericosg's own addons depend on it
working at build 71091). **To re-verify in game before relying on it** — it is the backbone of
every persistent feature in the brief.

### 3.7 Packaging
No addon site (CurseForge, Wago, WoWInterface) had a Forever game flavour as of 2026-09; Everloot
now publishes to CurseForge, so this has likely changed. `Name_Mainline.toc` **does** load on
Forever; `Name_Classic.toc` does not.

---

## 4. Existing addons — what already exists

The brief asks for something that **substantially exists already**. Honest assessment:

### Everloot — https://github.com/Everloot/everloot (AGPL-3.0 code, CC BY-SA 4.0 data)
Live since launch day. 100 MB repo, ~56 Lua modules in the addon alone, plus a web app, a desktop
companion app, a Supabase backend and an **MCP server** (`https://everloot.app/mcp/public`).
Addon modules already include `gold.lua`, `gph.lua`, `drops.lua`, `instance_data.lua`,
`crafting_plan.lua`, `crafting_sources.lua`, `planner.lua`, `plan.lua`, `auctions.lua`,
`player_progress.lua`, `owned.lua`, `itemfacts.lua`, `census.lua`, `disenchant.lua`,
`flight_times.lua`.

Its site already ships: item/NPC/quest/vendor/profession database, talent calculator, raid
builder, world map, auction price history, change tracker, guild ladder, census.

Everloot's product is a **crowd-sourced database**: "the site states a fact only once three
installs agree". It records what you see and reports it. It is *not* a personal progression
advisor — there is no BiS engine per spec, no consumable advisor, no readiness score, no ranked
farm list keyed to your gear.

### ForeverDB — https://foreverdb.net (first-party-grade datamining, API key required)
Datamined from the client every build, plus player addon uploads. Already has: items, spells,
talents, Legacy calculator, **gear planner**, **DPS simulator**, raid & dungeon planner, class
guides and rotations for all nine classes, tier lists, travel planner, combat log replay,
professions, consumables, camping, vendors, reputation. Also ships its own **Companion addon** and
an **Uploader**. Overlap with the brief is very high.

### Others
- `gBlaku/wow-forever-kb` — keyless static JSON/CSV/SQLite item+quest+loot dataset, rebuilt daily.
- `Thunderz96/forever-addon-kit` (MIT) — captured API baseline, porting tools, 3 small addons.
- `ericosg/wow-forever-addons` (MIT) — the best written platform knowledge base found; luacheck
  globals list generated from the real client.
- `TylerAkins/forever-quest-markers` (GPL-3.0) — quest DB from AllTheThings' Forever data.
- `Questie/QuestieDB` (GPLv3) — has a Forever database.
- `imperial64/forever-addon-dev` — in-game API dump with signatures and a restrictions catalogue.
- `smoergi/OneForAll_Forever` — **does not exist** (GitHub 404). The brief's list is not reliable.
- `metaforge.app/wow-forever`, `wowforever.gameslantern.com` — 403 to a plain client; not
  machine-readable without a browser.

**Verdict on duplication:** building the *database* layer again would be waste. Building the
*personal advisor* layer is genuinely unserved. ForeverCompanion should consume existing data and
own the reasoning. See `ARCHITECTURE.md` §Data and `PROJECT_PLAN.md` §Decisions.

---

## 5. Data sources, with licence reality

Detail in `DATA_SOURCES.md`. Summary of what is actually usable:

| Source | Access | Licence | Usable? |
|---|---|---|---|
| gBlaku/wow-forever-kb | static files, **no key**, CORS, daily rebuild | repo has **no LICENSE**; its inputs are wago.tools DB2, Questie (GPLv3), vmangos (GPLv2) | yes for development; attribution + GPL-compatible licensing for us; do not relicense |
| ForeverDB API | API key, Battle.net login + approval; free 5,000/day & 30/min, paid $5.99/mo for 10,000/day | free tier **requires a visible credit link** to foreverdb.net | yes — **needs the user to create the key** |
| Everloot open data export | `everloot.app/database/download`; free key lifts the rate limit | `observed/` CC BY-SA 4.0, `game-files/` under Blizzard's terms | yes with attribution + share-alike on our data files |
| Everloot MCP | `https://everloot.app/mcp/public`, streamable-http | read-only public tier | yes, for research — not a runtime dependency |
| Blizzard Game Data API | `develop.battle.net` | Blizzard API terms | **no Forever auction endpoint exists** (Everloot states this explicitly; prices come from addon scans) |

**Never ship an API key in the addon or in SavedVariables.** ForeverDB states this directly. The
pipeline fetches with the key and bundles the *result*.

### Numbers available right now, keyless
From `https://gblaku.github.io/wow-forever-kb/api/meta.json`, generated 2026-11-30:
`items 22,839` · `quests 4,244` · `item_sources 62,457` · `items_from_classic_data 5,013` ·
`items_still_hidden 7,500` · build `1.60.1.71139`.

**5,013 of 22,839 items carry Classic-derived stats, and 7,500 Forever items are still hidden in
the client.** Those two numbers are the honest ceiling on any BiS engine today, and the reason
`DATA_SCHEMA.md` makes `CLASSIC_DERIVED` a first-class flag rather than a footnote.

---

## 6. Theorycrafting — the real gap

The brief forbids inventing stat weights (§3) and I have not found a Forever-specific, citable
source of Druid stat weights. ForeverDB publishes class guides, rotations, tier lists and a DPS
simulator; those are the right primary source, and reading them is Phase-2 research, not done
here. Until then:

- the gear engine ships **no default weights presented as authoritative**;
- it ships an editable weight profile per role, seeded from a cited guide, with the citation shown
  in the UI;
- every score is labelled a weighted score, never a DPS or HPS figure.

`THEORYCRAFTING.md` holds the open questions and will hold the sourced weights.

---

## 7. Feasibility verdict per brief section

| § | Feature | Verdict |
|---|---|---|
| 4 | Character scanner | **Feasible.** Retail `C_*` APIs. Role must be inferred from `C_Traits`, not read. Health/power are secret even in town — irrelevant for gearing. |
| 5 | Dashboard | Feasible. Readiness score must be transparent and clearly a heuristic. |
| 6 | BiS / gear engine | **Feasible as a weighted-score engine only.** No simulation, no measured DPS. Quality is capped by the 5,013 Classic-derived + 7,500 hidden items. |
| 7 | Dungeon / raid planner | Feasible as shipped data. **Cannot** be read from the client — no Encounter Journal. Waypoints via TomTom only if a Forever build of TomTom exists (UNVERIFIED). |
| 8 | Professions / crafting | Feasible. Retail professions UI and APIs are present. |
| 9 | Consumables / buffs | Feasible as shipped data + inventory check. Buff *stacking* rules are Forever-specific and must be sourced, not assumed from Classic. |
| 10 | Gold farming intelligence | **Partly.** Ranking and routes: feasible. Session tracking: gold and loot yes (money + loot events); kill counting approximate (no combat log). Gold/hour figures for *other* people's farms are COMMUNITY_ESTIMATE at best. No auction API exists; prices need the player's own scans or Everloot's. |
| 11 | Talents / builds | Feasible. `C_Traits`. Talent *import* unverified — ship a visual guide first. |
| 12 | Rotation guide | Feasible as static reference text only. No combat-log-driven rotation help; auras and cooldowns are secret in combat. |
| 13 | Progression planner | **Feasible and the actual product.** Pure out-of-combat reasoning over scanned state + shipped data. |
| 14 | Extras | Tooltip upgrade markers, wishlist, lockout tracker, shopping lists: feasible. Better-item loot notifications: feasible out of combat only. |
| 15 | UI | Feasible. Retail UI toolkit: `Settings`, `MenuUtil`, ScrollBox, Edit Mode, addon compartment. |
| 16 | Architecture | Feasible as written, with SavedVariables confirmed working post-70009. |
| 17 | Data integrity | Feasible and mandatory — see §5 numbers. |

**Nothing in the brief is impossible except measured performance (simulation / DPS / HPS) and
combat-log-derived anything.** Those are platform-closed, not merely hard.

---

## 8. Open questions for in-game verification

Tracked in `TEST_PLAN.md`. The ones that change the design:

1. Do SavedVariables persist on the current live build? (Everything depends on it.)
2. What exactly does `C_Traits` return for a Forever Druid — tree IDs, node IDs, and can a role be
   inferred reliably from points spent?
3. Are the Legacy trees `1187/1188/1189` per class or shared?
4. Does `C_Item.GetItemInfo` return full stat tables out of combat for bag and bank items, or does
   it need `C_Item.RequestLoadItemDataByID` warming?
5. Is bank content readable while the bank frame is closed? (Brief §4 asks for "known bank
   contents" — on retail this requires a cached scan.)
6. Does a Forever build of TomTom exist?
7. Does talent-config import work for third-party addons?

---

## 9. Sources

Fetched or cloned 2026-12-01 unless stated.

- https://en.wikipedia.org/wiki/World_of_Warcraft:_Forever
- https://foreverdb.net/ and https://foreverdb.net/developers
- https://github.com/Thunderz96/forever-addon-kit (MIT, snapshot 2026-09-24, build 69893)
- https://github.com/ericosg/wow-forever-addons (MIT, `kb/` checked at build 71091, probed 2026-11-25)
- https://github.com/Everloot/everloot (AGPL-3.0 / CC BY-SA 4.0, pushed 2026-12-01)
- https://github.com/gBlaku/wow-forever-kb + https://gblaku.github.io/wow-forever-kb/api/meta.json
- https://github.com/Gethe/wow-ui-source (UI source mirror, pushed 2026-12-01)
- Cited inside the repos above: forever-bugs #74, Blizzard beta known-issues / development-notes
  forum posts, icy-veins.com/wow-forever addon article (2026-09-15)

Checked and rejected as sources: `smoergi/OneForAll_Forever` (404),
`metaforge.app/wow-forever` (403), `wowforever.gameslantern.com` (403).
Reachable but not yet assessed: eternadex.com, db.wowforevertome.com, azeroth-db.github.io,
60.tools, forever-tool.com, foreverbase.org.
