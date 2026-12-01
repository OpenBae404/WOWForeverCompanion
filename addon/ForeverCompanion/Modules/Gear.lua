local ADDON, ns = ...

-- The gear engine. It produces a WEIGHTED SCORE and nothing else: Forever gives addons no
-- combat log and no measurable output, so a DPS or HPS number is unavailable to anyone.
--
-- Two scoring methods, and the engine keeps them apart because the evidence differs:
--   published-weights  score = sum(weight * value). The source published the numbers.
--   stat-ordering      score = sum(rankFactor * value / measuredScale). The source published
--                      only an ordering; weaker evidence, labelled as such.
--
-- A profile declares the level range its source covers and the engine refuses to score outside
-- it (review finding F001). See THEORYCRAFTING.md.

local G = {}
ns.Gear = G

G.BEAR_PROFILE_ROLE = "feral-tank"

function G.Profile(profileID)
    return ns.Data and ns.Data.StatWeights and ns.Data.StatWeights[profileID]
end

--- Weights for a profile, with any user override applied.
function G.Weights(profileID)
    local profile = G.Profile(profileID)
    if not profile then return nil end
    local overrides = ns.db and ns.db.settings and ns.db.settings.weightOverrides
    local byProfile = overrides and overrides[profileID]
    if not byProfile then return profile.weights end
    local merged = {}
    for stat, weight in pairs(profile.weights) do merged[stat] = weight end
    for stat, weight in pairs(byProfile) do merged[stat] = weight end
    return merged
end

function G.Scales(level)
    local scales = ns.Data and ns.Data.StatScales
    if not scales then return nil end
    return scales[ns.Util.Band(level)]
end

