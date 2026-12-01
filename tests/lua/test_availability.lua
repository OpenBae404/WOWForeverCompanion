local ns, T = ...
local G = ns.Gear

-- F011: raid loot must not be recommended during the pre-raid phase -------------------------
-- The five items the first live test saw recommended, with the zone each comes from.
local REPORTED = {
    { id = 21672, name = "Gloves of Enforcement", zone = "Ahn'Qiraj Temple" },
    { id = 22479, name = "Bonescythe Pauldrons", zone = "Naxxramas" },
    { id = 22477, name = "Bonescythe Legplates", zone = "Naxxramas" },
    { id = 22482, name = "Bonescythe Waistguard", zone = "Naxxramas" },
    { id = 19406, name = "Drake Fang Talisman", zone = "Blackwing Lair" },
}

T.eq(ns.Data.Manifest.currentPhase, "pre-raid", "the dataset is built for the pre-raid phase")

for _, row in ipairs(REPORTED) do
    local item = G.Item(row.id)
    T.ok(item ~= nil, row.name .. " is in the dataset")
    local availability, note = G.Availability(row.id)
    T.ok(availability ~= "confirmed",
        row.name .. " is not confirmed obtainable during pre-raid (was: it was)")
    T.ok(note ~= nil and #note > 0, row.name .. " says why it is not available")
end

-- And they must not appear in a report that requires obtainability.
local druid60 = { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
                  equipped = {}, bags = {}, bank = {} }
local rows = G.Report(druid60, "druid-feral-dps-60", { limit = 5 })
T.ok(rows ~= nil, "a level 60 feral DPS report is produced")

local blocked = {}
for _, row in ipairs(REPORTED) do blocked[row.id] = row.name end
local leaked = nil
for _, row in ipairs(rows) do
    for _, candidate in ipairs(row.acquire) do
        if blocked[candidate.itemID] then leaked = blocked[candidate.itemID] end
    end
    if row.ownedUpgrade and blocked[row.ownedUpgrade.itemID] then
        leaked = blocked[row.ownedUpgrade.itemID]
    end
end
T.nilish(leaked, "no unconfirmed raid item reaches the acquire list")

-- Everything that does reach it must be confirmed, and must say so.
local allConfirmed = true
for _, row in ipairs(rows) do
    for _, candidate in ipairs(row.acquire) do
        if candidate.availability ~= "confirmed" then allConfirmed = false end
        if not candidate.availabilityNote then allConfirmed = false end
    end
end
T.ok(allConfirmed, "every acquirable recommendation is confirmed and carries its source note")

-- The exclusion count explains a short list rather than leaving it looking like missing data.
T.ok(G.LastExcludedCount() > 0,
    "the report counts how many higher-scoring items were excluded as unobtainable")

-- Phase ordering, not equality: pre-raid content stays obtainable once raid-1 opens.
T.eq(ns.Util.PhaseIndex("pre-raid"), 1, "pre-raid is the first phase")
T.eq(ns.Util.PhaseIndex("raid-1"), 2, "raid-1 is the second")
T.nilish(ns.Util.PhaseIndex("unknown"), "'unknown' is deliberately not a phase index")
