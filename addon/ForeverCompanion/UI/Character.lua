local ADDON, ns = ...

-- Character and gear: the player's own model with the equipment slots laid out around it,
-- current item against the engine's recommendation per slot.
--
-- The 3D model widget type cannot be verified from an API dump, because widget types are
-- strings passed to CreateFrame rather than globals. So it is feature-detected at runtime and
-- falls back to a plain slot grid, which is what the brief asks for.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

-- Slot layout around the model: left column, right column, and a bottom row for weapons.
local LEFT = { 1, 2, 3, 15, 5, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12 }
local BOTTOM = { 13, 14, 16, 17, 18 }

local model, grid, slotButtons

local function tryCreateModel(parent)
    -- PlayerModel is the standard widget type; DressUpModel is the richer one. Either is a
    -- read-only display of the player's own appearance.
    for _, widgetType in ipairs({ "DressUpModel", "PlayerModel" }) do
        local ok, frame = pcall(CreateFrame, widgetType, nil, parent)
        if ok and frame and frame.SetUnit then
            local applied = pcall(frame.SetUnit, frame, "player")
            if applied then return frame, widgetType end
            frame:Hide()
        end
    end
    return nil
end

local function buildModelArea(parent)
    local area = CreateFrame("Frame", nil, parent)
    area:SetSize(200, 300)
    T.Backdrop(area, "panelAlt", "border")

    local created, widgetType = tryCreateModel(area)
    if created then
        created:SetAllPoints()
        pcall(created.SetPortraitZoom, created, 0.4)
        pcall(created.SetRotation, created, 0.4)
        created.rotation = 0.4
        created:EnableMouse(true)
        created:EnableMouseWheel(true)
        created:SetScript("OnMouseDown", function(self) self.dragging = true end)
        created:SetScript("OnMouseUp", function(self) self.dragging = false end)
        created:SetScript("OnUpdate", function(self)
            if not self.dragging then return end
            local x = GetCursorPosition()
            if self.lastX then
                self.rotation = (self.rotation or 0) + (x - self.lastX) * 0.02
                pcall(self.SetRotation, self, self.rotation)
            end
            self.lastX = x
        end)
        created:SetScript("OnMouseWheel", function(self, delta)
            self.zoom = math.max(0, math.min(1, (self.zoom or 0.4) + delta * 0.08))
            pcall(self.SetPortraitZoom, self, self.zoom)
        end)
        area.model = created
        area.kind = widgetType
    else
        local note = W.FontString(area, T.FONT_DISABLED, "textDim")
        note:SetPoint("TOPLEFT", 8, -8)
        note:SetPoint("BOTTOMRIGHT", -8, 8)
        note:SetJustifyH("LEFT")
        note:SetText(L.MODEL_UNAVAILABLE)
        area.kind = "fallback"
    end
    return area
end

