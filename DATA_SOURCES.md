# DATA_SOURCES

Every source ForeverCompanion may read, what it gives, what it costs, and what its licence
obliges us to do. Assessed 2026-12-01.

Priority order, per brief §3:
1. Blizzard official + live in-game observation
2. Forever-specific datamined data
3. Independently verified community data
4. Reputable theorycrafting / class guides
5. Community estimate / anecdote

## Tier 2 — Forever-specific datamined data

### gBlaku/wow-forever-kb  *(primary source for the MVP)*
- Base: `https://gblaku.github.io/wow-forever-kb/`
- Files: `api/meta.json`, `api/items.json|csv`, `api/item_sources.json|csv`,
  `api/quests.json|csv`, `api/proficiency.json`, `wow_forever.db` (SQLite, ~22 MB)
- **No API key, no server, CORS enabled, rebuilt daily.**
- At 2026-11-30: build `1.60.1.71139`, items 22,839, quests 4,244, item_sources 62,457,
  items_from_classic_data 5,013, items_still_hidden 7,500.
- Upstream sources it declares: client DB2 tables via wago.tools; Questie Forever DB (GPLv3);
  vmangos Classic world DB (GPLv2) for loot and Classic-filled items.
- **Licence: the repository publishes none.** Treat as: usable for development, attribute, do not
  relicense, and keep its vmangos/Questie-derived rows flagged `CLASSIC_DERIVED`. Before any
  public release of ForeverCompanion, ask the author for an explicit licence. **Open action.**

### ForeverDB  *(primary source for guides, spells, talents, professions, consumables)*
- API: `https://foreverdb.net/api/v1/...`, read-only, `X-API-Key` header
- Endpoints: `meta`, `items`, `items/{id}`, `spells`, `spells/{id}`, `quests`, `quests/{id}`,
  vendors, dungeons, classes, item sets, professions/recipes, gathering, battlegrounds, player-seen
  changes, articles, Blizzard posts
- Free tier 5,000 req/day & 30/min per account; paid $5.99/month for 10,000/day & 60/min
- Requires a Battle.net login and an approved key. **The user must create this — it is their
  account.** Blocked until then.
- Cloudflare rejects default library User-Agents (403, error 1010) — always send a named UA.
- **Obligations:** on the free tier, a visible credit link to `https://foreverdb.net` wherever the
  data is shown. ForeverCompanion's UI carries it in the footer and in the data-provenance panel.
- **Never ship the key in the addon or SavedVariables.** The pipeline fetches; releases bundle the
  result.
- `liveClient` and `dataFromBuild` fields tell us what the live client changed vs the last beta
  build — this is our patch-change detector.

## Tier 3 — Independently verified community data

### Everloot
- Site `https://everloot.app`, repo `github.com/Everloot/everloot`
- Open data export at `/database/download`: NDJSON, `observed/` holds only facts **3+ installs
  agree on**, each row carrying its install count and date; `game-files/` separate.
- MCP server `https://everloot.app/mcp/public` (streamable-http) — used for **research only**, not
  a runtime dependency.
- Market prices come from player-run auction scans (Blizzard has no Forever auction API).
- **Licences: code AGPL-3.0, data CC BY-SA 4.0 for `observed/`, Blizzard's terms for
  `game-files/`.**
  - We do **not** vendor Everloot Lua or TypeScript. AGPL would propagate.
  - We **may** use `observed/` with attribution + share-alike. Our generated data modules that
    include it carry CC BY-SA 4.0.
- Its three-install rule makes it the best available source for **drop rates** and **vendor
  prices**, which is exactly where the brief says not to invent numbers.

### Questie Forever DB (GPLv3) · AllTheThings Forever data via forever-quest-markers (GPL-3.0)
Quest chains, quest givers, attunement prerequisites. GPL-compatible with our licence.

## Tier 4 — Theorycrafting / guides
ForeverDB class guides, rotations, tier lists, talent calculators, gear planner, DPS simulator —
the only Forever-specific theorycrafting corpus found. Stat weights must be quoted from here with
a URL and a date, never derived by us. See `THEORYCRAFTING.md`.

## Platform knowledge (not game data)
- `ericosg/wow-forever-addons` (MIT) — `kb/` platform knowledge base, luacheck globals generated
  from the real client, probe harness. Best single reference for API truth.
- `Thunderz96/forever-addon-kit` (MIT) — `data/forever_api.json`: 6,045 globals, 11,417 frames,
  269 namespaces at build 69893. Use to check an API exists before calling it.
- `Gethe/wow-ui-source` — Blizzard UI source mirror; Forever-specific code sits in `Camelot/`
  subfolders.

## foreverbase.org — cited, deliberately not crawled

`foreverbase.org` is cited once, for the single statement that buff food stacks with elixirs
and flasks. **Its `robots.txt` disallows `ClaudeBot` and `anthropic-ai` with `Disallow: /`.**
The research agent respected that and did not fetch the site; the one quoted line came from a
page reached before the restriction was known, and it is labelled `COMMUNITY_ESTIMATE` with
"build not stated".

Its world-buff page is the most promising unread source for buff timers and acquisition.
**It stays unread** unless the operator decides otherwise. Do not put this host in a scheduled
pipeline without that decision.

## everloot.app item database — blocked

`/database/items/*` returns HTTP 403 to a plain client and a bot challenge to a fetcher.
Readable only with an explicit browser session, which has not been granted.

## Rejected / unusable
| Source | Why |
|---|---|
| `smoergi/OneForAll_Forever` | 404 — does not exist |
| `metaforge.app/wow-forever` | 403 to a plain HTTP client |
| `wowforever.gameslantern.com` | 403 to a plain HTTP client |
| Blizzard Game Data API, auctions | no Forever auction endpoint exists |

## Reachable, not yet assessed
`eternadex.com`, `db.wowforevertome.com`, `azeroth-db.github.io`, `60.tools`,
`forever-tool.com`, `foreverbase.org`. All returned 200. Assess in Phase 2 before adding.

## Rate-limit and etiquette rules the pipeline enforces
- Named `User-Agent`: `ForeverCompanion-pipeline/<version> (+repo URL)`
- One request at a time per host; respect `Retry-After` on 429
- On-disk cache keyed by URL + ETag in `pipeline/.cache/` (gitignored); re-fetch only when stale
- Never send the user's character name, email, or any personal detail to any source
- Secrets live in the environment (`FOREVERDB_API_KEY`), never in the repo or the addon
