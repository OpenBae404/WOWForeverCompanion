# REVIEW_FINDINGS

The log of independent review. One entry per finding, with our evaluation and what we did.

Findings are **evaluated, not accepted.** A reviewer's claim is treated exactly like any other
source: it must cite something checkable. A finding that cannot be reproduced, or that rests on
Classic Era or Retail behaviour rather than Forever behaviour, is recorded as **rejected** with
the reason. Agreeing with a confident reviewer who is wrong would put fabricated game data into
the addon, which is the one thing this project must not do.

## How a finding is handled

1. **Reproduce it.** If it is about data: `cd pipeline && python -m forevercompanion_data.cli
   report`, or a query against the source. If it is about code: a failing test first.
2. **Check the source.** Forever-specific evidence with a URL, a date and a client build, or an
   in-game observation. Classic Era, Season of Discovery and Retail behaviour do not settle a
   Forever question (`RESEARCH.md` §2).
3. **Decide:** `accepted`, `accepted-with-changes`, `rejected`, or `deferred` with a reason.
4. **Record it below**, then fix it on a feature branch with a test that would have caught it.

## Status vocabulary

| Status | Means |
|---|---|
| `open` | logged, not yet evaluated |
| `accepted` | reproduced and fixed as described |
| `accepted-with-changes` | the problem is real, the proposed fix was not taken; says why |
| `rejected` | not reproducible, or the evidence does not apply to Forever |
| `deferred` | real, out of the current phase; linked to the `PROJECT_PLAN.md` item |

## Review checkpoints

Each checkpoint is a tagged commit on `main` plus a request for review. See `CONTRIBUTING.md`
for the mechanics. Repository: <https://github.com/OpenBae404/ForeverCompanion> (private).

| # | Checkpoint | State | Reviewed at |
|---|---|---|---|
| C1 | Research and technical feasibility | **ready for review** | commit `4416d49`, tag `checkpoint/c1-research` |
| C2 | Architecture and data schema | **ready for review** | same commit; `ARCHITECTURE.md`, `DATA_SCHEMA.md` |
| C3 | Initial functional MVP | **ready for review (offline only)** | commit `6d46f90`, tag `checkpoint/c3-mvp` |
| C4 | BiS and gear optimization | partially ready — engine built, weights sourced for 3 of 5 Druid roles | `Modules/Gear.lua`, `THEORYCRAFTING.md` |
| C5 | Gold farming and crafting | not started (Phase 4) | — |
| C6 | Talent and consumable recommendations | not started (Phase 3/4, needs the ForeverDB key) | — |
| C7 | Full integration | not started (Phase 5) | — |
| C8 | Release readiness | not started (Phase 6); blocked on the licence question in `AUDIT_HANDOFF.md` §5 | — |

**Start with `AUDIT_HANDOFF.md`.** §9 lists where review is most valuable and §7 lists every
unverified assumption, in priority order.

## Round 1 — GPT static review at commit `19672532`, 2026-12-01

Ten findings evaluated. **Eight accepted, two accepted with changes, one rejected.** Every
accepted fix has a regression test that fails without it.

The round's most valuable outcome was not a fix but a research result the review forced:
chasing P0-002 and P1-004 turned up that ForeverDB **publishes numeric stat weights per spec at
level 60**, which replaces our rank-factor heuristic for level 60 characters entirely. That
answers the core of P0-002 with evidence rather than with a better heuristic.

### F001 — stat priorities applied outside the level range their source covers
- **Checkpoint:** C4 · **Reviewer:** GPT · **Date:** 2026-12-01 · **Maps to:** P0-001
- **Claim:** priorities sourced for level 20-30 dungeon content were being applied to
  higher-level characters; scope should be enforced programmatically.
- **Reproduction:** confirmed by reading `Gear.Score`. `scope` existed as prose in the data and
  was never consulted. A level 60 druid got the levelling ordering.
- **Evaluation:** correct, and the worst kind of bug this project can have — it is silent
  extrapolation, which `CLAUDE.md` rule 1 exists to prevent. The scope field was documentation
  pretending to be a control.
- **Status:** **accepted**
- **Action:** every profile now declares `levels {min,max}`. `Gear.ProfileFor(role, level)`
  picks only a profile whose source covers that level; `Gear.Score` and `Gear.Report` refuse
  outside it and name the range. Ranges nothing covers are emitted as declared gaps
  (`Data/StatGaps.lua`) with a written reason, and the UI shows the reason instead of a score.
  `validate_profiles` fails the build if two profiles for one role overlap, so the engine can
  never have to guess. Tests: `test_gear.lua` F001 block, `test_statweights.py`
  `test_overlapping_level_ranges_for_one_role_are_rejected`.

### F002 — Classic-derived data should be opt-in
- **Maps to:** P1-002 · **Status:** **accepted with changes**
- **Claim:** Classic-derived items should be opt-in rather than shown by default.
- **Evaluation:** the risk is real — 4,851 of 11,633 equippable items carry Classic-filled
  stats. But hiding them by default trades one silent error for another: the player stops being
  told about items they can actually obtain, and the omission is invisible. The brief's
  requirement (§17) is *separation and labelling*, which is met, not suppression.
- **What was done instead:** kept on by default, and made the dependency impossible to miss —
  `Gear.ClassicDerivedCount` counts how many of a report's recommendations rest on
  Classic-derived stats and the Gear tab states the number, every such row stays marked, and
  `/fc classic off` turns them off in one command. If the reviewer still disagrees, the change
  is one default.
