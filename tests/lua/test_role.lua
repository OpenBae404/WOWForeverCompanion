local ns, T = ...
local Role = ns.Role

local function char(trees, classID)
    return { classID = classID or 11, traits = { trees = trees } }
end

local id, reason = Role.Infer(char(nil))
T.nilish(id, "no role without a talent scan")
T.ok(reason:find("not scanned"), "and it says why")

id = Role.Infer(char({ { name = "Balance", spent = 0 },
                       { name = "Restoration", spent = 0 } }))
T.nilish(id, "no role at zero points spent")

id, reason = Role.Infer(char({ { name = "Balance", spent = 2 },
                               { name = "Feral Combat", spent = 0 },
                               { name = "Restoration", spent = 14 } }))
T.eq(id, "druid-restoration", "the dominant tree picks the profile")
T.ok(reason:find("14 of 16"), "the reason shows the point split")

id = Role.Infer(char({ { name = "Feral Combat", spent = 11 } }))
T.eq(id, "druid-feral-tank", "feral maps to the sourced tank profile")

id, reason = Role.Infer(char({ { name = "Elemental", spent = 9 } }, 7))
T.nilish(id, "an unmapped class reports no profile")
T.ok(reason:find("no weight profile"), "and names the gap")

ns.db.settings.pinnedRole = "druid-balance"
id, reason = Role.Infer(char({ { name = "Restoration", spent = 20 } }))
T.eq(id, "druid-balance", "a pinned role wins over inference")
T.ok(reason:find("pinned"), "and says it was pinned")
ns.db.settings.pinnedRole = nil
