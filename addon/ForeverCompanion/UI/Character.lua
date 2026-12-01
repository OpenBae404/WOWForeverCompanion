local ADDON, ns = ...

-- Character & Gear: two columns.
--   Left  — the player's model, the equipment ring, gear score, ownership progress.
--   Right — what to do next, grouped by where it is, then the compact gear list.
--
-- The 3D model widget type cannot be verified from an API dump, because widget types are
-- strings passed to CreateFrame rather than globals, so it is feature-detected and falls back
-- to the slot grid alone.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

local LEFT_SLOTS = { 1, 2, 3, 15, 5, 9 }
local RIGHT_SLOTS = { 10, 6, 7, 8, 11, 12 }
local BOTTOM_SLOTS = { 13, 14, 16, 17, 18 }

local function slotByID(slotID)
    for _, slot in ipairs(ns.Util.SLOTS) do
        if slot.id == slotID then return slot end
    end
end

local function tryModel(parent)
    for _, widgetType in ipairs({ "DressUpModel", "PlayerModel" }) do
        local ok, frame = pcall(CreateFrame, widgetType, nil, parent)
        if ok and frame and frame.SetUnit and pcall(frame.SetUnit, frame, "player") then
            return frame
        end
        if ok and frame then frame:Hide() end
    end
end

local function buildModel(parent)
    local area = CreateFrame("Frame", nil, parent)
    area:SetSize(176, 260)
    T.Backdrop(area, "panelAlt", "border")
    local model = tryModel(area)
    if model then
        model:SetAllPoints()
        pcall(model.SetPortraitZoom, model, 0.35)
        model.rotation, model.zoom = 0.4, 0.35
        pcall(model.SetRotation, model, model.rotation)
        model:EnableMouse(true)
        model:EnableMouseWheel(true)
        model:SetScript("OnMouseDown", function(self) self.dragging = true end)
        model:SetScript("OnMouseUp", function(self) self.dragging, self.lastX = false, nil end)
        model:SetScript("OnUpdate", function(self)
            if not self.dragging then return end
            local x = GetCursorPosition()
            if self.lastX then
                self.rotation = self.rotation + (x - self.lastX) * 0.02
                pcall(self.SetRotation, self, self.rotation)
            end
            self.lastX = x
        end)
        model:SetScript("OnMouseWheel", function(self, delta)
            self.zoom = math.max(0, math.min(1, self.zoom + delta * 0.08))
            pcall(self.SetPortraitZoom, self, self.zoom)
        end)
        area.model = model
    else
        local note = W.FontString(area, T.FONT_DISABLED, "textDim")
        note:SetPoint("TOPLEFT", 6, -6)
        note:SetPoint("BOTTOMRIGHT", -6, 6)
        note:SetJustifyH("LEFT")
        note:SetText(L.MODEL_UNAVAILABLE)
    end
    return area
end

