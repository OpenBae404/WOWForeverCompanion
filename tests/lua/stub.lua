-- Minimal stand-in for the parts of the WoW API the engine touches, so scoring, filtering
-- and role inference are testable outside the client. Anything not stubbed here is something
-- the engine must not call at file scope.

local stub = {}

local frames = {}
function CreateFrame()
    local frame = {
        events = {},
        RegisterEvent = function(self, e) self.events[e] = true end,
        UnregisterEvent = function(self, e) self.events[e] = nil end,
        SetScript = function(self, name, fn) self[name] = fn end,
        GetScript = function(self, name) return self[name] end,
    }
    frames[#frames + 1] = frame
    return frame
end
stub.frames = frames

WOW_PROJECT_CAMELOT = 18
WOW_PROJECT_ID = 18

C_AddOns = { GetAddOnMetadata = function() return "0.1.0" end }

-- Secret values: a table carrying a marker, exactly as the real thing cannot be inspected.
local SECRET = {}
function stub.secret(value) return setmetatable({ __secret = value }, SECRET) end
function issecretvalue(v) return type(v) == "table" and getmetatable(v) == SECRET end

C_RestrictedActions = { IsAddOnRestrictionActive = function() return stub.restricted or false end }
Enum = { AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2,
                                 PvPMatch = 3, Map = 4, Chat = 5 } }

function UnitGUID() return "Player-1-ABCDEF01" end
function UnitName() return "Tester", "Oakenheart" end
-- The first return is LOCALISED. The stub defaults to the German female form, which is
-- exactly what broke proficiency checks on the first live test (review finding F012).
stub.localisedClass = "Druidin"
function UnitClass() return stub.localisedClass, "DRUID", 11 end
function UnitRace() return "Tauren", "Tauren" end
function UnitFactionGroup() return "Horde" end
function UnitLevel() return stub.level or 29 end
function GetBuildInfo() return "1.60.1", "71139", "2026-11-30", 16001 end
function GetMoney() return 123456 end
function GetInventoryItemID(_, slot) return stub.equipped and stub.equipped[slot] end
function time() return 1764547200 end

NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemInfo = function() return nil end,
}
C_TradeSkillUI = {
    -- Enumerates every skill line the client knows, learned or not, including internal ones.
    GetAllProfessionTradeSkillLines = function()
        return { 171, 164, 999, 998 }
    end,
    GetProfessionInfoBySkillLineID = function(id)
        local names = { [171] = "Alchemy", [164] = "Blacksmithing",
                        [999] = "Test Profession [DNT]", [998] = "zzOldTailoring" }
        return { professionName = names[id], skillLevel = 0, maxSkillLevel = 0 }
    end,
}

-- The retail API: only the player's own professions.
stub.professions = { 171, nil, nil, 356, 185 }
function GetProfessions() return unpack(stub.professions, 1, 5) end
function GetProfessionInfo(index)
    local rows = {
        [171] = { "Alchemy", nil, 300, 300, 0, 0, 171 },
        [356] = { "Fishing", nil, 150, 300, 0, 0, 356 },
        [185] = { "Cooking", nil, 225, 300, 0, 0, 185 },
        [999] = { "Test Profession [DNT]", nil, 0, 0, 0, 0, 999 },
    }
    local r = rows[index]
    if not r then return nil end
    return r[1], r[2], r[3], r[4], r[5], r[6], r[7]
end
C_Reputation = {}
C_Traits = nil
C_ClassTalents = nil

-- The client's print goes to the chat frame. Keep the real one so the runner can report,
-- and record what the addon said so a test can assert on it.
local realPrint = print
stub.printed = {}
function print(...)
    stub.printed[#stub.printed + 1] = (...)
    realPrint(...)
end

return stub
