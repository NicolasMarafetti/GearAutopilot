-- Gear Autopilot : l'habillage commun à toutes ses fenêtres.
-- Fond sombre, une couleur par type d'étape, textes clairs. Les images sont
-- dans Art/ : dessinées en blanc, elles prennent la couleur demandée.

local _, ns = ...

local Theme = {}
ns.Theme = Theme

local ART = "Interface\\AddOns\\GearAutopilot\\Art\\"
Theme.ART = ART

Theme.color = {
    bg = { 0.063, 0.057, 0.053, 0.98 },
    side = { 0.090, 0.082, 0.076, 1 },
    panel = { 0.118, 0.108, 0.100, 1 },
    raised = { 0.165, 0.150, 0.138, 1 },
    hover = { 0.225, 0.205, 0.185, 1 },
    line = { 0.250, 0.222, 0.190, 1 },
    gold = { 0.945, 0.790, 0.430, 1 },
    text = { 0.930, 0.905, 0.860, 1 },
    muted = { 0.640, 0.600, 0.545, 1 },
    good = { 0.500, 0.870, 0.480, 1 },
    bad = { 0.960, 0.450, 0.410, 1 },
    warn = { 1.000, 0.640, 0.280, 1 },
}
-- Les mêmes, à écrire dans un texte.
Theme.hex = { gold = "|cfff1ca6e", text = "|cffede7db", muted = "|cffa3998b", good = "|cff80de7a", bad = "|cfff57369", warn = "|cffffa347" }

local ICONS = { "purchase", "enchant", "dungeon", "raid", "pvp", "quest", "reputation", "craft",
    "hunt", "vendor", "unknown", "check", "clock", "cog", "bubble", "close",
    "left", "right", "pin", "helm", "lock", "lens", "arrow", "star", "book" }
local ICON_INDEX = {}
for i, name in ipairs(ICONS) do
    ICON_INDEX[name] = i - 1
end

function Theme.SetIcon(texture, name)
    local index = ICON_INDEX[name] or ICON_INDEX.unknown
    local column, line = index % 8, math.floor(index / 8)
    texture:SetTexture(ART .. "Icons.png")
    texture:SetTexCoord(column / 8, (column + 1) / 8, line / 4, (line + 1) / 4)
end

function Theme.Icon(parent, name, size, color, layer)
    local texture = parent:CreateTexture(nil, layer or "OVERLAY")
    texture:SetSize(size, size)
    Theme.SetIcon(texture, name)
    color = color or Theme.color.text
    texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    return texture
end

function Theme.Paint(texture, color, alpha)
    texture:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
end

-- Un fond uni.
function Theme.Fill(frame, color, level)
    local texture = frame:CreateTexture(nil, "BACKGROUND", nil, level or -8)
    texture:SetAllPoints()
    Theme.Paint(texture, color)
    return texture
end