- **Action:** `Gear.ClassicDerivedCount`, `L.CLASSIC_COUNT`, `handlers.classic`.

### F003 — an owned upgrade below the candidate limit was missed
- **Maps to:** P1-001 · **Status:** **accepted**
- **Claim:** `Gear.Report` only inspected the top-ranked candidates, so an owned item that
  ranks below the limit is never reported as equippable now.
- **Reproduction:** a real bug. With `limit = 3`, an owned chest ranked 20th in the dataset was
  invisible, even though the player could equip it immediately.
- **Evaluation:** correct and user-visible. It defeats one of the alpha's stated purposes.
- **Action:** `Gear.OwnedForSlot` scores **every** item in bags, bank and equipped for the
  slot, independently of the global ranking, and `Gear.Report` takes its owned upgrade from
  that list. Test: `test_gear.lua` takes the *lowest*-ranked candidate from a 30-deep list,
  puts it in the bags, and asserts it is reported.

### F004 — an owned item was filtered out by the acquisition check
- **Maps to:** P1-001 (second half) · **Status:** **accepted**
- **Claim:** availability filtering should not apply to an item already owned.
- **Evaluation:** correct, and it was a second path to the same user-visible failure: an owned
  item whose source data is unknown was dropped by `requireObtainable`, although acquisition is
  irrelevant for something in your bags.
- **Action:** `Gear.Candidates` keeps a candidate when `owned` is true regardless of
  availability.

### F005 — the Bear Form armour multiplier
- **Maps to:** P1-003 · **Status:** **accepted**
- **Claim:** "increased by 180%" implies a multiplier of 2.8, not 1.8.
- **Evidence checked:** the source says *"Bear Form adds 180% armor from items"* and *"Bear Form
  raises the armor from your items by 180%"* — https://foreverdb.net/class/Druid/pve, retrieved
  2026-12-01, build 1.60.1.71139. Both readings are an increase **of** 180%, so x2.8.
- **Evaluation:** the reviewer's arithmetic is right and our 1.8 was wrong. Note the finding
  only matters for the ordering-based profile: the published level 60 weights price armour at
  0.15 themselves, so applying a multiplier there would count armour **twice**. The engine now
  applies it to the ordering method only.
- **Still unverified:** the multiplier has not been checked against the game. Tracked as
  `AUDIT_HANDOFF.md` assumption A5. Dire Bear Form (level 40) has its own, unstated multiplier
  and is not modelled.
- **Action:** multiplier moved into the data as `bearArmorMultiplier: 2.8`, applied only for
  `method == "stat-ordering"`. Tests assert the value, the arithmetic, and its absence from the
  level 60 profile.

### F006 — equipment compatibility
- **Maps to:** P1-005 · **Status:** **accepted**
- **Reproduction:** three real defects in `INV_TYPES_FOR_SLOT` and `Gear.Usable`:
  ranged inventory types (15, 25, 26) were accepted as main-hand candidates; shields (14) were
  accepted in the off hand with no proficiency gate, so **a Druid could be recommended a
  shield**; and only `Cloth/Leather/Mail/Plate` were gated, leaving `Shield` and `Idol`
  ungated.
- **Evaluation:** correct. This was the finding most likely to produce a visibly absurd
  recommendation.
- **Action:** the slot map was rewritten with per-slot comments; `GATED_ARMOR_SUBCLASSES` now
  includes Shield, Idol, Libram, Totem and Sigil; `Gear.Usable` takes the slot and refuses an
  off-hand weapon unless the class can dual wield (`DUAL_WIELD_CLASSES`, written with its
  source: vanilla rules); and `Gear.ResolveConflicts` runs a set-level pass so a two-handed
  main hand blocks the off hand and a unique-equipped item is never recommended in both halves
  of a ring or trinket pair. Tests cover each case, including that a bow is not a main-hand
  candidate and a Druid is never offered a shield.

### F007 — availability treated unknown provenance as obtainable
- **Maps to:** P1-006 · **Status:** **accepted**
- **Claim:** `Gear.Obtainable` returned true when provenance was missing, and compared phases
  by equality rather than cumulatively.
- **Reproduction:** both confirmed by reading the function. `if not current or not prov or
  prov.phase == current then return true end` — a missing envelope returned *obtainable*, which
  inverts this project's own rule that absence is `UNAVAILABLE`.
- **Evaluation:** correct on both counts. The equality bug is latent today, because every row is
  `pre-raid`, but it would have made every pre-raid item vanish the moment the phase advanced —
  eight days away.
- **Action:** replaced with `Gear.Availability` returning `"confirmed" | "future" | "unknown"`.
  Unknown is never obtainable. Phases compare by index through `Util.PhaseIndex`, so content
  unlocked earlier stays unlocked. The Gear tab shows a non-confirmed state next to the item.

### F008 — scoring method does not model caps, sets or item interactions
- **Maps to:** P0-002 · **Status:** **accepted with changes**
- **Claim:** median normalisation is a heuristic, not evidence of relative stat value; and the
  engine ignores stat caps, diminishing returns, set bonuses and item interactions.
