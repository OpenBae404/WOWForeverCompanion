local ADDON, ns = ...

-- The gear engine. It produces a WEIGHTED SCORE and nothing else: Forever gives addons no
-- combat log and no measurable output, so a DPS or HPS number is not available to anyone.
-- score(item) = sum over stats of rankFactor[stat] * value[stat] / observedScale[band][stat]
-- The rank factors are quoted-ordering-derived and disclosed; the scales are measured from the
-- dataset. See THEORYCRAFTING.md.

local G = {}
ns.Gear = G

-- Forever-specific: Bear Form raises the armor from your items by 180%.
-- Source: foreverdb.net/class/Druid/pve, retrieved 2026-12-01, build 1.60.1.71139.
G.BEAR_ARMOR_MULTIPLIER = 1.8
G.BEAR_PROFILE = "druid-feral-tank"

function G.Profile(profileID)
    return ns.Data and ns.Data.StatWeights and ns.Data.StatWeights[profileID]
end

function G.Factors(profileID)
    local profile = G.Profile(profileID)
    if not profile then return nil end
    local overrides = ns.db and ns.db.settings and ns.db.settings.rankFactorOverrides
    local byProfile = overrides and overrides[profileID]
    if not byProfile then return profile.factors end
    local merged = {}
    for stat, factor in pairs(profile.factors) do merged[stat] = factor end
    for stat, factor in pairs(byProfile) do merged[stat] = factor end
    return merged
end

function G.Scales(level)
    local scales = ns.Data and ns.Data.StatScales
    if not scales then return nil end
    return scales[ns.Util.Band(level)]
end

function G.Item(itemID)
    local data = ns.Data
    if not data then return nil end
    local item = data.Items and data.Items[itemID]
    if item then return item, false end
    item = data.ItemsClassic and data.ItemsClassic[itemID]
    if item then return item, true end
    return nil
end

--- Score one item. Returns score, breakdown, reason.
-- reason is set and score is nil when the profile cannot score at all.
function G.Score(item, profileID, level)
    local factors = G.Factors(profileID)
    local profile = G.Profile(profileID)
    if not profile then return nil, nil, "unknown weight profile" end
    if not factors or next(factors) == nil then
        return nil, nil, "no stat priority has been sourced for this role"
    end
    local scales = G.Scales(level)
    if not scales then return nil, nil, "no measured stat scales" end
    if not item then return nil, nil, "no item data" end

    local values = {}
    for stat, value in pairs(item.stats or {}) do values[stat] = value end
    if item.armor then
        local armor = item.armor
        if profileID == G.BEAR_PROFILE then armor = armor * G.BEAR_ARMOR_MULTIPLIER end
        values.armor = armor
    end

    local total, breakdown = 0, {}
    for stat, factor in pairs(factors) do
        local value = values[stat]
        local scale = scales[stat]
        if value and scale and scale > 0 then
            local part = factor * value / scale
            total = total + part
            breakdown[stat] = ns.Util.Round(part, 3)
        end
    end
    return ns.Util.Round(total, 3), breakdown
end

local function armorTypeAllowed(prof, subclass, level)
    local from = prof.armor and prof.armor[subclass]
    if from == nil then return false end
    return level >= (from or 1)
end

local function weaponAllowed(prof, subclass)
    for _, allowed in ipairs(prof.weapons or {}) do
        if allowed == subclass then return true end
    end
    return false
end

--- Can this character equip the item at all?
function G.Usable(item, char)
    if not item or not char then return false, "no data" end
    if (item.reqLevel or 0) > (char.level or 1) then return false, "level too high" end
    if not ns.Util.UsableByClass(item.classMask, char.classID) then
        return false, "class restricted"
    end
    local prof = ns.Data.Proficiency and ns.Data.Proficiency[char.class]
    if prof then
        if item.itemClass == "Armor" then
            -- Cloaks, rings, trinkets, necks and shields are not armour-type gated.
            local gated = { Cloth = true, Leather = true, Mail = true, Plate = true }
            if gated[item.subclass]
                and not armorTypeAllowed(prof, item.subclass, char.level or 1) then
                return false, "armour type not usable"
            end
        elseif item.itemClass == "Weapon" then
            if not weaponAllowed(prof, item.subclass) then
                return false, "weapon type not usable"
            end
        end
    end
    return true
end

