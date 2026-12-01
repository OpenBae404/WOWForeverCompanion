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

--- Everything we can learn about one node without touching it.
local function readNode(config, nodeID)
    local node = call(C_Traits, "GetNodeInfo", config, nodeID)
    if type(node) ~= "table" then return nil end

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

    if type(node.activeEntry) == "table" then
        record.activeEntry = {
            entryID = safe(node.activeEntry.entryID),
            rank = safe(node.activeEntry.rank),
        }
    end

    for _, entryID in ipairs(node.entryIDs or {}) do
        local entry = call(C_Traits, "GetEntryInfo", config, entryID)
        local item = { entryID = entryID }
        if type(entry) == "table" then
            item.definitionID = safe(entry.definitionID)
            item.maxRanks = safe(entry.maxRanks)
            item.type = safe(entry.type)
            if item.definitionID then
                local def = call(C_Traits, "GetDefinitionInfo", item.definitionID)
                if type(def) == "table" then
                    item.spellID = safe(def.spellID)
                    item.overrideName = safe(def.overrideName)
                    if item.spellID and C_Spell and C_Spell.GetSpellInfo then
                        local info = call(C_Spell, "GetSpellInfo", item.spellID)
                        if type(info) == "table" then item.spellName = safe(info.name) end
                    end
                end
            end
        end
        record.entries[#record.entries + 1] = item
    end
    return record
end

--- Collect the dump. Returns the table, or nil plus a reason.
function D.Collect()
    local active, kind = ns.Restrictions.AnyActive()
    if active then
        return nil, string.format("refused: the %s restriction is active", tostring(kind))
    end
    if type(C_Traits) ~= "table" then return nil, "C_Traits is not available on this client" end

    local config = configID()
    if not config then return nil, "no active talent configuration was returned" end

    local info = call(C_Traits, "GetConfigInfo", config)
    if type(info) ~= "table" then return nil, "GetConfigInfo returned nothing" end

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
    }

    if type(Enum) == "table" and type(Enum.TraitConfigType) == "table" then
        for name, value in pairs(Enum.TraitConfigType) do
            dump.traitConfigTypes[name] = value
        end
    end

    for _, treeID in ipairs(info.treeIDs or {}) do
        dump.treeIDs[#dump.treeIDs + 1] = treeID
        local tree = { treeID = treeID, nodes = {}, currency = {} }

        local currencies = call(C_Traits, "GetTreeCurrencyInfo", config, treeID, false)
        for _, currency in ipairs(currencies or {}) do
            tree.currency[#tree.currency + 1] = {
                traitCurrencyID = safe(currency.traitCurrencyID),
                quantity = safe(currency.quantity),
                maxQuantity = safe(currency.maxQuantity),
                spent = safe(currency.spent),
                name = safe(currency.name),
            }
        end

        local treeInfo = call(C_Traits, "GetTreeInfo", config, treeID)
        if type(treeInfo) == "table" then
            tree.name = safe(treeInfo.name)
            tree.gates = treeInfo.gates and #treeInfo.gates or nil
        end

        for _, nodeID in ipairs(call(C_Traits, "GetTreeNodes", treeID) or {}) do
            local node = readNode(config, nodeID)
            if node then tree.nodes[#tree.nodes + 1] = node end
        end
        dump.trees[#dump.trees + 1] = tree
    end

    return ns.Restrictions.Scrub(dump)
end

--- Collect and store. Returns a one-line summary, or nil plus a reason.
function D.Run()
    local dump, reason = D.Collect()
    if not dump then return nil, reason end
    ns.db.talentDump = dump

    local spent, nodes = 0, 0
    for _, tree in ipairs(dump.trees) do
        nodes = nodes + #tree.nodes
        for _, node in ipairs(tree.nodes) do
            spent = spent + (node.activeRank or 0)
        end
    end
    return {
        trees = #dump.trees,
        nodes = nodes,
        spent = spent,
        configID = dump.configID,
        configType = dump.configType,
    }
end
