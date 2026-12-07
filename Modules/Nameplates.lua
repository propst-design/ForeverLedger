-- Forever Ledger: Combat Nameplates (/plates or /ledger plates).
-- Clean, class-universal Obsidian & Gold combat nameplates designed for instant clarity:
--   * High-contrast health bars with reaction, threat, and PvP class colouring + class crest badge.
--   * Unmistakable target focus (gold border, side markers, gentle non-target dimming).
--   * Slim resource bar (Mana/Energy/Rage/Focus) + health & resource numbers and %.
--   * Interruptible (gold) vs. uninterruptible (steel grey) cast bars.
--   * Compact row of your own debuffs (HARMFUL|PLAYER) using native Cooldown frames.
--   * Secret-value safe for WoW: Forever 1.60.1 (never does Lua math on secret numbers).
--   * Zero combat taint: mouse-disabled overlays, no protected templates, deferred CVar writes.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Nameplates.lua"] = true -- restart check (ForeverLedger.lua)

local safe = ns.safe
local readable = ns.readable or function() return true end
local function safeBool(v) return readable(v) and v and true or false end
local ICON = "Interface\\Icons\\Ability_Warrior_BattleShout"

------------------------------------------------------------------------------
-- Presets & Constants
------------------------------------------------------------------------------
local PRESETS = {
  compact = {
    label = "Compact",
    tip = "Slim bars tuned for dense dungeon pulls.",
    width = 116, height = 11, powerH = 3, castH = 10,
    nameSize = 10, valSize = 9, powerValSize = 8, auraSize = 18, classSize = 14,
  },
  balanced = {
    label = "Balanced",
    tip = "Crisp everyday combat plates with clear numbers and casts.",
    width = 136, height = 14, powerH = 4, castH = 12,
    nameSize = 11, valSize = 10, powerValSize = 9, auraSize = 21, classSize = 17,
  },
  bold = {
    label = "Bold",
    tip = "Larger bars and text for maximum readability at a glance.",
    width = 156, height = 17, powerH = 5, castH = 14,
    nameSize = 12, valSize = 11, powerValSize = 10, auraSize = 24, classSize = 20,
  },
}
local PRESET_ORDER = { "compact", "balanced", "bold" }

local HEALTH_MODES = {
  { id = "both",   label = "Both",      tip = "Show health and percentage (1.4k · 68%)" },
  { id = "curmax", label = "Cur / Max", tip = "Show current and max health (1.4k / 2.0k)" },
  { id = "pct",    label = "Percent",   tip = "Show percentage only (68%)" },
  { id = "cur",    label = "Current",   tip = "Show current health only (1.4k)" },
  { id = "off",    label = "Off",       tip = "Hide health numbers" },
}

local RESOURCE_MODES = {
  { id = "target", label = "Target only", tip = "Show resource bar and numbers on your current target" },
  { id = "all",    label = "All units",   tip = "Show slim resource bar on all casters/energy units (numbers on target)" },
  { id = "off",    label = "Off",         tip = "Hide resource bar" },
}

local RESOURCE_TEXT_MODES = {
  { id = "both",   label = "Both",      tip = "Show resource and percentage (840 · 62%)" },
  { id = "curmax", label = "Cur / Max", tip = "Show current and max resource (840 / 1.4k)" },
  { id = "pct",    label = "Percent",   tip = "Show percentage only (62%)" },
  { id = "cur",    label = "Current",   tip = "Show current resource only (840)" },
  { id = "off",    label = "Off",       tip = "Hide resource numbers" },
}

local NUM_STYLES = {
  { id = "short",   label = "Short (1.4k)",  tip = "Abbreviate with 1 decimal place (1.4k, 1.2m)" },
  { id = "compact", label = "Compact (1k)",  tip = "Abbreviate to whole numbers (1k, 1m)" },
  { id = "exact",   label = "Exact (1,420)", tip = "Full number with thousands commas" },
  { id = "raw",     label = "Raw (1420)",    tip = "Full digits with no commas or suffixes" },
}

local NUM_THRESHOLDS = {
  { id = 1000,   label = "1,000+ (1k)",     tip = "Abbreviate numbers starting at 1,000" },
  { id = 10000,  label = "10,000+ (10k)",   tip = "Keep 4-digit numbers exact (4,093), abbreviate 10k+" },
  { id = 100000, label = "100,000+ (100k)", tip = "Keep up to 99,999 exact, abbreviate bosses/raids (145k, 1.2m)" },
}

local DEBUFF_MODES = {
  { id = "mine", label = "Mine", tip = "Show your own debuffs on enemies (HARMFUL|PLAYER)" },
  { id = "all",  label = "All",  tip = "Show all debuffs on enemies (HARMFUL)" },
  { id = "off",  label = "Off",  tip = "Hide debuffs on nameplates" },
}

local MAX_AURAS = 6
local NON_TARGET_ALPHA = 0.68

local BAR_TEX = "Interface\\Buttons\\WHITE8X8"
local CLASS_ATLAS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local CLASS_FALLBACK_ICONS = {
  WARRIOR = "Interface\\Icons\\INV_Sword_27",
  PALADIN = "Interface\\Icons\\Spell_Holy_HolyBolt",
  HUNTER  = "Interface\\Icons\\INV_Weapon_Bow_07",
  ROGUE   = "Interface\\Icons\\INV_ThrowingKnife_04",
  PRIEST  = "Interface\\Icons\\INV_Staff_30",
  SHAMAN  = "Interface\\Icons\\Spell_Nature_BloodLust",
  MAGE    = "Interface\\Icons\\INV_Staff_13",
  WARLOCK = "Interface\\Icons\\Spell_Nature_FaerieFire",
  DRUID   = "Interface\\Icons\\Ability_Druid_Maul",
}
local POWER_FALLBACK = {
  [0] = { r = 0.22, g = 0.52, b = 0.96 }, -- Mana
  [1] = { r = 0.90, g = 0.24, b = 0.24 }, -- Rage
  [2] = { r = 0.95, g = 0.56, b = 0.18 }, -- Focus
  [3] = { r = 0.95, g = 0.84, b = 0.24 }, -- Energy
}

-- Colours (Obsidian & Gold palette)
local COL_BG          = { 0.055, 0.063, 0.082, 0.90 }
local COL_BORDER      = { 0.08, 0.09, 0.12, 0.96 }
local COL_BORDER_GOLD = { 0.94, 0.72, 0.22, 1.00 }
local COL_BORDER_HOV  = { 0.88, 0.88, 0.92, 0.92 }
local COL_BORDER_PVP  = { 0.76, 0.18, 0.22, 0.95 }
local COL_BORDER_THRT = { 0.96, 0.42, 0.16, 0.95 }

local COL_HOSTILE     = { 0.84, 0.24, 0.24 }
local COL_NEUTRAL     = { 0.88, 0.72, 0.22 }
local COL_FRIENDLY    = { 0.26, 0.72, 0.40 }
local COL_TAPPED      = { 0.50, 0.52, 0.56 }
local COL_DEAD        = { 0.36, 0.38, 0.42 }

local COL_THREAT_HIGH = { 0.95, 0.25, 0.22 } -- status 3: mob is on you
local COL_THREAT_WARN = { 0.95, 0.58, 0.15 } -- status 1-2: pulling / losing aggro
local COL_THREAT_SAFE = { 0.68, 0.26, 0.34 } -- status 0: someone else holds aggro

local COL_CAST_INT    = { 0.94, 0.68, 0.18 } -- interruptible
local COL_CAST_LOCK   = { 0.46, 0.50, 0.56 } -- uninterruptible
local COL_CAST_UNK    = { 0.72, 0.58, 0.28 } -- secret interruptibility fallback

local function say(msg) if ns.say then ns.say(msg) end end

local function getCVar(name)
  if C_CVar and C_CVar.GetCVar then return safe(C_CVar.GetCVar, name) end
  if GetCVar then return safe(GetCVar, name) end
end

local function setCVar(name, val)
  local s = tostring(val)
  if C_CVar and C_CVar.SetCVar then return safe(C_CVar.SetCVar, name, s) end
  if SetCVar then return safe(SetCVar, name, s) end
end

local function inCombatLockdown()
  return (InCombatLockdown and safe(InCombatLockdown)) or false
end

local function inCombat()
  return (UnitAffectingCombat and safe(UnitAffectingCombat, "player")) or inCombatLockdown()
end

