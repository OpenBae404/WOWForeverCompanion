local ADDON, ns = ...

-- Observes money and bag movement during a tracked session, and classifies each movement by
-- the window that was open when it happened.
--
-- WHY THIS IS A SEPARATE LAYER. The session tracker used to hold figures nothing ever wrote:
-- RecordLoot and RecordCost existed but had no callers, so a "session" measured elapsed time
-- and a wallet delta and nothing else (review finding RC1-P0-1). This module is the part that
-- actually watches, and it is the part the tests drive through its event handler rather than
-- through its accessors.
--
-- NO EVENT NAME HERE IS ASSUMED TO EXIST. The event list for interface 16001 is not documented
-- anywhere we could cite, so every registration goes through pcall and the result is recorded.
-- L.Report() states which events this client accepted and which ones have actually fired, so a
-- zero in the ledger can be told apart from a tracker that was never wired to anything.
--
-- CLASSIFICATION IS REFUSED WHERE IT CANNOT BE EARNED. Money spent at a vendor covers both a
-- repair and a purchase and the client raises no event that distinguishes them, so this module
-- reports "spent at a vendor" and never a repair figure. Anything that moves with no window
-- open at all lands in `unclassified`, which the UI shows as its own line.

local L = {}
ns.Ledger = L

-- Every flow bucket. A movement always lands in exactly one of these, so the buckets sum to the
-- wallet delta; `verify_identity` in the tests asserts that.
L.CONTEXTS = { "loot", "vendor", "mail", "trade", "auction", "taxi", "unclassified" }

-- Context windows, and the events that open and close each. Ordered: when two are somehow open
-- at once the earlier one wins, because it is the more specific claim about what happened.
local WINDOWS = {
    { context = "vendor",  open = "MERCHANT_SHOW",        close = "MERCHANT_CLOSED" },
    { context = "taxi",    open = "TAXIMAP_OPENED",       close = "TAXIMAP_CLOSED" },
    { context = "trade",   open = "TRADE_SHOW",           close = "TRADE_CLOSED" },
    { context = "mail",    open = "MAIL_SHOW",            close = "MAIL_CLOSED" },
    { context = "auction", open = "AUCTION_HOUSE_SHOW",   close = "AUCTION_HOUSE_CLOSED" },
    { context = "loot",    open = "LOOT_OPENED",          close = "LOOT_CLOSED" },
}

-- Events that mean "look at the wallet and the bags again".
local MOVEMENT_EVENTS = { "PLAYER_MONEY", "BAG_UPDATE_DELAYED" }

local state       -- nil when no session is being observed
local registered  -- event name -> true (accepted) / false (refused by the client)
local seen        -- event name -> count, across the whole play session

local frame = CreateFrame("Frame")

local function blank()
    local flows = {}
    for _, context in ipairs(L.CONTEXTS) do
        flows[context] = { gained = 0, spent = 0, movements = 0 }
    end
    return flows
end

--- The most specific window currently open, or "unclassified".
function L.Context()
    if not state then return "unclassified" end
    for _, window in ipairs(WINDOWS) do
        if state.open[window.context] then return window.context end
    end
    return "unclassified"
end

local function readMoney()
    return ns.Restrictions.Safe(GetMoney and GetMoney())
end

local function readBags()
    if ns.Scanner and ns.Scanner.ReadBags then
        local bags, partial = ns.Scanner.ReadBags()
        if partial then return nil end
        return bags
    end
    return nil
end

--- Fold a wallet delta into the bucket for the window that was open.
local function recordMoney(money)
    if money == nil or state.money == nil then
        state.moneyReadable = false
        return
    end
    local delta = money - state.money
    state.money = money
    if delta == 0 then return end
    local bucket = state.flows[L.Context()]
    bucket.movements = bucket.movements + 1
    if delta > 0 then bucket.gained = bucket.gained + delta
    else bucket.spent = bucket.spent - delta end
end

--- Fold a bag change into per-item gains and losses, attributed to the open window.
local function recordBags(bags)
    if not bags then
        state.bagsReadable = false
        return
    end
    local previous = state.bags
    state.bags = bags
    if not previous then return end
    local context = L.Context()
    local gained = state.itemsByContext[context] or {}
    state.itemsByContext[context] = gained
    for itemID, count in pairs(bags) do
        local was = previous[itemID] or 0
        if count > was then gained[itemID] = (gained[itemID] or 0) + (count - was) end
    end
    for itemID, was in pairs(previous) do
        local now = bags[itemID] or 0
        if now < was then
            state.itemsLost[itemID] = (state.itemsLost[itemID] or 0) + (was - now)
        end
    end
end

