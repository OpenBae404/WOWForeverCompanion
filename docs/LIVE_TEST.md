# Live test — ForeverCompanion 0.1.0-alpha.1

Install, then work down the checklist. It takes about ten minutes. **Nothing in this addon has
ever run in the game**, so expect to find problems — that is the point of this pass.

If anything looks wrong, run `/fc export` and send the output. Disable the addon if anything
looks unsafe.

---

## 1. Install

1. Download `ForeverCompanion-0.1.0-alpha.1.zip` from the release page.
2. Close World of Warcraft completely. The client only looks for new addon folders at launch.
3. Extract the ZIP into your Forever client's AddOns folder, so that the path looks like:

   ```
   World of Warcraft\_forever_\Interface\AddOns\ForeverCompanion\ForeverCompanion.toc
   ```

   Windows default: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
   The folder **must** be named `ForeverCompanion`, with that capitalisation.
4. Start the game. At the character-select screen, open **AddOns** and confirm
   `ForeverCompanion` is listed and ticked. If "Load out of date AddOns" is needed, the
   interface number is wrong — report that.
5. Log in to the Druid.

## 2. Checklist

Tick each line. Write down what actually happened where it differs.

| # | Do this | Expect |
|---|---|---|
| 1 | Log in | No Lua error. No red text. |
| 2 | `/fc` | A window opens, titled `ForeverCompanion 0.1.0`, with **Dashboard** and **Gear** buttons. |
| 3 | `/fc scan` | Chat says `scanned`. |
| 4 | Read the Dashboard | Name, surname, faction, race, class, level, gold and professions all match your character sheet. |
| 5 | Check the role line | It names your dominant talent tree and the points in it, e.g. `31 of 41 points in Restoration`. |
| 6 | Check the top-upgrades list | Item names are real, and nothing is for another class or armour type. **A Druid must never be offered plate, mail, a shield, a sword, an axe or a bow.** |
| 7 | Hover an item row | The game's own item tooltip appears. |
| 8 | Open the **Gear** tab | A row per slot, your equipped item and its score, then upgrades. |
| 9 | Put a spare usable item in your bags, `/fc scan` again | If it beats what you wear, it appears as green **Equip now (already owned)**. |
| 10 | `/reload` | The window reopens with `/fc` and the Dashboard still shows the scan. **This is the SavedVariables check.** |
| 11 | Log out fully, restart the client, log back in, `/fc` | The scan is still there. If it is not, SavedVariables are not persisting — report it, it changes the design. |
| 12 | Enter combat with the window open | No Lua error, no blocked-action popup. |
| 13 | While in combat, `/fc scan` | Chat says it refused and queued. After combat ends it scans by itself. |
| 14 | `/fc role` | Lists your role and the roles you can set. |
| 15 | **If you are Feral:** `/fc role feral-dps` then `/fc role feral-tank` | Each switches the recommendations. The client cannot tell cat from bear, so this is a manual choice. |
| 16 | `/fc classic off` then `/fc classic on` | Recommendations shrink and grow. Orange rows are items whose stats come from Classic data, not from the Forever client. |
| 17 | `/fc export` | Prints a diagnostic block. Copy it. |
| 18 | `/fc debug` | Prints version, data build, restriction state and row counts. |

## 3. What is expected to be missing

Not bugs — unfinished or deliberately withheld:

- **At levels 36 to 54 there are no recommendations at all.** No source publishes stat
  priorities for that range, and the addon refuses to extrapolate. It will say so.
- **Below level 55 there is no Feral cat profile.** Same reason. Bear works from level 20.
- **Levels 20 to 35** use a stat *ordering*, which is weaker evidence than the level 60
  weights. The UI says which is in use.
- No enchants, no consumables, no professions advice, no gold farming, no talent advice, no
  progression plan. Phases 3 and 4.
- Bank contents are not scanned.
- Scores are **weighted scores, not DPS or HPS.** Forever gives addons no combat log, so no
  addon can measure performance.

## 4. Information to collect for a report

Paste the whole `/fc export` block. It contains: addon version, client build and interface
number, whether the client was detected as Forever, the data build and phase, the restriction
gate's state, the inferred role and chosen profile, your character's name, level, class and
GUID, counts of equipped and bagged items, your talent trees and points, anything the scanner
could not read, and the addon's memory use.

A copy is kept in
`_forever_\WTF\Account\<ACCOUNT>\SavedVariables\ForeverCompanion.lua` under
`ForeverCompanionDB.diagnostics` after a `/reload`, so you can copy it out of the file.

For a Lua error, the full error text matters, including the file and line.

## 5. Performance

Not yet measured anywhere. `/fc export` reports the addon's memory. The data is about 4.5 MB of
Lua tables, which load at startup. If login feels slower or memory looks high, say so — making
the item tables load on demand is the planned fix.

## 6. Safety

`BLIZZARD_COMPLIANCE.md` records the audit. In short: conventional addon files only, documented
APIs only, no automation of any gameplay action, and the addon refuses to read character state
whenever it cannot confirm the restriction state. **No Blizzard approval exists and no addon can
make a ban impossible.** If anything about the addon's behaviour looks unsafe, disable it and
report it.