------------------------------------------------------------------------------
-- SavedVariables store
------------------------------------------------------------------------------
local DEFAULTS = {
  preset = "balanced",
  healthText = "both",
  resourceMode = "target",
  resourceTextMode = "both",
  numStyle = "short",
  numThreshold = 1000,
  numUpper = false,
  targetDim = true,
  threatColor = true,
  castBar = true,
  debuffMode = "mine",
  showBuffs = true,
  auraTimerText = false,
  pvpClassColor = true,
  pvpClassIcon = true,
  combatOnly = false,
}

local function db()
  ForeverLedgerDB = ForeverLedgerDB or {}
  local c = ForeverLedgerDB.nameplates
  if not c then
    c = { on = (ns.EDITION ~= "public"), saved = {} }
    for k, v in pairs(DEFAULTS) do c[k] = v end
    ForeverLedgerDB.nameplates = c
  else
    c.saved = c.saved or {}
    for k, v in pairs(DEFAULTS) do
      if c[k] == nil then c[k] = v end
    end
    if not PRESETS[c.preset] then c.preset = "balanced" end
  end
  return c
end

local function presetSpec(c)
  return PRESETS[c.preset] or PRESETS.balanced
end

------------------------------------------------------------------------------
-- Formatting helpers (secret-value safe)
------------------------------------------------------------------------------
local function commaNum(n)
  local s = tostring(math.floor(n + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return out:gsub("^,", "")
end

local function formatPlainNum(n, c)
  if type(n) ~= "number" then return "" end
  local style = c.numStyle or "short"
  if style == "raw" then return tostring(math.floor(n + 0.5)) end
  if style == "exact" then return commaNum(n) end

  local thresh = tonumber(c.numThreshold) or 1000
  local k = c.numUpper and "K" or "k"
  local m = c.numUpper and "M" or "m"
  local b = c.numUpper and "B" or "b"
  local fmt = (style == "compact") and "%.0f%s" or "%.1f%s"

  if n >= 1000000000 then return string.format(fmt, n / 1000000000, b) end
  if n >= 1000000 then return string.format(fmt, n / 1000000, m) end
  if n >= thresh then return string.format(fmt, n / 1000, k) end
  return commaNum(n)
end

-- Cached CreateAbbreviateConfig objects for secret values (zero per-event allocation)
local abbrevConfigCache = {}
local abbrevCallStyle = nil -- "direct" | "table" | "plain"

local function getAbbrevConfig(c)
  if not CreateAbbreviateConfig then return nil end
  local style = c.numStyle or "short"
  local thresh = tonumber(c.numThreshold) or 1000
  local upper = c.numUpper and true or false
  local key = style .. ":" .. tostring(thresh) .. ":" .. (upper and "U" or "L")
  local cached = abbrevConfigCache[key]
  if cached ~= nil then return cached or nil end

  local k = upper and "K" or "k"
  local m = upper and "M" or "m"
  local b = upper and "B" or "b"
  local isCompact = (style == "compact")
  local fracDiv = isCompact and 1 or 10
  local kDiv = isCompact and 1000 or 100
  local mDiv = isCompact and 1000000 or 100000
  local bDiv = isCompact and 1000000000 or 100000000

  local bp = {
    { breakpoint = 1000000000, abbreviation = b, significandDivisor = bDiv, fractionDivisor = fracDiv, abbreviationIsGlobal = false },
    { breakpoint = 1000000,    abbreviation = m, significandDivisor = mDiv, fractionDivisor = fracDiv, abbreviationIsGlobal = false },
    { breakpoint = thresh,     abbreviation = k, significandDivisor = kDiv, fractionDivisor = fracDiv, abbreviationIsGlobal = false },
  }
  local ok, cfg = pcall(CreateAbbreviateConfig, bp)
  if ok and cfg then
    abbrevConfigCache[key] = cfg
    return cfg
  end
  abbrevConfigCache[key] = false
  return nil
end

local function formatSecretNum(val, c)
  if val == nil then return nil end
  local style = c.numStyle or "short"
  if style == "raw" then return val end
  if style == "exact" then
    if BreakUpLargeNumbers then
      local ok, s = pcall(BreakUpLargeNumbers, val)
      if ok and s ~= nil then return s end
    end
    return val
  end
  -- "short" or "compact"
  if AbbreviateNumbers then
    local cfg = getAbbrevConfig(c)
    if cfg then
      if abbrevCallStyle == "direct" or abbrevCallStyle == nil then
        local ok, s = pcall(AbbreviateNumbers, val, cfg)
        if ok and s ~= nil then abbrevCallStyle = "direct"; return s end
      end
      if abbrevCallStyle == "table" or abbrevCallStyle == nil then
        local ok, s = pcall(AbbreviateNumbers, val, { config = cfg })
        if ok and s ~= nil then abbrevCallStyle = "table"; return s end
      end
    end
    local ok, s = pcall(AbbreviateNumbers, val)
    if ok and s ~= nil then abbrevCallStyle = "plain"; return s end
  end
  return val
end

local function getHealthPct(unit)
  if not UnitHealthPercent then return nil end
  if CurveConstants and CurveConstants.ScaleTo100 then
    return safe(UnitHealthPercent, unit, true, CurveConstants.ScaleTo100)
  end
  return safe(UnitHealthPercent, unit)
end

local function getPowerPct(unit, powerType)
  if not UnitPowerPercent then return nil end
  if CurveConstants and CurveConstants.ScaleTo100 then
    return safe(UnitPowerPercent, unit, powerType, false, CurveConstants.ScaleTo100)
  end
  return safe(UnitPowerPercent, unit, powerType)
end

local function setUnitValueText(fs, mode, cur, maxVal, pct, c)
  if not fs then return false end
  if mode == "off" then fs:SetText(""); return false end
  if readable(cur, maxVal) and type(cur) == "number" and type(maxVal) == "number" and maxVal > 0 then
    local p = math.floor((cur / maxVal) * 100 + 0.5)
    if mode == "both" then
      fs:SetText(formatPlainNum(cur, c) .. " · " .. p .. "%")
    elseif mode == "curmax" then
      fs:SetText(formatPlainNum(cur, c) .. " / " .. formatPlainNum(maxVal, c))
    elseif mode == "pct" then
      fs:SetText(p .. "%")
    else
      fs:SetText(formatPlainNum(cur, c))
    end
    return true
  end
  -- Secret-value path (Forever 1.60.1): never do Lua math or read back GetText().
  local curDisp = formatSecretNum(cur, c)
  local maxDisp = (mode == "curmax") and formatSecretNum(maxVal, c) or nil
  if mode == "both" then
    if curDisp ~= nil and pct ~= nil and fs.SetFormattedText then
      if pcall(fs.SetFormattedText, fs, "%s · %.0f%%", curDisp, pct) then return true end
    end
    if pct ~= nil and fs.SetFormattedText then
      if pcall(fs.SetFormattedText, fs, "%.0f%%", pct) then return true end
    end
    if curDisp ~= nil then
      if fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return true end
      if pcall(fs.SetText, fs, curDisp) then return true end
    end
  elseif mode == "curmax" then
    if curDisp ~= nil and maxDisp ~= nil and fs.SetFormattedText then
      if pcall(fs.SetFormattedText, fs, "%s / %s", curDisp, maxDisp) then return true end
    end
    if curDisp ~= nil then
      if fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return true end
      if pcall(fs.SetText, fs, curDisp) then return true end
    end
  elseif mode == "pct" then
    if pct ~= nil and fs.SetFormattedText then
      if pcall(fs.SetFormattedText, fs, "%.0f%%", pct) then return true end
    end
    if pct ~= nil and pcall(fs.SetText, fs, pct) then return true end
  elseif mode == "cur" then
    if curDisp ~= nil then
      if fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return true end
      if pcall(fs.SetText, fs, curDisp) then return true end
    end
  end
  fs:SetText("")
  return false
end

local function classColor(classFile)
  if classFile == nil then return nil end
  if C_ClassColor and C_ClassColor.GetClassColor then
    local col = safe(C_ClassColor.GetClassColor, classFile)
    if col and col.r ~= nil then return col.r, col.g, col.b end
  end
  if not readable(classFile) then return nil end
  local t = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if t and t.r then return t.r, t.g, t.b end
  return nil
end

local function powerColor(powerType)
  if not readable(powerType) or type(powerType) ~= "number" then
    local f = POWER_FALLBACK[0]
    return f.r, f.g, f.b
  end
  local t = PowerBarColor and PowerBarColor[powerType]
  if t and t.r then return t.r, t.g, t.b end
  local f = POWER_FALLBACK[powerType] or POWER_FALLBACK[0]
  return f.r, f.g, f.b
end

local function levelColor(lvl)
  if type(lvl) ~= "number" or lvl <= 0 then return 0.94, 0.34, 0.34 end
  if GetQuestDifficultyColor then
    local c = safe(GetQuestDifficultyColor, lvl)
    if c and c.r then return c.r, c.g, c.b end
  end
  return 0.90, 0.84, 0.55
end

local function classificationSuffix(unit)
  local cls = safe(UnitClassification, unit)
  if not readable(cls) then return "", false end
  if cls == "worldboss" then return "??", true end
  if cls == "rareelite" then return "R+", false end
  if cls == "elite" then return "+", false end
  if cls == "rare" then return "R", false end
  return "", false
end

local function shouldSkipPlate(unit)
  if not unit then return true end
  -- Friendly nameplates inside instances are engine-protected; leave stock untouched.
  local inInst = safeBool(safe(IsInInstance))
  if inInst and safeBool(safe(UnitIsFriend, "player", unit)) then return true end
  return false
end

------------------------------------------------------------------------------
-- Overlay Frame Construction (pooled per nameplate)
------------------------------------------------------------------------------
local activePlates = {} -- unit -> plate
local pendingCVarSync = false

local function setBorderColor(frame, r, g, b, a)
  if not frame or not frame.borders then return end
  for i = 1, 4 do
    frame.borders[i]:SetColorTexture(r, g, b, a or 1)
  end
end

local function addBorder(frame, thickness)
  local t = thickness or 1
  local top = frame:CreateTexture(nil, "OVERLAY")
  top:SetPoint("TOPLEFT", -t, t); top:SetPoint("TOPRIGHT", t, t); top:SetHeight(t)
  local bot = frame:CreateTexture(nil, "OVERLAY")
  bot:SetPoint("BOTTOMLEFT", -t, -t); bot:SetPoint("BOTTOMRIGHT", t, -t); bot:SetHeight(t)
  local left = frame:CreateTexture(nil, "OVERLAY")
  left:SetPoint("TOPLEFT", -t, 0); left:SetPoint("BOTTOMLEFT", -t, 0); left:SetWidth(t)
  local right = frame:CreateTexture(nil, "OVERLAY")
  right:SetPoint("TOPRIGHT", t, 0); right:SetPoint("BOTTOMRIGHT", t, 0); right:SetWidth(t)
  frame.borders = { top, bot, left, right }
  setBorderColor(frame, COL_BORDER[1], COL_BORDER[2], COL_BORDER[3], COL_BORDER[4])
end

local function applyFont(fs, size)
  if not fs or not fs.SetFont then return end
  local font = GameFontHighlightSmall and safe(GameFontHighlightSmall.GetFont, GameFontHighlightSmall)
  font = font or "Fonts\\FRIZQT__.TTF"
  safe(fs.SetFont, fs, font, size, "OUTLINE")
end

local plateOverlays = setmetatable({}, { __mode = "k" })   -- [plate] = overlay (never mutate Blizzard plate tables)
local ufAlphaHooked = setmetatable({}, { __mode = "k" })   -- [uf] = true
local cbCastHooked = setmetatable({}, { __mode = "k" })    -- [cb] = true
local cbClampingAlpha = setmetatable({}, { __mode = "k" }) -- [cb] = true

local function getBlizzCastBars(uf)
  if type(uf) ~= "table" then return nil end
  local a, b = uf.castBar, uf.CastBar
  if type(a) == "table" and type(b) == "table" and a ~= b then return { a, b } end
  if type(a) == "table" then return { a } end
  if type(b) == "table" then return { b } end
  return nil
end

local function clampBlizzCastBar(cb, plate, force)
  if cbClampingAlpha[cb] then return end
  local ov = plate and plateOverlays[plate]
  if not force and not (ov and ov:IsShown()) then return end
  cbClampingAlpha[cb] = true
  if cb.SetIgnoreParentAlpha then safe(cb.SetIgnoreParentAlpha, cb, false) end
  if cb.SetAlpha then safe(cb.SetAlpha, cb, 0) end
  cbClampingAlpha[cb] = nil
end

local function hideBlizzUnitFrame(plate)
  local uf = plate and plate.UnitFrame
  if not uf then return end
  if uf.SetAlpha then safe(uf.SetAlpha, uf, 0) end
  if not ufAlphaHooked[uf] and hooksecurefunc then
    ufAlphaHooked[uf] = true
    safe(hooksecurefunc, uf, "Show", function(self)
      local p = self:GetParent()
      local ov = p and plateOverlays[p]
      if ov and ov:IsShown() then
        safe(self.SetAlpha, self, 0)
      end
    end)
  end
  local cbs = getBlizzCastBars(uf)
  if cbs then
    for i = 1, #cbs do
      local cb = cbs[i]
      clampBlizzCastBar(cb, plate, true)
      if not cbCastHooked[cb] and hooksecurefunc then
        cbCastHooked[cb] = true
        if cb.Show then
          safe(hooksecurefunc, cb, "Show", function(self)
            local p = self:GetParent() and self:GetParent():GetParent()
            clampBlizzCastBar(self, p)
          end)
        end
        if cb.SetAlpha then
          safe(hooksecurefunc, cb, "SetAlpha", function(self, a)
            if cbClampingAlpha[self] then return end
            if readable(a) and type(a) == "number" and a > 0 then
              local p = self:GetParent() and self:GetParent():GetParent()
              clampBlizzCastBar(self, p)
            end
          end)
        end
      end
    end
  end
end

local function getNativeAurasFrame(plate)
  local uf = plate and plate.UnitFrame
  local af = uf and uf.AurasFrame
  if type(af) == "table" then return af end
  return nil
end

local function restoreBlizzUnitFrame(plate)
  local uf = plate and plate.UnitFrame
  if uf and uf.SetAlpha then safe(uf.SetAlpha, uf, 1) end
  local cbs = getBlizzCastBars(uf)
  if cbs then
    for i = 1, #cbs do
      local cb = cbs[i]
      cbClampingAlpha[cb] = true
      if cb.SetAlpha then safe(cb.SetAlpha, cb, 1) end
      cbClampingAlpha[cb] = nil
    end
  end
  local af = getNativeAurasFrame(plate)
  if af then
    if af.SetIgnoreParentAlpha then safe(af.SetIgnoreParentAlpha, af, false) end
    if af.SetAlpha then safe(af.SetAlpha, af, 1) end
  end
end

local function createAuraIcon(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:EnableMouse(false)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.06, 0.08, 0.95)
  local tex = f:CreateTexture(nil, "ARTWORK")
  tex:SetPoint("TOPLEFT", 1, -1); tex:SetPoint("BOTTOMRIGHT", -1, 1)
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.icon = tex
  addBorder(f, 1)
  local cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
  if cd then
    cd:SetAllPoints(tex)
    if cd.SetDrawEdge then safe(cd.SetDrawEdge, cd, false) end
    if cd.SetReverse then safe(cd.SetReverse, cd, true) end
    if cd.SetSwipeColor then safe(cd.SetSwipeColor, cd, 0, 0, 0, 0.42) end
    if cd.SetHideCountdownNumbers then safe(cd.SetHideCountdownNumbers, cd, true) end
    cd:EnableMouse(false)
  end
  f.cd = cd
  local count = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  count:SetPoint("BOTTOMRIGHT", 1, -1)
  count:SetJustifyH("RIGHT")
  applyFont(count, 9)
  f.count = count
  f:Hide()
  return f
end

local function styleCooldownText(cd, showText, fontSize)
  if not cd then return end
  if cd.SetHideCountdownNumbers then safe(cd.SetHideCountdownNumbers, cd, not showText) end
  if showText and cd.GetRegions then
    local regions = { safe(cd.GetRegions, cd) }
    for i = 1, #regions do
      local r = regions[i]
      if r and r.GetObjectType and safe(r.GetObjectType, r) == "FontString" then
        applyFont(r, fontSize)
      end
    end
  end
end

local function applyOverlaySize(ov, c)
  local sp = presetSpec(c)
  ov:SetSize(sp.width, sp.height)
  ov.hpBar:SetSize(sp.width, sp.height)
  ov.powerBar:SetSize(sp.width, sp.powerH)
  ov.castBar:SetSize(sp.width, sp.castH)
  ov.castIconFrame:SetSize(sp.castH + 2, sp.castH + 2)
  ov.classFrame:SetSize(sp.classSize, sp.classSize)
  applyFont(ov.nameText, sp.nameSize)
  applyFont(ov.hpText, sp.valSize)
  applyFont(ov.powerText, sp.powerValSize)
  applyFont(ov.castText, math.max(9, sp.valSize - 1))
  applyFont(ov.castTime, math.max(9, sp.valSize - 1))
  applyFont(ov.leftArrow, sp.nameSize + 1)
  applyFont(ov.rightArrow, sp.nameSize + 1)
  local cdFont = math.max(8, sp.valSize - 1)
  for i = 1, MAX_AURAS do
    local a = ov.auras[i]
    a:SetSize(sp.auraSize, sp.auraSize)
    styleCooldownText(a.cd, c.auraTimerText, cdFont)
    a:ClearAllPoints()
    if i == 1 then
      a:SetPoint("BOTTOMLEFT", ov.hpBar, "TOPLEFT", 0, sp.nameSize + 7)
    else
      a:SetPoint("LEFT", ov.auras[i - 1], "RIGHT", 2, 0)
    end
  end
end

local function getOrCreateOverlay(plate, c)
  if plateOverlays[plate] then return plateOverlays[plate] end

  local ov = CreateFrame("Frame", nil, plate)
  ov:SetPoint("CENTER", plate, "CENTER", 0, 0)
  ov:EnableMouse(false)

  -- Health bar
  local hp = CreateFrame("StatusBar", nil, ov)
  hp:SetPoint("CENTER", ov, "CENTER", 0, 0)
  hp:SetStatusBarTexture(BAR_TEX)
  hp:EnableMouse(false)
  local hpBg = hp:CreateTexture(nil, "BACKGROUND")
  hpBg:SetAllPoints()
  hpBg:SetColorTexture(COL_BG[1], COL_BG[2], COL_BG[3], COL_BG[4])
  local hpSheen = hp:CreateTexture(nil, "ARTWORK")
  hpSheen:SetPoint("TOPLEFT", 0, 0); hpSheen:SetPoint("TOPRIGHT", 0, 0)
  hpSheen:SetHeight(5)
  hpSheen:SetColorTexture(1, 1, 1, 0.12)
  addBorder(hp, 1)
  ov.hpBar = hp

  -- Target hover sheen
  local hov = hp:CreateTexture(nil, "OVERLAY")
  hov:SetAllPoints()
  hov:SetColorTexture(1, 1, 1, 0.14)
  hov:Hide()
  ov.hoverTex = hov

  -- Health numbers / %
  local hpText = hp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hpText:SetPoint("CENTER", hp, "CENTER", 0, 0)
  hpText:SetJustifyH("CENTER")
  hpText:SetTextColor(0.97, 0.96, 0.94)
  ov.hpText = hpText

  -- Name + level line above health bar
  local nameText = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameText:SetPoint("BOTTOMLEFT", hp, "TOPLEFT", 0, 3)
  nameText:SetPoint("BOTTOMRIGHT", hp, "TOPRIGHT", 0, 3)
  nameText:SetJustifyH("CENTER")
  nameText:SetWordWrap(false)
  ov.nameText = nameText

  -- Target side markers (gold chevrons)
  local lArr = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  lArr:SetPoint("RIGHT", hp, "LEFT", -3, 0)
  lArr:SetText(">")
  lArr:SetTextColor(COL_BORDER_GOLD[1], COL_BORDER_GOLD[2], COL_BORDER_GOLD[3])
  lArr:Hide()
  ov.leftArrow = lArr

  local rArr = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  rArr:SetPoint("LEFT", hp, "RIGHT", 3, 0)
  rArr:SetText("<")
  rArr:SetTextColor(COL_BORDER_GOLD[1], COL_BORDER_GOLD[2], COL_BORDER_GOLD[3])
  rArr:Hide()
  ov.rightArrow = rArr

  -- PvP Class crest badge (left of health bar; shifts left arrow further left when shown)
  local cf = CreateFrame("Frame", nil, ov)
  cf:SetPoint("RIGHT", hp, "LEFT", -4, 0)
  cf:EnableMouse(false)
  local cbg = cf:CreateTexture(nil, "BACKGROUND")
  cbg:SetAllPoints()
  cbg:SetColorTexture(0.05, 0.06, 0.08, 0.95)
  local ctex = cf:CreateTexture(nil, "ARTWORK")
  ctex:SetPoint("TOPLEFT", 1, -1); ctex:SetPoint("BOTTOMRIGHT", -1, 1)
  addBorder(cf, 1)
  cf.tex = ctex
  cf:Hide()
  ov.classFrame = cf

  -- Slim resource bar directly below health bar
  local pw = CreateFrame("StatusBar", nil, ov)
  pw:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -1)
  pw:SetStatusBarTexture(BAR_TEX)
  pw:EnableMouse(false)
  local pwBg = pw:CreateTexture(nil, "BACKGROUND")
  pwBg:SetAllPoints()
  pwBg:SetColorTexture(COL_BG[1], COL_BG[2], COL_BG[3], COL_BG[4])
  addBorder(pw, 1)
  pw:Hide()
  ov.powerBar = pw

  -- Resource numbers / % (shown cleanly under right side of power bar on target)
  local pwText = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pwText:SetPoint("TOPRIGHT", pw, "BOTTOMRIGHT", 0, -2)
  pwText:SetJustifyH("RIGHT")
  pwText:SetTextColor(0.84, 0.88, 0.96)
  pwText:Hide()
  ov.powerText = pwText

  -- Cast bar (anchored below powerBar when visible, else below hpBar)
  local cb = CreateFrame("StatusBar", nil, ov)
  cb:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -3)
  cb:SetStatusBarTexture(BAR_TEX)
  cb:EnableMouse(false)
  local cbBg = cb:CreateTexture(nil, "BACKGROUND")
  cbBg:SetAllPoints()
  cbBg:SetColorTexture(COL_BG[1], COL_BG[2], COL_BG[3], 0.94)
  addBorder(cb, 1)
  local cText = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cText:SetPoint("LEFT", cb, "LEFT", 3, 0)
  cText:SetPoint("RIGHT", cb, "RIGHT", -28, 0)
  cText:SetJustifyH("LEFT")
  cText:SetWordWrap(false)
  cText:SetTextColor(0.98, 0.97, 0.95)
  local cTime = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cTime:SetPoint("RIGHT", cb, "RIGHT", -3, 0)
  cTime:SetJustifyH("RIGHT")
  cTime:SetTextColor(0.95, 0.92, 0.85)
  cb:Hide()
  ov.castBar = cb
  ov.castText = cText
  ov.castTime = cTime

  -- Cast spell icon
  local ci = CreateFrame("Frame", nil, cb)
  ci:SetPoint("RIGHT", cb, "LEFT", -2, 0)
  ci:EnableMouse(false)
  local ciTex = ci:CreateTexture(nil, "ARTWORK")
  ciTex:SetAllPoints()
  ciTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  addBorder(ci, 1)
  ci.tex = ciTex
  ov.castIconFrame = ci

  -- Cast bar OnUpdate (runs only while castBar is shown)
  cb:SetScript("OnUpdate", function(self)
    if not self.casting and not self.channeling then self:Hide(); return end
    if self.durObj then
      if self.durObj.GetRemainingDuration and ov.castTime.SetFormattedText then
        local rem = safe(self.durObj.GetRemainingDuration, self.durObj)
        if rem ~= nil then
          pcall(ov.castTime.SetFormattedText, ov.castTime, "%.1fs", rem)
        end
      end
      return
    end
    local now = (GetTime and safe(GetTime)) or 0
    if self.endSec and self.startSec and self.endSec > self.startSec then
      local val = self.channeling and (self.endSec - now) or (now - self.startSec)
      local dur = self.endSec - self.startSec
      if val < 0 then val = 0 elseif val > dur then val = dur end
      self:SetValue(val)
      local rem = self.endSec - now
      if rem < 0 then rem = 0 end
      ov.castTime:SetText(string.format("%.1fs", rem))
      if now >= self.endSec + 0.1 then
        self.casting = false; self.channeling = false; self:Hide()
      end
    end
  end)

  -- Aura icons row (debuffs + buffs)
  ov.auras = {}
  for i = 1, MAX_AURAS do
    ov.auras[i] = createAuraIcon(ov)
  end

  applyOverlaySize(ov, c)
  plateOverlays[plate] = ov
  return ov
