local ns, T = ...
local Role = ns.Role

local function char(trees, classID)
    return { classID = classID or 11, traits = { trees = trees } }
end

local id, reason = Role.Infer(char(nil))
T.nilish(id, "no role without a talent scan")
T.ok(reason:find("not scanned"), "and it says why")

T.nilish(Role.Infer(char({ { name = "Balance", spent = 0 } })), "no role at zero points")

id, reason = Role.Infer(char({ { name = "Balance", spent = 2 },
                               { name = "Feral Combat", spent = 0 },
                               { name = "Restoration", spent = 14 } }))
T.eq(id, "restoration", "the dominant tree picks the role")
T.ok(reason:find("14 of 16"), "the reason shows the point split")

T.eq(Role.Infer(char({ { name = "Feral Combat", spent = 11 } })), "feral-tank",
    "feral defaults to the tank role the tree's ordering supports")

id, reason = Role.Infer(char({ { name = "Elemental", spent = 9 } }, 7))
T.nilish(id, "an unmapped class reports no role")
T.ok(reason:find("no stat profile"), "and names the gap")

-- Feral covers two play styles and the client cannot tell them apart, so the user chooses.
T.ok(Role.Options("feral-tank") ~= nil, "feral is a split role")
T.nilish(Role.Options("balance"), "balance is not")

ns.db.settings.roleChoice = "feral-dps"
id, reason = Role.Infer(char({ { name = "Feral Combat", spent = 11 } }))
T.eq(id, "feral-dps", "the user's choice selects cat over bear")
T.ok(reason:find("chosen by you"), "and says it was chosen")
ns.db.settings.roleChoice = nil

ns.db.settings.pinnedRole = "balance"
id, reason = Role.Infer(char({ { name = "Restoration", spent = 20 } }))
T.eq(id, "balance", "a pinned role wins over inference")
T.ok(reason:find("pinned"), "and says it was pinned")
ns.db.settings.pinnedRole = nil
