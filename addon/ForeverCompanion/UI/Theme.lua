local ADDON, ns = ...

-- Visual language for every panel. One place, so the modules cannot drift apart.

local T = {}
ns.Theme = T

T.FONT = "GameFontHighlight"
T.FONT_SMALL = "GameFontHighlightSmall"
T.FONT_DISABLED = "GameFontDisableSmall"
T.FONT_HEADER = "GameFontNormalLarge"

T.COLOR = {
    bg          = { 0.05, 0.05, 0.06, 0.94 },
    panel       = { 0.09, 0.09, 0.10, 0.92 },
    panelAlt    = { 0.12, 0.12, 0.13, 0.92 },
    row         = { 0.14, 0.14, 0.16, 0.55 },
    rowHover    = { 0.22, 0.20, 0.12, 0.80 },
    border      = { 0.35, 0.30, 0.18, 1.00 },
    borderBright= { 0.72, 0.60, 0.30, 1.00 },
    gold        = { 0.86, 0.72, 0.36, 1.00 },
    goldDim     = { 0.55, 0.46, 0.24, 1.00 },
    text        = { 0.92, 0.90, 0.85, 1.00 },
    textDim     = { 0.62, 0.60, 0.56, 1.00 },
    good        = { 0.35, 0.85, 0.35, 1.00 },
    warn        = { 0.95, 0.72, 0.28, 1.00 },
    bad         = { 0.90, 0.35, 0.35, 1.00 },
    selected    = { 0.30, 0.26, 0.14, 0.95 },
}

-- Blizzard's own quality colours, read through C_Item because the old global
-- GetItemQualityColor is not present on Forever (verified against the captured API surface).
local qualityCache = {}
function T.QualityColor(quality)
    quality = tonumber(quality) or 1
    if qualityCache[quality] then return unpack(qualityCache[quality]) end
    local r, g, b = 1, 1, 1
    if C_Item and C_Item.GetItemQualityColor then
        local ok, cr, cg, cb = pcall(C_Item.GetItemQualityColor, quality)
        if ok and cr then r, g, b = cr, cg, cb end
    end
    qualityCache[quality] = { r, g, b }
    return r, g, b
end

function T.QualityHex(quality)
    local r, g, b = T.QualityColor(quality)
    return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
end

function T.Hex(name)
    local c = T.COLOR[name] or T.COLOR.text
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

function T.Wrap(name, text)
    return T.Hex(name) .. tostring(text) .. "|r"
end

--- Flat coloured backing for a frame, with an optional one-pixel border.
function T.Backdrop(frame, colorName, borderName)
    local c = T.COLOR[colorName] or T.COLOR.panel
    local tex = frame:CreateTexture(nil, "BACKGROUND")
    tex:SetAllPoints()
    tex:SetColorTexture(c[1], c[2], c[3], c[4])
    frame._bg = tex
    if borderName then
        local b = T.COLOR[borderName] or T.COLOR.border
        frame._edges = {}
        local edges = {
            { "TOPLEFT", "TOPRIGHT", 0, 0, 0, 1 },
            { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 0, 0, 1 },
            { "TOPLEFT", "BOTTOMLEFT", 0, 0, 1, 0 },
            { "TOPRIGHT", "BOTTOMRIGHT", 0, 0, 1, 0 },
        }
        for _, e in ipairs(edges) do
            local line = frame:CreateTexture(nil, "BORDER")
            line:SetColorTexture(b[1], b[2], b[3], b[4])
            line:SetPoint(e[1])
            line:SetPoint(e[2])
            if e[5] == 1 then line:SetWidth(1) else line:SetHeight(1) end
            frame._edges[#frame._edges + 1] = line
        end
    end
    return tex
end

function T.SetBackdropColor(frame, colorName)
    if not frame._bg then return end
    local c = T.COLOR[colorName] or T.COLOR.panel
    frame._bg:SetColorTexture(c[1], c[2], c[3], c[4])
end

--- The icon texture for an item id, or the generic question mark.
function T.ItemIcon(itemID)
    if C_Item and C_Item.GetItemIconByID then
        local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
        if ok and icon then return icon end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

T.SCALE_MIN, T.SCALE_MAX = 0.7, 1.4
