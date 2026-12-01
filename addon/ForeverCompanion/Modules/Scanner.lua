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

local function readBags()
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

local function readProfessions()
    local out, partial = {}, false
    if type(C_TradeSkillUI) ~= "table" or not C_TradeSkillUI.GetAllProfessionTradeSkillLines then
        return out, true
    end
    for _, lineID in ipairs(C_TradeSkillUI.GetAllProfessionTradeSkillLines() or {}) do
        local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID
            and C_TradeSkillUI.GetProfessionInfoBySkillLineID(lineID)
        if info then
            out[lineID] = {
                name = info.professionName,
                rank = ns.Restrictions.Safe(info.skillLevel),
                max = ns.Restrictions.Safe(info.maxSkillLevel),
            }
        else
            partial = true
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
    local className, _, classID = UnitClass("player")
    local partial = {}

    char.guid = key
    char.name = name
    char.surname = surname
    char.class = className
    char.classID = classID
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

    local professions, profPartial = readProfessions()
    char.professions = professions
    if profPartial then partial.professions = true end

    local trees, treeError = ns.Role.ReadTrees()
    char.traits = { trees = trees }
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

gate:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    pending = false
    S.Scan()
end)
