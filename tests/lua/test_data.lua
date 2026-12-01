local ns, T = ...
local D = ns.Data

T.eq(D.Manifest.clientBuild, "1.60.1.71139", "the manifest names the client build")
T.eq(D.Manifest.currentPhase, "pre-raid", "and the content phase")
T.ok(D.Manifest.credits.ForeverDB ~= nil, "credits are carried for attribution")

T.ok(ns.Util.Count(D.Items) > 1000, "the Forever item set is populated")
T.ok(ns.Util.Count(D.ItemsClassic) > 1000, "the Classic-derived set is populated")

-- The two sets must never overlap: a Classic-filled row must not masquerade as client data.
local overlap = 0
for id in pairs(D.ItemsClassic) do
    if D.Items[id] then overlap = overlap + 1 end
end
T.eq(overlap, 0, "no item appears in both the Forever and Classic-derived sets")

-- Every row resolves a real provenance envelope with a closed confidence value.
local allowed = { VERIFIED = true, HIGH_CONFIDENCE = true, COMMUNITY_ESTIMATE = true,
                  UNVERIFIED = true, CLASSIC_DERIVED = true, OUTDATED = true,
                  UNAVAILABLE = true }
local bad, checked = 0, 0
for _, item in pairs(D.Items) do
    checked = checked + 1
    local prov = D.Prov[item.prov]
    if not prov or not allowed[prov.confidence] or prov.client_build ~= D.Manifest.clientBuild then
        bad = bad + 1
    end
end
T.ok(checked > 0, "provenance was actually checked")
T.eq(bad, 0, "every Forever item resolves a valid envelope at the manifest build")

local classicMislabelled = 0
for _, item in pairs(D.ItemsClassic) do
    local prov = D.Prov[item.prov]
    if not prov or prov.confidence ~= "CLASSIC_DERIVED" then
        classicMislabelled = classicMislabelled + 1
    end
end
T.eq(classicMislabelled, 0, "every Classic-derived item is labelled as such")

-- A drop chance of zero would be a fabricated number; absent must stay absent.
local zeroChance = 0
for _, refs in pairs(D.ItemSources) do
    for _, ref in ipairs(refs) do
        if ref.chance == 0 then zeroChance = zeroChance + 1 end
        if not D.Sources[ref.s] then zeroChance = zeroChance + 1 end
    end
end
T.eq(zeroChance, 0, "no zero drop chances and every source reference resolves")

-- Weight profiles ---------------------------------------------------------------------------
local sourced, unavailable = 0, 0
for id, profile in pairs(D.StatWeights) do
    local prov = D.Prov[profile.prov]
    T.ok(prov ~= nil, "profile " .. id .. " has provenance")
    if prov.confidence == "UNAVAILABLE" then
        unavailable = unavailable + 1
        T.nilish(next(profile.factors), "profile " .. id .. " carries no invented factors")
    else
        sourced = sourced + 1
        T.ok(prov.source_url:find("http") == 1, "profile " .. id .. " cites a URL")
        T.ok(profile.caveat ~= nil, "profile " .. id .. " records the source's caveat")
    end
end
T.eq(sourced, 3, "three Druid profiles are sourced")
T.eq(unavailable, 2, "two are declared unavailable rather than guessed")

-- Scales are measured, so every sourced factor must have one in the player's band.
local missing = 0
for id, profile in pairs(D.StatWeights) do
    for stat in pairs(profile.factors) do
        if not D.StatScales[20] or not D.StatScales[20][stat] then missing = missing + 1 end
    end
end
T.eq(missing, 0, "every sourced stat has a measured scale in the level 20-29 band")
