local ns, T, stub = ...

-- F021: Talents must never read live without the restriction gate -------------------------
stub.restricted = true
local allowed, why = ns.Talents.CanReadLive()
T.eq(allowed, false, "a live talent read is refused under restriction")
T.ok(why:find("restriction is active"), "and says which")
local spent, _, _, reason = ns.Talents.Spent(11, 7675390)
T.nilish(spent, "Spent refuses rather than reading")
T.ok(reason:find("restriction"), "with the restriction as the reason")
T.eq(ns.Util.Count(ns.Talents.NodeRanks(11, 7675390)), 0, "NodeRanks returns nothing")
stub.restricted = false

local realIsSecret = issecretvalue
issecretvalue = nil
T.eq(ns.Talents.CanReadLive(), false, "and refuses when secrecy cannot be determined")
issecretvalue = realIsSecret

-- A malformed API return must not crash or be trusted.
local realNodes = C_Traits.GetTreeNodes
C_Traits.GetTreeNodes = function() return "not a table" end
local none, _, _, badWhy = ns.Talents.Spent(11, 7675390)
T.nilish(none, "a non-table node list is refused")
T.ok(badWhy:find("could not be read"), "and reported")
C_Traits.GetTreeNodes = realNodes

local realInfo = C_Traits.GetNodeInfo
C_Traits.GetNodeInfo = function() return { activeRank = "five" } end
local s2, t2 = ns.Talents.Spent(11, 7675390)
T.ok(s2 ~= nil, "a non-numeric rank does not break the read")
T.eq(t2, 0, "but contributes nothing, rather than being coerced")
C_Traits.GetNodeInfo = realInfo

-- F022: an ambiguous Feral allocation must not silently become tank -----------------------
local tree = ns.Talents.Tree(11)
local byName = {}
for nodeID, node in pairs(tree.nodes) do byName[node.name] = nodeID end

-- Ferocity only: Feral is dominant, but neither keystone set is present.
local ambiguous = {
    classID = 11, class = "Druidin", classFile = "DRUID", level = 60, faction = "Horde",
    traits = { configID = 4242 },
}
ns.db.talentSnapshot = {
    classID = 11, configID = 4242, at = 1,
    describe = { spec = "feral", role = nil, roleConfidence = "UNAVAILABLE",
                 roleReason = "none of the deciding talents is taken",
                 spent = { feral = 51, balance = 0, restoration = 0 }, total = 51, unmapped = 0 },
}
ns.db.settings.roleChoice = nil
ns.db.settings.pinnedRole = nil
local role, why2 = ns.Role.Infer(ambiguous)
T.nilish(role, "an undecidable Feral layout yields no role")
T.ok(why2:find("feral%-dps"), "and the reason tells you how to choose")
T.ok(not why2:find("^feral%-tank"), "it does not silently default to tank")

ns.db.settings.roleChoice = "feral-dps"
T.eq(ns.Role.Infer(ambiguous), "feral-dps", "a manual choice is respected")
ns.db.settings.roleChoice = nil

-- Incomplete data must not be reported as VERIFIED.
ns.db.talentSnapshot = {
    classID = 11, configID = 4242, at = 1,
    describe = { spec = "restoration", role = "restoration", roleConfidence = "UNVERIFIED",
                 roleReason = "40 of 51 points in restoration, but 6 point(s) sit on nodes "
                     .. "this data does not know", spent = {}, total = 51, unmapped = 6 },
}
local r3, why3 = ns.Role.Infer(ambiguous)
T.eq(r3, "restoration", "a dominant spec is still reported")
T.ok(why3:find("does not know"), "but the reason names the unmapped points")
ns.db.talentSnapshot = nil

-- Label normalisation: 'feral-cat' is the same thing as 'feral-dps'.
T.eq(ns.Talents.NormaliseLabel("feral-cat"), "feral-dps", "feral-cat normalises to feral-dps")
T.eq(ns.Talents.NormaliseLabel("Bear"), "feral-tank", "bear normalises to feral-tank")
T.eq(ns.Talents.NormaliseLabel("resto"), "restoration", "resto normalises to restoration")
T.eq(ns.Talents.LabelMatches("feral-cat", { role = "feral-dps" }), true,
    "so a cat dump labelled feral-cat matches a measured feral-dps")
T.eq(ns.Talents.LabelMatches("feral-cat", { role = "restoration" }), false,
    "and still fails against the Restoration dump that was mislabelled")

-- F023: profession matching must not use the localised name --------------------------------
local P = ns.Professions
T.eq(P.EnglishName(165), "Leatherworking", "skill line 165 is Leatherworking")
T.eq(P.EnglishName(185), "Cooking", "185 is Cooking")
T.nilish(P.EnglishName(99999), "an unknown skill line has no English name")

local german = {
    classID = 11, class = "Druidin", classFile = "DRUID", level = 60, faction = "Horde",
    equipped = {}, bags = {}, bank = {},
    professions = {
        -- Exactly what a German client returns: a localised display name.
        [165] = { name = "Lederverarbeitung", rank = 273, max = 300 },
        [185] = { name = "Kochkunst", rank = 80, max = 150 },
    },
}
local known = P.Known(german)
T.eq(#known, 2, "both professions are listed")
local keys = {}
for _, entry in ipairs(known) do keys[entry.key or "?"] = entry.name end
T.eq(keys["Leatherworking"], "Lederverarbeitung",
    "the English key is resolved from the skill line, with the localised name kept for display")
T.eq(keys["Cooking"], "Kochkunst", "likewise for Cooking")

local upgrades, reason = P.Upgrades(german, "druid-feral-dps-60", { limit = 5 })
T.ok(type(upgrades) == "table", "a German client still gets craftable upgrades")
T.nilish(reason, "with no refusal")
for _, entry in ipairs(upgrades) do
    T.ok(entry.profession == "Leatherworking" or entry.profession == "Cooking",
        "and only from professions the character has")
end

-- An unrecognised skill line is skipped and reported, never guessed at.
local odd = { classID = 11, class = "Druidin", level = 60, faction = "Horde",
              equipped = {}, bags = {}, bank = {},
              professions = { [99999] = { name = "Mysterium", rank = 1, max = 1 } } }
local none2, oddWhy = P.Upgrades(odd, "druid-feral-dps-60")
T.eq(#none2, 0, "an unrecognised profession yields nothing")
T.ok(oddWhy:find("unrecognised"), "and says the skill line was not recognised")
