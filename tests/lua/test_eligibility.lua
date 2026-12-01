local ns, T = ...
local G = ns.Gear

-- F016 found that faction eligibility was not modelled at all.
-- F018 found two follow-on defects: unknown eligibility fell through to "eligible", and the
-- NPC faction field was applied to kills as well as to trades, which inverts its meaning.

local function druid(faction)
    return { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
             faction = faction, equipped = {}, bags = {}, bank = {} }
end
local horde, alliance, factionless = druid("Horde"), druid("Alliance"), druid(nil)

T.eq(G.ClassName(horde), "Druid", "the English class name is resolved from the class id")

-- Three states, and "unknown" is not a yes -------------------------------------------------
T.eq(G.SourceEligibility({ gate = "open" }, horde), "eligible", "an open route suits anyone")
T.eq(G.SourceEligibility({ gate = "faction", faction = "Horde" }, horde), "eligible",
    "a Horde-gated route suits a Horde player")
T.eq(G.SourceEligibility({ gate = "faction", faction = "Alliance" }, horde), "ineligible",
    "an Alliance-gated route does not")
T.eq(select(2, G.SourceEligibility({ gate = "faction", faction = "Alliance" }, horde)),
    "faction", "and the reason is the faction")
T.eq(G.SourceEligibility({ gate = "faction", faction = "Alliance" }, alliance), "eligible",
    "the same route suits an Alliance player")
T.eq(G.SourceEligibility({ gate = "unknown" }, horde), "unknown",
    "an unknown gate is unknown, NOT eligible")

-- Missing character faction is handled conservatively.
T.eq(G.SourceEligibility({ gate = "faction", faction = "Horde" }, factionless), "unknown",
    "without the character's faction, eligibility is unknown rather than assumed")
T.eq(G.SourceEligibility({ gate = "open" }, factionless), "eligible",
    "but an open route is still open")

-- Class restrictions.
T.eq(G.SourceEligibility({ gate = "faction", faction = "Both", classOnly = "Paladin" },
    horde), "ineligible", "a Paladin-only quest is not for a Druid")
T.eq(select(2, G.SourceEligibility({ gate = "faction", faction = "Both",
    classOnly = "Paladin" }, horde)), "class", "and the reason is the class")
T.eq(G.SourceEligibility({ gate = "faction", faction = "Both", classOnly = "Druid" },
    horde), "eligible", "a Druid-only quest is")
T.eq(G.SourceEligibility({ gate = "faction", faction = "Both",
    classOnly = "Warrior; Druid" }, horde), "eligible", "and so is a list including Druid")

-- SourceReachable must not report unknown as reachable.
T.eq(G.SourceReachable({ gate = "unknown" }, horde), false,
    "the yes/no helper treats unknown as not reachable")

-- F018: a kill is never faction-gated ------------------------------------------------------
local gatedDrop, gatedOpen = 0, 0
for _, shared in ipairs(ns.Data.Sources) do
    if shared.kind == "drop" or shared.kind == "container" or shared.kind == "object" then
        if shared.gate == "faction" then gatedDrop = gatedDrop + 1 end
        if shared.gate == "open" then gatedOpen = gatedOpen + 1 end
    end
end
T.eq(gatedDrop, 0,
    "no kill, container or object is faction-gated: friendly_to records who an NPC is "
    .. "friendly to, not who may loot it")
T.ok(gatedOpen > 100, "and those routes are explicitly open rather than unknown")

-- Vendors are where the field does mean eligibility.
local gatedVendors = 0
for _, shared in ipairs(ns.Data.Sources) do
    if shared.kind == "vendor" and shared.gate == "faction" then
        gatedVendors = gatedVendors + 1
    end
end
T.ok(gatedVendors > 100, "vendors are faction-gated, because you cannot trade with an enemy")

-- Availability keeps phase and eligibility apart --------------------------------------------
T.ok(G.AVAILABILITY_STATES.unverified, "an 'unverified' state exists for unclear eligibility")

local rows = G.Report(horde, "druid-feral-dps-60", { limit = 5 })
T.ok(rows ~= nil, "a Horde report is produced")

local bad
for _, row in ipairs(rows) do
    for _, candidate in ipairs(row.acquire) do
        if candidate.availability ~= "confirmed" then bad = candidate.item.name end
        local reachable = false
        for _, ref in ipairs(ns.Data.ItemSources[candidate.itemID] or {}) do
            local shared = ns.Data.Sources[ref.s]
            local prov = shared and ns.Data.Prov[shared.prov]
            if shared and prov and prov.phase == ns.Data.Manifest.currentPhase
                and G.SourceEligibility(shared, horde) == "eligible" then
                reachable = true
            end
        end
        if not reachable then bad = candidate.item.name end
    end
end
T.nilish(bad, "every acquirable recommendation has an eligible, in-phase source")

-- A vendor-only item from the other faction reports that, both ways round.
local allianceOnly
for itemID, refs in pairs(ns.Data.ItemSources) do
    if G.Item(itemID) then
        local onlyAlliance, any = true, false
        for _, ref in ipairs(refs) do
            local shared = ns.Data.Sources[ref.s]
            if shared then
                any = true
                if not (shared.gate == "faction" and shared.faction == "Alliance") then
                    onlyAlliance = false
                end
            end
        end
        if any and onlyAlliance then allianceOnly = itemID break end
    end
end
if allianceOnly then
    T.eq(G.Availability(allianceOnly, horde), "faction",
        "an Alliance-gated item reads as faction-blocked for Horde")
    T.eq(G.Availability(allianceOnly, alliance), "confirmed",
        "and as obtainable for Alliance")
    T.eq(G.Availability(allianceOnly, factionless), "unverified",
        "and as unverified when the character's faction is unknown")
else
    T.ok(false, "the dataset should contain at least one Alliance-gated item")
end

-- Both states are exposed as filters rather than hidden.
T.ok(ns.Filters.BY_KEY.blocked ~= nil, "a 'wrong faction/class' filter exists")
T.ok(ns.Filters.BY_KEY.unverified ~= nil, "and an 'eligibility unclear' filter")
T.ok(ns.L.FILTER_UNVERIFIED:find("^%[") == nil, "which has a label string")
T.ok(ns.L.FILTER_TIP_UNVERIFIED:find("^%[") == nil, "and a tooltip string")
