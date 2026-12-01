-- Forever Ledger UI kit: pooled, flow-layout widgets for tab content.
--
--   local ui = ns.UI.Begin(frame)            -- start laying out a tab's frame
--   ui:Header("Ready to train", "11 spells")
--   ui:Stats({ { label = "Durability", value = "51%", color = "orange" }, ... })
--   ui:Card({ icon = tex, stripe = "red", title = "...", sub = "...", tag = "DO NOW", tagColor = "red",
--             right = "4g 90s", button = { text = "x", tip = "Dismiss", onClick = fn }, dim = false,
--             tooltip = "text" or function(GameTooltip) end })
--   ui:Bar({ label = "Tailoring", value = 119, max = 150, text = "119/150", color = "blue" })
--   ui:Check({ checked = true, label = "...", right = "Lv 24-32", color = "green", onClick = function(checked) end })
--   ui:KV("Hearthstone", "The Crossroads")
--   ui:Text("Paragraph that wraps", "small")
--   ui:Buttons({ { text = "Wave", tip = "...", onClick = fn, onRightClick = fn } }, 4)  -- button grid
--   ui:Place(myOwnWidget, height)           -- put a custom frame (EditBox etc.) into the flow
--   ui:Space(8)
--   ui:Finish()                              -- hide unused widgets and size the frame
--
-- Widgets are created once per frame and reused on every render, so rendering is cheap.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["UI.lua"] = true -- restart check (ForeverLedger.lua)

local UI = {}
ns.UI = UI

UI.COLORS = {
  red = { 0.94, 0.44, 0.40 }, orange = { 0.90, 0.65, 0.23 }, blue = { 0.36, 0.61, 0.96 },
  green = { 0.30, 0.77, 0.42 }, gold = { 0.88, 0.66, 0.25 }, grey = { 0.60, 0.63, 0.68 },
  purple = { 0.71, 0.49, 0.94 }, white = { 0.93, 0.92, 0.90 },
}
local COLORS = UI.COLORS
local function col(name, fallback) return COLORS[name or ""] or COLORS[fallback or "grey"] end

-- Obsidian & Gold Field Journal palette (shared with Ledger, Ask, Translate, Bag, Export)
UI.THEME = {
  bg          = { 0.071, 0.078, 0.102, 0.96 },
  sidebar     = { 0.047, 0.055, 0.075, 0.96 },
  panel       = { 0.106, 0.122, 0.157, 0.92 },
  panelHover  = { 0.145, 0.165, 0.212, 0.96 },
  inset       = { 0.055, 0.063, 0.082, 0.94 },
  border      = { 0.200, 0.224, 0.275, 0.90 },
  borderHover = { 0.878, 0.663, 0.251, 0.55 },
  borderGold  = { 0.680, 0.520, 0.220, 0.85 },
  btn         = { 0.129, 0.145, 0.188, 0.96 },
  btnHover    = { 0.184, 0.204, 0.259, 1.00 },
  btnDown     = { 0.086, 0.098, 0.129, 1.00 },
  btnBorder   = { 0.360, 0.310, 0.210, 0.85 },
  gold        = { 0.878, 0.663, 0.251, 1.00 },
}
local T = UI.THEME

