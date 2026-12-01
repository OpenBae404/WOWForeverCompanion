local ADDON, ns = ...

local L = ns.L
local UI = ns.UI

function UI.DrawDashboard()
    local content, cursor = UI.Canvas()
    local char = ns.Char()

    if not char or not char.scanned then
        UI.Line(content, cursor, L.NO_PROFILE, "GameFontNormalLarge")
        UI.Line(content, cursor, ns.Restrictions.Describe(), "GameFontDisableSmall")
        return
    end

    local name = char.name .. (char.surname and (" " .. char.surname) or "")
    UI.Line(content, cursor, string.format("%s  —  %s %s %s", name, char.faction or "?",
        char.race or "?", char.class or "?"), "GameFontNormalLarge")

    local role, reason = ns.Role.Infer(char)
    local profileID, status = ns.Gear.ProfileFor(role, char.level or 1)
    local profile = profileID and ns.Gear.Profile(profileID)
    UI.Line(content, cursor, string.format("%s: %d    %s: %s (%s)", L.LEVEL, char.level or 0,
        L.ROLE, profile and profile.label or (role or L.ROLE_UNKNOWN), reason or ""))
    UI.Line(content, cursor, string.format("%s: %s", L.GOLD,
        char.gold and ns.Util.Money(char.gold) or L.UNAVAILABLE))

    local professions = {}
    for _, info in pairs(char.professions or {}) do
        professions[#professions + 1] = string.format("%s %s/%s", info.name or "?",
            info.rank or L.UNAVAILABLE, info.max or L.UNAVAILABLE)
    end
    local profText
    if #professions > 0 then
        profText = table.concat(professions, ", ")
    elseif type(char._partial) == "table" and char._partial.professions then
        profText = L.PROFESSIONS_UNREAD .. " (" .. tostring(char._partial.professions) .. ")"
    else
        profText = L.NOT_SCANNED
    end
    UI.Line(content, cursor, string.format("%s: %s", L.PROFESSIONS, profText))

    local options = ns.Role.Options(role)
    if options then
        UI.Line(content, cursor, "|cffffc060" .. L.ROLE_SPLIT:format(
            table.concat(options, " / ")) .. "|r", "GameFontNormalSmall")
    end

    if char._partial then
        local gaps = {}
        for field in pairs(char._partial) do gaps[#gaps + 1] = field end
        table.sort(gaps)
        UI.Line(content, cursor, "|cffffc060" .. L.PARTIAL .. " " .. table.concat(gaps, ", ")
            .. "|r", "GameFontNormalSmall")
    end

    UI.Spacer(content, cursor, 12)
    UI.Line(content, cursor, L.TOP_UPGRADES, "GameFontNormalLarge")

    if not profileID then
        UI.Line(content, cursor, "|cffff8080" .. (status.reason or L.ROLE_UNKNOWN) .. "|r")
        if status.gap then
            UI.Line(content, cursor, "|cff808080" .. status.gap.reason .. "|r",
                "GameFontDisableSmall")
        end
        if status.nearest then
            UI.Line(content, cursor, "|cff808080" .. L.NOT_EXTRAPOLATED .. "|r",
                "GameFontDisableSmall")
        end
        return
    end

    local upgrades, why = ns.Gear.TopUpgrades(char, profileID, 5)
    if not upgrades then
        UI.Line(content, cursor, "|cffff8080" .. (why or L.NO_SCORE) .. "|r")
    elseif #upgrades == 0 then
        UI.Line(content, cursor, L.NO_UPGRADE_FOUND)
    else
        -- Every row states what it rests on: whether the item is confirmed obtainable in the
        -- current phase and whether its stats come from the Forever client or from Classic
        -- data (review finding F014). An uncertain row must never look like a confirmed one.
        for _, item in ipairs(upgrades) do
            local candidate = item.candidate
            local tag = item.owned and ("|cff40ff40" .. L.EQUIP_NOW .. "|r ") or ""
            UI.ItemRow(content, cursor, candidate.itemID, string.format(
                "%s%s: %s  (+%.2f %s)", tag, L["SLOT_" .. item.slot.key],
                candidate.item.name, item.gain, L.SCORE), 8)
            local marks = {}
            if candidate.classicDerived then
                marks[#marks + 1] = "|cffffc060" .. L.CLASSIC_DERIVED .. "|r"
            else
                marks[#marks + 1] = "|cff808080" .. L.FOREVER_CLIENT_STATS .. "|r"
            end
            if candidate.availability == "confirmed" then
                marks[#marks + 1] = "|cff40ff40" .. L.AVAIL_CONFIRMED .. "|r"
            elseif candidate.availability == "future" then
                marks[#marks + 1] = "|cffff8080" .. L.AVAIL_FUTURE .. "|r"
            elseif not candidate.owned then
                marks[#marks + 1] = "|cffff8080" .. L.AVAIL_UNKNOWN .. "|r"
            end
            UI.Line(content, cursor, table.concat(marks, "  ") .. "  |cff808080"
                .. (candidate.availabilityNote or "") .. "|r", "GameFontDisableSmall", 24)
        end
    end

    local hidden = ns.Gear.LastExcludedCount and ns.Gear.LastExcludedCount() or 0
    if hidden > 0 then
        UI.Spacer(content, cursor, 4)
        UI.Line(content, cursor, "|cff808080" .. L.EXCLUDED_NOT_OBTAINABLE:format(hidden)
            .. "|r", "GameFontDisableSmall")
    end

    UI.Spacer(content, cursor, 12)
    local prov = profile and ns.Data.Prov[profile.prov]
    UI.Line(content, cursor, "|cff808080" .. L.SCORE_DISCLAIMER .. "|r", "GameFontDisableSmall")
    if profile then
        UI.Line(content, cursor, "|cff808080" .. L.METHOD:format(
            profile.method == "published-weights" and L.METHOD_PUBLISHED or L.METHOD_ORDERING,
            prov and prov.source_url or "?") .. "|r", "GameFontDisableSmall")
        UI.Line(content, cursor, "|cff808080" .. profile.scope .. "|r", "GameFontDisableSmall")
        UI.Line(content, cursor, "|cff808080" .. (profile.caveat or "") .. "|r",
            "GameFontDisableSmall")
        for name, why2 in pairs(profile.unmapped or {}) do
            UI.Line(content, cursor, "|cffffc060" .. L.UNMAPPED:format(name, why2) .. "|r",
                "GameFontDisableSmall")
        end
    end
    UI.Line(content, cursor, "|cff808080" .. L.NO_CAPS .. "|r", "GameFontDisableSmall")
    UI.Line(content, cursor, "|cff808080" .. ns.Restrictions.Describe() .. "|r",
        "GameFontDisableSmall")
end
