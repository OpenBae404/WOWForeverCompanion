local ADDON, ns = ...

-- The main window: a left navigation column, a header carrying the character and the
-- specialization selector, and a content area each module draws into. The shell knows nothing
-- about scoring; it asks the engine and renders what comes back.

local UI = {}
ns.UI = UI

local T, W, L = ns.Theme, ns.Widgets, ns.L

-- Every module the project plans. Each one declares whether it can be built from the data the
-- addon actually ships, so an unfinished module says what it is waiting for instead of
-- showing an empty table that looks broken.
UI.MODULES = {
    { key = "dashboard",   label = "NAV_DASHBOARD" },
    { key = "character",   label = "NAV_CHARACTER" },
    { key = "planner",     label = "NAV_PLANNER" },
    { key = "progression", label = "NAV_PROGRESSION" },
    { key = "dungeons",    label = "NAV_DUNGEONS",    needs = "NEEDS_INSTANCES" },
    { key = "gold",        label = "NAV_GOLD",        needs = "NEEDS_FARMING" },
    { key = "professions", label = "NAV_PROFESSIONS" },
    { key = "recipes",     label = "NAV_RECIPES",     needs = "NEEDS_RECIPES" },
    { key = "talents",     label = "NAV_TALENTS",     needs = "NEEDS_TALENTS" },
    { key = "consumables", label = "NAV_CONSUMABLES", needs = "NEEDS_CONSUMABLES" },
    { key = "enchants",    label = "NAV_ENCHANTS",    needs = "NEEDS_ENCHANTS" },
    { key = "reputation",  label = "NAV_REPUTATION",  needs = "NEEDS_REPUTATION" },
    { key = "shopping",    label = "NAV_SHOPPING",    needs = "NEEDS_PRICES" },
    { key = "settings",    label = "NAV_SETTINGS" },
}

-- The four Druid play styles, as clickable tabs. Selecting one changes which stat profile the
-- engine scores with. It never changes talents or equipment.
UI.SPECS = {
    { key = "balance",      label = "SPEC_BALANCE" },
    { key = "feral-dps",    label = "SPEC_FERAL_DPS" },
    { key = "feral-tank",   label = "SPEC_FERAL_TANK" },
    { key = "restoration",  label = "SPEC_RESTORATION" },
}

UI.drawers = {}

local function applyScale(frame)
    local scale = (ns.db and ns.db.settings and ns.db.settings.uiScale) or 1
    frame:SetScale(math.max(T.SCALE_MIN, math.min(T.SCALE_MAX, scale)))
end

function UI.CurrentRole()
    local char = ns.Char()
    local role = ns.db and ns.db.settings and ns.db.settings.pinnedRole
    if role then return role, "selected" end
    if char then return ns.Role.Infer(char) end
    return nil, "no character scanned"
end

--- The profile the engine should use right now, plus why not when there is none.
function UI.CurrentProfile()
    local char = ns.Char()
    local role, reason = UI.CurrentRole()
    if not char or not char.scanned then return nil, nil, { reason = L.NO_PROFILE } end
    local profileID, status = ns.Gear.ProfileFor(role, char.level or 1)
    return profileID, role, status, reason
end

