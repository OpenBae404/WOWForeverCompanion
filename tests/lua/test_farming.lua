local ns, T, stub = ...
local F = ns.Farming
local Ledger = ns.Ledger

local function druid(over)
    local c = { classID = 11, class = "Druidin", classFile = "DRUID", level = 60,
                faction = "Horde", equipped = {}, bags = {}, bank = {},
                professions = { [393] = { name = "Kürschnerei", rank = 300, max = 300 },
                                [165] = { name = "Lederverarbeitung", rank = 273, max = 300 } } }
    for k, v in pairs(over or {}) do c[k] = v end
    return c
end

T.ok(ns.Util.Count(ns.Data.Farms) >= 5, "farms were ingested")

-- Data integrity: no income figure without a quoted claim behind it ------------------------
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

local priceChecked = 0
for _, farm in pairs(ns.Data.Farms) do
    if farm.income.confidence == "PRICE_CHECKED" then
        priceChecked = priceChecked + 1
        T.ok(farm.income.verdict ~= nil, farm.name .. " carries ForeverDB's verdict")
        T.ok(farm.income.low and farm.income.high, "and a range, not a single number")
    end
end
T.eq(priceChecked, 3, "three farms have a price-checked range")

-- Readiness: one state per dimension, and READY is reachable --------------------------------
-- The old single verdict folded the gear check in, and since no source states a gear floor it
-- appended an unknown every time, so "ready" could never be reached (RC1-P1-2).
local char = druid()
local saber = ns.Data.Farms["winterspring-frostsaber"]
local r = F.Readiness(char, saber, "feral-tank")
T.eq(r.level.state, F.ELIGIBLE, "a level 60 character clears a level 55 farm")
T.eq(r.profession.state, F.ELIGIBLE, "Skinning 300 is confirmed eligibility")
T.eq(r.gear.state, F.UNKNOWN, "combat readiness stays unknown: no source states a gear floor")
T.eq(r.overall, F.READY, "yet overall readiness is REACHABLE")
T.ok(r.notes[1]:find("gear"), "and the gear unknown is reported as a note, not as a blocker")

local anyReady = false
for _, entry in ipairs(F.Ranked(char, "feral-tank")) do
    if entry.readiness == F.READY then anyReady = true end
end
T.ok(anyReady, "at least one farm reads ready for a level 60 skinner")

-- A missing profession blocks, and only the profession dimension.
local noProf = druid({ professions = {} })
local r2 = F.Readiness(noProf, saber, nil)
T.eq(r2.overall, F.NOT_READY, "no Skinning means the skinning farm is not ready")
T.eq(r2.profession.state, F.INELIGIBLE, "the profession dimension is the one that failed")
T.eq(r2.level.state, F.ELIGIBLE, "the level dimension still reports its own answer")
T.ok(r2.reasons[1]:find("Skinning"), "and it names the profession")

-- A level requirement blocks.
local lowbie = druid({ level = 20 })
T.eq(F.Readiness(lowbie, ns.Data.Farms["brd-solo-feral"], "feral-tank").overall,
    F.NOT_READY, "a level 20 character cannot run the level 60 dungeon farm")

-- A specialisation is a recommendation, not a requirement: no source states otherwise.
local brd = ns.Data.Farms["brd-solo-feral"]
local r3 = F.Readiness(char, brd, "restoration")
T.eq(r3.spec.state, F.UNKNOWN, "a bear farm run as a healer flags the specialisation")
T.ok(r3.spec.reason:find("not a stated requirement"),
    "and says plainly that it is a recommendation")
T.ok(r3.overall ~= F.NOT_READY, "but it never blocks on a requirement no source makes")

-- An unknown specialisation is unknown, never assumed to match.
T.eq(F.Readiness(char, brd, nil).spec.state, F.UNKNOWN,
    "with no active specialisation read, the spec dimension is unknown")

