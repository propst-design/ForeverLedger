-- Forever Ledger: HUD & Panels (/hud or /ledger hud).
-- Phase 1 — Obsidian & Gold HUD declutter + movable/scalable native WoW panels:
--   * Movable & scalable native panels (Professions, Character, Spellbook, Quest Log, Auction, etc.)
--     with optional saved positions and Shift+Right-Click reset. Zero UIPanelWindows mutation.
--   * Razor-thin Obsidian & Gold Info Bar (Zone/Coords, Hearthstone, XP/Rested, Bags, Durability,
--     Gold, FPS/MS, quick Ledger button) giving more info in ~20px.
--   * Smart-fade action bars, micro menu, and bag bar (fade out while exploring; instant 100% on
--     hover, combat, or enemy target) + hide bulky endcap art. Uses SetAlpha only (zero combat taint).
--   * Clean square Obsidian & Gold Minimap with mouse-wheel zoom (plays nicely with Bag.lua).
--   * Obsidian & Gold Tooltips with class-colored unit names, guild, target-of-target, and optional
--     cursor anchoring.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/HUD.lua"] = true -- restart check (ForeverLedger.lua)

local safe = ns.safe
local readable = ns.readable or function() return true end
local ICON = "Interface\\Icons\\INV_Misc_Map_01"

------------------------------------------------------------------------------
-- Presets & Constants
------------------------------------------------------------------------------
local PRESETS = {
  clean = {
    label = "Clean",
    tip = "Balanced screen-space reclaim: movable 90% panels, centered top Info Bar pill, clean Minimap, Obsidian unit frames & cast bar, hidden endcaps & duplicate XP bar.",
    movePanels = true,
    rememberPos = true,
    panelScale = 0.90,
    infoBar = true,
    infoBarPos = "TOP",
    infoBarStyle = "PILL",
    hideEndcaps = true,
    hideXpBar = false,
    fadeBars = false,
    fadeMainBar = false,
    fadeMicroBags = true,
    fadeAlpha = 0.15,
    cleanMinimap = true,
    styleTooltips = true,
    tooltipAtCursor = false,
    unitFrames = true,
    fadePlayerOOC = false,
    castBar = true,
  },
  minimalist = {
    label = "Minimalist",
    tip = "Maximum open screen: 85% panels, fade ALL action bars & micro/bags to 0% out of combat, OOC-fading unit frames, cursor tooltips, clean Minimap & Info Bar.",
    movePanels = true,
    rememberPos = true,
    panelScale = 0.85,
    infoBar = true,
    infoBarPos = "TOP",
    infoBarStyle = "PILL",
    hideEndcaps = true,
    hideXpBar = true,
    fadeBars = true,
    fadeMainBar = true,
    fadeMicroBags = true,
    fadeAlpha = 0.0,
    cleanMinimap = true,
    styleTooltips = true,
    tooltipAtCursor = true,
    unitFrames = true,
    fadePlayerOOC = true,
    castBar = true,
  },
  panels = {
    label = "Panels only",
    tip = "Only makes native WoW panels (Professions, Character, etc.) movable and scalable. Leaves Blizzard's HUD untouched.",
    movePanels = true,
    rememberPos = true,
    panelScale = 0.95,
    infoBar = false,
    infoBarPos = "TOP",
    infoBarStyle = "PILL",
    hideEndcaps = false,
    hideXpBar = false,
    fadeBars = false,
    fadeMainBar = false,
    fadeMicroBags = false,
    fadeAlpha = 0.15,
    cleanMinimap = false,
    styleTooltips = false,
    tooltipAtCursor = false,
    unitFrames = false,
    fadePlayerOOC = false,
    castBar = false,
  },
}
local PRESET_ORDER = { "clean", "minimalist", "panels" }

local SCALE_OPTIONS = {
  { val = 0.80, label = "80%" },
  { val = 0.85, label = "85%" },
  { val = 0.90, label = "90%" },
  { val = 0.95, label = "95%" },
  { val = 1.00, label = "100%" },
}

local UNIT_TEXT_MODES = {
  { id = "both",   label = "Both",      tip = "Current and percent (2.1k · 68%)" },
  { id = "curmax", label = "Cur / Max", tip = "Current and max (2.1k / 3.9k)" },
  { id = "pct",    label = "Percent",   tip = "Percent only (68%)" },
  { id = "cur",    label = "Current",   tip = "Current only (2.1k)" },
  { id = "off",    label = "Off",       tip = "Hide numbers" },
}

local UNIT_NUM_STYLES = {
  { id = "short", label = "Short (2.1k)",  tip = "Abbreviate thousands (2.1k)" },
  { id = "exact", label = "Exact (2,143)", tip = "Full comma-separated numbers (2,143)" },
}

local UNIT_PORTRAIT_MODES = {
  { id = "off", label = "Off", tip = "Compact unit frames without portraits" },
  { id = "2d",  label = "2D",  tip = "Crisp square-cropped 2D portraits on Player, Target, and Pet frames" },
  { id = "3d",  label = "3D",  tip = "Animated 3D portraits (automatically falls back to 2D out of range)" },
}

local FADE_OPTIONS = {
  { val = 0.00, label = "0%" },
  { val = 0.15, label = "15%" },
  { val = 0.30, label = "30%" },
}

-- Known native & Forever panels (in addition to everything in UIPanelWindows)
local KNOWN_PANELS = {
  "ProfessionsFrame", "TradeSkillFrame", "CraftFrame",
  "CharacterFrame", "SpellBookFrame", "PlayerSpellsFrame",
  "PlayerTalentFrame", "ClassTalentFrame", "TalentFrame",
  "QuestLogFrame", "WorldMapFrame",
  "FriendsFrame", "GuildFrame", "CommunitiesFrame",
  "MailFrame", "MerchantFrame", "GossipFrame", "QuestFrame",
  "BankFrame", "AuctionHouseFrame", "AuctionFrame",
  "ClassTrainerFrame", "MacroFrame", "InspectFrame",
  "DressUpFrame", "CollectionsJournal", "EncounterJournal",
  "ForeverDungeonJournal", "SettingsPanel", "AddonList",
  "PVEFrame", "LFGParentFrame", "ItemSocketingFrame",
  "ItemUpgradeFrame", "ReforgingFrame", "TaxiFrame",
  "FlightMapFrame", "LootFrame", "TradeFrame",
  "TabardFrame", "PetitionFrame", "GuildRegistrarFrame",
  "PetStableFrame", "StableFrame", "CalendarFrame",
  "AchievementFrame", "GameMenuFrame", "HelpFrame",
}

-- Docked child frames that must never be independently moved, re-anchored to UIParent, or double-scaled
local EXCLUDED_PANELS = {
  QuestMapFrame = true,
}

-- Secondary action bars (optional fade)
local FADE_SECONDARY = {
  "MultiBarBottomLeft", "MultiBarBottomRight",
  "MultiBarRight", "MultiBarLeft",
  "MultiBar5", "MultiBar6", "MultiBar7",
  "StanceBar", "StanceBarFrame",
  "PetActionBar", "PetActionBarFrame",
}

-- Micro menu and bag bar (independent fade toggle)
local FADE_MICRO_BAGS = {
  "MicroMenu", "MicroMenuContainer", "MicroButtonAndBagsBar",
  "BagsBar", "MainMenuBarBackpackButton",
}

local FADE_MAIN = {
  "MainActionBar", "MainMenuBar",
}

-- Tooltip frames to skin
local TOOLTIP_NAMES = {
  "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
}

------------------------------------------------------------------------------
-- Helpers & Persistence
------------------------------------------------------------------------------
local function say(msg) if ns.say then ns.say(msg) end end
local function refresh() if ns.RefreshIfShowing then ns.RefreshIfShowing("hud") end end
local function inCombat() return InCombatLockdown and safe(InCombatLockdown) or false end
local function isProtected(f)
  if not (f and f.IsProtected) then return false end
  local exp, prot = safe(f.IsProtected, f)
  return (exp or prot) and true or false
end

local function theme()
  return (ns.UI and ns.UI.THEME) or {
    bg = { 0.071, 0.078, 0.102, 0.94 },
    panel = { 0.106, 0.122, 0.157, 0.92 },
    border = { 0.200, 0.224, 0.275, 0.90 },
    borderGold = { 0.680, 0.520, 0.220, 0.85 },
    gold = { 0.878, 0.663, 0.251, 1.00 },
  }
end

local function copyPreset(dst, name)
  local p = PRESETS[name] or PRESETS.clean
  dst.preset = PRESETS[name] and name or "clean"
  dst.movePanels = p.movePanels
  dst.rememberPos = p.rememberPos
  dst.panelScale = p.panelScale
  dst.infoBar = p.infoBar
  dst.infoBarPos = p.infoBarPos
  dst.infoBarStyle = p.infoBarStyle
  dst.hideEndcaps = p.hideEndcaps
  dst.hideXpBar = p.hideXpBar
  dst.fadeBars = p.fadeBars
  dst.fadeMainBar = p.fadeMainBar
  dst.fadeMicroBags = p.fadeMicroBags
  dst.fadeAlpha = p.fadeAlpha
  dst.cleanMinimap = p.cleanMinimap
  dst.styleTooltips = p.styleTooltips
  dst.tooltipAtCursor = p.tooltipAtCursor
  dst.unitFrames = p.unitFrames
  dst.fadePlayerOOC = p.fadePlayerOOC
  dst.castBar = p.castBar
end

local function store()
  ForeverLedgerDB = ForeverLedgerDB or {}
  local c = ForeverLedgerDB.hud
  if type(c) ~= "table" then
    c = { v = 3, enabled = ns.EDITION ~= "public", panelPos = {} }
    copyPreset(c, "clean")
    ForeverLedgerDB.hud = c
  end
  if (c.v or 1) < 2 then
    -- Migrate v1 -> v2: keep action bars full opacity by default & use centered Info Bar pill
    c.v = 2
    if c.preset == "clean" then
      c.fadeBars = false
      c.fadeMainBar = false
    end
    if c.fadeMicroBags == nil then c.fadeMicroBags = true end
    if c.infoBarStyle == nil then c.infoBarStyle = "PILL" end
  end
  if (c.v or 2) < 3 then
    -- Migrate v2 -> v3: enable Phase 2 Unit Frames & Cast Bar in Clean/Minimalist
    c.v = 3
    if c.preset ~= "panels" then
      if c.unitFrames == nil then c.unitFrames = true end
      if c.castBar == nil then c.castBar = true end
      if c.fadePlayerOOC == nil then c.fadePlayerOOC = (c.preset == "minimalist") end
    end
  end
  if (c.v or 3) < 4 then
    -- Migrate v3 -> v4: keep Blizzard XP bar visible by default in Clean preset
    c.v = 4
    if c.preset == "clean" then c.hideXpBar = false end
  end
  if type(c.panelPos) ~= "table" then c.panelPos = {} end
  for k in pairs(EXCLUDED_PANELS) do
    if c.panelPos[k] ~= nil then c.panelPos[k] = nil end
  end
  if c.panelScale == nil then c.panelScale = 0.90 end
  if c.fadeAlpha == nil then c.fadeAlpha = 0.15 end
  if c.infoBarPos ~= "TOP" and c.infoBarPos ~= "BOTTOM" then c.infoBarPos = "TOP" end
  if c.infoBarStyle ~= "PILL" and c.infoBarStyle ~= "FULL" then c.infoBarStyle = "PILL" end
  if not c.ufHealthMode then c.ufHealthMode = "both" end
  if not c.ufResourceMode then c.ufResourceMode = "curmax" end
  if c.ufNumStyle ~= "short" and c.ufNumStyle ~= "exact" then c.ufNumStyle = "exact" end
  if c.ufPortrait ~= "off" and c.ufPortrait ~= "2d" and c.ufPortrait ~= "3d" then c.ufPortrait = "off" end
  if c.showToT == nil then c.showToT = true end
  return c
end

local function isOn() return store().enabled == true end

------------------------------------------------------------------------------
-- State tracking
------------------------------------------------------------------------------
local hookedPanels = {}       -- [frame] = { name = string, origScale = number }
local panelList = {}          -- ordered list of hooked frames
local dragHandles = setmetatable({}, { __mode = "k" })   -- [handle] = true (never mutate Blizzard frame tables)
local movingFrames = setmetatable({}, { __mode = "k" })  -- [frame] = true
local fadedBars = setmetatable({}, { __mode = "k" })     -- [frame] = true (only restore bars we faded)
local pendingCombatApply = false
local minimapBorder = nil
local minimapOrigMask = nil
local minimapHookedWheel = false
local hiddenEndcaps = {}      -- [region] = true
local infoBarFrame = nil
local infoSegments = nil
local infoBarLedgerTopHit = nil
local fadeTicker = nil
local infoTicker = nil
local tooltipHooked = false
local tooltipUnitHooked = false
local tooltipAnchorHooked = false
local panelHooksInstalled = false
local combatActive = false

