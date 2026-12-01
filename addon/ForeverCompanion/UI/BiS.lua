local ADDON, ns = ...

local L = ns.L
local UI = ns.UI

function UI.DrawBiS()
    local content, cursor = UI.Canvas()
    local char = ns.Char()

    if not char or not char.scanned then
        UI.Line(content, cursor, L.NO_PROFILE, "GameFontNormalLarge")
        return
    end

    local profileID, reason = ns.Role.Infer(char)
    if not profileID then
        UI.Line(content, cursor, "|cffff8080" .. (reason or L.ROLE_UNKNOWN) .. "|r",
            "GameFontNormalLarge")
        return
    end

    local profile = ns.Gear.Profile(profileID)
    UI.Line(content, cursor, profile.label .. "  —  " .. profile.scope, "GameFontNormalLarge")

    local order = {}
    for stat, factor in pairs(ns.Gear.Factors(profileID) or {}) do
        order[#order + 1] = { stat = stat, factor = factor }
    end
    table.sort(order, function(a, b) return a.factor > b.factor end)
    local priority = {}
    for _, entry in ipairs(order) do
        priority[#priority + 1] = string.format("%s %.2f", entry.stat, entry.factor)
    end
    UI.Line(content, cursor, table.concat(priority, "  >  "), "GameFontNormalSmall")
    UI.Spacer(content, cursor, 8)

    local rows, why = ns.Gear.Report(char, profileID, { limit = 3 })
    if not rows then
        UI.Line(content, cursor, "|cffff8080" .. (why or L.NO_SCORE) .. "|r")
        return
    end

    for _, row in ipairs(rows) do
        local equippedItem = row.equippedID and ns.Gear.Item(row.equippedID)
        UI.Line(content, cursor, string.format("|cffffd100%s|r  —  %s %s",
            L["SLOT_" .. row.slot.key],
            equippedItem and equippedItem.name or L.SLOT_EMPTY,
            row.equippedScore and string.format("(%s %.2f)", L.SCORE, row.equippedScore) or ""))

        if row.ownedUpgrade then
            UI.ItemRow(content, cursor, row.ownedUpgrade.itemID, string.format(
                "|cff40ff40%s|r %s (%s %.2f)", L.EQUIP_NOW, row.ownedUpgrade.item.name,
                L.SCORE, row.ownedUpgrade.score), 16)
        end

        if #row.acquire == 0 and not row.ownedUpgrade then
            UI.Line(content, cursor, "|cff808080no scored upgrade|r", "GameFontDisableSmall", 16)
        end

        for _, candidate in ipairs(row.acquire) do
            local sources = {}
            for _, ref in ipairs(ns.Data.ItemSources[candidate.itemID] or {}) do
                local shared = ns.Data.Sources[ref.s]
                if shared then
                    local chance = ref.chance and string.format(" %.1f%%", ref.chance)
                        or (" " .. L.UNAVAILABLE)
                    sources[#sources + 1] = string.format("%s: %s%s%s", shared.kind,
                        shared.name or "?", shared.zone and (" (" .. shared.zone .. ")") or "",
                        shared.kind == "drop" and chance or "")
                end
                if #sources >= 2 then break end
            end
            local classic = candidate.classicDerived
                and (" |cffffc060(" .. L.CLASSIC_DERIVED .. ")|r") or ""
            UI.ItemRow(content, cursor, candidate.itemID, string.format(
                "%s %s %.2f%s  —  %s", candidate.item.name, L.SCORE, candidate.score, classic,
                #sources > 0 and table.concat(sources, " | ") or L.UNAVAILABLE), 16)
        end
        UI.Spacer(content, cursor, 6)
    end
end
