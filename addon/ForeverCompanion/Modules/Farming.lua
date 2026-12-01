local ADDON, ns = ...

-- Farming advisor and a manual session tracker.
--
-- Readiness is three-state. A farm whose requirements the data does not state cannot be
-- called "ready": it is unknown, and the UI says which requirement is missing. No income
-- figure, gear floor or drop rate is synthesised here — where a source states nothing, the
-- field is nil and stays nil.

local F = {}
ns.Farming = F

F.READY, F.NOT_READY, F.UNKNOWN = "ready", "not-ready", "unknown"

--- Can this character run this farm? Returns state, list of reasons.
function F.Readiness(char, farm, role)
    local reasons, unknowns = {}, {}

    if farm.minLevel then
        if (char.level or 1) < farm.minLevel then
            reasons[#reasons + 1] = string.format("needs level %d, you are %d",
                farm.minLevel, char.level or 1)
        end
    else
        unknowns[#unknowns + 1] = "no level requirement is stated"
    end

    if farm.profession then
        local wanted = farm.profession.name
        local have
        for _, entry in ipairs(ns.Professions.Known(char)) do
            if entry.key == wanted then have = entry end
        end
        if not have then
            reasons[#reasons + 1] = string.format("needs %s", wanted)
        elseif farm.profession.skill and (have.rank or 0) < farm.profession.skill then
            reasons[#reasons + 1] = string.format("needs %s %d, you have %d",
                wanted, farm.profession.skill, have.rank or 0)
        elseif not farm.profession.skill then
            unknowns[#unknowns + 1] = string.format(
                "%s is needed but no skill level is stated", wanted)
        end
    end

    if farm.spec and role and farm.spec ~= role then
        reasons[#reasons + 1] = string.format("written for %s, you are set to %s",
            farm.spec, role)
    end

    -- A gear floor nobody states cannot be checked. Saying "ready" would be a claim the data
    -- does not support.
    if farm.minGear then
        unknowns[#unknowns + 1] = "gear requirement is prose, not something the addon can check: "
            .. farm.minGear
    else
        unknowns[#unknowns + 1] = "no gear requirement is stated by any source"
    end

    if #reasons > 0 then return F.NOT_READY, reasons, unknowns end
    if #unknowns > 0 then return F.UNKNOWN, reasons, unknowns end
    return F.READY, reasons, unknowns
end

--- Farms ranked for this character: runnable first, then by stated typical income.
function F.Ranked(char, role)
    local out = {}
    for id, farm in pairs(ns.Data.Farms or {}) do
        local state, reasons, unknowns = F.Readiness(char, farm, role)
        out[#out + 1] = {
            id = id, farm = farm, readiness = state,
            reasons = reasons, unknowns = unknowns,
            typical = farm.income and farm.income.typical or nil,
        }
    end
    local order = { ready = 1, unknown = 2, ["not-ready"] = 3 }
    table.sort(out, function(a, b)
        if order[a.readiness] ~= order[b.readiness] then
            return order[a.readiness] < order[b.readiness]
        end
        -- A stated figure outranks no figure, but never invents one for the comparison.
        local at, bt = a.typical or -1, b.typical or -1
        if at ~= bt then return at > bt end
        return a.farm.name < b.farm.name
    end)
    return out
end

-- Session tracker ------------------------------------------------------------------------------
-- Manual Start / Stop / Reset. Reads only money and loot events, which are unrestricted.
-- It automates nothing: no combat, no movement, no looting, no selling.

local session

local function store()
    ns.db.farmSessions = ns.db.farmSessions or {}
    return ns.db.farmSessions
end

function F.Active()
    return session
end

function F.Start(label)
    if session then return nil, "a session is already running" end
    local money = ns.Restrictions.Safe(GetMoney and GetMoney())
    if money == nil then return nil, "your money could not be read" end
    session = {
        label = label and label ~= "" and label or "session",
        startedAt = time(), startMoney = money,
        loot = {}, realized = 0, repairs = 0, consumed = 0,
    }
    return session
end

--- Record looted items. Called from the loot event, never by polling.
function F.RecordLoot(itemID, quantity)
    if not session or not itemID then return end
    session.loot[itemID] = (session.loot[itemID] or 0) + (quantity or 1)
end

--- Record a repair or a consumable purchase, so net is not just gross.
function F.RecordCost(kind, copper)
    if not session or not copper or copper <= 0 then return end
    if kind == "repair" then
        session.repairs = session.repairs + copper
    else
        session.consumed = session.consumed + copper
    end
end

--- Market value of what is still in the bags from this session.
-- Kept apart from realised gold so selling looted items cannot be counted twice: the money
-- delta already contains the sale, and this figure only ever covers items still held.
function F.InventoryValue(char)
    if not session then return 0, 0 end
    local value, unpriced = 0, 0
    for itemID, quantity in pairs(session.loot) do
        local held = (char and char.bags and char.bags[itemID]) or 0
        local counted = math.min(held, quantity)
        if counted > 0 then
            local consumable = ns.Data.Consumables and ns.Data.Consumables[itemID]
            local price = consumable and consumable.marketCopper or nil
            if price then
                value = value + price * counted
            else
                unpriced = unpriced + counted
            end
        end
    end
    return value, unpriced
end

--- The running totals. Returns nil when no session is active.
function F.Summary(char)
    if not session then return nil end
    local money = ns.Restrictions.Safe(GetMoney and GetMoney())
    local elapsed = math.max(time() - session.startedAt, 1)
    local realized = money and (money - session.startMoney) or nil
    local held, unpriced = F.InventoryValue(char)
    local costs = session.repairs + session.consumed
    local hours = elapsed / 3600

    local lootCount = 0
    for _, quantity in pairs(session.loot) do lootCount = lootCount + quantity end

    return {
        label = session.label, elapsed = elapsed, lootCount = lootCount,
        realized = realized, heldValue = held, unpricedItems = unpriced,
        repairs = session.repairs, consumed = session.consumed,
        -- Gross is realised money only. Estimated adds the value of what is still held, and
        -- is labelled an estimate precisely because it has not been sold.
        grossPerHour = realized and (realized / hours) or nil,
        netPerHour = realized and ((realized - costs) / hours) or nil,
        estimatedPerHour = realized and ((realized - costs + held) / hours) or nil,
    }
end

function F.Stop(char)
    if not session then return nil, "no session is running" end
    local summary = F.Summary(char)
    summary.stoppedAt = time()
    summary.farm = session.farm
    local saved = store()
    saved[#saved + 1] = summary
    while #saved > 20 do table.remove(saved, 1) end
    session = nil
    return summary
end

function F.Reset()
    session = nil
end

function F.History()
    return store()
end
