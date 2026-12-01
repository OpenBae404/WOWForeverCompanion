local ADDON, ns = ...

-- Forever has no GetSpecialization. Talents are the retail Traits system with classic-shaped
-- trees (Enum.TraitConfigType.CamelotCombat), so a role has to be inferred from where the
-- points went. The inferred value is only a default; the user can pin one.

local R = {}
ns.Role = R

-- Which weight profile each class tree maps to, by the tree's order in the config.
-- Druid only for now: the other eight classes land in Phase 5 and report UNAVAILABLE.
-- Tree name -> role. A role, not a profile: the profile is then chosen by the character's
-- level from the ranges each source actually covers (Gear.ProfileFor).
R.TREE_ROLES = {
    [11] = { -- Druid
        ["Balance"] = "balance",
        ["Feral Combat"] = "feral-tank",
        ["Restoration"] = "restoration",
    },
}

-- Feral Combat covers bear tanking and cat damage, and the client gives no way to tell which
-- the player means: the deciding C_Traits node ids are unknown until dumped from a live
-- client. So a Feral druid is asked, and the answer is remembered. Default is the one the
-- tree's own ordering supports.
R.SPLIT_ROLES = {
    ["feral-tank"] = { "feral-tank", "feral-dps" },
}

-- Filled from a verified C_Traits dump; see API_COMPATIBILITY.md. Until then bear and cat are
-- distinguished by the user's choice, never by a guess.
R.FERAL_TANK_NODES = {}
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

--- Infer the character's role. Returns role, reason.
-- role is nil when nothing can be inferred. A user-pinned role always wins.
function R.Infer(char)
    local pinned = ns.db and ns.db.settings and ns.db.settings.pinnedRole
    if pinned then return pinned, "pinned by you" end

    -- Preferred path: measure the allocation node by node. Forever keeps all three specs in
    -- one tree and tree names are localised, so names are the last resort, not the first.
    local configID = ns.Talents and char and char.traits and char.traits.configID
    if ns.Talents and char and char.classID then
        -- Prefer the snapshot taken while reading was safe; never force a live read from the UI.
        -- Cached only. Role inference is called from the UI, and the UI must never trigger a
        -- live C_Traits read (review finding F024). The snapshot is taken by the scanner.
        local describe = ns.Talents.Cached(char.classID, configID)
        if describe then
            local choice = ns.db and ns.db.settings and ns.db.settings.roleChoice
            -- Feral covers cat and bear. When the deciding talents do not settle it,
            -- describe.role is nil, so this has to be checked on the SPEC, not the role
            -- (review finding F022: the old branch tested describe.role first and was
            -- therefore unreachable in exactly the ambiguous case it existed for).
            if describe.spec == "feral" and not describe.role then
                if choice == "feral-dps" or choice == "feral-tank" then
                    return choice, "Feral, side chosen by you"
                end
                -- Never silently default to tank: say it is undecided and ask.
                return nil, string.format("%s — pick one with /fc role feral-dps or feral-tank",
                    describe.roleReason or "Feral, cat and bear cannot be told apart")
            end
            if describe.role then
                return describe.role, describe.roleReason
            end
        end
    end

    local trees = char and char.traits and char.traits.trees
    if not trees or #trees == 0 then return nil, "talents not scanned yet" end

    local best, total = nil, 0
    for _, tree in ipairs(trees) do
        total = total + (tree.spent or 0)
        if not best or (tree.spent or 0) > (best.spent or 0) then best = tree end
    end
    if total == 0 then return nil, "no talent points spent yet" end

    local byClass = R.TREE_ROLES[char.classID]
    local role = byClass and byClass[best.name]
    if not role then
        return nil, string.format("no stat profile for the %s tree", tostring(best.name))
    end

    local choice = ns.db and ns.db.settings and ns.db.settings.roleChoice
    if R.SPLIT_ROLES[role] and choice then
        for _, option in ipairs(R.SPLIT_ROLES[role]) do
            if option == choice then
                return choice, string.format("%d of %d points in %s, %s chosen by you",
                    best.spent, total, best.name, choice)
            end
        end
    end

    return role, string.format("%d of %d points in %s", best.spent, total, best.name)
end

--- When the inferred role covers two play styles, the options the user can pick between.
function R.Options(role)
    return R.SPLIT_ROLES[role]
end
