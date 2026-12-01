local ns, T, stub = ...

-- F012: the localised class name must never be a data key -----------------------------------
stub.restricted = false
local profile = ns.Scanner.Scan()
T.ok(profile ~= nil, "a scan succeeds out of combat")
T.eq(profile.class, "Druidin", "the localised name is kept for display")
T.eq(profile.classFile, "DRUID", "the canonical token is stored")
T.eq(profile.classID, 11, "and the numeric class id is stored")

-- The whole point: proficiency must resolve on a German client.
T.ok(ns.Data.Proficiency[profile.classID] ~= nil,
    "proficiency resolves by class id on a localised client")
T.nilish(ns.Data.Proficiency[profile.class],
    "and is NOT reachable by the localised class name, which is why the id is the key")

local gated = { reqLevel = 1, classMask = -1, itemClass = "Armor", subclass = "Plate",
                invType = 5 }
T.eq(ns.Gear.Usable(gated, profile, 5), false,
    "a German-client Druid is still refused plate — the F012 bypass is closed")

-- Fail closed: an unknown class id must refuse equipment, not wave it through.
local unknown = { classID = 999, class = "Mystery", level = 60 }
local ok, why = ns.Gear.Usable(gated, unknown, 5)
T.eq(ok, false, "an unknown class id refuses equipment rather than skipping the check")
T.ok(why:find("no proficiency data"), "and says why")

-- F013: only learned professions, no internal or test lines ---------------------------------
local names = {}
for _, info in pairs(profile.professions or {}) do names[info.name] = true end
T.ok(names["Alchemy"], "a learned profession is reported")
T.ok(names["Cooking"], "so is a learned secondary")
T.nilish(names["Test Profession [DNT]"], "an internal [DNT] line is not reported")
T.nilish(names["zzOldTailoring"], "nor is a deprecated line")
T.nilish(names["Blacksmithing"], "nor an unlearned profession the client merely knows about")
T.eq(ns.Util.Count(profile.professions), 3, "exactly the three learned lines")
for _, info in pairs(profile.professions) do
    T.ok(info.max ~= nil and info.max > 0, info.name .. " reports a real maximum, not 0/0")
end

-- Fail closed when the profession API is missing.
local realGetProfessions = GetProfessions
GetProfessions = nil
local again = ns.Scanner.Scan()
T.eq(ns.Util.Count(again.professions), 0, "no professions are invented when the API is absent")
T.ok(type(again._partial) == "table" and again._partial.professions ~= nil,
    "and the gap is recorded as unread")
GetProfessions = realGetProfessions

-- Scanning refuses under restriction, and stores nothing ------------------------------------
stub.restricted = true
local refused, reason = ns.Scanner.Scan()
T.nilish(refused, "a scan under restriction is refused")
T.ok(reason:find("restriction is active"), "and says which")
stub.restricted = false
ns.Scanner.Scan()
