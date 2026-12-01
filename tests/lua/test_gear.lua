local ns, T = ...
local G = ns.Gear

local function druid(level, over)
    local c = { classID = 11, class = "Druid", level = level or 29,
                equipped = {}, bags = {}, bank = {} }
    for k, v in pairs(over or {}) do c[k] = v end
    return c
end

-- F001: level scope is enforced, never extrapolated -----------------------------------------
local pid, status = G.ProfileFor("restoration", 29)
T.eq(pid, "druid-restoration-dungeon", "level 29 gets the levelling profile")
T.ok(status.ok, "and the status is ok")

pid, status = G.ProfileFor("restoration", 60)
T.eq(pid, "druid-restoration-60", "level 60 gets the published weight profile")

pid, status = G.ProfileFor("restoration", 45)
T.nilish(pid, "level 45 falls in the declared gap and gets no profile")
T.ok(status.reason:find("no sourced stat profile covers level 45"), "and the reason says so")
T.ok(status.gap ~= nil, "and the declared gap is attached")
T.ok(status.nearest ~= nil, "and the nearest profile is named but not used")

pid, status = G.ProfileFor("feral-dps", 29)
T.nilish(pid, "cat DPS has no sourced profile below 55")
T.ok(status.gap ~= nil, "and that gap is declared, not silent")
T.eq(G.ProfileFor("feral-dps", 60), "druid-feral-dps-60", "cat DPS is sourced at level 60")

local resto = { stats = { healing = 20, spirit = 6 }, invType = 5, itemClass = "Armor",
                subclass = "Leather", classMask = -1, reqLevel = 25 }
local none, _, why = G.Score(resto, "druid-restoration-60", 29)
T.nilish(none, "a level 60 profile refuses to score a level 29 character")
T.ok(why:find("sourced for levels"), "and says why")

-- Scoring: both methods ----------------------------------------------------------------------
local score, breakdown = G.Score(resto, "druid-restoration-dungeon", 29)
T.ok(score and score > 0, "the ordering method scores a healing piece")
T.ok(breakdown.healing > breakdown.spirit, "healing outweighs spirit, as the ordering says")

local sixty = druid(60)
local pubScore, pubBreak = G.Score({ stats = { healing = 20, mp5 = 4 }, invType = 5,
    itemClass = "Armor", subclass = "Leather", classMask = -1, reqLevel = 60 },
    "druid-restoration-60", 60)
T.eq(pubScore, 20 * 1.0 + 4 * 1.8, "published weights are applied as given, unnormalised")
T.eq(pubBreak.mp5, 7.2, "and mp5 at 1.8 outweighs healing at 1.0 per point")

-- F005: the bear armour multiplier ----------------------------------------------------------
local armour = { armor = 100, stats = {}, invType = 5, itemClass = "Armor",
                 subclass = "Leather", classMask = -1, reqLevel = 1 }
local _, bearBreak = G.Score(armour, "druid-feral-tank-dungeon", 29)
local scales = G.Scales(29)
local weights = G.Weights("druid-feral-tank-dungeon")
T.eq(bearBreak.armor, ns.Util.Round(weights.armor * 100 * 2.8 / scales.armor, 3),
    "item armour is multiplied by 2.8: an increase of 180% is x2.8, not x1.8")
T.eq(G.Profile("druid-feral-tank-dungeon").bearArmorMultiplier, 2.8,
    "and the multiplier is carried in the data, not hardcoded in the engine")
T.nilish(G.Profile("druid-feral-tank-60").bearArmorMultiplier,
    "the published level 60 weights price armour themselves, so no multiplier is applied")

-- F006: equipment compatibility -------------------------------------------------------------
T.eq(G.Usable({ reqLevel = 40, classMask = -1 }, druid()), false, "too high a level is refused")
T.eq(G.Usable({ reqLevel = 1, classMask = 1 }, druid()), false, "a warrior-only item is refused")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Armor", subclass = "Plate" },
    druid()), false, "a druid is never offered plate")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Armor", subclass = "Shield",
    invType = 14 }, druid(), 17), false, "a druid is never offered a shield")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Weapon", subclass = "Dagger",
    invType = 13 }, druid(), 17), false, "a druid cannot dual wield an off-hand dagger")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Weapon", subclass = "Dagger",
    invType = 13 }, druid(), 16), true, "but the same dagger is fine in the main hand")
T.eq(G.Usable({ reqLevel = 1, classMask = -1, itemClass = "Armor", subclass = "Idol",
    invType = 28 }, druid(), 18), true, "an idol fits the relic slot")
T.nilish(ns.Util.INV_TYPES_FOR_SLOT[16][15], "a bow is not a main-hand candidate")
T.nilish(ns.Util.INV_TYPES_FOR_SLOT[17][17], "a two-hander is not an off-hand candidate")

-- F007: availability is three-state ---------------------------------------------------------
local avail = G.Availability(-1)
T.eq(avail, "unknown", "an item with no source is unknown, never obtainable")