local function describeSlot(slot, row, char)
    local lines = {}
    local equipped = row and row.equippedID and ns.Gear.Item(row.equippedID)
    lines[#lines + 1] = L["SLOT_" .. slot.key]
    if equipped then
        lines[#lines + 1] = L.CURRENT .. ": " .. equipped.name
            .. (row.equippedScore and string.format(" (%s %.2f)", L.SCORE, row.equippedScore) or "")
    else
        lines[#lines + 1] = L.CURRENT .. ": " .. L.SLOT_EMPTY
    end
    local pick = row and (row.ownedUpgrade or row.acquire[1])
    if pick then
        lines[#lines + 1] = L.RECOMMENDED .. ": " .. pick.item.name
            .. string.format(" (%s %.2f)", L.SCORE, pick.score)
        lines[#lines + 1] = (pick.owned and L.EQUIP_NOW or L.ACQUIRE) .. " — "
            .. (pick.availabilityNote or "")
    end
    if row and row.blocked then lines[#lines + 1] = row.blocked end
    return table.concat(lines, "\n")
end

local function layout(parent, content, rows, char)
    local bySlot = {}
    for _, row in ipairs(rows or {}) do bySlot[row.slot.id] = row end

    local area = buildModelArea(parent)
    area:SetPoint("TOP", 0, -4)

    slotButtons = {}
    local function place(slotIDs, anchorPoint, relativePoint, xOff)
        local previous
        for _, slotID in ipairs(slotIDs) do
            local slot
            for _, candidate in ipairs(ns.Util.SLOTS) do
                if candidate.id == slotID then slot = candidate end
            end
            if slot then
                local button = W.SlotButton(parent, 40)
                if previous then
                    button:SetPoint("TOP", previous, "BOTTOM", 0, -4)
                else
                    button:SetPoint(anchorPoint, area, relativePoint, xOff, 0)
                end
                local row = bySlot[slotID]
                local equippedID = row and row.equippedID
                local item = equippedID and ns.Gear.Item(equippedID)
                local pick = row and (row.ownedUpgrade or row.acquire[1])
                local badge, badgeColor
                if pick and pick.owned then
                    badge, badgeColor = "o", "good"      -- owned upgrade waiting in the bags
                elseif pick then
                    badge, badgeColor = "+", "warn"      -- an upgrade exists, not owned yet
                end
                button:SetItem(equippedID, item, badge, badgeColor)
                button.emptyText = describeSlot(slot, row, char)
                button.detail = describeSlot(slot, row, char)
                slotButtons[slotID] = button
                previous = button
            end
        end
    end

    place(LEFT, "TOPRIGHT", "TOPLEFT", -6)
    place(RIGHT, "TOPLEFT", "TOPRIGHT", 6)

    local previous
    for _, slotID in ipairs(BOTTOM) do
        local slot
        for _, candidate in ipairs(ns.Util.SLOTS) do
            if candidate.id == slotID then slot = candidate end
        end
        if slot then
            local button = W.SlotButton(parent, 40)
            if previous then
                button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
            else
                button:SetPoint("TOP", area, "BOTTOM", -90, -8)
            end
            local row = bySlot[slotID]
            local equippedID = row and row.equippedID
            button:SetItem(equippedID, equippedID and ns.Gear.Item(equippedID))
            button.emptyText = describeSlot(slot, row, char)
            button.detail = button.emptyText
            slotButtons[slotID] = button
            previous = button
        end
    end

    return area
end

UI.drawers.character = function(content)
    local char = ns.Char()
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT_HEADER, 0, "warn")
        return
    end

    local profileID, role, status = UI.CurrentProfile()
    W.Text(content, T.Wrap("gold", L.NAV_CHARACTER), T.FONT_HEADER)

    if not profileID then
        W.Text(content, (status and status.reason) or L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        if status and status.gap then
            W.Text(content, status.gap.reason, T.FONT_SMALL, 0, "textDim")
        end
        W.Text(content, L.NOT_EXTRAPOLATED, T.FONT_DISABLED, 0, "textDim")
    end

    local rows = profileID and ns.Gear.Report(char, profileID, { limit = 3 }) or nil

    -- The model and the slot ring live in their own fixed-height holder so the scroller can
    -- place text beneath them.
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(content._y or 0))
    holder:SetSize(content:GetWidth(), 400)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = holder
    layout(holder, content, rows, char)
    W.Advance(content, 410)

    W.Text(content, L.SLOT_LEGEND, T.FONT_DISABLED, 0, "textDim")
    W.Advance(content, 6)

    if not rows then return end

    W.Text(content, T.Wrap("gold", L.COMPARISON), T.FONT)
    for _, row in ipairs(rows) do
        local pick = row.ownedUpgrade or row.acquire[1]
        if pick then
            local equipped = row.equippedID and ns.Gear.Item(row.equippedID)
            local marks = {}
            marks[#marks + 1] = pick.classicDerived
                and T.Wrap("warn", L.CLASSIC_DERIVED) or T.Wrap("textDim", L.FOREVER_CLIENT_STATS)
            marks[#marks + 1] = pick.availability == "confirmed"
                and T.Wrap("good", L.AVAIL_CONFIRMED)
                or T.Wrap("warn", pick.availability == "future" and L.AVAIL_FUTURE
            or pick.availability == "unverified" and L.AVAIL_UNVERIFIED or L.AVAIL_UNKNOWN)
            W.ItemRow(content, pick.itemID, pick.item, {
                value = string.format("%+.2f", pick.score - (row.equippedScore or 0)),
                meta = string.format("%s · %s", L["SLOT_" .. row.slot.key],
                    equipped and equipped.name or L.SLOT_EMPTY),
                detail = {
                    string.format("%s → %s", equipped and equipped.name or L.SLOT_EMPTY,
                        pick.item.name),
                    table.concat(marks, "   "),
                    pick.availabilityNote,
                },
            }, 4)
        end
    end
end