- **Evaluation:** both halves are right, and the first half is the more important. It is also
  what the research this finding prompted has now largely removed: ForeverDB publishes
  **numeric stat weights** per Druid spec at level 60, so for level 60 characters the engine no
  longer normalises anything — `score = Σ weight × value`, with the source's own numbers.
  Four profiles now use published weights; three levelling profiles still use the ordering
  method and say so in the UI, because an ordering is all their source gives.
- **Deferred, with reasons:** stat caps and diminishing returns need Forever-specific numbers
  nobody has published — the engine stays linear and the UI says so. Set-bonus and whole-set
  optimisation needs item-set data the pipeline does not yet ingest, and is Phase 3 work on
  `phase/3-progression-planner`. Sensitivity testing of unstable rankings is accepted in
  principle and not yet written.
- **Not accepted:** "never present a heuristic ranking as definitive BiS" — already honoured.
  No UI string says BiS; the tab is "Gear", every number is labelled a score, and the method,
  scope, source URL and the source's own caveat are shown beneath every recommendation.

### F009 — Feral Cat and Restoration Raid had no usable profile
- **Maps to:** P1-004 · **Status:** **accepted**
- **Evaluation:** correct, and it blocked one of the user's two main roles.
- **Action, from research prompted by this finding:** Feral **melee DPS at level 60 is now
  sourced** from ForeverDB's simulator (`1 attack power = 1`: hit 3.72, Agility 2.49, Strength
  2.4) and is selectable with `/fc role feral-dps`, because the Feral tree covers bear and cat
  and the client offers no way to tell which the player means. Its limits are recorded: the
  source does not say cat or bear, and the set covers only four stats, so it undervalues crit,
  haste and weapon damage. Restoration at level 60 is now a published weight set, which the
  source does not split between dungeon and raid — so we do not split it either. Cat DPS below
  level 55 and all PvP weights remain **declared gaps** with written reasons.

### F010 — repository visibility discrepancy
- **Status:** **rejected as a discrepancy** (the observation itself was accurate)
- **Claim:** `WOWForeverCompanion` is public, which conflicts with an earlier report that the
  redundant repository had been made private.
- **Evidence:** both states were real, in sequence. The repository was created by another of the
  user's own sessions at 14:56 UTC and was public. It was set to private during this session at
  roughly 15:02 UTC as a precaution, the user then confirmed it was theirs and asked for it to
  be made public again, and it was. The user subsequently asked for the Phase 2 code to be
  pushed there as well, so its contents are public **by the owner's decision**.
- **Evaluation:** not a discrepancy and not a leak — a timeline. No credential was ever in
  either repository; the tree was scanned before each push.
- **Action:** none on the repositories. Recorded here so the sequence is on the record.

## Round 2 — first live test, v0.1.0-alpha.1, 2026-12-01

Four findings from the first in-game run. **All four accepted.** Full session record in
[`docs/live-tests/2026-12-01-alpha1.md`](docs/live-tests/2026-12-01-alpha1.md).

Both P0s were caused by things offline testing structurally could not see: a German client and a
level 60 character. 136 engine assertions passed while both bugs were live.

### F011 — raid loot recommended during the pre-raid phase
- **Checkpoint:** C4 · **Maps to:** P0-LIVE-001 · **Status:** **accepted**
- **Claim:** the dashboard recommended five items from Ahn'Qiraj Temple, Naxxramas and
  Blackwing Lair while the phase was pre-raid.
- **Reproduction:** all five confirmed in the dataset with those zones —
  `Gloves of Enforcement` 21672, `Bonescythe Pauldrons` 22479, `Legplates` 22477,
  `Waistguard` 22482, `Drake Fang Talisman` 19406.
- **Root cause, and it was mine.** `normalize.py` stamped `phase = CURRENT_PHASE` on **every**
  acquisition row, taking the phase from the *dataset build* rather than from where the item
  comes from. So `Gear.Availability` compared `pre-raid == pre-raid` for all 39,450 rows and
  answered "confirmed" for everything. The F007 fix in round 1 made the comparison correct and
  left the input fabricated — a validator checking the shape of a field whose value was invented.
  This is precisely the failure mode `CLAUDE.md` rule 1 exists to prevent, committed by the
  pipeline against itself.
- **Fix:** `pipeline/data/instances.json` classifies content phase per source zone, cited.
  Onyxia's Lair, Barrow Deeps and Hyjal Summit are `raid-1` (ForeverDB: opening 2026-12-09).
  Molten Core, Blackwing Lair, both Ahn'Qiraj raids, Naxxramas and Zul'Gurub are **`unknown`** —
  Classic Era raids that no source confirms for Forever, so the addon must not call them
  obtainable. A drop or container with no recorded zone is also `unknown`. Every row now carries
  a written `phaseNote` for why it landed where it did.
- **Distribution after the fix:** 25,275 rows `pre-raid`, 14,058 `unknown`, 117 `raid-1`.
  2,126 items have no source in the current phase and are no longer offered.
- **Guards added:** `validate` rejects a row with no phase reason, rejects an unrecognised phase
  value, and **fails the build if every row lands in the current phase** — the exact shape of
  this bug. `Gear.Availability` now names the blocking instance. The UI reports how many
  higher-scoring items were excluded, so a short list is explained rather than looking broken.
- **Tests:** `test_availability.lua` asserts each of the five named items is not confirmed and
  reaches no acquire list; `test_normalize.py` asserts the zone classification directly.