function G.Obtainable(itemID)
    local sources = ns.Data.ItemSources and ns.Data.ItemSources[itemID]
    if not sources or #sources == 0 then return false, "no known source" end
    local current = ns.Data.Manifest and ns.Data.Manifest.currentPhase
    for _, ref in ipairs(sources) do
        local shared = ns.Data.Sources[ref.s]
        local prov = shared and ns.Data.Prov[shared.prov]
        if not current or not prov or prov.phase == current then return true end
    end
    return false, "only from a later content phase"
end

local function iterateItems(includeClassic)
    local lists = { ns.Data.Items }
    if includeClassic then lists[#lists + 1] = ns.Data.ItemsClassic end
    local index, pool = 1, lists[1]
    local key
    return function()
        while pool do
            local value
            key, value = next(pool, key)
            if key ~= nil then return key, value, index == 2 end
            index = index + 1
            pool = lists[index]
            key = nil
        end
    end
end

--- Ranked candidates for one equipment slot.
-- opts: { limit = 5, requireObtainable = true, includeClassic = bool }
function G.Candidates(slotID, char, profileID, opts)
    opts = opts or {}
    local limit = opts.limit or 5
    local wanted = ns.Util.INV_TYPES_FOR_SLOT[slotID]
    if not wanted then return {}, "unknown slot" end

    local includeClassic = opts.includeClassic
    if includeClassic == nil then
        includeClassic = not ns.db or ns.db.settings.showClassicDerived ~= false
    end

    local out = {}
    for itemID, item, isClassic in iterateItems(includeClassic) do
        if wanted[item.invType] and G.Usable(item, char) then
            local obtainable = G.Obtainable(itemID)
            if obtainable or not opts.requireObtainable then
                local score = G.Score(item, profileID, char.level)
                if score and score > 0 then
                    out[#out + 1] = {
                        itemID = itemID,
                        item = item,
                        score = score,
                        classicDerived = isClassic,
                        obtainable = obtainable,
                        owned = (char.bags and char.bags[itemID]) and true or false,
                    }
                end
            end
        end
    end

    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.itemID < b.itemID
    end)
    while #out > limit do table.remove(out) end
    return out
end

--- Per-slot report for a character and role.
-- Separates "equip this, you already own it" from "acquire this", as the brief requires.
function G.Report(char, profileID, opts)
    opts = opts or {}
    local profile = G.Profile(profileID)
    if not profile then return nil, "unknown weight profile" end
    if not profile.factors or next(profile.factors) == nil then
        return nil, profile.caveat or "no stat priority has been sourced for this role"
    end

    local rows = {}
    for _, slot in ipairs(ns.Util.SLOTS) do
        local equippedID = char.equipped and char.equipped[slot.id]
        local equippedItem = equippedID and G.Item(equippedID)
        local equippedScore = equippedItem and G.Score(equippedItem, profileID, char.level) or nil
        local candidates = G.Candidates(slot.id, char, profileID, {
            limit = opts.limit or 3,
            requireObtainable = opts.requireObtainable ~= false,
        })

        local ownedUpgrade, acquire = nil, {}
        for _, candidate in ipairs(candidates) do
            if candidate.itemID ~= equippedID
                and (not equippedScore or candidate.score > equippedScore) then
                if candidate.owned and not ownedUpgrade then
                    ownedUpgrade = candidate
                elseif not candidate.owned then
                    acquire[#acquire + 1] = candidate
                end
            end
        end

        rows[#rows + 1] = {
            slot = slot,
            equippedID = equippedID,
            equippedScore = equippedScore,
            ownedUpgrade = ownedUpgrade,
            acquire = acquire,
            best = candidates[1],
        }
    end
    return rows
end

--- The biggest gains first, across every slot.
function G.TopUpgrades(char, profileID, count)
    local rows, reason = G.Report(char, profileID)
    if not rows then return nil, reason end
    local flat = {}
    for _, row in ipairs(rows) do
        local candidate = row.ownedUpgrade or row.acquire[1]
        if candidate then
            flat[#flat + 1] = {
                slot = row.slot,
                candidate = candidate,
                gain = ns.Util.Round(candidate.score - (row.equippedScore or 0), 3),
                owned = candidate.owned,
            }
        end
    end
    table.sort(flat, function(a, b) return a.gain > b.gain end)
    while #flat > (count or 5) do table.remove(flat) end
    return flat
end
