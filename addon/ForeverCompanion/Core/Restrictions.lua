local ADDON, ns = ...

-- The single gate between the game's restricted values and this addon's logic.
--
-- On Forever current health and power are secret even out of combat, and auras, cooldowns and
-- unit stats go secret during any fight, including an open-world one. A secret value raises a
-- Lua error on arithmetic, comparison, length, table-key use or a boolean test, and is written
-- to SavedVariables as nil. So: nothing reaches logic or the database without passing here.

local R = {}
ns.Restrictions = R

local RESTRICTION_TYPES = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }

local function isSecret(value)
    -- issecretvalue is Forever/retail; guard so the module is testable off the client.
    if type(issecretvalue) ~= "function" then return false end
    return issecretvalue(value)
end
R.IsSecret = isSecret

--- Return the value when it is safe for logic, otherwise nil.
function R.Safe(value)
    if value == nil then return nil end
    if isSecret(value) then return nil end
    return value
end

--- True when any addon restriction is active right now.
-- Never inferred from InCombatLockdown(): the restriction state is its own thing.
function R.AnyActive()
    if type(C_RestrictedActions) ~= "table"
        or type(C_RestrictedActions.IsAddOnRestrictionActive) ~= "function"
        or type(Enum) ~= "table" or type(Enum.AddOnRestrictionType) ~= "table" then
        return false
    end
    for _, name in ipairs(RESTRICTION_TYPES) do
        local kind = Enum.AddOnRestrictionType[name]
        if kind and C_RestrictedActions.IsAddOnRestrictionActive(kind) then
            return true, name
        end
    end
    return false
end

--- True when it is safe to read character state for logic.
function R.CanScan()
    return not R.AnyActive()
end

--- Strip anything secret out of a table before it is written to SavedVariables.
function R.Scrub(t)
    local out = {}
    for key, value in pairs(t) do
        -- Secret-ness is tested before type: a secret can itself be a table
        -- (issecrettable), so recursing first would walk straight into one.
        if not isSecret(key) and not isSecret(value) then
            if type(value) == "table" then
                out[key] = R.Scrub(value)
            else
                out[key] = value
            end
        end
    end
    return out
end
