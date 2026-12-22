local _, ns = ...

-- The look of the window: battered iron, scarred hide and old blood. Colours, textures and the
-- themed widgets the tabs are built from; nothing in here knows about duels. The textures in
-- Art\ are drawn by media/make_art.py. Most are white or grey, to be tinted with a colour below.
local UI = {}
ns.UI = UI

local ART = "Interface\\AddOns\\" .. ns.ADDON .. "\\Art\\"
UI.ART = ART

------------------------------------------------------------------------
-- Colours and text
------------------------------------------------------------------------

local C = {
    -- Text
    bone   = { 0.96, 0.88, 0.72 }, -- headings and whatever is lit up
    text   = { 0.90, 0.86, 0.79 },
    muted  = { 0.66, 0.60, 0.53 },
    faint  = { 0.45, 0.40, 0.36 },
    -- Metal and blood
    iron   = { 0.52, 0.48, 0.45 },
    ember  = { 0.93, 0.58, 0.27 },
    blood  = { 0.68, 0.10, 0.08 },
    fresh  = { 0.88, 0.17, 0.12 },
    -- Meaning
    good   = { 0.60, 0.78, 0.36 },
    bad    = { 0.93, 0.36, 0.28 },
    warn   = { 1.00, 0.62, 0.26 },
    info   = { 0.55, 0.74, 0.84 },
    -- Surfaces, dark to light
    ink    = { 0.03, 0.02, 0.02 },
    panel  = { 0.10, 0.08, 0.075 },
    raised = { 0.19, 0.155, 0.14 },
    white  = { 1, 1, 1 },
}
UI.C = C

