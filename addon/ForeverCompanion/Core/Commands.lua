local ADDON, ns = ...

local L = ns.L

local function say(message)
    print("|cff80c0ff" .. L.ADDON_NAME .. "|r: " .. tostring(message))
end

local function debugReport()
    local manifest = ns.Data and ns.Data.Manifest
    -- The exact build, so a screenshot or a log can be matched to a commit.
    say(string.format("build %s, client %s, project %s", ns.BuildID(),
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
    -- Which session events this client accepted, and whether any have fired. A tracker showing
    -- zeroes because nothing is wired looks nothing like one showing zeroes because nothing moved.
    local ledger = ns.Ledger.Report()
    if not ledger.wired then
        say("session events: not wired yet (no session has been started)")
    else
        say("session events accepted: " .. (#ledger.accepted > 0
            and table.concat(ledger.accepted, ", ") or "none"))
        if #ledger.refused > 0 then
            say("session events REFUSED by this client: " .. table.concat(ledger.refused, ", "))
        end
        say("session events fired: " .. (#ledger.fired > 0
            and table.concat(ledger.fired, ", ") or "none"))
    end
    say("item price shape: " .. ns.Prices.Shape())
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

local function openAt(moduleKey)
    ns.UI.Toggle()
    if ns.UI.frame:IsShown() then ns.UI.Select(moduleKey) end
end

handlers.bis = function() openAt("planner") end
handlers.gear = function() openAt("character") end
handlers.planner = function() openAt("planner") end
handlers.progress = function() openAt("progression") end
handlers.craft = function() openAt("professions") end
handlers.settings = function() openAt("settings") end

handlers.debug = debugReport

local function knownRoles()
    local seen, out = {}, {}
    for _, profile in pairs(ns.Data.StatWeights or {}) do
        if not seen[profile.role] then
            seen[profile.role] = true
            out[#out + 1] = profile.role
        end
    end
    table.sort(out)
    return out
end

handlers.role = function(argument)
    local roles = knownRoles()
    if argument == "" then
        local char = ns.Char()
        local role, reason = ns.Role.Infer(char or {})
        say(string.format("role: %s (%s)", tostring(role), tostring(reason)))
        say("set one with /fc role <" .. table.concat(roles, "|") .. ">, or /fc role clear")
        return
    end
    if argument == "clear" then
        ns.db.settings.pinnedRole = nil
        ns.db.settings.roleChoice = nil
        say("role cleared; it will be inferred from your talents")
        ns.UI.Refresh()
        return
    end
    for _, role in ipairs(roles) do
        if role == argument then
            ns.db.settings.pinnedRole = argument
            ns.db.settings.roleChoice = argument
            say("role set to " .. argument)
            ns.UI.Refresh()
            return
        end
    end
    say("unknown role. Known: " .. table.concat(roles, ", "))
end

handlers.classic = function(argument)
    if argument == "on" then
        ns.db.settings.showClassicDerived = true
    elseif argument == "off" then
        ns.db.settings.showClassicDerived = false
    end
    say("Classic-derived items in recommendations: "
        .. (ns.db.settings.showClassicDerived ~= false and "on" or "off")
        .. " (/fc classic on|off)")
    ns.UI.Refresh()
end

-- Diagnostics for a bug report. Prints to chat and stores a copy in SavedVariables so it can
-- be copied out of the .lua file after /reload. Reads nothing beyond what the addon already
-- scanned.
handlers.talents = function(argument)
    local command, label = argument:match("^(%S*)%s*(.-)$")
    if command == "list" then
        local stored = ns.TalentDump.Stored()
        if #stored == 0 then
            say("no talent layouts collected yet. Use /fc talents dump <label>")
            return
        end
        say(string.format("%d talent layout(s) collected:", #stored))
        for _, entry in ipairs(stored) do
            say(string.format("  %s  (label: %s)", entry.key, tostring(entry.label)))
        end
        return
    end
    if command ~= "dump" then
        say("/fc talents dump [label]  — records the talent tree you are currently using")
        say("/fc talents list          — shows the layouts already collected")
        say("it reads only: no talent is changed and nothing is spent")
        return
    end

    local summary, reason = ns.TalentDump.Run(label)
    if not summary then
        say("talent dump failed: " .. tostring(reason))
        return
    end
    say(string.format("dumped '%s': config %s (type %s), %d tree(s), %d node(s), %d point(s)",
        tostring(summary.label), tostring(summary.configID), tostring(summary.configType),
        summary.trees, summary.nodes, summary.spent))
    if summary.replaced then
        say("this layout matched one already collected, so it was updated in place")
    end
    say(string.format("%d layout(s) stored. Nothing was overwritten.", summary.stored))
    if summary.incomplete > 0 then
        say(string.format("|cffffc060%d part(s) of the tree could not be read|r — see "
            .. "ForeverCompanionDB.talentDumps[...].incomplete", summary.incomplete))
    end
    say("now type /reload, then send ForeverCompanionDB.talentDumps from")
    say("WTF\\Account\\<ACCOUNT>\\SavedVariables\\ForeverCompanion.lua")
end

handlers.export = function()
    local char = ns.Char()
    local manifest = ns.Data and ns.Data.Manifest
    local role, reason = ns.Role.Infer(char or {})
    local profileID, status = ns.Gear.ProfileFor(role, char and char.level or 1)
    local lines = {
        "ForeverCompanion " .. ns.BuildID(),
        "client " .. tostring(select(2, GetBuildInfo())) .. " interface "
            .. tostring(select(4, GetBuildInfo())),
        "project camelot=" .. tostring(ns.IS_FOREVER),
        "data build " .. tostring(manifest and manifest.clientBuild)
            .. " phase " .. tostring(manifest and manifest.currentPhase),
        ns.Restrictions.Describe(),
        "price shape " .. ns.Prices.Shape(),
        "session events " .. (function()
            local r = ns.Ledger.Report()
            if not r.wired then return "not wired" end
            return string.format("accepted=%d refused=%s fired=%s", #r.accepted,
                #r.refused > 0 and table.concat(r.refused, "/") or "none",
                #r.fired > 0 and table.concat(r.fired, "/") or "none")
        end)(),
        "role " .. tostring(role) .. " (" .. tostring(reason) .. ")",
        "profile " .. tostring(profileID) .. " (" .. tostring(status and status.reason) .. ")",
    }
    if char then
        lines[#lines + 1] = string.format("char %s level %s class %s guid %s",
            tostring(char.name), tostring(char.level), tostring(char.class),
            tostring(char.guid))
        lines[#lines + 1] = string.format("equipped %d, bag stacks %d, professions %d",
            ns.Util.Count(char.equipped), ns.Util.Count(char.bags),
            ns.Util.Count(char.professions))
        local trees = char.traits and char.traits.trees
        if trees then
            for _, tree in ipairs(trees) do
                lines[#lines + 1] = string.format("tree %s id %s spent %s",
                    tostring(tree.name), tostring(tree.treeID), tostring(tree.spent))
            end
        else
            lines[#lines + 1] = "traits unavailable: "
                .. tostring(char._partial and char._partial.traits)
        end
        for field in pairs(char._partial or {}) do
            lines[#lines + 1] = "unread: " .. field
        end
    else
        lines[#lines + 1] = "no character scanned"
    end
    if GetAddOnMemoryUsage and UpdateAddOnMemoryUsage then
        UpdateAddOnMemoryUsage()
        lines[#lines + 1] = string.format("addon memory %.1f MB",
            (GetAddOnMemoryUsage(ADDON) or 0) / 1024)
    end
    ns.db.diagnostics = { at = time(), lines = lines }
    for _, line in ipairs(lines) do say(line) end
    say("a copy is in ForeverCompanionDB.diagnostics after /reload")
end

handlers.help = function()
    say("/fc, /fc gear, /fc bis, /fc progress, /fc craft, /fc settings, /fc scan,")
    say("/fc role <role|clear>, /fc classic on|off, /fc export, /fc debug,")
    say("/fc talents dump")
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
