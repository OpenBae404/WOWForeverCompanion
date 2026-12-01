local ADDON, ns = ...

-- Saved gear lists: the player's own pick per slot, per profile. Pure data handling, so it is
-- testable without the UI. Nothing here equips anything; a list is a plan, not an action.

local Lists = {}
ns.Lists = Lists

local function store()
    ns.db.lists = ns.db.lists or {}
    return ns.db.lists
end

local function slug(name)
    return (tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Every list name saved for a profile, sorted.
function Lists.Names(profileID)
    local byProfile = store()[profileID]
    if not byProfile then return {} end
    local out = {}
    for name in pairs(byProfile) do out[#out + 1] = name end
    table.sort(out)
    return out
end

function Lists.Get(profileID, name)
    local byProfile = store()[profileID]
    return byProfile and byProfile[slug(name)] or nil
end

--- Create or replace a list. Returns the list, or nil plus a reason.
function Lists.Save(profileID, name, picks)
    name = slug(name)
    if name == "" then return nil, "a list needs a name" end
    if not profileID then return nil, "no profile selected" end
    local byProfile = store()
    byProfile[profileID] = byProfile[profileID] or {}
    byProfile[profileID][name] = {
        picks = picks or {},
        saved = time and time() or 0,
        build = ns.Data.Manifest and ns.Data.Manifest.clientBuild,
    }
    return byProfile[profileID][name]
end

function Lists.Delete(profileID, name)
    local byProfile = store()[profileID]
    if not byProfile then return false end
    name = slug(name)
    if byProfile[name] == nil then return false end
    byProfile[name] = nil
    return true
end

--- Set one slot's pick inside a list, creating the list if needed.
function Lists.SetPick(profileID, name, slotID, itemID)
    local list = Lists.Get(profileID, name) or Lists.Save(profileID, name, {})
    if not list then return nil, "could not create the list" end
    list.picks[slotID] = itemID
    return list
end

function Lists.ClearPick(profileID, name, slotID)
    local list = Lists.Get(profileID, name)
    if not list then return false end
    list.picks[slotID] = nil
    return true
end

--- Build a list from the engine's own best pick per slot, so the player has a starting point.
function Lists.FromReport(rows)
    local picks = {}
    for _, row in ipairs(rows or {}) do
        local candidate = row.ownedUpgrade or row.acquire[1] or row.best
        if candidate then picks[row.slot.id] = candidate.itemID end
    end
    return picks
end

--- How far a character is through a saved list: owned or equipped versus total picks.
function Lists.Progress(list, char)
    local have, total, missing = 0, 0, {}
    for slotID, itemID in pairs(list and list.picks or {}) do
        total = total + 1
        local equipped = char.equipped and char.equipped[slotID] == itemID
        local inBags = char.bags and (char.bags[itemID] or 0) > 0
        if equipped or inBags then
            have = have + 1
        else
            missing[#missing + 1] = { slotID = slotID, itemID = itemID }
        end
    end
    table.sort(missing, function(a, b) return a.slotID < b.slotID end)
    return have, total, missing
end