local HEX = {}
for name, c in pairs(C) do
    HEX[name] = ("|cff%02x%02x%02x"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end

-- Text in one of the colours above, for use inside longer text.
function UI.Tint(text, name)
    return HEX[name] .. text .. "|r"
end

-- One of our textures inside text. Sized to the text unless given.
function UI.Glyph(art, size)
    return ("|T%s%s:%d|t"):format(ART, art, size or 0)
end

-- The storybook font the game uses for quest titles, in the client's own language. Only for
-- headings we write ourselves: it doesn't cover every letter a player's name can have.
local function DisplayFont(name, size, color)
    local font = CreateFont("DuelLadderFont" .. name)
    local face = QuestTitleFont and QuestTitleFont.GetFont and QuestTitleFont:GetFont()
    font:SetFont(face or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
    font:SetTextColor(color[1], color[2], color[3])
    font:SetShadowColor(0, 0, 0, 0.9)
    font:SetShadowOffset(1, -1)
    return "DuelLadderFont" .. name
end
UI.FONT_TITLE = DisplayFont("Title", 24, C.bone)
UI.FONT_HEADING = DisplayFont("Heading", 16, C.bone)

-- A line of text. font is a font object's name; color one of UI.C.
function UI.Text(parent, font, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

function UI.Heading(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", UI.FONT_HEADING)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

------------------------------------------------------------------------
-- Textures
------------------------------------------------------------------------

-- art is a file in Art\, or nil for a plain block of colour.
function UI.Texture(parent, layer, art, color, alpha, level)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK", nil, level or 0)
    tex.art = art
    if art then tex:SetTexture(ART .. art) end
    if color then UI.SetColor(tex, color, alpha) end
    return tex
end

function UI.SetColor(tex, color, alpha)
    if tex.art then
        tex:SetVertexColor(color[1], color[2], color[3], alpha or 1)
    else
        tex:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    end
end

-- A texture whose corners keep their size while the rest stretches to fit the parent.
local Slices = {}
Slices.__index = Slices

function Slices:SetColor(color, alpha)
    for _, tex in ipairs(self) do tex:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
end

function Slices:SetShown(shown)
    for _, tex in ipairs(self) do tex:SetShown(shown) end
end

-- opts: corner (size on screen), part (how much of the texture a corner takes, 0..0.5), layer,
-- level, outset (how far it sticks out of the parent), hollow (no middle).
function UI.Slices(parent, art, opts)
    local corner, part, out = opts.corner, opts.part or 0.25, opts.outset or 0
    local s = setmetatable({}, Slices)
    local function Piece(l, r, t, b)
        local tex = parent:CreateTexture(nil, opts.layer or "BACKGROUND", nil, opts.level or 0)
        tex:SetTexture(ART .. art)
        tex:SetTexCoord(l, r, t, b)
        s[#s + 1] = tex
        return tex
    end
    local function Corner(point, l, r, t, b, x, y)
        local tex = Piece(l, r, t, b)
        tex:SetSize(corner, corner)
        tex:SetPoint(point, parent, point, x, y)
        return tex
    end

    local a, z = part, 1 - part
    local bl = Corner("BOTTOMLEFT", 0, a, z, 1, -out, -out)
    local br = Corner("BOTTOMRIGHT", z, 1, z, 1, out, -out)
    local bottom = Piece(a, z, z, 1)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT")
    bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left, right = Piece(0, a, a, z), Piece(z, 1, a, z)
    left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    right:SetPoint("BOTTOMLEFT", br, "TOPLEFT")
    local tl = Corner("TOPLEFT", 0, a, 0, a, -out, out)
    local tr = Corner("TOPRIGHT", z, 1, 0, a, out, out)
    local top = Piece(a, z, 0, a)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
    top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    right:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT")
    if not opts.hollow then
        local middle = Piece(a, z, a, z)
        middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
        middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    end
    return s
end

-- Gives a frame a rough slab for a background (frame.fill) and a scored outline (frame.edge).
function UI.Plate(frame, fill, fillAlpha, edge, edgeAlpha, corner)
    corner = corner or 10
    frame.fill = UI.Slices(frame, "plate", { corner = corner, layer = "BACKGROUND", level = 1 })
    frame.fill:SetColor(fill, fillAlpha)
    if edge then
        frame.edge = UI.Slices(frame, "plate_edge", { corner = corner, layer = "BORDER", hollow = true })
        frame.edge:SetColor(edge, edgeAlpha)
    end
    return frame
end

function UI.Panel(parent, fill, fillAlpha, edge, edgeAlpha)
    return UI.Plate(CreateFrame("Frame", nil, parent), fill or C.panel, fillAlpha or 0.72, edge or C.iron, edgeAlpha or 0.7)
end

-- A square icon in an iron frame: .icon and .frame.
function UI.Icon(parent, size, frameType)
    local f = CreateFrame(frameType or "Frame", nil, parent)
    f:SetSize(size, size)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", size * 0.1, -size * 0.1)
    f.icon:SetPoint("BOTTOMRIGHT", -size * 0.1, size * 0.1)
    f.icon:SetTexCoord(0.09, 0.91, 0.09, 0.91) -- without the icon's own border
    f.frame = UI.Texture(f, "OVERLAY", "icon_frame", C.muted)
    f.frame:SetAllPoints()
    return f
end

------------------------------------------------------------------------
-- Movement
------------------------------------------------------------------------

function UI.FadeIn(frame, seconds)
    if not frame.fadeIn then
        frame.fadeIn = frame:CreateAnimationGroup()
        local a = frame.fadeIn:CreateAnimation("Alpha")
        a:SetFromAlpha(0)
        a:SetToAlpha(1)
        a:SetDuration(seconds)
        a:SetSmoothing("OUT")
    end
    frame.fadeIn:Stop()
    frame.fadeIn:Play()
end

-- A slow glow, for the one thing on screen that's waiting for you.
function UI.Pulse(region)
    local group = region:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local a = group:CreateAnimation("Alpha")
    a:SetFromAlpha(0.35)
    a:SetToAlpha(1)
    a:SetDuration(1.1)
    a:SetSmoothing("IN_OUT")
    group:Play()
    return group
end

------------------------------------------------------------------------
-- Tooltips
------------------------------------------------------------------------

local function TipEnter(self)
    if not self.tipTitle then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.tipTitle)
    if self.tipBody then GameTooltip:AddLine(self.tipBody, 1, 1, 1, true) end
    GameTooltip:Show()
end

local function TipLeave() GameTooltip:Hide() end

-- Hover text for a widget. Call it again to change the text; nil title shows nothing.
function UI.SetTooltip(widget, title, body)
    widget.tipTitle, widget.tipBody = title, body
    if not widget.tipHooked then
        widget.tipHooked = true
        if widget:GetObjectType() == "Frame" then -- hears nothing by default; clicks still reach the window, to drag it
            widget:EnableMouse(true)
            if widget.SetMouseClickEnabled then widget:SetMouseClickEnabled(false) end
        end
        widget:HookScript("OnEnter", TipEnter)
        widget:HookScript("OnLeave", TipLeave)
    end
end

------------------------------------------------------------------------
-- Buttons, checkboxes and input
------------------------------------------------------------------------

-- iron: most things. blood: the main thing to do here.
local STYLES = {
    iron  = { fill = { 0.36, 0.33, 0.315 }, edge = { 0.60, 0.56, 0.52 }, text = C.text,
              hotFill = { 0.52, 0.46, 0.42 }, hotEdge = C.bone, hotText = C.white },
    blood = { fill = { 0.60, 0.10, 0.075 }, edge = { 0.86, 0.36, 0.27 }, text = { 1, 0.90, 0.78 },
              hotFill = { 0.84, 0.15, 0.10 }, hotEdge = C.bone, hotText = C.white },
}

local function PaintButton(b)
    local style = STYLES[b.style]
    local hot = b.selected or (b.hover and b:IsEnabled())
    UI.SetColor(b.fill, hot and style.hotFill or style.fill)
    UI.SetColor(b.edge, hot and style.hotEdge or style.edge, 0.9)
    local c = hot and style.hotText or style.text
    b.label:SetTextColor(c[1], c[2], c[3])
    b:SetAlpha(b:IsEnabled() and 1 or 0.4)
end

local function SetStyle(b, style)
    b.style = style or "iron"
    PaintButton(b)
end

-- Keeps a button lit: the picked one of several.
local function SetSelected(b, selected)
    b.selected = selected
    PaintButton(b)
end

function UI.Button(parent, text, width, onClick, style)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 24)
    b.fill = UI.Texture(b, "BACKGROUND", "button", C.iron)
    b.fill:SetAllPoints()
    b.edge = UI.Texture(b, "BORDER", "button_edge", C.iron)
    b.edge:SetAllPoints()
    b.label = UI.Text(b, "GameFontNormalSmall", nil, "CENTER")
    b.label:SetPoint("LEFT", 4, 0)
    b.label:SetPoint("RIGHT", -4, 0)
    b.label:SetWordWrap(false)
    b:SetFontString(b.label)
    b:SetPushedTextOffset(1, -1)
    b:SetText(text)
    b.SetStyle, b.SetSelected = SetStyle, SetSelected
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) self.hover = true; PaintButton(self) end)
    b:SetScript("OnLeave", function(self) self.hover = false; PaintButton(self) end)
    b:SetScript("OnHide", function(self) self.hover = false; PaintButton(self) end)
    b:SetScript("OnEnable", PaintButton)
    b:SetScript("OnDisable", PaintButton)
    b:SetStyle(style)
    return b
end

function UI.CheckBox(parent, label, get, set, tip)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(16, 16)
    UI.Plate(cb, C.ink, 0.9, C.iron, 1, 5)
    cb.mark = UI.Texture(cb, "OVERLAY", "check", C.bone)
    cb.mark:SetPoint("TOPLEFT", 1, -1)
    cb.mark:SetPoint("BOTTOMRIGHT", -1, 1)
    cb.label = UI.Text(cb, "GameFontHighlightSmall", C.muted)
    cb.label:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    cb.label:SetText(label)
    cb:SetHitRectInsets(0, -((cb.label:GetStringWidth() or 0) + 8), -3, -3) -- the text is clickable too
    cb:SetScript("OnEnter", function(self) self.edge:SetColor(C.bone); self.label:SetTextColor(unpack(C.text)) end)
    cb:SetScript("OnLeave", function(self) self.edge:SetColor(C.iron); self.label:SetTextColor(unpack(C.muted)) end)
    cb:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        self.mark:SetShown(on)
        set(on)
    end)
    cb.Update = function(self)
        self:SetChecked(get())
        self.mark:SetShown(get() and true or false)
    end
    if tip then UI.SetTooltip(cb, label, tip) end
    return cb
