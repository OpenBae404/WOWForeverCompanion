local ADDON, ns = ...

-- The single gate between the game's restricted values and this addon's logic.
--
-- On Forever current health and power are secret even out of combat, and auras, cooldowns and
-- unit stats go secret during any fight, including an open-world one. A secret value raises a
-- Lua error on arithmetic, comparison, length, table-key use or a boolean test, and is written
-- to SavedVariables as nil. So nothing reaches logic or the database without passing here.
--
-- FAIL CLOSED. If the addon cannot determine whether a value is secret, or whether a
-- restriction is active, it assumes the restricting answer and does less. Account safety
-- outranks features: a missing API is a reason to stop, never a reason to proceed.

local R = {}
ns.Restrictions = R

local RESTRICTION_TYPES = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }

--- Can secrecy be determined on this client at all?
function R.CanDetectSecrets()
    return type(issecretvalue) == "function"
end

--- Can the restriction state be determined on this client at all?
function R.CanDetectRestrictions()
    return type(C_RestrictedActions) == "table"
        and type(C_RestrictedActions.IsAddOnRestrictionActive) == "function"
        and type(Enum) == "table"
        and type(Enum.AddOnRestrictionType) == "table"
end

--- True when the value must be treated as secret.
-- With no way to ask, every value is treated as secret.
function R.IsSecret(value)
    if not R.CanDetectSecrets() then return true end
    if issecretvalue(value) then return true end
    if type(issecrettable) == "function" and type(value) == "table" and issecrettable(value) then
        return true
    end
    return false
end

--- Return the value when it is safe for logic, otherwise nil.
function R.Safe(value)
    if value == nil then return nil end
    if R.IsSecret(value) then return nil end
    return value
end

--- True when any addon restriction is active right now.
-- Never inferred from InCombatLockdown(): the restriction state is its own thing. When it
-- cannot be read, the answer is "restricted".
function R.AnyActive()
    if not R.CanDetectRestrictions() then
        return true, "undeterminable"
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
        -- Secrecy is tested before type: a secret can itself be a table (issecrettable),
        -- so recursing first would walk straight into one.
        if not R.IsSecret(key) and not R.IsSecret(value) then
            if type(value) == "table" then
                out[key] = R.Scrub(value)
            else
                out[key] = value
            end
        end
    end
    return out
end

--- One line describing the gate's state, for /fc debug and the diagnostics export.
function R.Describe()
    local active, kind = R.AnyActive()
    return string.format(
        "secrets detectable=%s, restrictions detectable=%s, active=%s (%s)",
        tostring(R.CanDetectSecrets()), tostring(R.CanDetectRestrictions()),
        tostring(active), tostring(kind))
end
