local ns, T, stub = ...
local F = ns.Farming

local function druid(over)
    local c = { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
                faction = "Horde", equipped = {}, bags = {}, bank = {},
                professions = { [393] = { name = "Kürschnerei", rank = 300, max = 300 },
                                [165] = { name = "Lederverarbeitung", rank = 273, max = 300 } } }
    for k, v in pairs(over or {}) do c[k] = v end
    return c
end

T.ok(ns.Util.Count(ns.Data.Farms) >= 5, "farms were ingested")

-- No farm may carry an income figure without a confidence that justifies it.
local bad = 0
for id, farm in pairs(ns.Data.Farms) do
    local income = farm.income
    local hasFigure = income.low or income.typical or income.high
    if hasFigure and income.confidence == "UNAVAILABLE" then bad = bad + 1 end
    if not hasFigure and income.confidence ~= "UNAVAILABLE" then bad = bad + 1 end
    if hasFigure and not income.creatorClaim and not income.verdict then bad = bad + 1 end
    if not farm.route or not farm.zone then bad = bad + 1 end
end
T.eq(bad, 0, "every income figure traces to a quoted claim, and the rest say nothing")

-- The price-checked farms are the ones with a verdict.
local priceChecked = 0
for _, farm in pairs(ns.Data.Farms) do
    if farm.income.confidence == "PRICE_CHECKED" then
        priceChecked = priceChecked + 1
        T.ok(farm.income.verdict ~= nil, farm.name .. " carries ForeverDB's verdict")
        T.ok(farm.income.low and farm.income.high, "and a range, not a single number")
    end
end
T.eq(priceChecked, 3, "three farms have a price-checked range")

-- Readiness is three-state, and a missing gear floor can never read as ready.
local char = druid()
for id, farm in pairs(ns.Data.Farms) do
    local state, reasons, unknowns = F.Readiness(char, farm, "feral-tank")
    T.ok(state == F.READY or state == F.NOT_READY or state == F.UNKNOWN,
        farm.name .. " has a readiness state")
    if state == F.UNKNOWN then
        T.ok(#unknowns > 0, farm.name .. " says what is unknown")
    end
    if state == F.NOT_READY then
        T.ok(#reasons > 0, farm.name .. " says why not")
    end
end
T.eq(select(1, F.Readiness(char, ns.Data.Farms["winterspring-frostsaber"], nil)), F.UNKNOWN,
    "a farm with no stated gear floor is never 'ready', only 'unknown'")

-- A missing profession blocks.
local noProf = druid({ professions = {} })
local state, reasons = F.Readiness(noProf, ns.Data.Farms["winterspring-frostsaber"], nil)
T.eq(state, F.NOT_READY, "no Skinning means the skinning farm is not ready")
T.ok(reasons[1]:find("Skinning"), "and it names the profession")

-- A level requirement blocks.
local lowbie = druid({ level = 20 })
T.eq(select(1, F.Readiness(lowbie, ns.Data.Farms["brd-solo-feral"], "feral-tank")),
    F.NOT_READY, "a level 20 character cannot run the level 60 dungeon farm")

-- The wrong spec blocks a spec-specific farm.
local wrongSpec = select(2, F.Readiness(char, ns.Data.Farms["brd-solo-feral"], "restoration"))
T.ok(#wrongSpec > 0, "a bear farm run as a healer is flagged")

-- Ranking puts runnable farms first and never invents a figure to sort by.
local ranked = F.Ranked(char, "feral-tank")
T.ok(#ranked == ns.Util.Count(ns.Data.Farms), "every farm is ranked")
local order = { ready = 1, unknown = 2, ["not-ready"] = 3 }
local sorted = true
for i = 2, #ranked do
    if order[ranked[i - 1].readiness] > order[ranked[i].readiness] then sorted = false end
end
T.ok(sorted, "runnable farms come first")

-- Session tracker ----------------------------------------------------------------------
ns.db.farmSessions = {}
F.Reset()
T.nilish(F.Summary(char), "no summary without a session")

local ok = F.Start("winterspring")
T.ok(ok ~= nil, "a session starts")
T.nilish(F.Start("again"), "and a second cannot start on top of it")

F.RecordLoot(13935, 3)
F.RecordCost("repair", 5000)
F.RecordCost("consumable", 2500)

local summary = F.Summary(char)
T.ok(summary ~= nil, "a running session summarises")
T.eq(summary.lootCount, 3, "loot is counted")
T.eq(summary.repairs, 5000, "repairs are counted")
T.eq(summary.consumed, 2500, "so are consumables")

-- Held value counts only what is still in the bags, so a later sale cannot double count.
T.eq(summary.heldValue, 0, "nothing is held while the bags are empty")
char.bags[13935] = 2
local withBags = F.Summary(char)
T.ok(withBags.heldValue > 0, "holding the looted item gives it an estimated value")
T.ok(withBags.heldValue == 954 * 2, "valued at market price for the quantity still held")

-- Looted 3, holding 5: only the 3 from this session may count.
char.bags[13935] = 5
T.eq(F.Summary(char).heldValue, 954 * 3, "never more than the session actually looted")

local stopped = F.Stop(char)
T.ok(stopped ~= nil, "the session stops")
T.ok(stopped.stoppedAt ~= nil, "and records when")
T.eq(#F.History(), 1, "and is kept in the history")
T.nilish(F.Summary(char), "with no session running afterwards")
