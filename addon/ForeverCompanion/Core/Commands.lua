local ADDON, ns = ...

local L = ns.L

local function say(message)
    print("|cff80c0ff" .. L.ADDON_NAME .. "|r: " .. tostring(message))
end

local function debugReport()
    local manifest = ns.Data and ns.Data.Manifest
    say(string.format("version %s, client %s, project %s", ns.VERSION,
        select(2, GetBuildInfo()), ns.IS_FOREVER and "Forever" or "NOT Forever"))
    if manifest then
        say(string.format("data build %s, phase %s", manifest.clientBuild,
            manifest.currentPhase))
        for name, info in pairs(manifest.files) do
            say(string.format("  %s: %d rows", name, info.rows))
        end
    end
    local restricted, kind = ns.Restrictions.AnyActive()
    say("restriction active: " .. tostring(restricted) .. " " .. tostring(kind))
    local char = ns.Char()
    if char and char.scanned then
        local profileID, reason = ns.Role.Infer(char)
        say(string.format("profile %s (%s)", tostring(profileID), tostring(reason)))
        if char._partial then
            for field in pairs(char._partial) do say("  unread: " .. field) end
        end
    else
        say("no scan yet")
    end
end

local handlers = {}

handlers[""] = function() ns.UI.Toggle() end

handlers.scan = function()
    local profile, reason = ns.Scanner.Queue("slash")
    say(profile and "scanned" or tostring(reason))
    ns.UI.Refresh()
end

handlers.bis = function()
    ns.UI.Toggle()
    if ns.UI.frame:IsShown() then ns.UI.Select("bis") end
end

handlers.debug = debugReport

handlers.role = function(argument)
    if argument == "" or argument == "clear" then
        ns.db.settings.pinnedRole = nil
        say("role pin cleared; it will be inferred from your talents")
    elseif ns.Gear.Profile(argument) then
        ns.db.settings.pinnedRole = argument
        say("role pinned to " .. argument)
    else
        local ids = {}
        for id in pairs(ns.Data.StatWeights or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        say("unknown role. Known: " .. table.concat(ids, ", "))
    end
    ns.UI.Refresh()
end

handlers.help = function()
    say("/fc, /fc bis, /fc scan, /fc role <id|clear>, /fc debug")
end

SLASH_FOREVERCOMPANION1 = "/fc"
SLASH_FOREVERCOMPANION2 = "/forevercompanion"
SlashCmdList.FOREVERCOMPANION = function(input)
    local command, rest = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local handler = handlers[command or ""]
    if handler then
        handler(rest or "")
    else
        handlers.help()
    end
end

-- Named by the TOC's AddonCompartmentFunc directive, so it has to be a global.
function ForeverCompanion_OnCompartmentClick()
    ns.UI.Toggle()
end
