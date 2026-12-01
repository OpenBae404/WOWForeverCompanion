local ns, T = ...
local F = ns.Filters

-- Build candidates over the real dataset so the kind lookups exercise real source rows.
local druid = { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
                equipped = {}, bags = {}, bank = {} }
local pool = ns.Gear.Candidates(5, druid, "druid-restoration-60",
    { limit = 40, requireObtainable = false })
T.ok(#pool > 5, "the dataset yields a candidate pool to filter")

T.eq(#F.Apply(pool, "all"), #pool, "the 'all' filter keeps everything")

local confirmed = F.Apply(pool, "confirmed")
local allConfirmed = true
for _, c in ipairs(confirmed) do
    if c.availability ~= "confirmed" then allConfirmed = false end
end
T.ok(allConfirmed, "the 'obtainable now' filter keeps only confirmed items")

local future = F.Apply(pool, "future")
T.eq(#confirmed + #future, #pool, "confirmed and not-confirmed partition the pool exactly")

local foreverOnly = F.Apply(pool, "forever")
local noClassic = true
for _, c in ipairs(foreverOnly) do
    if c.classicDerived then noClassic = false end
end
T.ok(noClassic, "the 'Forever data' filter excludes Classic-derived items")

-- Owned and missing must also partition, and never overlap.
local withBag = { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
                  equipped = { [5] = pool[2].itemID }, bags = { [pool[1].itemID] = 1 },
                  bank = {} }
local owned = ns.Gear.Candidates(5, withBag, "druid-restoration-60",
    { limit = 40, requireObtainable = false })
local ownedSet = F.Apply(owned, "owned")
local missingSet = F.Apply(owned, "missing")
T.eq(#ownedSet + #missingSet, #owned, "owned and missing partition the pool")
local overlap = false
for _, a in ipairs(ownedSet) do
    for _, b in ipairs(missingSet) do
        if a.itemID == b.itemID then overlap = true end
    end
end
T.ok(not overlap, "and never overlap")
T.ok(#ownedSet >= 2, "the bagged and the equipped item both count as owned")

local bags = F.Apply(owned, "bags")
T.eq(#bags, 1, "only the bagged item is 'in bags'")
T.eq(bags[1].itemID, pool[1].itemID, "and it is the right one")

-- Search narrows within a filter.
local name = pool[1].item.name
local hit = F.Apply(pool, "all", name)
T.ok(#hit >= 1, "searching by an exact name finds it")
T.eq(#F.Apply(pool, "all", "zzzzznotanitem"), 0, "a search with no match returns nothing")

-- Every filter has a label key and a tooltip key, or the UI shows [KEY].
for _, def in ipairs(F.DEFS) do
    T.ok(ns.L["FILTER_" .. def.label]:find("^%[") == nil,
        "filter " .. def.key .. " has a label string")
    T.ok(ns.L["FILTER_TIP_" .. def.label]:find("^%[") == nil,
        "filter " .. def.key .. " has a tooltip string")
end

local counts = F.Counts(pool)
T.eq(counts.all, #pool, "counts agree with the filter for 'all'")
T.eq(counts.confirmed, #confirmed, "and for 'confirmed'")
