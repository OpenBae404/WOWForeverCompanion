local ADDON, ns = ...

-- Farming advisor and the session tracker.
--
-- READINESS IS PER DIMENSION. The old single three-state answer folded a gear check into the
-- overall verdict, and since no source states a gear floor for any farm it appended an unknown
-- every time — so "ready" was unreachable (review finding RC1-P1-2). Level, profession,
-- specialisation and equipment are now reported separately. Overall readiness covers the
-- requirements a source actually states; combat readiness is its own dimension and stays unknown
-- because no source states a gear floor. The UI shows both, and neither is invented.
--
-- A SPECIALISATION IS A RECOMMENDATION, NOT A REQUIREMENT. The farm data records which spec a
-- method was written for. No source states that another spec cannot run it, so a mismatch is
-- reported as a note and never blocks. Inventing a hard requirement would be a claim the data
-- does not make.
--
-- SESSION ACCOUNTING IS EXPLICIT. Every figure is named for what it is. The wallet delta is net
-- cash movement and already contains everything spent, so expenses are never subtracted from it
-- a second time (review finding RC1-P0-2). Observation is done by ns.Ledger, valuation by
-- ns.Prices; this module only reports.

local F = {}
ns.Farming = F

F.READY, F.NOT_READY, F.UNKNOWN = "ready", "not-ready", "unknown"
F.ELIGIBLE, F.INELIGIBLE = "eligible", "ineligible"

-- Income confidence, strongest evidence first. Ranking never mixes a price-checked range with a
-- figure from a site that states no client build.
F.CONFIDENCE_RANK = {
    PRICE_CHECKED = 1, CREATOR_CLAIM = 2, UNVERIFIED = 3, UNAVAILABLE = 4,
}

local function dimension(state, reason)
    return { state = state, reason = reason }
end