local function setBackdropSafe(f, bg, border)
  if not f then return end
  if f.SetBackdrop then
    safe(f.SetBackdrop, f, {
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    if bg then safe(f.SetBackdropColor, f, bg[1], bg[2], bg[3], bg[4] or 0.94) end
    if border then safe(f.SetBackdropBorderColor, f, border[1], border[2], border[3], border[4] or 0.85) end
  end
end

------------------------------------------------------------------------------
-- 1. Movable & Scalable Native Panels
------------------------------------------------------------------------------
local function savePanelPosition(frame, name)
  local c = store()
  if not (c.enabled and c.movePanels and c.rememberPos and name) then return end
  if not frame or not frame.GetPoint then return end
  local point, _, relPoint, x, y = safe(frame.GetPoint, frame, 1)
  if point and type(x) == "number" and type(y) == "number" then
    c.panelPos[name] = { point = point, relPoint = relPoint or point, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
  end
end

local function applyPanelPosition(frame, name)
  local c = store()
  if not (c.enabled and c.movePanels and c.rememberPos and name) then return end
  local pos = c.panelPos[name]
  if not pos then return end
  if inCombat() then
    pendingCombatApply = true
    return
  end
  if frame.ClearAllPoints and frame.SetPoint then
    safe(frame.ClearAllPoints, frame)
    safe(frame.SetPoint, frame, pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
  end
end

local function applyPanelScale(frame, info)
  local c = store()
  if not frame or not frame.SetScale then return end
  if inCombat() then
    pendingCombatApply = true
    return
  end
  if c.enabled and c.movePanels then
    local target = tonumber(c.panelScale) or 1.0
    if target < 0.65 then target = 0.65 elseif target > 1.15 then target = 1.15 end
    safe(frame.SetScale, frame, target)
  else
    safe(frame.SetScale, frame, (info and info.origScale) or 1.0)
  end
end

local function attachDragHandle(handle, targetFrame, name)
  if not handle or dragHandles[handle] then return end
  dragHandles[handle] = true
  if handle.EnableMouse then
    if not inCombat() then
      safe(handle.EnableMouse, handle, true)
    end
  end
  if handle.HookScript then
    safe(handle.HookScript, handle, "OnMouseDown", function(_, btn)
      local c = store()
      if not (c.enabled and c.movePanels) then return end
      if btn == "RightButton" and IsShiftKeyDown and safe(IsShiftKeyDown) then
        if name and c.panelPos[name] then
          c.panelPos[name] = nil
          say("Reset position for " .. name .. ".")
          if UpdateUIPanelPositions and not inCombat() then safe(UpdateUIPanelPositions) end
        end
        return
      end
      if btn ~= "LeftButton" then return end
      if inCombat() then return end
      if targetFrame.SetMovable then safe(targetFrame.SetMovable, targetFrame, true) end
      if targetFrame.SetClampedToScreen then safe(targetFrame.SetClampedToScreen, targetFrame, true) end
      if targetFrame.StartMoving then
        movingFrames[targetFrame] = true
        safe(targetFrame.StartMoving, targetFrame)
      end
    end)
    safe(handle.HookScript, handle, "OnMouseUp", function(_, btn)
      if btn ~= "LeftButton" or not movingFrames[targetFrame] then return end
      movingFrames[targetFrame] = nil
      if targetFrame.StopMovingOrSizing then safe(targetFrame.StopMovingOrSizing, targetFrame) end
      savePanelPosition(targetFrame, name)
    end)
    safe(handle.HookScript, handle, "OnHide", function()
      if movingFrames[targetFrame] then
        movingFrames[targetFrame] = nil
        if targetFrame.StopMovingOrSizing then safe(targetFrame.StopMovingOrSizing, targetFrame) end
      end
    end)
  end
end

local function registerPanel(frame, name)
  if type(frame) == "string" then
    name = frame
    frame = _G[name]
  end
  if type(frame) ~= "table" then return false end
  if not name and frame.GetName then name = safe(frame.GetName, frame) end
  if not name or name == "" then return false end
  if EXCLUDED_PANELS[name] then return false end
  local parent = frame.GetParent and safe(frame.GetParent, frame)
  if parent and parent ~= UIParent then return false end

  local info = hookedPanels[frame]
  if not info then
    local orig = (frame.GetScale and safe(frame.GetScale, frame)) or 1.0
    if type(orig) ~= "number" or orig <= 0 then orig = 1.0 end
    info = { name = name, origScale = orig }
    hookedPanels[frame] = info
    panelList[#panelList + 1] = frame

    if not inCombat() then
      if frame.SetMovable then safe(frame.SetMovable, frame, true) end
      if frame.SetClampedToScreen then safe(frame.SetClampedToScreen, frame, true) end
    end

    -- Attach drag to frame itself AND common title/header containers
    attachDragHandle(frame, frame, name)
    local handles = {
      frame.TitleContainer, frame.TitleBg, frame.Header,
      frame.TopTileStreaks, _G[name .. "TitleBg"],
    }
    for i = 1, #handles do
      if type(handles[i]) == "table" then
        attachDragHandle(handles[i], frame, name)
      end
    end

    if frame.HookScript then
      safe(frame.HookScript, frame, "OnShow", function()
        applyPanelScale(frame, info)
        applyPanelPosition(frame, name)
      end)
    end
  end

  applyPanelScale(frame, info)
  if frame.IsShown and safe(frame.IsShown, frame) then
    applyPanelPosition(frame, name)
  end
  return true
end

local function scanPanels()
  if type(UIPanelWindows) == "table" then
    for name in pairs(UIPanelWindows) do
      if type(name) == "string" and _G[name] then
        registerPanel(_G[name], name)
      end
    end
  end
  for i = 1, #KNOWN_PANELS do
    local name = KNOWN_PANELS[i]
    if _G[name] then registerPanel(_G[name], name) end
  end
end

local function reapplyAllPanels()
  for i = 1, #panelList do
    local f = panelList[i]
    local info = hookedPanels[f]
    if f and info then
      applyPanelScale(f, info)
      if f.IsShown and safe(f.IsShown, f) then
        applyPanelPosition(f, info.name)
      end
    end
  end
end

local function installPanelHooks()
  if panelHooksInstalled then return end
  panelHooksInstalled = true
  if hooksecurefunc then
    if type(ShowUIPanel) == "function" then
      safe(hooksecurefunc, "ShowUIPanel", function(frame)
        if not (store().enabled and store().movePanels) then return end
        if type(frame) == "table" then
          local name = frame.GetName and safe(frame.GetName, frame)
          if name then registerPanel(frame, name) end
        end
      end)
    end
    if type(UpdateUIPanelPositions) == "function" then
      safe(hooksecurefunc, "UpdateUIPanelPositions", function()
        local c = store()
        if not (c.enabled and c.movePanels and c.rememberPos) then return end
        for i = 1, #panelList do
          local f = panelList[i]
          local info = hookedPanels[f]
          if f and info and f.IsShown and safe(f.IsShown, f) then
            applyPanelPosition(f, info.name)
          end
        end
      end)
    end
  end
end

------------------------------------------------------------------------------
-- 2. HUD Declutter & Smart Fade (Endcaps + Bars + Micro Menu + Bags)
------------------------------------------------------------------------------
local function collectEndcaps()
  local list = {}
  local function add(r) if type(r) == "table" then list[#list + 1] = r end end
  add(_G.MainMenuBarLeftEndCap)
  add(_G.MainMenuBarRightEndCap)
  if _G.MainMenuBarArtFrame then
    add(_G.MainMenuBarArtFrame.LeftEndCap)
    add(_G.MainMenuBarArtFrame.RightEndCap)
  end
  if _G.MainActionBar and _G.MainActionBar.EndCaps then
    add(_G.MainActionBar.EndCaps)
  end
  return list
end

local function applyEndcaps()
  local c = store()
  local hide = c.enabled and c.hideEndcaps
  if hide then
    local caps = collectEndcaps()
    for i = 1, #caps do
      local r = caps[i]
      if r.SetAlpha then
        hiddenEndcaps[r] = true
        safe(r.SetAlpha, r, 0)
      end
    end
  else
    for r in pairs(hiddenEndcaps) do
      if r.SetAlpha then safe(r.SetAlpha, r, 1) end
    end
    hiddenEndcaps = {}
  end
end

local function frameOrChildHovered(f)
  if not f then return false end
  if f.IsMouseOver and safe(f.IsMouseOver, f) then return true end
  return false
end

local function shouldShowBars()
  if combatActive or inCombat() then return true end
  if UnitExists and safe(UnitExists, "target") and UnitCanAttack and safe(UnitCanAttack, "player", "target") then
    return true
  end
  return false
end

local function applyGroupFade(names, enabled, showCombat, low)
  for i = 1, #names do
    local f = _G[names[i]]
    if type(f) == "table" and f.SetAlpha then
      if enabled then
        local targetAlpha = (showCombat or frameOrChildHovered(f)) and 1.0 or low
        if targetAlpha < 1.0 then
          fadedBars[f] = true
          safe(f.SetAlpha, f, targetAlpha)
        elseif fadedBars[f] then
          fadedBars[f] = nil
          safe(f.SetAlpha, f, 1.0)
        end
      elseif fadedBars[f] then
        fadedBars[f] = nil
        safe(f.SetAlpha, f, 1.0)
      end
    end
  end
end

local function updateBarFade()
  local c = store()
  local showCombat = shouldShowBars()
  local low = tonumber(c.fadeAlpha) or 0.15
  if low < 0 then low = 0 elseif low > 1 then low = 1 end

  applyGroupFade(FADE_SECONDARY, c.enabled and c.fadeBars, showCombat, low)
  applyGroupFade(FADE_MICRO_BAGS, c.enabled and c.fadeMicroBags, showCombat, low)
  applyGroupFade(FADE_MAIN, c.enabled and c.fadeBars and c.fadeMainBar, showCombat, low)
end

local function syncFadeTicker()
  local c = store()
  if c.enabled and (c.fadeBars or c.fadeMicroBags) then
    if not fadeTicker and C_Timer and C_Timer.NewTicker then
      fadeTicker = safe(C_Timer.NewTicker, 0.2, updateBarFade)
    end
    updateBarFade()
  else
    if fadeTicker and fadeTicker.Cancel then
      safe(fadeTicker.Cancel, fadeTicker)
    end
    fadeTicker = nil
    updateBarFade()
  end
end

------------------------------------------------------------------------------
-- 3. Clean Obsidian & Gold Minimap
------------------------------------------------------------------------------
local MINIMAP_CHROME = {
  "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture",
  "MiniMapWorldMapButton", "MinimapToggleButton",
  "MinimapZoomIn", "MinimapZoomOut",
}

local function applyMinimap()
  local mm = _G.Minimap
  if type(mm) ~= "table" then return end
  local c = store()
  local want = c.enabled and c.cleanMinimap
  local T = theme()

  if want then
    if not minimapOrigMask then minimapOrigMask = "Textures\\MinimapMask" end
    if mm.SetMaskTexture then safe(mm.SetMaskTexture, mm, "Interface\\Buttons\\WHITE8X8") end
    if not minimapBorder then
      minimapBorder = CreateFrame("Frame", "ForeverLedgerMinimapBorder", mm, BackdropTemplateMixin and "BackdropTemplate" or nil)
      if minimapBorder then
        safe(minimapBorder.SetPoint, minimapBorder, "TOPLEFT", mm, "TOPLEFT", -2, 2)
        safe(minimapBorder.SetPoint, minimapBorder, "BOTTOMRIGHT", mm, "BOTTOMRIGHT", 2, -2)
        if minimapBorder.SetFrameLevel and mm.GetFrameLevel then
          local lvl = safe(mm.GetFrameLevel, mm) or 1
          safe(minimapBorder.SetFrameLevel, minimapBorder, math.max(0, lvl - 1))
        end
        setBackdropSafe(minimapBorder, T.bg, T.borderGold)
      end
    end
    if minimapBorder and minimapBorder.Show then safe(minimapBorder.Show, minimapBorder) end

    for i = 1, #MINIMAP_CHROME do
      local r = _G[MINIMAP_CHROME[i]]
      if type(r) == "table" and r.SetAlpha then safe(r.SetAlpha, r, 0) end
    end
    if type(_G.MinimapCluster) == "table" and type(_G.MinimapCluster.BorderTop) == "table" and _G.MinimapCluster.BorderTop.SetAlpha then
      safe(_G.MinimapCluster.BorderTop.SetAlpha, _G.MinimapCluster.BorderTop, 0)
    end

    -- Mouse wheel zoom
    if not minimapHookedWheel and mm.EnableMouseWheel and mm.HookScript then
      minimapHookedWheel = true
      safe(mm.EnableMouseWheel, mm, true)
      safe(mm.HookScript, mm, "OnMouseWheel", function(_, delta)
        if not (store().enabled and store().cleanMinimap) then return end
        if delta > 0 and _G.Minimap_ZoomIn then safe(_G.Minimap_ZoomIn)
        elseif delta < 0 and _G.Minimap_ZoomOut then safe(_G.Minimap_ZoomOut) end
      end)
    end
  else
    if mm.SetMaskTexture and minimapOrigMask then
      safe(mm.SetMaskTexture, mm, minimapOrigMask)
    end
    if minimapBorder and minimapBorder.Hide then safe(minimapBorder.Hide, minimapBorder) end
    for i = 1, #MINIMAP_CHROME do
      local r = _G[MINIMAP_CHROME[i]]
      if type(r) == "table" and r.SetAlpha then safe(r.SetAlpha, r, 1) end
    end
    if type(_G.MinimapCluster) == "table" and type(_G.MinimapCluster.BorderTop) == "table" and _G.MinimapCluster.BorderTop.SetAlpha then
      safe(_G.MinimapCluster.BorderTop.SetAlpha, _G.MinimapCluster.BorderTop, 1)
    end
  end
end

------------------------------------------------------------------------------
-- 4. Obsidian & Gold Info Bar
------------------------------------------------------------------------------
local function formatMoneyShort(copper)
  copper = tonumber(copper) or 0
  if ns.money then return ns.money(copper) end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  return string.format("%dg %ds", g, s)
end

local function getBagCounts()
  local free, total = 0, 0
  local numSlotsFn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local freeSlotsFn = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not numSlotsFn then return 0, 0 end
  for bag = 0, 4 do
    local slots = safe(numSlotsFn, bag) or 0
    if slots > 0 then
      local f, bagType = 0, 0
      if freeSlotsFn then f, bagType = safe(freeSlotsFn, bag) end
      if not bagType or bagType == 0 then
        total = total + slots
        free = free + (f or 0)
      end
    end
  end
  return free, total
end

local function getDurabilityPct()
  if not GetInventoryItemDurability then return 100 end
  local cur, maxTotal = 0, 0
  for slot = 1, 18 do
    local c, m = safe(GetInventoryItemDurability, slot)
    if c and m and m > 0 then
      cur = cur + c
      maxTotal = maxTotal + m
    end
  end
  if maxTotal <= 0 then return 100 end
  return math.floor((cur / maxTotal) * 100 + 0.5)
end

local function getZoneCoords()
  local zone = (GetSubZoneText and safe(GetSubZoneText)) or ""
  if zone == "" and GetRealZoneText then zone = safe(GetRealZoneText) or "" end
  if zone == "" and GetZoneText then zone = safe(GetZoneText) or "" end
  if zone == "" then zone = "Azeroth" end
  local cx, cy
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local mapID = safe(C_Map.GetBestMapForUnit, "player")
    if mapID then
      local pos = safe(C_Map.GetPlayerMapPosition, mapID, "player")
      if pos and pos.GetXY then
        cx, cy = safe(pos.GetXY, pos)
      end
    end
  end
  if type(cx) == "number" and type(cy) == "number" and (cx > 0 or cy > 0) then
    return string.format("%s |cff8f96a3(%.1f, %.1f)|r", zone, cx * 100, cy * 100)
  end
  return zone
end

local function getXPText()
  local lvl = (UnitLevel and safe(UnitLevel, "player")) or 1
  local xp = (UnitXP and safe(UnitXP, "player")) or 0
  local xpMax = (UnitXPMax and safe(UnitXPMax, "player")) or 0
  local rested = (GetXPExhaustion and safe(GetXPExhaustion)) or 0
  if xpMax and xpMax > 0 then
    local pct = math.floor((xp / xpMax) * 100 + 0.5)
    local restStr = ""
    if rested and rested > 0 then
      local rPct = math.floor((rested / xpMax) * 100 + 0.5)
      restStr = string.format(" |cff5c9cf5+%d%%R|r", rPct)
    end
    return string.format("|cffe0a940Lv %d|r %d%%%s", lvl, pct, restStr)
  end
  return string.format("|cffe0a940Lv %d|r", lvl)
end

local function getHearthText()
  local getCd = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
  if not getCd then return "|cff4dc46bHearth|r" end
  local start, duration, enable = safe(getCd, 6948)
  if enable and duration and duration > 2 and start and start > 0 then
    local now = (GetTime and safe(GetTime)) or 0
    local rem = (start + duration) - now
    if rem > 60 then
      return string.format("|cff9aa0abHearth %dm|r", math.ceil(rem / 60))
    elseif rem > 0 then
      return string.format("|cffe6a63aHearth %ds|r", math.ceil(rem))
    end
  end
  return "|cff4dc46bHearth|r"
end

local function getPerfText()
  local fps = (GetFramerate and safe(GetFramerate)) or 0
  local _, _, home, world = 0, 0, 0, 0
  if GetNetStats then _, _, home, world = safe(GetNetStats) end
  local ms = math.max(tonumber(home) or 0, tonumber(world) or 0)
  local msCol = ms > 150 and "|cfff07066" or (ms > 80 and "|cffe6a63a" or "|cff4dc46b")
  return string.format("|cffd4d7de%d|r|cff8f96a3fps|r  %s%d|r|cff8f96a3ms|r", math.floor(fps + 0.5), msCol, ms)
end

local function updateInfoBar()
  if not infoBarFrame or not infoSegments then return end
  if not (infoBarFrame.IsShown and safe(infoBarFrame.IsShown, infoBarFrame)) then return end

  infoSegments.zone:SetText(getZoneCoords())
  infoSegments.hearth:SetText(getHearthText())
  infoSegments.xp:SetText(getXPText())

  local free, total = getBagCounts()
  local bagCol = (total > 0 and free <= 4) and "|cfff07066" or ((total > 0 and free <= 10) and "|cffe6a63a" or "|cffd4d7de")
  infoSegments.bags:SetText(string.format("%sBags %d/%d|r", bagCol, free, total))

  local dur = getDurabilityPct()
  local durCol = dur <= 25 and "|cfff07066" or (dur <= 60 and "|cffe6a63a" or "|cff4dc46b")
  infoSegments.dur:SetText(string.format("%sDur %d%%|r", durCol, dur))

  local money = (GetMoney and safe(GetMoney)) or 0
  infoSegments.gold:SetText(formatMoneyShort(money))

  infoSegments.perf:SetText(getPerfText())
end

local function makeSegment(parent, width, justify, tipTitle, tipFn, onClick)
  local btn = CreateFrame("Button", nil, parent)
  safe(btn.SetSize, btn, width, 20)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safe(fs.SetPoint, fs, "LEFT", btn, "LEFT", 6, 0)
  safe(fs.SetPoint, fs, "RIGHT", btn, "RIGHT", -6, 0)
  if fs.SetJustifyH then safe(fs.SetJustifyH, fs, justify or "LEFT") end
  btn.text = fs
  btn.SetText = function(self, s) if self.text and self.text.SetText then safe(self.text.SetText, self.text, s) end end
  if onClick then
    safe(btn.SetScript, btn, "OnClick", onClick)
  end
  safe(btn.SetScript, btn, "OnEnter", function(self)
    if not GameTooltip then return end
    safe(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_BOTTOM")
    safe(GameTooltip.SetText, GameTooltip, tipTitle or "Forever Ledger", 0.88, 0.66, 0.25)
    if tipFn then safe(tipFn, GameTooltip) end
    safe(GameTooltip.Show, GameTooltip)
  end)
  safe(btn.SetScript, btn, "OnLeave", function()
    if GameTooltip and GameTooltip.Hide then safe(GameTooltip.Hide, GameTooltip) end
  end)
  return btn
end

local function ensureInfoBar()
  if infoBarFrame then return infoBarFrame end
  local T = theme()
  local bar = CreateFrame("Frame", "ForeverLedgerInfoBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  safe(bar.SetHeight, bar, 20)
  safe(bar.SetFrameStrata, bar, "BACKGROUND")
  safe(bar.SetFrameLevel, bar, 1)
  setBackdropSafe(bar, T.bg, T.borderGold)

  -- Left cluster: Zone/Coords, Hearth
  local segZone = makeSegment(bar, 210, "LEFT", "Location", function(tt)
    tt:AddLine("Click to toggle World Map.", 0.75, 0.78, 0.84)
  end, function()
    if ToggleWorldMap then safe(ToggleWorldMap) end
  end)
  safe(segZone.SetPoint, segZone, "LEFT", bar, "LEFT", 8, 0)

  local segHearth = makeSegment(bar, 95, "LEFT", "Hearthstone", function(tt)
    local bind = GetBindLocation and safe(GetBindLocation) or "Unknown"
    tt:AddLine("Bound to: " .. bind, 0.9, 0.9, 0.9)
  end)
  safe(segHearth.SetPoint, segHearth, "LEFT", segZone, "RIGHT", 4, 0)

  -- Center: XP
  local segXP = makeSegment(bar, 140, "CENTER", "Experience", function(tt)
    local xp = (UnitXP and safe(UnitXP, "player")) or 0
    local xpMax = (UnitXPMax and safe(UnitXPMax, "player")) or 0
    if xpMax > 0 then
      tt:AddLine(string.format("%d / %d XP (%d to level)", xp, xpMax, xpMax - xp), 0.9, 0.9, 0.9)
    end
    tt:AddLine("Click to open Session tab.", 0.75, 0.78, 0.84)
  end, function()
    if ns.openLedgerTab then ns.openLedgerTab("session") end
  end)
  safe(segXP.SetPoint, segXP, "CENTER", bar, "CENTER", -40, 0)

  -- Right cluster (anchored right-to-left): Ledger, Perf, Gold, Durability, Bags
  local function onLedgerClick(_, btn)
    if btn == "RightButton" then
      if ns.openLedgerTab then ns.openLedgerTab("hud") end
    elseif ns.toggleLedger then
      ns.toggleLedger()
    end
  end
  local function showLedgerTip(owner)
    if not GameTooltip then return end
    safe(GameTooltip.SetOwner, GameTooltip, owner, "ANCHOR_BOTTOM")
    safe(GameTooltip.SetText, GameTooltip, "Forever Ledger", 0.88, 0.66, 0.25)
    safe(GameTooltip.AddLine, GameTooltip, "Left-click: toggle Ledger window", 0.75, 0.78, 0.84)
    safe(GameTooltip.AddLine, GameTooltip, "Right-click: HUD & Panels settings", 0.75, 0.78, 0.84)
    safe(GameTooltip.Show, GameTooltip)
  end

  local segLedger = makeSegment(bar, 62, "RIGHT", "Forever Ledger", function(tt)
    tt:AddLine("Left-click: toggle Ledger window", 0.75, 0.78, 0.84)
    tt:AddLine("Right-click: HUD & Panels settings", 0.75, 0.78, 0.84)
  end, onLedgerClick)
  if segLedger.RegisterForClicks then safe(segLedger.RegisterForClicks, segLedger, "LeftButtonUp", "RightButtonUp") end
  segLedger:SetText("|cffe0a940Ledger|r")
  safe(segLedger.SetPoint, segLedger, "RIGHT", bar, "RIGHT", -8, 0)

  -- Razor-thin top-edge click strip for Ledger so it stays clickable at the top pixel
  -- of the screen even when overlapping buffs sit above the BACKGROUND-strata Info Bar.
  local topHit = CreateFrame("Button", "ForeverLedgerInfoBarLedgerTopHit", bar)
  safe(topHit.SetFrameStrata, topHit, "HIGH")
  safe(topHit.SetFrameLevel, topHit, 1)
  safe(topHit.SetHeight, topHit, 4)
  if topHit.RegisterForClicks then safe(topHit.RegisterForClicks, topHit, "LeftButtonUp", "RightButtonUp") end
  safe(topHit.SetScript, topHit, "OnClick", onLedgerClick)
  safe(topHit.SetScript, topHit, "OnEnter", function() showLedgerTip(segLedger) end)
  safe(topHit.SetScript, topHit, "OnLeave", function()
    if GameTooltip and GameTooltip.Hide then safe(GameTooltip.Hide, GameTooltip) end
  end)
  safe(topHit.Hide, topHit)
  infoBarLedgerTopHit = topHit

  local segPerf = makeSegment(bar, 115, "RIGHT", "Performance", function(tt)
    tt:AddLine("Framerate and world/home latency.", 0.75, 0.78, 0.84)
  end)
  safe(segPerf.SetPoint, segPerf, "RIGHT", segLedger, "LEFT", -4, 0)

  local segGold = makeSegment(bar, 100, "RIGHT", "Gold", function(tt)
    tt:AddLine("Click to open Gold tab.", 0.75, 0.78, 0.84)
  end, function()
    if ns.openLedgerTab then ns.openLedgerTab("gold") end
  end)
  safe(segGold.SetPoint, segGold, "RIGHT", segPerf, "LEFT", -4, 0)

  local segDur = makeSegment(bar, 72, "RIGHT", "Durability", function(tt)
    tt:AddLine("Click to open Gear tab.", 0.75, 0.78, 0.84)
  end, function()
    if ns.openLedgerTab then ns.openLedgerTab("gear") end
  end)
  safe(segDur.SetPoint, segDur, "RIGHT", segGold, "LEFT", -4, 0)

  local segBags = makeSegment(bar, 90, "RIGHT", "Bags", function(tt)
    tt:AddLine("Free / total normal bag slots.", 0.9, 0.9, 0.9)
    tt:AddLine("Click to toggle bags.", 0.75, 0.78, 0.84)
  end, function()
    if ToggleAllBags then safe(ToggleAllBags) end
  end)
  safe(segBags.SetPoint, segBags, "RIGHT", segDur, "LEFT", -4, 0)

  infoBarFrame = bar
  infoSegments = {
    zone = segZone, hearth = segHearth, xp = segXP,
    bags = segBags, dur = segDur, gold = segGold,
    perf = segPerf, ledger = segLedger,
  }
  return bar
end

local function layoutInfoBarSegments(isPill)
  if not infoBarFrame or not infoSegments then return end
  local bar = infoBarFrame
  local s = infoSegments
  for _, seg in pairs(s) do
    safe(seg.ClearAllPoints, seg)
  end
  if isPill then
    -- Compact ~720px centered pill: never overlaps top-left meters or top-right buffs/minimap
    safe(s.zone.SetWidth, s.zone, 175)
    safe(s.hearth.SetWidth, s.hearth, 60)
    safe(s.xp.SetWidth, s.xp, 108)
    safe(s.bags.SetWidth, s.bags, 74)
    safe(s.dur.SetWidth, s.dur, 60)
    safe(s.gold.SetWidth, s.gold, 78)
    safe(s.perf.SetWidth, s.perf, 92)
    safe(s.ledger.SetWidth, s.ledger, 54)

    safe(s.zone.SetPoint, s.zone, "LEFT", bar, "LEFT", 8, 0)
    safe(s.hearth.SetPoint, s.hearth, "LEFT", s.zone, "RIGHT", 2, 0)
    safe(s.xp.SetPoint, s.xp, "LEFT", s.hearth, "RIGHT", 4, 0)
    safe(s.bags.SetPoint, s.bags, "LEFT", s.xp, "RIGHT", 4, 0)
    safe(s.dur.SetPoint, s.dur, "LEFT", s.bags, "RIGHT", 2, 0)
    safe(s.gold.SetPoint, s.gold, "LEFT", s.dur, "RIGHT", 2, 0)
    safe(s.perf.SetPoint, s.perf, "LEFT", s.gold, "RIGHT", 2, 0)
    safe(s.ledger.SetPoint, s.ledger, "RIGHT", bar, "RIGHT", -8, 0)
  else
    safe(s.zone.SetWidth, s.zone, 210)
    safe(s.hearth.SetWidth, s.hearth, 85)
    safe(s.xp.SetWidth, s.xp, 140)
    safe(s.bags.SetWidth, s.bags, 90)
    safe(s.dur.SetWidth, s.dur, 72)
    safe(s.gold.SetWidth, s.gold, 100)
    safe(s.perf.SetWidth, s.perf, 115)
    safe(s.ledger.SetWidth, s.ledger, 62)

    safe(s.zone.SetPoint, s.zone, "LEFT", bar, "LEFT", 8, 0)
    safe(s.hearth.SetPoint, s.hearth, "LEFT", s.zone, "RIGHT", 4, 0)
    safe(s.xp.SetPoint, s.xp, "CENTER", bar, "CENTER", -40, 0)
    safe(s.ledger.SetPoint, s.ledger, "RIGHT", bar, "RIGHT", -8, 0)
    safe(s.perf.SetPoint, s.perf, "RIGHT", s.ledger, "LEFT", -4, 0)
    safe(s.gold.SetPoint, s.gold, "RIGHT", s.perf, "LEFT", -4, 0)
    safe(s.dur.SetPoint, s.dur, "RIGHT", s.gold, "LEFT", -4, 0)
    safe(s.bags.SetPoint, s.bags, "RIGHT", s.dur, "LEFT", -4, 0)
  end
end

local function applyInfoBar()
  local c = store()
  if c.enabled and c.infoBar then
    local bar = ensureInfoBar()
    local isPill = c.infoBarStyle ~= "FULL"
    safe(bar.ClearAllPoints, bar)
    if isPill then
      safe(bar.SetWidth, bar, 724)
      if c.infoBarPos == "BOTTOM" then
        safe(bar.SetPoint, bar, "BOTTOM", UIParent, "BOTTOM", 0, 2)
      else
        safe(bar.SetPoint, bar, "TOP", UIParent, "TOP", 0, -2)
      end
    else
      if c.infoBarPos == "BOTTOM" then
        safe(bar.SetPoint, bar, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        safe(bar.SetPoint, bar, "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
      else
        safe(bar.SetPoint, bar, "TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        safe(bar.SetPoint, bar, "TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
      end
    end
    layoutInfoBarSegments(isPill)
    if infoBarLedgerTopHit and infoSegments and infoSegments.ledger then
      if c.infoBarPos == "TOP" then
        local topOff = isPill and 2 or 0
        safe(infoBarLedgerTopHit.ClearAllPoints, infoBarLedgerTopHit)
        safe(infoBarLedgerTopHit.SetPoint, infoBarLedgerTopHit, "TOPLEFT", infoSegments.ledger, "TOPLEFT", 0, topOff)
        safe(infoBarLedgerTopHit.SetPoint, infoBarLedgerTopHit, "TOPRIGHT", bar, "TOPRIGHT", 0, topOff)
        safe(infoBarLedgerTopHit.SetHeight, infoBarLedgerTopHit, 4)
        safe(infoBarLedgerTopHit.Show, infoBarLedgerTopHit)
      else
        safe(infoBarLedgerTopHit.Hide, infoBarLedgerTopHit)
      end
    end
    safe(bar.Show, bar)
    updateInfoBar()
    if not infoTicker and C_Timer and C_Timer.NewTicker then
      infoTicker = safe(C_Timer.NewTicker, 1.0, updateInfoBar)
    end
  else
    if infoBarLedgerTopHit and infoBarLedgerTopHit.Hide then safe(infoBarLedgerTopHit.Hide, infoBarLedgerTopHit) end
    if infoBarFrame and infoBarFrame.Hide then safe(infoBarFrame.Hide, infoBarFrame) end
    if infoTicker and infoTicker.Cancel then safe(infoTicker.Cancel, infoTicker) end
    infoTicker = nil
  end
end

------------------------------------------------------------------------------
-- 5. Obsidian & Gold Tooltips
------------------------------------------------------------------------------
local function skinTooltipFrame(tt)
  if type(tt) ~= "table" then return end
  local c = store()
  if not (c.enabled and c.styleTooltips) then return end
  local T = theme()
  if type(tt.NineSlice) == "table" then
    if tt.NineSlice.SetCenterColor then
      safe(tt.NineSlice.SetCenterColor, tt.NineSlice, T.bg[1], T.bg[2], T.bg[3], T.bg[4] or 0.96)
    end
    if tt.NineSlice.SetBorderColor then
      safe(tt.NineSlice.SetBorderColor, tt.NineSlice, T.borderGold[1], T.borderGold[2], T.borderGold[3], T.borderGold[4] or 0.85)
    end
  elseif tt.SetBackdropColor then
    safe(tt.SetBackdropColor, tt, T.bg[1], T.bg[2], T.bg[3], T.bg[4] or 0.96)
    if tt.SetBackdropBorderColor then
      safe(tt.SetBackdropBorderColor, tt, T.borderGold[1], T.borderGold[2], T.borderGold[3], T.borderGold[4] or 0.85)
    end
  end
end

local function enhanceUnitTooltip(tt)
  local c = store()
  if not (c.enabled and c.styleTooltips) then return end
  if not tt or not tt.GetUnit then return end
  local _, unit = safe(tt.GetUnit, tt)
  if not unit or not readable(unit) then return end
  if inCombat() then return end

  -- Class-colored player name
  if UnitIsPlayer and safe(UnitIsPlayer, unit) and UnitClass then
    local _, classFile = safe(UnitClass, unit)
    local cr, cg, cb
    if classFile ~= nil and C_ClassColor and C_ClassColor.GetClassColor then
      local col = safe(C_ClassColor.GetClassColor, classFile)
      if col and col.r ~= nil then cr, cg, cb = col.r, col.g, col.b end
    end
    if cr == nil and classFile ~= nil and readable(classFile) and RAID_CLASS_COLORS then
      local cc = RAID_CLASS_COLORS[classFile]
      if cc and cc.r ~= nil then cr, cg, cb = cc.r, cc.g, cc.b end
    end
    local line1 = _G[tt:GetName() .. "TextLeft1"]
    if cr ~= nil and line1 and line1.SetTextColor then
      safe(line1.SetTextColor, line1, cr, cg, cb)
    end
    if GetGuildInfo then
      local guild = safe(GetGuildInfo, unit)
      if guild and readable(guild) and guild ~= "" and tt.AddLine then
        -- Avoid duplicate guild line if already shown
        local line2 = _G[tt:GetName() .. "TextLeft2"]
        local t2 = line2 and line2.GetText and safe(line2.GetText, line2)
        if not (t2 and readable(t2) and tostring(t2):find(guild, 1, true)) then
          safe(tt.AddLine, tt, "<" .. guild .. ">", 0.88, 0.66, 0.25)
        end
      end
    end
  end

  -- Target of target
  local targetUnit = unit .. "target"
  local tExists = UnitExists and safe(UnitExists, targetUnit)
  if tExists and readable(tExists) and UnitName then
    local tName = safe(UnitName, targetUnit)
    if tName and readable(tName) and tName ~= "" and tt.AddDoubleLine then
      local isYou = UnitIsUnit and safe(UnitIsUnit, targetUnit, "player")
      if readable(isYou) and isYou then
        safe(tt.AddDoubleLine, tt, "Targeting", ">> YOU <<", 0.60, 0.63, 0.68, 0.94, 0.44, 0.40)
      else
        safe(tt.AddDoubleLine, tt, "Targeting", tName, 0.60, 0.63, 0.68, 0.93, 0.92, 0.90)
      end
    end
  end
end

local function applyTooltips()
  local c = store()
  if not tooltipHooked then
    tooltipHooked = true
    for i = 1, #TOOLTIP_NAMES do
      local tt = _G[TOOLTIP_NAMES[i]]
      if type(tt) == "table" and tt.HookScript then
        safe(tt.HookScript, tt, "OnShow", function(self) skinTooltipFrame(self) end)
      end
    end
  end
  if not tooltipUnitHooked then
    tooltipUnitHooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
      safe(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tt)
        if tt == GameTooltip then enhanceUnitTooltip(tt) end
      end)
    elseif GameTooltip and GameTooltip.HookScript then
      safe(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(self) enhanceUnitTooltip(self) end)
    end
  end
  if not tooltipAnchorHooked and hooksecurefunc and type(GameTooltip_SetDefaultAnchor) == "function" then
    tooltipAnchorHooked = true
    safe(hooksecurefunc, "GameTooltip_SetDefaultAnchor", function(tt, parent)
      local cfg = store()
      if cfg.enabled and cfg.styleTooltips and cfg.tooltipAtCursor and tt and tt.SetOwner then
        safe(tt.SetOwner, tt, parent or UIParent, "ANCHOR_CURSOR")
      end
    end)
  end
  if c.enabled and c.styleTooltips then
    for i = 1, #TOOLTIP_NAMES do skinTooltipFrame(_G[TOOLTIP_NAMES[i]]) end
  end
end

------------------------------------------------------------------------------
-- 6. Hide Duplicate Blizzard XP Bar
------------------------------------------------------------------------------
local XP_BAR_NAMES = {
  "StatusTrackingBarManager",
  "MainStatusTrackingBarContainer",
  "MainMenuExpBar",
}

local function applyXpBar()
  local c = store()
  local hide = c.enabled and c.hideXpBar
  for i = 1, #XP_BAR_NAMES do
    local f = _G[XP_BAR_NAMES[i]]
    if type(f) == "table" and f.SetAlpha then
      safe(f.SetAlpha, f, hide and 0 or 1)
    end
  end
end

------------------------------------------------------------------------------
-- 7. Obsidian & Gold Unit Frames (Player, Target, Target-of-Target, Pet)
-- Zero-taint overlay pattern: Blizzard's secure frames keep all clicks,
-- right-click menus, Edit Mode positions, and combat show/hide; our mouse-off
-- Obsidian & Gold overlay ignores parent alpha while Blizzard's stock art
-- fades to alpha 0. Secret-value safe for WoW: Forever 1.60.1.
------------------------------------------------------------------------------
local POWER_COLORS = {
  [0] = { 0.24, 0.56, 0.96 }, -- Mana
  [1] = { 0.90, 0.28, 0.28 }, -- Rage
  [2] = { 0.95, 0.62, 0.24 }, -- Focus
  [3] = { 0.96, 0.84, 0.24 }, -- Energy
  [6] = { 0.26, 0.80, 0.96 }, -- Runic Power
}

local REACTION_COLORS = {
  [1] = { 0.88, 0.24, 0.24 }, -- Hated
  [2] = { 0.88, 0.24, 0.24 }, -- Hostile
  [3] = { 0.90, 0.48, 0.24 }, -- Unfriendly
  [4] = { 0.92, 0.78, 0.24 }, -- Neutral
  [5] = { 0.28, 0.78, 0.42 }, -- Friendly
  [6] = { 0.28, 0.78, 0.42 },
  [7] = { 0.28, 0.78, 0.42 },
  [8] = { 0.28, 0.78, 0.42 },
}

local UNIT_SPECS = {
  { unit = "player",       frame = "PlayerFrame",    w = 216, h = 52, hpH = 20, pwH = 12, compact = false, portraitSize = 44, portraitSide = "LEFT"  },
  { unit = "target",       frame = "TargetFrame",    w = 216, h = 52, hpH = 20, pwH = 12, compact = false, portraitSize = 44, portraitSide = "RIGHT" },
  { unit = "pet",          frame = "PetFrame",       w = 156, h = 46, hpH = 15, pwH = 12, compact = true,  fullBarText = true, portraitSize = 38, portraitSide = "LEFT"  },
  { unit = "targettarget", frame = "TargetFrameToT", w = 132, h = 30, hpH = 13, pwH = 0,  compact = true,  portraitSize = 0,  portraitSide = nil     },
}

local unitOverlays = {} -- [unit] = overlayFrame
local unitFramesActive = false
local updateUnitOverlay
local playerCostState = { active = false, castGUID = nil, spellID = nil, cost = 0, powerType = nil }

local function getSpellPowerCostForType(spellID, pType)
  if spellID == nil or not readable(spellID) then return 0 end
  local costs = nil
  if C_Spell and C_Spell.GetSpellPowerCost then
    costs = safe(C_Spell.GetSpellPowerCost, spellID)
  elseif GetSpellPowerCost then
    costs = safe(GetSpellPowerCost, spellID)
  end
  if type(costs) ~= "table" then return 0 end
  for i = 1, #costs do
    local entry = costs[i]
    if type(entry) == "table" and entry.type == pType then
      local req = entry.requiredAuraID
      if req == nil or req == 0 or entry.hasRequiredAura then
        local c = entry.cost
        if c ~= nil then
          if readable(c) then
            if type(c) == "number" and c > 0 then return c end
          else
            return c
          end
        end
      end
    end
  end
  return 0
end

local function syncPlayerCostBarWidth(ov)
  if not ov or not ov.pwBar or not ov.pwCostBar then return end
  local w = ov.pwBar.GetWidth and safe(ov.pwBar.GetWidth, ov.pwBar)
  if type(w) ~= "number" or not readable(w) or w <= 0 then
    local spec = ov.spec
    local totalW = spec and spec.w or 216
    local mode = store().ufPortrait or "off"
    if spec and spec.portraitSize and spec.portraitSize > 0 and (mode == "2d" or mode == "3d") then
      totalW = spec.w + spec.portraitSize - 4
    end
    w = totalW - (ov.contentLeft or 3) - (ov.contentRight or 3)
  end
  if w > 0 then
    safe(ov.pwCostBar.SetWidth, ov.pwCostBar, w)
  end
end

local function hidePlayerPowerCost()
  playerCostState.active = false
  playerCostState.castGUID = nil
  playerCostState.spellID = nil
  playerCostState.cost = 0
  playerCostState.powerType = nil
  local ov = unitOverlays.player
  if ov and ov.pwCostBar and ov.pwCostBar.Hide then
    safe(ov.pwCostBar.Hide, ov.pwCostBar)
  end
end

local function refreshPlayerPowerCost(ov, pType, pwMax)
  ov = ov or unitOverlays.player
  if not ov or not ov.pwCostBar then return end
  if not (unitFramesActive and playerCostState.active) then
    if ov.pwCostBar.Hide then safe(ov.pwCostBar.Hide, ov.pwCostBar) end
    return
  end
  if pType == nil then
    pType = UnitPowerType and safe(UnitPowerType, "player")
    if not readable(pType) or type(pType) ~= "number" then pType = 0 end
  end
  local cost = getSpellPowerCostForType(playerCostState.spellID, pType)
  playerCostState.cost = cost
  playerCostState.powerType = pType
  local hasCost = (cost ~= nil) and (not readable(cost) or (type(cost) == "number" and cost > 0))
  if not hasCost then
    if ov.pwCostBar.Hide then safe(ov.pwCostBar.Hide, ov.pwCostBar) end
    return
  end
  if pwMax == nil then
    pwMax = UnitPowerMax and safe(UnitPowerMax, "player", pType)
  end
  if pwMax == nil then
    if ov.pwCostBar.Hide then safe(ov.pwCostBar.Hide, ov.pwCostBar) end
    return
  end
  syncPlayerCostBarWidth(ov)
  safe(ov.pwCostBar.SetMinMaxValues, ov.pwCostBar, 0, pwMax)
  safe(ov.pwCostBar.SetValue, ov.pwCostBar, cost)
  if ov.pwCostBar.Show then safe(ov.pwCostBar.Show, ov.pwCostBar) end
end

local function startPlayerPowerCost(castGUID, spellID)
  if not unitFramesActive then hidePlayerPowerCost(); return end
  if spellID == nil and UnitCastingInfo then
    local name, _, _, _, _, _, cID, _, sID = safe(UnitCastingInfo, "player")
    if not name then hidePlayerPowerCost(); return end
    if castGUID == nil then castGUID = cID end
    spellID = sID
  end
  if spellID == nil or not readable(spellID) then
    hidePlayerPowerCost()
    return
  end
  playerCostState.active = true
  playerCostState.castGUID = castGUID
  playerCostState.spellID = spellID
  refreshPlayerPowerCost(unitOverlays.player)
end

local function stopPlayerPowerCost(castGUID)
  if not playerCostState.active then return end
  if castGUID ~= nil and playerCostState.castGUID ~= nil and readable(castGUID, playerCostState.castGUID) and castGUID ~= playerCostState.castGUID then
    return
  end
  hidePlayerPowerCost()
end

local function getToTFrame()
  local f = _G.TargetFrameToT
  if type(f) == "table" then return f end
  local tf = _G.TargetFrame
  if type(tf) == "table" and type(tf.totFrame) == "table" then return tf.totFrame end
  return nil
end

local function getBlizzUnitFrame(spec)
  if spec.unit == "targettarget" then return getToTFrame() end
  local f = _G[spec.frame]
  if type(f) == "table" then return f end
  return nil
end

local function isBlizzToTEnabled()
  if C_CVar and C_CVar.GetCVarBool then
    local v = safe(C_CVar.GetCVarBool, "showTargetOfTarget")
    if type(v) == "boolean" then return v end
  end
  if GetCVar then
    local v = safe(GetCVar, "showTargetOfTarget")
    if v ~= nil then return tostring(v) == "1" end
  end
  return false
end

local totOrigCVar = nil

local function setBlizzToTEnabled(enable, silent)
  if inCombat() then
    pendingCombatApply = true
    if not silent then say("Leave combat before toggling Target-of-Target.") end
    return false
  end
  local val = enable and "1" or "0"
  if C_CVar and C_CVar.SetCVar then
    safe(C_CVar.SetCVar, "showTargetOfTarget", val)
  elseif SetCVar then
    safe(SetCVar, "showTargetOfTarget", val)
  end
  local tf = _G.TargetFrame
  if type(tf) == "table" and type(tf.Update) == "function" then
    safe(tf.Update, tf)
  end
  local tot = getToTFrame()
  if type(tot) == "table" then
    if type(tot.Update) == "function" then
      safe(tot.Update, tot)
    elseif type(_G.TargetofTarget_Update) == "function" then
      safe(_G.TargetofTarget_Update, tot)
    end
  end
  if updateUnitOverlay then updateUnitOverlay("targettarget") end
  return true
end

local function syncToTCVar()
  local c = store()
  local wantHUD = c.enabled and c.unitFrames
  if wantHUD then
    local wantToT = c.showToT ~= false
    local cur = isBlizzToTEnabled()
    if cur ~= wantToT then
      if totOrigCVar == nil then totOrigCVar = cur end
      setBlizzToTEnabled(wantToT, true)
    end
  elseif totOrigCVar ~= nil then
    if inCombat() then
      pendingCombatApply = true
    else
      local restore = totOrigCVar
      totOrigCVar = nil
      setBlizzToTEnabled(restore, true)
    end
  end
end

local function formatExactNum(n)
  local s = tostring(math.floor(n + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return out:gsub("^,", "")
end

local function formatPlainUnitNum(n, style)
  if style == "exact" then return formatExactNum(n) end
  if n >= 1000000 then return string.format("%.1fm", n / 1000000) end
  if n >= 1000 then return string.format("%.1fk", n / 1000) end
  return tostring(math.floor(n + 0.5))
end

local function formatSecretUnitNum(val, style)
  if val == nil then return nil end
  if style == "exact" and BreakUpLargeNumbers then
    local ok, s = pcall(BreakUpLargeNumbers, val)
    if ok and s ~= nil then return s end
  end
  if AbbreviateNumbers then
    local ok, s = pcall(AbbreviateNumbers, val)
    if ok and s ~= nil then return s end
  end
  return val
end

local function setUnitBarText(fs, cur, maxVal, pct, compact, mode, style)
  if not fs then return end
  mode = mode or "both"
  style = style or "exact"
  if mode == "off" then safe(fs.SetText, fs, ""); return end
  if readable(maxVal) and type(maxVal) == "number" and maxVal <= 0 then
    safe(fs.SetText, fs, "")
    return
  end
  if readable(cur, maxVal) and type(cur) == "number" and type(maxVal) == "number" and maxVal > 0 then
    local p = math.floor((cur / maxVal) * 100 + 0.5)
    if compact then
      safe(fs.SetText, fs, p .. "%")
    elseif mode == "both" then
      safe(fs.SetText, fs, formatPlainUnitNum(cur, style) .. " · " .. p .. "%")
    elseif mode == "curmax" then
      safe(fs.SetText, fs, formatPlainUnitNum(cur, style) .. " / " .. formatPlainUnitNum(maxVal, style))
    elseif mode == "pct" then
      safe(fs.SetText, fs, p .. "%")
    else
      safe(fs.SetText, fs, formatPlainUnitNum(cur, style))
    end
    return
  end
  -- Secret-value path (Forever 1.60.1): never do Lua math
  local curDisp = formatSecretUnitNum(cur, style)
  local maxDisp = (mode == "curmax") and formatSecretUnitNum(maxVal, style) or nil
  if compact or mode == "pct" then
    if pct ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%.0f%%", pct) then return end
    if curDisp ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return end
  elseif mode == "curmax" then
    if curDisp ~= nil and maxDisp ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s / %s", curDisp, maxDisp) then return end
    if curDisp ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return end
  elseif mode == "cur" then
    if curDisp ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return end
  else
    if curDisp ~= nil and pct ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s · %.0f%%", curDisp, pct) then return end
    if pct ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%.0f%%", pct) then return end
    if curDisp ~= nil and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, "%s", curDisp) then return end
  end
  safe(fs.SetText, fs, "")
end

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

local function getUnitClassFile(unit)
  if unit ~= "player" and not safe(UnitIsPlayer, unit) then return nil end
  local _, cf = safe(UnitClass, unit)
  if type(cf) == "string" and readable(cf) then return cf end
  return nil
end

local function getClassColor(classFile)
  if classFile == nil then return nil end
  if C_ClassColor and C_ClassColor.GetClassColor then
    local col = safe(C_ClassColor.GetClassColor, classFile)
    if col and col.r ~= nil then return col.r, col.g, col.b end
  end
  if not readable(classFile) then return nil end
  local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if cc and cc.r then return cc.r, cc.g, cc.b end
  return nil
end

local function getUnitHealthColor(unit)
  if UnitIsDeadOrGhost and safe(UnitIsDeadOrGhost, unit) then
    return 0.42, 0.44, 0.48
  end
  if unit == "player" or safe(UnitIsPlayer, unit) then
    local _, cf = safe(UnitClass, unit)
    if cf ~= nil then
      local r, g, b = getClassColor(cf)
      if r ~= nil then return r, g, b end
    end
  end
  if unit == "pet" then
    return 0.28, 0.78, 0.46
  end
  if UnitReaction then
    local r = safe(UnitReaction, unit, "player")
    local rc = r and readable(r) and REACTION_COLORS[r]
    if rc then return rc[1], rc[2], rc[3] end
  end
  return 0.30, 0.77, 0.42
end

local function getUnitBadge(unit)
  if unit == "player" then
    if combatActive or inCombat() then return "|cfff07066!|r" end
    if IsResting and safe(IsResting) then return "|cff5c9cf5zZ|r" end
    local lvl = UnitLevel and safe(UnitLevel, "player")
    if lvl and readable(lvl) and type(lvl) == "number" then return "|cffe0a940" .. lvl .. "|r" end
    return ""
  end
  local lvl = UnitLevel and safe(UnitLevel, unit)
  local cls = UnitClassification and safe(UnitClassification, unit)
  local lvlStr = "??"
  if lvl and readable(lvl) and type(lvl) == "number" and lvl > 0 then
    lvlStr = tostring(lvl)
  end
  local suf = ""
  if readable(cls) then
    if cls == "worldboss" then lvlStr = "??"; suf = "B"
    elseif cls == "elite" then suf = "+"
    elseif cls == "rareelite" then suf = "R+"
    elseif cls == "rare" then suf = "R" end
  end
  return "|cffe0a940" .. lvlStr .. suf .. "|r"
end

local PVP_STYLES = {
  ffa = {
    atlas = "UI-HUD-UnitFrame-Player-PVP-FFAIcon",
    tex = "Interface\\TargetingFrame\\UI-PVP-FFA",
    border = { 0.95, 0.52, 0.18, 0.95 },
    label = "|cffffa040FFA|r",
  },
  Horde = {
    atlas = "UI-HUD-UnitFrame-Player-PVP-HordeIcon",
    tex = "Interface\\TargetingFrame\\UI-PVP-Horde",
    border = { 0.84, 0.24, 0.24, 0.95 },
    label = "|cfff06860PVP|r",
  },
  Alliance = {
    atlas = "UI-HUD-UnitFrame-Player-PVP-AllianceIcon",
    tex = "Interface\\TargetingFrame\\UI-PVP-Alliance",
    border = { 0.30, 0.58, 0.96, 0.95 },
    label = "|cff68a8ffPVP|r",
  },
  neutral = {
    atlas = "UI-HUD-UnitFrame-Player-PVP-FFAIcon",
    tex = "Interface\\TargetingFrame\\UI-PVP-FFA",
    border = { 0.88, 0.28, 0.26, 0.95 },
    label = "|cfff07066PVP|r",
  },
}

local function getPlayerPvPState()
  local isFFA = UnitIsPVPFreeForAll and safe(UnitIsPVPFreeForAll, "player")
  if not readable(isFFA) then isFFA = false end
  local isPvP = UnitIsPVP and safe(UnitIsPVP, "player")
  if not readable(isPvP) then isPvP = false end
  if not (isPvP or isFFA) then
    return false, nil, nil
  end
  local kind
  if isFFA then
    kind = "ffa"
  else
    local fac = UnitFactionGroup and safe(UnitFactionGroup, "player")
    if readable(fac) and (fac == "Horde" or fac == "Alliance") then
      kind = fac
    else
      kind = "neutral"
    end
  end
  local running = nil
  if IsPVPTimerRunning then
    local r = safe(IsPVPTimerRunning)
    if readable(r) and type(r) == "boolean" then running = r end
  end
  local ms = GetPVPTimer and safe(GetPVPTimer)
  local validTime = readable(ms) and type(ms) == "number" and ms > 0 and ms < 301000
  local timerSecs = nil
  if (running == nil and validTime) or (running == true and validTime) then
    timerSecs = math.ceil(ms / 1000)
    if timerSecs < 1 then timerSecs = 1 end
  end
  return true, kind, timerSecs
end

local function applyPvPIcon(tex, style)
  if not tex or not style then return end
  if style.atlas and tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo then
    local info = safe(C_Texture.GetAtlasInfo, style.atlas)
    if type(info) == "table" then
      safe(tex.SetAtlas, tex, style.atlas, false)
      return
    end
  end
  if tex.SetTexture then safe(tex.SetTexture, tex, style.tex) end
  if tex.SetTexCoord then safe(tex.SetTexCoord, tex, 0.08, 0.58, 0.04, 0.58) end
end

local function formatPvPTimer(secs)
  local m = math.floor(secs / 60)
  local s = secs % 60
  return string.format("%d:%02d", m, s)
end

local function updatePlayerPvP(ov)
  if not ov or not ov.pvpTag then return false, nil end
  local tagged, kind, timerSecs = getPlayerPvPState()
  if not tagged then
    ov.pvpTimerRunning = false
    if ov.pvpTag.Hide then safe(ov.pvpTag.Hide, ov.pvpTag) end
    return false, nil
  end
  local style = PVP_STYLES[kind] or PVP_STYLES.neutral
  if ov.pvpIconKind ~= kind then
    ov.pvpIconKind = kind
    applyPvPIcon(ov.pvpIcon, style)
    if ov.pvpTag.SetBackdropBorderColor then
      local b = style.border
      safe(ov.pvpTag.SetBackdropBorderColor, ov.pvpTag, b[1], b[2], b[3], b[4])
    end
  end
  local text = style.label
  if timerSecs then
    text = text .. " |cfff0e8d8" .. formatPvPTimer(timerSecs) .. "|r"
    ov.pvpTimerRunning = true
  else
    ov.pvpTimerRunning = false
  end
  if ov.pvpText and ov.pvpText.SetText then
    safe(ov.pvpText.SetText, ov.pvpText, text)
  end
  local w = timerSecs and 72 or 44
  if ov.pvpText and ov.pvpText.GetStringWidth then
    local sw = safe(ov.pvpText.GetStringWidth, ov.pvpText)
    if readable(sw) and type(sw) == "number" and sw > 0 then
      w = math.max(38, math.floor(sw + 0.5) + 23)
    end
  end
  if ov.pvpTag.SetWidth then safe(ov.pvpTag.SetWidth, ov.pvpTag, w) end
  if ov.pvpTag.Show then safe(ov.pvpTag.Show, ov.pvpTag) end
  return true, style
end

local LEADER_ATLAS = "UI-HUD-UnitFrame-Player-Group-LeaderIcon"
local LEADER_TEX = "Interface\\GroupFrame\\UI-Group-LeaderIcon"

local function isUnitGroupLeader(unit)
  if UnitIsGroupLeader then
    local v = safe(UnitIsGroupLeader, unit)
    if readable(v) and v == true then return true end
  end
  if unit == "player" and IsPartyLeader then
    local v = safe(IsPartyLeader)
    if readable(v) and v == true then return true end
  end
  return false
end

local function applyLeaderIcon(tex)
  if not tex then return end
  if tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo then
    local info = safe(C_Texture.GetAtlasInfo, LEADER_ATLAS)
    if type(info) == "table" then
      safe(tex.SetSize, tex, 14, 10)
      safe(tex.SetAtlas, tex, LEADER_ATLAS, false)
      return
    end
  end
  safe(tex.SetSize, tex, 14, 14)
  if tex.SetTexture then safe(tex.SetTexture, tex, LEADER_TEX) end
end

local function updateUnitLeader(ov, unit)
  if not ov or not ov.leaderTag then return false end
  if isUnitGroupLeader(unit) then
    if not ov.leaderIconApplied then
      applyLeaderIcon(ov.leaderIcon)
      ov.leaderIconApplied = true
    end
    if ov.leaderTag.Show then safe(ov.leaderTag.Show, ov.leaderTag) end
    return true
  end
  if ov.leaderTag.Hide then safe(ov.leaderTag.Hide, ov.leaderTag) end
  return false
end

local updateUnitPortrait

local function ensurePortraitModel(ov)
  if ov.portraitModel then return ov.portraitModel end
  if not ov.portraitBox then return nil end
  local ok, m = pcall(CreateFrame, "PlayerModel", nil, ov.portraitBox)
  if not ok or type(m) ~= "table" then return nil end
  safe(m.SetPoint, m, "TOPLEFT", ov.portraitBox, "TOPLEFT", 1, -1)
  safe(m.SetPoint, m, "BOTTOMRIGHT", ov.portraitBox, "BOTTOMRIGHT", -1, 1)
  if m.EnableMouse then safe(m.EnableMouse, m, false) end
  if m.SetIgnoreParentAlpha then safe(m.SetIgnoreParentAlpha, m, true) end
  if m.HookScript then
    safe(m.HookScript, m, "OnShow", function()
      if unitFramesActive and store().ufPortrait == "3d" and ov.spec then
        updateUnitPortrait(ov.spec.unit)
      end
    end)
  end
  safe(m.Hide, m)
  ov.portraitModel = m
  return m
end

local function layoutUnitOverlay(ov)
  if not ov or not ov.spec then return end
  local spec = ov.spec
  local c = store()
  local mode = c.ufPortrait or "off"
  local wantPortrait = (spec.portraitSize and spec.portraitSize > 0) and (mode == "2d" or mode == "3d")
  local contentLeft, contentRight = 3, 3

  if wantPortrait and ov.portraitBox then
    local w = spec.w + spec.portraitSize - 4
    safe(ov.SetSize, ov, w, spec.h)
    local pPad = spec.portraitSize + 8
    if spec.portraitSide == "RIGHT" then
      contentRight = pPad
    else
      contentLeft = pPad
    end
    safe(ov.portraitBox.Show, ov.portraitBox)
  else
    safe(ov.SetSize, ov, spec.w, spec.h)
    if ov.portraitBox and ov.portraitBox.Hide then safe(ov.portraitBox.Hide, ov.portraitBox) end
    if ov.portraitModel and ov.portraitModel.Hide then safe(ov.portraitModel.Hide, ov.portraitModel) end
    ov.portraitActiveMode = "off"
  end

  ov.contentLeft = contentLeft
  ov.contentRight = contentRight

  local hpTop = spec.compact and -14 or -15
  if ov.hpBar then
    safe(ov.hpBar.ClearAllPoints, ov.hpBar)
    safe(ov.hpBar.SetPoint, ov.hpBar, "TOPLEFT", ov, "TOPLEFT", contentLeft, hpTop)
    safe(ov.hpBar.SetPoint, ov.hpBar, "TOPRIGHT", ov, "TOPRIGHT", -contentRight, hpTop)
  end
  if ov.classIcon then
    safe(ov.classIcon.ClearAllPoints, ov.classIcon)
    safe(ov.classIcon.SetPoint, ov.classIcon, "TOPLEFT", ov, "TOPLEFT", contentLeft + 1, -2)
  end
  if ov.badgeText then
    safe(ov.badgeText.ClearAllPoints, ov.badgeText)
    safe(ov.badgeText.SetPoint, ov.badgeText, "TOPRIGHT", ov, "TOPRIGHT", -(contentRight + 2), -3)
  end
  if ov.nameText then
    local showIcon = ov.classIcon and ov.classIcon.IsShown and safe(ov.classIcon.IsShown, ov.classIcon)
    safe(ov.nameText.ClearAllPoints, ov.nameText)
    safe(ov.nameText.SetPoint, ov.nameText, "TOPLEFT", ov, "TOPLEFT", contentLeft + (showIcon and 16 or 2), -3)
    safe(ov.nameText.SetPoint, ov.nameText, "TOPRIGHT", ov, "TOPRIGHT", -(contentRight + (spec.compact and 2 or 31)), -3)
  end
  syncPlayerCostBarWidth(ov)
end

updateUnitPortrait = function(unit)
  local c = store()
  if not (c.enabled and c.unitFrames) then return end
  local ov = unitOverlays[unit]
  if not ov or not ov.portraitBox then return end
  local mode = c.ufPortrait or "off"
  if mode ~= "2d" and mode ~= "3d" then
    if ov.portraitBox.Hide then safe(ov.portraitBox.Hide, ov.portraitBox) end
    if ov.portraitModel and ov.portraitModel.Hide then safe(ov.portraitModel.Hide, ov.portraitModel) end
    ov.portraitActiveMode = "off"
    return
  end
  if not (UnitExists and safe(UnitExists, unit)) then return end

  if ov.portraitBox.Show then safe(ov.portraitBox.Show, ov.portraitBox) end
  if SetPortraitTexture and ov.portraitTex then
    safe(SetPortraitTexture, ov.portraitTex, unit)
  end

  if mode == "3d" then
    local visible = true
    if UnitIsVisible and not safe(UnitIsVisible, unit) then visible = false end
    if UnitIsConnected then
      local conn = safe(UnitIsConnected, unit)
      if conn == false then visible = false end
    end
    if visible then
      local m = ensurePortraitModel(ov)
      if m then
        if ov.portraitTex and ov.portraitTex.Hide then safe(ov.portraitTex.Hide, ov.portraitTex) end
        if m.Show then safe(m.Show, m) end
        if m.ClearModel then safe(m.ClearModel, m) end
        if m.SetUnit then safe(m.SetUnit, m, unit) end
        if m.SetPortraitZoom then safe(m.SetPortraitZoom, m, 1) end
        if m.SetFacing then safe(m.SetFacing, m, 0) end
        ov.portraitActiveMode = "3d"
        return
      end
    end
    if ov.portraitModel and ov.portraitModel.Hide then safe(ov.portraitModel.Hide, ov.portraitModel) end
    if ov.portraitTex and ov.portraitTex.Show then safe(ov.portraitTex.Show, ov.portraitTex) end
    ov.portraitActiveMode = "2d-fallback"
  else
    if ov.portraitModel and ov.portraitModel.Hide then safe(ov.portraitModel.Hide, ov.portraitModel) end
    if ov.portraitTex and ov.portraitTex.Show then safe(ov.portraitTex.Show, ov.portraitTex) end
    ov.portraitActiveMode = "2d"
  end
end

local function updateAllUnitPortraits()
  for i = 1, #UNIT_SPECS do
    updateUnitPortrait(UNIT_SPECS[i].unit)
  end
end

local function ensureUnitOverlay(spec)
  local ov = unitOverlays[spec.unit]
  if ov then return ov end
  local parent = getBlizzUnitFrame(spec)
  if type(parent) ~= "table" then return nil end
  local T = theme()

  ov = CreateFrame("Frame", "ForeverLedgerUF_" .. spec.unit, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  safe(ov.SetSize, ov, spec.w, spec.h)
  safe(ov.SetPoint, ov, "CENTER", parent, "CENTER", 0, 0)
  if ov.EnableMouse then safe(ov.EnableMouse, ov, false) end
  if ov.SetIgnoreParentAlpha then safe(ov.SetIgnoreParentAlpha, ov, true) end
  setBackdropSafe(ov, T.bg, spec.unit == "target" and T.borderGold or T.border)

  -- Optional square portrait inset (left on Player/Pet, right on Target)
  if spec.portraitSize and spec.portraitSize > 0 then
    local pBox = CreateFrame("Frame", nil, ov, BackdropTemplateMixin and "BackdropTemplate" or nil)
    safe(pBox.SetSize, pBox, spec.portraitSize, spec.portraitSize)
    if spec.portraitSide == "RIGHT" then
      safe(pBox.SetPoint, pBox, "RIGHT", ov, "RIGHT", -4, 0)
    else
      safe(pBox.SetPoint, pBox, "LEFT", ov, "LEFT", 4, 0)
    end
    if pBox.EnableMouse then safe(pBox.EnableMouse, pBox, false) end
    if pBox.SetIgnoreParentAlpha then safe(pBox.SetIgnoreParentAlpha, pBox, true) end
    setBackdropSafe(pBox, { 0.04, 0.05, 0.07, 0.96 }, spec.unit == "target" and T.borderGold or T.border)

    local pTex = pBox:CreateTexture(nil, "ARTWORK")
    safe(pTex.SetPoint, pTex, "TOPLEFT", pBox, "TOPLEFT", 1, -1)
    safe(pTex.SetPoint, pTex, "BOTTOMRIGHT", pBox, "BOTTOMRIGHT", -1, 1)
    if pTex.SetTexCoord then safe(pTex.SetTexCoord, pTex, 0.14, 0.86, 0.14, 0.86) end
    safe(pBox.Hide, pBox)
    ov.portraitBox = pBox
    ov.portraitTex = pTex
    ov.portraitActiveMode = "off"
  end

  -- Top name / level strip (with optional class crest icon on player & target)
  if not spec.compact then
    local cIcon = ov:CreateTexture(nil, "OVERLAY")
    safe(cIcon.SetSize, cIcon, 12, 12)
    safe(cIcon.SetPoint, cIcon, "TOPLEFT", ov, "TOPLEFT", 4, -2)
    safe(cIcon.Hide, cIcon)
    ov.classIcon = cIcon
  end

  local nameFS = ov:CreateFontString(nil, "OVERLAY", spec.compact and "GameFontHighlightSmall" or "GameFontNormalSmall")
  safe(nameFS.SetPoint, nameFS, "TOPLEFT", ov, "TOPLEFT", 5, -3)
  safe(nameFS.SetPoint, nameFS, "TOPRIGHT", ov, "TOPRIGHT", spec.compact and -5 or -34, -3)
  if nameFS.SetJustifyH then safe(nameFS.SetJustifyH, nameFS, "LEFT") end
  if nameFS.SetWordWrap then safe(nameFS.SetWordWrap, nameFS, false) end
  ov.nameText = nameFS

  if not spec.compact then
    local badgeFS = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    safe(badgeFS.SetPoint, badgeFS, "TOPRIGHT", ov, "TOPRIGHT", -5, -3)
    if badgeFS.SetJustifyH then safe(badgeFS.SetJustifyH, badgeFS, "RIGHT") end
    ov.badgeText = badgeFS
  end

  if spec.unit == "player" or spec.unit == "target" then
    local leaderTag = CreateFrame("Frame", "ForeverLedgerUF_" .. spec.unit .. "Leader", ov, BackdropTemplateMixin and "BackdropTemplate" or nil)
    safe(leaderTag.SetSize, leaderTag, 20, 16)
    if spec.unit == "target" then
      safe(leaderTag.SetPoint, leaderTag, "BOTTOMRIGHT", ov, "TOPRIGHT", 0, 2)
    else
      safe(leaderTag.SetPoint, leaderTag, "BOTTOMLEFT", ov, "TOPLEFT", 0, 2)
    end
    if leaderTag.EnableMouse then safe(leaderTag.EnableMouse, leaderTag, false) end
    local ovLvl = (ov.GetFrameLevel and safe(ov.GetFrameLevel, ov)) or 1
    if type(ovLvl) == "number" and leaderTag.SetFrameLevel then
      safe(leaderTag.SetFrameLevel, leaderTag, ovLvl + 2)
    end
    setBackdropSafe(leaderTag, T.bg, T.borderGold)

    local leaderIcon = leaderTag:CreateTexture(nil, "OVERLAY")
    safe(leaderIcon.SetSize, leaderIcon, 14, 14)
    safe(leaderIcon.SetPoint, leaderIcon, "CENTER", leaderTag, "CENTER", 0, 0)
    safe(leaderTag.Hide, leaderTag)
    ov.leaderTag = leaderTag
    ov.leaderIcon = leaderIcon
    ov.leaderIconApplied = false
  end

  if spec.unit == "player" then
    local pvpTag = CreateFrame("Frame", "ForeverLedgerUF_playerPvP", ov, BackdropTemplateMixin and "BackdropTemplate" or nil)
    safe(pvpTag.SetSize, pvpTag, 44, 16)
    safe(pvpTag.SetPoint, pvpTag, "BOTTOMRIGHT", ov, "TOPRIGHT", 0, 2)
    if pvpTag.EnableMouse then safe(pvpTag.EnableMouse, pvpTag, false) end
    local ovLvl = (ov.GetFrameLevel and safe(ov.GetFrameLevel, ov)) or 1
    if type(ovLvl) == "number" and pvpTag.SetFrameLevel then
      safe(pvpTag.SetFrameLevel, pvpTag, ovLvl + 2)
    end
    setBackdropSafe(pvpTag, T.bg, PVP_STYLES.Horde.border)

    local pvpIcon = pvpTag:CreateTexture(nil, "OVERLAY")
    safe(pvpIcon.SetSize, pvpIcon, 12, 12)
    safe(pvpIcon.SetPoint, pvpIcon, "LEFT", pvpTag, "LEFT", 3, 0)

    local pvpFS = pvpTag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    safe(pvpFS.SetPoint, pvpFS, "LEFT", pvpIcon, "RIGHT", 3, 0)
    if pvpFS.SetJustifyH then safe(pvpFS.SetJustifyH, pvpFS, "LEFT") end
    if pvpFS.SetWordWrap then safe(pvpFS.SetWordWrap, pvpFS, false) end

    local pvpAcc = 0
    if pvpTag.SetScript then
      safe(pvpTag.SetScript, pvpTag, "OnUpdate", function(_, elapsed)
        if not unitFramesActive or not ov.pvpTimerRunning then return end
        pvpAcc = pvpAcc + (elapsed or 0)
        if pvpAcc < 0.5 then return end
        pvpAcc = 0
        if updateUnitOverlay then updateUnitOverlay("player") end
      end)
    end
    safe(pvpTag.Hide, pvpTag)
    ov.pvpTag = pvpTag
    ov.pvpIcon = pvpIcon
    ov.pvpText = pvpFS
    ov.pvpTimerRunning = false
  end

  -- Health bar
  local hpTop = spec.compact and -14 or -15
  local hp = CreateFrame("StatusBar", nil, ov)
  safe(hp.SetStatusBarTexture, hp, "Interface\\Buttons\\WHITE8X8")
  safe(hp.SetPoint, hp, "TOPLEFT", ov, "TOPLEFT", 3, hpTop)
  safe(hp.SetPoint, hp, "TOPRIGHT", ov, "TOPRIGHT", -3, hpTop)
  safe(hp.SetHeight, hp, spec.hpH)
  local hpBg = hp:CreateTexture(nil, "BACKGROUND")
  safe(hpBg.SetAllPoints, hpBg, hp)
  safe(hpBg.SetColorTexture, hpBg, 0.04, 0.05, 0.07, 0.92)
  local hpFS = hp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safe(hpFS.SetPoint, hpFS, "LEFT", hp, "LEFT", 4, 0)
  safe(hpFS.SetPoint, hpFS, "RIGHT", hp, "RIGHT", -4, 0)
  if hpFS.SetJustifyH then safe(hpFS.SetJustifyH, hpFS, "RIGHT") end
  if hpFS.SetWordWrap then safe(hpFS.SetWordWrap, hpFS, false) end
  ov.hpBar = hp
  ov.hpText = hpFS

  -- Resource bar (if pwH > 0)
  if spec.pwH > 0 then
    local pw = CreateFrame("StatusBar", nil, ov)
    safe(pw.SetStatusBarTexture, pw, "Interface\\Buttons\\WHITE8X8")
    safe(pw.SetPoint, pw, "TOPLEFT", hp, "BOTTOMLEFT", 0, -2)
    safe(pw.SetPoint, pw, "TOPRIGHT", hp, "BOTTOMRIGHT", 0, -2)
    safe(pw.SetHeight, pw, spec.pwH)
    local pwBg = pw:CreateTexture(nil, "BACKGROUND")
    safe(pwBg.SetAllPoints, pwBg, pw)
    safe(pwBg.SetColorTexture, pwBg, 0.03, 0.04, 0.06, 0.92)
    local pwTextParent = pw
    if spec.unit == "player" then
      if pw.SetClipsChildren then safe(pw.SetClipsChildren, pw, true) end
      local costBar = CreateFrame("StatusBar", nil, pw)
      safe(costBar.SetStatusBarTexture, costBar, "Interface\\Buttons\\WHITE8X8")
      safe(costBar.SetStatusBarColor, costBar, 0.02, 0.04, 0.10, 0.62)
      if costBar.SetReverseFill then safe(costBar.SetReverseFill, costBar, true) end
      if costBar.EnableMouse then safe(costBar.EnableMouse, costBar, false) end
      local pwFill = pw.GetStatusBarTexture and safe(pw.GetStatusBarTexture, pw)
      local anchorTarget = (type(pwFill) == "table") and pwFill or pw
      safe(costBar.SetPoint, costBar, "TOPRIGHT", anchorTarget, "TOPRIGHT", 0, 0)
      safe(costBar.SetPoint, costBar, "BOTTOMRIGHT", anchorTarget, "BOTTOMRIGHT", 0, 0)
      safe(costBar.SetWidth, costBar, spec.w - 6)
      local costFill = costBar.GetStatusBarTexture and safe(costBar.GetStatusBarTexture, costBar)
      if type(costFill) == "table" then
        local edge = costBar:CreateTexture(nil, "OVERLAY")
        safe(edge.SetWidth, edge, 1)
        safe(edge.SetPoint, edge, "TOPLEFT", costFill, "TOPLEFT", 0, 0)
        safe(edge.SetPoint, edge, "BOTTOMLEFT", costFill, "BOTTOMLEFT", 0, 0)
        safe(edge.SetColorTexture, edge, 0.72, 0.88, 1.0, 0.75)
        ov.pwCostEdge = edge
      end
      safe(costBar.Hide, costBar)
      ov.pwCostBar = costBar

      local textLayer = CreateFrame("Frame", nil, pw)
      safe(textLayer.SetAllPoints, textLayer, pw)
      if textLayer.EnableMouse then safe(textLayer.EnableMouse, textLayer, false) end
      local baseLvl = (costBar.GetFrameLevel and safe(costBar.GetFrameLevel, costBar)) or 1
      if type(baseLvl) == "number" and textLayer.SetFrameLevel then
        safe(textLayer.SetFrameLevel, textLayer, baseLvl + 2)
      end
      ov.pwTextLayer = textLayer
      pwTextParent = textLayer

      if pw.HookScript then
        safe(pw.HookScript, pw, "OnSizeChanged", function() syncPlayerCostBarWidth(ov) end)
      elseif pw.SetScript then
        safe(pw.SetScript, pw, "OnSizeChanged", function() syncPlayerCostBarWidth(ov) end)
      end
    end
    if not spec.compact or spec.fullBarText then
      local pwFS = pwTextParent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      safe(pwFS.SetPoint, pwFS, "LEFT", pw, "LEFT", 4, 0)
      safe(pwFS.SetPoint, pwFS, "RIGHT", pw, "RIGHT", -4, 0)
      if pwFS.SetJustifyH then safe(pwFS.SetJustifyH, pwFS, "RIGHT") end
      if pwFS.SetWordWrap then safe(pwFS.SetWordWrap, pwFS, false) end
      ov.pwText = pwFS
    end
    ov.pwBar = pw
  end

  ov.spec = spec
  ov.blizzParent = parent
  ov.contentLeft = 3
  ov.contentRight = 3
  if ov.HookScript then
    safe(ov.HookScript, ov, "OnShow", function()
      if unitFramesActive then
        updateUnitOverlay(spec.unit)
        updateUnitPortrait(spec.unit)
      end
    end)
  end
  if spec.unit == "targettarget" and ov.SetScript then
    -- WoW does not fire UNIT_HEALTH for "targettarget" and UNIT_TARGET on NPCs
    -- can lag or be omitted; poll lightly only while ToT is actually shown.
    local acc = 0
    safe(ov.SetScript, ov, "OnUpdate", function(_, elapsed)
      if not unitFramesActive then return end
      acc = acc + (elapsed or 0)
      if acc < 0.20 then return end
      acc = 0
      updateUnitOverlay("targettarget")
    end)
  end
  unitOverlays[spec.unit] = ov
  layoutUnitOverlay(ov)
  return ov
end

updateUnitOverlay = function(unit)
  local c = store()
  if not (c.enabled and c.unitFrames) then return end
  local ov = unitOverlays[unit]
  if not ov then return end
  local exists = UnitExists and safe(UnitExists, unit)
  if not (exists and readable(exists)) then return end

  local T = theme()
  -- Class crest icon (players only; shifts name right when visible)
  if ov.classIcon then
    local cf = getUnitClassFile(unit)
    local coords = cf and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cf]
    local showIcon = false
    if coords then
      safe(ov.classIcon.SetTexture, ov.classIcon, CLASS_ATLAS)
      safe(ov.classIcon.SetTexCoord, ov.classIcon, coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
      safe(ov.classIcon.Show, ov.classIcon)
      showIcon = true
    elseif cf and CLASS_FALLBACK_ICONS[cf] then
      safe(ov.classIcon.SetTexture, ov.classIcon, CLASS_FALLBACK_ICONS[cf])
      safe(ov.classIcon.SetTexCoord, ov.classIcon, 0.08, 0.92, 0.08, 0.92)
      safe(ov.classIcon.Show, ov.classIcon)
      showIcon = true
    else
      safe(ov.classIcon.Hide, ov.classIcon)
    end
    local cl = ov.contentLeft or 3
    local cr = ov.contentRight or 3
    safe(ov.nameText.ClearAllPoints, ov.nameText)
    safe(ov.nameText.SetPoint, ov.nameText, "TOPLEFT", ov, "TOPLEFT", cl + (showIcon and 16 or 2), -3)
    safe(ov.nameText.SetPoint, ov.nameText, "TOPRIGHT", ov, "TOPRIGHT", -(cr + 31), -3)
  end

  -- Name
  local uName = UnitName and safe(UnitName, unit)
  if uName and readable(uName) then
    local isYou = (unit == "targettarget") and UnitIsUnit and safe(UnitIsUnit, unit, "player")
    if readable(isYou) and isYou then
      safe(ov.nameText.SetText, ov.nameText, "|cfff07066>> YOU <<|r")
    else
      safe(ov.nameText.SetText, ov.nameText, tostring(uName))
    end
  elseif uName ~= nil then
    safe(ov.nameText.SetText, ov.nameText, uName)
  end

  if ov.badgeText then
    safe(ov.badgeText.SetText, ov.badgeText, getUnitBadge(unit))
  end

  if ov.leaderTag then
    updateUnitLeader(ov, unit)
  end

  -- PvP tag pill & border accent (combat red > PvP faction accent > resting gold > default)
  if unit == "player" then
    local pvpTagged, pvpStyle = updatePlayerPvP(ov)
    if ov.SetBackdropBorderColor then
      local br, bg, bb, ba
      if combatActive or inCombat() then
        br, bg, bb, ba = 0.90, 0.34, 0.30, 0.95
      elseif pvpTagged and pvpStyle and pvpStyle.border then
        local b = pvpStyle.border
        br, bg, bb, ba = b[1], b[2], b[3], 0.92
      elseif IsResting and safe(IsResting) then
        br, bg, bb, ba = T.borderGold[1], T.borderGold[2], T.borderGold[3], 0.90
      else
        br, bg, bb, ba = T.border[1], T.border[2], T.border[3], 0.90
      end
      safe(ov.SetBackdropBorderColor, ov, br, bg, bb, ba)
      if ov.portraitBox and ov.portraitBox.SetBackdropBorderColor then
        safe(ov.portraitBox.SetBackdropBorderColor, ov.portraitBox, br, bg, bb, ba)
      end
    end
  end

  -- Health
  local hp = UnitHealth and safe(UnitHealth, unit)
  local hpMax = UnitHealthMax and safe(UnitHealthMax, unit)
  local hpPct = nil
  if UnitHealthPercent then
    if CurveConstants and CurveConstants.ScaleTo100 then
      hpPct = safe(UnitHealthPercent, unit, true, CurveConstants.ScaleTo100)
    else
      hpPct = safe(UnitHealthPercent, unit)
    end
  end
  local r, g, b = getUnitHealthColor(unit)
  safe(ov.hpBar.SetStatusBarColor, ov.hpBar, r, g, b)
  if hpMax ~= nil then safe(ov.hpBar.SetMinMaxValues, ov.hpBar, 0, hpMax) end
  if hp ~= nil then safe(ov.hpBar.SetValue, ov.hpBar, hp) end
  setUnitBarText(ov.hpText, hp, hpMax, hpPct, ov.spec.compact and not ov.spec.fullBarText, c.ufHealthMode, c.ufNumStyle)

  -- Resource
  if ov.pwBar then
    local pType = UnitPowerType and safe(UnitPowerType, unit)
    if not readable(pType) or type(pType) ~= "number" then pType = 0 end
    local pw = UnitPower and safe(UnitPower, unit, pType)
    local pwMax = UnitPowerMax and safe(UnitPowerMax, unit, pType)
    local pwPct = nil
    if UnitPowerPercent then
      if CurveConstants and CurveConstants.ScaleTo100 then
        pwPct = safe(UnitPowerPercent, unit, pType, false, CurveConstants.ScaleTo100)
      else
        pwPct = safe(UnitPowerPercent, unit, pType)
      end
    end
    local pc = POWER_COLORS[pType] or POWER_COLORS[0]
    safe(ov.pwBar.SetStatusBarColor, ov.pwBar, pc[1], pc[2], pc[3])
    if pwMax ~= nil then safe(ov.pwBar.SetMinMaxValues, ov.pwBar, 0, pwMax) end
    if pw ~= nil then safe(ov.pwBar.SetValue, ov.pwBar, pw) end
    if ov.pwText then setUnitBarText(ov.pwText, pw, pwMax, pwPct, false, c.ufResourceMode, c.ufNumStyle) end
    if unit == "player" then refreshPlayerPowerCost(ov, pType, pwMax) end
  end

  -- Out-of-combat fade for player & pet when full HP and no target
  if unit == "player" or unit == "pet" then
    local alpha = 1.0
    if c.fadePlayerOOC and not (combatActive or inCombat()) and not (UnitExists and safe(UnitExists, "target")) then
      local pHp = UnitHealth and safe(UnitHealth, "player")
      local pMax = UnitHealthMax and safe(UnitHealthMax, "player")
      local full = true
      if readable(pHp, pMax) and type(pHp) == "number" and type(pMax) == "number" and pMax > 0 then
        full = (pHp >= pMax)
      end
      if full then alpha = 0.25 end
    end
    if ov.SetAlpha then safe(ov.SetAlpha, ov, alpha) end
    if ov.portraitBox and ov.portraitBox.SetAlpha then safe(ov.portraitBox.SetAlpha, ov.portraitBox, alpha) end
    if ov.portraitModel then
      if ov.portraitModel.SetModelAlpha then safe(ov.portraitModel.SetModelAlpha, ov.portraitModel, alpha) end
      if ov.portraitModel.SetAlpha then safe(ov.portraitModel.SetAlpha, ov.portraitModel, alpha) end
    end
  end
end

local function updateAllUnitOverlays()
  for i = 1, #UNIT_SPECS do
    updateUnitOverlay(UNIT_SPECS[i].unit)
  end
end

local targetAurasHooked = false
local targetSpellBarHooked = false
local aligningTargetAuras = false

local function setIgnoreAlpha(f, ignore)
  if type(f) == "table" and f.SetIgnoreParentAlpha then
    safe(f.SetIgnoreParentAlpha, f, ignore)
  end
end

local function getTargetSpellBar()
  local tf = _G.TargetFrame
  if type(tf) == "table" and type(tf.spellbar) == "table" then return tf.spellbar end
  local sb = _G.TargetFrameSpellBar
  if type(sb) == "table" then return sb end
  return nil
end

local function syncTargetSpellBar(want)
  local sb = getTargetSpellBar()
  if not sb then return end
  setIgnoreAlpha(sb, want)
  if not targetSpellBarHooked and sb.HookScript then
    targetSpellBarHooked = true
    safe(sb.HookScript, sb, "OnShow", function(self)
      if unitFramesActive then setIgnoreAlpha(self, true) end
    end)
  end
end

local function isTargetAuraFrame(ch, tf, ov)
  if type(ch) ~= "table" or ch == ov then return false end
  if ch == tf.TargetFrameContainer or ch == tf.TargetFrameContent or ch == tf.totFrame
     or ch == tf.spellbar or ch == tf.threatNumericIndicator then
    return false
  end
  if ch.auraInstanceID ~= nil or ch.isHarmful ~= nil or ch.isHelpful ~= nil then return true end
  if ch.Icon and (ch.Cooldown or ch.Count or ch.Border or ch.Stealable) then return true end
  if ch.auraPools or ch.BuffListFrame or ch.DebuffListFrame then return true end
  local n = ch.GetName and safe(ch.GetName, ch)
  if type(n) == "string" and (n:find("Buff") or n:find("Debuff") or n:find("Aura")) then return true end
  return false
end

local function syncPoolCollectionAuras(poolsObj, ignore)
  if type(poolsObj) ~= "table" then return end
  -- FramePoolCollection stores sub-pools in .pools; each sub-pool has :EnumerateActive().
  if type(poolsObj.pools) == "table" then
    for _, pool in pairs(poolsObj.pools) do
      if type(pool) == "table" then
        if pool.EnumerateActive then
          pcall(function()
            for auraFrame in pool:EnumerateActive() do
              setIgnoreAlpha(auraFrame, ignore)
            end
          end)
        elseif type(pool.activeObjects) == "table" then
          for auraFrame in pairs(pool.activeObjects) do
            setIgnoreAlpha(auraFrame, ignore)
          end
        end
      end
    end
  end
  if poolsObj.EnumerateActive then
    pcall(function()
      for auraFrame in poolsObj:EnumerateActive() do
        setIgnoreAlpha(auraFrame, ignore)
      end
    end)
  end
end

local function alignTargetAuraContainer(want)
  if aligningTargetAuras then return end
  local tf = _G.TargetFrame
  local ov = unitOverlays.target
  if type(tf) ~= "table" then return end
  local ac = (type(tf.GetAuraContainer) == "function" and safe(tf.GetAuraContainer, tf)) or tf.AuraContainer
  if type(ac) ~= "table" or not ac.ClearAllPoints or not ac.SetPoint then return end
  if inCombat() and isProtected(ac) then
    pendingCombatApply = true
    return
  end
  aligningTargetAuras = true
  if want and type(ov) == "table" then
    safe(ac.ClearAllPoints, ac)
    if tf.buffsOnTop then
      safe(ac.SetPoint, ac, "BOTTOMLEFT", ov, "TOPLEFT", 2, 4)
    else
      safe(ac.SetPoint, ac, "TOPLEFT", ov, "BOTTOMLEFT", 2, -4)
    end
  elseif not want and type(tf.AnchorAuraContainer) == "function" then
    safe(tf.AnchorAuraContainer, tf)
  end
  aligningTargetAuras = false
end

local function syncTargetAuras(ignore)
  local tf = _G.TargetFrame
  if type(tf) ~= "table" then return end
  -- Keep Blizzard's untainted target buffs/debuffs visible through TargetFrame's alpha=0
  -- (works with 12.0 / Forever 1.60.1 secret combat auras with zero taint).
  if type(tf.GetAuraContainer) == "function" then
    setIgnoreAlpha(safe(tf.GetAuraContainer, tf), ignore)
  end
  setIgnoreAlpha(tf.AuraContainer, ignore)
  setIgnoreAlpha(tf.AurasFrame, ignore)
  setIgnoreAlpha(tf.BuffListFrame, ignore)
  setIgnoreAlpha(tf.DebuffListFrame, ignore)
  syncPoolCollectionAuras(tf.auraPools, ignore)
  if tf.GetChildren then
    local ov = unitOverlays.target
    local n = select("#", tf:GetChildren())
    for i = 1, n do
      local ch = select(i, tf:GetChildren())
      if isTargetAuraFrame(ch, tf, ov) then
        setIgnoreAlpha(ch, ignore)
      end
    end
  end
  for i = 1, 32 do
    local b = _G["TargetFrameBuff" .. i]
    if b then setIgnoreAlpha(b, ignore) else break end
  end
  for i = 1, 16 do
    local d = _G["TargetFrameDebuff" .. i]
    if d then setIgnoreAlpha(d, ignore) else break end
  end
  alignTargetAuraContainer(ignore)
end

local function hookTargetAuras()
  if targetAurasHooked then return end
  local tf = _G.TargetFrame
  if type(tf) ~= "table" or not hooksecurefunc then return end
  targetAurasHooked = true
  local onUpdate = function()
    if unitFramesActive then syncTargetAuras(true) end
  end
  local onAnchor = function()
    if unitFramesActive and not aligningTargetAuras then
      alignTargetAuraContainer(true)
    end
  end
  if type(tf.UpdateAuras) == "function" then
    safe(hooksecurefunc, tf, "UpdateAuras", onUpdate)
  end
  if type(tf.UpdateAuraFrames) == "function" then
    safe(hooksecurefunc, tf, "UpdateAuraFrames", onUpdate)
  end
  if type(tf.AnchorAuraContainer) == "function" then
    safe(hooksecurefunc, tf, "AnchorAuraContainer", onAnchor)
  end
  if type(tf.UpdateAuraContainerAnchors) == "function" then
    safe(hooksecurefunc, tf, "UpdateAuraContainerAnchors", onAnchor)
  end
  if type(_G.TargetFrame_UpdateAuras) == "function" then
    safe(hooksecurefunc, "TargetFrame_UpdateAuras", onUpdate)
  end
end

local totMoverFrame = nil
local totUnlocked = false
local totOrigPoint = nil
local totHooked = false
local clampingToT = false

local function applyToTPosition()
  local tot = getToTFrame()
  if type(tot) ~= "table" then return end
  if not totOrigPoint and tot.GetPoint then
    local pt, rel, relPt, x, y = safe(tot.GetPoint, tot, 1)
    if pt then
      totOrigPoint = { pt, rel or _G.TargetFrame or UIParent, relPt or pt, x or 0, y or 0 }
    end
  end
  local c = store()
  local wantCustom = c.enabled and c.unitFrames and type(c.totPos) == "table" and c.totPos.point ~= nil
  if not wantCustom and not totOrigPoint then return end
  if inCombat() then
    pendingCombatApply = true
    return
  end
  clampingToT = true
  if wantCustom then
    if tot.ClearAllPoints and tot.SetPoint then
      safe(tot.ClearAllPoints, tot)
      safe(tot.SetPoint, tot, c.totPos.point, UIParent, c.totPos.relPoint or c.totPos.point, c.totPos.x or 0, c.totPos.y or 0)
    end
  elseif totOrigPoint then
    if tot.ClearAllPoints and tot.SetPoint then
      safe(tot.ClearAllPoints, tot)
      safe(tot.SetPoint, tot, totOrigPoint[1], totOrigPoint[2], totOrigPoint[3], totOrigPoint[4], totOrigPoint[5])
    end
  end
  clampingToT = false
end

local function hookToTPosition()
  if totHooked then return end
  local tot = getToTFrame()
  if type(tot) ~= "table" or not hooksecurefunc or not tot.SetPoint then return end
  totHooked = true
  safe(hooksecurefunc, tot, "SetPoint", function()
    if clampingToT then return end
    local c = store()
    if c.enabled and c.unitFrames and type(c.totPos) == "table" and c.totPos.point then
      if inCombat() then
        pendingCombatApply = true
      else
        applyToTPosition()
      end
    end
  end)
end

local function positionToTMover(f)
  if not f then return end
  local pos = store().totPos
  safe(f.ClearAllPoints, f)
  if type(pos) == "table" and pos.point then
    safe(f.SetPoint, f, pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    return
  end
  local tot = getToTFrame()
  if type(tot) == "table" and tot.GetCenter then
    local cx, cy = safe(tot.GetCenter, tot)
    if type(cx) == "number" and type(cy) == "number" and cx > 0 and cy > 0 then
      safe(f.SetPoint, f, "CENTER", UIParent, "BOTTOMLEFT", math.floor(cx + 0.5), math.floor(cy + 0.5))
      return
    end
  end
  safe(f.SetPoint, f, "CENTER", UIParent, "CENTER", 140, -60)
end

local setToTUnlocked

local function ensureToTMover()
  if totMoverFrame then return totMoverFrame end
  local T = theme()
  local f = CreateFrame("Frame", "ForeverLedgerToTMover", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  safe(f.SetSize, f, 132, 30)
  safe(f.SetFrameStrata, f, "DIALOG")
  safe(f.SetMovable, f, true)
  safe(f.SetClampedToScreen, f, true)
  safe(f.EnableMouse, f, false)
  setBackdropSafe(f, T.bg, T.borderGold)

  local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safe(titleFS.SetPoint, titleFS, "TOPLEFT", f, "TOPLEFT", 5, -3)
  safe(titleFS.SetPoint, titleFS, "TOPRIGHT", f, "TOPRIGHT", -5, -3)
  if titleFS.SetJustifyH then safe(titleFS.SetJustifyH, titleFS, "LEFT") end
  safe(titleFS.SetText, titleFS, "|cffe0a940Target of Target|r")
  f.titleText = titleFS

  local bar = f:CreateTexture(nil, "ARTWORK")
  safe(bar.SetPoint, bar, "TOPLEFT", f, "TOPLEFT", 3, -14)
  safe(bar.SetPoint, bar, "TOPRIGHT", f, "TOPRIGHT", -3, -14)
  safe(bar.SetHeight, bar, 13)
  safe(bar.SetColorTexture, bar, 0.88, 0.66, 0.25, 0.35)

  local hintFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safe(hintFS.SetPoint, hintFS, "CENTER", bar, "CENTER", 0, 0)
  safe(hintFS.SetText, hintFS, "Drag · R-Click lock")
  f.hintText = hintFS

  safe(f.SetScript, f, "OnMouseDown", function(self, btn)
    if btn == "RightButton" then
      if IsShiftKeyDown and safe(IsShiftKeyDown) then
        store().totPos = nil
        applyToTPosition()
        setToTUnlocked(false)
        say("Target-of-Target position reset.")
      elseif totUnlocked then
        setToTUnlocked(false)
        say("Target-of-Target locked.")
      end
      return
    end
    if btn == "LeftButton" and totUnlocked then
      self.__flMoving = true
      safe(self.StartMoving, self)
    end
  end)
  safe(f.SetScript, f, "OnMouseUp", function(self, btn)
    if btn ~= "LeftButton" or not self.__flMoving then return end
    self.__flMoving = false
    safe(self.StopMovingOrSizing, self)
    local pt, _, relPt, x, y = safe(self.GetPoint, self, 1)
    if pt and type(x) == "number" and type(y) == "number" then
      store().totPos = { point = pt, relPoint = relPt or pt, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
      applyToTPosition()
    end
  end)

  safe(f.Hide, f)
  totMoverFrame = f
  return f
end

setToTUnlocked = function(unlock)
  totUnlocked = unlock and true or false
  local f = ensureToTMover()
  if not f then return end
  if totUnlocked then
    if not store().showToT or not isBlizzToTEnabled() then
      store().showToT = true
      syncToTCVar()
    end
    positionToTMover(f)
    safe(f.EnableMouse, f, true)
    safe(f.Show, f)
  else
    safe(f.EnableMouse, f, false)
    safe(f.Hide, f)
  end
  refresh()
end

local function applyUnitFrames()
  local c = store()
  local want = c.enabled and c.unitFrames
  unitFramesActive = want
  if want then
    hookTargetAuras()
    hookToTPosition()
  elseif totUnlocked then
    setToTUnlocked(false)
  end
  for i = 1, #UNIT_SPECS do
    local spec = UNIT_SPECS[i]
    local blizz = getBlizzUnitFrame(spec)
    if type(blizz) == "table" then
      if want then
        if blizz.SetAlpha then safe(blizz.SetAlpha, blizz, 0) end
        local ov = ensureUnitOverlay(spec)
        if ov then
          layoutUnitOverlay(ov)
          if ov.Show then safe(ov.Show, ov) end
        end
        updateUnitOverlay(spec.unit)
        updateUnitPortrait(spec.unit)
      else
        if blizz.SetAlpha then safe(blizz.SetAlpha, blizz, 1) end
        local ov = unitOverlays[spec.unit]
        if ov then
          ov.pvpTimerRunning = false
          if ov.pvpTag and ov.pvpTag.Hide then safe(ov.pvpTag.Hide, ov.pvpTag) end
          if ov.leaderTag and ov.leaderTag.Hide then safe(ov.leaderTag.Hide, ov.leaderTag) end
          if ov.Hide then safe(ov.Hide, ov) end
        end
      end
    end
  end
  syncToTCVar()
  applyToTPosition()
  syncTargetAuras(want)
  syncTargetSpellBar(want)
  if want then
    if UnitCastingInfo and safe(UnitCastingInfo, "player") then
      startPlayerPowerCost(nil, nil)
    else
      hidePlayerPowerCost()
    end
  else
    hidePlayerPowerCost()
  end
end

------------------------------------------------------------------------------
-- 8. Slim Obsidian & Gold Player Cast Bar
------------------------------------------------------------------------------
local castBarFrame = nil
local castBarUnlocked = false
local castState = { active = false, isChannel = false, startTime = 0, endTime = 0 }
local hookedCastBars = {}
local clampingCastBar = false

local function getBlizzCastBars()
  local list = {}
  if type(_G.PlayerCastingBarFrame) == "table" then list[#list + 1] = _G.PlayerCastingBarFrame end
  if type(_G.CastingBarFrame) == "table" and _G.CastingBarFrame ~= _G.PlayerCastingBarFrame then
    list[#list + 1] = _G.CastingBarFrame
  end
  return list
end

local function clampBlizzCastBars()
  local c = store()
  local want = c.enabled and c.castBar
  local list = getBlizzCastBars()
  clampingCastBar = true
  for i = 1, #list do
    local b = list[i]
    if b.SetAlpha then safe(b.SetAlpha, b, want and 0 or 1) end
  end
  clampingCastBar = false
end

local function hookBlizzCastBars()
  local list = getBlizzCastBars()
  for i = 1, #list do
    local b = list[i]
    if not hookedCastBars[b] then
      hookedCastBars[b] = true
      if b.HookScript then
        safe(b.HookScript, b, "OnShow", function(self)
          if store().enabled and store().castBar and not clampingCastBar then
            clampingCastBar = true
            safe(self.SetAlpha, self, 0)
            clampingCastBar = false
          end
        end)
      end
      if hooksecurefunc and b.SetAlpha then
        safe(hooksecurefunc, b, "SetAlpha", function(self, a)
          if not clampingCastBar and store().enabled and store().castBar and type(a) == "number" and a > 0 then
            clampingCastBar = true
            safe(self.SetAlpha, self, 0)
            clampingCastBar = false
          end
        end)
      end
    end
  end
end

local function applyCastBarPosition(f)
  if not f then return end
  local pos = store().castBarPos
  safe(f.ClearAllPoints, f)
  if type(pos) == "table" and pos.point then
    safe(f.SetPoint, f, pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
  else
    safe(f.SetPoint, f, "BOTTOM", UIParent, "BOTTOM", 0, 148)
  end
end

local ensureCastBar

local function setCastBarUnlocked(unlock)
  castBarUnlocked = unlock and true or false
  local f = ensureCastBar()
  if not f then return end
  if castBarUnlocked then
    castState.active = false
    safe(f.EnableMouse, f, true)
    safe(f.bar.SetStatusBarColor, f.bar, 0.88, 0.66, 0.25)
    safe(f.bar.SetMinMaxValues, f.bar, 0, 1)
    safe(f.bar.SetValue, f.bar, 0.65)
    safe(f.icon.SetTexture, f.icon, "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    safe(f.nameText.SetText, f.nameText, "Drag to move · Right-click to lock")
    safe(f.timeText.SetText, f.timeText, "1.5s")
    safe(f.Show, f)
  else
    safe(f.EnableMouse, f, false)
    if not castState.active then safe(f.Hide, f) end
  end
  refresh()
end

ensureCastBar = function()
  if castBarFrame then return castBarFrame end
  local T = theme()
  local f = CreateFrame("Frame", "ForeverLedgerCastBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  safe(f.SetSize, f, 248, 22)
  applyCastBarPosition(f)
  safe(f.SetFrameStrata, f, "MEDIUM")
  safe(f.SetMovable, f, true)
  safe(f.SetClampedToScreen, f, true)
  safe(f.EnableMouse, f, false)
  setBackdropSafe(f, T.bg, T.borderGold)

  safe(f.SetScript, f, "OnMouseDown", function(self, btn)
    if btn == "RightButton" then
      if IsShiftKeyDown and safe(IsShiftKeyDown) then
        store().castBarPos = nil
        applyCastBarPosition(self)
        say("Cast bar position reset.")
      elseif castBarUnlocked then
        setCastBarUnlocked(false)
        say("Cast bar locked.")
      end
      return
    end
    if btn == "LeftButton" and (castBarUnlocked or (IsShiftKeyDown and safe(IsShiftKeyDown))) then
      self.__flMoving = true
      safe(self.StartMoving, self)
    end
  end)
  safe(f.SetScript, f, "OnMouseUp", function(self, btn)
    if btn ~= "LeftButton" or not self.__flMoving then return end
    self.__flMoving = false
    safe(self.StopMovingOrSizing, self)
    local pt, _, relPt, x, y = safe(self.GetPoint, self, 1)
    if pt and type(x) == "number" and type(y) == "number" then
      store().castBarPos = { point = pt, relPoint = relPt or pt, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
  end)

  -- Spell icon on left
  local icon = f:CreateTexture(nil, "ARTWORK")
  safe(icon.SetSize, icon, 18, 18)
  safe(icon.SetPoint, icon, "LEFT", f, "LEFT", 2, 0)
  if icon.SetTexCoord then safe(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92) end
  f.icon = icon

  -- Progress status bar
  local bar = CreateFrame("StatusBar", nil, f)
  safe(bar.SetStatusBarTexture, bar, "Interface\\Buttons\\WHITE8X8")
  safe(bar.SetPoint, bar, "TOPLEFT", icon, "TOPRIGHT", 3, 0)
  safe(bar.SetPoint, bar, "BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  safe(bg.SetAllPoints, bg, bar)
  safe(bg.SetColorTexture, bg, 0.04, 0.05, 0.07, 0.92)
  f.bar = bar

  local nameFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safe(nameFS.SetPoint, nameFS, "LEFT", bar, "LEFT", 5, 0)
  safe(nameFS.SetPoint, nameFS, "RIGHT", bar, "RIGHT", -42, 0)
  if nameFS.SetJustifyH then safe(nameFS.SetJustifyH, nameFS, "LEFT") end
  if nameFS.SetWordWrap then safe(nameFS.SetWordWrap, nameFS, false) end
  f.nameText = nameFS

  local timeFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safe(timeFS.SetPoint, timeFS, "RIGHT", bar, "RIGHT", -5, 0)
  if timeFS.SetJustifyH then safe(timeFS.SetJustifyH, timeFS, "RIGHT") end
  f.timeText = timeFS

  safe(f.SetScript, f, "OnUpdate", function()
    if not castState.active then return end
    local now = (GetTime and safe(GetTime)) or 0
    if castState.endTime <= castState.startTime then return end
    local dur = castState.endTime - castState.startTime
    local rem = castState.endTime - now
    if rem <= 0 then
      castState.active = false
      safe(f.Hide, f)
      return
    end
    local val = castState.isChannel and rem or (now - castState.startTime)
    safe(f.bar.SetValue, f.bar, val)
    safe(f.timeText.SetText, f.timeText, string.format("%.1fs", rem))
  end)

  safe(f.Hide, f)
  castBarFrame = f
  return f
end

local function stopCastBar()
  castState.active = false
  if castBarFrame and not castBarUnlocked and castBarFrame.Hide then safe(castBarFrame.Hide, castBarFrame) end
end

local function updateCastBar(isChannel)
  local c = store()
  if not (c.enabled and c.castBar) then stopCastBar(); return end
  clampBlizzCastBars()
  local fn = isChannel and UnitChannelInfo or UnitCastingInfo
  if not fn then stopCastBar(); return end
  local name, text, texture, startMS, endMS = safe(fn, "player")
  if not name then stopCastBar(); return end

  local f = ensureCastBar()
  if texture then safe(f.icon.SetTexture, f.icon, texture) end
  local label = (readable(text) and text and text ~= "" and text) or (readable(name) and name) or "Casting"
  safe(f.nameText.SetText, f.nameText, label)

  if isChannel then
    safe(f.bar.SetStatusBarColor, f.bar, 0.36, 0.61, 0.96)
  else
    safe(f.bar.SetStatusBarColor, f.bar, 0.88, 0.66, 0.25)
  end

  if readable(startMS, endMS) and type(startMS) == "number" and type(endMS) == "number" and endMS > startMS then
    local s, e = startMS / 1000, endMS / 1000
    castState.active = true
    castState.isChannel = isChannel and true or false
    castState.startTime = s
    castState.endTime = e
    safe(f.bar.SetMinMaxValues, f.bar, 0, e - s)
    local now = (GetTime and safe(GetTime)) or s
    safe(f.bar.SetValue, f.bar, isChannel and math.max(0, e - now) or math.max(0, now - s))
    safe(f.timeText.SetText, f.timeText, string.format("%.1fs", math.max(0, e - now)))
    safe(f.Show, f)
    return
  end

  -- Secret-duration fallback (Forever 1.60.1)
  local durFn = isChannel and UnitChannelDuration or UnitCastingDuration
  local durObj = durFn and safe(durFn, "player")
  if durObj and f.bar.SetTimerDuration then
    castState.active = false
    pcall(f.bar.SetTimerDuration, f.bar, durObj)
    safe(f.timeText.SetText, f.timeText, "")
    safe(f.Show, f)
  else
    stopCastBar()
  end
end

local function applyCastBar()
  local c = store()
  local want = c.enabled and c.castBar
  hookBlizzCastBars()
  clampBlizzCastBars()
  if not want then stopCastBar() end
end

------------------------------------------------------------------------------
-- Master Apply & Events
------------------------------------------------------------------------------
local function applyAll()
  installPanelHooks()
  scanPanels()
  reapplyAllPanels()
  applyEndcaps()
  applyXpBar()
  syncFadeTicker()
  applyMinimap()
  applyInfoBar()
  applyTooltips()
  applyUnitFrames()
  applyCastBar()
end

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
evFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
evFrame:RegisterEvent("PLAYER_MONEY")
evFrame:RegisterEvent("BAG_UPDATE_DELAYED")
evFrame:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
evFrame:RegisterEvent("PLAYER_XP_UPDATE")
evFrame:RegisterEvent("UPDATE_EXHAUSTION")
evFrame:RegisterEvent("ZONE_CHANGED")
evFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
evFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
evFrame:RegisterEvent("UNIT_HEALTH")
evFrame:RegisterEvent("UNIT_MAXHEALTH")
evFrame:RegisterEvent("UNIT_POWER_UPDATE")
evFrame:RegisterEvent("UNIT_MAXPOWER")
evFrame:RegisterEvent("UNIT_DISPLAYPOWER")
evFrame:RegisterEvent("UNIT_PET")
safe(evFrame.RegisterEvent, evFrame, "PET_BAR_UPDATE")
evFrame:RegisterEvent("UNIT_TARGET")
evFrame:RegisterEvent("UNIT_AURA")
evFrame:RegisterEvent("UNIT_PORTRAIT_UPDATE")
evFrame:RegisterEvent("UNIT_MODEL_CHANGED")
evFrame:RegisterEvent("UNIT_CONNECTION")
evFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
safe(evFrame.RegisterEvent, evFrame, "UNIT_FACTION")
safe(evFrame.RegisterEvent, evFrame, "PLAYER_FLAGS_CHANGED")
safe(evFrame.RegisterEvent, evFrame, "PVP_TIMER_UPDATE")
safe(evFrame.RegisterEvent, evFrame, "GROUP_ROSTER_UPDATE")
safe(evFrame.RegisterEvent, evFrame, "PARTY_LEADER_CHANGED")
safe(evFrame.RegisterEvent, evFrame, "GROUP_JOINED")
safe(evFrame.RegisterEvent, evFrame, "GROUP_LEFT")
evFrame:RegisterEvent("UNIT_SPELLCAST_START")
evFrame:RegisterEvent("UNIT_SPELLCAST_DELAYED")
evFrame:RegisterEvent("UNIT_SPELLCAST_STOP")
evFrame:RegisterEvent("UNIT_SPELLCAST_FAILED")
evFrame:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
evFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
evFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
evFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")

evFrame:SetScript("OnEvent", function(_, ev, arg1, arg2, arg3)
  if ev == "PLAYER_LOGIN" then
    applyAll()
  elseif ev == "PLAYER_ENTERING_WORLD" then
    if unitFramesActive then
      updateAllUnitOverlays()
      updateAllUnitPortraits()
    end
  elseif ev == "ADDON_LOADED" then
    if isOn() and store().movePanels then
      scanPanels()
    end
  elseif ev == "PLAYER_REGEN_DISABLED" then
    combatActive = true
    updateBarFade()
    if unitFramesActive then updateAllUnitOverlays() end
  elseif ev == "PLAYER_REGEN_ENABLED" then
    combatActive = false
    updateBarFade()
    if unitFramesActive then updateAllUnitOverlays() end
    if pendingCombatApply then
      pendingCombatApply = false
      reapplyAllPanels()
      syncToTCVar()
      applyToTPosition()
      if unitFramesActive then alignTargetAuraContainer(true) end
    end
  elseif ev == "PLAYER_TARGET_CHANGED" then
    updateBarFade()
    if unitFramesActive then
      updateUnitOverlay("player")
      updateUnitOverlay("pet")
      updateUnitOverlay("target")
      updateUnitOverlay("targettarget")
      updateUnitPortrait("target")
      syncTargetAuras(true)
      syncTargetSpellBar(true)
    end
  elseif ev == "UNIT_PORTRAIT_UPDATE" or ev == "UNIT_MODEL_CHANGED" or ev == "UNIT_CONNECTION" then
    if unitFramesActive and unitOverlays[arg1] then
      updateUnitPortrait(arg1)
    end
  elseif ev == "UNIT_AURA" then
    if unitFramesActive and arg1 == "target" then
      syncTargetAuras(true)
    end
  elseif ev == "UNIT_HEALTH" or ev == "UNIT_MAXHEALTH" or ev == "UNIT_POWER_UPDATE" or ev == "UNIT_MAXPOWER" or ev == "UNIT_DISPLAYPOWER" then
    if unitFramesActive and unitOverlays[arg1] then
      updateUnitOverlay(arg1)
      if arg1 == "player" then updateUnitOverlay("pet") end
    end
  elseif ev == "UNIT_PET" or ev == "PLAYER_UPDATE_RESTING" then
    if unitFramesActive then
      updateUnitOverlay("player")
      updateUnitOverlay("pet")
      if ev == "UNIT_PET" then updateUnitPortrait("pet") end
    end
  elseif ev == "PET_BAR_UPDATE" then
    if unitFramesActive then
      updateUnitOverlay("pet")
    end
  elseif ev == "UNIT_FACTION" or ev == "PLAYER_FLAGS_CHANGED" then
    if unitFramesActive and (arg1 == nil or arg1 == "player" or unitOverlays[arg1]) then
      updateUnitOverlay(arg1 or "player")
    end
  elseif ev == "PVP_TIMER_UPDATE" then
    if unitFramesActive then
      updateUnitOverlay("player")
    end
  elseif ev == "GROUP_ROSTER_UPDATE" or ev == "PARTY_LEADER_CHANGED" or ev == "GROUP_JOINED" or ev == "GROUP_LEFT" then
    if unitFramesActive then
      updateUnitOverlay("player")
      updateUnitOverlay("target")
    end
  elseif ev == "ZONE_CHANGED" or ev == "ZONE_CHANGED_NEW_AREA" or ev == "ZONE_CHANGED_INDOORS" then
    updateInfoBar()
    if unitFramesActive then updateUnitOverlay("player") end
  elseif ev == "UNIT_TARGET" then
    if unitFramesActive and arg1 == "target" then
      updateUnitOverlay("targettarget")
    end
  elseif ev == "UNIT_SPELLCAST_START" or ev == "UNIT_SPELLCAST_DELAYED" then
    if arg1 == "player" then
      updateCastBar(false)
      startPlayerPowerCost(arg2, arg3)
    end
  elseif ev == "UNIT_SPELLCAST_CHANNEL_START" or ev == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
    if arg1 == "player" then
      updateCastBar(true)
      hidePlayerPowerCost()
    end
  elseif ev == "UNIT_SPELLCAST_STOP" or ev == "UNIT_SPELLCAST_FAILED" or ev == "UNIT_SPELLCAST_INTERRUPTED" then
    if arg1 == "player" then
      stopCastBar()
      stopPlayerPowerCost(arg2)
    end
  elseif ev == "UNIT_SPELLCAST_CHANNEL_STOP" then
    if arg1 == "player" then stopCastBar() end
  else
    updateInfoBar()
  end
end)

------------------------------------------------------------------------------
-- Public API (ns.hud)
------------------------------------------------------------------------------
local hud = {}
hud.PRESETS = PRESETS
hud.PRESET_ORDER = PRESET_ORDER
hud.store = store
hud.isOn = isOn

function hud.setOn(v)
  store().enabled = v and true or false
  applyAll()
  refresh()
end

function hud.setPreset(name)
  local c = store()
  copyPreset(c, name)
  c.enabled = true
  applyAll()
  refresh()
end

function hud.resetPanelPositions()
  local c = store()
  c.panelPos = {}
  if UpdateUIPanelPositions and not inCombat() then safe(UpdateUIPanelPositions) end
  say("All saved panel positions cleared.")
  refresh()
end

function hud.panelCount()
  return #panelList
end

function hud.savedPosCount()
  local n = 0
  for _ in pairs(store().panelPos or {}) do n = n + 1 end
  return n
end

function hud.registerPanel(frame, name)
  return registerPanel(frame, name)
end

function hud.applyAll()
  applyAll()
end

function hud.unlockCastBar(v)
  setCastBarUnlocked(v)
end

function hud.unlockToT(v)
  setToTUnlocked(v)
end

function hud.resetToTPosition()
  store().totPos = nil
  applyToTPosition()
  if totUnlocked then setToTUnlocked(false) end
  say("Target-of-Target position reset.")
  refresh()
end

ns.hud = hud

------------------------------------------------------------------------------
-- Slash command (/hud, /flhud, /ledger hud ...)
------------------------------------------------------------------------------
function ns.hudCommand(arg)
  arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if arg == "" then
    if ns.openLedgerTab then ns.openLedgerTab("hud") end
  elseif arg == "on" then
    hud.setOn(true)
    say("HUD & Panels enabled (" .. (PRESETS[store().preset] and PRESETS[store().preset].label or "Clean") .. ").")
  elseif arg == "off" then
    hud.setOn(false)
    say("HUD & Panels disabled — Blizzard defaults restored.")
  elseif arg == "reset" or arg == "resetpos" then
    hud.resetPanelPositions()
  elseif arg == "castbar" or arg == "move" then
    setCastBarUnlocked(not castBarUnlocked)
    say(castBarUnlocked and "Cast bar unlocked — drag it anywhere, then right-click to lock." or "Cast bar locked.")
  elseif arg == "tot" then
    setToTUnlocked(not totUnlocked)
    say(totUnlocked and "Target-of-Target unlocked — drag it anywhere, then right-click to lock." or "Target-of-Target locked.")
  elseif PRESETS[arg] then
    hud.setPreset(arg)
    say("HUD preset set to " .. PRESETS[arg].label .. ".")
  elseif arg:sub(1, 6) == "scale " then
    local n = tonumber(arg:sub(7))
    if n then
      if n > 2 then n = n / 100 end
      if n < 0.65 then n = 0.65 elseif n > 1.15 then n = 1.15 end
      store().panelScale = n
      reapplyAllPanels()
      refresh()
      say("Native panel scale set to " .. math.floor(n * 100 + 0.5) .. "%.")
    end
  else
    say("/hud — open HUD & Panels settings")
    say("/hud on | off — enable or disable everything cleanly")
    say("/hud clean | minimalist | panels — switch preset")
    say("/hud scale 85 — set native panel scale (65-115%)")
    say("/hud reset — reset all saved panel positions (or Shift+Right-Click any panel header)")
  end
end

SLASH_FOREVERLEDGERHUD1 = "/hud"
SLASH_FOREVERLEDGERHUD2 = "/flhud"
SlashCmdList.FOREVERLEDGERHUD = ns.hudCommand

------------------------------------------------------------------------------
-- Ledger Tab UI
------------------------------------------------------------------------------
local function render(frame)
  local ui = ns.UI.Begin(frame)
  local c = store()
  local presetLabel = (PRESETS[c.preset] and PRESETS[c.preset].label) or "Custom"

  ui:Stats({
    { label = "Status", value = c.enabled and presetLabel or "Off", color = c.enabled and "green" or "grey" },
    { label = "Native panels", value = hud.panelCount(), color = "gold" },
    { label = "Saved spots", value = hud.savedPosCount(), color = "blue" },
    { label = "Panel scale", value = math.floor((c.panelScale or 1) * 100 + 0.5) .. "%", color = "purple" },
  })

  ui:Check({
    checked = c.enabled,
    label = "Enable Obsidian & Gold HUD & Movable Panels",
    right = "/hud on | off",
    onClick = function(v) hud.setOn(v) end,
  })

  -- Presets
  ui:Header("Presets", "one-click layout")
  local picks = {}
  for _, id in ipairs(PRESET_ORDER) do
    local p = PRESETS[id]
    picks[#picks + 1] = {
      text = p.label,
      color = (c.enabled and c.preset == id) and "gold" or "grey",
      tip = p.tip,
      onClick = function() hud.setPreset(id) end,
    }
  end
  ui:Buttons(picks, 3)

  -- Native Panels
  ui:Header("Native WoW Panels", "Professions, Character, Spellbook, Quest Log, Auction...")
  ui:Check({
    checked = c.movePanels,
    label = "Make all native panels movable by dragging",
    right = "Shift+Right-Click to reset",
    onClick = function(v) c.movePanels = v; applyAll(); refresh() end,
  })
  ui:Check({
    checked = c.rememberPos,
    label = "Remember dragged panel positions across reloads",
    right = hud.savedPosCount() .. " saved",
    onClick = function(v) c.rememberPos = v; applyAll(); refresh() end,
  })
  local scaleBtns = {}
  for _, opt in ipairs(SCALE_OPTIONS) do
    local active = math.abs((c.panelScale or 1) - opt.val) < 0.01
    scaleBtns[#scaleBtns + 1] = {
      text = opt.label,
      color = active and "gold" or "grey",
      tip = "Scale native panels to " .. opt.label,
      onClick = function() c.panelScale = opt.val; reapplyAllPanels(); refresh() end,
    }
  end
  ui:Buttons(scaleBtns, 5)
  ui:Card({
    icon = ICON,
    stripe = hud.savedPosCount() > 0 and "orange" or "grey",
    title = "Reset saved panel positions",
    sub = hud.savedPosCount() > 0
      and (hud.savedPosCount() .. " panel position(s) saved. Click Reset or Shift+Right-Click any panel title bar.")
      or "Drag any native panel (like Professions) to move it; positions are saved automatically.",
    button = { text = "Reset all", tip = "Clear all saved panel positions", onClick = function() hud.resetPanelPositions() end },
  })

  -- Screen Space & Declutter
  ui:Header("Screen Space & Declutter", "more world, less chrome")
  ui:Check({
    checked = c.infoBar,
    label = "Show Obsidian & Gold Info Bar (Zone, Coords, Hearth, XP, Bags, Durability, Gold, FPS/MS)",
    right = (c.infoBarPos == "BOTTOM" and "Bottom" or "Top") .. " " .. (c.infoBarStyle == "FULL" and "full" or "pill"),
    onClick = function(v) c.infoBar = v; applyInfoBar(); refresh() end,
  })
  if c.infoBar then
    ui:Buttons({
      { text = "Top pill", color = (c.infoBarPos == "TOP" and c.infoBarStyle == "PILL") and "gold" or "grey",
        tip = "Centered floating pill at top (clears Damage Meter & Buffs)",
        onClick = function() c.infoBarPos = "TOP"; c.infoBarStyle = "PILL"; applyInfoBar(); refresh() end },
      { text = "Top full", color = (c.infoBarPos == "TOP" and c.infoBarStyle == "FULL") and "gold" or "grey",
        tip = "Full-width bar along the top edge",
        onClick = function() c.infoBarPos = "TOP"; c.infoBarStyle = "FULL"; applyInfoBar(); refresh() end },
      { text = "Bottom pill", color = (c.infoBarPos == "BOTTOM" and c.infoBarStyle == "PILL") and "gold" or "grey",
        tip = "Centered floating pill at bottom",
        onClick = function() c.infoBarPos = "BOTTOM"; c.infoBarStyle = "PILL"; applyInfoBar(); refresh() end },
    }, 3)
  end
  ui:Check({
    checked = c.hideEndcaps,
    label = "Hide action bar gryphon / wyvern endcap art",
    onClick = function(v) c.hideEndcaps = v; applyEndcaps(); refresh() end,
  })
  ui:Check({
    checked = c.hideXpBar,
    label = "Hide duplicate Blizzard XP bar (XP & Rested % is in the Info Bar)",
    onClick = function(v) c.hideXpBar = v; applyXpBar(); refresh() end,
  })
  ui:Check({
    checked = c.fadeMicroBags,
    label = "Smart-fade micro menu & bag bar out of combat",
    right = "100% on hover or combat",
    onClick = function(v) c.fadeMicroBags = v; syncFadeTicker(); refresh() end,
  })
  ui:Check({
    checked = c.fadeBars,
    label = "Smart-fade secondary action bars out of combat",
    right = "off by default",
    onClick = function(v) c.fadeBars = v; syncFadeTicker(); refresh() end,
  })
  if c.fadeBars then
    ui:Check({
      checked = c.fadeMainBar,
      label = "   Also fade main action bar out of combat",
      right = "ultra-minimalist",
      onClick = function(v) c.fadeMainBar = v; updateBarFade(); refresh() end,
    })
  end
  if c.fadeBars or c.fadeMicroBags then
    local fadeBtns = {}
    for _, opt in ipairs(FADE_OPTIONS) do
      local active = math.abs((c.fadeAlpha or 0.15) - opt.val) < 0.01
      fadeBtns[#fadeBtns + 1] = {
        text = "Idle " .. opt.label,
        color = active and "gold" or "grey",
        tip = "Opacity of faded elements when exploring out of combat",
        onClick = function() c.fadeAlpha = opt.val; updateBarFade(); refresh() end,
      }
    end
    ui:Buttons(fadeBtns, 3)
  end

  -- Unit Frames & Cast Bar
  ui:Header("Unit Frames & Cast Bar", "Obsidian & Gold (zero combat taint)")
  ui:Check({
    checked = c.unitFrames,
    label = "Obsidian & Gold Unit Frames (Player, Target, Target-of-Target, Pet)",
    right = "Edit Mode & menus intact",
    onClick = function(v) c.unitFrames = v; applyUnitFrames(); refresh() end,
  })
  if c.unitFrames then
    ui:Check({
      checked = c.fadePlayerOOC,
      label = "   Fade Player & Pet frames out of combat when full HP with no target",
      right = "instant 100% on target/combat",
      onClick = function(v) c.fadePlayerOOC = v; updateAllUnitOverlays(); refresh() end,
    })
    ui:Text("Unit portraits (Player, Target, Pet):", "small")
    local portBtns = {}
    for _, m in ipairs(UNIT_PORTRAIT_MODES) do
      portBtns[#portBtns + 1] = {
        text = m.label,
        color = (c.ufPortrait == m.id) and "gold" or "grey",
        tip = m.tip,
        onClick = function() c.ufPortrait = m.id; applyUnitFrames(); refresh() end,
      }
    end
    ui:Buttons(portBtns, 3)

    ui:Text("Health numbers — Player, Target, Pet:", "small")
    local hpBtns = {}
    for _, m in ipairs(UNIT_TEXT_MODES) do
      hpBtns[#hpBtns + 1] = {
        text = m.label,
        color = (c.ufHealthMode == m.id) and "gold" or "grey",
        tip = m.tip,
        onClick = function() c.ufHealthMode = m.id; updateAllUnitOverlays(); refresh() end,
      }
    end
    ui:Buttons(hpBtns, 5)

    ui:Text("Resource numbers — Player, Target, Pet (Mana / Rage / Energy / Focus):", "small")
    local resBtns = {}
    for _, m in ipairs(UNIT_TEXT_MODES) do
      resBtns[#resBtns + 1] = {
        text = m.label,
        color = (c.ufResourceMode == m.id) and "gold" or "grey",
        tip = m.tip,
        onClick = function() c.ufResourceMode = m.id; updateAllUnitOverlays(); refresh() end,
      }
    end
    ui:Buttons(resBtns, 5)

    local fmtBtns = {}
    for _, s in ipairs(UNIT_NUM_STYLES) do
      fmtBtns[#fmtBtns + 1] = {
        text = s.label,
        color = (c.ufNumStyle == s.id) and "gold" or "grey",
        tip = s.tip,
        onClick = function() c.ufNumStyle = s.id; updateAllUnitOverlays(); refresh() end,
      }
    end
    ui:Buttons(fmtBtns, 2)

    ui:Check({
      checked = c.showToT,
      label = "   Show Target-of-Target frame",
      right = "syncs WoW Combat setting",
      onClick = function(v) c.showToT = v; syncToTCVar(); refresh() end,
    })
    ui:Buttons({
      { text = totUnlocked and "Lock Target-of-Target" or "Move Target-of-Target",
        color = totUnlocked and "green" or "gold",
        tip = "Show a draggable Target-of-Target preview (/hud tot; right-click it to lock)",
        onClick = function() setToTUnlocked(not totUnlocked) end },
      { text = "Reset Target-of-Target",
        color = "grey",
        tip = "Move Target-of-Target back to its default position",
        onClick = function() hud.resetToTPosition() end },
    }, 2)
  end
  ui:Check({
    checked = c.castBar,
    label = "Slim Obsidian & Gold Player Cast Bar",
    right = "/hud castbar to move",
    onClick = function(v) c.castBar = v; applyCastBar(); refresh() end,
  })
  if c.castBar then
    ui:Buttons({
      { text = castBarUnlocked and "Lock Cast Bar" or "Move Cast Bar",
        color = castBarUnlocked and "green" or "gold",
        tip = "Show a draggable preview cast bar (right-click it to lock)",
        onClick = function() setCastBarUnlocked(not castBarUnlocked) end },
      { text = "Reset Cast Bar",
        color = "grey",
        tip = "Move the Cast Bar back to its default spot",
        onClick = function()
          store().castBarPos = nil
          if castBarFrame then applyCastBarPosition(castBarFrame) end
          say("Cast bar position reset.")
        end },
    }, 2)
  end

  -- Minimap & Tooltips
  ui:Header("Minimap & Tooltips", "Obsidian & Gold polish")
  ui:Check({
    checked = c.cleanMinimap,
    label = "Clean square Obsidian & Gold Minimap + mouse-wheel zoom",
    right = "pairs with Button Bag",
    onClick = function(v) c.cleanMinimap = v; applyMinimap(); refresh() end,
  })
  ui:Check({
    checked = c.styleTooltips,
    label = "Obsidian & Gold Tooltips (class colors, guild, target-of-target)",
    onClick = function(v) c.styleTooltips = v; applyTooltips(); refresh() end,
  })
  if c.styleTooltips then
    ui:Check({
      checked = c.tooltipAtCursor,
      label = "   Anchor tooltips to mouse cursor",
      onClick = function(v) c.tooltipAtCursor = v; refresh() end,
    })
  end

  ui:Text("Protected frames (Spellbook, Talents, World Map) skip moves/scaling during combat lockdown to prevent taint. All changes restore cleanly when turned off.", "small")
  ui:Finish()
end

ns.RegisterTab({ id = "hud", title = "HUD & Panels", order = 87, icon = ICON, render = render })
