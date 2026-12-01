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
2. Type:

   ```
   /fc talents dump
   ```

   It prints a summary, for example:
   `talent dump: config 7 (type 4), 3 tree(s), 112 node(s), 51 point(s)`

3. Type `/reload`. SavedVariables are only written on reload or logout.
4. Open:

   ```
   D:\World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\ForeverCompanion.lua
   ```

5. Copy the whole `ForeverCompanionDB["talentDump"]` table and send it.

If the file is large, the `talentDump` table alone is enough — it starts at
`["talentDump"] = {` and ends at the matching `},`.

## Worth repeating for each spec

If you can, do it once per talent layout you actually play — Feral cat, Feral bear,
Restoration. Two dumps of the *same* tree with *different* points spent are what make the
bear-versus-cat distinction learnable; one dump only gives the tree's shape.

Name which spec each dump is, since the addon cannot tell.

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