-- Common icons (all present in the Classic-era client)
UI.ICONS = {
  quest = "Interface\\GossipFrame\\ActiveQuestIcon",
  book = "Interface\\Icons\\INV_Misc_Book_09",
  note = "Interface\\Icons\\INV_Misc_Note_01",
  bandage = "Interface\\Icons\\INV_Misc_Bandage_15",
  bag = "Interface\\Icons\\INV_Misc_Bag_08",
  slot = "Interface\\Icons\\INV_Chest_Cloth_17",
  key = "Interface\\Icons\\INV_Misc_Key_03",
  coin = "Interface\\Icons\\INV_Misc_Coin_01",
  repair = "Interface\\Icons\\Trade_BlackSmithing",
  sleep = "Interface\\Icons\\Spell_Nature_Sleep",
  dragon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black",
  map = "Interface\\Icons\\INV_Misc_Map_01",
  shard = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02",
  clock = "Interface\\Icons\\INV_Misc_PocketWatch_01",
  star = "Interface\\Icons\\Achievement_Reputation_01",
  question = "Interface\\Icons\\INV_Misc_QuestionMark",
  tailoring = "Interface\\Icons\\Trade_Tailoring", enchanting = "Interface\\Icons\\Trade_Engraving",
  alchemy = "Interface\\Icons\\Trade_Alchemy", blacksmithing = "Interface\\Icons\\Trade_BlackSmithing",
  engineering = "Interface\\Icons\\Trade_Engineering", herbalism = "Interface\\Icons\\INV_Misc_Flower_02",
  mining = "Interface\\Icons\\Trade_Mining", skinning = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
  leatherworking = "Interface\\Icons\\INV_Misc_ArmorKit_17", cooking = "Interface\\Icons\\INV_Misc_Food_15",
  fishing = "Interface\\Icons\\Trade_Fishing", ["first aid"] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
}
local ICONS = UI.ICONS

function UI.ProfessionIcon(name) return ICONS[(name or ""):lower()] or ICONS.book end

local function width() return ns.CONTENT_WIDTH or 450 end
local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
local TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil
UI.BACKDROP = BACKDROP
UI.TEMPLATE = TEMPLATE

-- Safe gradient helper: modern CreateColor + SetGradient, else SetGradientAlpha, else solid colour.
function UI.SetGradient(tex, orient, r1, g1, b1, a1, r2, g2, b2, a2)
  if not tex then return end
  tex:SetColorTexture(1, 1, 1, 1)
  if tex.SetGradient and CreateColor then
    local ok = pcall(tex.SetGradient, tex, orient, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    if ok then return end
  end
  if tex.SetGradientAlpha then
    local ok = pcall(tex.SetGradientAlpha, tex, orient, r1, g1, b1, a1, r2, g2, b2, a2)
    if ok then return end
  end
  tex:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
end

function UI.PlaySound(key)
  if not (PlaySound and SOUNDKIT and SOUNDKIT[key]) then return end
  pcall(PlaySound, SOUNDKIT[key])
end

-- Obsidian & Gold window chrome (reused by Ledger, Ask, Translate, Bag, Export)
function UI.StyleWindow(f, opts)
  opts = opts or {}
  if f.SetBackdrop then
    f:SetBackdrop(BACKDROP)
    local bg = opts.bg or T.bg
    local bd = opts.border or T.borderGold
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    f:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4])
  end
  if not f.__flChrome then
    f.__flChrome = true
    local topGlow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    topGlow:SetPoint("TOPLEFT", 1, -1)
    topGlow:SetPoint("TOPRIGHT", -1, -1)
    topGlow:SetHeight(opts.headerHeight or 28)
    UI.SetGradient(topGlow, "VERTICAL", 0.08, 0.09, 0.12, 0.0, 0.16, 0.15, 0.12, 0.45)
    f.__flTopGlow = topGlow
    if not opts.noTopLine then
      local line = f:CreateTexture(nil, "ARTWORK")
      line:SetPoint("TOPLEFT", 1, -1)
      line:SetPoint("TOPRIGHT", -1, -1)
      line:SetHeight(1)
      UI.SetGradient(line, "HORIZONTAL", T.gold[1], T.gold[2], T.gold[3], 0.12, T.gold[1], T.gold[2], T.gold[3], 0.55)
    end
  end
  return f
end

