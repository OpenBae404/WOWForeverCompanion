local ADDON, ns = ...

-- The gold farming advisor and the session tracker.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

local READINESS_COLOR = { ready = "good", unknown = "warn", ["not-ready"] = "bad" }
local READINESS_LABEL = { ready = "READY", unknown = "READY_UNKNOWN",
                          ["not-ready"] = "NOT_READY" }

local DIM_COLOR = { eligible = "good", ineligible = "bad", unknown = "warn" }
local DIM_LABEL = { eligible = "DIM_ELIGIBLE", ineligible = "DIM_INELIGIBLE",
                    unknown = "DIM_UNKNOWN" }

local function gold(copper)
    return string.format("%.1fg", (copper or 0) / 10000)
end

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

--- One dimension line: name, state, and the reason the state was reached.
local function dimensionLine(content, key, d)
    if not d then return end
    W.Text(content, string.format("%s: %s — %s",
        L[key], T.Wrap(DIM_COLOR[d.state] or "textDim", L[DIM_LABEL[d.state] or "DIM_UNKNOWN"]),
        d.reason), T.FONT_DISABLED, 12, "textDim")
end

--- The session panel. Every figure is labelled for what it is; nothing is called revenue
--- unless the client said where it came from.
local function drawSession(content, summary)
    local report = ns.Ledger.Report()

    W.Field(content, L.SESSION_ELAPSED, string.format("%d min", summary.elapsed / 60))
    W.Field(content, L.SESSION_START_MONEY, ns.Util.Money(summary.startMoney))
    W.Field(content, L.SESSION_END_MONEY,
        summary.endMoney and ns.Util.Money(summary.endMoney) or L.UNAVAILABLE)
    W.Field(content, L.SESSION_NET_CASH, ns.Util.Money(summary.netCash))

    W.Advance(content, 4)
    W.Field(content, L.SESSION_LOOT_COIN, ns.Util.Money(summary.lootCoin), 12)
    W.Field(content, L.SESSION_VENDOR_IN, ns.Util.Money(summary.vendorIn), 12)
    W.Field(content, L.SESSION_ATTRIBUTABLE, ns.Util.Money(summary.attributableRevenue), 12)
    W.Field(content, L.SESSION_VENDOR_OUT, ns.Util.Money(summary.vendorOut), 12)
    if summary.taxiOut > 0 then
        W.Field(content, L.SESSION_TAXI_OUT, ns.Util.Money(summary.taxiOut), 12)
    end
    if summary.nonFarmingIn > 0 or summary.nonFarmingOut > 0 then
        W.Field(content, L.SESSION_NON_FARMING, string.format("+%s / -%s",
            ns.Util.Money(summary.nonFarmingIn), ns.Util.Money(summary.nonFarmingOut)), 12)
    end
    if summary.unclassifiedMovements > 0 then
        W.Field(content, L.SESSION_UNCLASSIFIED, string.format("+%s / -%s (%d)",
            ns.Util.Money(summary.unclassifiedIn), ns.Util.Money(summary.unclassifiedOut),
            summary.unclassifiedMovements), 12)
        W.Text(content, L.SESSION_UNCLASSIFIED_NOTE, T.FONT_DISABLED, 12, "textDim")
    end
    W.Text(content, L.SESSION_VENDOR_OUT_NOTE, T.FONT_DISABLED, 12, "textDim")

    -- Unsold loot, kept entirely apart from realised cash.
    W.Advance(content, 4)
    W.Field(content, L.SESSION_HELD, string.format("%s (%d %s)",
        ns.Util.Money(summary.inventoryValue), summary.lootCount, L.LOOT))
    W.Text(content, string.format("%s: %s", L.PRICE_SOURCE, string.format(L.PRICE_MIXED,
        ns.Util.Money(summary.inventoryMarketValue),
        ns.Util.Money(summary.inventoryVendorValue))), T.FONT_DISABLED, 12, "textDim")
    if summary.inventoryPriceDate then
        W.Text(content, string.format("%s · %s", summary.inventoryPriceDate,
            L.PRICE_VENDOR_NOTE), T.FONT_DISABLED, 12, "textDim")
    else
        W.Text(content, L.PRICE_VENDOR_NOTE, T.FONT_DISABLED, 12, "textDim")
    end
    if summary.unpricedItems > 0 then
        W.Text(content, T.Wrap("warn", string.format(L.PRICE_UNPRICED, summary.unpricedItems)),
            T.FONT_DISABLED, 12)
    end

    W.Advance(content, 4)
    W.Field(content, L.SESSION_ESTIMATED_PROFIT, ns.Util.Money(summary.estimatedProfit))
    W.Field(content, L.SESSION_PER_HOUR, gold(summary.netCashPerHour), 12)
    W.Text(content, L.SESSION_ESTIMATE_NOTE, T.FONT_DISABLED, 0, "textDim")
    W.Text(content, L.SESSION_DOUBLE_COUNT, T.FONT_DISABLED, 0, "textDim")

    -- Say when the tracker is not wired to anything, so a row of zeroes is not mistaken for a
    -- quiet session.
    if #report.fired == 0 then
        W.Text(content, T.Wrap("warn", L.SESSION_NO_EVENTS), T.FONT_DISABLED, 0)
    end
    if #report.refused > 0 then
        W.Text(content, T.Wrap("warn",
            string.format(L.SESSION_EVENTS_REFUSED, table.concat(report.refused, ", "))),
            T.FONT_DISABLED, 0)
    end
    if not summary.moneyReadable then
        W.Text(content, T.Wrap("bad", L.SESSION_MONEY_UNREADABLE), T.FONT_DISABLED, 0)
    end
    if not summary.bagsReadable then
        W.Text(content, T.Wrap("bad", L.SESSION_BAGS_UNREADABLE), T.FONT_DISABLED, 0)
    end