--- One slot button, showing either what is worn or what is targeted.
local function fillSlot(button, slot, row, showTarget, char)
    local equippedID = row and row.equippedID
    local pick = row and (row.ownedUpgrade or row.acquire[1])
    local shownID = (showTarget and pick and pick.itemID) or equippedID
    local item = shownID and ns.Gear.Item(shownID) or nil

    local badge, colour
    if pick then
        badge = pick.owned and "o" or "+"
        colour = pick.owned and "good" or "warn"
    end
    button:SetItem(shownID, item, badge, colour)

    local lines = { L["SLOT_" .. slot.key] }
    local equipped = equippedID and ns.Gear.Item(equippedID)
    lines[#lines + 1] = L.CURRENT .. ": " .. (equipped and equipped.name or L.SLOT_EMPTY)
        .. (row and row.equippedScore and string.format(" (%s %.2f)", L.SCORE,
            row.equippedScore) or "")
    if pick then
        lines[#lines + 1] = L.RECOMMENDED .. ": " .. pick.item.name
            .. string.format(" (%s %.2f)", L.SCORE, pick.score)
        lines[#lines + 1] = (pick.owned and L.EQUIP_NOW or L.ACQUIRE) .. " — "
            .. (pick.availabilityNote or "")
    end
    if row and row.blocked then lines[#lines + 1] = row.blocked end
    button.emptyText = table.concat(lines, "\n")
    button.tooltipExtra = button.emptyText
end

UI.drawers.character = function(content)
    local char = ns.Char()
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT_HEADER, 0, "warn")
        return
    end

    local profileID, role, status = UI.CurrentProfile()
    local rows = profileID and ns.Gear.Report(char, profileID, { limit = 3 }) or nil
    local bySlot = {}
    for _, row in ipairs(rows or {}) do bySlot[row.slot.id] = row end

    local showTarget = ns.db.settings.showTarget == true
    local width = content:GetWidth() or 760
    local leftWidth = 300

    local board = CreateFrame("Frame", nil, content)
    board:SetPoint("TOPLEFT", 0, -(content._y or 0))
    board:SetSize(width, 430)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = board

    -- LEFT COLUMN ----------------------------------------------------------------------
    local left = CreateFrame("Frame", nil, board)
    left:SetPoint("TOPLEFT")
    left:SetSize(leftWidth, 430)

    local toggle = W.Button(left, showTarget and L.SHOW_CURRENT or L.SHOW_TARGET, function()
        ns.db.settings.showTarget = not showTarget
        UI.Refresh()
    end, 150)
    toggle:SetPoint("TOPLEFT", 60, 0)

    local area = buildModel(left)
    area:SetPoint("TOP", 0, -26)

    local function place(list, anchor, relative, xOff)
        local previous
        for _, slotID in ipairs(list) do
            local slot = slotByID(slotID)
            if slot then
                local button = W.SlotButton(left, 36)
                if previous then button:SetPoint("TOP", previous, "BOTTOM", 0, -3)
                else button:SetPoint(anchor, area, relative, xOff, 0) end
                fillSlot(button, slot, bySlot[slotID], showTarget, char)
                previous = button
            end
        end
    end
    place(LEFT_SLOTS, "TOPRIGHT", "TOPLEFT", -4)
    place(RIGHT_SLOTS, "TOPLEFT", "TOPRIGHT", 4)

    local previous
    for _, slotID in ipairs(BOTTOM_SLOTS) do
        local slot = slotByID(slotID)
        if slot then
            local button = W.SlotButton(left, 36)
            if previous then button:SetPoint("LEFT", previous, "RIGHT", 3, 0)
            else button:SetPoint("TOP", area, "BOTTOM", -78, -6) end
            fillSlot(button, slot, bySlot[slotID], showTarget, char)
            previous = button
        end
    end

    -- Gear score and target ownership.
    local currentScore, targetScore = 0, 0
    for _, row in ipairs(rows or {}) do
        currentScore = currentScore + (row.equippedScore or 0)
        local pick = row.ownedUpgrade or row.acquire[1]
        targetScore = targetScore + (pick and pick.score or row.equippedScore or 0)
    end
    -- "No upgrade found" is not "you own the best item": a slot with no data, and an off hand a
    -- two-hander blocked, used to be counted as complete here (review finding RC1-P1-3).
    local progress = ns.Gear.TargetProgress(rows, char)

    local scoreText = W.FontString(left, T.FONT_HEADER)
    scoreText:SetPoint("TOP", area, "BOTTOM", 0, -56)
    scoreText:SetTextColor(unpack(T.COLOR.gold))
    scoreText:SetText(string.format("%.1f", currentScore))
    local scoreSub = W.FontString(left, T.FONT_DISABLED, "textDim")
    scoreSub:SetPoint("TOP", scoreText, "BOTTOM", 0, -2)
    scoreSub:SetText(rows and string.format(L.SCORE_VS_TARGET, targetScore,
        targetScore - currentScore) or "")

    -- Segmented target bar: one segment per slot, one colour per target state.
    local STATE_COLOR = {
        [ns.Gear.TARGET_EQUIPPED] = "good",
        [ns.Gear.TARGET_OWNED]    = "warn",
        [ns.Gear.TARGET_MISSING]  = "row",
        [ns.Gear.TARGET_BLOCKED]  = "goldDim",
        [ns.Gear.TARGET_UNKNOWN]  = "panelAlt",
        [ns.Gear.TARGET_NA]       = "panelAlt",
    }
    local total = progress.slots
    local barHolder = CreateFrame("Frame", nil, left)
    barHolder:SetPoint("TOP", scoreSub, "BOTTOM", 0, -6)
    barHolder:SetSize(leftWidth - 30, 12)
    if total > 0 then
        local segment = (barHolder:GetWidth() - (total - 1) * 2) / total
        for index = 1, total do
            local cell = barHolder:CreateTexture(nil, "ARTWORK")
            cell:SetSize(segment, 12)
            cell:SetPoint("LEFT", (index - 1) * (segment + 2), 0)
            local c = T.COLOR[STATE_COLOR[progress.states[index]] or "panelAlt"]
            cell:SetColorTexture(c[1], c[2], c[3], 0.95)
        end
    end
    local barLabel = W.FontString(left, T.FONT_DISABLED, "textDim")
    barLabel:SetPoint("TOP", barHolder, "BOTTOM", 0, -3)
    barLabel:SetText(string.format(L.TARGETS_EQUIPPED, progress.equipped, progress.decided))
    local barSub = W.FontString(left, T.FONT_DISABLED, "textDim")
    barSub:SetPoint("TOP", barLabel, "BOTTOM", 0, -2)
    barSub:SetText(string.format(L.TARGETS_BREAKDOWN,
        progress.owned, progress.missing, progress.undetermined))

    -- RIGHT COLUMN ---------------------------------------------------------------------
    local right = CreateFrame("Frame", nil, board)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
    right:SetPoint("BOTTOMRIGHT")
    right._y = 0

    if not profileID then
        W.Text(right, (status and status.reason) or L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        if status and status.gap then
            W.Text(right, status.gap.reason, T.FONT_SMALL, 0, "textDim")
        end
        W.Advance(content, 440)
        return
    end

    W.Text(right, T.Wrap("gold", L.NEXT_ACTIONS), T.FONT)

    -- Group obtainable upgrades by where they come from, best first.
    local byPlace, order = {}, {}
    for _, row in ipairs(rows) do
        local candidate = row.acquire[1]
        if candidate then
            for _, ref in ipairs(ns.Data.ItemSources[candidate.itemID] or {}) do
                local shared = ns.Data.Sources[ref.s]
                local prov = shared and ns.Data.Prov[shared.prov]
                if shared and prov and prov.phase == ns.Data.Manifest.currentPhase then
                    local place = shared.zone or shared.name or L.UNAVAILABLE
                    if not byPlace[place] then
                        byPlace[place] = { place = place, entries = {}, gain = 0 }
                        order[#order + 1] = byPlace[place]
                    end
                    local group = byPlace[place]
                    group.entries[#group.entries + 1] = { row = row, candidate = candidate }
                    group.gain = group.gain + (candidate.score - (row.equippedScore or 0))
                    break
                end
            end
        end
    end
    table.sort(order, function(a, b)
        if #a.entries ~= #b.entries then return #a.entries > #b.entries end
        return a.gain > b.gain
    end)

    if #order == 0 then
        W.Text(right, L.NO_ACTIONS, T.FONT_SMALL, 0, "textDim")
    else
        for index, group in ipairs(order) do
            if index > 4 then break end
            W.Text(right, string.format("%s  %s", T.Wrap("gold", group.place),
                T.Wrap("textDim", string.format(L.UPGRADES_HERE, #group.entries))),
                T.FONT_SMALL)
            for _, entry in ipairs(group.entries) do
                W.ItemRow(right, entry.candidate.itemID, entry.candidate.item, {
                    value = string.format("%+.2f",
                        entry.candidate.score - (entry.row.equippedScore or 0)),
                    meta = L["SLOT_" .. entry.row.slot.key],
                    detail = { entry.candidate.availabilityNote },
                }, 8)
            end
        end
    end

    W.Advance(right, 6)
    W.Text(right, T.Wrap("gold", L.COMPARISON), T.FONT)
    local shown = 0
    for _, row in ipairs(rows) do
        local pick = row.ownedUpgrade or row.acquire[1]
        if pick and shown < 8 then
            shown = shown + 1
            local equipped = row.equippedID and ns.Gear.Item(row.equippedID)
            W.ItemRow(right, pick.itemID, pick.item, {
                value = string.format("%+.2f", pick.score - (row.equippedScore or 0)),
                meta = string.format("%s · %s", L["SLOT_" .. row.slot.key],
                    equipped and equipped.name or L.SLOT_EMPTY),
                detail = {
                    pick.owned and L.EQUIP_NOW or L.ACQUIRE,
                    pick.availabilityNote,
                    pick.classicDerived and L.CLASSIC_DERIVED or L.FOREVER_CLIENT_STATS,
                },
            }, 8)
        end
    end

    W.Advance(content, 440)
    W.Text(content, L.SLOT_LEGEND, T.FONT_DISABLED, 0, "textDim")
end
