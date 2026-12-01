# DATA_SCHEMA

Two schemas: the **dataset** the pipeline emits, and the **character profile** the addon scans.

## 1. Provenance envelope — on every dataset record

Required on every emitted row. A row without it is rejected by the validator.

| Field | Type | Meaning |
|---|---|---|
| `source` | string | source id, e.g. `gblaku-kb`, `foreverdb`, `everloot-observed`, `questie` |
| `source_url` | string | the exact URL the row came from |
| `retrieved` | date | ISO date of fetch |
| `client_build` | string | game build the source declared, e.g. `1.60.1.71139` |
| `phase` | string | content phase id, e.g. `pre-raid`, `raid-1` |
| `confidence` | enum | see below |
| `licence` | string | SPDX id or licence name governing the row |

### `confidence`
| Value | Means |
|---|---|
| `VERIFIED` | observed in the live Forever client, by us or by a source that states build + date |
| `HIGH_CONFIDENCE` | Forever client data (DB2 / datamine) from a source that names the build |
| `COMMUNITY_ESTIMATE` | player-reported aggregate (e.g. Everloot 3+ installs), or a guide's number |
| `UNVERIFIED` | single uncorroborated report |
| `CLASSIC_DERIVED` | value filled from Classic Era / vmangos because Forever hides it — **never presented as Forever truth** |
| `OUTDATED` | from an older build than the current one and known to have changed |
| `UNAVAILABLE` | known to exist, no data — rendered as `[?]`, never as 0 or blank |

Rules:
- A missing value is `UNAVAILABLE`. **Never fill a gap with a fabricated number.**
- `CLASSIC_DERIVED` rows are stored in separate files from Forever-sourced rows, and the UI marks
  them. 5,013 of 22,839 known items are in this state today.
- A row whose `phase` is later than the current phase is `obtainable = false`, and the gear engine
  excludes it from "available now" lists.
- When two sources disagree, both rows are kept and a discrepancy record is emitted (§4).

## 2. Emitted dataset files

Lua modules under `addon/ForeverCompanion/Data/`, generated — never hand-edited.

| File | Holds |
|---|---|
| `Items.lua` | `[itemID] = {name, ilvl, reqLevel, quality, slot, class, subclass, classMask, stats{}, armor, dps, speed, minDmg, maxDmg, unique, setID, prov}` |
| `ItemSources.lua` | `[itemID] = { {kind, npcID?, zone?, coords?, questID?, vendorID?, cost?, chance?, chanceN?, prov}, ... }` where `kind` ∈ `drop|quest|vendor|craft|chest|rep|pvp` |
| `Instances.lua` | dungeons/raids: `{id, name, minLevel, recLevel, entrance{zone,x,y}, bosses[], lockout, phase, prov}` |
| `Recipes.lua` | `[spellID] = {profession, skill, itemID, reagents{}, source, prov}` |
| `Consumables.lua` | `[itemID] = {kind, effect, stat, amount, duration, stacksWith[], reqProfession?, prov}` |
| `TalentTrees.lua` | `[classID] = {trees{}, nodes{}, prov}` — populated only from a verified `C_Traits` dump |
| `Builds.lua` | curated builds per class/role, each with `source_url` and `retrieved` |
| `StatWeights.lua` | per class/role weight sets, each with `source_url`, `retrieved`, `confidence` |
| `Phases.lua` | phase table: `{id, name, opens, content[]}` |
| `Manifest.lua` | build, generation timestamp, per-file row counts and SHA-256, licences, credits |

`Manifest.lua` is what the UI's provenance panel reads, and what the companion app compares to
decide an update is available.

## 3. Character profile (SavedVariables)

```
ForeverCompanionDB = {
  version   = <int>,              -- migration number
  settings  = { ... },            -- account-wide user settings
  chars     = {
    ["Player-<id>-<hex>"] = {     -- keyed by UnitGUID, never by name
      name, surname, class, classID, race, faction, level,
      scanned     = <unix>,       -- when this profile was last scanned
      build       = "1.60.1.…",   -- client build at scan time
      equipped    = { [slotID] = itemID },
      bags        = { [itemID] = count },
      bank        = { [itemID] = count, _staleAt = <unix> },
      traits      = { configID, treeID, nodes = { [nodeID] = rank } },
      legacy      = { nodes = { [nodeID] = rank }, factionRank },
      professions = { [skillLineID] = {name, rank, max, recipes = { [spellID] = true }} },
      gold        = <copper>,
      reputations = { [factionID] = {standing, value} },
      quests      = { completed = { [questID] = true }, active = { [questID] = true } },
      roleProfiles= { ["feral"] = {weights, equipped = {…}}, … },
      _partial    = { bank = true },  -- what could not be read this scan
    },
  },
}
```

Rules:
- Nothing secret is ever written. Every value passes `issecretvalue` before storage.
- `_partial` records what was unavailable; the UI shows "bank not scanned" rather than "0 items".
- A field read in combat is not written at all — the scanner refuses to run under restriction.
- `version` + numbered migrations; defaults merged without overwriting user values.

## 4. Discrepancy record

Emitted to `docs/data-quality/<date>-discrepancies.json` by the pipeline, not shipped in the addon.

```json
{ "key": "item:19019:dps", "values": [
    {"value": 56.1, "source": "foreverdb", "client_build": "1.60.1.71139", "confidence": "HIGH_CONFIDENCE"},
    {"value": 54.8, "source": "gblaku-kb", "client_build": "1.60.1.71139", "confidence": "CLASSIC_DERIVED"}],
  "resolution": "prefer foreverdb", "note": "kb row is Classic-filled" }
```