end

UI.drawers.gold = function(content)
    local char = ns.Char()
    W.Text(content, T.Wrap("gold", L.NAV_GOLD), T.FONT_HEADER)
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT, 0, "warn")
        return
    end

    -- Readiness is judged against the character's ACTIVE specialisation, read from the talent
    -- tree, not against whichever gear-planning profile is selected in the Gear tab
    -- (review finding RC1-P1-2).
    local activeRole, roleReason = ns.Role.Infer(char)
    W.Field(content, L.ACTIVE_SPEC, activeRole
        and string.format("%s (%s)", activeRole, roleReason or "")
        or T.Wrap("warn", L.ACTIVE_SPEC_UNKNOWN))

    -- Session tracker -------------------------------------------------------------------
    local summary = ns.Farming.Summary()
    local bar = CreateFrame("Frame", nil, content)
    bar:SetPoint("TOPLEFT", 0, -(content._y or 0))
    bar:SetSize(content:GetWidth(), 24)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = bar

    local start = W.Button(bar, summary and L.SESSION_STOP or L.SESSION_START, function()
        if ns.Farming.Active() then
            local done, why = ns.Farming.Stop()
            if done then
                print("|cff80c0ffForeverCompanion|r: " .. L.SESSION_SAVED:format(
                    done.label, ns.Util.Money(done.netCash or 0)))
            elseif why then
                print("|cff80c0ffForeverCompanion|r: " .. tostring(why))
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
        drawSession(content, summary)
    else
        local history = ns.Farming.History()
        if #history > 0 then
            W.Text(content, L.SESSION_HISTORY, T.FONT_SMALL)
            for i = #history, math.max(#history - 4, 1), -1 do
                local past = history[i]
                W.Field(content, past.label or "?", string.format("%d min · %s · %s",
                    (past.elapsed or 0) / 60,
                    ns.Util.Money(past.netCash or 0),
                    past.estimatedProfit and ns.Util.Money(past.estimatedProfit)
                        or L.UNAVAILABLE), 12)
            end
        end
    end

    W.Advance(content, 8)
    W.Text(content, T.Wrap("gold", L.FARMS), T.FONT)

    for _, entry in ipairs(ns.Farming.Ranked(char, activeRole)) do
        local farm = entry.farm
        local prov = ns.Data.Prov[farm.prov]
        local label = L[READINESS_LABEL[entry.readiness]]
        if entry.readiness == "ready" then label = L.READY_REQUIREMENTS_MET end
        W.Text(content, string.format("%s  %s  %s",
            T.Wrap("gold", farm.name),
            T.Wrap(READINESS_COLOR[entry.readiness], label),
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

        -- Each dimension on its own line: profession eligibility can be confirmed while
        -- combat readiness stays unknown.
        local d = entry.dimensions
        dimensionLine(content, "DIM_LEVEL", d.level)
        dimensionLine(content, "DIM_PROFESSION", d.profession)
        dimensionLine(content, "DIM_SPEC", d.spec)
        dimensionLine(content, "DIM_GEAR", d.gear)

        W.Text(content, string.format("%s: %s · %s · %s · %s", L.CONFIDENCE, entry.confidence,
            prov and prov.retrieved or "?", prov and prov.client_build or "?",
            prov and prov.source_url or "?"),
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