end

------------------------------------------------------------------------------
-- Update Functions (per-plate, fast & secret-safe)
------------------------------------------------------------------------------
local function updateCastAnchor(ov)
  ov.castBar:ClearAllPoints()
  if ov.powerBar:IsShown() then
    local yOff = ov.powerText:IsShown() and -12 or -3
    ov.castBar:SetPoint("TOPLEFT", ov.powerBar, "BOTTOMLEFT", 0, yOff)
  else
    ov.castBar:SetPoint("TOPLEFT", ov.hpBar, "BOTTOMLEFT", 0, -3)
  end
end

local function updateHealth(ov, unit, c)
  local maxHp = safe(UnitHealthMax, unit)
  local hp = safe(UnitHealth, unit)
  if maxHp ~= nil and hp ~= nil then
    pcall(ov.hpBar.SetMinMaxValues, ov.hpBar, 0, maxHp)
    pcall(ov.hpBar.SetValue, ov.hpBar, hp)
  end
  setUnitValueText(ov.hpText, c.healthText, hp, maxHp, getHealthPct(unit), c)
end

local function updateResource(ov, unit, c, isTarget)
  local mode = c.resourceMode
  if mode == "off" or (mode == "target" and not isTarget) then
    ov.powerBar:Hide()
    ov.powerText:Hide()
    updateCastAnchor(ov)
    return
  end

  local pType = safe(UnitPowerType, unit)
  local maxP = safe(UnitPowerMax, unit, pType)
  local curP = safe(UnitPower, unit, pType)
  if maxP == nil or (readable(maxP) and (type(maxP) ~= "number" or maxP <= 0)) then
    ov.powerBar:Hide()
    ov.powerText:Hide()
    updateCastAnchor(ov)
    return
  end

  local r, g, b = powerColor(pType or 0)
  ov.powerBar:SetStatusBarColor(r, g, b)
  pcall(ov.powerBar.SetMinMaxValues, ov.powerBar, 0, maxP)
  pcall(ov.powerBar.SetValue, ov.powerBar, curP or 0)
  ov.powerBar:Show()

  local textMode = c.resourceTextMode or "both"
  if textMode ~= "off" and isTarget then
    local shown = setUnitValueText(ov.powerText, textMode, curP, maxP, getPowerPct(unit, pType), c)
    if shown then ov.powerText:Show() else ov.powerText:Hide() end
  else
    ov.powerText:Hide()
  end
  updateCastAnchor(ov)