### F012 — a localised class name used as a data key
- **Maps to:** P0-LIVE-002 · **Status:** **accepted**
- **Claim:** `Scanner.lua` stored `UnitClass("player")`'s first return, which is localised, and
  `Gear.Usable` looked up `Proficiency[char.class]`. On a German client that is `"Druidin"`
  against English keys, so the lookup returned nil and **every proficiency check was skipped.**
- **Evaluation:** correct, precise, and the reviewer identified the exact mechanism. A Druid
  could have been offered plate, mail, a shield or a sword. It did not show in the reported
  output only because the top-scoring items happened to be leather.
- **Fix:** the scanner now stores `class` (localised, display only), `classFile` (the canonical
  token) and `classID` (numeric). `Proficiency.lua` is **emitted keyed by numeric class id**,
  with the English name as a field. `Gear.Usable` keys by `classID` and **fails closed**: with
  no proficiency table for the class it refuses armour and weapons outright and says why, rather
  than passing them through.
- **Tests:** the Lua stub's `UnitClass` now returns the German female form `"Druidin"` by
  default, so the bug is reproducible offline forever. `test_scanner.lua` asserts proficiency
  resolves by id, is *not* reachable by the localised name, that a German-client Druid is still
  refused plate, and that an unknown class id refuses equipment instead of skipping the check.

### F013 — the profession scanner listed every skill line the client knows
- **Maps to:** P1-LIVE-003 · **Status:** **accepted**
- **Claim:** nearly every profession appeared, repeatedly, all 0/0, including internal
  `Test Profession [DNT]` entries.
- **Evaluation:** correct. `C_TradeSkillUI.GetAllProfessionTradeSkillLines()` enumerates every
  line the client knows, learned or not. Wrong API for the question "what does this player know".
- **Fix:** uses `GetProfessions()` / `GetProfessionInfo()`, which return only the player's own,
  with real rank and maximum; internal, test and deprecated names are filtered by pattern; and
  it **fails closed** — if the API is absent it reports nothing and records the gap as unread,
  rather than listing everything.
- **A second bug the new test found:** `GetProfessions()` returns five positional values and any
  of them can be nil. Collecting them with `{ GetProfessions() }` leaves holes, and `ipairs`
  stops at the first one — so professions after an empty slot were silently dropped. Now read
  by position with `select`.
- **Tests:** `test_scanner.lua` asserts the three learned lines are reported with real maxima,
  that `[DNT]`, `zzOld` and merely-known lines are not, and that a missing API invents nothing.

### F014 — the dashboard did not show what a recommendation rested on
- **Maps to:** P1-LIVE-004 · **Status:** **accepted**
- **Evaluation:** correct, and it compounded F011: an unobtainable raid item looked exactly like
  a confirmed upgrade. The Gear tab had the markers; the dashboard, which is what the user
  actually reads, did not.
- **Fix:** every top-upgrade row now carries a second line stating whether the stats come from
  the Forever client or from Classic data, and whether the item is obtainable now, in a later
  phase, or unknown — with the source note beside it. Acquirable recommendations default to
  confirmed-only, and the count of excluded items is shown.
- **Not accepted as stated:** "show Classic-derived alternatives separately or by explicit
  opt-in". Keeping them visible but marked is the round-1 F002 decision and the reasoning has
  not changed; what was missing was the marking, which is now there on both tabs.

### F015 — UI layout and incomplete German localisation
- **Maps to:** P2-LIVE-005 · **Status:** **accepted, partly deferred**
- **Done:** the German locale gained the 18 strings added since it was written, so the dashboard
  and gear tab no longer fall back to English mid-sentence on a deDE client.
- **Deferred to `phase/3-progression-planner`:** side-by-side equipped-versus-recommended
  comparison, separating current-content from future-content recommendations as a browsable
  preview rather than an exclusion, and the dashboard layout itself.

## Round 8 — review of `4e8e118`, 2026-12-01

Three findings. **All three accepted**; two were live bugs, one was dead code.

### F021 — `Talents.lua` read the live API without the gate
- **Status:** **accepted**, fixed.
- `Spent`, `NodeRanks` and `Describe` called `C_Traits` directly. They did not check whether a
  restriction was active, did not check that secrecy could be determined, and used
  `GetNodeInfo`'s return without validating it was a readable table or that `activeRank` was a
  number. `TalentDump` had all of that; `Talents` had none of it.
- Now: `T.CanReadLive()` gates every live read and refuses when secrecy or restriction state
  cannot be determined. Node lists and node info are validated before use, and a non-numeric
  rank contributes nothing rather than being coerced.
- **The UI no longer triggers live reads at all.** The scanner takes a snapshot while reading
  is known to be safe; `Role.Infer` reads the snapshot. `TRAIT_CONFIG_UPDATED`,
  `ACTIVE_COMBAT_CONFIG_CHANGED`, `ACTIVE_TALENT_GROUP_CHANGED` and `PLAYER_TALENT_UPDATE`
  invalidate it, so a dual-spec switch refreshes rather than serving a stale spec. Each
  registration is wrapped in `pcall`, because registering an event this client does not know
  raises and aborts the file.

### F022 — the ambiguous-Feral branch was unreachable
- **Status:** **accepted**, fixed. The sharpest catch of the round.
- The code was `if describe and describe.role then ... if describe.spec == "feral" and
  roleConfidence == "UNAVAILABLE" then`. But when cat and bear cannot be told apart,
  `FeralSide` returns **nil**, so `describe.role` is nil and the outer test fails — the branch
  written for that exact case could never run. It fell through to the tree-name path instead.