-- Sleek flat obsidian button with gold hover border (native Button:SetText preserved)
function UI.MakeButton(parent, w, h, text, opts)
  opts = opts or {}
  local b = CreateFrame("Button", nil, parent, TEMPLATE)
  if w and h then b:SetSize(w, h) elseif h then b:SetHeight(h) end
  if b.SetBackdrop then
    b:SetBackdrop(BACKDROP)
    b:SetBackdropColor(T.btn[1], T.btn[2], T.btn[3], T.btn[4])
    b:SetBackdropBorderColor(T.btnBorder[1], T.btnBorder[2], T.btnBorder[3], T.btnBorder[4])
  end
  local fs = b:CreateFontString(nil, "OVERLAY", opts.font or "GameFontHighlightSmall")
  fs:SetPoint("CENTER", 0, 0)
  fs:SetTextColor(0.92, 0.89, 0.82)
  if b.SetFontString then b:SetFontString(fs) end
  b.__flLabel = fs
  if text then b:SetText(text) end

  local function isDisabled(self)
    return self.IsEnabled and not self:IsEnabled()
  end
  b:SetScript("OnEnter", function(self)
    if not isDisabled(self) then
      if self.SetBackdropColor then self:SetBackdropColor(T.btnHover[1], T.btnHover[2], T.btnHover[3], T.btnHover[4]) end
      if self.SetBackdropBorderColor then self:SetBackdropBorderColor(T.gold[1], T.gold[2], T.gold[3], 0.85) end
      if self.__flLabel then self.__flLabel:SetTextColor(1, 0.95, 0.80) end
    end
    if self.tip then
      GameTooltip:SetOwner(self, opts.tipAnchor or "ANCHOR_TOP")
      GameTooltip:AddLine(self.tip, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    if self.SetBackdropColor then self:SetBackdropColor(T.btn[1], T.btn[2], T.btn[3], T.btn[4]) end
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(T.btnBorder[1], T.btnBorder[2], T.btnBorder[3], T.btnBorder[4]) end
    if self.__flLabel then
      if isDisabled(self) then self.__flLabel:SetTextColor(0.45, 0.47, 0.50)
      else self.__flLabel:SetTextColor(0.92, 0.89, 0.82) end
    end
    if self.tip then GameTooltip:Hide() end
  end)
  b:SetScript("OnMouseDown", function(self)
    if not isDisabled(self) and self.SetBackdropColor then
      self:SetBackdropColor(T.btnDown[1], T.btnDown[2], T.btnDown[3], T.btnDown[4])
    end
  end)
  b:SetScript("OnMouseUp", function(self)
    if not isDisabled(self) and self.SetBackdropColor then
      local c = self:IsMouseOver() and T.btnHover or T.btn
      self:SetBackdropColor(c[1], c[2], c[3], c[4])
    end
  end)
  if b.HookScript then
    pcall(b.HookScript, b, "OnDisable", function(self)
      self:SetAlpha(0.45)
      if self.__flLabel then self.__flLabel:SetTextColor(0.45, 0.47, 0.50) end
    end)
    pcall(b.HookScript, b, "OnEnable", function(self)
      self:SetAlpha(1)
      if self.__flLabel then self.__flLabel:SetTextColor(0.92, 0.89, 0.82) end
    end)
  end
  return b
end

-- Sleek flat close button for custom Obsidian & Gold title bars
function UI.MakeCloseButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent, TEMPLATE)
  b:SetSize(22, 22)
  if b.SetBackdrop then
    b:SetBackdrop(BACKDROP)
    b:SetBackdropColor(0, 0, 0, 0)
    b:SetBackdropBorderColor(0, 0, 0, 0)
  end
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("CENTER", 0, 1)
  fs:SetText("x")
  fs:SetTextColor(0.62, 0.64, 0.68)
  b:SetScript("OnEnter", function(self)
    if self.SetBackdropColor then self:SetBackdropColor(0.75, 0.22, 0.20, 0.35) end
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.94, 0.44, 0.40, 0.6) end
    fs:SetTextColor(1, 0.85, 0.85)
  end)
  b:SetScript("OnLeave", function(self)
    if self.SetBackdropColor then self:SetBackdropColor(0, 0, 0, 0) end
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0, 0, 0, 0) end
    fs:SetTextColor(0.62, 0.64, 0.68)
  end)
  b:SetScript("OnClick", onClick or function() parent:Hide() end)
  return b