end

local function updateColorsAndBadges(ov, unit, c, isTarget, isMouseover)
  local isDead = safeBool(safe(UnitIsDeadOrGhost, unit))
  local isPlayer = safeBool(safe(UnitIsPlayer, unit))
  local isFriend = safeBool(safe(UnitIsFriend, "player", unit))
  local isEnemyPlayer = isPlayer and not isFriend
  local isTapped = (not isPlayer) and safeBool(safe(UnitIsTapDenied, unit))

  local classFile = nil
  if isPlayer and not isDead and (c.pvpClassColor or c.pvpClassIcon) then
    _, classFile = safe(UnitClass, unit)
  end

  local r, g, b = COL_HOSTILE[1], COL_HOSTILE[2], COL_HOSTILE[3]
  local border = COL_BORDER
  local threatState = nil

  if isDead then
    r, g, b = COL_DEAD[1], COL_DEAD[2], COL_DEAD[3]
  elseif isTapped then
    r, g, b = COL_TAPPED[1], COL_TAPPED[2], COL_TAPPED[3]
  elseif isFriend then
    r, g, b = COL_FRIENDLY[1], COL_FRIENDLY[2], COL_FRIENDLY[3]
  elseif isEnemyPlayer and c.pvpClassColor then
    local cr, cg, cb = classColor(classFile)
    if cr ~= nil then r, g, b = cr, cg, cb end
    border = COL_BORDER_PVP
  else
    local reaction = safe(UnitReaction, "player", unit)
    if readable(reaction) and reaction == 4 then
      r, g, b = COL_NEUTRAL[1], COL_NEUTRAL[2], COL_NEUTRAL[3]
    else
      r, g, b = COL_HOSTILE[1], COL_HOSTILE[2], COL_HOSTILE[3]
    end
    if c.threatColor and not isPlayer and not isFriend then
      threatState = safe(UnitThreatSituation, "player", unit)
      if readable(threatState) and type(threatState) == "number" then
        if threatState >= 3 then
          r, g, b = COL_THREAT_HIGH[1], COL_THREAT_HIGH[2], COL_THREAT_HIGH[3]
          border = COL_BORDER_THRT
        elseif threatState >= 1 then
          r, g, b = COL_THREAT_WARN[1], COL_THREAT_WARN[2], COL_THREAT_WARN[3]
          border = COL_BORDER_THRT
        elseif threatState == 0 and safeBool(safe(UnitAffectingCombat, unit)) then
          r, g, b = COL_THREAT_SAFE[1], COL_THREAT_SAFE[2], COL_THREAT_SAFE[3]
        end
      end
    end
  end

  pcall(ov.hpBar.SetStatusBarColor, ov.hpBar, r, g, b)

  -- Class crest icon (shown on players when classFile is readable; hidden cleanly when secret in 12.0 PvP)
  local showClassIcon = isPlayer and c.pvpClassIcon and not isDead
  if showClassIcon then
    local cf = (classFile ~= nil and readable(classFile)) and classFile or nil
    local coords = cf and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cf]
    if coords then
      ov.classFrame.tex:SetTexture(CLASS_ATLAS)
      ov.classFrame.tex:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
      ov.classFrame:Show()
    elseif cf and CLASS_FALLBACK_ICONS[cf] then
      ov.classFrame.tex:SetTexture(CLASS_FALLBACK_ICONS[cf])
      ov.classFrame.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      ov.classFrame:Show()
    else
      ov.classFrame:Hide()
      showClassIcon = false
    end
  else
    ov.classFrame:Hide()
  end

  -- Position left target chevron cleanly outside class icon if shown
  ov.leftArrow:ClearAllPoints()
  if showClassIcon then
    ov.leftArrow:SetPoint("RIGHT", ov.classFrame, "LEFT", -3, 0)
  else
    ov.leftArrow:SetPoint("RIGHT", ov.hpBar, "LEFT", -3, 0)
  end

  -- Border & target cues
  if isTarget then
    border = COL_BORDER_GOLD
    ov.leftArrow:Show()
    ov.rightArrow:Show()
  else
    ov.leftArrow:Hide()
    ov.rightArrow:Hide()
    if isMouseover then border = COL_BORDER_HOV end
  end

  setBorderColor(ov.hpBar, border[1], border[2], border[3], border[4])
  setBorderColor(ov.classFrame, isTarget and COL_BORDER_GOLD[1] or border[1],
    isTarget and COL_BORDER_GOLD[2] or border[2],
    isTarget and COL_BORDER_GOLD[3] or border[3], border[4])
  if isMouseover and not isTarget then ov.hoverTex:Show() else ov.hoverTex:Hide() end
