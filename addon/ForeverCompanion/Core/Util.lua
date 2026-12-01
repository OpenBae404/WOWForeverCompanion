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
U.INV_TYPES_FOR_SLOT = {
    [1] = { [1] = true },
    [2] = { [2] = true },
    [3] = { [3] = true },
    [5] = { [5] = true, [20] = true },
    [6] = { [6] = true },
    [7] = { [7] = true },
    [8] = { [8] = true },
    [9] = { [9] = true },
    [10] = { [10] = true },
    [11] = { [11] = true },
    [12] = { [11] = true },
    [13] = { [12] = true },
    [14] = { [12] = true },
    [15] = { [16] = true },
    [16] = { [13] = true, [17] = true, [21] = true, [22] = true, [15] = true, [25] = true, [26] = true },
    [17] = { [13] = true, [22] = true, [23] = true, [14] = true },
    [18] = { [15] = true, [25] = true, [26] = true, [28] = true },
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
