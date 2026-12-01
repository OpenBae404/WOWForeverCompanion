local ADDON, ns = ...

local UI = {}
ns.UI = UI

local L = ns.L
local TABS = {
    { key = "dashboard", label = "TAB_DASHBOARD" },
    { key = "bis",       label = "TAB_BIS" },
}

local function makeScroller(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -64)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    return scroll, content
end

function UI.Window()
    if UI.frame then return UI.frame end

    local frame = CreateFrame("Frame", "ForeverCompanionFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(720, 540)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()
    if frame.TitleText then frame.TitleText:SetText(L.ADDON_NAME .. " " .. ns.VERSION) end
    tinsert(UISpecialFrames, "ForeverCompanionFrame")

    frame.tabButtons = {}
    local previous
    for index, tab in ipairs(TABS) do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(120, 22)
        if previous then
            button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
        else
            button:SetPoint("TOPLEFT", 14, -32)
        end
        button:SetText(L[tab.label])
        button:SetScript("OnClick", function() UI.Select(tab.key) end)
        frame.tabButtons[tab.key] = button
        previous = button
    end

    local rescan = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    rescan:SetSize(100, 22)
    rescan:SetPoint("TOPRIGHT", -32, -32)
    rescan:SetText(L.SCAN)
    rescan:SetScript("OnClick", function()
        local profile, reason = ns.Scanner.Queue("button")
        if not profile then print("|cff80c0ffForeverCompanion|r: " .. tostring(reason)) end
        UI.Refresh()
    end)

    frame.scroll, frame.content = makeScroller(frame)

    -- Footer: the credit link ForeverDB's free tier requires, plus the build the data came from.
    frame.footer = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.footer:SetPoint("BOTTOMLEFT", 16, 16)
    frame.footer:SetPoint("BOTTOMRIGHT", -16, 16)
    frame.footer:SetJustifyH("LEFT")
    local manifest = ns.Data and ns.Data.Manifest
    frame.footer:SetText(
        (manifest and L.DATA_BUILD:format(manifest.clientBuild, manifest.currentPhase) or "")
        .. "  |  " .. L.CREDITS)

    UI.frame = frame
    return frame
end

--- Clear the scroll content and hand back a fresh cursor for a tab to draw into.
function UI.Canvas()
    local frame = UI.Window()
    for _, child in ipairs({ frame.content:GetChildren() }) do
        child:Hide()
        child:SetParent(nil)
    end
    for _, text in ipairs({ frame.content:GetRegions() }) do
        text:Hide()
        text:SetParent(nil)
    end
    frame.content:SetSize(frame.scroll:GetWidth(), 1)
    return frame.content, { y = 0, width = frame.scroll:GetWidth() }
end

function UI.Line(parent, cursor, text, template, indent)
    local label = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    label:SetPoint("TOPLEFT", indent or 0, -cursor.y)
    label:SetWidth(cursor.width - (indent or 0) - 8)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    cursor.y = cursor.y + math.max(label:GetStringHeight(), 14) + 4
    parent:SetHeight(cursor.y)
    return label
end

function UI.Spacer(parent, cursor, height)
    cursor.y = cursor.y + (height or 8)
    parent:SetHeight(cursor.y)
end

--- A clickable item row that shows the game's own tooltip.
function UI.ItemRow(parent, cursor, itemID, text, indent)
    local button = CreateFrame("Button", nil, parent)
    button:SetPoint("TOPLEFT", indent or 0, -cursor.y)
    button:SetSize(cursor.width - (indent or 0) - 8, 16)
    local label = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetAllPoints()
    label:SetJustifyH("LEFT")
    label:SetText(text)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(itemID)
        else
            GameTooltip:SetText(text)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cursor.y = cursor.y + 18
    parent:SetHeight(cursor.y)
    return button
end

function UI.Select(key)
    UI.current = key
    local frame = UI.Window()
    for tab, button in pairs(frame.tabButtons) do
        button:SetEnabled(tab ~= key)
    end
    UI.Refresh()
end

function UI.Refresh()
    if not UI.frame or not UI.frame:IsShown() then return end
    local drawer = (UI.current == "bis") and ns.UI.DrawBiS or ns.UI.DrawDashboard
    drawer()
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
