local ADDON, ns = ...

-- Locale-independent talent recognition.
--
-- Forever puts all three Druid specs in ONE Traits tree: the live dump showed 1 tree, 52
-- nodes and a 51-point currency. So a role can never be read from a tree name — and names are
-- localised anyway, which is what broke proficiency lookups in F012. Node id and spell id are
-- the stable identifiers, and `Data/Talents.lua` carries the spec grouping read from the
-- node's own x position.

local T = {}
ns.Talents = T

function T.Tree(classID)
    return ns.Data.Talents and ns.Data.Talents[classID] or nil
end

function T.Node(classID, nodeID)
    local tree = T.Tree(classID)
    return tree and tree.nodes[nodeID] or nil
end

--- Read the character's spent points per spec, straight from C_Traits.
-- Returns { balance = n, feral = n, restoration = n }, total, unmapped.
-- `unmapped` counts points on nodes the data does not know, so a partial map is visible
-- rather than silently skewing the result.
function T.Spent(classID, configID)
    local tree = T.Tree(classID)
    if not tree then return nil, 0, 0, "no talent data for this class" end
    if type(C_Traits) ~= "table" then return nil, 0, 0, "C_Traits unavailable" end

    local spent, total, unmapped = {}, 0, 0
    for _, spec in ipairs(tree.specs) do spent[spec] = 0 end

    local nodes = C_Traits.GetTreeNodes and C_Traits.GetTreeNodes(tree.treeID)
    if type(nodes) ~= "table" or ns.Restrictions.IsSecret(nodes) then
        return nil, 0, 0, "the tree's node list could not be read"
    end

    for _, nodeID in ipairs(nodes) do
        local info = C_Traits.GetNodeInfo and C_Traits.GetNodeInfo(configID, nodeID)
        local rank = info and ns.Restrictions.Safe(info.activeRank) or nil
        if rank and rank > 0 then
            local known = tree.nodes[nodeID]
            if known then
                spent[known.spec] = (spent[known.spec] or 0) + rank
            else
                unmapped = unmapped + rank
            end
            total = total + rank
        end
    end
    return spent, total, unmapped
end

--- Which spec holds the most points, and by how much.
function T.Dominant(spent)
    local best, bestPoints, second = nil, -1, 0
    for spec, points in pairs(spent or {}) do
        if points > bestPoints then
            second = bestPoints >= 0 and bestPoints or 0
            best, bestPoints = spec, points
        elseif points > second then
            second = points
        end
    end
    if not best or bestPoints <= 0 then return nil, 0, 0 end
    return best, bestPoints, bestPoints - second
end

--- Which talents of a keystone set the character actually has.
local function keystoneHits(classID, spent, nodeRanks, role)
    local keystone = ns.Data.TalentKeystones and ns.Data.TalentKeystones[role]
    local tree = T.Tree(classID)
    if not keystone or not tree then return 0, 0 end
    local hits, total = 0, #keystone.names
    for _, name in ipairs(keystone.names) do
        for nodeID, node in pairs(tree.nodes) do
            if node.name == name and (nodeRanks[nodeID] or 0) > 0 then hits = hits + 1 end
        end
    end
    return hits, total
end

--- Split a Feral allocation into cat or bear using the published keystones.
-- Returns role, confidence, reason. Confidence is never better than the keystone data, which
-- comes from published builds rather than an observed dump.
function T.FeralSide(classID, nodeRanks)
    local dps, dpsTotal = keystoneHits(classID, nil, nodeRanks, "feral-dps")
    local tank, tankTotal = keystoneHits(classID, nil, nodeRanks, "feral-tank")
    if dpsTotal == 0 and tankTotal == 0 then
        return nil, "UNAVAILABLE", "no keystone data"
    end
    if dps == 0 and tank == 0 then
        return nil, "UNAVAILABLE", "none of the deciding talents is taken"
    end
    if dps > tank then
        return "feral-dps", "COMMUNITY_ESTIMATE",
            string.format("%d of %d cat keystones taken, %d of %d bear", dps, dpsTotal,
                tank, tankTotal)
    end
    if tank > dps then
        return "feral-tank", "COMMUNITY_ESTIMATE",
            string.format("%d of %d bear keystones taken, %d of %d cat", tank, tankTotal,
                dps, dpsTotal)
    end
    return nil, "UNAVAILABLE", "the deciding talents are evenly split"
end

--- Rank per node for a character, read live.
function T.NodeRanks(classID, configID)
    local tree = T.Tree(classID)
    if not tree or type(C_Traits) ~= "table" then return {} end
    local out = {}
    local nodes = C_Traits.GetTreeNodes and C_Traits.GetTreeNodes(tree.treeID)
    if type(nodes) ~= "table" or ns.Restrictions.IsSecret(nodes) then return out end
    for _, nodeID in ipairs(nodes) do
        local info = C_Traits.GetNodeInfo and C_Traits.GetNodeInfo(configID, nodeID)
        local rank = info and ns.Restrictions.Safe(info.activeRank) or nil
        if rank and rank > 0 then out[nodeID] = rank end
    end
    return out
end

--- Describe what the character has actually spent, measured rather than labelled.
-- Returns { spec, points, spent, total, unmapped, role, roleConfidence, roleReason } or nil.
function T.Describe(classID, configID)
    local spent, total, unmapped, why = T.Spent(classID, configID)
    if not spent then return nil, why end
    local dominant, points, margin = T.Dominant(spent)
    if not dominant then return nil, "no talent points spent" end

    local result = {
        spec = dominant, points = points, margin = margin,
        spent = spent, total = total, unmapped = unmapped,
    }
    if dominant == "feral" then
        local role, confidence, reason =
            T.FeralSide(classID, T.NodeRanks(classID, configID))
        result.role = role
        result.roleConfidence = confidence
        result.roleReason = reason
    else
        result.role = dominant == "balance" and "balance" or "restoration"
        result.roleConfidence = "VERIFIED"
        result.roleReason = string.format("%d of %d points in %s", points, total, dominant)
    end
    return result
end

--- Compare a spent allocation against a stored dump's label, so a mislabelled layout shows.
function T.LabelMatches(label, describe)
    if not label or not describe or not describe.role then return nil end
    return label:lower():find(describe.role, 1, true) ~= nil
end
