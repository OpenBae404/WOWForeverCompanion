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

-- Scoring profiles ---------------------------------------------------------------------------
local published, ordering = 0, 0
for id, profile in pairs(D.StatWeights) do
    local prov = D.Prov[profile.prov]
    T.ok(prov ~= nil, "profile " .. id .. " has provenance")
    T.ok(prov.source_url:find("http") == 1, "profile " .. id .. " cites a URL")
    T.ok(profile.caveat ~= nil, "profile " .. id .. " records the source's caveat")
    T.ok(profile.quoted ~= nil, "profile " .. id .. " quotes its source verbatim")
    T.ok(profile.minLevel >= 1 and profile.maxLevel <= 60
        and profile.minLevel <= profile.maxLevel,
        "profile " .. id .. " declares a sane level range")
    T.ok(next(profile.weights) ~= nil, "profile " .. id .. " carries weights")
    if profile.method == "published-weights" then
        published = published + 1
    elseif profile.method == "stat-ordering" then
        ordering = ordering + 1
    else
        T.ok(false, "profile " .. id .. " has a known method")
    end
end
T.eq(published, 4, "four profiles use published numeric weights")
T.eq(ordering, 3, "three fall back to a stat ordering")

-- No two profiles for one role may cover the same level, or the engine would have to guess.
local overlap = 0
for idA, a in pairs(D.StatWeights) do
    for idB, b in pairs(D.StatWeights) do
        if idA < idB and a.role == b.role
            and a.minLevel <= b.maxLevel and b.minLevel <= a.maxLevel then
            overlap = overlap + 1
        end
    end
end
T.eq(overlap, 0, "no role has two profiles covering the same level")

-- Gaps are declared, with a stated reason.
T.ok(#D.StatGaps > 0, "level and role gaps are declared rather than left silent")
for _, gap in ipairs(D.StatGaps) do
    T.ok(gap.reason ~= nil and #gap.reason > 20, "gap " .. gap.id .. " states why")
end

-- Every ordering-method stat must have a measured scale in the band its profile covers.
local missing = 0
for _, profile in pairs(D.StatWeights) do
    if profile.method == "stat-ordering" then
        local band = ns.Util.Band(profile.minLevel)
        for stat in pairs(profile.weights) do
            if not D.StatScales[band] or not D.StatScales[band][stat] then
                missing = missing + 1
            end
        end
    end
end
T.eq(missing, 0, "every ordering stat has a measured scale in its own level band")
