# THIRD_PARTY_NOTICES

ForeverCompanion's own code is GPL-3.0 (see `LICENSE`). It vendors no third-party code.
Its generated data derives from the sources below. Assessed 2026-12-01.

## Data sources

### gBlaku/wow-forever-kb — https://github.com/gBlaku/wow-forever-kb
Static item, quest, loot and proficiency data for WoW: Forever, rebuilt daily.
**The repository publishes no licence.** Used here for development with attribution. Its declared
upstreams are:
- WoW Forever client tables (DB2) via **wago.tools** — Blizzard's data, Blizzard's terms
- **Questie** Forever database — https://github.com/Questie/QuestieDB — GPL-3.0
- **vmangos** Classic world database — https://github.com/vmangos/core — GPL-2.0 — the origin of
  every row ForeverCompanion marks `CLASSIC_DERIVED`

**Open action before any public release:** obtain an explicit licence from the author, or replace
these rows with ForeverDB and Everloot data.

### ForeverDB — https://foreverdb.net
Items, spells, quests, vendors, dungeons, classes, item sets, professions, recipes, gathering,
build changes, articles and Blizzard posts, datamined from the Forever client each build.
Read-only JSON API, API key required.
**Attribution is required on the free tier:** a visible link to `https://foreverdb.net` wherever
the data is shown. ForeverCompanion carries it in the UI footer and in the provenance panel.
API keys are never shipped in the addon or written to SavedVariables.

### Everloot — https://everloot.app · https://github.com/Everloot/everloot
Player-observed drop rates, vendor offers, quests, NPCs and auction prices; a figure is published
only once three independent installs agree.
- Code: **AGPL-3.0** — not used. No Everloot code is copied into this project.
- Open data `observed/`: **CC BY-SA 4.0** — used with attribution; ForeverCompanion data modules
  that incorporate it are distributed under CC BY-SA 4.0.
- `game-files/`: Blizzard's data under Blizzard's terms.

### Questie — https://github.com/Questie/QuestieDB — GPL-3.0
Quest, quest-giver and chain data.

### AllTheThings / forever-quest-markers — https://github.com/TylerAkins/forever-quest-markers — GPL-3.0
Quest and attunement structure.

## Platform knowledge (documentation, no code reused)

- **ericosg/wow-forever-addons** — MIT — https://github.com/ericosg/wow-forever-addons
  Its `kb/` is the primary reference behind `API_COMPATIBILITY.md`.
- **Thunderz96/forever-addon-kit** — MIT — https://github.com/Thunderz96/forever-addon-kit
  `data/forever_api.json`, the captured Forever API surface.
- **Gethe/wow-ui-source** — https://github.com/Gethe/wow-ui-source
  Blizzard UI source mirror, read for Forever-specific `Camelot/` code.

## Trademarks

World of Warcraft and Blizzard Entertainment are trademarks of Blizzard Entertainment, Inc.
ForeverCompanion is an unofficial fan project, not affiliated with or endorsed by Blizzard.