-- F003: an owned upgrade is found regardless of where it ranks -------------------------------
local chest = G.Candidates(5, druid(), "druid-restoration-dungeon", { limit = 30 })
T.ok(#chest > 5, "the real dataset yields many chest candidates")
local lowRanked = chest[#chest]
local withBag = druid(29, { bags = { [lowRanked.itemID] = 1 } })
local rows = G.Report(withBag, "druid-restoration-dungeon", { limit = 3 })
local found
for _, row in ipairs(rows) do
    if row.slot.id == 5 and row.ownedUpgrade then found = row.ownedUpgrade.itemID end
end
T.eq(found, lowRanked.itemID,
    "an owned upgrade ranked below the candidate limit is still reported")

local acquireClean = true
for _, row in ipairs(rows) do
    for _, c in ipairs(row.acquire) do if c.owned then acquireClean = false end end
end
T.ok(acquireClean, "nothing owned appears in the acquire list")

-- F006: set-level conflicts -----------------------------------------------------------------
local bySlot = {
    [16] = { acquire = { { itemID = 1, item = { invType = 17 } } } },
    [17] = { acquire = { { itemID = 2, item = { invType = 23 } } }, ownedUpgrade = nil },
    [11] = { acquire = { { itemID = 3, item = { unique = true } } } },
    [12] = { acquire = { { itemID = 3, item = { unique = true } } } },
}
G.ResolveConflicts(bySlot)
T.ok(bySlot[17].blocked ~= nil, "a two-handed main hand blocks the off hand")
T.eq(#bySlot[17].acquire, 0, "and clears its candidates")
T.eq(#bySlot[12].acquire, 0, "a unique-equipped item is not recommended in both ring slots")

-- Candidates over the real dataset ----------------------------------------------------------
local ordered, usable = true, true
for i, c in ipairs(chest) do
    if i > 1 and chest[i - 1].score < c.score then ordered = false end
    if not G.Usable(c.item, druid(), 5) then usable = false end
    if c.item.invType ~= 5 and c.item.invType ~= 20 then usable = false end
end
T.ok(ordered, "candidates come back ranked")
T.ok(usable, "every candidate is usable and fits the slot")

local top = G.TopUpgrades(druid(), "druid-restoration-dungeon", 3)
T.ok(top and #top > 0 and #top <= 3, "top upgrades returns at most the asked-for count")

local lowbie = druid(1)
T.nilish(G.ProfileFor("restoration", 1), "a level 1 character has no sourced profile")

-- A level 60 report runs on the published weights -------------------------------------------
local sixtyRows = G.Report(sixty, "druid-restoration-60", { limit = 3 })
T.ok(sixtyRows ~= nil and #sixtyRows > 0, "a level 60 report is produced")

-- Target ownership is six states, not a boolean (review finding RC1-P1-3) --------------------
-- "No upgrade was found" used to be counted as "you own the best item", so a slot with no data
-- in the dataset and an off hand blocked by a two-hander both rendered as complete.
local progress = G.TargetProgress(sixtyRows, sixty)
T.eq(progress.slots, #sixtyRows, "every slot is classified")
local sum = progress.counts[G.TARGET_EQUIPPED] + progress.counts[G.TARGET_OWNED]
    + progress.counts[G.TARGET_MISSING] + progress.counts[G.TARGET_BLOCKED]
    + progress.counts[G.TARGET_UNKNOWN] + progress.counts[G.TARGET_NA]
T.eq(sum, progress.slots, "into exactly one state each")
T.eq(progress.decided, progress.equipped + progress.owned + progress.missing,
    "the denominator counts only slots where a target is actually known")

-- A blocked slot is never progress.
T.eq(G.SlotTargetState({ slot = { id = 17 }, blocked = "two-hander", acquire = {} }, sixty),
    G.TARGET_BLOCKED, "an off hand a two-hander blocked is blocked, not complete")
-- A slot with no scored candidate is unknown, never progress.
T.eq(G.SlotTargetState({ slot = { id = 5 }, acquire = {} }, sixty),
    G.TARGET_UNKNOWN, "a slot with nothing in the dataset is unknown, not complete")
-- Equipping the target is the only thing that counts as equipped.
T.eq(G.SlotTargetState({ slot = { id = 5 }, equippedID = 777, acquire = {},
    best = { itemID = 777 } }, sixty), G.TARGET_EQUIPPED, "the target equipped is equipped")
T.eq(G.SlotTargetState({ slot = { id = 5 }, equippedID = 1, acquire = {},
    best = { itemID = 777, owned = true } }, sixty), G.TARGET_OWNED, "owned but not worn")
T.eq(G.SlotTargetState({ slot = { id = 5 }, equippedID = 1, acquire = {},
    best = { itemID = 777 } }, sixty), G.TARGET_MISSING, "not owned is still to acquire")

local blockedCount = 0
for _, row in ipairs(sixtyRows) do if row.blocked then blockedCount = blockedCount + 1 end end
if blockedCount > 0 then
    T.ok(progress.counts[G.TARGET_BLOCKED] == blockedCount,
        "a blocked slot in a real report lands in the blocked bucket")
end
