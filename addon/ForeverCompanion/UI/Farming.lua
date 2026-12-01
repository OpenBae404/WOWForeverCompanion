local ADDON, ns = ...

-- The gold farming advisor and the manual session tracker.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

local READINESS_COLOR = { ready = "good", unknown = "warn", ["not-ready"] = "bad" }
local READINESS_LABEL = { ready = "READY", unknown = "READY_UNKNOWN",
                          ["not-ready"] = "NOT_READY" }

local function incomeText(income)
    if not income or income.confidence == "UNAVAILABLE" then
        return T.Wrap("textDim", L.INCOME_UNKNOWN)
    end
    local parts = {}
    if income.low and income.high then
        parts[#parts + 1] = string.format("%.0f-%.0fg/h", income.low, income.high)
    elseif income.typical then
        parts[#parts + 1] = string.format("~%.0fg/h", income.typical)
    end
    if income.typical and income.low then
        parts[#parts + 1] = string.format("(%s %.0f)", L.TYPICAL, income.typical)
    end
    return table.concat(parts, " ")
end

UI.drawers.gold = function(content)
    local char = ns.Char()
    W.Text(content, T.Wrap("gold", L.NAV_GOLD), T.FONT_HEADER)
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT, 0, "warn")
        return
    end
    local _, role = UI.CurrentProfile()

    -- Session tracker -------------------------------------------------------------------
    local summary = ns.Farming.Summary(char)
    local bar = CreateFrame("Frame", nil, content)
    bar:SetPoint("TOPLEFT", 0, -(content._y or 0))
    bar:SetSize(content:GetWidth(), 24)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = bar

    local start = W.Button(bar, summary and L.SESSION_STOP or L.SESSION_START, function()
        if ns.Farming.Active() then
            local done = ns.Farming.Stop(char)
            if done then
                print("|cff80c0ffForeverCompanion|r: " .. L.SESSION_SAVED:format(
                    done.label, ns.Util.Money(done.realized or 0)))
            end
        else
            local ok, why = ns.Farming.Start("farm")
            if not ok then print("|cff80c0ffForeverCompanion|r: " .. tostring(why)) end
        end
        UI.Refresh()
    end, 110)
    start:SetPoint("LEFT")
    local reset = W.Button(bar, L.SESSION_RESET, function()
        ns.Farming.Reset()
        UI.Refresh()
    end, 90)
    reset:SetPoint("LEFT", start, "RIGHT", 6, 0)
    W.Advance(content, 30)

    if summary then
        W.Field(content, L.SESSION_ELAPSED, string.format("%d min", summary.elapsed / 60))
        W.Field(content, L.SESSION_REALIZED,
            summary.realized and ns.Util.Money(summary.realized) or L.UNAVAILABLE)
        W.Field(content, L.SESSION_HELD, string.format("%s (%d %s)",
            ns.Util.Money(summary.heldValue), summary.unpricedItems, L.UNPRICED))
        W.Field(content, L.SESSION_COSTS, string.format("%s + %s",
            ns.Util.Money(summary.repairs), ns.Util.Money(summary.consumed)))
        if summary.grossPerHour then
            W.Field(content, L.SESSION_GROSS,
                string.format("%.1fg/h", summary.grossPerHour / 10000))
            W.Field(content, L.SESSION_NET,
                string.format("%.1fg/h", summary.netPerHour / 10000))
            W.Field(content, L.SESSION_ESTIMATED,
                string.format("%.1fg/h", summary.estimatedPerHour / 10000))
        end
        W.Text(content, L.SESSION_DOUBLE_COUNT, T.FONT_DISABLED, 0, "textDim")
    else
        local history = ns.Farming.History()
        if #history > 0 then
            W.Text(content, L.SESSION_HISTORY, T.FONT_SMALL)
            for i = #history, math.max(#history - 4, 1), -1 do
                local past = history[i]
                W.Field(content, past.label or "?", string.format("%d min · %s · %s",
                    (past.elapsed or 0) / 60,
                    ns.Util.Money(past.realized or 0),
                    past.netPerHour and string.format("%.1fg/h", past.netPerHour / 10000)
                        or L.UNAVAILABLE), 12)
            end
        end
    end

    W.Advance(content, 8)
    W.Text(content, T.Wrap("gold", L.FARMS), T.FONT)

    for _, entry in ipairs(ns.Farming.Ranked(char, role)) do
        local farm = entry.farm
        local prov = ns.Data.Prov[farm.prov]
        W.Text(content, string.format("%s  %s  %s",
            T.Wrap("gold", farm.name),
            T.Wrap(READINESS_COLOR[entry.readiness], L[READINESS_LABEL[entry.readiness]]),
            incomeText(farm.income)), T.FONT_SMALL)
        W.Text(content, string.format("%s · %s%s", farm.zone, farm.kind,
            farm.profession and (" · " .. farm.profession.name) or ""),
            T.FONT_DISABLED, 12, "textDim")
        if farm.route then
            W.Text(content, farm.route, T.FONT_DISABLED, 12, "textDim")
        end
        if farm.pullStrategy then
            W.Text(content, farm.pullStrategy, T.FONT_DISABLED, 12, "textDim")
        end
        if #farm.loot > 0 then
            W.Text(content, L.LOOT .. ": " .. table.concat(farm.loot, ", "),
                T.FONT_DISABLED, 12, "textDim")
        end
        for _, reason in ipairs(entry.reasons) do
            W.Text(content, T.Wrap("bad", "- " .. reason), T.FONT_DISABLED, 12)
        end
        for _, unknown in ipairs(entry.unknowns) do
            W.Text(content, T.Wrap("warn", "? " .. unknown), T.FONT_DISABLED, 12)
        end
        local confidence = farm.income and farm.income.confidence or "UNAVAILABLE"
        W.Text(content, string.format("%s: %s · %s · %s", L.SOURCE, confidence,
            prov and prov.retrieved or "?", prov and prov.source_url or "?"),
            T.FONT_DISABLED, 12, "textDim")
        if farm.caveat then
            W.Text(content, T.Wrap("warn", farm.caveat), T.FONT_DISABLED, 12)
        end
        W.Advance(content, 6)
    end

    local meta = ns.Data.FarmMeta or {}
    if meta.runCap then
        W.Advance(content, 6)
        W.Text(content, T.Wrap("warn", meta.runCap.stated), T.FONT_SMALL)
        W.Text(content, meta.runCap.caveat or "", T.FONT_DISABLED, 12, "textDim")
    end
    for _, gap in ipairs(meta.gaps or {}) do
        W.Text(content, "- " .. gap.reason, T.FONT_DISABLED, 0, "textDim")
    end
end
