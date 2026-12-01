local ADDON, ns = ...

-- Forever has no GetSpecialization. Talents are the retail Traits system with classic-shaped
-- trees (Enum.TraitConfigType.CamelotCombat), so a role has to be inferred from where the
-- points went. The inferred value is only a default; the user can pin one.

local R = {}
ns.Role = R

-- Which weight profile each class tree maps to, by the tree's order in the config.
-- Druid only for now: the other eight classes land in Phase 5 and report UNAVAILABLE.
R.TREE_PROFILES = {
    [11] = { -- Druid
        ["Balance"] = "druid-balance",
        ["Feral Combat"] = "druid-feral-tank",
        ["Restoration"] = "druid-restoration",
    },
}

-- A dominant Feral tree still leaves bear-vs-cat open. These nodes decide it when present.
-- Node ids are UNKNOWN until read from a live client, so the refinement is inert until then
-- and the addon says "Feral" rather than guessing a side.
R.FERAL_TANK_NODES = {}   -- filled from a verified C_Traits dump; see API_COMPATIBILITY.md
R.FERAL_DPS_NODES = {}

local function activeConfigID()
    if type(C_ClassTalents) == "table" and C_ClassTalents.GetActiveConfigID then
        return C_ClassTalents.GetActiveConfigID()
    end
    return nil
end

--- Read spent points per tree. Returns a table of {name, treeID, spent} or nil when the
--- Traits API is unavailable or every value came back secret.
function R.ReadTrees()
    if type(C_Traits) ~= "table" then return nil, "C_Traits unavailable" end
    local configID = activeConfigID()
    if not configID then return nil, "no active talent config" end

    local info = C_Traits.GetConfigInfo and C_Traits.GetConfigInfo(configID)
    if not info or not info.treeIDs then return nil, "no tree ids" end

    local safe = ns.Restrictions.Safe
    local out = {}
    for _, treeID in ipairs(info.treeIDs) do
        local spent = 0
        local nodes = C_Traits.GetTreeNodes and C_Traits.GetTreeNodes(treeID) or {}
        for _, nodeID in ipairs(nodes) do
            local node = C_Traits.GetNodeInfo and C_Traits.GetNodeInfo(configID, nodeID)
            local rank = node and safe(node.activeRank)
            if rank then spent = spent + rank end
        end
        local currency = C_Traits.GetTreeCurrencyInfo
            and C_Traits.GetTreeCurrencyInfo(configID, treeID, false)
        local name = (currency and currency[1] and currency[1].name)
            or (C_Traits.GetTreeInfo and (C_Traits.GetTreeInfo(configID, treeID) or {}).name)
            or tostring(treeID)
        out[#out + 1] = { name = name, treeID = treeID, spent = spent }
    end
    return out
end

--- Infer the weight-profile id for a character profile.
-- Returns profileID, reason. profileID is nil when nothing can be inferred.
function R.Infer(char)
    local pinned = ns.db and ns.db.settings and ns.db.settings.pinnedRole
    if pinned then return pinned, "pinned by you" end

    local trees = char and char.traits and char.traits.trees
    if not trees or #trees == 0 then return nil, "talents not scanned yet" end

    local best, total = nil, 0
    for _, tree in ipairs(trees) do
        total = total + (tree.spent or 0)
        if not best or (tree.spent or 0) > (best.spent or 0) then best = tree end
    end
    if total == 0 then return nil, "no talent points spent yet" end

    local byClass = R.TREE_PROFILES[char.classID]
    local profileID = byClass and byClass[best.name]
    if not profileID then
        return nil, string.format("no weight profile for the %s tree", tostring(best.name))
    end
    return profileID, string.format("%d of %d points in %s", best.spent, total, best.name)
end
