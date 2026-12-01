local ns, T = ...
local G = ns.Gear

-- F016: the live test recommended an Alliance vendor and an Alliance quest to a Horde druid.
-- Faction and class eligibility now come from the dataset's own npc and quest tables.

local function druid(faction)
    return { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
             faction = faction, equipped = {}, bags = {}, bank = {} }
end

-- Source-level reachability -------------------------------------------------------------------
local horde, alliance = druid("Horde"), druid("Alliance")

T.eq(G.SourceReachable({ faction = "Horde" }, horde), true, "a Horde source suits a Horde player")
T.eq(G.SourceReachable({ faction = "Alliance" }, horde), false,
    "an Alliance source does not")
T.eq(select(2, G.SourceReachable({ faction = "Alliance" }, horde)), "faction",
    "and the reason is the faction")
T.eq(G.SourceReachable({ faction = "Both" }, horde), true, "a shared source suits either")
T.eq(G.SourceReachable({ faction = "unknown" }, horde), true,
    "an unknown faction is not treated as a block, only as unconfirmed elsewhere")
T.eq(G.SourceReachable({ faction = "Alliance" }, alliance), true,
    "the same source suits an Alliance player")

T.eq(G.SourceReachable({ faction = "Both", classOnly = "Paladin" }, horde), false,
    "a Paladin-only quest is not reachable by a Druid")
T.eq(select(2, G.SourceReachable({ faction = "Both", classOnly = "Paladin" }, horde)), "class",
    "and the reason is the class")
T.eq(G.SourceReachable({ faction = "Both", classOnly = "Druid" }, horde), true,
    "a Druid-only quest is")
T.eq(G.SourceReachable({ faction = "Both", classOnly = "Warrior; Druid" }, horde), true,
    "and so is a list that includes Druid")

-- The class name used must be the English one, never the localised one.
T.eq(G.ClassName(horde), "Druid", "the English class name is resolved from the class id")

-- Over the real dataset -------------------------------------------------------------------
local hordeRows = G.Report(horde, "druid-feral-dps-60", { limit = 5 })
T.ok(hordeRows ~= nil, "a Horde report is produced")

local leaked
for _, row in ipairs(hordeRows) do
    for _, candidate in ipairs(row.acquire) do
        for _, ref in ipairs(ns.Data.ItemSources[candidate.itemID] or {}) do
            local shared = ns.Data.Sources[ref.s]
            -- At least one source must actually be reachable, or it should not be offered.
            if shared then
                local prov = ns.Data.Prov[shared.prov]
                if G.SourceReachable(shared, horde) and prov
                    and prov.phase == ns.Data.Manifest.currentPhase then
                    candidate._ok = true
                end
            end
        end
        if not candidate._ok then leaked = candidate.item.name end
    end
end
T.nilish(leaked, "every acquirable recommendation has a reachable, in-phase source")

-- An item whose only route is the other faction reports that, and is filtered out.
local allianceOnly
for itemID in pairs(ns.Data.ItemSources) do
    local sources = ns.Data.ItemSources[itemID]
    local onlyAlliance, any = true, false
    for _, ref in ipairs(sources) do
        local shared = ns.Data.Sources[ref.s]
        if shared then
            any = true
            if shared.faction ~= "Alliance" then onlyAlliance = false end
        end
    end
    if any and onlyAlliance and G.Item(itemID) then allianceOnly = itemID break end
end
if allianceOnly then
    T.eq(G.Availability(allianceOnly, horde), "faction",
        "an Alliance-only item reads as faction-blocked for a Horde character")
    T.eq(G.Availability(allianceOnly, alliance), "confirmed",
        "and as obtainable for an Alliance character")
else
    T.ok(false, "the dataset should contain at least one Alliance-only item")
end

-- The filter exposes them rather than hiding them silently.
T.ok(ns.Filters.BY_KEY.blocked ~= nil, "a 'wrong faction/class' filter exists")
T.ok(ns.L.FILTER_BLOCKED:find("^%[") == nil, "and has a label string")
T.ok(ns.L.FILTER_TIP_BLOCKED:find("^%[") == nil, "and a tooltip string")