end

local function panel(f)
  local p = CreateFrame("Frame", nil, f, TEMPLATE)
  if p.SetBackdrop then
    p:SetBackdrop(BACKDROP)
    p:SetBackdropColor(T.panel[1], T.panel[2], T.panel[3], T.panel[4])
    p:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end
  return p
end

local function hoverAndTooltip(frame, liftBg)
  frame:SetScript("OnEnter", function(self)
    if liftBg and self.SetBackdropColor then
      self:SetBackdropColor(T.panelHover[1], T.panelHover[2], T.panelHover[3], T.panelHover[4])
    end
    if self.SetBackdropBorderColor then
      self:SetBackdropBorderColor(T.borderHover[1], T.borderHover[2], T.borderHover[3], T.borderHover[4])
    end
    local tip = self.tooltip
    if not tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if type(tip) == "function" then tip(GameTooltip) else GameTooltip:AddLine(tip, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function(self)
    if liftBg and self.SetBackdropColor then
      self:SetBackdropColor(T.panel[1], T.panel[2], T.panel[3], T.panel[4])
    end
    if self.SetBackdropBorderColor then
      self:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
    end
    GameTooltip:Hide()
  end)
end

local function tooltipScripts(frame)
  frame:SetScript("OnEnter", function(self)
    local tip = self.tooltip
    if not tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if type(tip) == "function" then tip(GameTooltip) else GameTooltip:AddLine(tip, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------------
-- Builder
------------------------------------------------------------------------------
local Builder = {}
Builder.__index = Builder

function UI.Begin(frame)
  frame.__pool = frame.__pool or {}
  for _, pool in pairs(frame.__pool) do pool.i = 0 end
  if frame.fl_text then frame.fl_text:Hide() end
  return setmetatable({ f = frame, y = -2, kvIdx = 0 }, Builder)
end

local function take(b, kind, create)
  local pool = b.f.__pool[kind]
  if not pool then pool = { i = 0 }; b.f.__pool[kind] = pool end
  pool.i = pool.i + 1
  local w = pool[pool.i]
  if not w then w = create(b.f); pool[pool.i] = w end
  w:ClearAllPoints()
  w:Show()
  return w
end

-- Hide every pooled widget on a frame (used when a tab falls back to plain text)
function UI.HideAll(frame)
  for _, pool in pairs(frame.__pool or {}) do
    for j = 1, #pool do pool[j]:Hide() end
    pool.i = 0
  end
end

function Builder:Finish()
  for _, pool in pairs(self.f.__pool) do
    for j = pool.i + 1, #pool do pool[j]:Hide() end
  end
  self.f:SetHeight(math.max(10, -self.y + 8))
end

function Builder:Space(h) self.y = self.y - (h or 8) end

-- Section header with a warm gold gradient rule underneath
local function newHeader(f)
  local h = CreateFrame("Frame", nil, f)
  h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  h.text:SetPoint("BOTTOMLEFT", 2, 5)
  h.text:SetJustifyH("LEFT")
  h.text:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
  h.right = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  h.right:SetPoint("BOTTOMRIGHT", -2, 6)
  h.right:SetJustifyH("RIGHT")
  h.right:SetTextColor(0.65, 0.68, 0.73)
  h.line = h:CreateTexture(nil, "ARTWORK")
  h.line:SetHeight(1)
  h.line:SetPoint("BOTTOMLEFT", 0, 0)
  h.line:SetPoint("BOTTOMRIGHT", 0, 0)
  UI.SetGradient(h.line, "HORIZONTAL", T.gold[1], T.gold[2], T.gold[3], 0.55, T.gold[1], T.gold[2], T.gold[3], 0.05)
  return h
end

function Builder:Header(text, right)
  self.kvIdx = 0
  if self.y < -2 then self.y = self.y - 10 end
  local h = take(self, "header", newHeader)
  h:SetSize(width(), 24)
  h:SetPoint("TOPLEFT", 0, self.y)
  h.text:SetText(text or "")
  h.right:SetText(right or "")
  self.y = self.y - 30
  return h
end

-- Row of 2-4 stat tiles with coloured top accent bar and hover lift
local function newStat(f)
  local t = panel(f)
  t.accent = t:CreateTexture(nil, "ARTWORK")
  t.accent:SetPoint("TOPLEFT", 1, -1)
  t.accent:SetPoint("TOPRIGHT", -1, -1)
  t.accent:SetHeight(2)
  t.value = t:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  t.value:SetPoint("TOPLEFT", 9, -8)
  t.value:SetJustifyH("LEFT")
  t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  t.label:SetPoint("BOTTOMLEFT", 9, 6)
  t.label:SetJustifyH("LEFT")
  t.label:SetTextColor(0.64, 0.67, 0.72)
  hoverAndTooltip(t, true)
  t:EnableMouse(true)
  return t
end

function Builder:Stats(list)
  local n = math.max(1, #list)
  local gap = 6
  local w = (width() - gap * (n - 1)) / n
  for i, s in ipairs(list) do
    local t = take(self, "stat", newStat)
    t:SetSize(w, 48)
    t:SetPoint("TOPLEFT", (i - 1) * (w + gap), self.y)
    t.value:SetText(s.value ~= nil and tostring(s.value) or "-")
    local c = col(s.color, "white")
    t.value:SetTextColor(c[1], c[2], c[3])
    t.accent:SetColorTexture(c[1], c[2], c[3], 0.80)
    t.label:SetText(s.label or "")
    t.label:SetWidth(w - 14)
    t.tooltip = s.tooltip
  end
  self.y = self.y - 54
end

-- Card: framed icon, coloured stripe, title, wrapped subtitle, pill tag, right text, optional flat button
local function newCard(f)
  local c = panel(f)
  c.stripe = c:CreateTexture(nil, "ARTWORK")
  c.stripe:SetPoint("TOPLEFT", 1, -1)
  c.stripe:SetPoint("BOTTOMLEFT", 1, 1)
  c.stripe:SetWidth(3)

  c.iconFrame = CreateFrame("Frame", nil, c, TEMPLATE)
  c.iconFrame:SetSize(30, 30)
  if c.iconFrame.SetBackdrop then
    c.iconFrame:SetBackdrop(BACKDROP)
    c.iconFrame:SetBackdropColor(0.04, 0.04, 0.06, 1)
    c.iconFrame:SetBackdropBorderColor(0.32, 0.34, 0.40, 0.9)
  end
  c.icon = c.iconFrame:CreateTexture(nil, "ARTWORK")
  c.icon:SetPoint("TOPLEFT", 1, -1)
  c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  c.title = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.title:SetJustifyH("LEFT")
  c.sub = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  c.sub:SetJustifyH("LEFT")
  c.sub:SetSpacing(1)

  c.tagBg = CreateFrame("Frame", nil, c, TEMPLATE)
  c.tagBg:SetHeight(16)
  if c.tagBg.SetBackdrop then c.tagBg:SetBackdrop(BACKDROP) end
  c.tag = c.tagBg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  c.tag:SetPoint("CENTER", 0, 0)
  c.tag:SetJustifyH("CENTER")

  c.right = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  c.right:SetJustifyH("RIGHT")
  c.right:SetTextColor(0.76, 0.78, 0.82)

  c.btn = UI.MakeButton(c, 24, 20, "x", { tipAnchor = "ANCHOR_LEFT" })
  c.btn:SetScript("OnClick", function(self) if self.onClick then self.onClick(self) end end)

  hoverAndTooltip(c, true)
  c:EnableMouse(true)
  return c
end

function Builder:Card(o)
  local c = take(self, "card", newCard)
  local w = width()
  c:SetWidth(w)
  local stripe = o.stripe and COLORS[o.stripe]
  if stripe then c.stripe:SetColorTexture(stripe[1], stripe[2], stripe[3], 0.95); c.stripe:Show() else c.stripe:Hide() end

  local x = 12
  if o.icon then
    c.icon:SetTexture(o.icon)
    c.iconFrame:ClearAllPoints()
    c.iconFrame:SetPoint("TOPLEFT", 10, -7)
    c.icon:SetDesaturated(o.dim and true or false)
    if c.iconFrame.SetBackdropBorderColor then
      if stripe and not o.dim then c.iconFrame:SetBackdropBorderColor(stripe[1], stripe[2], stripe[3], 0.55)
      else c.iconFrame:SetBackdropBorderColor(0.32, 0.34, 0.40, 0.85) end
    end
    c.iconFrame:Show()
    x = 48
  else
    c.iconFrame:Hide()
  end

  local btnW = 0
  if o.button then
    local btxt = o.button.text or "x"
    c.btn:SetText(btxt)
    local bw = #btxt > 2 and math.max(44, #btxt * 7 + 16) or 24
    c.btn:SetSize(bw, 20)
    c.btn.tip, c.btn.onClick = o.button.tip, o.button.onClick
    c.btn:ClearAllPoints()
    c.btn:SetPoint("TOPRIGHT", -7, -7)
    c.btn:Show()
    btnW = bw + 6
  else
    c.btn:Hide()
  end

  local hasTag = o.tag and o.tag ~= ""
  local tagW = 0
  if hasTag then
    c.tag:SetText(o.tag)
    local tc = col(o.tagColor, "grey")
    c.tag:SetTextColor(tc[1], tc[2], tc[3])
    tagW = math.min(130, math.max(36, (c.tag:GetStringWidth() or 32) + 12))
    c.tagBg:SetWidth(tagW)
    if c.tagBg.SetBackdropColor then c.tagBg:SetBackdropColor(tc[1], tc[2], tc[3], 0.14) end
    if c.tagBg.SetBackdropBorderColor then c.tagBg:SetBackdropBorderColor(tc[1], tc[2], tc[3], 0.42) end
    c.tagBg:ClearAllPoints()
    c.tagBg:SetPoint("TOPRIGHT", -(8 + btnW), -7)
    c.tagBg:Show()
  else
    c.tag:SetText("")
    c.tagBg:Hide()
  end

  c.right:ClearAllPoints()
  c.right:SetPoint("TOPRIGHT", -(8 + btnW), hasTag and -26 or -9)
  c.right:SetText(o.right or "")
  local sideW = tagW
  if o.right and o.right ~= "" then sideW = math.max(sideW, c.right:GetStringWidth() or 0) end
  if sideW > 0 then sideW = math.min(sideW, 140) + 12 end

  local textW = math.max(80, w - x - 10 - btnW - sideW)
  c.title:ClearAllPoints()
  c.title:SetPoint("TOPLEFT", x, -8)
  c.title:SetWidth(textW)
  c.title:SetText(o.title or "")
  local ttc = col(o.titleColor, "white")
  if o.dim then c.title:SetTextColor(0.58, 0.60, 0.64) else c.title:SetTextColor(ttc[1], ttc[2], ttc[3]) end
  local h = 8 + (c.title:GetStringHeight() or 12)
  if o.sub and o.sub ~= "" then
    c.sub:ClearAllPoints()
    c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
    c.sub:SetWidth(textW)
    c.sub:SetText(o.sub)
    if o.dim then c.sub:SetTextColor(0.48, 0.50, 0.54) else c.sub:SetTextColor(0.73, 0.75, 0.79) end
    c.sub:Show()
    h = h + 3 + (c.sub:GetStringHeight() or 10)
  else
    c.sub:Hide()
  end
  h = math.max(h + 8, o.icon and 44 or 32)
  c:SetAlpha(o.dim and 0.72 or 1)
  c.tooltip = o.tooltip
  c:SetHeight(h)
  c:SetPoint("TOPLEFT", 0, self.y)
  self.y = self.y - h - 5
  return c
end

-- Labelled progress bar with recessed 1px frame and subtle top sheen
local function newBar(f)
  local b = CreateFrame("Frame", nil, f)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("TOPLEFT", 2, 0)
  b.label:SetJustifyH("LEFT")
  b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.value:SetPoint("TOPRIGHT", -2, 0)
  b.value:SetJustifyH("RIGHT")
  b.value:SetTextColor(0.78, 0.80, 0.84)

  b.track = CreateFrame("Frame", nil, b, TEMPLATE)
  b.track:SetPoint("TOPLEFT", 0, -15)
  b.track:SetPoint("TOPRIGHT", 0, -15)
  b.track:SetHeight(10)
  if b.track.SetBackdrop then
    b.track:SetBackdrop(BACKDROP)
    b.track:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    b.track:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], 0.85)
  end

  b.bar = CreateFrame("StatusBar", nil, b.track)
  b.bar:SetPoint("TOPLEFT", 1, -1)
  b.bar:SetPoint("BOTTOMRIGHT", -1, 1)
  b.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  b.bar:SetMinMaxValues(0, 1)

  b.sheen = b.bar:CreateTexture(nil, "OVERLAY")
  b.sheen:SetPoint("TOPLEFT", 0, 0)
  b.sheen:SetPoint("TOPRIGHT", 0, 0)
  b.sheen:SetHeight(4)
  UI.SetGradient(b.sheen, "VERTICAL", 1, 1, 1, 0.0, 1, 1, 1, 0.18)

  tooltipScripts(b)
  b:EnableMouse(true)
  return b
end

function Builder:Bar(o)
  local b = take(self, "bar", newBar)
  b:SetSize(width(), 28)
  b:SetPoint("TOPLEFT", 0, self.y)
  b.label:SetText(o.label or "")
  b.value:SetText(o.text or ((o.value or 0) .. "/" .. (o.max or 0)))
  local frac = (o.max and o.max > 0) and math.min(1, math.max(0, (o.value or 0) / o.max)) or 0
  b.bar:SetValue(frac)
  local c = col(o.color, "blue")
  b.bar:SetStatusBarColor(c[1], c[2], c[3], 0.92)
  b.tooltip = o.tooltip
  self.y = self.y - 32
  return b
end

-- Checkbox row (optional onDelete adds a compact x button on the right)
local function newCheck(f)
  local r = CreateFrame("Frame", nil, f)
  r.cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
  r.cb:SetSize(22, 22)
  r.cb:SetPoint("LEFT", 4, 0)
  r.cb:SetScript("OnClick", function(self)
    UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    if r.onClick then r.onClick(self:GetChecked() and true or false) end
  end)
  r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.label:SetPoint("LEFT", r.cb, "RIGHT", 4, 0)
  r.label:SetJustifyH("LEFT")
  r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.right:SetPoint("RIGHT", -6, 0)
  r.right:SetJustifyH("RIGHT")
  r.del = UI.MakeButton(r, 20, 18, "x", { tipAnchor = "ANCHOR_LEFT" })
  r.del:SetPoint("RIGHT", -4, 0)
  r.del.tip = "Delete"
  r.del:SetScript("OnClick", function() if r.onDelete then r.onDelete() end end)
  r.del:Hide()
  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(T.gold[1], T.gold[2], T.gold[3], 0.07)
  r:EnableMouse(true)
  return r
end

function Builder:Check(o)
  local r = take(self, "check", newCheck)
  r:SetSize(width(), 24)
  r:SetPoint("TOPLEFT", 0, self.y)
  r.cb:SetChecked(o.checked and true or false)
  r.onClick = o.onClick
  r.onDelete = o.onDelete
  r.label:SetText(o.label or "")
  if o.onDelete then
    r.del:Show()
    r.right:ClearAllPoints()
    r.right:SetPoint("RIGHT", -28, 0)
    r.label:SetWidth(width() - 150)
  else
    r.del:Hide()
    r.right:ClearAllPoints()
    r.right:SetPoint("RIGHT", -6, 0)
    r.label:SetWidth(width() - 130)
  end
  local c = o.checked and COLORS.grey or col(o.color, "white")
  r.label:SetTextColor(c[1], c[2], c[3])
  r.right:SetText(o.right or "")
  local rc = col(o.rightColor, "grey")
  r.right:SetTextColor(rc[1], rc[2], rc[3])
  self.y = self.y - 25
  return r
end

-- Label / value line with subtle alternating row tint
local function newKV(f)
  local r = CreateFrame("Frame", nil, f)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.k = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.k:SetPoint("LEFT", 6, 0)
  r.k:SetJustifyH("LEFT")
  r.k:SetTextColor(0.66, 0.69, 0.74)
  r.v = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.v:SetPoint("RIGHT", -6, 0)
  r.v:SetJustifyH("RIGHT")
  return r
end

function Builder:KV(label, value, color)
  self.kvIdx = (self.kvIdx or 0) + 1
  local r = take(self, "kv", newKV)
  r:SetSize(width(), 20)
  r:SetPoint("TOPLEFT", 0, self.y)
  if self.kvIdx % 2 == 1 then r.bg:SetColorTexture(1, 1, 1, 0.025) else r.bg:SetColorTexture(0, 0, 0, 0) end
  r.k:SetText(label or "")
  r.v:SetText(value ~= nil and tostring(value) or "-")
  local c = col(color, "white")
  r.v:SetTextColor(c[1], c[2], c[3])
  self.y = self.y - 21
  return r
end

-- Wrapped paragraph
local function newText(f)
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  t:SetJustifyH("LEFT")
  t:SetSpacing(2)
  return t
end
local function newSmall(f)
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  t:SetJustifyH("LEFT")
  t:SetSpacing(2)
  t:SetTextColor(0.66, 0.69, 0.74)
  return t
end

function Builder:Text(str, small)
  local t = take(self, small and "small" or "text", small and newSmall or newText)
  t:SetWidth(width() - 8)
  t:SetPoint("TOPLEFT", 4, self.y)
  t:SetText(str or "")
  self.y = self.y - (t:GetStringHeight() or 12) - 6
  return t
end

-- Grid of sleek flat buttons: ui:Buttons({ { text = "Wave", tip = "...", onClick = fn, onRightClick = fn, color = "gold" } }, 4)
local function newGridButton(f)
  local b = UI.MakeButton(f, nil, 24, nil, { tipAnchor = "ANCHOR_TOP" })
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:SetScript("OnClick", function(self, mouse)
    if mouse == "RightButton" then
      if self.onRightClick then self.onRightClick(self) end
    elseif self.onClick then self.onClick(self) end
  end)
  return b
end

function Builder:Buttons(list, cols)
  cols = cols or 4
  local gap, h = 5, 24
  local w = math.floor((width() - (cols - 1) * gap) / cols)
  for i, o in ipairs(list or {}) do
    local b = take(self, "gridbutton", newGridButton)
    local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
    b:SetWidth(w)
    b:SetPoint("TOPLEFT", c * (w + gap), self.y - r * (h + gap))
    local rgb = o.color and col(o.color)
    b:SetText(rgb and string.format("|cff%02x%02x%02x%s|r", math.floor(rgb[1] * 255), math.floor(rgb[2] * 255), math.floor(rgb[3] * 255), o.text) or o.text)
    b.tip, b.onClick, b.onRightClick = o.tip, o.onClick, o.onRightClick
  end
  local rows = math.ceil(#(list or {}) / cols)
  if rows > 0 then self.y = self.y - rows * (h + gap) - 2 end
end

-- Custom widget placement: the caller owns the widget (create it once on the tab frame)
function Builder:Place(widget, h)
  widget:ClearAllPoints()
  widget:SetPoint("TOPLEFT", 0, self.y)
  widget:Show()
  self.y = self.y - (h or 24) - 4
  return widget
end
