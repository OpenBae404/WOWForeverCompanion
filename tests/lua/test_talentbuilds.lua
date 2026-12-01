local ns, T = ...

-- The published builds must reconcile with the tree read off the live client.
local tree = ns.Talents.Tree(11)
local names = {}
for _, node in pairs(tree.nodes) do names[node.name] = node end

local roles = 0
for role, build in pairs(ns.Data.TalentBuilds or {}) do
    roles = roles + 1
    local total = 0
    for name, rank in pairs(build.points) do
        local node = names[name]
        T.ok(node ~= nil, build.name .. ": '" .. name .. "' is a talent in the live tree")
        if node then
            T.ok(rank <= node.maxRanks,
                build.name .. ": " .. name .. " is within its maximum")
        end
        total = total + rank
    end
    T.eq(total, tree.maxPoints, build.name .. " spends exactly the tree's point budget")
    T.ok(build.purpose ~= nil, build.name .. " states its purpose")
    local prov = ns.Data.Prov[build.prov]
    T.ok(prov ~= nil and prov.source_url:find("^http"), build.name .. " cites a URL")
    T.eq(prov.confidence, "COMMUNITY_ESTIMATE",
        build.name .. " is a community estimate, because the source says it was planned from "
        .. "client data and never played at 60")
    T.ok(build.caveat:find("never playable"), build.name .. " carries the source's own caveat")
end
T.eq(roles, 4, "a build is published for each of the four Druid roles")

-- Every role the gear engine knows should have a build, or the talent view has nothing to show.
for _, role in ipairs({ "balance", "feral-dps", "feral-tank", "restoration" }) do
    T.ok(ns.Data.TalentBuilds[role] ~= nil, role .. " has a published build")
end