--- The one event entry point. Public so the tests drive the real handler.
function L.Handle(event, ...)
    seen[event] = (seen[event] or 0) + 1
    if not state then return end

    for _, window in ipairs(WINDOWS) do
        if event == window.open then
            state.open[window.context] = true
            -- Take a reading before the transaction, so the delta is attributed to this window
            -- and not to whatever was open before it.
            recordMoney(readMoney())
            recordBags(readBags())
            return
        elseif event == window.close then
            -- Read while the window still counts: the closing event is the last moment the
            -- movement belongs to it.
            recordMoney(readMoney())
            recordBags(readBags())
            state.open[window.context] = nil
            return
        end
    end

    for _, name in ipairs(MOVEMENT_EVENTS) do
        if event == name then
            recordMoney(readMoney())
            recordBags(readBags())
            return
        end
    end
end

frame:SetScript("OnEvent", function(_, event, ...) L.Handle(event, ...) end)

--- Register every candidate event, recording which ones this client accepted.
-- Called once, lazily, the first time a session begins.
function L.Wire()
    if registered then return registered end
    registered, seen = {}, seen or {}
    local names = {}
    for _, window in ipairs(WINDOWS) do
        names[#names + 1] = window.open
        names[#names + 1] = window.close
    end
    for _, name in ipairs(MOVEMENT_EVENTS) do names[#names + 1] = name end
    for _, name in ipairs(names) do
        -- An event name this client does not know raises an error from RegisterEvent. That is
        -- a fact to report, not a reason to stop: the rest of the ledger still works.
        registered[name] = pcall(frame.RegisterEvent, frame, name) and true or false
    end
    return registered
end

--- Start observing. Returns nil plus a reason when the wallet cannot be read at all.
function L.Begin()
    L.Wire()
    local money = readMoney()
    if money == nil then return nil, "your money could not be read" end
    state = {
        startMoney = money, money = money,
        moneyReadable = true, bagsReadable = true,
        flows = blank(),
        open = {},
        bags = readBags(),
        baselineBags = nil,
        itemsByContext = {},
        itemsLost = {},
    }
    state.baselineBags = state.bags
    if not state.bags then state.bagsReadable = false end
    return true
end

function L.End()
    state = nil
end

function L.Observing()
    return state ~= nil
end

--- Re-read the wallet and bags now, so a summary drawn between events is current.
function L.Refresh()
    if not state then return end
    recordMoney(readMoney())
    recordBags(readBags())
end

--- The explicit accounting model. Every field is named for what it is, and none of them is
--- called revenue unless a window said so.
function L.Totals()
    if not state then return nil end
    L.Refresh()

    local flows = state.flows
    local netCash = (state.money or state.startMoney) - state.startMoney

    -- Revenue this session can attribute to farming: coin picked up from a corpse, and coin
    -- taken at a vendor. Mail, trade and the auction house are cash movement from somewhere
    -- else and are reported apart from it.
    local attributable = flows.loot.gained + flows.vendor.gained
    local recorded = flows.vendor.spent + flows.taxi.spent
    local foreignIn = flows.mail.gained + flows.trade.gained + flows.auction.gained
    local foreignOut = flows.mail.spent + flows.trade.spent + flows.auction.spent

    return {
        startMoney = state.startMoney,
        endMoney = state.money,
        netCash = netCash,

        lootCoin = flows.loot.gained,
        vendorIn = flows.vendor.gained,
        -- Repairs and purchases are both "spent at a vendor". No event separates them, so no
        -- repair figure is reported.
        vendorOut = flows.vendor.spent,
        taxiOut = flows.taxi.spent,

        attributableRevenue = attributable,
        recordedExpenses = recorded,
        nonFarmingIn = foreignIn,
        nonFarmingOut = foreignOut,
        unclassifiedIn = flows.unclassified.gained,
        unclassifiedOut = flows.unclassified.spent,
        unclassifiedMovements = flows.unclassified.movements,

        flows = flows,
        itemsByContext = state.itemsByContext,
        itemsLost = state.itemsLost,
        baselineBags = state.baselineBags,
        bags = state.bags,
        moneyReadable = state.moneyReadable,
        bagsReadable = state.bagsReadable,
    }
end

--- Items gained while a farming window was open, or with nothing open at all. A purchase at a
--- vendor is excluded: it was bought, not farmed.
function L.FarmedItems()
    if not state then return {} end
    local out = {}
    for _, context in ipairs({ "loot", "unclassified" }) do
        for itemID, count in pairs(state.itemsByContext[context] or {}) do
            out[itemID] = (out[itemID] or 0) + count
        end
    end
    return out
end

--- Which events this client accepted, and which have fired. For /fc debug: a tracker showing
--- zeroes because nothing is wired looks nothing like one showing zeroes because nothing moved.
function L.Report()
    local accepted, refused, fired = {}, {}, {}
    for name, ok in pairs(registered or {}) do
        if ok then accepted[#accepted + 1] = name else refused[#refused + 1] = name end
    end
    for name, count in pairs(seen or {}) do
        fired[#fired + 1] = string.format("%s×%d", name, count)
    end
    table.sort(accepted); table.sort(refused); table.sort(fired)
    return { wired = registered ~= nil, accepted = accepted, refused = refused, fired = fired }
end

--- Test seam: forget the registration result so the next Wire() runs again.
function L.ResetWiring()
    registered, seen = nil, {}
end
