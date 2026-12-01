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

-- F020: incomplete reads are reported rather than silently dropped.
T.ok(type(dump.incomplete) == "table", "a dump carries a list of what it could not read")
T.eq(#dump.incomplete, 0, "and that list is empty on a healthy client")

-- Run() stores it and summarises.
ns.db.talentDumps = {}
local summary = D.Run("feral-cat")
T.ok(summary ~= nil, "Run returns a summary")
T.eq(summary.trees, 2, "counting trees")
T.eq(summary.nodes, 3, "nodes")
T.eq(summary.spent, 8, "and points spent across them")
T.eq(summary.label, "feral-cat", "the label given is used")
T.eq(summary.stored, 1, "one layout stored")
T.ok(ns.db.talentDump ~= nil, "the newest dump is still reachable for older tooling")
T.eq(ns.db.talentDump.configID, 7, "with the config id intact")

-- F020: a second dump must not silently overwrite the first.
local again = D.Run("feral-cat")
T.eq(again.replaced, true, "re-dumping the identical layout updates it in place")
T.eq(again.stored, 1, "and does not add a duplicate")

-- A different layout under the same label keeps both.
local realNodeInfo = C_Traits.GetNodeInfo
C_Traits.GetNodeInfo = function(config, nodeID)
    local node = realNodeInfo(config, nodeID)
    if node and nodeID == 5002 then
        local copy = {}
        for k, v in pairs(node) do copy[k] = v end
        copy.activeRank = 2   -- a different allocation: this is a different layout
        return copy
    end
    return node
end
local third = D.Run("feral-cat")
T.eq(third.replaced, false, "a different layout is not treated as the same one")
T.eq(third.stored, 2, "so both layouts are kept")
T.ok(third.key ~= "feral-cat", "under a distinct key")
C_Traits.GetNodeInfo = realNodeInfo

T.eq(#D.Stored(), 2, "both layouts are listed")

-- F020: refuse when secrecy or restriction detection is unavailable.
local realIsSecret = issecretvalue
issecretvalue = nil
local blind, blindWhy = D.Collect()
T.nilish(blind, "no dump when the client cannot report secrecy")
T.ok(blindWhy:find("secret"), "and it says so")
issecretvalue = realIsSecret

local realRestricted = C_RestrictedActions
C_RestrictedActions = nil
local unsure, unsureWhy = D.Collect()
T.nilish(unsure, "no dump when the restriction state cannot be read")
T.ok(unsureWhy:find("restriction state"), "and it says so")
C_RestrictedActions = realRestricted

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
T.ok(noSecrets(ns.db.talentDumps, "talentDumps"), "no secret value reaches SavedVariables")

-- An API that returns something unreadable must be reported, not skipped quietly.
local realTreeNodes = C_Traits.GetTreeNodes
C_Traits.GetTreeNodes = function() return "not a table" end
local partial = D.Collect()
T.ok(partial ~= nil, "an unreadable node list still produces a dump")
T.ok(#partial.incomplete > 0, "and the gap is recorded rather than passing as complete")
C_Traits.GetTreeNodes = realTreeNodes

-- A client without C_Traits must fail closed, not invent a dump.
local realTraits = C_Traits
C_Traits = nil
local none, why = D.Collect()
T.nilish(none, "no C_Traits means no dump")
T.ok(why:find("not available"), "and it says so")
C_Traits = realTraits
