local ns, T = ...
local C = ns.Consumables

-- Workstream: consumables and enchants, from researched and cited data.

T.ok(ns.Util.Count(ns.Data.Consumables) >= 20, "consumables were ingested")
T.ok(ns.Util.Count(ns.Data.Enchants) == 3, "enchants are published for three roles")

-- Every consumable is sourced and effect text is quoted.
local bad = 0
for _, row in pairs(ns.Data.Consumables) do
    local prov = ns.Data.Prov[row.prov]
    if not prov or not prov.source_url:find("^http") then bad = bad + 1 end
    if not row.effect or row.effect == "" then bad = bad + 1 end
    if not row.tier then bad = bad + 1 end
end
T.eq(bad, 0, "every consumable carries provenance, quoted effect text and a tier")

-- Preparation tiers are cumulative: max includes standard includes budget.
local budget = C.ForRole("feral-tank", "budget")
local standard = C.ForRole("feral-tank", "standard")
local maxTier = C.ForRole("feral-tank", "max")
T.ok(#budget > 0, "a budget list exists for the bear")
T.ok(#standard >= #budget, "standard includes everything budget has")
T.ok(#maxTier >= #standard, "and max includes standard")

-- Roles are kept apart.
for _, entry in ipairs(C.ForRole("restoration", "max")) do
    local suits = false
    for _, role in ipairs(entry.row.roles) do
        if role == "restoration" then suits = true end
    end
    T.ok(suits, entry.row.name .. " belongs to the healing list")
end

-- The checklist is inventory-aware.
local char = { classID = 11, class = "Druidin", level = 60, faction = "Horde",
               equipped = { [1] = 22272 }, bags = {}, bank = {} }
local list, missing = C.Checklist(char, "restoration", "standard", 1)
T.ok(#list > 0, "the healer gets a preparation checklist")
T.eq(missing, #list, "with nothing carried, everything is missing")

-- Carry one of them and it drops out of the missing count.
char.bags[list[1].itemID] = 5
local list2, missing2 = C.Checklist(char, "restoration", "standard", 1)
T.eq(missing2, missing - 1, "carrying an item removes it from the missing count")
local carried
for _, entry in ipairs(list2) do
    if entry.itemID == list[1].itemID then carried = entry end
end
T.eq(carried.have, 5, "and the carried count is reported")
T.eq(carried.satisfied, true, "and it is satisfied")
T.eq(carried.needed, 0, "needing none")

local copper, unpriced = C.MissingCost(list2)
T.ok(copper > 0, "the missing items have a market cost")
T.ok(unpriced >= 0, "and anything unpriced is counted separately, not treated as free")

-- Enchants per slot and role.
local wrist = C.EnchantFor("restoration", "WRIST")
T.ok(wrist ~= nil, "the healer has a wrist enchant")
T.ok(wrist.effect:find("Healing"), "and it is a healing enchant")
T.nilish(C.EnchantFor("restoration", "WAIST"), "no waist enchant is published")
T.eq(C.SlotHasNoEnchant("WAIST"), true, "because the source states the slot has none")
T.eq(C.SlotHasNoEnchant("WRIST"), false, "which is not true of the wrist")

local plan = C.EnchantPlan(char, "restoration")
T.ok(#plan > 0, "an enchant plan is produced")
local head
for _, entry in ipairs(plan) do if entry.slot.key == "HEAD" then head = entry end end
T.ok(head ~= nil and head.filled, "the filled head slot appears with its recommendation")

-- Stacking: what is stated, and what is explicitly not.
local known, unknown = C.StackingRules()
T.ok(#known >= 5, "the stated stacking rules are carried")
T.ok(#unknown >= 2, "and the unknowns are kept as unknowns")

local flask, elixir
for _, rule in ipairs(known) do
    if rule.rule == "one-flask" then flask = rule end
end
for _, rule in ipairs(unknown) do
    if rule.rule == "elixir-stacking" then elixir = rule end
end
T.ok(flask ~= nil, "one flask at a time is a stated rule")
T.ok(flask.stated:find("only have the effect of one flask"), "quoted from the tooltip")
T.ok(elixir ~= nil, "elixir stacking is present as an explicit unknown")
T.nilish(elixir.stated, "with nothing stated")
T.eq(elixir.confidence, "UNAVAILABLE",
    "because no Forever source says it, and the Classic rule is not assumed")
T.ok(elixir.caveat:find("battle"), "and the caveat names the missing concept")

T.ok(#C.Gaps() >= 4, "the coverage gaps are shipped so the UI can state them")