end

local function updateName(ov, unit)
  local name = safe(UnitName, unit)
  local lvl = safe(UnitLevel, unit)
  local suffix, isBoss = classificationSuffix(unit)
  local isFriend = safeBool(safe(UnitIsFriend, "player", unit))
  local isDead = safeBool(safe(UnitIsDeadOrGhost, unit))

  local nr, ng, nb = 0.96, 0.95, 0.92
  if isDead then nr, ng, nb = 0.55, 0.57, 0.60
  elseif isFriend then nr, ng, nb = 0.52, 0.92, 0.62 end
  ov.nameText:SetTextColor(nr, ng, nb)

  if not readable(name) then
    if name ~= nil then pcall(ov.nameText.SetText, ov.nameText, name) else ov.nameText:SetText("") end
    return
  end

  local lvlStr = ""
  if readable(lvl) and type(lvl) == "number" then
    local lr, lg, lb = levelColor(isBoss and -1 or lvl)
    local hex = string.format("|cff%02x%02x%02x", math.floor(lr * 255), math.floor(lg * 255), math.floor(lb * 255))
    if isBoss or lvl <= 0 then
      lvlStr = hex .. "??|r "
    else
      lvlStr = hex .. lvl .. suffix .. "|r "
    end
  end

  ov.nameText:SetText(lvlStr .. (name or ""))