-- Un liseré d'un point tout autour.
function Theme.Border(frame, color)
    local border = {}
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetPoint(side[1])
        line:SetPoint(side[2])
        if side[3] then
            line:SetHeight(1)
        else
            line:SetWidth(1)
        end
        border[#border + 1] = line
    end
    function border.Paint(new, alpha)
        for _, line in ipairs(border) do
            Theme.Paint(line, new, alpha)
        end
    end
    border.Paint(color or Theme.color.line)
    return border
end

function Theme.Panel(parent, color, borderColor)
    local panel = CreateFrame("Frame", nil, parent)
    panel.fill = Theme.Fill(panel, color or Theme.color.panel)
    panel.border = Theme.Border(panel, borderColor)
    return panel
end

-- Un texte. width : donnée, il passe à la ligne ; sinon, il reste sur une ligne.
function Theme.Text(parent, size, color, width)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local font = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
    text:SetFont(font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
    text:SetShadowColor(0, 0, 0, 0.9)
    text:SetShadowOffset(1, -1)
    color = color or Theme.color.text
    text:SetTextColor(color[1], color[2], color[3])
    text:SetJustifyH("LEFT")
    text:SetWordWrap(width ~= nil)
    if width then
        text:SetWidth(width)
    end
    return text
end

function Theme.Tint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

function Theme.Tooltip(widget, title, body, anchor)
    widget:SetScript("OnEnter", function(self)
        if self.OnHover then
            self:OnHover(true)
        end
        if title then
            GameTooltip:SetOwner(self, anchor or "ANCHOR_TOP")
            GameTooltip:SetText(title)
            if body then
                GameTooltip:AddLine(body, 1, 1, 1, true)
            end
            if self.tipExtra then
                GameTooltip:AddLine(self.tipExtra, 1, 0.82, 0, true)
            end
            GameTooltip:Show()
        end
    end)
    widget:SetScript("OnLeave", function(self)
        if self.OnHover then
            self:OnHover(false)
        end
        GameTooltip:Hide()
    end)
end

-- Un bouton plat. options : icon, primary (l'action principale, en doré), width
-- (sinon la largeur suit le texte), height, title et tip (info-bulle).
function Theme.Button(parent, label, options, onClick)
    options = options or {}
    local button = CreateFrame("Button", options.name, parent)
    local height = options.height or 26
    button:SetSize(options.width or height, height)
    local fill = Theme.Fill(button, Theme.color.raised)
    local border = Theme.Border(button, Theme.color.line)
    local text = Theme.Text(button, options.size or 12)
    local icon = options.icon and Theme.Icon(button, options.icon, options.iconSize or height - 12)
    button.label, button.glyph = text, icon

    local function Colors(hovered)
        local on = button.active ~= false
        local ink = Theme.color.text
        if options.primary and on then
            ink = { 0.10, 0.075, 0.03 }
            Theme.Paint(fill, hovered and { 1, 0.88, 0.56 } or Theme.color.gold)
            border.Paint({ 1, 0.92, 0.68 })
        else
            Theme.Paint(fill, hovered and on and Theme.color.hover or Theme.color.raised, options.bare and not hovered and 0 or 1)
            border.Paint(hovered and on and Theme.color.gold or Theme.color.line, options.bare and 0 or 1)
        end
        text:SetTextColor(ink[1], ink[2], ink[3])
        text:SetShadowOffset(options.primary and on and 0 or 1, options.primary and on and 0 or -1)
        text:SetAlpha(on and 1 or 0.4)
        if icon then
            icon:SetVertexColor(ink[1], ink[2], ink[3], on and 1 or 0.4)
        end
    end
    -- Le texte et l'icône, centrés ensemble.
    function button:SetText(value)
        text:SetText(value or "")
        local width = value and value ~= "" and math.ceil(text:GetStringWidth() or 0) or 0
        local iconWidth = icon and icon:GetWidth() or 0
        local gap = icon and width > 0 and 6 or 0
        if not options.width then
            self:SetWidth(math.max(height, width + iconWidth + gap + (width > 0 and 22 or 8)))
        end
        local total = width + iconWidth + gap
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", self, "CENTER", -total / 2, 0)
        end
        text:ClearAllPoints()
        text:SetPoint("LEFT", self, "CENTER", -total / 2 + iconWidth + gap, 0)
    end
    function button:GetText()
        return text:GetText()
    end
    local setEnabled = button.SetEnabled
    function button:SetEnabled(on)
        self.active = on and true or false
        setEnabled(self, self.active)
        Colors(false)
    end
    button.OnHover = function(_, on)
        Colors(on)
    end
    Theme.Tooltip(button, options.title or options.tip and label, options.tip)
    if onClick then
        button:SetScript("OnClick", onClick)
    end
    button:SetText(label)
    Colors(false)
    return button
end

-- Une case de saisie du jeu, habillée comme le reste.
function Theme.Field(box)
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        local part = box[key]
        if type(part) == "table" and part.Hide then
            part:Hide()
        end
    end
    -- Dessiné sur la case elle-même : un cadre derrière elle pourrait passer
    -- sous le fond du bloc.
    local edge = box:CreateTexture(nil, "BACKGROUND", nil, -8)
    edge:SetPoint("TOPLEFT", -6, 2)
    edge:SetPoint("BOTTOMRIGHT", 6, -2)
    Theme.Paint(edge, Theme.color.line)
    local fill = box:CreateTexture(nil, "BACKGROUND", nil, -7)
    fill:SetPoint("TOPLEFT", -5, 1)
    fill:SetPoint("BOTTOMRIGHT", 5, -1)
    Theme.Paint(fill, { 0.03, 0.028, 0.026 })
    return box
end

-- Une icône d'objet, avec un liseré à la couleur de sa qualité.
function Theme.ItemIcon(parent, size)
    local icon = CreateFrame("Frame", nil, parent)
    icon:SetSize(size, size)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 1, -1)
    icon.texture:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon.border = Theme.Border(icon)
    function icon:SetItem(texture, quality)
        self.texture:SetTexture(texture)
        local color = quality and quality > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        self.border.Paint(color and { color.r, color.g, color.b } or Theme.color.line)
    end
    return icon
end

-- Le carré de couleur avec l'icône du type d'étape.
function Theme.Badge(parent, size)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(size, size)
    badge.fill = Theme.Fill(badge, Theme.color.raised)
    badge.shade = badge:CreateTexture(nil, "BACKGROUND", nil, -7)
    badge.shade:SetAllPoints()
    badge.shade:SetTexture(ART .. "FadeDown.png")
    badge.shade:SetVertexColor(1, 1, 1, 0.22)
    badge.glyph = Theme.Icon(badge, "unknown", math.floor(size * 0.66), { 1, 1, 1 })
    badge.glyph:SetPoint("CENTER")
    function badge:Set(kind)
        Theme.SetIcon(self.glyph, kind.icon)
        Theme.Paint(self.fill, { kind.color[1] * 0.72, kind.color[2] * 0.72, kind.color[3] * 0.72 })
    end
    return badge
end

function Theme.Bar(parent, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(height)
    Theme.Fill(bar, { 0.03, 0.028, 0.026, 1 })
    Theme.Border(bar)
    bar.done = bar:CreateTexture(nil, "ARTWORK")
    bar.done:SetPoint("TOPLEFT", 1, -1)
    bar.done:SetPoint("BOTTOMLEFT", 1, 1)
    function bar:Set(share, width, color)
        Theme.Paint(self.done, color or Theme.color.gold)
        self.done:SetWidth(math.max(1, (width - 2) * math.max(0, math.min(1, share))))
    end
    return bar
end

-- Une zone qui défile : la molette, ou la barre à droite.
function Theme.Scroll(parent, name)
    local scroll = CreateFrame("ScrollFrame", name, parent)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll.child = child
    local thumb = CreateFrame("Frame", nil, parent)
    thumb:SetWidth(4)
    thumb:EnableMouse(true)
    local fill = Theme.Fill(thumb, Theme.color.line)
    scroll.thumb = thumb

    local content = 1
    local function Range()
        return math.max(0, content - (scroll:GetHeight() or 0))
    end
    local function Place()
        local view, range = scroll:GetHeight() or 0, Range()
        thumb:SetShown(range > 0.5 and scroll:IsShown())
        if range > 0.5 then
            local height = math.max(26, view * view / content)
            thumb:SetHeight(height)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 3, -(view - height) * (scroll:GetVerticalScroll() or 0) / range)
        end
    end
    function scroll:Go(offset)
        self:SetVerticalScroll(math.max(0, math.min(Range(), offset)))
        Place()
    end
    function scroll:SetContent(height)
        content = math.max(1, height)
        child:SetHeight(content)
        self:Go(self:GetVerticalScroll() or 0)
    end
    -- Montre la partie qui va de top à bottom.
    function scroll:Reveal(top, bottom)
        local view, now = self:GetHeight() or 0, self:GetVerticalScroll() or 0
        if top < now then
            self:Go(top)
        elseif bottom > now + view then
            self:Go(bottom - view)
        end
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        self:Go((self:GetVerticalScroll() or 0) - delta * 50)
    end)
    thumb:SetScript("OnEnter", function()
        Theme.Paint(fill, Theme.color.gold)
    end)
    thumb:SetScript("OnLeave", function()
        Theme.Paint(fill, Theme.color.line)
    end)
    thumb:SetScript("OnMouseDown", function(self)
        local _, startY = GetCursorPosition()
        local start = scroll:GetVerticalScroll() or 0
        self:SetScript("OnUpdate", function()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
                self:SetScript("OnUpdate", nil)
                return
            end
            local _, y = GetCursorPosition()
            local track = (scroll:GetHeight() or 1) - (thumb:GetHeight() or 0)
            local moved = (startY - y) / (self:GetEffectiveScale() or 1)
            scroll:Go(start + moved * Range() / math.max(1, track))
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    return scroll
end

-- L'habillage d'une petite fenêtre : fond, liseré doré et fermeture.
function Theme.Dress(frame, noClose)
    Theme.Fill(frame, Theme.color.bg)
    Theme.Border(frame, { 0.52, 0.42, 0.24 })
    if not noClose then
        local close = Theme.Button(frame, "", { icon = "close", height = 22, bare = true }, function()
            frame:Hide()
        end)
        close:SetPoint("TOPRIGHT", -6, -6)
        frame.closeButton = close
    end
end
