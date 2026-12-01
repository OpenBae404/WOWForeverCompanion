local ADDON, ns = ...

if GetLocale() ~= "deDE" then return end

local L = ns.L

-- Partial translation. Anything missing falls back to the enUS string, and an untranslated
-- key is visible as [KEY] rather than blank.
L.TAB_DASHBOARD = "Übersicht"
L.TAB_BIS = "Ausrüstung"
L.SCAN = "Neu einlesen"
L.SCANNING_REFUSED = "Einlesen abgelehnt, solange eine Kampfbeschränkung aktiv ist. Es läuft nach dem Kampf."
L.NO_PROFILE = "Noch kein Charakter eingelesen. Tippe /fc scan."
L.ROLE = "Rolle"
L.ROLE_UNKNOWN = "nicht bestimmt"
L.LEVEL = "Stufe"
L.GOLD = "Gold"
L.PROFESSIONS = "Berufe"
L.TOP_UPGRADES = "Größte Verbesserungen"
L.EQUIP_NOW = "Jetzt anlegen (bereits im Besitz)"
L.ACQUIRE = "Besorgen"
L.SCORE = "Wertung"
L.NO_SCORE = "keine belegte Statpriorität für diese Rolle"
L.SLOT_EMPTY = "leer"
L.CLASSIC_DERIVED = "Werte aus Classic übernommen"
L.NOT_SCANNED = "nicht eingelesen"
L.PARTIAL = "Einige Daten konnten nicht gelesen werden:"
L.SCORE_DISCLAIMER = "Wertungen sind gewichtet, nicht simuliert. Forever gibt Addons kein Kampfprotokoll, daher kann kein Addon DPS oder HPS messen."

L.SLOT_HEAD = "Kopf"
L.SLOT_NECK = "Hals"
L.SLOT_SHOULDER = "Schulter"
L.SLOT_BACK = "Rücken"
L.SLOT_CHEST = "Brust"
L.SLOT_WRIST = "Handgelenke"
L.SLOT_HANDS = "Hände"
L.SLOT_WAIST = "Taille"
L.SLOT_LEGS = "Beine"
L.SLOT_FEET = "Füße"
L.SLOT_FINGER1 = "Ring 1"
L.SLOT_FINGER2 = "Ring 2"
L.SLOT_TRINKET1 = "Schmuck 1"
L.SLOT_TRINKET2 = "Schmuck 2"
L.SLOT_MAINHAND = "Waffenhand"
L.SLOT_OFFHAND = "Schildhand"
L.SLOT_RANGED = "Distanz / Relikt"