- Now the Feral case is tested on `describe.spec`, not on `describe.role`. And it **no longer
  defaults to tank**: it returns no role plus the reason, naming the command to choose. A
  manual choice still wins.
- Confidence degrades honestly: points on unmapped nodes, or a tie between trees, yield
  `UNVERIFIED`, never `VERIFIED`.
- Labels normalise, so `feral-cat` and `feral-dps` are the same thing — along with bear, resto,
  moonkin and the rest. The mislabelled Restoration dump still fails to match, which is the
  behaviour the fixture pins.

### F023 — the profession advisor matched a localised name
- **Status:** **accepted**, fixed. **F012 for the third time**, in a third place.
- `P.Known` stored `GetProfessionInfo`'s name, which is localised — `"Lederverarbeitung"` on
  the operator's German client — and `P.Upgrades` matched it against English recipe data. The
  lookup never hit, so a German client silently got **no craftable upgrades at all**.
- Now keyed by Blizzard's stable skill line ids (165 Leatherworking, 185 Cooking, 393 Skinning
  and the rest). The localised name is kept for display only. An unrecognised skill line is
  **skipped and reported**, not guessed at.
- `test_review_fixes.lua` feeds the advisor a German profession table and asserts it still
  returns Leatherworking and Cooking upgrades.

**Pattern worth naming:** three separate bugs now, all the same shape — a localised string used
as a data key. `CLAUDE.md` says to key by id; the checklist for any new lookup is now "is this
value localised?".

## Round 6 — parallel workstreams, 2026-12-01

### F020 — diagnostic hardening
- **Status:** **accepted**, fixed. Every point in the review was a real hole.
- `TalentDump` indexed and iterated API tables without checking type or secrecy first; it now
  validates each one and skips unreadable ones into a recorded `incomplete` list rather than
  erroring or passing as complete.
- It now **refuses outright** when `issecretvalue` or `C_RestrictedActions` is unavailable. A
  diagnostic that guesses about secrecy is worse than no diagnostic.
- Consecutive dumps can no longer overwrite each other. Layouts are fingerprinted by which
  nodes carry which rank: an identical layout updates in place, a different one is stored under
  its own key, and `/fc talents list` shows the collection. **No talent reset is required** —
  the review was right to flag that, and the design now assumes you dump whatever you are
  already in.

### Not yet addressed from this round
Workstream B (two-column layout), D (farming), F (planner), and within A: item-level
restrictions, quest prerequisites, complete-set optimisation and the independent BiS
cross-check. Tracked in `PROJECT_PLAN.md`. Two research agents are running on consumables and
on farming/talent builds; their findings land in `THEORYCRAFTING.md` and `DATA_SOURCES.md` when
they return.

## Round 5 — GPT review of increment 1, commit `aba3d98`, 2026-12-01

Three P0s. **All three accepted.** Two of them contradict claims I made in the previous
handoff, and the review was right on both counts.

### F018 — unknown eligibility fell through to "confirmed", and the NPC field was misapplied
- **Status:** **accepted**, fixed. Two distinct defects under one finding.

**(a) Unknown became confirmed.** `G.SourceReachable` returned `true` for
`faction == "unknown"`, so `G.Availability` carried straight on to the phase check and
answered `confirmed`. My handoff said "unknown is still not treated as usable-by-everyone".
**That claim was false**, and 30,355 of 39,450 rows carried unknown faction, so it was false at
scale. A character with no recorded faction also skipped the check entirely — fail-open.

Fixed with a real three-state: `G.SourceEligibility` returns `eligible` / `ineligible` /
`unknown`, and `G.Availability` gained an **`unverified`** state meaning "a route exists in
this phase, but we cannot confirm you may use it". Unverified never enters the default
recommendations; it has its own filter, which is the exploratory view the review asked for. A
character with no faction yields `unknown`, not `eligible`.

**(b) The NPC field was applied to kills.** This is the more serious half, and the review's
reasoning — a successful join proves coverage, not meaning — was exactly right. I checked the
dataset:

| Check | Result |
|---|---|
| Herod, Ebonroc, Ragnaros, Onyxia, Baron Rivendare, Battleguard Sartura, Arugal, Hogger | **every one has `friendly_to = NULL`** |
| Drop sources that *do* carry a side | Sentinel Amarassan, Tamra Stormpike, Captain Gerogg Hammertoe — Alliance-**friendly** NPCs |

So `friendly_to` records who an NPC is *friendly to*. That decides whether you can **trade**;
it says nothing about whether you can kill something and loot it. Worse, the meaning was
inverted: an Alliance-friendly NPC is a perfectly good Horde target, and I was marking its loot
as Horde-inaccessible. 917 Alliance and 189 Horde drop rows were wrongly restricted.

Now: `vendor` is faction-gated, because you cannot trade with someone hostile to you. `quest`
uses `quests.faction` and `quests.classes`, which are about eligibility by definition.
`drop`, `container`, `object` and `crafted` are **open** — a hostile creature does not check
your faction before dropping loot. That is a statement about the game, not a guess, which is
why it is `open` rather than `unknown`.

