local ADDON, ns = ...

local L = ns.L
local UI = ns.UI

local function profileLabel(profileID)
    local profile = profileID and ns.Gear.Profile(profileID)
    return profile and profile.label or L.ROLE_UNKNOWN
end

function UI.DrawDashboard()
    local content, cursor = UI.Canvas()
    local char = ns.Char()

    if not char or not char.scanned then
        UI.Line(content, cursor, L.NO_PROFILE, "GameFontNormalLarge")
        return
    end

    local name = char.name .. (char.surname and (" " .. char.surname) or "")
    UI.Line(content, cursor, string.format("%s  —  %s %s %s", name, char.faction or "?",
        char.race or "?", char.class or "?"), "GameFontNormalLarge")

    local profileID, reason = ns.Role.Infer(char)
    UI.Line(content, cursor, string.format("%s: %d    %s: %s (%s)", L.LEVEL, char.level or 0,
        L.ROLE, profileLabel(profileID), reason or ""))
    UI.Line(content, cursor, string.format("%s: %s", L.GOLD,
        char.gold and ns.Util.Money(char.gold) or L.UNAVAILABLE))

    local professions = {}
    for _, info in pairs(char.professions or {}) do
        professions[#professions + 1] = string.format("%s %s/%s", info.name or "?",
            info.rank or L.UNAVAILABLE, info.max or L.UNAVAILABLE)
    end
    UI.Line(content, cursor, string.format("%s: %s", L.PROFESSIONS,
        #professions > 0 and table.concat(professions, ", ") or L.NOT_SCANNED))

    if char._partial then
        UI.Spacer(content, cursor)
        local gaps = {}
        for field in pairs(char._partial) do gaps[#gaps + 1] = field end
        table.sort(gaps)
        UI.Line(content, cursor, "|cffffc060" .. L.PARTIAL .. " " .. table.concat(gaps, ", ")
            .. "|r", "GameFontNormalSmall")
    end

    UI.Spacer(content, cursor, 12)
    UI.Line(content, cursor, L.TOP_UPGRADES, "GameFontNormalLarge")

    if not profileID then
        UI.Line(content, cursor, "|cffff8080" .. (reason or L.ROLE_UNKNOWN) .. "|r")
        return
    end

    local upgrades, why = ns.Gear.TopUpgrades(char, profileID, 5)
    if not upgrades then
        UI.Line(content, cursor, "|cffff8080" .. (why or L.NO_SCORE) .. "|r")
    elseif #upgrades == 0 then
        UI.Line(content, cursor, L.UNAVAILABLE .. " no scored upgrade found for this role")
    else
        for _, entry in ipairs(upgrades) do
            local item = entry.candidate.item
            local tag = entry.owned and ("|cff40ff40" .. L.EQUIP_NOW .. "|r ") or ""
            local classic = entry.candidate.classicDerived
                and (" |cffffc060(" .. L.CLASSIC_DERIVED .. ")|r") or ""
            UI.ItemRow(content, cursor, entry.candidate.itemID, string.format(
                "%s%s: %s  (+%.2f %s)%s", tag, L["SLOT_" .. entry.slot.key], item.name,
                entry.gain, L.SCORE, classic), 8)
        end
    end

    UI.Spacer(content, cursor, 12)
    local profile = ns.Gear.Profile(profileID)
    local prov = profile and ns.Data.Prov[profile.prov]
    UI.Line(content, cursor, "|cff808080" .. L.SCORE_DISCLAIMER .. "|r", "GameFontDisableSmall")
    if prov then
        UI.Line(content, cursor, "|cff808080"
            .. L.METHOD:format(profile.method, prov.source_url) .. "|r", "GameFontDisableSmall")
        UI.Line(content, cursor, "|cff808080" .. (profile.caveat or "") .. "|r",
            "GameFontDisableSmall")
    end
    UI.Line(content, cursor, "|cff808080" .. L.NO_CAPS .. "|r", "GameFontDisableSmall")
end
