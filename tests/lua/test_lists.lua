local ns, T = ...
local Lists = ns.Lists

ns.db.lists = {}
local P = "druid-restoration-60"

T.eq(#Lists.Names(P), 0, "a profile starts with no lists")
T.nilish(Lists.Get(P, "nothing"), "an absent list reads as nil")

local list, why = Lists.Save(P, "  ", {})
T.nilish(list, "a list cannot be saved without a name")
T.ok(why:find("name"), "and says so")

T.ok(Lists.Save(P, "Pre-raid", { [5] = 123, [7] = 456 }) ~= nil, "a named list saves")
T.eq(#Lists.Names(P), 1, "and appears in the names")
T.eq(Lists.Get(P, "Pre-raid").picks[5], 123, "with its picks")
T.eq(Lists.Get(P, " Pre-raid "), Lists.Get(P, "Pre-raid"), "names are trimmed, not duplicated")

Lists.SetPick(P, "Pre-raid", 5, 999)
T.eq(Lists.Get(P, "Pre-raid").picks[5], 999, "a pick can be replaced")
Lists.ClearPick(P, "Pre-raid", 7)
T.nilish(Lists.Get(P, "Pre-raid").picks[7], "and cleared")

Lists.SetPick(P, "Fresh", 1, 42)
T.ok(Lists.Get(P, "Fresh") ~= nil, "setting a pick creates the list if needed")
T.eq(#Lists.Names(P), 2, "two lists now")

-- Lists are per profile, so a Balance plan cannot leak into Restoration.
Lists.Save("druid-balance-60", "Pre-raid", { [5] = 7 })
T.eq(Lists.Get("druid-balance-60", "Pre-raid").picks[5], 7, "the other profile has its own")
T.eq(Lists.Get(P, "Pre-raid").picks[5], 999, "and the first is untouched")

-- Progress counts what the character actually has.
local char = { equipped = { [1] = 42 }, bags = { [999] = 1 } }
local have, total, missing = Lists.Progress(Lists.Get(P, "Pre-raid"), char)
T.eq(total, 1, "the list has one pick left")
T.eq(have, 1, "and the character carries it")
T.eq(#missing, 0, "so nothing is missing")

local have2, total2, missing2 = Lists.Progress(Lists.Get(P, "Fresh"), char)
T.eq(total2, 1, "the second list has one pick")
T.eq(have2, 1, "which is equipped")
T.eq(#missing2, 0, "so nothing is missing there either")

local empty = Lists.Save(P, "Empty", { [3] = 55555 })
local have3, total3, missing3 = Lists.Progress(empty, char)
T.eq(have3, 0, "an unowned pick does not count as had")
T.eq(total3, 1, "but still counts toward the total")
T.eq(missing3[1].itemID, 55555, "and is reported as missing")

T.eq(Lists.Delete(P, "Empty"), true, "a list can be deleted")
T.eq(Lists.Delete(P, "Empty"), false, "deleting it twice reports false")

-- FromReport seeds a list from the engine's own picks.
local druid = { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
                equipped = {}, bags = {}, bank = {} }
local rows = ns.Gear.Report(druid, P, { limit = 3 })
local picks = Lists.FromReport(rows)
local count = 0
for _ in pairs(picks) do count = count + 1 end
T.ok(count > 0, "a list can be seeded from the engine's report")
