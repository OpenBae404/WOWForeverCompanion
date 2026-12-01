# Talent dump — how to produce one

The addon infers your role from where your talent points went. Today it does that from tree
names, which is fragile: names are localised and a tree's identity is really its node ids. To
map nodes to roles properly — and to tell bear from cat without asking you — I need one dump
from a live client.

`/fc talents dump` produces it. **It reads only.** No talent is changed, no configuration is
committed, nothing is learned or unlearned. It refuses to run while any combat restriction is
active, and every value passes the secret-value gate before it is stored.

## Steps

1. Log in on the character whose talents you want recorded. **Out of combat.**
2. Type the command with a label naming the spec you are currently in:

   ```
   /fc talents dump feral-cat
   ```

   It prints a summary, for example:
   `dumped 'feral-cat': config 7 (type 4), 3 tree(s), 112 node(s), 51 point(s)`
   `1 layout(s) stored. Nothing was overwritten.`

3. Type `/reload`. SavedVariables are only written on reload or logout.
4. Open:

   ```
   D:\World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\ForeverCompanion.lua
   ```

5. Copy the whole `ForeverCompanionDB["talentDumps"]` table and send it.

## Dumps never overwrite each other

Layouts accumulate under their labels. The addon fingerprints which nodes carry which rank, so:

- re-running the dump on the **same** layout updates that entry in place, no duplicate;
- a **different** layout under the same label is stored under its own key, never on top of the
  first;
- `/fc talents list` shows everything collected so far.

So you can dump whenever you happen to be in a spec, across days, without losing anything.

**Do not buy a talent reset for this.** Dump whichever layout you are already using. If you
respec for your own reasons, dump again afterwards and both are kept — that second layout is
exactly what makes bear-versus-cat learnable, but it is not worth gold to produce on demand.

## If part of the tree cannot be read

The summary will say so:
`3 part(s) of the tree could not be read`

That is recorded inside the dump as an `incomplete` list rather than passing silently as a
complete dump. Send it anyway — knowing what the client refused is itself useful.

## What it records

Per configuration: the active config id, its type (expected to be
`Enum.TraitConfigType.CamelotCombat`, value 4 on Forever), and the enum itself so the value
can be checked rather than assumed.

Per tree: the tree id, its name, and its currency info including points spent.

Per node: node id, position, active rank, maximum ranks, ranks purchased, node type, subtree
id, the active entry, and every entry with its definition id, **spell id** and spell name.
The spell id is the stable identifier — names are localised and positions move between builds.

Unspent nodes are recorded too. The mapping needs the whole tree, not only your choices.

## What it does not record

Nothing about other players, nothing from the combat log, no secret value, and nothing outside
the talent system. The dump lands in your own SavedVariables file and leaves your machine only
if you choose to send it.

## What it unblocks

`PROJECT_PLAN.md` D11 (automatic talent recognition by verified node id) and F4 (talent builds
per role). With the dump, `Role.FERAL_TANK_NODES` and `FERAL_DPS_NODES` can be filled with real
ids and the addon stops needing `/fc role feral-dps` to tell cat from bear.
