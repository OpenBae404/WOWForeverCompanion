local ADDON, ns = ...

local L = ns.L
local UI = ns.UI

local function sourceText(itemID)
    local parts = {}
    for _, ref in ipairs(ns.Data.ItemSources[itemID] or {}) do
        local shared = ns.Data.Sources[ref.s]
        if shared then
            local chance = ref.chance and string.format(" %.1f%%", ref.chance)
                or (" " .. L.UNAVAILABLE)
            parts[#parts + 1] = string.format("%s: %s%s%s", shared.kind, shared.name or "?",
                shared.zone and (" (" .. shared.zone .. ")") or "",
                shared.kind == "drop" and chance or "")
        end
        if #parts >= 2 then break end
    end
    return #parts > 0 and table.concat(parts, " | ") or L.UNAVAILABLE
end

function UI.DrawBiS()
    local content, cursor = UI.Canvas()
    local char = ns.Char()

    if not char or not char.scanned then
        UI.Line(content, cursor, L.NO_PROFILE, "GameFontNormalLarge")
        return
    end

    local role, reason = ns.Role.Infer(char)
    local profileID, status = ns.Gear.ProfileFor(role, char.level or 1)
    if not profileID then
        UI.Line(content, cursor, "|cffff8080" .. (status.reason or reason or L.ROLE_UNKNOWN)
            .. "|r", "GameFontNormalLarge")
        if status.gap then
            UI.Line(content, cursor, status.gap.reason, "GameFontNormalSmall")
        end
        UI.Line(content, cursor, L.NOT_EXTRAPOLATED, "GameFontDisableSmall")
        return
    end

    local profile = ns.Gear.Profile(profileID)
    UI.Line(content, cursor, profile.label, "GameFontNormalLarge")
    UI.Line(content, cursor, "|cff808080" .. profile.scope .. "|r", "GameFontNormalSmall")

    local order = {}
    for stat, weight in pairs(ns.Gear.Weights(profileID) or {}) do
        order[#order + 1] = { stat = stat, weight = weight }
    end
    table.sort(order, function(a, b) return a.weight > b.weight end)
    local shown = {}
    for _, e in ipairs(order) do
        shown[#shown + 1] = string.format("%s %.2f", e.stat, e.weight)
    end
    UI.Line(content, cursor, table.concat(shown, "  "), "GameFontNormalSmall")

    local rows, why = ns.Gear.Report(char, profileID, { limit = 3 })
    if not rows then
        UI.Line(content, cursor, "|cffff8080" .. (why or L.NO_SCORE) .. "|r")
        return
    end

    local classicCount = ns.Gear.ClassicDerivedCount(rows)
    if classicCount > 0 then
        UI.Line(content, cursor, "|cffffc060" .. L.CLASSIC_COUNT:format(classicCount) .. "|r",
            "GameFontNormalSmall")
    end
    UI.Spacer(content, cursor, 6)

    for _, row in ipairs(rows) do
        local equippedItem = row.equippedID and ns.Gear.Item(row.equippedID)
        UI.Line(content, cursor, string.format("|cffffd100%s|r  —  %s %s",
            L["SLOT_" .. row.slot.key],
            equippedItem and equippedItem.name or L.SLOT_EMPTY,
            row.equippedScore and string.format("(%s %.2f)", L.SCORE, row.equippedScore) or ""))

        if row.blocked then
            UI.Line(content, cursor, "|cff808080" .. row.blocked .. "|r",
                "GameFontDisableSmall", 16)
        end

        if row.ownedUpgrade then
            UI.ItemRow(content, cursor, row.ownedUpgrade.itemID, string.format(
                "|cff40ff40%s|r %s (%s %.2f)", L.EQUIP_NOW, row.ownedUpgrade.item.name,
                L.SCORE, row.ownedUpgrade.score), 16)
        end

        if not row.blocked and #row.acquire == 0 and not row.ownedUpgrade then
            UI.Line(content, cursor, "|cff808080" .. L.NO_UPGRADE_SLOT .. "|r",
                "GameFontDisableSmall", 16)
        end

        for _, candidate in ipairs(row.acquire) do
            local classic = candidate.classicDerived
                and (" |cffffc060(" .. L.CLASSIC_DERIVED .. ")|r") or ""
            local avail = candidate.availability ~= "confirmed"
                and string.format(" |cffff8080[%s]|r", candidate.availability) or ""
            UI.ItemRow(content, cursor, candidate.itemID, string.format(
                "%s %s %.2f%s%s  —  %s", candidate.item.name, L.SCORE, candidate.score,
                classic, avail, sourceText(candidate.itemID)), 16)
        end
        UI.Spacer(content, cursor, 6)
    end
end
