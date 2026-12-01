local ADDON, ns = ...

-- The gear planner: one row per slot, current against recommended, with alternatives,
-- acquisition source, confidence and availability. Filters and saved lists sit on top.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

local state = { filter = "confirmed", search = "", expanded = {}, list = nil }
UI.plannerState = state

local function sourceLines(itemID, limit)
    local out = {}
    for _, ref in ipairs(ns.Data.ItemSources[itemID] or {}) do
        local shared = ns.Data.Sources[ref.s]
        if shared then
            local bits = { shared.kind }
            if shared.name then bits[#bits + 1] = shared.name end
            if shared.zone then bits[#bits + 1] = "(" .. shared.zone .. ")" end
            if shared.kind == "drop" then
                bits[#bits + 1] = ref.chance and string.format("%.1f%%", ref.chance)
                    or L.UNAVAILABLE
            end
            if ref.extra then bits[#bits + 1] = ref.extra end
            out[#out + 1] = table.concat(bits, " ")
        end
        if #out >= (limit or 3) then break end
    end
    return out
end

local function marksFor(candidate)
    local marks = {}
    marks[#marks + 1] = candidate.classicDerived
        and T.Wrap("warn", L.CLASSIC_DERIVED) or T.Wrap("textDim", L.FOREVER_CLIENT_STATS)
    if candidate.availability == "confirmed" then
        marks[#marks + 1] = T.Wrap("good", L.AVAIL_CONFIRMED)
    elseif candidate.availability == "future" then
        marks[#marks + 1] = T.Wrap("warn", L.AVAIL_FUTURE)
    elseif candidate.availability == "unverified" then
        marks[#marks + 1] = T.Wrap("warn", L.AVAIL_UNVERIFIED)
    elseif candidate.availability == "faction" then
        marks[#marks + 1] = T.Wrap("bad", L.AVAIL_FACTION)
    elseif candidate.availability == "class" then
        marks[#marks + 1] = T.Wrap("bad", L.AVAIL_CLASS)
    else
        marks[#marks + 1] = T.Wrap("bad", L.AVAIL_UNKNOWN)
    end
    if candidate.item.reqRep then
        marks[#marks + 1] = T.Wrap("textDim", L.NEEDS_REP:format(candidate.item.reqRep))
    end
    return table.concat(marks, "  ")
end

local function statDelta(candidate, equipped)
    if not equipped then return "" end
    local parts = {}
    local stats = {}
    for stat in pairs(candidate.item.stats or {}) do stats[stat] = true end
    for stat in pairs(equipped.stats or {}) do stats[stat] = true end
    local ordered = {}
    for stat in pairs(stats) do ordered[#ordered + 1] = stat end
    table.sort(ordered)
    for _, stat in ipairs(ordered) do
        local a = (candidate.item.stats or {})[stat] or 0
        local b = (equipped.stats or {})[stat] or 0
        if a ~= b then
            parts[#parts + 1] = string.format("%+d %s", a - b, stat)
        end
    end
    local armorA = candidate.item.armor or 0
    local armorB = equipped.armor or 0
    if armorA ~= armorB then
        table.insert(parts, 1, string.format("%+d armor", armorA - armorB))
    end
    return table.concat(parts, ", ")
end

UI.drawers.planner = function(content)
    local char = ns.Char()
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT_HEADER, 0, "warn")
        return
    end
    local profileID, role, status = UI.CurrentProfile()
    if not profileID then
        W.Text(content, T.Wrap("gold", L.NAV_PLANNER), T.FONT_HEADER)
        W.Text(content, (status and status.reason) or L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        if status and status.gap then
            W.Text(content, status.gap.reason, T.FONT_SMALL, 0, "textDim")
        end
        return
    end

    local profile = ns.Gear.Profile(profileID)
    W.Text(content, T.Wrap("gold", L.NAV_PLANNER .. "  —  " .. profile.label), T.FONT_HEADER)
    W.Text(content, profile.scope, T.FONT_DISABLED, 0, "textDim")

    local weights = {}
    for stat, weight in pairs(ns.Gear.Weights(profileID) or {}) do
        weights[#weights + 1] = { stat = stat, weight = weight }
    end
    table.sort(weights, function(a, b) return a.weight > b.weight end)
    local shown = {}
    for _, entry in ipairs(weights) do
        shown[#shown + 1] = string.format("%s %.2f", entry.stat, entry.weight)
    end
    W.Text(content, table.concat(shown, "   "), T.FONT_SMALL, 0, "textDim")
    W.Advance(content, 4)

    -- Controls row
    local controls = CreateFrame("Frame", nil, content)
    controls:SetPoint("TOPLEFT", 0, -(content._y or 0))
    controls:SetSize(content:GetWidth(), 24)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = controls

    local search = W.SearchBox(controls, L.SEARCH, function(text)
        state.search = text
        if UI.plannerRedraw then UI.plannerRedraw() end
    end)
    search:SetPoint("LEFT")
    search:SetText(state.search or "")

    local lists = ns.Lists.Names(profileID)
    local saveButton = W.Button(controls, L.SAVE_LIST, function()
        local rows = ns.Gear.Report(char, profileID, { limit = 3 })
        local name = L.LIST_DEFAULT_NAME
        ns.Lists.Save(profileID, name, ns.Lists.FromReport(rows))
        print("|cff80c0ffForeverCompanion|r: " .. L.LIST_SAVED:format(name))
        UI.Refresh()
    end, 150)
    saveButton:SetPoint("LEFT", search, "RIGHT", 8, 0)

    W.Advance(content, 28)

    if #lists > 0 then
        local line = {}
        for _, name in ipairs(lists) do
            local list = ns.Lists.Get(profileID, name)
            local have, total = ns.Lists.Progress(list, char)
            line[#line + 1] = string.format("%s %d/%d", name, have, total)
        end
        W.Text(content, T.Wrap("textDim", L.SAVED_LISTS .. ": ") .. table.concat(line, "  ·  "),
            T.FONT_SMALL)
    end

    -- Gather every candidate once so the filter counts are honest.
    local rows = ns.Gear.Report(char, profileID, { limit = 6, requireObtainable = false })
    if not rows then
        W.Text(content, L.NO_SCORE, T.FONT, 0, "bad")
        return
    end

    local all = {}
    for _, row in ipairs(rows) do
        for _, candidate in ipairs(row.acquire) do all[#all + 1] = candidate end
        if row.ownedUpgrade then all[#all + 1] = row.ownedUpgrade end
    end
    local counts = ns.Filters.Counts(all)

    local entries = {}
    for _, def in ipairs(ns.Filters.DEFS) do
        entries[#entries + 1] = {
            key = def.key,
            label = string.format("%s %d", L["FILTER_" .. def.label], counts[def.key] or 0),
            tooltip = L["FILTER_TIP_" .. def.label],
        }
    end
    local bar = W.FilterBar(content, entries, function(key)
        state.filter = key
        if UI.plannerRedraw then UI.plannerRedraw() end
    end)
    bar:SetPoint("TOPLEFT", 0, -(content._y or 0))
    content._pool[#content._pool + 1] = bar
    bar.active = state.filter
    for key, button in pairs(bar.buttons) do
        local on = key == state.filter
        T.SetBackdropColor(button, on and "selected" or "panelAlt")
        button.label:SetTextColor(unpack(on and T.COLOR.gold or T.COLOR.textDim))
    end
    W.Advance(content, bar:GetHeight() + 6)

    local shownAny = false
    for _, row in ipairs(rows) do
        local pool = {}
        if row.ownedUpgrade then pool[#pool + 1] = row.ownedUpgrade end
        for _, candidate in ipairs(row.acquire) do pool[#pool + 1] = candidate end
        local kept = ns.Filters.Apply(pool, state.filter, state.search)
        if #kept > 0 then
            shownAny = true
            local equipped = row.equippedID and ns.Gear.Item(row.equippedID)
            W.Text(content, string.format("%s  %s  %s",
                T.Wrap("gold", L["SLOT_" .. row.slot.key]),
                T.Wrap("textDim", "—"),
                equipped and (T.QualityHex(equipped.quality) .. equipped.name .. "|r"
                    .. (row.equippedScore and string.format("  %s %.2f", L.SCORE,
                        row.equippedScore) or ""))
                    or T.Wrap("textDim", L.SLOT_EMPTY)), T.FONT_SMALL)
            if row.blocked then
                W.Text(content, row.blocked, T.FONT_DISABLED, 12, "textDim")
            end
            for index, candidate in ipairs(kept) do
                local sources = sourceLines(candidate.itemID, 3)
                local delta = statDelta(candidate, equipped)
                -- The row shows one short meta column; everything long is in the tooltip.
                W.ItemRow(content, candidate.itemID, candidate.item, {
                    value = string.format("%+.2f", candidate.score - (row.equippedScore or 0)),
                    meta = (candidate.owned and (L.EQUIP_NOW .. " · ") or "")
                        .. (sources[1] or L.UNAVAILABLE),
                    detail = {
                        string.format("%s %.2f", L.SCORE, candidate.score),
                        delta ~= "" and delta or nil,
                        marksFor(candidate),
                        candidate.availabilityNote,
                        table.concat(sources, "\n"),
                    },
                }, index == 1 and 12 or 24)
            end
            W.Advance(content, 4)
        end
    end

    if not shownAny then
        W.Text(content, L.FILTER_EMPTY, T.FONT, 0, "textDim")
    end

    local excluded = ns.Gear.LastExcludedCount()
    if excluded > 0 and state.filter == "confirmed" then
        W.Advance(content, 6)
        W.Text(content, L.EXCLUDED_NOT_OBTAINABLE:format(excluded), T.FONT_DISABLED, 0, "textDim")
    end
end

UI.plannerRedraw = function() UI.Refresh() end
