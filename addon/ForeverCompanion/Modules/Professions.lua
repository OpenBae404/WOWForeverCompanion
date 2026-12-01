local ADDON, ns = ...

-- Crafting advisor. Answers three questions the character can actually ask today:
--   what can I craft right now, with the professions I have?
--   which of those would be an upgrade for my current role?
--   which recipes do I not know?
--
-- What it deliberately cannot answer yet, and says so instead of guessing: reagents, the
-- skill level each recipe needs, and where a recipe is taught or drops. Those are not in the
-- ingested dataset. `Data/Recipes.lua` carries them as nil and the UI reports them unknown.

local P = {}
ns.Professions = P

--- Recipes belonging to one profession, by its English name.
function P.ByProfession(profession)
    local out = {}
    for spellID, recipe in pairs(ns.Data.Recipes or {}) do
        if recipe.profession == profession then
            out[#out + 1] = { spellID = spellID, recipe = recipe }
        end
    end
    table.sort(out, function(a, b) return a.spellID < b.spellID end)
    return out
end

--- The professions this character has, as {name, rank, max, skillLine}.
function P.Known(char)
    local out = {}
    for skillLine, info in pairs(char and char.professions or {}) do
        out[#out + 1] = {
            skillLine = skillLine,
            name = info.name,
            rank = info.rank,
            max = info.max,
        }
    end
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

--- Is this recipe one the character has learned?
-- The scanner records known recipes only when the trade skill window has been opened, so an
-- empty set means "not scanned", never "knows nothing".
function P.Knows(char, spellID)
    local known = char and char.knownRecipes
    if not known then return nil end         -- nil means unknown, not false
    return known[spellID] == true
end

--- Craftable items that would improve the character in a given role.
-- Returns a list of { spellID, recipe, itemID, item, score, gain, known, profession }.
function P.Upgrades(char, profileID, opts)
    opts = opts or {}
    if not char or not profileID then return {}, "no character or profile" end
    local profile = ns.Gear.Profile(profileID)
    if not profile then return {}, "unknown profile" end

    local mine = {}
    for _, entry in ipairs(P.Known(char)) do
        if entry.name then mine[entry.name] = entry end
    end
    if next(mine) == nil then return {}, "no professions scanned" end

    -- Score what the character currently wears, per slot, so a gain is a real comparison.
    local equippedScore = {}
    for _, slot in ipairs(ns.Util.SLOTS) do
        local equippedID = char.equipped and char.equipped[slot.id]
        local item = equippedID and ns.Gear.Item(equippedID)
        equippedScore[slot.id] = item and ns.Gear.Score(item, profileID, char.level) or 0
    end

    local out = {}
    for spellID, recipe in pairs(ns.Data.Recipes or {}) do
        local profession = mine[recipe.profession]
        if profession then
            for _, itemID in ipairs(recipe.makes or {}) do
                local item = ns.Gear.Item(itemID)
                if item and item.invType and item.invType > 0 then
                    local slotID
                    for _, slot in ipairs(ns.Util.SLOTS) do
                        local wanted = ns.Util.INV_TYPES_FOR_SLOT[slot.id]
                        if wanted and wanted[item.invType] and not slotID then
                            slotID = slot.id
                        end
                    end
                    if slotID and ns.Gear.Usable(item, char, slotID) then
                        local score = ns.Gear.Score(item, profileID, char.level)
                        if score and score > (equippedScore[slotID] or 0) then
                            out[#out + 1] = {
                                spellID = spellID,
                                recipe = recipe,
                                itemID = itemID,
                                item = item,
                                slotID = slotID,
                                score = score,
                                gain = ns.Util.Round(score - (equippedScore[slotID] or 0), 3),
                                known = P.Knows(char, spellID),
                                profession = recipe.profession,
                                professionRank = profession.rank,
                            }
                        end
                    end
                end
            end
        end
    end

    table.sort(out, function(a, b) return a.gain > b.gain end)
    local limit = opts.limit or 20
    while #out > limit do table.remove(out) end
    return out
end

--- What the dataset cannot tell us yet, named so the UI can say it rather than imply it.
P.MISSING_DATA = { "reagents", "skillRequired", "taughtBy" }

function P.Coverage()
    local total, withDetail = 0, 0
    for _, recipe in pairs(ns.Data.Recipes or {}) do
        total = total + 1
        if recipe.reagents or recipe.skillRequired or recipe.taughtBy then
            withDetail = withDetail + 1
        end
    end
    return total, withDetail
end