**Guard:** the build now fails if any drop, container or object row is faction-gated. Gates
after the fix: 34,228 open, 5,220 faction, 2 unknown; faction-gated rows split 2,648 Alliance /
2,325 Horde / 247 class-restricted-but-shared.

**Tests:** `test_eligibility.lua` rewritten — 30 assertions covering all three states, a
factionless character, class lists, that no kill is faction-gated, that vendors are, and that
one Alliance-gated item reads `faction` for Horde, `confirmed` for Alliance and `unverified`
for a character whose faction is unknown.

### F019 — talent recognition called "blocked" with no tool to unblock it
- **Status:** **accepted**, fixed. Fair hit.
- I wrote that D11 was "blocked on a live `C_Traits` dump" while `/fc export` printed only tree
  names, ids and total points spent — nothing node-level. Declaring a dependency on the user
  without building the thing that collects it is not a blocker, it is an unfinished task.
- `Modules/TalentDump.lua` and `/fc talents dump` now record, per node: node id, position,
  active rank, maximum ranks, ranks purchased, type, subtree id, the active entry, and every
  entry resolved to its definition id, **spell id** and name. Per tree: id, name, currency and
  points spent. Per config: id, type, and `Enum.TraitConfigType` itself so the value can be
  checked rather than assumed. Unspent nodes included — the mapping needs the whole tree.
- Read-only, refuses under any restriction, every value through the secret gate, stored in
  conventional SavedVariables. Instructions: [`docs/TALENT_DUMP.md`](docs/TALENT_DUMP.md).
- **Tests:** `test_talentdump.lua`, 24 assertions, against a shaped `C_Traits` stub — including
  that it refuses under restriction, that no secret reaches SavedVariables, and that a client
  without `C_Traits` produces nothing rather than a fabricated dump.

### Still open from this round
Raid-dependency and PvP-rank acquisition gates, item-level restrictions as distinct from
source-level ones, and the cross-check of level-60 recommendations against a second source.
Tracked in `PROJECT_PLAN.md`.

## Round 4 — screen recording review, 2026-12-01

Source: the user's 49-second capture, `2026-12-01 17-36-43.mkv`, first half ForeverCompanion
alpha.3 and second half Naowh Forever. Watched frame by frame.

**The model works.** The player model rendered, so the feature detection found a usable widget
type on the live client. That is one of `AUDIT_HANDOFF.md`'s open assumptions closed.

### F016 — Alliance sources recommended to a Horde character
- **Status:** **accepted**, fixed
- **What the recording shows:** the gear planner offering *The Lord of Blackrock (Stormwind
  City) Alliance* and an Alliance quest to Roku Nanaa, a Horde druid. Faction eligibility was
  not modelled at all: `Gear.Usable` checked level, class mask and proficiency, and nothing
  checked who could reach the source.
- **Fix, at the architecture rather than the item.** The dataset already carries the answer and
  the pipeline was ignoring it: `npcs.friendly_to` (A / H / AH) and `quests.faction` plus
  `quests.classes`. Every acquisition row now carries a `faction` and a `classOnly` derived
  from those tables — **100% of vendor rows and 86% of drop rows join to the NPC table**, so
  this is read from data, not guessed from a zone name. Result: 3,279 Alliance, 2,396 Horde,
  3,420 Both, 30,355 unknown.
- `Gear.Availability` now takes the character and returns `confirmed`, `future`, `faction`,
  `class` or `unknown`. A route the character cannot use is not a route. Unknown is still not
  treated as usable-by-everyone.
- The class comparison uses the **English** class name resolved from the numeric class id, not
  `char.class`, which is localised — the F012 trap in a new place.
- A "wrong faction/class" filter exposes the blocked items rather than hiding them silently.
- **Guard:** the build now fails if no row is Alliance-only and none is Horde-only, which is
  the exact shape of this bug — the same guard pattern as F011's phase classifier.
- **Tests:** `test_eligibility.lua`, 18 assertions, including that an Alliance-only item reads
  as `faction`-blocked for a Horde character and `confirmed` for an Alliance one.

### F017 — overlapping text and unreadable rows
- **Status:** **accepted**, fixed
- **What the recording shows:** in the planner, the score column and the detail line were both
  anchored to the right edge, so "Wertung 70.59 (+20.79)" ran straight through the source text
  underneath it. Rows carried an entire paragraph — stat deltas, provenance, availability and
  vendor name on one line. The German spec tab labels overflowed their buttons into the next
  tab. The UI-scale label rendered on top of its own +/- buttons ("UI-S[-]rung").
- **Fix:** `W.ItemRow` is now a fixed three-column layout — icon, name, meta, value — each
  column with its own width and `SetWordWrap(false)` so it clips instead of colliding. Long
  detail moved into the tooltip, which is what the brief asks for. Tab and filter labels no
  longer wrap. The scale control lays out right-to-left from the window edge, and the footer
  now anchors to the label rather than a guessed offset. The window grew from 940x600 to
  1120x680, and the German spec labels were shortened to fit.

### What the Naowh reference is doing better, and what was taken from it

Structure and information design only; no code, asset or string was copied.

| Pattern | Our state |
|---|---|
| Two columns: model and score left, actionable list right | **not yet** — still one scrolling column. The biggest remaining gap. |
| One-line rows: slot, icon, name, gain, source | **done** in this change |
| "Run next", grouped by zone with a count | partly — the Progression panel groups by source, but it is on another tab rather than the main view |
| "0/16 owned" with a segmented progress bar | **not yet** |
| Filter pills with counts | already had it |
| Item level on each slot button | already had it |
| Gains shown as a percentage | **deliberately not copied.** A percentage reads as a measured performance gain, and Forever gives addons no way to measure one. We show the weighted score delta and label it. |

