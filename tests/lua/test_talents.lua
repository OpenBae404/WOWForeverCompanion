local ns, T, stub = ...
local Talents = ns.Talents

-- Replay a REAL dump from the live client (sanitised) through the recognition code.
local fixture = assert(loadfile("tests/lua/fixture_talentdump.lua"))()

local tree = Talents.Tree(11)
T.ok(tree ~= nil, "the Druid tree is shipped")
T.eq(tree.treeID, 1089, "with the tree id the live client reported")
T.eq(tree.maxPoints, 51, "and the 51-point currency")
T.eq(tree.configType, 4, "and config type 4, CamelotCombat")
T.eq(ns.Util.Count(tree.nodes), 52, "all 52 nodes are mapped")

-- Forever puts all three specs in ONE tree, so the spec split must come from the nodes.
local perSpec = {}
for _, node in pairs(tree.nodes) do
    perSpec[node.spec] = (perSpec[node.spec] or 0) + 1
end
T.eq(perSpec.balance, 16, "16 Balance nodes, matching the published tree size")
T.eq(perSpec.feral, 20, "20 Feral nodes")
T.eq(perSpec.restoration, 16, "16 Restoration nodes")

-- Every node carries a stable identifier and a locale-independent name.
local bad = 0
for nodeID, node in pairs(tree.nodes) do
    if not node.spellID or not node.name or node.tier < 1 or node.tier > 7 then bad = bad + 1 end
    if tree.bySpell[node.spellID] ~= nodeID then bad = bad + 1 end
end
T.eq(bad, 0, "every node has a spell id, an English name, a sane tier, and a reverse lookup")

-- Point the stubbed C_Traits at the real fixture ------------------------------------------
local realNodes, realInfo = C_Traits.GetTreeNodes, C_Traits.GetNodeInfo
C_Traits.GetTreeNodes = function(treeID)
    if treeID ~= fixture.treeID then return {} end
    local out = {}
    for nodeID in pairs(fixture.nodes) do out[#out + 1] = tonumber(nodeID) end
    table.sort(out)
    return out
end
C_Traits.GetNodeInfo = function(_, nodeID)
    local node = fixture.nodes[tostring(nodeID)]
    if not node then return nil end
    return { activeRank = node.activeRank, maxRanks = node.maxRanks }
end

local spent, total, unmapped, why = Talents.Spent(11, fixture.configID)
T.ok(spent ~= nil, "points are read from the live tree: " .. tostring(why))
T.eq(total, 51, "51 points spent, as the client reported")
T.eq(unmapped, 0, "and every spent point landed on a mapped node")
T.eq(spent.restoration, 40, "40 in Restoration")
T.eq(spent.balance, 11, "11 in Balance")
T.eq(spent.feral, 0, "and none in Feral")

local dominant, points, margin = Talents.Dominant(spent)
T.eq(dominant, "restoration", "Restoration is dominant")
T.eq(points, 40, "with 40 points")
T.eq(margin, 29, "29 clear of the next tree")

local describe = Talents.Describe(11, fixture.configID)
T.ok(describe ~= nil, "the allocation is described")
T.eq(describe.role, "restoration", "and the role is measured as Restoration")
T.eq(describe.roleConfidence, "VERIFIED", "read from the tree, so verified")

-- The operator labelled this dump 'feral-cat'. The data says otherwise, and the code must
-- report what it measures rather than trusting the label.
T.eq(fixture.label, "feral-cat", "the fixture carries the operator's own label")
T.eq(Talents.LabelMatches(fixture.label, describe), false,
    "the label does not match the measured spec, and that mismatch is detectable")

-- Feral cat versus bear ----------------------------------------------------------------------
local ranks = Talents.NodeRanks(11, fixture.configID)
T.ok(ns.Util.Count(ranks) == 18, "18 nodes carry points in this layout")

local role, confidence, reason = Talents.FeralSide(11, ranks)
T.nilish(role, "with no Feral points, cat and bear cannot be told apart")
T.eq(confidence, "UNAVAILABLE", "and that is reported as unavailable, not guessed")
T.ok(reason ~= nil, "with a reason")

-- Synthesise a cat and a bear allocation from the published keystones.
local byName = {}
for nodeID, node in pairs(tree.nodes) do byName[node.name] = nodeID end
local cat = { [byName["Shifting Power"]] = 1, [byName["Predatory Discipline"]] = 1 }
role, confidence = Talents.FeralSide(11, cat)
T.eq(role, "feral-dps", "the cat keystones identify cat")
T.eq(confidence, "COMMUNITY_ESTIMATE",
    "at community confidence, because no Feral layout has been dumped yet")

local bear = { [byName["Natural Reaction"]] = 5, [byName["Lacerate"]] = 1,
               [byName["Feral Charge"]] = 1 }
T.eq(Talents.FeralSide(11, bear), "feral-tank", "the bear keystones identify bear")

-- A layout with neither must refuse rather than pick a side.
T.nilish(Talents.FeralSide(11, { [byName["Ferocity"]] = 5 }),
    "a Feral layout with no deciding talent is not forced into a side")

-- An unmapped node's points are counted but never attributed to a spec.
C_Traits.GetTreeNodes = function() return { 999999 } end
C_Traits.GetNodeInfo = function() return { activeRank = 7, maxRanks = 7 } end
local s2, t2, u2 = Talents.Spent(11, fixture.configID)
T.eq(t2, 7, "an unknown node's points are counted in the total")
T.eq(u2, 7, "and reported as unmapped")
T.eq(s2.feral, 0, "never silently attributed to a spec")

C_Traits.GetTreeNodes, C_Traits.GetNodeInfo = realNodes, realInfo

-- An unknown class must not be invented.
T.nilish(Talents.Tree(1), "no Warrior tree is shipped, because none has been observed")
T.nilish(Talents.Describe(1, 1), "and no allocation is described for it")
