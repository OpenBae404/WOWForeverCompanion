local ADDON, ns = ...

ns.L = setmetatable({}, {
    -- A missing key shows as [key] so a gap is visible instead of blank.
    __index = function(_, key) return "[" .. tostring(key) .. "]" end,
})

local L = ns.L

L.ADDON_NAME = "ForeverCompanion"
L.TAB_DASHBOARD = "Dashboard"
L.TAB_BIS = "Gear"
L.SCAN = "Rescan"
L.SCANNING_REFUSED = "Scan refused while a combat restriction is active. It will run when combat ends."
L.NO_PROFILE = "No character scanned yet. Type /fc scan."
L.ROLE = "Role"
L.ROLE_UNKNOWN = "not determined"
L.LEVEL = "Level"
L.GOLD = "Gold"
L.PROFESSIONS = "Professions"
L.TOP_UPGRADES = "Highest-value upgrades"
L.EQUIP_NOW = "Equip now (already owned)"
L.ACQUIRE = "Acquire"
L.SCORE = "Score"
L.NO_SCORE = "no sourced stat priority for this role"
L.SLOT_EMPTY = "empty"
L.CLASSIC_DERIVED = "Classic-derived stats"
L.NOT_SCANNED = "not scanned"
L.PARTIAL = "Some data could not be read:"
L.DATA_BUILD = "Data from client build %s, phase %s"
L.CREDITS = "Game data: foreverdb.net, everloot.app, gBlaku/wow-forever-kb"
L.SCORE_DISCLAIMER = "Scores are weighted, not simulated. Forever gives addons no combat log, so no addon can measure DPS or HPS."
L.METHOD = "Method: %s, from %s"
L.NO_CAPS = "No stat caps or diminishing returns are applied: no Forever values have been published."
L.UNAVAILABLE = "[?]"

L.SLOT_HEAD = "Head"
L.SLOT_NECK = "Neck"
L.SLOT_SHOULDER = "Shoulder"
L.SLOT_BACK = "Back"
L.SLOT_CHEST = "Chest"
L.SLOT_WRIST = "Wrist"
L.SLOT_HANDS = "Hands"
L.SLOT_WAIST = "Waist"
L.SLOT_LEGS = "Legs"
L.SLOT_FEET = "Feet"
L.SLOT_FINGER1 = "Ring 1"
L.SLOT_FINGER2 = "Ring 2"
L.SLOT_TRINKET1 = "Trinket 1"
L.SLOT_TRINKET2 = "Trinket 2"
L.SLOT_MAINHAND = "Main hand"
L.SLOT_OFFHAND = "Off hand"
L.SLOT_RANGED = "Ranged / relic"