function UI.Window()
    if UI.frame then return UI.frame end

    local frame = CreateFrame("Frame", "ForeverCompanionFrame", UIParent)
    frame:SetSize(1120, 680)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
    T.Backdrop(frame, "bg", "borderBright")

    -- Escape closes the window. UISpecialFrames is not guaranteed on this client, so the key
    -- is handled directly rather than assuming the global exists.
    frame:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then self:Hide() end
    end)
    frame:SetPropagateKeyboardInput(true)

    local title = W.FontString(frame, T.FONT_HEADER)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetTextColor(unpack(T.COLOR.gold))
    title:SetText("ForeverCompanion " .. ns.VERSION)

    local close = W.Button(frame, "X", function() frame:Hide() end, 24)
    close:SetPoint("TOPRIGHT", -10, -10)

    local rescan = W.Button(frame, L.SCAN, function()
        local profile, reason = ns.Scanner.Queue("button")
        if not profile then print("|cff80c0ffForeverCompanion|r: " .. tostring(reason)) end
        UI.Refresh()
    end, 92)
    rescan:SetPoint("RIGHT", close, "LEFT", -6, 0)

    -- Character line
    frame.charLine = W.FontString(frame, T.FONT_SMALL)
    frame.charLine:SetPoint("TOPLEFT", 14, -36)
    frame.charLine:SetPoint("RIGHT", -120, 0)
    frame.charLine:SetJustifyH("LEFT")

    -- Specialization selector
    frame.specStrip = W.TabStrip(frame, (function()
        local entries = {}
        for _, spec in ipairs(UI.SPECS) do
            entries[#entries + 1] = { key = spec.key, label = L[spec.label],
                                      tooltip = L.SPEC_TOOLTIP }
        end
        return entries
    end)(), function(key)
        ns.db.settings.pinnedRole = key
        ns.db.settings.roleChoice = key
        UI.Refresh()
    end, { buttonWidth = 132, buttonSize = 22 })
    frame.specStrip:SetPoint("TOPLEFT", 12, -54)

    -- Navigation
    frame.nav = W.TabStrip(frame, (function()
        local entries = {}
        for _, module in ipairs(UI.MODULES) do
            entries[#entries + 1] = { key = module.key, label = L[module.label] }
        end
        return entries
    end)(), function(key) UI.Select(key) end, { vertical = true, buttonWidth = 170 })
    frame.nav:SetPoint("TOPLEFT", 12, -84)

    frame.body = W.Panel(frame)
    frame.body:SetPoint("TOPLEFT", frame.nav, "TOPRIGHT", 10, 0)
    frame.body:SetPoint("BOTTOMRIGHT", -12, 44)

    frame.scroll, frame.content = W.Scroller(frame.body)
    frame.scroll:SetPoint("TOPLEFT", 10, -10)
    frame.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    frame.content:SetWidth(frame.body:GetWidth() - 46)

    -- Footer: the attribution ForeverDB's terms require, plus the data build.
    frame.footer = W.FontString(frame, T.FONT_DISABLED)
    frame.footer:SetPoint("BOTTOMLEFT", 14, 14)
    frame.footer:SetJustifyH("LEFT")
    frame.footer:SetWordWrap(false)
    local manifest = ns.Data and ns.Data.Manifest
    frame.footer:SetText(
        (manifest and L.DATA_BUILD:format(manifest.clientBuild, manifest.currentPhase) or "")
        .. "  |  " .. L.CREDITS)

    -- Scale control: label, then the two buttons, each with its own space. The previous
    -- layout put the label underneath the buttons and the text ran through them (F017).
    local plus = W.Button(frame, "+", function()
        ns.db.settings.uiScale = math.min(T.SCALE_MAX,
            ((ns.db.settings.uiScale or 1) + 0.05))
        applyScale(frame)
        UI.Refresh()
    end, 22)
    plus:SetPoint("BOTTOMRIGHT", -12, 12)

    local minus = W.Button(frame, "-", function()
        ns.db.settings.uiScale = math.max(T.SCALE_MIN,
            ((ns.db.settings.uiScale or 1) - 0.05))
        applyScale(frame)
        UI.Refresh()
    end, 22)
    minus:SetPoint("RIGHT", plus, "LEFT", -4, 0)

    local scaleLabel = W.FontString(frame, T.FONT_DISABLED, "textDim")
    scaleLabel:SetPoint("RIGHT", minus, "LEFT", -6, 0)
    scaleLabel:SetJustifyH("RIGHT")
    scaleLabel:SetWordWrap(false)
    scaleLabel:SetText(L.UI_SCALE)

    frame.footer:SetPoint("BOTTOMRIGHT", scaleLabel, "BOTTOMLEFT", -10, 0)

    applyScale(frame)
    UI.frame = frame
    return frame
end

local function drawHeader()
    local frame = UI.frame
    local char = ns.Char()
    if not char or not char.scanned then
        frame.charLine:SetText(T.Wrap("warn", L.NO_PROFILE))
        return
    end
    local profileID, role, status = UI.CurrentProfile()
    local profile = profileID and ns.Gear.Profile(profileID)
    local name = char.name .. (char.surname and (" " .. char.surname) or "")
    local parts = {
        T.Wrap("gold", name),
        string.format("%s %s %s %d", char.faction or "?", char.race or "?",
            char.class or "?", char.level or 0),
        T.Wrap("textDim", L.GOLD .. ": ") .. (char.gold and ns.Util.Money(char.gold) or L.UNAVAILABLE),
    }
    if profile then
        parts[#parts + 1] = T.Wrap("textDim", profile.label)
    elseif status and status.reason then
        parts[#parts + 1] = T.Wrap("bad", status.reason)
    end
    frame.charLine:SetText(table.concat(parts, "   ·   "))
    if role then frame.specStrip.selected = role end
    for key, button in pairs(frame.specStrip.buttons) do
        local on = key == role
        T.SetBackdropColor(button, on and "selected" or "panelAlt")
        button.label:SetTextColor(unpack(on and T.COLOR.gold or T.COLOR.textDim))
    end
end

function UI.Select(key)
    UI.current = key
    local frame = UI.Window()
    for navKey, button in pairs(frame.nav.buttons) do
        local on = navKey == key
        T.SetBackdropColor(button, on and "selected" or "panelAlt")
        button.label:SetTextColor(unpack(on and T.COLOR.gold or T.COLOR.textDim))
    end
    UI.Refresh()
end

function UI.Refresh()
    local frame = UI.frame
    if not frame or not frame:IsShown() then return end
    drawHeader()
    local content = W.Clear(frame.content)
    content:SetWidth(frame.body:GetWidth() - 46)

    local key = UI.current or "dashboard"
    local module
    for _, entry in ipairs(UI.MODULES) do
        if entry.key == key then module = entry end
    end

    local drawer = UI.drawers[key]
    if drawer then
        drawer(content)
    elseif module and module.needs then
        UI.DrawNotBuilt(content, L[module.label], L[module.needs])
    else
        W.Text(content, L.MODULE_MISSING:format(tostring(key)), T.FONT, 0, "bad")
    end
    frame.scroll:UpdateScrollChildRect()
end

--- An honest placeholder. It names the module, what data it needs, and where that is tracked,
--- rather than showing an empty table that looks like a bug.
function UI.DrawNotBuilt(content, label, needs)
    W.Text(content, T.Wrap("gold", label), T.FONT_HEADER)
    W.Advance(content, 6)
    W.Text(content, T.Wrap("warn", L.NOT_BUILT))
    W.Advance(content, 4)
    W.Text(content, needs or "", T.FONT_SMALL, 0, "textDim")
    W.Advance(content, 8)
    W.Text(content, L.NOT_BUILT_WHY, T.FONT_DISABLED, 0, "textDim")
end

function UI.Toggle()
    local frame = UI.Window()
    if frame:IsShown() then
        frame:Hide()
        return
    end
    frame:Show()
    UI.Select(UI.current or "dashboard")
end