end

function UI.EditBox(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height or 22)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    box:SetTextInsets(7, 7, 0, 0)
    UI.Plate(box, C.ink, 0.9, C.iron, 1, 6)
    box:SetScript("OnEditFocusGained", function(self) self.edge:SetColor(C.bone); self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self) self.edge:SetColor(C.iron); self:HighlightText(0, 0) end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

local function NumberBox(parent, width, maxLetters)
    local box = UI.EditBox(parent, width)
    box:SetNumeric(true)
    box:SetMaxLetters(maxLetters)
    box:SetJustifyH("RIGHT")
    return box
end

-- "[ 10 ] g [ 50 ] s" input. :GetCopper(), :SetCopper(copper), :SetOnChange(fn).
-- Amounts are whole silver; copper isn't worth betting.
function UI.MoneyBox(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(144, 22)
    f.gold = NumberBox(f, 58, 5)
    f.gold:SetPoint("LEFT", 0, 0)
    local function Coin(box, icon)
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetTexture("Interface\\MoneyFrame\\" .. icon)
        tex:SetSize(13, 13)
        tex:SetPoint("LEFT", box, "RIGHT", 4, 0)
        return tex
    end
    f.silver = NumberBox(f, 36, 2)
    f.silver:SetPoint("LEFT", Coin(f.gold, "UI-GoldIcon"), "RIGHT", 8, 0)
    Coin(f.silver, "UI-SilverIcon")

    function f:GetCopper()
        local gold = tonumber(self.gold:GetText()) or 0
        local silver = math.min(tonumber(self.silver:GetText()) or 0, 99)
        return gold * 10000 + silver * 100
    end
    function f:SetCopper(copper)
        copper = math.floor((copper or 0) / 100) * 100
        local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
        self.gold:SetText(tostring(gold))
        self.silver:SetText(silver > 0 and tostring(silver) or "")
    end
    function f:SetOnChange(fn)
        self.gold:SetScript("OnTextChanged", fn)
        self.silver:SetScript("OnTextChanged", fn)
    end
    function f:ClearFocus()
        self.gold:ClearFocus()
        self.silver:ClearFocus()
    end
    -- Tab jumps from gold to silver and back.
    f.gold:SetScript("OnTabPressed", function() f.silver:SetFocus() end)
    f.silver:SetScript("OnTabPressed", function() f.gold:SetFocus() end)
    return f
end

------------------------------------------------------------------------
-- Things that show a value
------------------------------------------------------------------------

-- A small coloured label, like "Unpaid". :Set(text, color)
function UI.Pill(parent, width)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(width, 16)
    UI.Plate(p, C.white, 0.14, C.white, 0.4, 5)
    p.text = UI.Text(p, "GameFontNormalSmall", nil, "CENTER")
    p.text:SetPoint("CENTER", 0, 0)
    function p:Set(text, color)
        self.text:SetText(text)
        -- Paler than the colour itself: purple and blue are hard to read this small.
        self.text:SetTextColor(color[1] * 0.75 + 0.25, color[2] * 0.75 + 0.25, color[3] * 0.75 + 0.25)
        self.fill:SetColor(color, 0.13)
        self.edge:SetColor(color, 0.45)
    end
    return p
end

-- A card with a small label over a big value. :Set(value, color)
function UI.StatTile(parent, width, height, label)
    local tile = UI.Panel(parent)
    tile:SetSize(width, height)
    tile.label = UI.Text(tile, "GameFontNormalSmall", C.muted, "CENTER")
    tile.label:SetPoint("TOP", 0, -7)
    tile.label:SetText(label)
    tile.value = UI.Text(tile, "GameFontNormal", C.text, "CENTER")
    tile.value:SetPoint("BOTTOM", 0, 8)
    function tile:Set(value, color)
        self.value:SetText(value)
        self.value:SetTextColor(unpack(color or C.text))
    end
    return tile
end

-- A thin progress bar. :Set(fraction, color)
function UI.Bar(parent, width, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, height)
    bar.track = UI.Texture(bar, "BACKGROUND", nil, C.ink, 0.75)
    bar.track:SetAllPoints()
    bar.value = UI.Texture(bar, "ARTWORK", "bar", C.fresh)
    bar.value:SetPoint("TOPLEFT")
    bar.value:SetPoint("BOTTOMLEFT")
    function bar:Set(fraction, color)
        fraction = math.max(0, math.min(1, fraction))
        self.value:SetShown(fraction > 0)
        self.value:SetWidth(math.max(1, width * fraction))
        UI.SetColor(self.value, color or C.fresh)
    end
    return bar
end

-- What an empty list says, under a faint icon. :Set(text), or nil to hide it.
function UI.CreateEmpty(parent, art, y)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(420, 110)
    f:SetPoint("TOP", 0, y)
    local icon = UI.Texture(f, "ARTWORK", art, C.fresh, 0.4)
    icon:SetSize(64, 64)
    icon:SetPoint("TOP")
    f.text = UI.Text(f, "GameFontHighlight", C.muted, "CENTER")
    f.text:SetPoint("TOP", icon, "BOTTOM", 0, -12)
    f.text:SetWidth(420)
    f.text:SetSpacing(3)
    function f:Set(text)
        self:SetShown(text and true or false)
        self.text:SetText(text or "")
    end
    f:Hide()
    return f
end

-- A line, cut in from the left.
function UI.Rule(parent, height)
    local line = UI.Texture(parent, "ARTWORK", "gash", C.fresh, 0.85)
    line:SetHeight(height)
    return line
end

------------------------------------------------------------------------
-- Scrolling table
------------------------------------------------------------------------

local SCROLL_WIDTH = 6

-- Column headers plus a fixed number of rows, with a scrollbar to the right of the last column
-- (shown when there's more than fits). Scroll with the mouse wheel or the bar. Needs
-- SCROLL_WIDTH + the column widths and gaps of room.
-- opts = { top, left, rowHeight, onClick(item, button), onEnter(row, item), onHeaderClick(key) }
UI.TABLE_HEADER = 24
function UI.CreateTable(parent, columns, numRows, opts)
    opts = opts or {}
    local left, top, rowHeight = opts.left or 0, opts.top or 0, opts.rowHeight or 21
    local t = { rows = {}, headers = {}, offset = 0, columns = columns }

    local x = 0
    for _, col in ipairs(columns) do
        col.x = x
        x = x + col.width + 6
    end
    t.width = x

    for i, col in ipairs(columns) do
        local h = CreateFrame("Button", nil, parent)
        h:SetSize(col.width, 18)
        h:SetPoint("TOPLEFT", left + col.x, -top)
        h.text = UI.Text(h, "GameFontNormalSmall", C.muted, col.align)
        h.text:SetAllPoints()
        h.text:SetText(col.label)
        if opts.onHeaderClick and col.sortable ~= false then
            -- The arrow sits past the text, on the side where there's room.
            h.arrow = UI.Texture(h, "ARTWORK", "arrow", C.fresh)
            h.arrow:SetSize(9, 9)
            if col.align == "RIGHT" then
                h.arrow:SetPoint("LEFT", h, "RIGHT", -1, 0)
            else
                h.arrow:SetPoint("LEFT", h, "LEFT", (h.text:GetStringWidth() or 0) + 4, 0)
            end
            h.arrow:Hide()
            h:SetScript("OnClick", function() opts.onHeaderClick(col.sortKey or col.key) end)
            h:SetScript("OnEnter", function(self) self.text:SetTextColor(unpack(C.bone)) end)
            h:SetScript("OnLeave", function(self) self.text:SetTextColor(unpack(self.active and C.bone or C.muted)) end)
        end
        t.headers[i] = h
    end
    local rule = UI.Rule(parent, 6)
    rule:SetPoint("TOPLEFT", left, -(top + 17))
    rule:SetWidth(x)

    -- Marks the column the list is sorted by. key is the column's own key.
    function t:MarkSort(key, desc)
        for i, col in ipairs(columns) do
            local h = self.headers[i]
            h.active = col.key == key
            h.text:SetTextColor(unpack(h.active and C.bone or C.muted))
            if h.arrow then
                h.arrow:SetShown(h.active)
                h.arrow:SetTexCoord(0, 1, desc and 0 or 1, desc and 1 or 0)
            end
        end
    end

    local body = top + UI.TABLE_HEADER
    for i = 1, numRows do
        local row = CreateFrame("Button", nil, parent)
        row:SetSize(x, rowHeight)
        row:SetPoint("TOPLEFT", left, -(body + (i - 1) * rowHeight))
        if i % 2 == 0 then
            row.stripe = UI.Texture(row, "BACKGROUND", nil, C.white, 0.022, -2)
            row.stripe:SetAllPoints()
        end
        -- Hover: a smear of blood. HIGHLIGHT textures show by themselves.
        local hover = UI.Texture(row, "HIGHLIGHT", "smear", C.fresh, 0.3)
        hover:SetBlendMode("ADD") -- it's drawn over the text: light it up, don't cover it
        hover:SetAllPoints()
        row.selectedTex = UI.Texture(row, "BACKGROUND", "smear", C.blood, 0.75, -1)
        row.selectedTex:SetAllPoints()
        row.selectedTex:Hide()
        row.cells = {}
        for _, col in ipairs(columns) do
            local fs = UI.Text(row, col.font, col.color or C.text, col.align)
            fs:SetPoint("LEFT", row, "LEFT", col.x + (col.indent or 0), 0)
            fs:SetWidth(col.width - (col.indent or 0))
            fs:SetWordWrap(false)
            row.cells[col.key] = fs
        end
        if opts.onClick then
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row:SetScript("OnClick", function(self, button)
                if self.item then opts.onClick(self.item, button) end
            end)
        end
        if opts.onEnter then
            row:SetScript("OnEnter", function(self) if self.item then opts.onEnter(self, self.item) end end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        t.rows[i] = row
    end

    local trackHeight = numRows * rowHeight
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetPoint("TOPLEFT", left + x, -body)
    bar:SetSize(SCROLL_WIDTH, trackHeight)
    bar:EnableMouse(true)
    bar:SetOrientation("VERTICAL")
    bar:SetValueStep(1)
    if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
    UI.Texture(bar, "BACKGROUND", nil, C.ink, 0.6):SetAllPoints()
    local thumb = UI.Texture(bar, "OVERLAY", nil, C.iron, 0.8)
    thumb:SetSize(SCROLL_WIDTH, 20)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnEnter", function() UI.SetColor(thumb, C.bone, 0.9) end)
    bar:SetScript("OnLeave", function() UI.SetColor(thumb, C.iron, 0.8) end)
    bar:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if t.syncing or value == t.offset then return end
        t.offset = value
        UI:RefreshNow()
    end)
    bar:Hide()
    t.scrollBar = bar

    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        t.offset = t.offset - delta * 3
        UI:RefreshNow()
    end)

    -- fillRow(row, item, index) sets the cells of one visible row.
    function t:Fill(items, fillRow)
        local maxOffset = math.max(0, #items - numRows)
        self.offset = math.max(0, math.min(self.offset, maxOffset))
        bar:SetShown(maxOffset > 0)
        if maxOffset > 0 then
            thumb:SetHeight(math.max(16, math.floor(trackHeight * numRows / #items)))
            self.syncing = true
            bar:SetMinMaxValues(0, maxOffset)
            bar:SetValue(self.offset)
            self.syncing = false
        end
        for i, row in ipairs(self.rows) do
            local item = items[i + self.offset]
            row.item = item
            if item then
                fillRow(row, item, i + self.offset)
                row:Show()
            else
                row:Hide()
            end
        end
    end

    return t
end

------------------------------------------------------------------------
-- Cards on top of the window
------------------------------------------------------------------------

local modals = {}

-- A card in the middle of the window, with the rest of it dimmed and out of reach until the
-- card is closed. Returns a frame to Show and Hide; put things on its .card.
function UI.Modal(name, width, height, level)
    local scrim = CreateFrame("Frame", name, UI.frame)
    scrim:SetAllPoints(UI.frame)
    scrim:SetFrameStrata("DIALOG")
    scrim:SetFrameLevel(level or 10)
    scrim:EnableMouse(true)
    scrim:EnableMouseWheel(true) -- or the list behind it scrolls
    scrim:SetScript("OnMouseWheel", function() end)
    -- The dimming goes under the iron rim, so its straight edges don't show.
    local dim = CreateFrame("Frame", nil, scrim)
    dim:SetAllPoints(UI.frame)
    dim:SetFrameStrata(UI.frame:GetFrameStrata() or "HIGH")
    dim:SetFrameLevel((UI.trim:GetFrameLevel() or 1) - 1)
    UI.Texture(dim, "BACKGROUND", nil, C.ink, 0.75):SetAllPoints()

    local card = CreateFrame("Frame", nil, scrim)
    card:SetSize(width, height)
    card:SetPoint("CENTER")
    card:EnableMouse(true)
    UI.Slices(card, "shadow", { corner = 36, part = 0.375, outset = 24, level = -8 }):SetColor(C.ink, 0.95)
    UI.Plate(card, { 0.15, 0.12, 0.11 }, 1, C.iron, 1, 14)
    local red = UI.Texture(card, "BORDER", "fade_v", C.blood, 0.3, -1)
    red:SetPoint("TOPLEFT", 6, -6)
    red:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", -6, -80)
    local skull = UI.Texture(card, "OVERLAY", "crest")
    skull:SetSize(58, 58)
    skull:SetPoint("TOPLEFT", -22, 22)
    scrim.card = card

    -- Closing the window closes the card, instead of leaving it for next time.
    scrim:SetScript("OnHide", scrim.Hide)
    scrim:SetScript("OnShow", function() UI.FadeIn(scrim, 0.12) end)
    scrim:Hide()
    modals[#modals + 1] = scrim
    return scrim
end

function UI.CloseModals()
    for _, modal in ipairs(modals) do modal:Hide() end
end

local dialog
local function Answer(accepted)
    local fn, value = dialog.onYes, dialog.box:GetText() or ""
    dialog:Hide()
    if accepted and fn then fn(value) end
end

local function OpenDialog(text, yes, onYes, withBox)
    if not dialog then
        dialog = UI.Modal("DuelLadderDialog", 400, 160, 60)
        UI.dialog = dialog
        dialog.text = UI.Text(dialog.card, "GameFontHighlight", C.text, "CENTER")
        dialog.text:SetPoint("TOP", 0, -26)
        dialog.text:SetWidth(346)
        dialog.text:SetSpacing(3)
        dialog.box = UI.EditBox(dialog.card, 260, 26)
        dialog.box:SetPoint("TOP", dialog.text, "BOTTOM", 0, -16)
        dialog.box:SetScript("OnEnterPressed", function() Answer(true) end)
        dialog.box:SetScript("OnEscapePressed", function() Answer(false) end)
        dialog.yes = UI.Button(dialog.card, "", 120, function() Answer(true) end, "blood")
        dialog.yes:SetPoint("BOTTOMRIGHT", dialog.card, "BOTTOM", -5, 18)
        dialog.no = UI.Button(dialog.card, "", 120, function() Answer(false) end)
        dialog.no:SetPoint("BOTTOMLEFT", dialog.card, "BOTTOM", 5, 18)
    end
    dialog.onYes = onYes
    dialog.text:SetText(text)
    dialog.yes:SetText(yes)
    dialog.no:SetText(withBox and (CANCEL or "Cancel") or (NO or "No"))
    dialog.box:SetText("")
    dialog.box:SetShown(withBox and true or false)
    dialog.card:SetHeight((dialog.text:GetStringHeight() or 30) + (withBox and 42 or 0) + 92)
    dialog:Show()
    if withBox then dialog.box:SetFocus() end
end

-- Asks a yes/no question.
function UI.Confirm(text, onYes)
    OpenDialog(text, YES or "Yes", onYes)
end

-- Asks for a line of text: onYes(text).
function UI.Prompt(text, yes, maxLetters, onYes)
    OpenDialog(text, yes, onYes, true)
    dialog.box:SetMaxLetters(maxLetters)
end
