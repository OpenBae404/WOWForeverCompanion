local ADDON, ns = ...

-- A read-only diagnostic that records the shape of the character's talent trees, so node ids
-- can be mapped to roles without guessing. Review finding F019: role inference was called
-- "blocked on a live dump" while no command existed to produce one.
--
-- It reads and writes nothing in the game. No talent is changed, no config is committed, no
-- protected call is made. It refuses to run while any addon restriction is active, and every
-- value passes the secret gate before it is stored.

local D = {}
ns.TalentDump = D

local function safe(value)
    return ns.Restrictions.Safe(value)
end

local function configID()
    if type(C_ClassTalents) == "table" and C_ClassTalents.GetActiveConfigID then
        local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
        if ok then return id end
    end
    return nil
end

local function call(namespace, fname, ...)
    if type(namespace) ~= "table" or type(namespace[fname]) ~= "function" then return nil end
    local ok, result = pcall(namespace[fname], ...)
    if not ok then return nil end
    return result
end

--- True only when every table field we are about to read is safe to read.
-- Review finding F020: the dump indexed and iterated API tables without checking their type
-- or their secrecy first.
local function readable(value)
    if type(value) ~= "table" then return false end
    if ns.Restrictions.IsSecret(value) then return false end
    return true
end

--- Iterate a list returned by an API, or nothing when it is not a readable list.
local function list(value)
    if not readable(value) then return function() return nil end end
    return ipairs(value)
end