## Round 1 — what was deferred

| Item | Where it goes |
|---|---|
| Stat caps and diminishing returns | blocked: no published Forever numbers |
| Whole-set optimisation and set bonuses | `phase/3-progression-planner`; needs item-set ingestion |
| Sensitivity tests for unstable rankings | `phase/3-progression-planner` |
| Level 36-54 and PvP profiles | declared gaps; blocked on sources |
| Reading the Blizzard policy text | `BLIZZARD_COMPLIANCE.md` §2; needs an authenticated session |

## Round 10 — internal RC1 review of `0058238`, 2026-12-01

The reviewer read the runtime Lua files listed in the TOC and found four real defects plus one
build-identity gap. All five are accepted. Three of them are the same mistake in different
places: a figure was being presented as if something had measured it when nothing had.

### RC1-P0-1 — the session tracker was wired to nothing
- **Checkpoint:** C8
- **Reviewer:** GPT, independent review
- **Date:** 2026-12-01
- **Claim:** `Farming.RecordLoot()` and `Farming.RecordCost()` are defined but have no callers
  and no event registrations, so the tracker measured elapsed time and a wallet delta only.
- **Reproduction:** `grep -rn "RecordLoot\|RecordCost" .` returned the two definitions and
  nothing else. No file but `Core/Init.lua` and `Modules/Scanner.lua` called `RegisterEvent`.
- **Evaluation:** correct, and worse than stated: because nothing ever wrote to `session.loot`,
  `F.InventoryValue` always returned 0, so the "still in bags" figure was structurally zero and
  the per-hour estimate silently equalled the wallet delta.
- **Status:** accepted
- **Action:** `Modules/Ledger.lua`. It registers every candidate event through `pcall`, because
  the event list for interface 16001 is not documented anywhere we can cite, and records which
  the client accepted, which it refused and which have fired. `/fc debug` and the farming panel
  both report that, so a tracker showing zeroes because nothing is wired can be told apart from
  one showing zeroes because nothing moved. Loot is captured by diffing bag contents rather than
  by parsing `CHAT_MSG_LOOT`, which would be locale-dependent. `RecordLoot` and `RecordCost` are
  deleted rather than wired: an accessor nobody calls is worse than no accessor.
  `tests/lua/test_farming.lua` now drives `Ledger.Handle` with real event sequences — loot,
  vendor sale, repair, mail, an unexplained outflow — instead of calling the recorders directly.

### RC1-P0-2 — expenses were subtracted from a figure that already contained them
- **Claim:** `F.Summary` computed realised gold as current money minus starting money, which
  already includes everything spent, and then subtracted recorded repairs and purchases again.
- **Reproduction:** `netPerHour = (realized - costs) / hours` where
  `realized = money - session.startMoney`. A 100g sale followed by an 8g repair gave
  `realized = 92g` and `net = 84g`.
- **Evaluation:** correct. The naming carried the error: calling a wallet delta "gross" invited
  exactly this mistake.
- **Status:** accepted
- **Action:** the accounting model is now explicit and every field is named for what it is:
  `startMoney`, `endMoney`, `netCash`, `lootCoin`, `vendorIn`, `vendorOut`, `taxiOut`,
  `attributableRevenue`, `recordedExpenses`, `nonFarmingIn/Out`, `unclassifiedIn/Out`,
  `inventoryValue`, `estimatedProfit`. Nothing is called revenue unless a window said where it
  came from, and no expense is subtracted from `netCash`. A test asserts the identity
  `netCash == endMoney - startMoney` and a second asserts that every classified bucket sums back
  to the wallet delta, so a lost or doubled figure fails the build. Repairs, vendor purchases,
  mail income, an unrelated outflow and a negative net each have their own test.
- **Accepted with one change:** the reviewer asked for a separate repair figure. **We do not
  report one.** Money spent at a vendor covers both a repair and a purchase, and no client event
  distinguishes them. The bucket is called "spent at a vendor" and the UI says why there is no
  repair line. This follows the reviewer's own instruction not to invent a classification.

### RC1-P1-1 — inventory valuation could double-count and priced almost nothing
- **Claim:** `min(bag count, session loot count)` does not prevent double-counting when the
  character already owned the same material, and the consumables table is the wrong price source
  for leather, herbs, ore and cloth.
- **Reproduction:** the reviewer's own example — hold 20, loot 10, sell 10, end at 20 — gave
  `min(20, 10) = 10` counted as unsold session loot although the sale was already in the wallet.
- **Evaluation:** both halves correct. The price half was the larger problem: every farm in the
  dataset produces leather, silk or ore, and not one of those has a row in the consumables
  table, so the entire output of the advisor valued at zero.
- **Status:** accepted
- **Action:** a bag baseline is taken when the session starts, and attribution is
  `min(looted during the session, held now − held at the start)`, which gives 0 for the
  reviewer's example. `Modules/Prices.lua` is now the single price lookup: a cited market price
  where a source published one, otherwise the vendor sell price read from the client itself,
  otherwise unpriced and counted as unpriced. The two kinds are never summed into one unlabelled
  figure — the panel shows "market · vendor floor" with the retrieval date, and says plainly
  that a vendor price is a floor, not a market price. `Scanner.ReadBags` is public so the ledger
  takes its own reading at summary and stop time rather than using a stale scan.
