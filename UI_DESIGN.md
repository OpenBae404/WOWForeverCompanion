# UI_DESIGN

The interface's design system and module inventory. Written so every panel looks like it
belongs to the same addon, and so an unfinished module is honest about being unfinished.

## Layers

```
UI/Theme.lua      colours, fonts, quality colours, backdrops, item icons
UI/Widgets.lua    reusable widgets: Panel, TabStrip, SearchBox, FilterBar, Scroller,
                  ItemRow, SlotButton, ProgressBar, Field, Section, Button, Text
UI/Shell.lua      the window: left navigation, header, specialisation selector, footer
UI/Character.lua  character model + equipment slots + current-versus-recommended
UI/Planner.lua    the gear planner table, filters, saved lists
UI/Panels.lua     dashboard, progression, professions, settings
```

**Presentation never computes.** A panel asks `ns.Gear`, `ns.Role`, `ns.Filters` or `ns.Lists`
and renders the answer. The filter predicates and the saved-list handling live in
`Modules/Filters.lua` and `Modules/Lists.lua` precisely so they can be unit-tested without a
frame; between them they carry 60 of the suite's assertions.

## Visual language

| Token | Use |
|---|---|
| `bg` | the window itself |
| `panel` / `panelAlt` | content area, and inactive buttons |
| `row` / `rowHover` | list rows |
| `border` / `borderBright` | one-pixel edges; the window gets the bright one |
| `gold` / `goldDim` | headings, active tabs, progress fill |
| `text` / `textDim` | body and secondary text |
| `good` / `warn` / `bad` | confirmed, caution, blocked |
| `selected` | the active navigation or filter button |

Item names and slot borders use **Blizzard's own quality colours**, read through
`C_Item.GetItemQualityColor`. The old `GetItemQualityColor` global is **not present on Forever**
— verified against the captured API surface — so the `C_Item` namespace is the only correct
route. Same for `C_Item.GetItemIconByID` and `C_Item.GetItemInfoInstant`.

UI scale is adjustable from 0.70 to 1.40 and persists per account.

## The 3D model, and why it is feature-detected

Widget types such as `PlayerModel` and `DressUpModel` are **strings passed to `CreateFrame`**,
not globals, so their absence from an API dump proves nothing and their presence cannot be
confirmed offline. `UI/Character.lua` therefore tries `DressUpModel`, then `PlayerModel`, each
inside `pcall`, and checks that `SetUnit("player")` actually succeeds. If neither works it draws
the equipment grid and says why in the panel. Rotation is drag, zoom is the mouse wheel, both
through `pcall` so a missing method degrades instead of erroring.

The model is **read-only**. `C_EquipmentSet` exists on this client and is deliberately not used:
it can change what the player is wearing, and this addon does not act on the game.

## Module inventory

| Module | State | What it needs |
|---|---|---|
| Dashboard | **built** | — |
| Character & Gear | **built** | model is feature-detected; enchant indicators need enchant data |
| Gear Planner | **built** | 13 filters, search, saved lists per profile |
| Progression | **built, shallow** | counts and grouping by source; quest chains and attunements need the instance dataset |
| Professions | **partial** | shows the character's real skill levels; recipe advice needs the profession dataset |
| Settings | **built** | — |
| Dungeons & Raids | stub | a dungeon and raid database — no Encounter Journal exists on Forever |
| Gold Farming | stub | farm definitions with routes, income and costs |
| Recipe Database | stub | the profession and recipe dataset |
| Talents & Builds | stub | verified `C_Traits` tree and node data from a live client |
| Consumables & Buffs | stub | a consumable dataset with Forever-specific stacking rules |
| Enchants | stub | enchant data per slot |
| Reputation | stub | faction reward tables |
| Shopping List | stub | market prices; Blizzard publishes no Forever auction API |

A stub renders its name, "Not built yet", **the specific data it is waiting for**, and why it is
listed at all. An empty table would read as a bug, and inventing content would be worse.

## Specialisation selector

Four clickable tabs — Balance, Feral DPS, Feral Tank, Restoration. Selecting one sets which stat
profile the engine scores with and nothing else. **It never changes talents or equipment**, and
the tooltip says so. The engine still refuses to score outside the level range each profile's
source covers, so a tab can legitimately answer "no sourced profile covers level 45".

## Rules for a new panel

1. Register a drawer on `ns.UI.drawers[<key>]` and add the module to `UI.MODULES`.
2. Build from `ns.Widgets`. Do not hand-roll a row, a button or a tooltip.
3. Take every string from `ns.L`. A missing key renders `[KEY]`, which is visible on purpose.
4. Never compute a recommendation in a panel.
5. State the provenance and the availability of anything presented as a recommendation.
6. If the data is not there, use `UI.DrawNotBuilt` and name what is missing.

## Known gaps in the UI itself

- No side-by-side stat sheet for current versus recommended; the planner shows a stat delta
  string instead.
- Saved lists can be created and read but not renamed from the UI, and the planner saves under
  one default name.
- Missing-enchant indicators are absent because enchant data is not ingested.
- Collapsible sections exist as a widget but no panel uses them yet.
- German is complete for navigation, specs, filters, progression and settings; the longer
  explanatory strings fall back to English.
- No waypoint integration: `TomTom` was absent from the captured API surface and no Forever
  build of it has been confirmed.
