-- Test runner: loads the stub, the addon's files in TOC order, then each test file.
local root = (...) or "."
package.path = root .. "/tests/lua/?.lua;" .. package.path

local stub = require("stub")

local ADDON, ns = "ForeverCompanion", {}
local addon = root .. "/addon/ForeverCompanion/"

local FILES = {
    "Core/Init.lua", "Core/Util.lua", "Core/Restrictions.lua", "Locale/enUS.lua",
    "Data/Provenance.lua", "Data/Manifest.lua", "Data/Phases.lua", "Data/Proficiency.lua", "Data/Recipes.lua",
    "Data/Consumables.lua", "Data/Enchants.lua", "Data/StackingRules.lua",
    "Data/ConsumableMeta.lua",
    "Data/StatScales.lua", "Data/StatWeights.lua", "Data/StatGaps.lua",
    "Data/Talents.lua", "Data/TalentKeystones.lua", "Data/TalentBuilds.lua",
    "Data/Farms.lua", "Data/FarmMeta.lua",
    "Data/Items.lua", "Data/ItemsClassic.lua", "Data/Sources.lua", "Data/ItemSources.lua",
    "Modules/Role.lua", "Modules/Talents.lua", "Modules/TalentDump.lua", "Modules/Scanner.lua", "Modules/Gear.lua",
    "Modules/Prices.lua", "Modules/Professions.lua", "Modules/Consumables.lua", "Modules/Ledger.lua", "Modules/Farming.lua", "Modules/Filters.lua", "Modules/Lists.lua",
}

for _, file in ipairs(FILES) do
    local chunk, err = loadfile(addon .. file)
    if not chunk then error("load " .. file .. ": " .. tostring(err)) end
    chunk(ADDON, ns)
end

-- The addon normally builds its database on ADDON_LOADED; do it here.
ForeverCompanionDB = { version = 1, settings = { showClassicDerived = true,
                                                weightOverrides = {}, uiScale = 1 },
                       chars = {}, lists = {}, talentDumps = {}, talentSnapshot = nil, farmSessions = {} }
ns.db = ForeverCompanionDB

local passed, failed = 0, 0
local T = {}

function T.eq(actual, expected, label)
    if actual == expected then passed = passed + 1; return end
    failed = failed + 1
    print(string.format("  FAIL %s: expected %s, got %s",
        label, tostring(expected), tostring(actual)))
end

function T.ok(value, label)
    if value then passed = passed + 1; return end
    failed = failed + 1
    print(string.format("  FAIL %s: expected a truthy value, got %s", label, tostring(value)))
end

function T.nilish(value, label)
    if value == nil then passed = passed + 1; return end
    failed = failed + 1
    print(string.format("  FAIL %s: expected nil, got %s", label, tostring(value)))
end

for _, name in ipairs({ "test_restrictions", "test_util", "test_role", "test_gear",
                        "test_data", "test_scanner", "test_availability",
                        "test_filters", "test_lists", "test_eligibility", "test_talentdump", "test_professions", "test_talents", "test_consumables", "test_review_fixes", "test_farming",
                        "test_talentbuilds" }) do
    local chunk, err = loadfile(root .. "/tests/lua/" .. name .. ".lua")
    if not chunk then error("load " .. name .. ": " .. tostring(err)) end
    print("== " .. name)
    chunk(ns, T, stub)
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
