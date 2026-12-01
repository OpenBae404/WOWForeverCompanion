local ADDON, ns = ...

-- What an item is worth, and where that number came from.
--
-- The session tracker used to price loot out of the consumables table alone, so leather, herbs,
-- ore and cloth — the entire output of every farm in the dataset — valued at nothing (review
-- finding RC1-P1-1). This module is the one place a price is looked up, and every answer carries
-- its source so the UI can say which kind of number it is showing.
--
-- TWO KINDS OF NUMBER, NEVER MIXED:
--   MARKET  — a price a cited source published, with its retrieval date. Only the consumables
--             dataset has any, because no Forever auction endpoint exists and the client exposes
--             no auction data outside a live scan (API_COMPATIBILITY, auction row).
--   VENDOR  — what a vendor pays, read from the client itself. A floor, not a market price, and
--             labelled as such everywhere it is shown.
-- An item with neither is UNPRICED and is counted and reported as unpriced. No price is
-- estimated, interpolated or carried over from another item.

local P = {}
ns.Prices = P

P.MARKET, P.VENDOR, P.UNPRICED = "market", "vendor", "unpriced"

local vendorCache = {}
local shape        -- which C_Item.GetItemInfo shape this client uses; nil until probed

-- `sellPrice` is field 11 of the classic GetItemInfo tuple. On this client C_Item.GetItemInfo is
-- documented as returning a table, but that is [SRC], not observed, so both shapes are tried once
-- and the winner recorded for /fc debug.
-- Returns price, answered. `answered` is false when the client has not loaded this item yet, so
-- the absence of a price is not cached as a final answer.
local function probeVendor(itemID)
    if not C_Item or type(C_Item.GetItemInfo) ~= "function" then
        shape = "unavailable"
        return nil, true
    end
    local ok, first, _, _, _, _, _, _, _, _, _, eleventh = pcall(C_Item.GetItemInfo, itemID)
    if not ok then return nil, false end
    if type(first) == "table" then
        shape = "table"
        local price = first.sellPrice
        return (type(price) == "number" and price > 0) and price or nil, true
    end
    if first ~= nil then
        shape = "tuple"
        return (type(eleventh) == "number" and eleventh > 0) and eleventh or nil, true
    end
    -- The client has not cached this item yet. Ask again next time rather than remembering a
    -- missing price as a real one.
    return nil, false
end

--- Vendor sell price for one item, or nil. Cached once the client has answered.
function P.Vendor(itemID)
    if vendorCache[itemID] ~= nil then
        local value = vendorCache[itemID]
        return value ~= false and value or nil
    end
    local price, answered = probeVendor(itemID)
    price = ns.Restrictions.Safe(price)
    if answered then vendorCache[itemID] = price or false end
    return price
end

--- Market price for one item from the curated data, with its provenance.
function P.Market(itemID)
    local row = ns.Data.Consumables and ns.Data.Consumables[itemID]
    local price = row and row.marketCopper or nil
    if not price then return nil end
    local prov = row.prov and ns.Data.Prov[row.prov] or nil
    return price, {
        source = prov and prov.source or nil,
        source_url = prov and prov.source_url or nil,
        retrieved = prov and prov.retrieved or nil,
        confidence = prov and prov.confidence or nil,
    }
end

--- The best price available for one item.
-- Returns copper, kind (P.MARKET / P.VENDOR / P.UNPRICED) and the provenance of a market price.
-- A market price wins over a vendor price; a vendor price wins over nothing.
function P.Of(itemID)
    local market, prov = P.Market(itemID)
    if market then return market, P.MARKET, prov end
    local vendor = P.Vendor(itemID)
    if vendor then return vendor, P.VENDOR, nil end
    return nil, P.UNPRICED, nil
end

--- Value a bag of items. Returns a breakdown that keeps the two kinds of number apart and
--- names every item it could not price.
function P.Value(counts)
    local out = {
        marketValue = 0, vendorValue = 0,
        marketItems = 0, vendorItems = 0,
        unpriced = {}, unpricedItems = 0,
        retrieved = nil,
    }
    for itemID, count in pairs(counts or {}) do
        if count > 0 then
            local price, kind, prov = P.Of(itemID)
            if kind == P.MARKET then
                out.marketValue = out.marketValue + price * count
                out.marketItems = out.marketItems + count
                if prov and prov.retrieved then
                    -- Oldest retrieval date wins: it is the honest age of the figure shown.
                    if not out.retrieved or prov.retrieved < out.retrieved then
                        out.retrieved = prov.retrieved
                    end
                end
            elseif kind == P.VENDOR then
                out.vendorValue = out.vendorValue + price * count
                out.vendorItems = out.vendorItems + count
            else
                out.unpriced[#out.unpriced + 1] = itemID
                out.unpricedItems = out.unpricedItems + count
            end
        end
    end
    out.total = out.marketValue + out.vendorValue
    return out
end

--- Which item-info shape this client answered with, for /fc debug.
function P.Shape()
    return shape or "unprobed"
end

function P.Forget()
    vendorCache, shape = {}, nil
end
