local ns, T = ...
local G = ns.Gear

local druid = { classID = 11, class = "Druid", level = 29, equipped = {}, bags = {} }

-- Scoring ------------------------------------------------------------------------------------
local resto = { stats = { healing = 20, spirit = 6 }, invType = 5, itemClass = "Armor",
                subclass = "Leather", classMask = -1, reqLevel = 25 }
local score, breakdown = G.Score(resto, "druid-restoration", 29)
T.ok(score and score > 0, "a healing piece scores for the resto profile")
T.ok(breakdown.healing > breakdown.spirit, "healing outweighs spirit, as the ordering says")

local none = G.Score({ stats = { strength = 50 }, invType = 5 }, "druid-restoration", 29)
T.eq(none, 0, "a stat outside the ordering contributes nothing")

-- An UNAVAILABLE profile must refuse, not fall back to another role's ordering.
local catScore, _, catReason = G.Score(resto, "druid-feral-dps", 29)
T.nilish(catScore, "the unsourced cat profile scores nothing")
T.ok(catReason:find("sourced"), "and says no priority was sourced")

local report, reportReason = G.Report(druid, "druid-feral-dps")
T.nilish(report, "and it produces no report either")
T.ok(reportReason ~= nil, "with a stated reason")

T.nilish(G.Score(resto, "no-such-profile", 29), "an unknown profile scores nothing")

-- The Forever bear armour multiplier --------------------------------------------------------
local armour = { armor = 100, stats = {}, invType = 5, itemClass = "Armor",
                 subclass = "Leather", classMask = -1, reqLevel = 1 }
local bear = G.Score(armour, "druid-feral-tank", 29)
local plain = select(2, G.Score(armour, "druid-feral-tank", 29))
T.ok(bear > 0, "armour scores for the bear profile")
local scales = G.Scales(29)
local factors = G.Factors("druid-feral-tank")
local expected = ns.Util.Round(factors.armor * 100 * G.BEAR_ARMOR_MULTIPLIER / scales.armor, 3)
T.eq(plain.armor, expected, "item armour is multiplied by 1.8 for bear, as the source states")

-- Usability ---------------------------------------------------------------------------------
T.eq(G.Usable({ reqLevel = 40, classMask = -1 }, druid), false, "too high a level is refused")
T.eq(G.Usable({ reqLevel = 1, classMask = 1 }, druid), false, "a warrior-only item is refused")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Armor", subclass = "Plate" },
    druid), false, "a druid is never offered plate")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Armor", subclass = "Leather" },
    druid), true, "leather is fine")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Weapon", subclass = "Sword" },
    druid), false, "a druid is never offered a sword")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Weapon", subclass = "Staff" },
    druid), true, "a staff is fine")

-- Candidates over the real dataset ----------------------------------------------------------
local chest = G.Candidates(5, druid, "druid-restoration", { limit = 5 })
T.ok(#chest > 0, "the real dataset yields chest candidates for a level 29 druid")
local ordered = true
for i = 2, #chest do
    if chest[i - 1].score < chest[i].score then ordered = false end
end
T.ok(ordered, "candidates come back ranked")
local allUsable = true
for _, c in ipairs(chest) do
    if not G.Usable(c.item, druid) then allUsable = false end
    if c.item.invType ~= 5 and c.item.invType ~= 20 then allUsable = false end
end
T.ok(allUsable, "every candidate is usable and fits the slot")

-- Owned versus acquire ----------------------------------------------------------------------
local owned = chest[1]
local withBag = { classID = 11, class = "Druid", level = 29, equipped = {},
                  bags = { [owned.itemID] = 1 } }
local rows = G.Report(withBag, "druid-restoration", { limit = 5 })
local foundOwned = false
for _, row in ipairs(rows) do
    if row.slot.id == 5 and row.ownedUpgrade and row.ownedUpgrade.itemID == owned.itemID then
        foundOwned = true
    end
end
T.ok(foundOwned, "an upgrade already in the bags is reported as equip-now, not acquire")

local acquireOnly = true
for _, row in ipairs(rows) do
    for _, c in ipairs(row.acquire) do
        if c.owned then acquireOnly = false end
    end
end
T.ok(acquireOnly, "nothing owned appears in the acquire list")

-- Top upgrades ------------------------------------------------------------------------------
local top = G.TopUpgrades(druid, "druid-restoration", 3)
T.ok(top and #top > 0 and #top <= 3, "top upgrades returns at most the asked-for count")
local gainsOrdered = true
for i = 2, #top do
    if top[i - 1].gain < top[i].gain then gainsOrdered = false end
end
T.ok(gainsOrdered, "top upgrades are ordered by gain")

-- Empty character ---------------------------------------------------------------------------
local lowbie = { classID = 11, class = "Druid", level = 1, equipped = {}, bags = {} }
local lowRows = G.Report(lowbie, "druid-restoration")
T.ok(lowRows ~= nil, "a level 1 character still gets a report")