--- Every profile for a role, and whether each one covers the given level.
function G.ProfilesForRole(role)
    local out = {}
    for pid, profile in pairs(ns.Data.StatWeights or {}) do
        if profile.role == role then out[#out + 1] = { id = pid, profile = profile } end
    end
    table.sort(out, function(a, b) return a.profile.minLevel < b.profile.minLevel end)
    return out
end

--- Pick the profile whose source actually covers this level. Never extrapolates.
-- Returns profileID, status where status is one of:
--   { ok = true }
--   { ok = false, reason = <text>, gap = <declared gap record or nil>, nearest = <profileID> }
function G.ProfileFor(role, level)
    if not role then return nil, { ok = false, reason = "no role determined" } end
    local candidates = G.ProfilesForRole(role)
    if #candidates == 0 then
        return nil, {
            ok = false,
            reason = string.format("no stat profile has been sourced for the %s role", role),
            gap = G.Gap(role, level),
        }
    end
    for _, entry in ipairs(candidates) do
        if level >= entry.profile.minLevel and level <= entry.profile.maxLevel then
            return entry.id, { ok = true }
        end
    end

    -- Out of every sourced range: say so, name the gap, and point at the nearest profile
    -- without using it.
    local nearest, distance = nil, math.huge
    for _, entry in ipairs(candidates) do
        local d = math.min(math.abs(level - entry.profile.minLevel),
                           math.abs(level - entry.profile.maxLevel))
        if d < distance then nearest, distance = entry.id, d end
    end
    local ranges = {}
    for _, entry in ipairs(candidates) do
        ranges[#ranges + 1] = string.format("%d-%d", entry.profile.minLevel,
            entry.profile.maxLevel)
    end
    return nil, {
        ok = false,
        reason = string.format(
            "no sourced stat profile covers level %d for %s (sourced ranges: %s)",
            level, role, table.concat(ranges, ", ")),
        gap = G.Gap(role, level),
        nearest = nearest,
    }
end

--- The declared gap record covering this role and level, if one exists.
function G.Gap(role, level)
    for _, gap in ipairs(ns.Data.StatGaps or {}) do
        if (gap.role == role or gap.role == "all")
            and level >= gap.minLevel and level <= gap.maxLevel then
            return gap
        end
    end
    return nil
end

--- Score one item against a profile. Returns score, breakdown, reason.
function G.Score(item, profileID, level)
    local profile = G.Profile(profileID)
    if not profile then return nil, nil, "unknown stat profile" end
    if not item then return nil, nil, "no item data" end
    if level < profile.minLevel or level > profile.maxLevel then
        return nil, nil, string.format(
            "%s is sourced for levels %d-%d and will not be applied at level %d",
            profileID, profile.minLevel, profile.maxLevel, level)
    end

    local weights = G.Weights(profileID)
    if not weights or next(weights) == nil then
        return nil, nil, "profile carries no weights"
    end

    local ordering = profile.method == "stat-ordering"
    local scales = ordering and G.Scales(level) or nil
    if ordering and not scales then return nil, nil, "no measured stat scales" end

    local values = {}
    for stat, value in pairs(item.stats or {}) do values[stat] = value end
    if item.armor then
        local armor = item.armor
        -- The Bear Form item-armor multiplier applies ONLY to the ordering method, which
        -- prices armor as the tooltip shows it. The published level 60 weights already price
        -- armor themselves, so applying it there would count armor twice (finding F005).
        if ordering and profile.bearArmorMultiplier then
            armor = armor * profile.bearArmorMultiplier
        end
        values.armor = armor
    end

    local total, breakdown = 0, {}
    for stat, weight in pairs(weights) do
        local value = values[stat]
        if value then
            local part
            if ordering then
                local scale = scales[stat]
                if scale and scale > 0 then part = weight * value / scale end
            else
                part = weight * value
            end
            if part then
                total = total + part
                breakdown[stat] = ns.Util.Round(part, 3)
            end
        end
    end
    return ns.Util.Round(total, 3), breakdown
end

local function armorAllowed(prof, item, level)
    if not ns.Util.GATED_ARMOR_SUBCLASSES[item.subclass] then return true end
    local from = prof.armor and prof.armor[item.subclass]
    if from == nil then return false end
    return level >= from
end

local function weaponAllowed(prof, subclass)
    for _, allowed in ipairs(prof.weapons or {}) do
        if allowed == subclass then return true end
    end
    return false
end

--- Can this character equip the item in this slot at all?
-- slotID is optional; without it only the class-wide checks run.
function G.Usable(item, char, slotID)
    if not item or not char then return false, "no data" end
    if (item.reqLevel or 0) > (char.level or 1) then return false, "level too high" end
    if not ns.Util.UsableByClass(item.classMask, char.classID) then
        return false, "class restricted"
    end

    -- Keyed by numeric class id. char.class is the LOCALISED name and must never be a key:
    -- on a German client it is "Druidin", the lookup returned nil, and every proficiency
    -- check was skipped (review finding F012).
    local prof = ns.Data.Proficiency and ns.Data.Proficiency[char.classID]
    if not prof then
        -- Fail closed. Without a proficiency table we cannot say the item is wearable, so we
        -- do not say it is. Better no recommendation than a wrong one.
        if item.itemClass == "Armor" or item.itemClass == "Weapon" then
            return false, string.format(
                "no proficiency data for class id %s, so equipment cannot be checked",
                tostring(char.classID))
        end
    else
        if item.itemClass == "Armor" then
            if not armorAllowed(prof, item, char.level or 1) then
                return false, "armour or relic type not usable"
            end
        elseif item.itemClass == "Weapon" then
            if not weaponAllowed(prof, item.subclass) then
                return false, "weapon type not usable"
            end
        end
    end

    if slotID == 17 then
        -- Off hand: a weapon there needs dual wield; a shield needs shield proficiency,
        -- which the armour check above already enforces.
        local isWeapon = item.invType == 13 or item.invType == 22
        if isWeapon and not ns.Util.DUAL_WIELD_CLASSES[char.classID] then
            return false, "class cannot dual wield"
        end
    end
    return true
end

--- The English class name for a character, for comparing against source restrictions.
-- char.class is localised and must never be used for this (review finding F012).
function G.ClassName(char)
    local prof = ns.Data.Proficiency and ns.Data.Proficiency[char.classID]
    return prof and prof.name or nil
end

--- Three-state eligibility for one acquisition route.
-- Returns "eligible" | "ineligible" | "unknown", plus a reason and a detail.
--
-- Review finding F018: unknown eligibility used to fall through to "eligible" and the item
-- then read as confirmed. Unknown now stays unknown all the way to the UI, and a character
-- with no recorded faction or class is treated as unknown rather than unrestricted.
function G.SourceEligibility(shared, char)
    local gate = shared.gate
    if gate == "open" then return "eligible" end
    if gate ~= "faction" then return "unknown", "gate", gate end
    if not char then return "unknown", "character", "no character" end

    local classOnly = shared.classOnly
    if classOnly then
        local className = G.ClassName(char)
        if not className then
            return "unknown", "class", classOnly
        end
        if not classOnly:find(className, 1, true) then
            return "ineligible", "class", classOnly
        end
    end

    local faction = shared.faction
    if faction == "Alliance" or faction == "Horde" then
        if not char.faction then
            -- Conservative: without the character's faction we cannot claim eligibility.
            return "unknown", "faction", faction
        end
        if faction ~= char.faction then
            return "ineligible", "faction", faction
        end
    elseif faction ~= "Both" then
        return "unknown", "faction", tostring(faction)
    end
    return "eligible"
end

--- Kept for callers that only want a yes/no. "unknown" is NOT a yes.
function G.SourceReachable(shared, char)
    local state, reason, detail = G.SourceEligibility(shared, char)
    if state == "eligible" then return true end
    return false, reason, detail
end

-- Availability states, worst to best. "unverified" means a route exists in this phase but we
-- cannot confirm the character may use it, so it belongs in an exploratory view, never in the
-- default recommendations.
G.AVAILABILITY_STATES = {
    confirmed = true, unverified = true, future = true,
    faction = true, class = true, unknown = true,
}

--- Availability for a character: content phase AND eligibility, kept apart.
-- Returns state, note.
function G.Availability(itemID, char)
    local sources = ns.Data.ItemSources and ns.Data.ItemSources[itemID]
    if not sources or #sources == 0 then return "unknown", "no known source" end

    local currentIndex = ns.Util.PhaseIndex(ns.Data.Manifest and ns.Data.Manifest.currentPhase)
    local unverified, future, unknown, blockedFaction, blockedClass

    for _, ref in ipairs(sources) do
        local shared = ns.Data.Sources[ref.s]
        local prov = shared and ns.Data.Prov[shared.prov]
        if shared then
            local where = shared.zone or shared.name or "an unrecorded source"
            local state, reason, detail = G.SourceEligibility(shared, char)
            local phaseIndex = prov and prov.phase and ns.Util.PhaseIndex(prov.phase) or nil
            local inPhase = phaseIndex and currentIndex and phaseIndex <= currentIndex

            if state == "ineligible" then
                if reason == "faction" then
                    blockedFaction = blockedFaction or (where .. ": " .. tostring(detail) .. " only")
                else
                    blockedClass = blockedClass or (where .. ": requires " .. tostring(detail))
                end
            elseif not phaseIndex then
                unknown = unknown or (where .. ": not confirmed for Forever")
            elseif not inPhase then
                future = future or (where .. ": opens in a later content phase")
            elseif state == "eligible" then
                return "confirmed", shared.kind .. ": " .. where
            else
                -- In phase, but we cannot confirm the character may use this route.
                unverified = unverified or (where .. ": eligibility not confirmed ("
                    .. tostring(reason) .. ")")
            end
        end
    end

    if unverified then return "unverified", unverified end
    if future then return "future", future end
    if unknown then return "unknown", unknown end
    if blockedFaction then return "faction", blockedFaction end
    if blockedClass then return "class", blockedClass end
    return "unknown", "source phase not recorded"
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

local function includeClassic()
    if not ns.db then return true end
    return ns.db.settings.showClassicDerived ~= false
end

local function iterateItems(withClassic)
    local lists = { ns.Data.Items }
    if withClassic then lists[#lists + 1] = ns.Data.ItemsClassic end
    local index, pool, key = 1, lists[1], nil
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

local function entry(itemID, item, score, isClassic, char)
    local availability, note = G.Availability(itemID, char)
    local ownedCount = (char.bags and char.bags[itemID]) or 0
    local equipped = false
    for _, equippedID in pairs(char.equipped or {}) do
        if equippedID == itemID then equipped = true end
    end
    return {
        equipped = equipped,
        itemID = itemID,
        item = item,
        score = score,
        classicDerived = isClassic,
        availability = availability,
        availabilityNote = note,
        owned = ownedCount > 0,
        ownedCount = ownedCount,
    }
end

--- Ranked candidates for one slot.
-- opts: { limit, requireObtainable, includeClassic }
function G.Candidates(slotID, char, profileID, opts)
    opts = opts or {}
    local limit = opts.limit or 5
    local wanted = ns.Util.INV_TYPES_FOR_SLOT[slotID]
    if not wanted then return {}, "unknown slot" end

    local withClassic = opts.includeClassic
    if withClassic == nil then withClassic = includeClassic() end

    local out = {}
    local excluded = 0
    for itemID, item, isClassic in iterateItems(withClassic) do
        if wanted[item.invType] and G.Usable(item, char, slotID) then
            local score = G.Score(item, profileID, char.level)
            if score and score > 0 then
                local candidate = entry(itemID, item, score, isClassic, char)
                -- An item you already own is always a candidate: you can equip it now, so
                -- its acquisition state is irrelevant (finding F004).
                if candidate.owned or candidate.availability == "confirmed"
                    or not opts.requireObtainable then
                    out[#out + 1] = candidate
                else
                    excluded = excluded + 1
                end
            end
        end
    end

    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.itemID < b.itemID
    end)
    while #out > limit do table.remove(out) end
    G._excluded = (G._excluded or 0) + excluded
    return out
end

--- How many candidates the latest report dropped for not being obtainable in this phase.
-- Reported in the UI so a short list is explained rather than looking like missing data.
function G.LastExcludedCount()
    return G._excluded or 0
end

--- Everything the character already owns that fits a slot, ranked, regardless of how it
--- compares with the global best. Finding F003: a real owned upgrade used to be missed when it
--- ranked below the candidate limit.
function G.OwnedForSlot(slotID, char, profileID)
    local wanted = ns.Util.INV_TYPES_FOR_SLOT[slotID]
    if not wanted then return {} end
    local out = {}
    local seen = {}
    local function consider(itemID)
        if not itemID or seen[itemID] then return end
        seen[itemID] = true
        local item, isClassic = G.Item(itemID)
        if not item or not wanted[item.invType] then return end
        if not G.Usable(item, char, slotID) then return end
        local score = G.Score(item, profileID, char.level)
        if not score then return end
        out[#out + 1] = entry(itemID, item, score, isClassic, char)
    end
    for itemID in pairs(char.bags or {}) do consider(itemID) end
    for itemID in pairs(char.bank or {}) do
        if type(itemID) == "number" then consider(itemID) end
    end
    for _, equippedID in pairs(char.equipped or {}) do consider(equippedID) end
    table.sort(out, function(a, b) return a.score > b.score end)
    return out
end

--- Per-slot report. Separates "equip this, you own it" from "acquire this".
-- Runs a set-level pass afterwards: a two-hander blocks the off hand, and a paired slot never
-- recommends the item its partner already took (finding F006).
function G.Report(char, profileID, opts)
    opts = opts or {}
    local profile = G.Profile(profileID)
    if not profile then return nil, "unknown stat profile" end
    if char.level < profile.minLevel or char.level > profile.maxLevel then
        return nil, string.format("%s is sourced for levels %d-%d, not level %d",
            profileID, profile.minLevel, profile.maxLevel, char.level)
    end

    G._excluded = 0
    local rows, bySlot = {}, {}
    for _, slot in ipairs(ns.Util.SLOTS) do
        local equippedID = char.equipped and char.equipped[slot.id]
        local equippedItem = equippedID and G.Item(equippedID)
        local equippedScore = equippedItem and G.Score(equippedItem, profileID, char.level)
            or nil

        local candidates = G.Candidates(slot.id, char, profileID, {
            limit = opts.limit or 3,
            requireObtainable = opts.requireObtainable ~= false,
        })

        -- Owned items are scored independently of the global ranking.
        local ownedUpgrade
        for _, owned in ipairs(G.OwnedForSlot(slot.id, char, profileID)) do
            if owned.itemID ~= equippedID
                and (not equippedScore or owned.score > equippedScore) then
                ownedUpgrade = owned
                break
            end
        end

        local acquire = {}
        for _, candidate in ipairs(candidates) do
            if candidate.itemID ~= equippedID and not candidate.owned
                and (not equippedScore or candidate.score > equippedScore) then
                acquire[#acquire + 1] = candidate
            end
        end

        local row = {
            slot = slot,
            equippedID = equippedID,
            equippedScore = equippedScore,
            ownedUpgrade = ownedUpgrade,
            acquire = acquire,
            best = candidates[1],
        }
        rows[#rows + 1] = row
        bySlot[slot.id] = row
    end

    G.ResolveConflicts(bySlot)
    return rows
end

--- Set-level pass over a slot-keyed report.
function G.ResolveConflicts(bySlot)
    -- A two-handed main hand leaves no off hand.
    local main = bySlot[16]
    local off = bySlot[17]
    if main and off then
        local pick = main.ownedUpgrade or main.acquire[1]
            or (main.equippedID and { itemID = main.equippedID, item = G.Item(main.equippedID) })
        if pick and pick.item and pick.item.invType == ns.Util.TWO_HAND_INV_TYPE then
            off.blocked = "a two-handed weapon is recommended in the main hand"
            off.ownedUpgrade = nil
            off.acquire = {}
        end
    end

    -- Paired slots: the same item must not be recommended twice, and a unique-equipped item
    -- must not appear in both halves of a pair.
    for slotID, partnerID in pairs(ns.Util.PAIRED_SLOTS) do
        local row, partner = bySlot[slotID], bySlot[partnerID]
        if row and partner and slotID < partnerID then
            local taken = {}
            local function claim(candidate)
                if not candidate then return candidate end
                if taken[candidate.itemID] then return nil end
                taken[candidate.itemID] = true
                return candidate
            end
            row.ownedUpgrade = claim(row.ownedUpgrade)
            for _, c in ipairs(row.acquire) do taken[c.itemID] = taken[c.itemID] or true end
            partner.ownedUpgrade = claim(partner.ownedUpgrade)
            local filtered = {}
            for _, candidate in ipairs(partner.acquire) do
                if not taken[candidate.itemID] or not candidate.item.unique then
                    filtered[#filtered + 1] = candidate
                end
            end
            partner.acquire = filtered
        end
    end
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

--- How many of a report's recommendations rest on Classic-derived stats (finding F002).
function G.ClassicDerivedCount(rows)
    local count = 0
    for _, row in ipairs(rows or {}) do
        if row.ownedUpgrade and row.ownedUpgrade.classicDerived then count = count + 1 end
        for _, candidate in ipairs(row.acquire) do
            if candidate.classicDerived then count = count + 1 end
        end
    end
    return count
end

-- Per-slot target ownership -------------------------------------------------------------------
-- "No upgrade was found" and "you already own the target" are different facts, and the ownership
-- bar used to count them as the same thing (review finding RC1-P1-3). A slot with no candidate
-- in the dataset, and an off hand blocked by a two-hander, were both rendered as complete.

G.TARGET_EQUIPPED   = "target-equipped"    -- the best item for the slot is on the character
G.TARGET_OWNED      = "target-owned"       -- owned, in a bag or the bank, not equipped
G.TARGET_MISSING    = "target-missing"     -- a target is known and not owned
G.TARGET_BLOCKED    = "target-blocked"     -- the slot cannot be filled, e.g. a two-hander
G.TARGET_UNKNOWN    = "target-unknown"     -- no candidate for this slot in the dataset
G.TARGET_NA         = "target-na"          -- the character cannot use this slot at all

--- Classify one row of G.Report against its target.
-- Returns the state and the target candidate, which is nil for blocked, unknown and n/a.
function G.SlotTargetState(row, char)
    if row.blocked then return G.TARGET_BLOCKED, nil end

    local target = row.best
    if not target then
        -- Nothing in the dataset fits, or nothing scored. Tell the two apart: a slot the
        -- character has no proficiency for is not applicable, an empty dataset is unknown.
        local wanted = ns.Util.INV_TYPES_FOR_SLOT[row.slot.id]
        if not wanted then return G.TARGET_NA, nil end
        return G.TARGET_UNKNOWN, nil
    end

    if row.equippedID and target.itemID == row.equippedID then
        return G.TARGET_EQUIPPED, target
    end
    if target.owned then return G.TARGET_OWNED, target end
    return G.TARGET_MISSING, target
end

--- Target ownership across every slot. Counts are kept apart so no bucket stands in for another.
function G.TargetProgress(rows, char)
    local counts = {
        [G.TARGET_EQUIPPED] = 0, [G.TARGET_OWNED] = 0, [G.TARGET_MISSING] = 0,
        [G.TARGET_BLOCKED] = 0, [G.TARGET_UNKNOWN] = 0, [G.TARGET_NA] = 0,
    }
    local states = {}
    for index, row in ipairs(rows or {}) do
        local state = G.SlotTargetState(row, char)
        states[index] = state
        counts[state] = counts[state] + 1
    end
    -- The denominator is the slots where a target is actually known. A slot with no data in it
    -- is not progress and is not a shortfall either; it is reported on its own line.
    local decided = counts[G.TARGET_EQUIPPED] + counts[G.TARGET_OWNED] + counts[G.TARGET_MISSING]
    return {
        states = states, counts = counts,
        equipped = counts[G.TARGET_EQUIPPED],
        owned = counts[G.TARGET_OWNED],
        missing = counts[G.TARGET_MISSING],
        undetermined = counts[G.TARGET_BLOCKED] + counts[G.TARGET_UNKNOWN] + counts[G.TARGET_NA],
        decided = decided,
        slots = #(rows or {}),
    }
end