-- Ranking: evidence strength before figures ------------------------------------------------
local ranked = F.Ranked(char, "feral-tank")
T.ok(#ranked == ns.Util.Count(ns.Data.Farms), "every farm is ranked")
local order = { ready = 1, unknown = 2, ["not-ready"] = 3 }
local sorted, confidenceSorted = true, true
for i = 2, #ranked do
    local a, b = ranked[i - 1], ranked[i]
    if order[a.readiness] > order[b.readiness] then sorted = false end
    if order[a.readiness] == order[b.readiness] and a.confidenceRank > b.confidenceRank then
        confidenceSorted = false
    end
end
T.ok(sorted, "runnable farms come first")
T.ok(confidenceSorted, "and a price-checked range outranks a guide figure, never the reverse")

-- Session tracker: driven through the real event handler ------------------------------------
-- RecordLoot and RecordCost used to exist with no callers at all, so a session measured elapsed
-- time and a wallet delta and nothing else (RC1-P0-1). These tests fire events.

local function newSession()
    F.Reset()
    Ledger.ResetWiring()
    ns.db.farmSessions = {}
    stub.unknownEvents = nil
    stub.money = 1000000
    stub.bags = {}
    ns.Prices.Forget()
    return F.Start("winterspring")
end

T.nilish(F.Summary(), "no summary without a session")
T.ok(newSession() ~= nil, "a session starts")
T.nilish(F.Start("again"), "and a second cannot start on top of it")

local wired = Ledger.Wire()
T.ok(wired.PLAYER_MONEY == true, "PLAYER_MONEY was registered")
T.ok(wired.MERCHANT_SHOW == true, "so was the merchant window")
T.ok(wired.LOOT_OPENED == true, "and the loot window")

-- 1. Loot: open the corpse, gain coin and items, close it.
stub.money = stub.money + 5000
stub.bags[13935] = 3
Ledger.Handle("LOOT_OPENED")
Ledger.Handle("PLAYER_MONEY")
Ledger.Handle("BAG_UPDATE_DELAYED")
Ledger.Handle("LOOT_CLOSED")

local s = F.Summary()
T.eq(s.lootCoin, 5000, "coin gained with the loot window open is loot coin")
T.eq(s.netCash, 5000, "and net cash movement agrees")
T.eq(s.lootCount, 3, "the looted items were recorded by the bag diff, not by a manual call")
T.eq(s.unclassifiedMovements, 0, "nothing was left unclassified")

-- 2. Vendor: sell some, then pay for a repair. Both are money at a vendor.
Ledger.Handle("MERCHANT_SHOW")
stub.money = stub.money + 2000          -- sold something
stub.bags[13935] = 1                    -- two of them left the bags
Ledger.Handle("PLAYER_MONEY")
Ledger.Handle("BAG_UPDATE_DELAYED")
stub.money = stub.money - 800           -- repair, indistinguishable from a purchase
Ledger.Handle("PLAYER_MONEY")
Ledger.Handle("MERCHANT_CLOSED")

s = F.Summary()
T.eq(s.vendorIn, 2000, "money taken at a vendor is its own bucket")
T.eq(s.vendorOut, 800, "money spent at a vendor is its own bucket")
T.eq(s.netCash, 5000 + 2000 - 800, "net cash movement is the wallet delta, nothing else")
-- The whole point of RC1-P0-2: expenses are inside net cash already.
T.eq(s.netCash, s.endMoney - s.startMoney, "net cash is exactly end minus start")
T.eq(s.attributableRevenue, 5000 + 2000, "attributable revenue is loot coin plus vendor income")
T.eq(s.recordedExpenses, 800, "recorded expenses are reported, not subtracted from net again")
T.ok(s.estimatedProfit >= s.netCash, "estimated profit is net cash plus unsold loot, never less")

-- 3. The buckets must sum to the wallet delta. If they ever did not, a figure would be lost.
local flowTotal = 0
for _, bucket in pairs(Ledger.Totals().flows) do
    flowTotal = flowTotal + bucket.gained - bucket.spent
end
T.eq(flowTotal, s.netCash, "every classified bucket sums back to the wallet delta")

-- 4. Money that moves with nothing open is unclassified, never attributed.
stub.money = stub.money - 300           -- a flight path taken without the taxi map event
Ledger.Handle("PLAYER_MONEY")
s = F.Summary()
T.eq(s.unclassifiedOut, 300, "an unexplained outflow is reported as unclassified")
T.eq(s.attributableRevenue, 7000, "and never touches attributable revenue")
T.eq(s.recordedExpenses, 800, "nor recorded expenses")

-- 5. Negative net cash is reported as negative, not clamped.
stub.money = 1
Ledger.Handle("PLAYER_MONEY")
s = F.Summary()
T.ok(s.netCash < 0, "a session that loses money reports a negative net")

-- 6. Mail and trade are cash movement from somewhere else, kept out of farming revenue.
newSession()
Ledger.Handle("MAIL_SHOW")
stub.money = stub.money + 90000
Ledger.Handle("PLAYER_MONEY")
Ledger.Handle("MAIL_CLOSED")
s = F.Summary()
T.eq(s.nonFarmingIn, 90000, "an auction payout arriving by mail is non-farming income")
T.eq(s.attributableRevenue, 0, "and is never called farming revenue")
T.eq(s.netCash, 90000, "while net cash movement still records it")

-- Inventory attribution --------------------------------------------------------------------
-- The review's own example: start with 20, loot 10, sell 10, end with 20. The sale is already
-- in the wallet delta, so the 20 held are the 20 the character started with (RC1-P1-1).
newSession()
stub.bags[4234] = 20
Ledger.Handle("BAG_UPDATE_DELAYED")   -- baseline was taken at Start; this is a later reading
F.Reset(); stub.bags[4234] = 20; F.Start("baseline")
Ledger.Handle("LOOT_OPENED")
stub.bags[4234] = 30
Ledger.Handle("BAG_UPDATE_DELAYED")
Ledger.Handle("LOOT_CLOSED")
Ledger.Handle("MERCHANT_SHOW")
stub.bags[4234] = 20
stub.money = stub.money + 1000
Ledger.Handle("BAG_UPDATE_DELAYED")
Ledger.Handle("PLAYER_MONEY")
Ledger.Handle("MERCHANT_CLOSED")
local inventory = F.SessionInventory()
T.eq(inventory[4234] or 0, 0,
    "held 20, looted 10, sold 10: nothing is claimed as unsold session loot")

-- Loot and keep: the gain over the baseline is claimable.
F.Reset(); stub.bags = { [4234] = 20 }; stub.money = 1000000; F.Start("keep")
Ledger.Handle("LOOT_OPENED")
stub.bags[4234] = 26
Ledger.Handle("BAG_UPDATE_DELAYED")
Ledger.Handle("LOOT_CLOSED")
T.eq(F.SessionInventory()[4234], 6, "six looted and still held are claimable")

-- Bought at a vendor is not farmed, so it is never claimed as session loot.
F.Reset(); stub.bags = {}; stub.money = 1000000; F.Start("buying")
Ledger.Handle("MERCHANT_SHOW")
stub.bags[13935] = 5
stub.money = stub.money - 4770
Ledger.Handle("BAG_UPDATE_DELAYED")
Ledger.Handle("PLAYER_MONEY")
Ledger.Handle("MERCHANT_CLOSED")
T.nilish(F.SessionInventory()[13935], "items bought at a vendor are not session loot")

-- Pricing ----------------------------------------------------------------------------------
-- Not consumables-only any more: a market price when a source published one, otherwise the
-- vendor floor the client itself states, otherwise unpriced and counted as such.
ns.Prices.Forget()
stub.sellPrices = { [4234] = 300 }      -- Heavy Leather, no market price in the dataset
local valued = ns.Prices.Value({ [13935] = 2, [4234] = 10, [99999] = 4 })
T.eq(valued.marketValue, 954 * 2, "a cited market price is used where one exists")
T.eq(valued.vendorValue, 300 * 10, "leather falls back to the vendor price from the client")
T.eq(valued.unpricedItems, 4, "and an item with neither is counted as unpriced")
T.eq(#valued.unpriced, 1, "and named")
T.eq(valued.total, 954 * 2 + 3000, "the total is market plus vendor, never an estimate")
T.eq(select(2, ns.Prices.Of(4234)), ns.Prices.VENDOR, "the kind of price is reported")
T.eq(select(2, ns.Prices.Of(13935)), ns.Prices.MARKET, "a market price wins over a vendor one")
T.ok(select(3, ns.Prices.Of(13935)).retrieved ~= nil, "with its retrieval date")

-- An item the client has not loaded yet must not be remembered as unpriced.
ns.Prices.Forget()
stub.sellPrices = {}
T.nilish(ns.Prices.Vendor(4234), "an unloaded item has no price yet")
stub.sellPrices = { [4234] = 300 }
T.eq(ns.Prices.Vendor(4234), 300, "and answers once the client loads it")

-- An event this client refuses is reported, not assumed to work -----------------------------
F.Reset()
Ledger.ResetWiring()
stub.unknownEvents = { TAXIMAP_OPENED = true, TAXIMAP_CLOSED = true }
stub.money = 1000000
F.Start("refusal")
local report = Ledger.Report()
T.ok(report.wired, "the ledger reports that it tried to wire itself")
T.eq(#report.refused, 2, "an event this client does not know is recorded as refused")
T.ok(report.accepted[1] ~= nil, "while the rest were accepted")
stub.unknownEvents = nil

-- Stop and history -------------------------------------------------------------------------
newSession()
stub.money = stub.money + 12345
Ledger.Handle("PLAYER_MONEY")
local stopped = F.Stop()
T.ok(stopped ~= nil, "the session stops")
T.ok(stopped.stoppedAt ~= nil, "and records when")
T.eq(stopped.netCash, 12345, "with its net cash movement")
T.eq(#F.History(), 1, "and is kept in the history")
T.nilish(F.Summary(), "with no session running afterwards")
T.ok(not ns.Ledger.Observing(), "and the ledger stops observing")
