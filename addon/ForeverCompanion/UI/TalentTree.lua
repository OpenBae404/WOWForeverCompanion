local ADDON, ns = ...

-- The visual talent tree, drawn from the 52 nodes read off a live client.
-- Three columns, seven tiers, your points against a recommended build. It changes nothing.

local UI, T, W, L = ns.UI, ns.Theme, ns.Widgets, ns.L

local SPEC_ORDER = { "balance", "feral", "restoration" }
local SPEC_LABEL = { balance = "SPEC_BALANCE", feral = "TREE_FERAL",
                     restoration = "SPEC_RESTORATION" }

local function nodeIcon(node)
    if node.spellID and C_Spell and C_Spell.GetSpellTexture then
        local ok, texture = pcall(C_Spell.GetSpellTexture, node.spellID)
        if ok and texture then return texture end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

--- Current rank per node, from the snapshot. Never a live read.
local function currentRanks(char)
    local describe = char and char.classID
        and ns.Talents.Cached(char.classID, char.traits and char.traits.configID)
    if not describe then return nil end
    return describe.nodeRanks or nil, describe
end

UI.drawers.talents = function(content)
    local char = ns.Char()
    W.Text(content, T.Wrap("gold", L.NAV_TALENTS), T.FONT_HEADER)

    local tree = char and ns.Talents.Tree(char.classID)
    if not tree then
        W.Text(content, L.TALENTS_CLASS_UNKNOWN, T.FONT, 0, "warn")
        return
    end

    local ranks, describe = currentRanks(char)
    if describe then
        local line = {}
        for _, spec in ipairs(SPEC_ORDER) do
            line[#line + 1] = string.format("%s %d", L[SPEC_LABEL[spec]],
                (describe.spent and describe.spent[spec]) or 0)
        end
        W.Text(content, table.concat(line, "   ·   ") ..
            string.format("   (%d/%d)", describe.total or 0, tree.maxPoints),
            T.FONT_SMALL)
        if describe.roleConfidence and describe.roleConfidence ~= "VERIFIED" then
            W.Text(content, T.Wrap("warn", tostring(describe.roleReason)), T.FONT_DISABLED)
        end
    else
        W.Text(content, L.TALENTS_NOT_SCANNED, T.FONT_SMALL, 0, "warn")
    end

    -- Recommended build for the selected role, if one is published.
    local _, role = UI.CurrentProfile()
    local build = role and ns.Data.TalentBuilds and ns.Data.TalentBuilds[role] or nil
    if build then
        W.Text(content, string.format("%s: %s", L.RECOMMENDED, build.name), T.FONT_SMALL)
        local prov = ns.Data.Prov[build.prov]
        W.Text(content, string.format("%s · %s", build.purpose or "",
            prov and prov.confidence or "?"), T.FONT_DISABLED, 0, "textDim")
    else
        W.Text(content, L.NO_BUILD_FOR_ROLE, T.FONT_DISABLED, 0, "textDim")
    end
    W.Advance(content, 6)

    -- Group nodes by spec and tier.
    local grid = {}
    for nodeID, node in pairs(tree.nodes) do
        grid[node.spec] = grid[node.spec] or {}
        grid[node.spec][node.tier] = grid[node.spec][node.tier] or {}
        local row = grid[node.spec][node.tier]
        row[#row + 1] = { nodeID = nodeID, node = node }
    end
    for _, tiers in pairs(grid) do
        for _, row in pairs(tiers) do
            table.sort(row, function(a, b) return a.node.name < b.node.name end)
        end
    end

    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(content._y or 0))
    local columnWidth = math.floor(((content:GetWidth() or 700) - 20) / 3)
    holder:SetSize(content:GetWidth(), 7 * 46 + 26)
    content._pool = content._pool or {}
    content._pool[#content._pool + 1] = holder

    for index, spec in ipairs(SPEC_ORDER) do
        local x = (index - 1) * columnWidth
        local header = W.FontString(holder, T.FONT_SMALL)
        header:SetPoint("TOPLEFT", x + 4, 0)
        header:SetTextColor(unpack(T.COLOR.gold))
        header:SetText(L[SPEC_LABEL[spec]])

        for tier = 1, 7 do
            local row = (grid[spec] or {})[tier] or {}
            for position, entry in ipairs(row) do
                local button = W.SlotButton(holder, 30)
                button:SetPoint("TOPLEFT", x + 4 + (position - 1) * 34, -(18 + (tier - 1) * 46))
                button.icon:SetTexture(nodeIcon(entry.node))

                local have = ranks and ranks[entry.nodeID] or 0
                local want = build and build.points and build.points[entry.node.name] or nil
                button.ilvl:SetText(string.format("%d/%d", have, entry.node.maxRanks))

                -- Colour the border by how the current allocation compares with the build.
                local colour = T.COLOR.border
                if have > 0 then colour = T.COLOR.gold end
                if want then
                    if have == want then colour = T.COLOR.good
                    elseif have < want then colour = T.COLOR.warn
                    else colour = T.COLOR.bad end
                end
                if button._edges then
                    for _, line in ipairs(button._edges) do
                        line:SetColorTexture(colour[1], colour[2], colour[3], 1)
                    end
                end

                local detail = {
                    string.format("%s  (%s, tier %d)", entry.node.name,
                        L[SPEC_LABEL[spec]], tier),
                    string.format("%s: %d/%d", L.CURRENT, have, entry.node.maxRanks),
                }
                if want then
                    detail[#detail + 1] = string.format("%s: %d/%d", L.RECOMMENDED, want,
                        entry.node.maxRanks)
                    if have ~= want then
                        detail[#detail + 1] = string.format("%s %+d", L.DIFFERENCE, have - want)
                    end
                end
                detail[#detail + 1] = string.format("spell %d · node %d", entry.node.spellID,
                    entry.nodeID)
                button.emptyText = table.concat(detail, "\n")
                button.tooltipExtra = button.emptyText
                button.itemID = nil
                button:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(detail[1], 1, 0.82, 0.4)
                    for i = 2, #detail do
                        GameTooltip:AddLine(detail[i], 0.85, 0.85, 0.82, true)
                    end
                    GameTooltip:Show()
                end)
                button:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
        end
    end
    W.Advance(content, 7 * 46 + 32)

    W.Text(content, L.TALENT_LEGEND, T.FONT_DISABLED, 0, "textDim")
    W.Text(content, L.TALENT_NO_CHANGE, T.FONT_DISABLED, 0, "textDim")
end