end

local function updateCast(ov, unit, c)
  local cb = ov.castBar
  if not c.castBar or safeBool(safe(UnitIsDeadOrGhost, unit)) then
    cb.casting = false; cb.channeling = false; cb.durObj = nil; cb:Hide()
    return
  end

  local name, _, tex, startMS, endMS, _, _, notInt = safe(UnitCastingInfo, unit)
  local isChannel = false
  if name == nil then
    name, _, tex, startMS, endMS, _, notInt = safe(UnitChannelInfo, unit)
    isChannel = name ~= nil
  end

  if name == nil then
    cb.casting = false; cb.channeling = false; cb.durObj = nil; cb:Hide()
    return
  end

  -- Colour by interruptibility (guarded for secret boolean)
  local col = COL_CAST_UNK
  if readable(notInt) then
    col = notInt and COL_CAST_LOCK or COL_CAST_INT
  end
  cb:SetStatusBarColor(col[1], col[2], col[3])
  setBorderColor(cb, col[1] * 0.7, col[2] * 0.7, col[3] * 0.7, 0.95)
  setBorderColor(ov.castIconFrame, col[1] * 0.7, col[2] * 0.7, col[3] * 0.7, 0.95)

  if tex ~= nil then pcall(ov.castIconFrame.tex.SetTexture, ov.castIconFrame.tex, tex) end
  if readable(name) then
    ov.castText:SetText(name)
  else
    pcall(ov.castText.SetText, ov.castText, name)
  end

  if readable(startMS, endMS) and type(startMS) == "number" and type(endMS) == "number" and endMS > startMS then
    cb.durObj = nil
    cb.startSec = startMS / 1000
    cb.endSec = endMS / 1000
    cb:SetMinMaxValues(0, cb.endSec - cb.startSec)
    local now = (GetTime and safe(GetTime)) or cb.startSec
    local val = isChannel and (cb.endSec - now) or (now - cb.startSec)
    cb:SetValue(math.max(0, val))
  else
    cb.startSec = nil; cb.endSec = nil
    cb.durObj = nil
    local durFn = isChannel and UnitChannelDuration or UnitCastingDuration
    local durObj = durFn and safe(durFn, unit) or nil
    local timerOk = false
    if durObj and cb.SetTimerDuration then
      local interp = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
      local dirEnum = Enum and Enum.StatusBarTimerDirection
      local dir = dirEnum and (isChannel and dirEnum.RemainingTime or dirEnum.ElapsedTime)
      if interp ~= nil and dir ~= nil then
        timerOk = pcall(cb.SetTimerDuration, cb, durObj, interp, dir)
      elseif dir ~= nil then
        timerOk = pcall(cb.SetTimerDuration, cb, durObj, 0, dir)
      else
        timerOk = pcall(cb.SetTimerDuration, cb, durObj)
      end
    end
    if timerOk then
      cb.durObj = durObj
      if durObj.GetRemainingDuration and ov.castTime.SetFormattedText then
        local rem = safe(durObj.GetRemainingDuration, durObj)
        if rem ~= nil then
          pcall(ov.castTime.SetFormattedText, ov.castTime, "%.1fs", rem)
        else
          ov.castTime:SetText("")
        end
      else
        ov.castTime:SetText("")
      end
    else
      cb:SetMinMaxValues(0, 1); cb:SetValue(1)
      ov.castTime:SetText("")
    end
  end

  cb.casting = not isChannel
  cb.channeling = isChannel
  updateCastAnchor(ov)
  cb:Show()
end

local COL_AURA_DEBUFF = { 0.86, 0.24, 0.24, 0.95 }
local COL_AURA_BUFF   = { 0.32, 0.78, 0.88, 0.95 }

