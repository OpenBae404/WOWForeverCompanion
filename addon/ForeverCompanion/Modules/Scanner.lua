local ADDON, ns = ...

-- Reads the character into a profile. Out of combat only, and never stores a secret value.

local S = {}
ns.Scanner = S

local pending = false
local gate = CreateFrame("Frame")

local function readEquipped()
    local out = {}
    for _, slot in ipairs(ns.Util.SLOTS) do
        local id = GetInventoryItemID("player", slot.id)
        id = ns.Restrictions.Safe(id)
        if id then out[slot.id] = id end
    end
    return out
end

--- Bag contents as itemID -> count. Public so the session ledger can take its own reading
--- without waiting for the next full scan (review finding RC1-P1-1).
--- Returns the table and a partial flag; the flag is true when C_Container is unavailable.
function S.ReadBags()
    local out = {}
    if type(C_Container) ~= "table" then return out, true end
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4
    for bag = 0, last do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and ns.Restrictions.Safe(info.itemID)
            if id then
                local count = ns.Restrictions.Safe(info.stackCount) or 1
                out[id] = (out[id] or 0) + count
            end
        end
    end
    return out, false
end

local readBags = S.ReadBags

-- Skill lines the client exposes but no player has learned: internal and test entries.
local PROFESSION_NAME_BLOCKLIST = { "%[DNT%]", "^Test ", " Test$", "^zzOld", "Deprecated" }

local function looksInternal(name)
    if not name or name == "" then return true end
    for _, pattern in ipairs(PROFESSION_NAME_BLOCKLIST) do
        if name:find(pattern) then return true end
    end
    return false
end

--- Professions the player has actually learned.
-- GetAllProfessionTradeSkillLines enumerates every line the client knows, learned or not,
-- including internal "[DNT]" entries, which is why the first live test showed a long list of
-- 0/0 professions (review finding F013). GetProfessions returns only the player's own.
local function readProfessions()
    local out, partial = {}, false
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        -- Fail closed: report nothing and say it is unread, rather than listing everything.
        return out, "GetProfessions unavailable"
    end

    -- GetProfessions returns five values: primary 1, primary 2, archaeology, fishing,
    -- cooking. Any of them can be nil, so the returns must be read by position. Collecting
    -- them with `{ GetProfessions() }` leaves holes and `ipairs` stops at the first one,
    -- which silently dropped every profession after a missing slot.
    local indices = {}
    for slot = 1, 5 do
        local index = select(slot, GetProfessions())
        if index then indices[#indices + 1] = index end
    end
    if #indices == 0 then return out, false end

    for _, index in ipairs(indices) do
        if index then
            local name, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(index)
            rank = ns.Restrictions.Safe(rank)
            maxRank = ns.Restrictions.Safe(maxRank)
            if looksInternal(name) then
                -- Skip silently: an internal line is not the player's profession.
            elseif not skillLine then
                partial = true
            else
                -- A learned profession has a maximum; a rank of 0 is still shown, as 0/max.
                out[skillLine] = { name = name, rank = rank, max = maxRank }
            end
        end
    end
    return out, partial
end

local function readReputations()
    local out = {}
    if type(C_Reputation) ~= "table" or not C_Reputation.GetNumFactions then return out, true end
    for i = 1, C_Reputation.GetNumFactions() do
        local data = C_Reputation.GetFactionDataByIndex and C_Reputation.GetFactionDataByIndex(i)
        if data and data.factionID and not data.isHeader then
            out[data.factionID] = {
                standing = ns.Restrictions.Safe(data.reaction),
                value = ns.Restrictions.Safe(data.currentStanding),
            }
        end
    end
    return out, false
end

--- Scan now. Returns the profile, or nil plus a reason when it refused.
function S.Scan()
    local active, kind = ns.Restrictions.AnyActive()
    if active then
        return nil, string.format("refused: the %s restriction is active", kind or "unknown")
    end

    local char, key = ns.Char()
    if not char then return nil, "no character GUID yet" end

    local name, surname = UnitName("player")
    -- UnitClass returns the LOCALISED name first ("Druidin" on a German client), then the
    -- canonical token, then the numeric id. Only the last two are safe to key data by
    -- (review finding F012).
    local className, classFile, classID = UnitClass("player")
    local partial = {}

    char.guid = key
    char.name = name
    char.surname = surname
    char.class = className        -- localised, for display only. Never a lookup key.
    char.classFile = classFile    -- canonical token, e.g. "DRUID"
    char.classID = classID        -- numeric id, the key the data is built around
    char.race = select(2, UnitRace("player"))
    char.faction = UnitFactionGroup("player")
    char.level = UnitLevel("player")
    char.build = select(2, GetBuildInfo())
    char.scanned = time()

    char.equipped = readEquipped()

    local bags, bagsPartial = readBags()
    char.bags = bags
    if bagsPartial then partial.bags = true end

    -- The bank is only readable while its frame is open. Keep whatever the last visit saw and
    -- say so, rather than reporting an empty bank.
    char.bank = char.bank or {}
    if not char.bank._seenAt then partial.bank = true end

    -- Known recipes are only enumerable while a trade skill window is open. Absent means
    -- "not scanned", which the advisor reports as unknown rather than as "knows nothing".
    char.knownRecipes = char.knownRecipes or nil

    local professions, profPartial = readProfessions()
    char.professions = professions
    if profPartial then partial.professions = profPartial end

    local trees, treeError = ns.Role.ReadTrees()
    local configID = type(C_ClassTalents) == "table" and C_ClassTalents.GetActiveConfigID
        and select(2, pcall(C_ClassTalents.GetActiveConfigID)) or nil
    char.traits = { trees = trees, configID = configID }
    -- Take the talent snapshot here, where reading is known to be safe, so the UI never has
    -- to make a live C_Traits call (review finding F021).
    if ns.Talents and char.classID and configID then
        local cached = ns.Talents.Cached(char.classID, configID)
        if not cached then ns.Talents.Snapshot(char.classID, configID) end
    end
    if not trees then partial.traits = treeError or true end

    local reps, repPartial = readReputations()
    char.reputations = reps
    if repPartial then partial.reputations = true end

    char.gold = ns.Restrictions.Safe(GetMoney and GetMoney())
    if char.gold == nil then partial.gold = true end

    char._partial = next(partial) and partial or nil
    ns.db.chars[key] = ns.Restrictions.Scrub(char)
    return ns.db.chars[key]
end

--- Ask for a scan. Runs now when allowed, otherwise once the restriction clears.
function S.Queue(reason)
    if ns.Restrictions.CanScan() then
        return S.Scan()
    end
    if not pending then
        pending = true
        gate:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    return nil, "queued until out of combat (" .. tostring(reason) .. ")"
end

gate:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        pending = false
        S.Scan()
        return
    end
    -- A dual-spec switch changes the active configuration, so the cached talent snapshot is
    -- stale. Drop it and rescan once it is safe to read.
    if ns.Talents then ns.Talents.Invalidate() end
    S.Queue(event)
end)

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED",
                         "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    -- Registering an event the client does not know raises an error and aborts the file,
    -- so each registration is attempted on its own.
    pcall(gate.RegisterEvent, gate, event)
end
