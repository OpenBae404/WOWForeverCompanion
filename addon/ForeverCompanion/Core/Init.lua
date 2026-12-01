local ADDON, ns = ...

ns.ADDON = ADDON
ns.VERSION = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "0.1.0"
ns.DB_VERSION = 1

-- Build identity. tools/package.sh stamps the commit and a label into the TOC, so a screenshot
-- or a diagnostic export says exactly which tree it came from (review finding RC1-P2). An
-- unstamped working copy reads "unknown", which is the honest answer for one.
local function metadata(field, fallback)
    local value = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, field)
    if value == nil or value == "" then return fallback end
    return value
end
ns.BUILD_COMMIT = metadata("X-Build-Commit", "unknown")
ns.BUILD_LABEL = metadata("X-Build-Label", "dev")

--- One line identifying this exact build, for /fc debug, /fc export and bug reports.
function ns.BuildID()
    return string.format("%s+%s (%s)", ns.VERSION, ns.BUILD_COMMIT, ns.BUILD_LABEL)
end

-- WoW Forever is a retail client with its own project id. Never test the interface number
-- against a retail threshold: Forever answers 16001 and every such test picks the wrong path.
ns.IS_FOREVER = WOW_PROJECT_ID ~= nil and WOW_PROJECT_CAMELOT ~= nil
    and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

local defaults = {
    version = ns.DB_VERSION,
    settings = {
        pinnedRole = nil,      -- nil = infer from talents
        showClassicDerived = true,
        weightOverrides = {},
        roleChoice = nil,
        uiScale = 1,
    },
    chars = {},
    lists = {},
    talentDumps = {},
    farmSessions = {},
}

local function mergeDefaults(target, source)
    for key, value in pairs(source) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then target[key] = {} end
            mergeDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

-- Numbered migrations. Each entry upgrades from its own index to the next.
local migrations = {}

local function migrate(db)
    local from = tonumber(db.version) or 0
    for v = from, ns.DB_VERSION - 1 do
        local step = migrations[v]
        if step then step(db) end
    end
    db.version = ns.DB_VERSION
end

function ns.CharKey()
    -- GetRealmName() is empty on Forever and names carry a surname, not a realm, so a
    -- name-realm key is wrong here. The GUID is readable and unique.
    return UnitGUID("player")
end

function ns.Char()
    local key = ns.CharKey()
    if not key then return nil end
    local db = ForeverCompanionDB
    db.chars[key] = db.chars[key] or {}
    return db.chars[key], key
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        if type(ForeverCompanionDB) ~= "table" then ForeverCompanionDB = {} end
        if type(ForeverCompanionCharDB) ~= "table" then ForeverCompanionCharDB = {} end
        mergeDefaults(ForeverCompanionDB, defaults)
        migrate(ForeverCompanionDB)
        ns.db = ForeverCompanionDB
        return
    end

    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        if not ns.IS_FOREVER then
            print("|cffff6060ForeverCompanion|r: this addon targets World of Warcraft: Forever "
                .. "and will not run on this client.")
            return
        end
        if ns.Scanner then ns.Scanner.Queue("login") end
    end
end)