local function collectAuras(unit, filter, limit, out, isBuff)
  -- Use GetAuraDataByIndex directly (GetUnitAuras returns {} on Forever 1.60.1)
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 24 do
      if #out >= limit then break end
      local d = safe(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
      if type(d) ~= "table" then break end
      out[#out + 1] = {
        icon = d.icon, count = d.applications, duration = d.duration,
        expTime = d.expirationTime, instanceID = d.auraInstanceID, isBuff = isBuff,
      }
    end
    return
  end
  if UnitAura then
    for i = 1, 24 do
      if #out >= limit then break end
      local name, icon, count, _, duration, expTime = safe(UnitAura, unit, i, filter)
      if name == nil then break end
      out[#out + 1] = {
        icon = icon, count = count, duration = duration, expTime = expTime, isBuff = isBuff,
      }
    end
  end
end

local function applyAuraSlot(slot, unit, a)
  if a.icon ~= nil then pcall(slot.icon.SetTexture, slot.icon, a.icon) end
  local col = a.isBuff and COL_AURA_BUFF or COL_AURA_DEBUFF
  setBorderColor(slot, col[1], col[2], col[3], col[4])

  -- Cooldown swipe: prefer 12.0 opaque DurationObject for secret values, else readable timestamps
  local cdDone = false
  if slot.cd and a.instanceID ~= nil and C_UnitAuras and C_UnitAuras.GetAuraDuration and slot.cd.SetCooldownFromDurationObject then
    local durObj = safe(C_UnitAuras.GetAuraDuration, unit, a.instanceID)
    if durObj then
      cdDone = pcall(slot.cd.SetCooldownFromDurationObject, slot.cd, durObj)
    end
  end
  if not cdDone and slot.cd then
    if readable(a.duration, a.expTime) and type(a.duration) == "number" and type(a.expTime) == "number" and a.duration > 0 then
      safe(slot.cd.SetCooldown, slot.cd, a.expTime - a.duration, a.duration)
    elseif slot.cd.Clear then
      safe(slot.cd.Clear, slot.cd)
    end
  end

  -- Stack count: prefer 12.0 secret-safe display count, else readable applications > 1
  local countDone = false
  if a.instanceID ~= nil and C_UnitAuras and C_UnitAuras.GetAuraApplicationDisplayCount then
    local txt = safe(C_UnitAuras.GetAuraApplicationDisplayCount, unit, a.instanceID, 2, 99)
    if txt ~= nil then
      countDone = pcall(slot.count.SetText, slot.count, txt)
    end
  end
  if not countDone then
    if readable(a.count) and type(a.count) == "number" and a.count > 1 then
      slot.count:SetText(tostring(a.count))
    else
      slot.count:SetText("")
    end
  end
  slot:Show()
end

local function hideCustomAuras(ov)
  for i = 1, MAX_AURAS do ov.auras[i]:Hide() end
end

local function updateAuras(ov, unit, c, plate)
  local af = getNativeAurasFrame(plate)
  if safeBool(safe(UnitIsDeadOrGhost, unit)) then
    hideCustomAuras(ov)
    if af and af.SetIgnoreParentAlpha then safe(af.SetIgnoreParentAlpha, af, false) end
    return
  end

  local debuffMode = c.debuffMode or "mine"
  local wantAuras = (debuffMode ~= "off") or (c.showBuffs and true or false)

  -- On Forever 1.60.1 (12.0), C_UnitAuras throws when combat auras are secret; keep
  -- Blizzard's untainted UnitFrame.AurasFrame visible through UnitFrame's alpha=0.
  if af and af.SetIgnoreParentAlpha then
    hideCustomAuras(ov)
    safe(af.SetIgnoreParentAlpha, af, wantAuras)
    return
  end

  local isFriend = safeBool(safe(UnitIsFriend, "player", unit))
  local list = {}
  if not isFriend and debuffMode ~= "off" then
    local filter = (debuffMode == "all") and "HARMFUL" or "HARMFUL|PLAYER"
    collectAuras(unit, filter, MAX_AURAS, list, false)
  end
  if c.showBuffs and #list < MAX_AURAS then
    collectAuras(unit, "HELPFUL", MAX_AURAS, list, true)
  end

  for i = 1, #list do
    applyAuraSlot(ov.auras[i], unit, list[i])
  end
  for i = #list + 1, MAX_AURAS do
    ov.auras[i]:Hide()
  end
end

local function updateAlpha(ov, unit, c, isTarget, plate)
  local alpha = 1
  if c.targetDim then
    local hasTarget = safeBool(safe(UnitExists, "target"))
    if hasTarget and not isTarget then
      alpha = NON_TARGET_ALPHA
    end
  end
  ov:SetAlpha(alpha)
  local af = getNativeAurasFrame(plate)
  if af and af.SetAlpha then safe(af.SetAlpha, af, alpha) end
end

local function updatePlate(unit)
  local plate = activePlates[unit]
  if not plate then return end
  local c = db()

  if not c.on or shouldSkipPlate(unit) then
    if plateOverlays[plate] then plateOverlays[plate]:Hide() end
    restoreBlizzUnitFrame(plate)
    return
  end

  local ov = getOrCreateOverlay(plate, c)
  ov.unit = unit
  hideBlizzUnitFrame(plate)
  ov:Show()

  local isTarget = safeBool(safe(UnitIsUnit, unit, "target"))
  local isMouseover = safeBool(safe(UnitIsUnit, unit, "mouseover"))

  updateName(ov, unit)
  updateHealth(ov, unit, c)
  updateColorsAndBadges(ov, unit, c, isTarget, isMouseover)
  updateResource(ov, unit, c, isTarget)
  updateCast(ov, unit, c)
  updateAuras(ov, unit, c, plate)
  updateAlpha(ov, unit, c, isTarget, plate)
end

local function refreshAllPlates(resize)
  local c = db()
  for unit, plate in pairs(activePlates) do
    local ov = plateOverlays[plate]
    if resize and ov then applyOverlaySize(ov, c) end
    updatePlate(unit)
  end
end

------------------------------------------------------------------------------
-- Combat-only enemy plates CVar helper (safe, deferred out of lockdown)
------------------------------------------------------------------------------
local function syncCombatOnlyCVar()
  local c = db()
  if not c.on or not c.combatOnly then return end
  if c.saved.nameplateShowEnemies == nil then
    local cur = getCVar("nameplateShowEnemies")
    if cur ~= nil then c.saved.nameplateShowEnemies = cur end
  end
  local want = inCombat() and "1" or "0"
  if inCombatLockdown() then
    -- Some clients allow nameplateShowEnemies in combat, some don't; try safely and also flag retry.
    local ok = pcall(setCVar, "nameplateShowEnemies", want)
    if not ok then pendingCVarSync = true end
  else
    setCVar("nameplateShowEnemies", want)
    pendingCVarSync = false
  end
end

local function restoreCombatOnlyCVar()
  local c = db()
  if c.saved and c.saved.nameplateShowEnemies ~= nil then
    if inCombatLockdown() then
      pendingCVarSync = true
    else
      setCVar("nameplateShowEnemies", c.saved.nameplateShowEnemies)
      c.saved.nameplateShowEnemies = nil
      pendingCVarSync = false
    end
  end
end

------------------------------------------------------------------------------
-- Public module API (ns.nameplates)
------------------------------------------------------------------------------
local np = {}
ns.nameplates = np

function np.store() return db() end
function np.isOn() return db().on and true or false end
function np.getOverlay(plate) return plate and plateOverlays[plate] or nil end
function np.activeCount()
  local n = 0
  for _ in pairs(activePlates) do n = n + 1 end
  return n
end

function np.setOn(on)
  local c = db()
  c.on = on and true or false
  if c.on then
    if c.combatOnly then syncCombatOnlyCVar() end
    refreshAllPlates(true)
  else
    restoreCombatOnlyCVar()
    refreshAllPlates(false)
  end
end

function np.setPreset(id)
  if not PRESETS[id] then return false end
  local c = db()
  c.preset = id
  c.on = true
  refreshAllPlates(true)
  return true
end

function np.setOption(key, val)
  local c = db()
  c[key] = val
  if key == "combatOnly" then
    if val and c.on then syncCombatOnlyCVar() else restoreCombatOnlyCVar() end
  end
  refreshAllPlates(key == "auraTimerText")
end

function np.resetToDefaults()
  local c = db()
  restoreCombatOnlyCVar()
  c.on = false
  for k, v in pairs(DEFAULTS) do c[k] = v end
  refreshAllPlates(true)
end

------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------
local evFrame = CreateFrame("Frame")
local EVENTS = {
  "PLAYER_LOGIN",
  "NAME_PLATE_UNIT_ADDED",
  "NAME_PLATE_UNIT_REMOVED",
  "UNIT_HEALTH",
  "UNIT_MAXHEALTH",
  "UNIT_POWER_UPDATE",
  "UNIT_MAXPOWER",
  "UNIT_DISPLAYPOWER",
  "PLAYER_TARGET_CHANGED",
  "UPDATE_MOUSEOVER_UNIT",
  "UNIT_THREAT_SITUATION_UPDATE",
  "UNIT_THREAT_LIST_UPDATE",
  "UNIT_FACTION",
  "UNIT_NAME_UPDATE",
  "UNIT_LEVEL",
  "UNIT_AURA",
  "UNIT_SPELLCAST_START",
  "UNIT_SPELLCAST_STOP",
  "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED",
  "UNIT_SPELLCAST_DELAYED",
  "UNIT_SPELLCAST_CHANNEL_START",
  "UNIT_SPELLCAST_CHANNEL_STOP",
  "UNIT_SPELLCAST_CHANNEL_UPDATE",
  "UNIT_SPELLCAST_INTERRUPTIBLE",
  "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
  "ZONE_CHANGED_NEW_AREA",
}
for _, e in ipairs(EVENTS) do safe(evFrame.RegisterEvent, evFrame, e) end

evFrame:SetScript("OnEvent", function(_, event, unit)
  local c = db()

  if event == "PLAYER_LOGIN" then
    if C_NamePlate and C_NamePlate.GetNamePlates then
      local plates = safe(C_NamePlate.GetNamePlates) or {}
      for _, plate in ipairs(plates) do
        local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if u then activePlates[u] = plate; updatePlate(u) end
      end
    end
    if c.on and c.combatOnly then syncCombatOnlyCVar() end
    return
  end

  if event == "NAME_PLATE_UNIT_ADDED" then
    local plate = C_NamePlate and safe(C_NamePlate.GetNamePlateForUnit, unit)
    if plate then
      activePlates[unit] = plate
      -- Hard-reset recycled frame state before populating new unit
      local ov = plateOverlays[plate]
      if ov then
        ov.castBar.casting = false
        ov.castBar.channeling = false
        ov.castBar.durObj = nil
        ov.castBar:Hide()
      end
      updatePlate(unit)
    end
    return
  end

  if event == "NAME_PLATE_UNIT_REMOVED" then
    local plate = activePlates[unit]
    activePlates[unit] = nil
    if plate then
      local ov = plateOverlays[plate]
      if ov then
        ov.unit = nil
        ov.castBar.casting = false
        ov.castBar.channeling = false
        ov.castBar.durObj = nil
        ov.castBar:Hide()
        ov:Hide()
      end
      restoreBlizzUnitFrame(plate)
    end
    return
  end

  if event == "PLAYER_REGEN_DISABLED" then
    if c.on and c.combatOnly then syncCombatOnlyCVar() end
    refreshAllPlates(false)
    return
  end

  if event == "PLAYER_REGEN_ENABLED" then
    if pendingCVarSync then
      if c.on and c.combatOnly then syncCombatOnlyCVar() else restoreCombatOnlyCVar() end
    elseif c.on and c.combatOnly then
      syncCombatOnlyCVar()
    end
    refreshAllPlates(false)
    return
  end

  if event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" or event == "ZONE_CHANGED_NEW_AREA" then
    refreshAllPlates(false)
    return
  end

  -- Unit-scoped updates (only touch active nameplate units)
  if not unit or not readable(unit) or not activePlates[unit] then return end
  if not c.on then return end
  local plate = activePlates[unit]
  local ov = plate and plateOverlays[plate]
  if not ov or not ov:IsShown() then return end

  if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
    updateHealth(ov, unit, c)
    local isTarget = safeBool(safe(UnitIsUnit, unit, "target"))
    local isMouseover = safeBool(safe(UnitIsUnit, unit, "mouseover"))
    updateColorsAndBadges(ov, unit, c, isTarget, isMouseover)
  elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
    updateResource(ov, unit, c, safeBool(safe(UnitIsUnit, unit, "target")))
  elseif event == "UNIT_AURA" then
    updateAuras(ov, unit, c, plate)
  elseif event == "UNIT_NAME_UPDATE" or event == "UNIT_LEVEL" then
    updateName(ov, unit)
  elseif event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_FACTION" then
    local isTarget = safeBool(safe(UnitIsUnit, unit, "target"))
    local isMouseover = safeBool(safe(UnitIsUnit, unit, "mouseover"))
    updateColorsAndBadges(ov, unit, c, isTarget, isMouseover)
  elseif event:sub(1, 14) == "UNIT_SPELLCAST" then
    updateCast(ov, unit, c)
  end
end)

------------------------------------------------------------------------------
-- Slash command (/plates and /ledger plates)
------------------------------------------------------------------------------
function ns.nameplatesCommand(arg)
  arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if arg == "" then
    if ns.openLedgerTab then ns.openLedgerTab("nameplates") end
    return
  end
  if arg == "on" then
    np.setOn(true); say("Combat nameplates enabled (" .. presetSpec(db()).label .. ").")
  elseif arg == "off" then
    np.setOn(false); say("Combat nameplates off — stock WoW plates restored.")
  elseif arg == "toggle" then
    np.setOn(not np.isOn()); say("Combat nameplates " .. (np.isOn() and "enabled." or "off."))
  elseif arg == "reset" then
    np.resetToDefaults(); say("Combat nameplates reset and stock WoW plates restored.")
  elseif PRESETS[arg] then
    np.setPreset(arg); say("Nameplate preset set to " .. PRESETS[arg].label .. ".")
  else
    say("Usage: /plates [on | off | compact | balanced | bold | reset]")
  end
  if ns.refreshLedger then ns.refreshLedger() end
end

SLASH_FOREVERLEDGERPLATES1 = "/plates"
SLASH_FOREVERLEDGERPLATES2 = "/flplates"
SlashCmdList.FOREVERLEDGERPLATES = ns.nameplatesCommand

------------------------------------------------------------------------------
-- Tab UI
------------------------------------------------------------------------------
local function refresh() if ns.refreshLedger then ns.refreshLedger() end end

local function render(frame)
  local ui = ns.UI.Begin(frame)
  local c = db()
  local sp = presetSpec(c)

  ui:Stats({
    { label = "Nameplates", value = c.on and "Active" or "Off", color = c.on and "green" or "grey" },
    { label = "Size", value = c.on and sp.label or "Stock", color = c.on and "gold" or "grey" },
    { label = "Visible", value = np.activeCount(), color = "blue" },
  })

  ui:Header("Combat nameplates", "/plates")
  ui:Check({
    checked = c.on,
    label = "Enable Obsidian & Gold combat nameplates",
    right = "/plates on | off",
    color = "green",
    onClick = function(v) np.setOn(v); refresh() end,
  })

  ui:Header("Size preset", "bar width & readability")
  local pBtns = {}
  for _, id in ipairs(PRESET_ORDER) do
    local p = PRESETS[id]
    pBtns[#pBtns + 1] = {
      text = p.label,
      color = (c.on and c.preset == id) and "gold" or "grey",
      tip = p.tip,
      onClick = function() np.setPreset(id); refresh() end,
    }
  end
  ui:Buttons(pBtns, 3)

  ui:Header("Health numbers & %")
  local hBtns = {}
  for _, m in ipairs(HEALTH_MODES) do
    hBtns[#hBtns + 1] = {
      text = m.label,
      color = (c.healthText == m.id) and "gold" or "grey",
      tip = m.tip,
      onClick = function() np.setOption("healthText", m.id); refresh() end,
    }
  end
  ui:Buttons(hBtns, 5)

  ui:Header("Resource bar (Mana / Energy / Rage)")
  local rBtns = {}
  for _, m in ipairs(RESOURCE_MODES) do
    rBtns[#rBtns + 1] = {
      text = m.label,
      color = (c.resourceMode == m.id) and "gold" or "grey",
      tip = m.tip,
      onClick = function() np.setOption("resourceMode", m.id); refresh() end,
    }
  end
  ui:Buttons(rBtns, 3)
  if c.resourceMode ~= "off" then
    ui:Header("Resource numbers (on target)")
    local rtBtns = {}
    for _, m in ipairs(RESOURCE_TEXT_MODES) do
      rtBtns[#rtBtns + 1] = {
        text = m.label,
        color = (c.resourceTextMode == m.id) and "gold" or "grey",
        tip = m.tip,
        onClick = function() np.setOption("resourceTextMode", m.id); refresh() end,
      }
    end
    ui:Buttons(rtBtns, 5)
  end

  ui:Header("Number formatting", "abbreviations & magnitude")
  local nsBtns = {}
  for _, m in ipairs(NUM_STYLES) do
    nsBtns[#nsBtns + 1] = {
      text = m.label,
      color = (c.numStyle == m.id) and "gold" or "grey",
      tip = m.tip,
      onClick = function() np.setOption("numStyle", m.id); refresh() end,
    }
  end
  ui:Buttons(nsBtns, 4)
  if c.numStyle == "short" or c.numStyle == "compact" then
    local ntBtns = {}
    for _, m in ipairs(NUM_THRESHOLDS) do
      ntBtns[#ntBtns + 1] = {
        text = m.label,
        color = (tonumber(c.numThreshold) == m.id) and "gold" or "grey",
        tip = m.tip,
        onClick = function() np.setOption("numThreshold", m.id); refresh() end,
      }
    end
    ui:Buttons(ntBtns, 3)
    ui:Check({
      checked = c.numUpper,
      label = "Uppercase suffixes (K / M / B instead of k / m / b)",
      right = c.numUpper and "1.4K · 1.2M" or "1.4k · 1.2m",
      onClick = function(v) np.setOption("numUpper", v); refresh() end,
    })
  end

  ui:Header("Combat clarity (class-universal)")
  ui:Check({
    checked = c.targetDim,
    label = "Dim non-target plates when you have a target",
    right = "gold target focus",
    onClick = function(v) np.setOption("targetDim", v); refresh() end,
  })
  ui:Check({
    checked = c.threatColor,
    label = "Threat colouring on enemy NPCs in combat",
    right = "red = on you",
    onClick = function(v) np.setOption("threatColor", v); refresh() end,
  })
  ui:Check({
    checked = c.castBar,
    label = "Show cast bars (gold = interruptible, grey = locked)",
    right = "with spell icon",
    onClick = function(v) np.setOption("castBar", v); refresh() end,
  })
  ui:Header("Buffs & debuffs")
  local dbBtns = {}
  for _, m in ipairs(DEBUFF_MODES) do
    dbBtns[#dbBtns + 1] = {
      text = "Debuffs: " .. m.label,
      color = (c.debuffMode == m.id) and "gold" or "grey",
      tip = m.tip,
      onClick = function() np.setOption("debuffMode", m.id); refresh() end,
    }
  end
  ui:Buttons(dbBtns, 3)
  ui:Check({
    checked = c.showBuffs,
    label = "Show buffs on nameplates (shields, enrages, HoTs)",
    right = "teal border",
    onClick = function(v) np.setOption("showBuffs", v); refresh() end,
  })
  ui:Check({
    checked = c.auraTimerText,
    label = "Show countdown numbers over aura icons",
    right = "off = radial swipe only",
    onClick = function(v) np.setOption("auraTimerText", v); refresh() end,
  })

  ui:Header("PvP clarity")
  ui:Check({
    checked = c.pvpClassColor,
    label = "Class-coloured health bars on enemy players",
    right = "RAID_CLASS_COLORS",
    onClick = function(v) np.setOption("pvpClassColor", v); refresh() end,
  })
  ui:Check({
    checked = c.pvpClassIcon,
    label = "Class crest badge on player nameplates",
    right = "left of bar",
    onClick = function(v) np.setOption("pvpClassIcon", v); refresh() end,
  })

  ui:Header("Visibility & reset")
  ui:Check({
    checked = c.combatOnly,
    label = "Show enemy nameplates only in combat",
    right = "leave off if using Leatrix",
    onClick = function(v) np.setOption("combatOnly", v); refresh() end,
  })
  ui:Card({
    icon = ICON,
    stripe = "grey",
    title = "Restore stock WoW nameplates",
    sub = "Turns off custom overlays and restores default Blizzard plates.",
    button = {
      text = "Reset",
      tip = "Turn off combat nameplates and restore defaults (/plates reset)",
      onClick = function() np.resetToDefaults(); refresh() end,
    },
  })
  ui:Text("Friendly nameplates inside dungeons and raids are left untouched to respect client restrictions. In combat, if Forever marks enemy health or power as secret, bars still update smoothly and text falls back safely.", "small")
  ui:Finish()
end

ns.RegisterTab({ id = "nameplates", title = "Nameplates", order = 86, icon = ICON, render = render })
