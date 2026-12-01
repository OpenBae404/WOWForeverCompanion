local ADDON, ns = ...

local U = {}
ns.Util = U

-- Equipment slots we advise on, in the order the UI lists them.
U.SLOTS = {
    { id = 1,  key = "HEAD" },        { id = 2,  key = "NECK" },
    { id = 3,  key = "SHOULDER" },    { id = 15, key = "BACK" },
    { id = 5,  key = "CHEST" },       { id = 9,  key = "WRIST" },
    { id = 10, key = "HANDS" },       { id = 6,  key = "WAIST" },
    { id = 7,  key = "LEGS" },        { id = 8,  key = "FEET" },
    { id = 11, key = "FINGER1" },     { id = 12, key = "FINGER2" },
    { id = 13, key = "TRINKET1" },    { id = 14, key = "TRINKET2" },
    { id = 16, key = "MAINHAND" },    { id = 17, key = "OFFHAND" },
    { id = 18, key = "RANGED" },
}

-- Blizzard inventory-type ids (the dataset's `invType`) that can fill each equipment slot.
-- Corrected after review finding F006: ranged types were wrongly allowed in the main hand and
-- shields in the off hand. Gating that depends on the class (dual wield, shields, relic type)
-- is done in Gear.Usable, not here.
U.INV_TYPES_FOR_SLOT = {
    [1] = { [1] = true },                                  -- head
    [2] = { [2] = true },                                  -- neck
    [3] = { [3] = true },                                  -- shoulder
    [5] = { [5] = true, [20] = true },                     -- chest, robe
    [6] = { [6] = true },                                  -- waist
    [7] = { [7] = true },                                  -- legs
    [8] = { [8] = true },                                  -- feet
    [9] = { [9] = true },                                  -- wrist
    [10] = { [10] = true },                                -- hands
    [11] = { [11] = true },                                -- finger 1
    [12] = { [11] = true },                                -- finger 2
    [13] = { [12] = true },                                -- trinket 1
    [14] = { [12] = true },                                -- trinket 2
    [15] = { [16] = true },                                -- back
    [16] = { [13] = true, [17] = true, [21] = true },      -- one-hand, two-hand, main hand
    [17] = { [13] = true, [14] = true, [22] = true, [23] = true }, -- off hand, shield, holdable
    [18] = { [15] = true, [25] = true, [26] = true, [28] = true }, -- ranged, thrown, relic
}

-- Two-handed weapons occupy both weapon slots.
U.TWO_HAND_INV_TYPE = 17

-- Slots that come in pairs: a recommendation must not put the same item in both.
U.PAIRED_SLOTS = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }

-- Classes that can dual wield. Not in any dataset we have, so it is written here with its
-- source: vanilla rules, where Warrior, Rogue and Hunter learn it and no other class does.
U.DUAL_WIELD_CLASSES = { [1] = true, [3] = true, [4] = true }

-- Armour subclasses that a class must have explicit proficiency for. Anything in this set and
-- absent from the class's armour list is refused. Shield and Idol were previously ungated,
-- which let a Druid be offered a shield (review finding F006).
U.GATED_ARMOR_SUBCLASSES = {
    Cloth = true, Leather = true, Mail = true, Plate = true, Shield = true, Idol = true,
    Libram = true, Totem = true, Sigil = true,
}

U.BAND_SIZE = 10
U.MAX_LEVEL = 60

function U.Band(level)
    level = tonumber(level) or 0
    if level > U.MAX_LEVEL then level = U.MAX_LEVEL end
    if level < 0 then level = 0 end
    return math.floor(level / U.BAND_SIZE) * U.BAND_SIZE
end

function U.ClassBit(classID)
    -- The dataset's classMask uses bit = classID - 1; -1 or 0 means "any class".
    return 2 ^ ((tonumber(classID) or 1) - 1)
end

function U.UsableByClass(classMask, classID)
    classMask = tonumber(classMask) or -1
    if classMask == -1 or classMask == 0 then return true end
    local bit = U.ClassBit(classID)
    return math.floor(classMask / bit) % 2 == 1
end

function U.Money(copper)
    copper = tonumber(copper) or 0
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    return string.format("%dg %ds %dc", g, s, copper % 100)
end

function U.Round(value, places)
    local mult = 10 ^ (places or 0)
    return math.floor((tonumber(value) or 0) * mult + 0.5) / mult
end

function U.Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

--- Index of a content phase in the shipped phase order, or nil when unknown.
-- Compared by order, never by equality: content unlocked in an earlier phase stays unlocked.
function U.PhaseIndex(phaseID)
    if not phaseID then return nil end
    for index, phase in ipairs(ns.Data and ns.Data.Phases or {}) do
        if phase.id == phaseID then return index end
    end
    return nil
end
