local ADDON, ns = ...

-- Preparation advisor: what to bring for a role, what you already carry, what to buy or craft.
--
-- Three preparation profiles, as the brief asks: budget, standard and maximum. The tiering is
-- ForeverCompanion's selection from the sourced list, not a published ranking, and the UI says
-- so. Only Balance has simulator-backed evidence behind its picks; ForeverDB states "There is
-- no simulation for this spec yet" for Feral and Restoration.

local C = {}
ns.Consumables = C

C.TIERS = { "budget", "standard", "max" }
C.TIER_ORDER = { budget = 1, standard = 2, max = 3 }

--- Every consumable that suits a role, at or below a preparation tier.
function C.ForRole(role, tier)
    local wanted = C.TIER_ORDER[tier or "standard"] or 2
    local out = {}
    for itemID, row in pairs(ns.Data.Consumables or {}) do
        local suits = false
        for _, candidate in ipairs(row.roles or {}) do
            if candidate == role then suits = true end
        end
        if suits and (C.TIER_ORDER[row.tier] or 9) <= wanted then
            out[#out + 1] = { itemID = itemID, row = row }
        end
    end
    table.sort(out, function(a, b)
        if a.row.kind ~= b.row.kind then return a.row.kind < b.row.kind end
        return a.row.name < b.row.name
    end)
    return out
end

--- An inventory-aware checklist: what the role wants, and how many you carry.
-- Returns rows of { itemID, row, have, needed, satisfied }.
function C.Checklist(char, role, tier, wanted)
    wanted = wanted or 1
    local out, missing = {}, 0
    for _, entry in ipairs(C.ForRole(role, tier)) do
        local have = (char and char.bags and char.bags[entry.itemID]) or 0
        local satisfied = have >= wanted
        if not satisfied then missing = missing + 1 end
        out[#out + 1] = {
            itemID = entry.itemID, row = entry.row, have = have,
            needed = math.max(wanted - have, 0), satisfied = satisfied,
        }
    end
    return out, missing
end

--- Total market cost of what is still missing, and how much of it is unpriced.
function C.MissingCost(checklist)
    local copper, unpriced = 0, 0
    for _, entry in ipairs(checklist) do
        if not entry.satisfied then
            local price = entry.row.marketCopper
            if price then
                copper = copper + price * entry.needed
            else
                unpriced = unpriced + 1
            end
        end
    end
    return copper, unpriced
end

--- The recommended enchant for a slot, for a role.
function C.EnchantFor(role, slotKey)
    local byRole = ns.Data.Enchants and ns.Data.Enchants[role]
    return byRole and byRole[slotKey] or nil
end

--- Does the source say this slot simply has no enchant on Forever?
function C.SlotHasNoEnchant(slotKey)
    for _, slot in ipairs(ns.Data.ConsumableMeta and ns.Data.ConsumableMeta.slotsWithNoEnchant
        or {}) do
        if slot == slotKey then return true end
    end
    return false
end

--- Slots that carry an item and have a recommended enchant.
-- The addon cannot read whether an item is already enchanted — that needs a tooltip scan it
-- does not do — so this reports the recommendation per filled slot and says as much, rather
-- than claiming an enchant is missing.
function C.EnchantPlan(char, role)
    local out = {}
    for _, slot in ipairs(ns.Util.SLOTS) do
        local equippedID = char and char.equipped and char.equipped[slot.id]
        local enchant = C.EnchantFor(role, slot.key)
        if enchant then
            out[#out + 1] = {
                slot = slot, equippedID = equippedID,
                item = equippedID and ns.Gear.Item(equippedID) or nil,
                enchant = enchant, filled = equippedID ~= nil,
            }
        elseif equippedID and C.SlotHasNoEnchant(slot.key) then
            out[#out + 1] = { slot = slot, equippedID = equippedID, noneExists = true,
                              item = ns.Gear.Item(equippedID) }
        end
    end
    return out
end

--- The stacking rules, with the two that nothing states kept explicitly unknown.
function C.StackingRules()
    local known, unknown = {}, {}
    for _, rule in ipairs(ns.Data.StackingRules or {}) do
        if rule.confidence == "UNAVAILABLE" then
            unknown[#unknown + 1] = rule
        else
            known[#known + 1] = rule
        end
    end
    return known, unknown
end

function C.Gaps()
    return ns.Data.ConsumableMeta and ns.Data.ConsumableMeta.gaps or {}
end
