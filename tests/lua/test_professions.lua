local ns, T = ...
local P = ns.Professions

-- Workstream C: a crafting advisor over the recipes the pipeline actually ingested.

T.ok(ns.Util.Count(ns.Data.Recipes) > 1000, "recipes were ingested")

local lw = P.ByProfession("Leatherworking")
T.ok(#lw > 300, "Leatherworking has a large recipe set")
T.ok(#P.ByProfession("Cooking") > 50, "so does Cooking")
T.ok(#P.ByProfession("First Aid") > 10, "and First Aid")
T.eq(#P.ByProfession("Arcane"), 0,
    "class spells recorded as 'crafted' by the source are not professions")

-- Every recipe names a profession and makes something.
local bad = 0
for _, recipe in pairs(ns.Data.Recipes) do
    if not recipe.profession or #(recipe.makes or {}) == 0 then bad = bad + 1 end
end
T.eq(bad, 0, "every recipe names a profession and makes at least one item")

-- The gaps must stay explicitly empty, never filled with a plausible guess.
local invented = 0
for _, recipe in pairs(ns.Data.Recipes) do
    if recipe.reagents or recipe.skillRequired or recipe.taughtBy then invented = invented + 1 end
end
T.eq(invented, 0, "reagents, skill and teacher are absent rather than invented")
local total, withDetail = P.Coverage()
T.ok(total > 1000, "coverage counts every recipe")
T.eq(withDetail, 0, "and reports honestly that none has reagent detail yet")

-- The character's own professions ------------------------------------------------------------
local char = {
    classID = 11, class = "Druidin", classFile = "DRUID", level = 60, faction = "Horde",
    equipped = {}, bags = {}, bank = {},
    professions = {
        [165] = { name = "Leatherworking", rank = 273, max = 300 },
        [393] = { name = "Skinning", rank = 300, max = 300 },
        [185] = { name = "Cooking", rank = 80, max = 150 },
    },
}

local known = P.Known(char)
T.eq(#known, 3, "the character's three professions are listed")
T.eq(known[1].name, "Cooking", "sorted by name")
T.eq(known[2].rank, 273, "with the scanned rank")

-- Knowing a recipe is three-state: the scanner cannot list recipes unless the window was open.
T.nilish(P.Knows(char, 12345), "an unscanned recipe set reads as unknown, not as 'not known'")
char.knownRecipes = { [12345] = true }
T.eq(P.Knows(char, 12345), true, "a scanned known recipe reads true")
T.eq(P.Knows(char, 99999), false, "and an absent one reads false once the set exists")
char.knownRecipes = nil

-- Craftable upgrades ---------------------------------------------------------------------
local upgrades, why = P.Upgrades(char, "druid-feral-dps-60", { limit = 10 })
T.ok(type(upgrades) == "table", "upgrades returns a list")
T.ok(#upgrades <= 10, "honouring the limit")

local ordered, onlyMine, usable = true, true, true
for i, entry in ipairs(upgrades) do
    if i > 1 and upgrades[i - 1].gain < entry.gain then ordered = false end
    if entry.profession ~= "Leatherworking" and entry.profession ~= "Cooking"
        and entry.profession ~= "Skinning" then onlyMine = false end
    if not ns.Gear.Usable(entry.item, char, entry.slotID) then usable = false end
    if entry.gain <= 0 then ordered = false end
end
T.ok(ordered, "craftable upgrades are ordered by gain and every gain is positive")
T.ok(onlyMine, "only professions the character actually has are offered")
T.ok(usable, "and every craftable item is one the character could equip")

-- A character with no professions scanned gets an honest refusal, not an empty list.
local bare = { classID = 11, class = "Druidin", level = 60, faction = "Horde",
               equipped = {}, bags = {}, bank = {}, professions = {} }
local none, reason = P.Upgrades(bare, "druid-feral-dps-60")
T.eq(#none, 0, "no professions means no craftable upgrades")
T.ok(reason:find("no professions"), "and the reason says why")