--- Can this character run this farm? Returns a table of dimensions plus the overall verdict.
-- `role` is the character's active specialisation, which the caller takes from the talent tree,
-- not from the gear-planning profile the user happens to have selected.
function F.Readiness(char, farm, role)
    local out = { reasons = {}, unknowns = {}, notes = {} }

    -- Level ------------------------------------------------------------------------------
    if farm.minLevel then
        local level = char.level or 1
        if level < farm.minLevel then
            out.level = dimension(F.INELIGIBLE,
                string.format("needs level %d, you are %d", farm.minLevel, level))
        else
            out.level = dimension(F.ELIGIBLE,
                string.format("level %d, needs %d", level, farm.minLevel))
        end
    else
        out.level = dimension(F.UNKNOWN, "no level requirement is stated")
    end

    -- Profession -------------------------------------------------------------------------
    if not farm.profession then
        out.profession = dimension(F.ELIGIBLE, "no profession is needed")
    else
        local wanted = farm.profession.name
        local have
        for _, entry in ipairs(ns.Professions.Known(char)) do
            if entry.key == wanted then have = entry end
        end
        local optional = farm.profession.optional and true or false
        if not have and optional then
            -- The source calls this profession optional: it changes the income, not the
            -- access. Blocking on it would be a requirement no source states.
            out.profession = dimension(F.ELIGIBLE, string.format(
                "%s is optional here — %s", wanted,
                farm.profession.note or "the source states it is not required"))
        elseif not have then
            out.profession = dimension(F.INELIGIBLE, string.format("needs %s", wanted))
        elseif farm.profession.skill and (have.rank or 0) < farm.profession.skill then
            out.profession = dimension(F.INELIGIBLE, string.format("needs %s %d, you have %d",
                wanted, farm.profession.skill, have.rank or 0))
        elseif farm.profession.skill then
            out.profession = dimension(F.ELIGIBLE, string.format("%s %d, needs %d",
                wanted, have.rank or 0, farm.profession.skill))
        else
            -- The profession is learned. No skill level is stated, so nothing further can be
            -- checked, but having it at all is confirmed.
            out.profession = dimension(F.ELIGIBLE, string.format(
                "%s %d, no skill level is stated by any source", wanted, have.rank or 0))
        end
    end

    -- Specialisation ---------------------------------------------------------------------
    if not farm.spec then
        out.spec = dimension(F.ELIGIBLE, "written for no particular specialisation")
    elseif not role then
        out.spec = dimension(F.UNKNOWN, string.format(
            "written for %s; your specialisation is not known yet", farm.spec))
    elseif farm.spec == role then
        out.spec = dimension(F.ELIGIBLE, string.format("written for %s, which you are", farm.spec))
    else
        -- Recommended, not required: no source says another spec cannot run it.
        out.spec = dimension(F.UNKNOWN, string.format(
            "written for %s, you are %s — a recommendation, not a stated requirement",
            farm.spec, role))
    end

    -- Equipment --------------------------------------------------------------------------
    -- Always unknown today. A gear floor nobody states cannot be checked, and the addon has no
    -- way to judge whether a character survives a pull.
    if farm.minGear then
        out.gear = dimension(F.UNKNOWN,
            "gear requirement is prose, not something the addon can check: " .. farm.minGear)
    else
        out.gear = dimension(F.UNKNOWN, "no gear requirement is stated by any source")
    end

    -- Overall ----------------------------------------------------------------------------
    -- Covers the requirements a source states. Equipment is deliberately excluded: folding a
    -- permanent unknown into the verdict is what made "ready" unreachable.
    local blocking = { out.level, out.profession }
    local state = F.READY
    for _, d in ipairs(blocking) do
        if d.state == F.INELIGIBLE then state = F.NOT_READY
        elseif d.state == F.UNKNOWN and state == F.READY then state = F.UNKNOWN end
    end
    out.overall = state

    for _, d in ipairs({ out.level, out.profession, out.spec }) do
        if d.state == F.INELIGIBLE then out.reasons[#out.reasons + 1] = d.reason
        elseif d.state == F.UNKNOWN then out.unknowns[#out.unknowns + 1] = d.reason end
    end
    out.notes[#out.notes + 1] = out.gear.reason

    return out
end

--- Farms ranked for this character. Runnable first, then by evidence strength, then by the
--- stated typical figure. A price-checked range always outranks a guide figure.
function F.Ranked(char, role)
    local out = {}
    for id, farm in pairs(ns.Data.Farms or {}) do
        local readiness = F.Readiness(char, farm, role)
        local confidence = farm.income and farm.income.confidence or "UNAVAILABLE"
        out[#out + 1] = {
            id = id, farm = farm,
            readiness = readiness.overall,
            dimensions = readiness,
            reasons = readiness.reasons, unknowns = readiness.unknowns,
            notes = readiness.notes,
            confidence = confidence,
            confidenceRank = F.CONFIDENCE_RANK[confidence] or 99,
            typical = farm.income and farm.income.typical or nil,
        }
    end
    local order = { ready = 1, unknown = 2, ["not-ready"] = 3 }
    table.sort(out, function(a, b)
        if order[a.readiness] ~= order[b.readiness] then
            return order[a.readiness] < order[b.readiness]
        end
        if a.confidenceRank ~= b.confidenceRank then
            return a.confidenceRank < b.confidenceRank
        end
        -- A stated figure outranks no figure, but never invents one for the comparison.
        local at, bt = a.typical or -1, b.typical or -1
        if at ~= bt then return at > bt end
        return a.farm.name < b.farm.name
    end)
    return out
end

-- Session tracker ------------------------------------------------------------------------------
-- Manual Start / Stop / Reset. ns.Ledger watches money and bags through the client's own events;
-- nothing is automated: no combat, no movement, no looting, no selling.

local session

local function store()
    ns.db.farmSessions = ns.db.farmSessions or {}
    return ns.db.farmSessions
end

function F.Active()
    return session
end

function F.Start(label, farmID)
    if session then return nil, "a session is already running" end
    local ok, why = ns.Ledger.Begin()
    if not ok then return nil, why end
    session = {
        label = label and label ~= "" and label or "session",
        farm = farmID,
        startedAt = time(),
    }
    return session
end

--- How much of what is still in the bags this session can claim.
-- Conservative attribution: a stack the character already owned before the session is not
-- session loot, and loot that has since been sold shows in the wallet, not here. So the claim is
-- min(looted during the session, held now minus held at the start) (review finding RC1-P1-1).
function F.SessionInventory()
    if not session then return {} end
    local totals = ns.Ledger.Totals()
    if not totals or not totals.bags or not totals.baselineBags then return {} end
    local farmed = ns.Ledger.FarmedItems()
    local out = {}
    for itemID, looted in pairs(farmed) do
        local held = totals.bags[itemID] or 0
        local baseline = totals.baselineBags[itemID] or 0
        local attributable = math.min(looted, math.max(held - baseline, 0))
        if attributable > 0 then out[itemID] = attributable end
    end
    return out
end

--- The running totals. Returns nil when no session is active.
-- Every field is named for what it is. `netCash` is net cash movement and already includes
-- everything spent during the session, so no expense is subtracted from it again.
function F.Summary()
    if not session then return nil end
    local totals = ns.Ledger.Totals()
    if not totals then return nil end

    local elapsed = math.max(time() - session.startedAt, 1)
    local hours = elapsed / 3600
    local inventory = F.SessionInventory()
    local valued = ns.Prices.Value(inventory)

    local lootCount = 0
    for _, count in pairs(ns.Ledger.FarmedItems()) do lootCount = lootCount + count end

    local summary = {
        label = session.label, farm = session.farm,
        elapsed = elapsed, lootCount = lootCount,

        -- Cash, as observed.
        startMoney = totals.startMoney,
        endMoney = totals.endMoney,
        netCash = totals.netCash,

        -- Cash, classified by the window that was open when it moved.
        lootCoin = totals.lootCoin,
        vendorIn = totals.vendorIn,
        -- Repairs and purchases are both money spent at a vendor. No event distinguishes them,
        -- so no repair figure is reported.
        vendorOut = totals.vendorOut,
        taxiOut = totals.taxiOut,
        attributableRevenue = totals.attributableRevenue,
        recordedExpenses = totals.recordedExpenses,
        nonFarmingIn = totals.nonFarmingIn,
        nonFarmingOut = totals.nonFarmingOut,
        unclassifiedIn = totals.unclassifiedIn,
        unclassifiedOut = totals.unclassifiedOut,
        unclassifiedMovements = totals.unclassifiedMovements,

        -- Unsold loot. An estimate, kept entirely apart from realised cash.
        inventoryCount = ns.Util.Count(inventory),
        inventoryMarketValue = valued.marketValue,
        inventoryVendorValue = valued.vendorValue,
        inventoryValue = valued.total,
        inventoryPriceDate = valued.retrieved,
        unpricedItems = valued.unpricedItems,
        unpricedIDs = valued.unpriced,

        -- Net cash plus unsold loot. An estimate because the loot has not been sold.
        estimatedProfit = totals.netCash + valued.total,

        moneyReadable = totals.moneyReadable,
        bagsReadable = totals.bagsReadable,
    }

    summary.netCashPerHour = totals.netCash / hours
    summary.attributablePerHour = totals.attributableRevenue / hours
    summary.estimatedProfitPerHour = summary.estimatedProfit / hours
    return summary
end

function F.Stop()
    if not session then return nil, "no session is running" end
    local summary = F.Summary()
    if not summary then
        session = nil
        ns.Ledger.End()
        return nil, "the session could not be summarised"
    end
    summary.stoppedAt = time()
    -- The per-item tables are not kept: a history row needs the figures, not the loot list.
    summary.unpricedIDs = nil
    local saved = store()
    saved[#saved + 1] = summary
    while #saved > 20 do table.remove(saved, 1) end
    session = nil
    ns.Ledger.End()
    return summary
end

function F.Reset()
    session = nil
    ns.Ledger.End()
end

function F.History()
    return store()
end