- **Note on what is still missing:** there is no citable market-price source for raw materials
  on Forever. No auction endpoint exists and the client exposes no auction data outside a live
  scan (`API_COMPATIBILITY.md`). The vendor floor is a real number read from the client, and it
  is labelled as a floor. We did not invent market prices to fill the gap.

### RC1-P1-2 — the READY state was unreachable
- **Claim:** `F.Readiness` always appended a gear-related unknown whether or not `minGear`
  existed, so no farm could ever read ready.
- **Reproduction:** the `else` branch at `Modules/Farming.lua:56` appended
  "no gear requirement is stated by any source" unconditionally, and `#unknowns > 0` then forced
  `UNKNOWN`.
- **Evaluation:** correct, and the cause was a category error on our side: a permanent unknown
  was being folded into a verdict about requirements.
- **Status:** accepted
- **Action:** readiness is now reported per dimension — level, profession, specialisation and
  combat readiness — each with its own three-state answer and its own reason. The overall verdict
  covers the requirements a source states; combat readiness is reported beside it and stays
  unknown, because no source states a gear floor and the addon cannot judge whether a character
  survives a pull. A level 60 skinner now reads "stated requirements met" with
  "Combat readiness: unknown" underneath, which is both true.
- **Two further changes the finding led to:**
  - A specialisation is a **recommendation, not a requirement.** No source states that another
    spec cannot run a method, so a mismatch is a note and never blocks. The reason string says
    so in those words.
  - Readiness is judged against the **active** specialisation from `Role.Infer`, not against the
    gear-planning profile selected in the Gear tab, as the reviewer asked.
  - An **optional** profession no longer blocks. The BRD farm's Enchanting requirement is marked
    `"optional": true` in `farming.json` because the source states it affects the income, not the
    access; `validate_farming` now fails the build if an optional profession carries no note
    saying why, so the distinction stays auditable.
  - Ranking puts evidence strength before figures: a price-checked range outranks a
    commercial-guide figure, never the reverse.

### RC1-P1-3 — "no upgrade found" was counted as "you own the best item"
- **Claim:** `UI/Character.lua` incremented the completed-slot count whenever no upgrade
  candidate existed, which conflates owning the target with having no data and with a blocked
  slot.
- **Reproduction:** `if not pick then owned = owned + 1 end`, where `pick` is nil for an empty
  dataset and for an off hand that `ResolveConflicts` blocked behind a two-hander.
- **Evaluation:** correct.
- **Status:** accepted
- **Action:** `Gear.SlotTargetState` returns one of six states — target equipped, target owned,
  target missing, blocked, unknown, not applicable — and `Gear.TargetProgress` counts them
  separately. The bar colours each segment by state and the denominator counts only the slots
  where a target is actually known; blocked and unknown slots are reported on their own line as
  "undetermined". Tests assert the states partition the slots exactly and that a blocked off hand
  and an empty slot are never progress.

### RC1-P2 — the build could not be identified
- **Claim:** the reviewed TOC still said `0.1.0-alpha.3-diag1`; every internal build needs a
  distinct identifier and the exact commit in `/fc debug` and `/fc export`.
- **Status:** accepted
- **Action:** the TOC is `0.2.0-rc2` and carries `X-Build-Commit` and `X-Build-Label`.
  `tools/package.sh <label>` stamps the real short commit into the copy it zips — appending
  `-dirty` when the working tree differs — and leaves the tree alone, so a working copy honestly
  reads `unknown`. `ns.BuildID()` renders `version+commit (label)` and both `/fc debug` and
  `/fc export` lead with it. `/fc debug` also reports which session events the client accepted,
  refused and fired, and which item-info shape the price lookup found.

### Round 10 — deferred, with where it goes

| Item | Where it goes |
|---|---|
| Progression planner integration | next increment; the reviewer's own first priority |
| Dungeon overview and dungeon priorities | `PROJECT_PLAN.md` v0.2.0 backlog D11 |
| Recipe materials and recipe sources | blocked: no source ingested; `validate_recipes` enforces the gap |
| Known-recipe scanning | `PROJECT_PLAN.md` F5 |
| Reputation advisor, shopping and material lists | `PROJECT_PLAN.md` D6, U5 |
| Independent ForeverDB BiS cross-validation | `PROJECT_PLAN.md` D10 |
| Complete-set optimisation and acquisition prerequisites | `PROJECT_PLAN.md` D7, D8; needs item-set ingestion |
| Separating a repair from a vendor purchase | blocked: no client event distinguishes them |
| Market prices for raw materials | blocked: no Forever auction endpoint, no scan data |

<!--
Template — copy for each finding:

### F001 — <one-line claim>
- **Checkpoint:** C<n>
- **Reviewer:** <who>
- **Date:** YYYY-MM-DD
- **Claim:** what the reviewer says is wrong.
- **Evidence given:** their citation, verbatim or linked.
- **Reproduction:** exactly what we ran, and what came back.
- **Evaluation:** our reading of it, including whether the evidence is Forever-specific.
- **Status:** open | accepted | accepted-with-changes | rejected | deferred
- **Action:** commit or branch that resolves it, and the test that now covers it.
-->