--- Everything we can learn about one node without touching it.
local function readNode(config, nodeID, incomplete)
    local node = call(C_Traits, "GetNodeInfo", config, nodeID)
    if not readable(node) then
        incomplete[#incomplete + 1] = "node " .. tostring(nodeID) .. ": unreadable"
        return nil
    end

    local record = {
        nodeID = nodeID,
        posX = safe(node.posX),
        posY = safe(node.posY),
        activeRank = safe(node.activeRank),
        maxRanks = safe(node.maxRanks),
        ranksPurchased = safe(node.ranksPurchased),
        type = safe(node.type),
        subTreeID = safe(node.subTreeID),
        activeEntry = nil,
        entries = {},
    }

    if readable(node.activeEntry) then
        record.activeEntry = {
            entryID = safe(node.activeEntry.entryID),
            rank = safe(node.activeEntry.rank),
        }
    end

    if node.entryIDs ~= nil and not readable(node.entryIDs) then
        incomplete[#incomplete + 1] = "node " .. tostring(nodeID) .. ": entry list unreadable"
    end
    for _, entryID in list(node.entryIDs) do
        local entry = call(C_Traits, "GetEntryInfo", config, entryID)
        local item = { entryID = entryID }
        if readable(entry) then
            item.definitionID = safe(entry.definitionID)
            item.maxRanks = safe(entry.maxRanks)
            item.type = safe(entry.type)
            if item.definitionID then
                local def = call(C_Traits, "GetDefinitionInfo", item.definitionID)
                if readable(def) then
                    item.spellID = safe(def.spellID)
                    item.overrideName = safe(def.overrideName)
                    if item.spellID and C_Spell and C_Spell.GetSpellInfo then
                        local info = call(C_Spell, "GetSpellInfo", item.spellID)
                        if readable(info) then item.spellName = safe(info.name) end
                    end
                end
            end
        else
            incomplete[#incomplete + 1] = "entry " .. tostring(entryID) .. ": unreadable"
        end
        record.entries[#record.entries + 1] = item
    end
    return record
end

--- Collect the dump. Returns the table, or nil plus a reason.
function D.Collect()
    -- Refuse outright when we cannot even tell whether reading is safe. A diagnostic that
    -- guesses about secrecy is worse than no diagnostic (F020).
    if not ns.Restrictions.CanDetectSecrets() then
        return nil, "refused: this client cannot report whether a value is secret"
    end
    if not ns.Restrictions.CanDetectRestrictions() then
        return nil, "refused: this client cannot report its restriction state"
    end
    local active, kind = ns.Restrictions.AnyActive()
    if active then
        return nil, string.format("refused: the %s restriction is active", tostring(kind))
    end
    if type(C_Traits) ~= "table" then return nil, "C_Traits is not available on this client" end

    local config = configID()
    if not config then return nil, "no active talent configuration was returned" end

    local info = call(C_Traits, "GetConfigInfo", config)
    if not readable(info) then return nil, "GetConfigInfo returned nothing readable" end

    local incomplete = {}

    local char = ns.Char()
    local dump = {
        addon = ns.VERSION,
        collected = time(),
        clientBuild = select(2, GetBuildInfo()),
        interface = select(4, GetBuildInfo()),
        locale = GetLocale and GetLocale() or nil,
        classFile = char and char.classFile,
        classID = char and char.classID,
        level = char and char.level,
        configID = config,
        configType = safe(info.type),
        treeIDs = {},
        trees = {},
        traitConfigTypes = {},
        incomplete = incomplete,
    }

    if type(Enum) == "table" and readable(Enum.TraitConfigType) then
        for name, value in pairs(Enum.TraitConfigType) do
            dump.traitConfigTypes[name] = value
        end
    end

    if info.treeIDs ~= nil and not readable(info.treeIDs) then
        incomplete[#incomplete + 1] = "the tree list was unreadable"
    end
    for _, treeID in list(info.treeIDs) do
        dump.treeIDs[#dump.treeIDs + 1] = treeID
        local tree = { treeID = treeID, nodes = {}, currency = {} }

        local currencies = call(C_Traits, "GetTreeCurrencyInfo", config, treeID, false)
        for _, currency in list(currencies) do
            tree.currency[#tree.currency + 1] = {
                traitCurrencyID = safe(currency.traitCurrencyID),
                quantity = safe(currency.quantity),
                maxQuantity = safe(currency.maxQuantity),
                spent = safe(currency.spent),
                name = safe(currency.name),
            }
        end

        local treeInfo = call(C_Traits, "GetTreeInfo", config, treeID)
        if readable(treeInfo) then
            tree.name = safe(treeInfo.name)
            tree.gates = treeInfo.gates and #treeInfo.gates or nil
        end

        local nodeIDs = call(C_Traits, "GetTreeNodes", treeID)
        if nodeIDs ~= nil and not readable(nodeIDs) then
            incomplete[#incomplete + 1] = "tree " .. tostring(treeID) .. ": node list unreadable"
        end
        for _, nodeID in list(nodeIDs) do
            local node = readNode(config, nodeID, incomplete)
            if node then tree.nodes[#tree.nodes + 1] = node end
        end
        if #tree.nodes == 0 then
            incomplete[#incomplete + 1] = "tree " .. tostring(treeID) .. ": no nodes were read"
        end
        dump.trees[#dump.trees + 1] = tree
    end

    return ns.Restrictions.Scrub(dump)
end

--- A short label for a layout, so consecutive dumps do not overwrite one another.
local function autoLabel(dump)
    local best, bestSpent = nil, -1
    for _, tree in ipairs(dump.trees) do
        local spent = 0
        for _, node in ipairs(tree.nodes) do spent = spent + (node.activeRank or 0) end
        if spent > bestSpent then best, bestSpent = tree, spent end
    end
    return string.format("%s-%d", (best and best.name) or "layout", bestSpent)
end

--- A fingerprint of which nodes carry which rank, so an identical layout is recognised.
local function fingerprint(dump)
    local parts = {}
    for _, tree in ipairs(dump.trees) do
        for _, node in ipairs(tree.nodes) do
            if (node.activeRank or 0) > 0 then
                parts[#parts + 1] = string.format("%d:%d", node.nodeID, node.activeRank)
            end
        end
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

--- Collect and store. Returns a summary, or nil plus a reason.
-- Dumps accumulate in a keyed collection. A new layout never overwrites a previous one, and
-- re-dumping the same layout updates it in place rather than adding a duplicate (F020).
function D.Run(label)
    local dump, reason = D.Collect()
    if not dump then return nil, reason end

    ns.db.talentDumps = ns.db.talentDumps or {}
    dump.fingerprint = fingerprint(dump)
    dump.label = label and label ~= "" and label or autoLabel(dump)

    local replacedKey
    for key, existing in pairs(ns.db.talentDumps) do
        if existing.fingerprint == dump.fingerprint then replacedKey = key end
    end

    local key = replacedKey or dump.label
    if not replacedKey and ns.db.talentDumps[key] then
        -- Same label, different layout: keep both rather than lose one.
        local suffix = 2
        while ns.db.talentDumps[key .. "-" .. suffix] do suffix = suffix + 1 end
        key = key .. "-" .. suffix
    end
    ns.db.talentDumps[key] = dump

    -- The single-dump field is kept for older tooling, always pointing at the newest.
    ns.db.talentDump = dump

    local spent, nodes = 0, 0
    for _, tree in ipairs(dump.trees) do
        nodes = nodes + #tree.nodes
        for _, node in ipairs(tree.nodes) do spent = spent + (node.activeRank or 0) end
    end

    local stored = 0
    for _ in pairs(ns.db.talentDumps) do stored = stored + 1 end

    return {
        key = key,
        label = dump.label,
        replaced = replacedKey ~= nil,
        stored = stored,
        trees = #dump.trees,
        nodes = nodes,
        spent = spent,
        configID = dump.configID,
        configType = dump.configType,
        incomplete = #dump.incomplete,
    }
end

--- Labels of every layout collected so far.
function D.Stored()
    local out = {}
    for key, dump in pairs(ns.db.talentDumps or {}) do
        out[#out + 1] = { key = key, label = dump.label, collected = dump.collected }
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end
