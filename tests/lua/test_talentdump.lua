local ns, T, stub = ...
local D = ns.TalentDump

-- F019: role inference was called "blocked on a live dump" with no command to produce one.

stub.restricted = true
local refused, reason = D.Collect()
T.nilish(refused, "the dump refuses while a restriction is active")
T.ok(reason:find("restriction is active"), "and says which")
stub.restricted = false

local dump = D.Collect()
T.ok(dump ~= nil, "a dump is collected out of combat")
T.eq(dump.configID, 7, "it records the active config id")
T.eq(dump.configType, 4, "and the config type, which should be CamelotCombat")
T.eq(dump.traitConfigTypes.CamelotCombat, 4, "the enum is captured so the type can be read")
T.eq(#dump.treeIDs, 2, "every tree id is recorded")
T.eq(dump.treeIDs[1], 1089, "including the one the live client reported")
T.eq(dump.classFile, "DRUID", "the canonical class token is recorded, not the localised name")
T.eq(dump.classID, 11, "and the numeric class id")
T.ok(dump.clientBuild ~= nil, "the client build is recorded")
T.ok(dump.locale ~= nil, "and the locale, because node names are localised")

local tree = dump.trees[1]
T.eq(tree.treeID, 1089, "the first tree is the first id")
T.eq(#tree.nodes, 2, "its nodes are enumerated")
T.eq(#tree.currency, 1, "and its currency info")
T.eq(tree.currency[1].spent, 5, "which carries points spent")

local node = tree.nodes[1]
T.eq(node.nodeID, 5001, "a node records its id")
T.eq(node.activeRank, 5, "its active rank")
T.eq(node.maxRanks, 5, "its maximum rank")
T.ok(node.activeEntry ~= nil, "its active entry")
T.eq(node.activeEntry.entryID, 9001, "with the entry id")
T.eq(#node.entries, 1, "and every entry")
T.eq(node.entries[1].definitionID, 101, "resolved to a definition")
T.eq(node.entries[1].spellID, 1822, "and to a spell id, which is the stable identifier")
T.ok(node.entries[1].spellName ~= nil, "with a name for human reading")

-- An unspent node is still recorded: the mapping needs the whole tree, not only your picks.
T.eq(tree.nodes[2].activeRank, 0, "an unspent node is recorded with rank 0")

-- Run() stores it and summarises.
local summary = D.Run()
T.ok(summary ~= nil, "Run returns a summary")
T.eq(summary.trees, 2, "counting trees")
T.eq(summary.nodes, 3, "nodes")
T.eq(summary.spent, 8, "and points spent across them")
T.ok(ns.db.talentDump ~= nil, "and stores the dump in SavedVariables")
T.eq(ns.db.talentDump.configID, 7, "with the config id intact")

-- Nothing in the dump may be a secret value.
local function noSecrets(t, path)
    for key, value in pairs(t) do
        if ns.Restrictions.IsSecret(key) or ns.Restrictions.IsSecret(value) then
            return false, path .. "." .. tostring(key)
        end
        if type(value) == "table" then
            local ok, where = noSecrets(value, path .. "." .. tostring(key))
            if not ok then return false, where end
        end
    end
    return true
end
T.ok(noSecrets(ns.db.talentDump, "talentDump"), "no secret value reaches SavedVariables")

-- A client without C_Traits must fail closed, not invent a dump.
local realTraits = C_Traits
C_Traits = nil
local none, why = D.Collect()
T.nilish(none, "no C_Traits means no dump")
T.ok(why:find("not available"), "and it says so")
C_Traits = realTraits
