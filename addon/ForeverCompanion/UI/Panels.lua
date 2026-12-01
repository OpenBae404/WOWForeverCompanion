local ADDON, ns = ...

-- Dashboard, progression, professions and settings. Each one renders only what the engine or
-- the scan actually provides, and says so when it has nothing.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

-- Dashboard -----------------------------------------------------------------------------------
UI.drawers.dashboard = function(content)
    local char = ns.Char()
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT_HEADER, 0, "warn")
        W.Text(content, ns.Restrictions.Describe(), T.FONT_DISABLED, 0, "textDim")
        return
    end

    local profileID, role, status, reason = UI.CurrentProfile()
    W.Text(content, T.Wrap("gold", L.NAV_DASHBOARD), T.FONT_HEADER)
    W.Advance(content, 4)

    W.Field(content, L.ROLE, (profileID and ns.Gear.Profile(profileID).label or (role or L.ROLE_UNKNOWN))
        .. T.Wrap("textDim", "  (" .. tostring(reason or "") .. ")"))
    W.Field(content, L.LEVEL, tostring(char.level or 0))
    W.Field(content, L.GOLD, char.gold and ns.Util.Money(char.gold) or L.UNAVAILABLE)

    local professions = {}
    for _, info in pairs(char.professions or {}) do
        professions[#professions + 1] = string.format("%s %s/%s", info.name or "?",
            info.rank or L.UNAVAILABLE, info.max or L.UNAVAILABLE)
    end
    local profText
    if #professions > 0 then
        table.sort(professions)
        profText = table.concat(professions, ", ")
    elseif type(char._partial) == "table" and char._partial.professions then
        profText = L.PROFESSIONS_UNREAD .. " (" .. tostring(char._partial.professions) .. ")"
    else
        profText = L.NOT_SCANNED
    end
    W.Field(content, L.PROFESSIONS, profText)

    local options = ns.Role.Options(role)
    if options and not (ns.db.settings and ns.db.settings.pinnedRole) then
        W.Text(content, T.Wrap("warn", L.ROLE_SPLIT:format(table.concat(options, " / "))),
            T.FONT_SMALL)
    end
    if char._partial then
        local gaps = {}
        for field in pairs(char._partial) do gaps[#gaps + 1] = field end
        table.sort(gaps)
        W.Text(content, T.Wrap("warn", L.PARTIAL .. " " .. table.concat(gaps, ", ")),
            T.FONT_SMALL)
    end

    W.Advance(content, 8)
    W.Text(content, T.Wrap("gold", L.TOP_UPGRADES), T.FONT)

    if not profileID then
        W.Text(content, (status and status.reason) or L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        if status and status.gap then
            W.Text(content, status.gap.reason, T.FONT_SMALL, 0, "textDim")
        end
        W.Text(content, L.NOT_EXTRAPOLATED, T.FONT_DISABLED, 0, "textDim")
        return
    end

    local upgrades, why = ns.Gear.TopUpgrades(char, profileID, 6)
    if not upgrades then
        W.Text(content, why or L.NO_SCORE, T.FONT, 0, "bad")
    elseif #upgrades == 0 then
        W.Text(content, L.NO_UPGRADE_FOUND, T.FONT, 0, "textDim")
    else
        for _, entry in ipairs(upgrades) do
            local candidate = entry.candidate
            local marks = {}
            marks[#marks + 1] = candidate.classicDerived
                and T.Wrap("warn", L.CLASSIC_DERIVED)
                or T.Wrap("textDim", L.FOREVER_CLIENT_STATS)
            marks[#marks + 1] = candidate.availability == "confirmed"
                and T.Wrap("good", L.AVAIL_CONFIRMED)
                or T.Wrap("warn", candidate.availability == "future" and L.AVAIL_FUTURE
                    or candidate.availability == "unverified" and L.AVAIL_UNVERIFIED
                    or L.AVAIL_UNKNOWN)
            if entry.owned then table.insert(marks, 1, T.Wrap("good", L.EQUIP_NOW)) end
            W.ItemRow(content, candidate.itemID, candidate.item, {
                value = string.format("%+.2f", entry.gain),
                meta = L["SLOT_" .. entry.slot.key] .. " · "
                    .. (candidate.availabilityNote or ""),
                detail = {
                    string.format("%s %+.2f", L.SCORE, entry.gain),
                    table.concat(marks, "   "),
                    candidate.availabilityNote,
                },
            }, 4)
        end
    end

    local excluded = ns.Gear.LastExcludedCount()
    if excluded > 0 then
        W.Text(content, L.EXCLUDED_NOT_OBTAINABLE:format(excluded), T.FONT_DISABLED, 0, "textDim")
    end

    W.Advance(content, 8)
    local profile = ns.Gear.Profile(profileID)
    local prov = profile and ns.Data.Prov[profile.prov]
    W.Text(content, L.SCORE_DISCLAIMER, T.FONT_DISABLED, 0, "textDim")
    W.Text(content, L.METHOD:format(
        profile.method == "published-weights" and L.METHOD_PUBLISHED or L.METHOD_ORDERING,
        prov and prov.source_url or "?"), T.FONT_DISABLED, 0, "textDim")
    W.Text(content, profile.caveat or "", T.FONT_DISABLED, 0, "textDim")
    W.Text(content, L.NO_CAPS, T.FONT_DISABLED, 0, "textDim")
end

-- Progression ---------------------------------------------------------------------------------
UI.drawers.progression = function(content)
    local char = ns.Char()
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT_HEADER, 0, "warn")
        return
    end
    local profileID, role, status = UI.CurrentProfile()
    W.Text(content, T.Wrap("gold", L.NAV_PROGRESSION), T.FONT_HEADER)
    if not profileID then
        W.Text(content, (status and status.reason) or L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        return
    end

    local rows = ns.Gear.Report(char, profileID, { limit = 3 })
    if not rows then
        W.Text(content, L.NO_SCORE, T.FONT, 0, "bad")
        return
    end

    -- A readiness figure with its arithmetic shown, so it is a count and not a claim.
    local filled, upgradeable, total = 0, 0, 0
    for _, row in ipairs(rows) do
        total = total + 1
        if row.equippedID then filled = filled + 1 end
        if row.ownedUpgrade or #row.acquire > 0 then upgradeable = upgradeable + 1 end
    end
    W.Advance(content, 4)
    W.ProgressBar(content, string.format(L.SLOTS_FILLED, filled, total), filled, total, 0, "gold")
    W.ProgressBar(content, string.format(L.SLOTS_AT_BEST, total - upgradeable, total),
        total - upgradeable, total, 0, "goldDim")
    W.Text(content, L.READINESS_EXPLAINED, T.FONT_DISABLED, 0, "textDim")
    W.Advance(content, 6)

    W.Text(content, T.Wrap("gold", L.NEXT_ACTIONS), T.FONT)
    W.Text(content, L.NEXT_ACTIONS_SCOPE, T.FONT_DISABLED, 0, "textDim")

    -- Group the recommended acquisitions by where they come from, which is the closest thing
    -- to a plan the current data supports. A real planner is Phase 3.
    local byPlace = {}
    for _, row in ipairs(rows) do
        local candidate = row.acquire[1]
        if candidate then
            for _, ref in ipairs(ns.Data.ItemSources[candidate.itemID] or {}) do
                local shared = ns.Data.Sources[ref.s]
                local prov = shared and ns.Data.Prov[shared.prov]
                if shared and prov and prov.phase == ns.Data.Manifest.currentPhase then
                    local place = shared.zone or shared.name or L.UNAVAILABLE
                    byPlace[place] = byPlace[place] or {}
                    byPlace[place][#byPlace[place] + 1] = { row = row, candidate = candidate }
                    break
                end
            end
        end
    end

    local places = {}
    for place, entries in pairs(byPlace) do
        places[#places + 1] = { place = place, entries = entries }
    end
    table.sort(places, function(a, b) return #a.entries > #b.entries end)

    if #places == 0 then
        W.Text(content, L.NO_ACTIONS, T.FONT, 0, "textDim")
        return
    end

    for _, group in ipairs(places) do
        W.Text(content, string.format("%s  %s", T.Wrap("gold", group.place),
            T.Wrap("textDim", string.format(L.UPGRADES_HERE, #group.entries))), T.FONT_SMALL)
        for _, entry in ipairs(group.entries) do
            W.ItemRow(content, entry.candidate.itemID, entry.candidate.item, {
                value = string.format("%+.2f", entry.candidate.score
                    - (entry.row.equippedScore or 0)),
                meta = L["SLOT_" .. entry.row.slot.key] .. " · "
                    .. (entry.candidate.availabilityNote or ""),
                detail = { entry.candidate.availabilityNote },
            }, 12)
        end
        W.Advance(content, 4)
    end
end

-- Professions ----------------------------------------------------------------------------------
UI.drawers.professions = function(content)
    local char = ns.Char()
    W.Text(content, T.Wrap("gold", L.NAV_PROFESSIONS), T.FONT_HEADER)
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT, 0, "warn")
        return
    end

    local any = false
    local ordered = {}
    for skillLine, info in pairs(char.professions or {}) do
        ordered[#ordered + 1] = { line = skillLine, info = info }
    end
    table.sort(ordered, function(a, b) return (a.info.name or "") < (b.info.name or "") end)

    for _, entry in ipairs(ordered) do
        any = true
        local info = entry.info
        local rank, max = info.rank or 0, info.max or 0
        W.ProgressBar(content, string.format("%s   %d / %d", info.name or "?", rank, max),
            rank, max, 0, rank >= max and "good" or "goldDim")
    end

    if not any then
        if type(char._partial) == "table" and char._partial.professions then
            W.Text(content, L.PROFESSIONS_UNREAD .. " ("
                .. tostring(char._partial.professions) .. ")", T.FONT, 0, "warn")
        else
            W.Text(content, L.NO_PROFESSIONS, T.FONT, 0, "textDim")
        end
    end

    W.Advance(content, 10)

    -- Craftable upgrades for the current role, from the ingested recipe set.
    local profileID = UI.CurrentProfile()
    W.Text(content, T.Wrap("gold", L.CRAFTABLE_UPGRADES), T.FONT)
    if not profileID then
        W.Text(content, L.ROLE_UNKNOWN, T.FONT_SMALL, 0, "textDim")
    else
        local upgrades, why = ns.Professions.Upgrades(char, profileID, { limit = 12 })
        if #upgrades == 0 then
            W.Text(content, why and (L.NO_CRAFTABLE .. " (" .. why .. ")") or L.NO_CRAFTABLE,
                T.FONT_SMALL, 0, "textDim")
        else
            for _, entry in ipairs(upgrades) do
                local knows = entry.known
                local status = knows == true and T.Wrap("good", L.RECIPE_KNOWN)
                    or knows == false and T.Wrap("warn", L.RECIPE_MISSING)
                    or T.Wrap("textDim", L.RECIPE_UNKNOWN)
                W.ItemRow(content, entry.itemID, entry.item, {
                    value = string.format("%+.2f", entry.gain),
                    meta = string.format("%s · %s · %s", L["SLOT_" .. (function()
                        for _, slot in ipairs(ns.Util.SLOTS) do
                            if slot.id == entry.slotID then return slot.key end
                        end
                        return "HEAD"
                    end)()], entry.profession, status),
                    detail = {
                        string.format("%s %s (%s)", entry.profession,
                            tostring(entry.professionRank), tostring(entry.recipe.recipe)),
                        L.RECIPE_DETAIL_MISSING,
                    },
                }, 4)
            end
        end
    end

    W.Advance(content, 10)
    local total, withDetail = ns.Professions.Coverage()
    W.Text(content, L.RECIPE_COVERAGE:format(total, withDetail), T.FONT_DISABLED, 0, "textDim")
    W.Text(content, L.NEEDS_RECIPES, T.FONT_DISABLED, 0, "textDim")
end

-- Settings -------------------------------------------------------------------------------------
UI.drawers.settings = function(content)
    W.Text(content, T.Wrap("gold", L.NAV_SETTINGS), T.FONT_HEADER)
    W.Advance(content, 4)

    local settings = ns.db.settings
    local row = CreateFrame("Frame", nil, content)
    row:SetPoint("TOPLEFT", 0, -(content._y or 0))
    row:SetSize(content:GetWidth(), 24)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = row

    local classic = W.Button(row, settings.showClassicDerived ~= false
        and L.CLASSIC_ON or L.CLASSIC_OFF, function()
        settings.showClassicDerived = settings.showClassicDerived == false
        UI.Refresh()
    end, 230)
    classic:SetPoint("LEFT")

    local clearRole = W.Button(row, L.CLEAR_ROLE, function()
        settings.pinnedRole = nil
        settings.roleChoice = nil
        UI.Refresh()
    end, 170)
    clearRole:SetPoint("LEFT", classic, "RIGHT", 8, 0)
    W.Advance(content, 30)

    W.Field(content, L.UI_SCALE, string.format("%.2f", settings.uiScale or 1))
    W.Field(content, L.LOCALE, GetLocale and GetLocale() or "?")
    W.Advance(content, 8)

    local manifest = ns.Data.Manifest
    W.Text(content, T.Wrap("gold", L.DATA_PROVENANCE), T.FONT)
    W.Field(content, L.CLIENT_BUILD, tostring(manifest.clientBuild))
    W.Field(content, L.PHASE, tostring(manifest.currentPhase))
    W.Field(content, L.GENERATED, tostring(manifest.generated))
    local files = {}
    for name, info in pairs(manifest.files or {}) do
        files[#files + 1] = { name = name, rows = info.rows }
    end
    table.sort(files, function(a, b) return a.rows > b.rows end)
    for _, file in ipairs(files) do
        W.Field(content, file.name, string.format("%d %s", file.rows, L.ROWS), 12)
    end

    W.Advance(content, 8)
    W.Text(content, T.Wrap("gold", L.RESTRICTIONS), T.FONT)
    W.Text(content, ns.Restrictions.Describe(), T.FONT_SMALL, 0, "textDim")
    W.Advance(content, 8)
    W.Text(content, L.CREDITS, T.FONT_DISABLED, 0, "textDim")
    W.Text(content, L.COMPLIANCE_NOTE, T.FONT_DISABLED, 0, "textDim")
end

-- Consumables ----------------------------------------------------------------------------------
UI.drawers.consumables = function(content)
    local char = ns.Char()
    W.Text(content, T.Wrap("gold", L.NAV_CONSUMABLES), T.FONT_HEADER)
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT, 0, "warn")
        return
    end
    local _, role = UI.CurrentProfile()
    if not role then
        W.Text(content, L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        return
    end

    local tier = (ns.db.settings.prepTier) or "standard"
    local row = CreateFrame("Frame", nil, content)
    row:SetPoint("TOPLEFT", 0, -(content._y or 0))
    row:SetSize(content:GetWidth(), 24)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = row
    local previous
    for _, option in ipairs(ns.Consumables.TIERS) do
        local button = W.Button(row, L["PREP_" .. option:upper()], function()
            ns.db.settings.prepTier = option
            UI.Refresh()
        end, 120)
        if previous then button:SetPoint("LEFT", previous, "RIGHT", 6, 0)
        else button:SetPoint("LEFT") end
        if option == tier then T.SetBackdropColor(button, "selected") end
        previous = button
    end
    W.Advance(content, 30)

    local list, missing = ns.Consumables.Checklist(char, role, tier, 1)
    if #list == 0 then
        W.Text(content, L.NO_CONSUMABLES, T.FONT, 0, "textDim")
    else
        W.Text(content, L.PREP_MISSING:format(missing, #list), T.FONT_SMALL)
        local copper, unpriced = ns.Consumables.MissingCost(list)
        W.Text(content, L.PREP_COST:format(ns.Util.Money(copper), unpriced),
            T.FONT_DISABLED, 0, "textDim")
        W.Advance(content, 4)
        for _, entry in ipairs(list) do
            local mark = entry.satisfied and T.Wrap("good", "x" .. entry.have)
                or T.Wrap("warn", L.PREP_NEED:format(entry.needed))
            local prof = entry.row.profession
                and (entry.row.profession .. " " .. tostring(entry.row.skill or "?")) or ""
            W.ItemRow(content, entry.itemID, { name = entry.row.name, quality = 1 }, {
                value = mark,
                meta = entry.row.kind .. " · " .. (entry.row.stat or "") .. " · " .. prof,
                detail = {
                    entry.row.effect,
                    entry.row.reagents and table.concat(entry.row.reagents, ", ") or nil,
                    entry.row.station and (L.STATION .. ": " .. entry.row.station) or nil,
                    entry.row.simulator,
                    entry.row.note,
                },
            }, 4)
        end
    end

    W.Advance(content, 10)
    W.Text(content, T.Wrap("gold", L.STACKING), T.FONT)
    local known, unknown = ns.Consumables.StackingRules()
    for _, rule in ipairs(known) do
        W.Text(content, "- " .. rule.stated .. T.Wrap("textDim", "  (" .. rule.appliesTo .. ")"),
            T.FONT_SMALL)
    end
    for _, rule in ipairs(unknown) do
        W.Text(content, T.Wrap("warn", L.NOT_STATED .. ": " .. rule.appliesTo), T.FONT_SMALL)
        W.Text(content, rule.caveat or "", T.FONT_DISABLED, 12, "textDim")
    end

    W.Advance(content, 8)
    W.Text(content, L.PREP_TIER_NOTE, T.FONT_DISABLED, 0, "textDim")
    for _, gap in ipairs(ns.Consumables.Gaps()) do
        W.Text(content, "- " .. gap.reason, T.FONT_DISABLED, 0, "textDim")
    end
end

-- Enchants -------------------------------------------------------------------------------------
UI.drawers.enchants = function(content)
    local char = ns.Char()
    W.Text(content, T.Wrap("gold", L.NAV_ENCHANTS), T.FONT_HEADER)
    if not char or not char.scanned then
        W.Text(content, L.NO_PROFILE, T.FONT, 0, "warn")
        return
    end
    local _, role = UI.CurrentProfile()
    if not role then
        W.Text(content, L.ROLE_UNKNOWN, T.FONT, 0, "bad")
        return
    end

    W.Text(content, L.ENCHANT_CANNOT_READ, T.FONT_DISABLED, 0, "textDim")
    W.Advance(content, 6)

    local plan = ns.Consumables.EnchantPlan(char, role)
    if #plan == 0 then
        W.Text(content, L.NO_ENCHANTS, T.FONT, 0, "textDim")
        return
    end
    for _, entry in ipairs(plan) do
        if entry.noneExists then
            W.Field(content, L["SLOT_" .. entry.slot.key], T.Wrap("textDim", L.SLOT_NO_ENCHANT))
        else
            local prov = ns.Data.Prov[entry.enchant.prov]
            local confidence = prov and prov.confidence or "?"
            local mark = confidence == "VERIFIED" and T.Wrap("good", confidence)
                or T.Wrap("warn", confidence)
            W.Field(content, L["SLOT_" .. entry.slot.key],
                string.format("%s  %s  %s", entry.enchant.name,
                    T.Wrap("textDim", entry.enchant.effect), mark))
            if entry.enchant.sourceNote then
                W.Text(content, entry.enchant.sourceNote, T.FONT_DISABLED, 140, "textDim")
            end
            if not entry.filled then
                W.Text(content, T.Wrap("warn", L.SLOT_EMPTY), T.FONT_DISABLED, 140)
            end
        end
    end
end
