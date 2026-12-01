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

--- True only when a live C_Traits read is safe right now.
-- Review finding F021: Spent/NodeRanks/Describe called the API directly without the
-- restriction gate, and used GetNodeInfo's result without validating it.
function T.CanReadLive()
    if not ns.Restrictions.CanDetectSecrets() then
        return false, "this client cannot report whether a value is secret"
    end
    if not ns.Restrictions.CanDetectRestrictions() then
        return false, "this client cannot report its restriction state"
    end
    local active, kind = ns.Restrictions.AnyActive()
    if active then
        return false, string.format("the %s restriction is active", tostring(kind))
    end
    if type(C_Traits) ~= "table" then return false, "C_Traits is unavailable" end
    return true
end

local function readable(value)
    return type(value) == "table" and not ns.Restrictions.IsSecret(value)
end

--- A node's active rank, or nil when it cannot be read safely.
local function nodeRank(configID, nodeID)
    if type(nodeID) ~= "number" then return nil end
    if type(C_Traits.GetNodeInfo) ~= "function" then return nil end
    local ok, info = pcall(C_Traits.GetNodeInfo, configID, nodeID)
    if not ok or not readable(info) then return nil end
    local rank = ns.Restrictions.Safe(info.activeRank)
    if type(rank) ~= "number" then return nil end
    return rank
end

--- The tree's node ids, or nil when the list cannot be read safely.
local function treeNodes(treeID)
    if type(C_Traits.GetTreeNodes) ~= "function" then return nil end
    local ok, nodes = pcall(C_Traits.GetTreeNodes, treeID)
    if not ok or not readable(nodes) then return nil end
    return nodes
end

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
    local allowed, why = T.CanReadLive()
    if not allowed then return nil, 0, 0, why end

    local spent, total, unmapped, unreadable = {}, 0, 0, 0
    for _, spec in ipairs(tree.specs) do spent[spec] = 0 end

    local nodes = treeNodes(tree.treeID)
    if not nodes then return nil, 0, 0, "the tree's node list could not be read" end

    for _, nodeID in ipairs(nodes) do
        local rank = nodeRank(configID, nodeID)
        if rank == nil then unreadable = unreadable + 1 end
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
    return spent, total, unmapped, nil, unreadable
end

--- Which spec holds the most points, and by how much.
--- The spec with the most points. Returns nil on a tie: picking one arbitrarily would be a
--- guess dressed as a measurement (review finding F024).
function T.Dominant(spent)
    local ordered = {}
    for spec, points in pairs(spent or {}) do
        ordered[#ordered + 1] = { spec = spec, points = points }
    end
    table.sort(ordered, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        return a.spec < b.spec
    end)
    local best = ordered[1]
    if not best or best.points <= 0 then return nil, 0, 0, "no talent points spent" end
    local second = ordered[2] and ordered[2].points or 0
    if best.points == second then
        return nil, best.points, 0, string.format(
            "%d points in two trees at once, so no tree is dominant", best.points)
    end
    return best.spec, best.points, best.points - second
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
    if not tree then return {} end
    if not T.CanReadLive() then return {} end
    local out = {}
    local nodes = treeNodes(tree.treeID)
    if not nodes then return out end
    for _, nodeID in ipairs(nodes) do
        local rank = nodeRank(configID, nodeID)
        if rank and rank > 0 then out[nodeID] = rank end
    end
    return out
end

-- A snapshot taken while reading was safe, so the UI never triggers a live read. Refreshed
-- on a scan and whenever the active configuration changes.
function T.Snapshot(classID, configID)
    local describe, why = T.Describe(classID, configID)
    if describe then
        ns.db.talentSnapshot = {
            classID = classID, configID = configID, at = time(), describe = describe,
        }
        return describe
    end
    return nil, why
end

--- The cached snapshot, when it still matches this character and configuration.
function T.Cached(classID, configID)
    local snap = ns.db and ns.db.talentSnapshot
    if not snap then return nil end
    if snap.classID ~= classID then return nil end
    if configID and snap.configID ~= configID then return nil end
    return snap.describe
end

--- Invalidate the snapshot. Called when the active configuration changes, which is how a
--- dual-spec switch reaches us.
function T.Invalidate()
    if ns.db then ns.db.talentSnapshot = nil end
end

--- Describe what the character has actually spent, measured rather than labelled.
-- Returns { spec, points, spent, total, unmapped, role, roleConfidence, roleReason } or nil.
function T.Describe(classID, configID)
    local spent, total, unmapped, why, unreadable = T.Spent(classID, configID)
    if not spent then return nil, why end
    local dominant, points, margin, tieReason = T.Dominant(spent)
    if not dominant then return nil, tieReason or "no talent points spent" end

    local result = {
        spec = dominant, points = points, margin = margin,
        spent = spent, total = total, unmapped = unmapped,
        unreadable = unreadable or 0,
        -- Carried so the tree view can render without a live read.
        nodeRanks = T.NodeRanks(classID, configID),
    }
    if dominant == "feral" then
        local role, confidence, reason =
            T.FeralSide(classID, T.NodeRanks(classID, configID))
        result.role = role
        result.roleConfidence = confidence
        result.roleReason = reason
    else
        result.role = dominant == "balance" and "balance" or "restoration"
        result.roleReason = string.format("%d of %d points in %s", points, total, dominant)
        if (unreadable or 0) > 0 then
            -- Nodes the client would not let us read could hold points anywhere.
            result.roleConfidence = "UNVERIFIED"
            result.roleReason = result.roleReason ..
                string.format(", but %d node(s) could not be read", unreadable)
        elseif unmapped > 0 then
            -- Points on nodes we do not know could belong to any spec.
            result.roleConfidence = "UNVERIFIED"
            result.roleReason = result.roleReason ..
                string.format(", but %d point(s) sit on nodes this data does not know", unmapped)
        elseif margin == 0 then
            result.roleConfidence = "UNVERIFIED"
            result.roleReason = result.roleReason .. ", tied with another tree"
        else
            result.roleConfidence = "VERIFIED"
        end
    end
    return result
end

--- Compare a spent allocation against a stored dump's label, so a mislabelled layout shows.
-- Labels people actually type, mapped to the role ids the engine uses.
T.LABEL_ALIASES = {
    ["feral-cat"] = "feral-dps", ["cat"] = "feral-dps", ["feral"] = "feral-dps",
    ["feral-bear"] = "feral-tank", ["bear"] = "feral-tank", ["tank"] = "feral-tank",
    ["resto"] = "restoration", ["heal"] = "restoration", ["healer"] = "restoration",
    ["moonkin"] = "balance", ["boomkin"] = "balance", ["owl"] = "balance",
}

function T.NormaliseLabel(label)
    if not label then return nil end
    local lower = label:lower()
    if T.LABEL_ALIASES[lower] then return T.LABEL_ALIASES[lower] end
    for alias, role in pairs(T.LABEL_ALIASES) do
        if lower:find(alias, 1, true) then return role end
    end
    return lower
end

--- Does an operator label agree with the measured role? nil when it cannot be judged.
function T.LabelMatches(label, describe)
    if not label or not describe or not describe.role then return nil end
    return T.NormaliseLabel(label) == describe.role
end
