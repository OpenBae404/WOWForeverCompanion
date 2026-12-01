local ADDON, ns = ...

-- Filter predicates for the gear planner. Pure logic, no frames, so they are unit-testable
-- and the presentation layer only has to render what they return.

local F = {}
ns.Filters = F

-- Acquisition kinds the dataset records, grouped the way a player thinks about them.
local KIND_GROUPS = {
    dungeon = { drop = true, container = true, object = true },
    quest = { quest = true },
    vendor = { vendor = true },
    crafted = { crafted = true },
}

local function kinds(itemID)
    local out = {}
    for _, ref in ipairs(ns.Data.ItemSources[itemID] or {}) do
        local shared = ns.Data.Sources[ref.s]
        if shared then out[shared.kind] = true end
    end
    return out
end
F.Kinds = kinds

--- Does any acquisition source fall in this group?
local function hasKindGroup(itemID, group)
    local wanted = KIND_GROUPS[group]
    if not wanted then return false end
    for kind in pairs(kinds(itemID)) do
        if wanted[kind] then return true end
    end
    return false
end

--- Reputation-gated items carry a required reputation on the item itself.
local function needsReputation(candidate)
    return candidate.item.reqRep ~= nil
end

F.DEFS = {
    { key = "all",       label = "ALL",        test = function() return true end },
    { key = "missing",   label = "MISSING",
      test = function(c) return not c.owned and not c.equipped end },
    { key = "owned",     label = "OWNED",
      test = function(c) return c.owned or c.equipped end },
    { key = "bags",      label = "IN_BAGS",    test = function(c) return c.ownedCount > 0 end },
    { key = "crafted",   label = "CRAFTED",
      test = function(c) return hasKindGroup(c.itemID, "crafted") end },
    { key = "dungeon",   label = "DUNGEON",
      test = function(c) return hasKindGroup(c.itemID, "dungeon") end },
    { key = "quest",     label = "QUEST",
      test = function(c) return hasKindGroup(c.itemID, "quest") end },
    { key = "vendor",    label = "VENDOR",
      test = function(c) return hasKindGroup(c.itemID, "vendor") end },
    { key = "reputation", label = "REPUTATION", test = needsReputation },
    { key = "confirmed", label = "CONFIRMED",
      test = function(c) return c.availability == "confirmed" end },
    { key = "future",    label = "FUTURE",
      test = function(c) return c.availability ~= "confirmed" end },
    { key = "blocked",   label = "BLOCKED",
      -- Routes this character cannot use at all: the other faction's, or another class's.
      test = function(c) return c.availability == "faction" or c.availability == "class" end },
    { key = "unverified", label = "UNVERIFIED",
      -- The exploratory view: a route exists in this phase, but eligibility is not confirmed.
      test = function(c) return c.availability == "unverified" end },
    { key = "forever",   label = "FOREVER_ONLY",
      test = function(c) return not c.classicDerived end },
    { key = "budget",    label = "BUDGET",
      -- Cheap to reach: a vendor, a quest or something crafted, and not a raid.
      test = function(c)
          if c.availability ~= "confirmed" then return false end
          return hasKindGroup(c.itemID, "vendor") or hasKindGroup(c.itemID, "quest")
              or hasKindGroup(c.itemID, "crafted")
      end },
}

F.ORDER = {}
F.BY_KEY = {}
for _, def in ipairs(F.DEFS) do
    F.ORDER[#F.ORDER + 1] = def.key
    F.BY_KEY[def.key] = def
end

--- Apply a filter key and a free-text search to a candidate list.
function F.Apply(candidates, filterKey, search)
    local def = F.BY_KEY[filterKey] or F.BY_KEY.all
    local needle = search and search ~= "" and search:lower() or nil
    local out = {}
    for _, candidate in ipairs(candidates or {}) do
        local keep = def.test(candidate)
        if keep and needle then
            local name = (candidate.item.name or ""):lower()
            keep = name:find(needle, 1, true) ~= nil
        end
        if keep then out[#out + 1] = candidate end
    end
    return out
end

--- Count how many candidates each filter would keep, for the filter bar's labels.
function F.Counts(candidates)
    local out = {}
    for _, def in ipairs(F.DEFS) do
        local n = 0
        for _, candidate in ipairs(candidates or {}) do
            if def.test(candidate) then n = n + 1 end
        end
        out[def.key] = n
    end
    return out
end
