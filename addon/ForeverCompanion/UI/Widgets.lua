local ADDON, ns = ...

-- Reusable widgets. Every panel is built from these, so the modules share one look and no
-- panel hand-rolls a row. Presentation only: nothing here knows how a score is computed.

local W = {}
ns.Widgets = W

local T = ns.Theme

local function fontString(parent, template, color)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or T.FONT)
    if color then fs:SetTextColor(unpack(T.COLOR[color] or T.COLOR.text)) end
    return fs
end
W.FontString = fontString

--- A bordered container with an optional title.
function W.Panel(parent, title)
    local frame = CreateFrame("Frame", nil, parent)
    T.Backdrop(frame, "panel", "border")
    if title then
        frame.title = fontString(frame, T.FONT_HEADER)
        frame.title:SetPoint("TOPLEFT", 10, -8)
        frame.title:SetTextColor(unpack(T.COLOR.gold))
        frame.title:SetText(title)
    end
    return frame
end

--- A vertical or horizontal strip of exclusive buttons.
-- entries: { {key, label, tooltip} }, onSelect(key)
function W.TabStrip(parent, entries, onSelect, opts)
    opts = opts or {}
    local vertical = opts.vertical
    local strip = CreateFrame("Frame", nil, parent)
    strip.buttons = {}
    local size = opts.buttonSize or (vertical and 26 or 24)
    local width = opts.buttonWidth or (vertical and 164 or 110)
    local previous

    for _, entry in ipairs(entries) do
        local button = CreateFrame("Button", nil, strip)
        button:SetSize(width, size)
        T.Backdrop(button, "panelAlt")
        if previous then
            button:SetPoint(vertical and "TOPLEFT" or "LEFT", previous,
                vertical and "BOTTOMLEFT" or "RIGHT", 0, vertical and -2 or 2)
        else
            button:SetPoint("TOPLEFT")
        end
        button.label = fontString(button, T.FONT_SMALL)
        button.label:SetPoint("LEFT", 8, 0)
        button.label:SetPoint("RIGHT", -6, 0)
        button.label:SetJustifyH("LEFT")
        button.label:SetWordWrap(false)
        button.label:SetText(entry.label)
        button.key = entry.key
        button:SetScript("OnEnter", function(self)
            if strip.selected ~= self.key then T.SetBackdropColor(self, "rowHover") end
            if entry.tooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(entry.tooltip, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function(self)
            if strip.selected ~= self.key then T.SetBackdropColor(self, "panelAlt") end
            GameTooltip:Hide()
        end)
        button:SetScript("OnClick", function(self) strip:Select(self.key) end)
        strip.buttons[entry.key] = button
        previous = button
    end

    strip:SetSize(vertical and width or 1, vertical and 1 or size)

    function strip:Select(key)
        self.selected = key
        for buttonKey, button in pairs(self.buttons) do
            local on = buttonKey == key
            T.SetBackdropColor(button, on and "selected" or "panelAlt")
            button.label:SetTextColor(unpack(on and T.COLOR.gold or T.COLOR.textDim))
        end
        if onSelect then onSelect(key) end
    end

    return strip
end

--- A search box that calls back on every keystroke.
function W.SearchBox(parent, placeholder, onChange)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetAutoFocus(false)
    box:SetFontObject(T.FONT_SMALL)
    box:SetSize(180, 20)
    box:SetTextInsets(6, 6, 0, 0)
    T.Backdrop(box, "panelAlt", "border")
    local hint = fontString(box, T.FONT_SMALL, "textDim")
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText(placeholder or "")
    box:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        if onChange then onChange(self:GetText()) end
    end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

--- A row of toggles. entries: { {key, label, tooltip} }. onChange(activeKey).
function W.FilterBar(parent, entries, onChange)
    local bar = CreateFrame("Frame", nil, parent)
    bar.buttons = {}
    local previous, rowStart, rows = nil, nil, 1
    local x = 0
    for _, entry in ipairs(entries) do
        local button = CreateFrame("Button", nil, bar)
        local label = fontString(button, T.FONT_SMALL)
        label:SetPoint("CENTER")
        label:SetWordWrap(false)
        label:SetText(entry.label)
        local width = math.max(label:GetStringWidth() + 16, 44)
        button:SetSize(width, 18)
        T.Backdrop(button, "panelAlt")
        button.label = label
        button.key = entry.key
        if previous and x + width < (parent:GetWidth() or 700) - 24 then
            button:SetPoint("LEFT", previous, "RIGHT", 3, 0)
            x = x + width + 3
        else
            if rowStart then
                button:SetPoint("TOPLEFT", rowStart, "BOTTOMLEFT", 0, -3)
                rows = rows + 1
            else
                button:SetPoint("TOPLEFT")
            end
            rowStart = button
            x = width
        end
        button:SetScript("OnEnter", function(self)
            if bar.active ~= self.key then T.SetBackdropColor(self, "rowHover") end
            if entry.tooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(entry.tooltip, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function(self)
            if bar.active ~= self.key then T.SetBackdropColor(self, "panelAlt") end
            GameTooltip:Hide()
        end)
        button:SetScript("OnClick", function(self) bar:SetActive(self.key) end)
        bar.buttons[entry.key] = button
        previous = button
    end
    bar:SetHeight(rows * 21)

    function bar:SetActive(key)
        self.active = key
        for buttonKey, button in pairs(self.buttons) do
            local on = buttonKey == key
            T.SetBackdropColor(button, on and "selected" or "panelAlt")
            button.label:SetTextColor(unpack(on and T.COLOR.gold or T.COLOR.textDim))
        end
        if onChange then onChange(key) end
    end

    return bar
end

--- A scrolling content area. Returns the scroll frame and the content frame to draw into.
function W.Scroller(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll.content = content
    return scroll, content
end

--- Clear everything a panel drew, so a redraw cannot stack frames.
function W.Clear(frame)
    if frame._pool then
        for _, child in ipairs(frame._pool) do
            child:Hide()
            child:ClearAllPoints()
            child:SetParent(nil)
        end
    end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            region:Hide()
            region:SetParent(nil)
        end
    end
    frame._pool = {}
    frame._y = 0
    return frame
end

local function track(parent, child)
    parent._pool = parent._pool or {}
    parent._pool[#parent._pool + 1] = child
    return child
end

function W.Advance(parent, height)
    parent._y = (parent._y or 0) + height
    parent:SetHeight(math.max(parent._y, 1))
end

--- A line of text.
function W.Text(parent, text, template, indent, color)
    local fs = fontString(parent, template, color)
    fs:SetPoint("TOPLEFT", indent or 0, -(parent._y or 0))
    fs:SetWidth((parent:GetWidth() or 600) - (indent or 0) - 8)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    W.Advance(parent, math.max(fs:GetStringHeight(), 13) + 4)
    return fs
end

--- A collapsible section header. Returns the button; `onToggle(expanded)`.
function W.Section(parent, title, expanded, onToggle)
    local button = track(parent, CreateFrame("Button", nil, parent))
    button:SetPoint("TOPLEFT", 0, -(parent._y or 0))
    button:SetSize((parent:GetWidth() or 600) - 8, 20)
    T.Backdrop(button, "panelAlt")
    local label = fontString(button, T.FONT_SMALL)
    label:SetPoint("LEFT", 6, 0)
    label:SetText((expanded and "- " or "+ ") .. title)
    label:SetTextColor(unpack(T.COLOR.gold))
    button:SetScript("OnClick", function() if onToggle then onToggle(not expanded) end end)
    W.Advance(parent, 23)
    return button
end

--- A horizontal progress bar with a label.
function W.ProgressBar(parent, label, value, maximum, indent, colorName)
    local frame = track(parent, CreateFrame("Frame", nil, parent))
    frame:SetPoint("TOPLEFT", indent or 0, -(parent._y or 0))
    frame:SetSize((parent:GetWidth() or 600) - (indent or 0) - 8, 16)
    T.Backdrop(frame, "row")
    local fraction = 0
    if maximum and maximum > 0 and value then fraction = math.min(value / maximum, 1) end
    local fill = frame:CreateTexture(nil, "ARTWORK")
    local c = T.COLOR[colorName or "goldDim"]
    fill:SetColorTexture(c[1], c[2], c[3], 0.9)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(math.max((frame:GetWidth() - 2) * fraction, 0.01))
    local text = fontString(frame, T.FONT_SMALL)
    text:SetPoint("LEFT", 6, 0)
    text:SetText(label)
    W.Advance(parent, 19)
    return frame
end

--- One item row, laid out in fixed columns so nothing can overlap.
--
--   [icon] name................  meta......................  value
--
-- Every column has its own width and clips rather than wrapping. The previous version
-- anchored the detail text and the value to the same right edge, so a long source string ran
-- straight through the score (live test, F017). Long detail belongs in the tooltip.
W.ROW_VALUE_WIDTH = 108
W.ROW_NAME_FRACTION = 0.38

function W.ItemRow(parent, itemID, item, fields, indent)
    fields = fields or {}
    indent = indent or 0
    local row = track(parent, CreateFrame("Button", nil, parent))
    local width = (parent:GetWidth() or 600) - indent - 8
    row:SetPoint("TOPLEFT", indent, -(parent._y or 0))
    row:SetSize(width, 20)
    T.Backdrop(row, "row")

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", 2, 0)
    icon:SetTexture(T.ItemIcon(itemID))

    local valueWidth = fields.value and W.ROW_VALUE_WIDTH or 0
    local nameWidth = math.floor((width - 24 - valueWidth) * W.ROW_NAME_FRACTION)
    local metaWidth = width - 24 - valueWidth - nameWidth - 10

    local name = fontString(row, T.FONT_SMALL)
    name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    name:SetWidth(nameWidth)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetText(T.QualityHex(item and item.quality)
        .. (item and item.name or ("item " .. tostring(itemID))) .. "|r")

    if fields.meta and metaWidth > 40 then
        local meta = fontString(row, T.FONT_DISABLED, "textDim")
        meta:SetPoint("LEFT", name, "RIGHT", 6, 0)
        meta:SetWidth(metaWidth)
        meta:SetJustifyH("LEFT")
        meta:SetWordWrap(false)
        meta:SetText(fields.meta)
    end

    if fields.value then
        local value = fontString(row, T.FONT_SMALL)
        value:SetPoint("RIGHT", -6, 0)
        value:SetWidth(valueWidth)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        value:SetText(fields.value)
    end

    row:SetScript("OnEnter", function(self)
        T.SetBackdropColor(self, "rowHover")
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(itemID)
        else
            GameTooltip:SetText(item and item.name or tostring(itemID))
        end
        -- Everything that used to crowd the row lives here instead.
        for _, line in ipairs(fields.detail or {}) do
            if line and line ~= "" then
                GameTooltip:AddLine(line, 0.82, 0.80, 0.76, true)
            end
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        T.SetBackdropColor(self, "row")
        GameTooltip:Hide()
    end)

    W.Advance(parent, 22)
    return row
end

--- An equipment slot button: icon, quality border, item level, optional corner badge.
function W.SlotButton(parent, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size or 38, size or 38)
    T.Backdrop(button, "panelAlt", "border")

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 2, -2)
    button.icon:SetPoint("BOTTOMRIGHT", -2, 2)

    button.ilvl = fontString(button, T.FONT_DISABLED)
    button.ilvl:SetPoint("BOTTOMRIGHT", -2, 1)

    button.badge = fontString(button, T.FONT_DISABLED)
    button.badge:SetPoint("TOPLEFT", 2, -1)

    --- item may be nil for an empty slot.
    function button:SetItem(itemID, item, badge, badgeColor)
        self.itemID = itemID
        self.item = item
        if itemID then
            self.icon:SetTexture(T.ItemIcon(itemID))
            self.icon:SetDesaturated(false)
            self.ilvl:SetText(item and item.ilvl or "")
            local r, g, b = T.QualityColor(item and item.quality)
            if self._edges then
                for _, line in ipairs(self._edges) do line:SetColorTexture(r, g, b, 1) end
            end
        else
            self.icon:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            self.icon:SetDesaturated(true)
            self.ilvl:SetText("")
            if self._edges then
                local c = T.COLOR.border
                for _, line in ipairs(self._edges) do
                    line:SetColorTexture(c[1], c[2], c[3], c[4])
                end
            end
        end
        self.badge:SetText(badge or "")
        if badge then
            self.badge:SetTextColor(unpack(T.COLOR[badgeColor or "warn"]))
        end
    end

    button:SetScript("OnEnter", function(self)
        if not self.itemID then
            if self.emptyText then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.emptyText, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(self.itemID)
        else
            GameTooltip:SetText(self.item and self.item.name or tostring(self.itemID))
        end
        if self.tooltipExtra then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(self.tooltipExtra, 0.8, 0.8, 0.8, true)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

--- A labelled key/value pair laid out in two columns.
function W.Field(parent, label, value, indent)
    local row = track(parent, CreateFrame("Frame", nil, parent))
    row:SetPoint("TOPLEFT", indent or 0, -(parent._y or 0))
    row:SetSize((parent:GetWidth() or 600) - (indent or 0) - 8, 16)
    local left = fontString(row, T.FONT_SMALL, "textDim")
    left:SetPoint("LEFT")
    left:SetWidth(130)
    left:SetJustifyH("LEFT")
    left:SetText(label)
    local right = fontString(row, T.FONT_SMALL)
    right:SetPoint("LEFT", left, "RIGHT", 4, 0)
    right:SetPoint("RIGHT", -4, 0)
    right:SetJustifyH("LEFT")
    right:SetText(value)
    W.Advance(parent, 18)
    return row
end

function W.Button(parent, label, onClick, width)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 90, 20)
    T.Backdrop(button, "panelAlt", "border")
    local text = fontString(button, T.FONT_SMALL)
    text:SetPoint("CENTER")
    text:SetText(label)
    text:SetTextColor(unpack(T.COLOR.gold))
    button.label = text
    button:SetScript("OnEnter", function(self) T.SetBackdropColor(self, "rowHover") end)
    button:SetScript("OnLeave", function(self) T.SetBackdropColor(self, "panelAlt") end)
    button:SetScript("OnClick", onClick)
    return button
end
