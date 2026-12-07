-- Forever Ledger module: Talents (/talents or /ledger talents).
-- Interactive 7-tier talent tree viewer & 51-point planner + reference builds for all 9 WoW: Forever
-- classes (from TalentData.lua). Defaults to your current class and compares live against your
-- character's spent talents; switch to any class to inspect trees, tooltips, and builds.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Talents.lua"] = true -- restart check (ForeverLedger.lua)

local C, safe = ns.C, ns.safe
local ICON = "Interface\\Icons\\INV_Misc_Book_07"
local MAX_POINTS = 51

local CLASSES = {
  { name = "Warrior", file = "WARRIOR", hex = "c79c6e" },
  { name = "Paladin", file = "PALADIN", hex = "f58cba" },
  { name = "Hunter",  file = "HUNTER",  hex = "abd473" },
  { name = "Rogue",   file = "ROGUE",   hex = "fff569" },
  { name = "Priest",  file = "PRIEST",  hex = "ffffff" },
  { name = "Shaman",  file = "SHAMAN",  hex = "0070de" },
  { name = "Mage",    file = "MAGE",    hex = "69ccf0" },
  { name = "Warlock", file = "WARLOCK", hex = "9482c9" },
  { name = "Druid",   file = "DRUID",   hex = "ff7d0a" },
}
local CLASS_BY_NAME = {}
for _, info in ipairs(CLASSES) do CLASS_BY_NAME[info.name] = info end

local function buildCategory(b)
  if not b then return "pve" end
  if b.cat then return b.cat end
  local low = (b.tag or ""):lower()
  if low:find("pvp", 1, true) then return "pvp" end
  if low:find("level", 1, true) then return "leveling" end
  return "pve"
end

local function tagColor(tag)
  local low = (tag or ""):lower()
  if low:find("pvp", 1, true) then return "red" end
  if low:find("tank", 1, true) then return "orange" end
  if low:find("heal", 1, true) then return "blue" end
  if low:find("level", 1, true) then return "green" end
  if low:find("aoe", 1, true) or low:find("farm", 1, true) or low:find("solo", 1, true) or low:find("hybrid", 1, true) then return "gold" end
  if low:find("raid", 1, true) or low:find("dungeon", 1, true) or low:find("pve", 1, true) or low:find("burst", 1, true) then return "purple" end
  return "blue"
end

local function roleBadge(b)
  local low = (b and b.tag or ""):lower()
  if buildCategory(b) == "pvp" then return "[PvP]", "f07066" end
  if buildCategory(b) == "leveling" then return "[Lvl]", "4dc46b" end
  if low:find("tank", 1, true) then return "[Tank]", "e6a63b" end
  if low:find("heal", 1, true) then return "[Heal]", "5c9cf5" end
  if low:find("aoe", 1, true) or low:find("farm", 1, true) or low:find("solo", 1, true) or low:find("hybrid", 1, true) then return "[PvE]", "e0a940" end
  return "[PvE]", "b57df0"
end

local CAT_FILTERS = {
  { id = "all",      label = "All",      color = "gold" },
  { id = "pvp",      label = "PvP",      color = "red" },
  { id = "pve",      label = "PvE",      color = "purple" },
  { id = "leveling", label = "Leveling", color = "green" },
}

local showSpent = false
local viewClass = nil               -- nil = follow player's current class
local viewCat = "all"               -- "all" | "pvp" | "pve" | "leveling"
local viewTree = {}                 -- viewTree[className] = 1..3
local viewBuild = {}                -- viewBuild[className] = buildId (for non-player classes)
local drafts = {}                   -- drafts[className][treeIdx][talentIdx] = points
local seededOwn = false

local function filterBuilds(builds, cat)
  if not builds then return {} end
  if not cat or cat == "all" then return builds end
  local out = {}
  for _, b in ipairs(builds) do
    if buildCategory(b) == cat then out[#out + 1] = b end
  end
  return out
end

local function refresh() if ns.refreshLedger then ns.refreshLedger() end end

-- Ensure draft tables exist for a class.
local function getDraft(className)
  if not drafts[className] then drafts[className] = { {}, {}, {} } end
  return drafts[className]
end

local function getTrees(className)
  return (ns.TALENT_GRID and ns.TALENT_GRID[className or ""]) or nil
end

-- Build a lookup: talentName -> treeName for a class (from TALENT_GRID, fallback TALENT_TREES).
local function treeLookup(className)
  local map = {}
  local grid = getTrees(className)
  if grid then
    for _, tr in ipairs(grid) do
      for _, t in ipairs(tr.talents or {}) do map[t.n] = tr.name end
    end
  end
  local trees = ns.TALENT_TREES and ns.TALENT_TREES[className or ""]
  if trees then
    for treeName, list in pairs(trees) do
      for _, name in ipairs(list) do if not map[name] then map[name] = treeName end end
    end
  end
  return map
end

-- Map player's live talents by exact name (and lowercase fallback).
local function playerTalentMap(snap)
  local byExact, byLower, spent = {}, {}, 0
  for _, t in ipairs((snap and snap.talents) or {}) do
    local v = tonumber(t.v) or 0
    spent = spent + v
    if t.n then
      byExact[t.n] = t
      byLower[t.n:lower()] = t
    end
  end
  return byExact, byLower, spent
end

local function lookupPlayer(byExact, byLower, name)
  return byExact[name] or byLower[name:lower()]
end

------------------------------------------------------------------------------
-- Interactive talent point rules (51-point cap, 5 pts/tier, prerequisites)
------------------------------------------------------------------------------
local function treePoints(className, treeIdx)
  local d = getDraft(className)[treeIdx]
  local n = 0
  if d then for _, v in pairs(d) do n = n + (v or 0) end end
  return n
end

local function totalPoints(className)
  return treePoints(className, 1) + treePoints(className, 2) + treePoints(className, 3)
end

local function pointsBelowTier(className, treeIdx, tier)
  local grid = getTrees(className)
  local tr = grid and grid[treeIdx]
  local d = getDraft(className)[treeIdx]
  if not tr or not d then return 0 end
  local n = 0
  for idx, t in ipairs(tr.talents) do
    if t.r < tier then n = n + (d[idx] or 0) end
  end
  return n
end

local function canAddPoint(className, treeIdx, tIdx)
  local grid = getTrees(className)
  local tr = grid and grid[treeIdx]
  local t = tr and tr.talents[tIdx]
  if not t then return false, "Unknown talent" end
  local d = getDraft(className)[treeIdx]
  local cur = d[tIdx] or 0
  if cur >= (t.m or 1) then return false, "max" end
  if totalPoints(className) >= MAX_POINTS then return false, "cap" end
  local reqPts = (t.r - 1) * 5
  if pointsBelowTier(className, treeIdx, t.r) < reqPts then
    return false, "tier", reqPts
  end
  if t.p then
    local preCur = d[t.p] or 0
    local preReq = t.pr or 1
    if preCur < preReq then
      local preT = tr.talents[t.p]
      return false, "prereq", preReq, preT and preT.n or "prerequisite"
    end
  end
  return true
end

local function canRemovePoint(className, treeIdx, tIdx)
  local grid = getTrees(className)
  local tr = grid and grid[treeIdx]
  local t = tr and tr.talents[tIdx]
  if not t then return false end
  local d = getDraft(className)[treeIdx]
  local cur = d[tIdx] or 0
  if cur <= 0 then return false end

  -- Check prerequisite dependents in this tree.
  for idx, other in ipairs(tr.talents) do
    if other.p == tIdx and (d[idx] or 0) > 0 and (cur - 1) < (other.pr or 1) then
      return false
    end
  end

  -- Check every higher tier that has points still has enough points below it.
  local tierSum = {}
  local maxRow = 0
  for idx, other in ipairs(tr.talents) do
    local v = d[idx] or 0
    if idx == tIdx then v = v - 1 end
    if v > 0 then
      tierSum[other.r] = (tierSum[other.r] or 0) + v
      if other.r > maxRow then maxRow = other.r end
    end
  end
  local running = 0
  for r = 1, maxRow do
    if (tierSum[r] or 0) > 0 and running < (r - 1) * 5 then
      return false
    end
    running = running + (tierSum[r] or 0)
  end
  return true
end

local function addPoint(className, treeIdx, tIdx, fillMax)
  local d = getDraft(className)[treeIdx]
  local changed = false
  local limit = fillMax and 5 or 1
  for _ = 1, limit do
    if not canAddPoint(className, treeIdx, tIdx) then break end
    d[tIdx] = (d[tIdx] or 0) + 1
    changed = true
  end
  return changed
end

local function removePoint(className, treeIdx, tIdx)
  if not canRemovePoint(className, treeIdx, tIdx) then return false end
  local d = getDraft(className)[treeIdx]
  local v = (d[tIdx] or 0) - 1
  d[tIdx] = v > 0 and v or nil
  return true
end

local function resetTree(className, treeIdx)
  getDraft(className)[treeIdx] = {}
end

local function resetAll(className)
  drafts[className] = { {}, {}, {} }
end

-- Seed a class's draft from the player's live snapshot talents.
local function loadFromSnap(className, snap)
  local grid = getTrees(className)
  if not grid then return 0 end
  resetAll(className)
  local byExact, byLower = playerTalentMap(snap)
  local d = getDraft(className)
  local loaded = 0
  for ti, tr in ipairs(grid) do
    for idx, t in ipairs(tr.talents) do
      local pt = lookupPlayer(byExact, byLower, t.n)
      local v = pt and tonumber(pt.v) or 0
      if v > 0 then
        v = math.min(v, t.m or v)
        d[ti][idx] = v
        loaded = loaded + v
      end
    end
  end
  return loaded
end

-- Load a reference build's core talents into the interactive grid.
local function loadFromBuild(className, build)
  local grid = getTrees(className)
  if not grid or not build then return 0 end
  resetAll(className)
  local d = getDraft(className)
  local byName = {}
  for ti, tr in ipairs(grid) do
    for idx, t in ipairs(tr.talents) do
      byName[t.n:lower()] = { ti = ti, idx = idx, m = t.m or 1 }
    end
  end
  local loaded = 0
  for _, entry in ipairs(build.core or {}) do
    local name, target = entry[1], entry[2] or 1
    local loc = name and byName[name:lower()]
    if loc then
      local v = math.min(target, loc.m)
      if loaded + v > MAX_POINTS then v = MAX_POINTS - loaded end
      if v > 0 then
        d[loc.ti][loc.idx] = v
        loaded = loaded + v
      end
    end
  end
  -- Select the tree with the most points loaded.
  local bestTi, bestPts = 1, -1
  for ti = 1, 3 do
    local pts = treePoints(className, ti)
    if pts > bestPts then bestPts, bestTi = pts, ti end
  end
  viewTree[className] = bestTi
  return loaded
end

------------------------------------------------------------------------------
-- Reference build helpers (preserved for live comparison & tests)
------------------------------------------------------------------------------
local function selectedBuild(builds, spec, className, isOwn)
  if not builds or #builds == 0 then return nil end
  local savedId
  if isOwn ~= false then
    local store = ns.charStore and ns.charStore()
    savedId = store and store.talentBuild
  elseif className then
    savedId = viewBuild[className]
  end
  if savedId then
    for _, b in ipairs(builds) do if b.id == savedId then return b end end
  end
  if spec then
    for _, b in ipairs(builds) do if b.spec == spec then return b end end
  end
  return builds[1]
end

local function scoreBuild(build, byExact, byLower)
  local matched, total = 0, 0
  local missing, done = {}, {}
  for _, entry in ipairs(build.core or {}) do
    local name, target = entry[1], entry[2] or 1
    total = total + target
    local t = lookupPlayer(byExact, byLower, name)
    local cur = (t and tonumber(t.v)) or 0
    local avail = t and t.avail ~= false
    matched = matched + math.min(cur, target)
    if cur >= target then
      done[#done + 1] = { name = name, cur = cur, target = target }
    else
      missing[#missing + 1] = { name = name, cur = cur, target = target, avail = avail }
    end
  end
  local pct = total > 0 and math.floor(matched / total * 100 + 0.5) or 0
  return matched, total, pct, missing, done
end

------------------------------------------------------------------------------
-- Custom 3-Tree Side-by-Side (7-tier x 4-column each) Obsidian & Gold canvas
------------------------------------------------------------------------------
local TILE_SIZE = 34
local COL_STEP = 50
local ROW_STEP = 44
local HEADER_H = 26
local TOP_PAD = 10
local BOT_PAD = 12
local TREE_GAP = 9
local GRID_H = HEADER_H + TOP_PAD + (6 * ROW_STEP + TILE_SIZE) + BOT_PAD -- 346px

local function tileCenter(col, row, treeW)
  local gridW = 3 * COL_STEP + TILE_SIZE
  local leftPad = math.max(24, math.floor((treeW - gridW) * 0.5) + 7)
  local x = leftPad + (col - 1) * COL_STEP + TILE_SIZE * 0.5
  local y = -(HEADER_H + TOP_PAD + (row - 1) * ROW_STEP + TILE_SIZE * 0.5)
  return x, y
end

local function showTalentTooltip(btn)
  if not GameTooltip or not btn.talent then return end
  local t = btn.talent
  local tr = btn.tree
  local cls = btn.className
  local ti = btn.treeIdx
  local idx = btn.talentIdx
  local cur = btn.cur or 0
  local maxR = t.m or 1

  GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  if GameTooltip.AddDoubleLine then
    GameTooltip:AddDoubleLine(t.n or "Talent", "Rank " .. cur .. "/" .. maxR, 1, 0.92, 0.72, 0.72, 0.75, 0.80)
  else
    GameTooltip:AddLine((t.n or "Talent") .. "  (" .. cur .. "/" .. maxR .. ")", 1, 0.92, 0.72)
  end

  if t.h then
    for _, row in ipairs(t.h) do
      if row[2] and GameTooltip.AddDoubleLine then
        GameTooltip:AddDoubleLine(row[1], row[2], 0.92, 0.92, 0.92, 0.92, 0.92, 0.92)
      elseif row[1] then
        GameTooltip:AddLine(row[1], 0.92, 0.92, 0.92)
      end
    end
  elseif not t.a then
    GameTooltip:AddLine("Passive", 0.60, 0.63, 0.68)
  end

  local ok, reason, reqNum, reqName = canAddPoint(cls, ti, idx)
  if not ok and cur == 0 then
    if reason == "tier" then
      GameTooltip:AddLine("Requires " .. reqNum .. " points in " .. (tr and tr.name or "this tree") .. " Talents", 0.94, 0.36, 0.34, true)
    elseif reason == "prereq" then
      GameTooltip:AddLine("Requires " .. reqNum .. " point" .. (reqNum == 1 and "" or "s") .. " in " .. tostring(reqName), 0.94, 0.36, 0.34, true)
    end
  end

  local desc = t.d or {}
  if cur > 0 and desc[cur] then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(desc[cur], 1, 0.82, 0, true)
  elseif cur == 0 and desc[1] then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(desc[1], 1, 0.82, 0, true)
  end

  if cur > 0 and cur < maxR and desc[cur + 1] then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Next rank:", 0.85, 0.88, 0.92)
    GameTooltip:AddLine(desc[cur + 1], 1, 0.82, 0, true)
  end

  GameTooltip:AddLine(" ")
  if cur < maxR and ok then
    GameTooltip:AddLine("Left-click: Add point  |  Shift-click: Max", 0.30, 0.82, 0.45)
  end
  if cur > 0 and canRemovePoint(cls, ti, idx) then
    GameTooltip:AddLine("Right-click: Remove point", 0.72, 0.75, 0.80)
  elseif cur > 0 then
    GameTooltip:AddLine("Locked by higher tier or dependent talent", 0.62, 0.64, 0.68)
  end
  GameTooltip:Show()
end

local function createTreePanel(parent, treeW)
  local UI = ns.UI
  local T = UI.THEME

  local box = CreateFrame("Frame", nil, parent, UI.TEMPLATE)
  box:SetSize(treeW, GRID_H)
  if box.SetBackdrop then
    box:SetBackdrop(UI.BACKDROP)
    box:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], 0.96)
    box:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], 0.95)
  end

  local hdrBg = box:CreateTexture(nil, "BACKGROUND", nil, 1)
  hdrBg:SetPoint("TOPLEFT", 1, -1)
  hdrBg:SetPoint("TOPRIGHT", -1, -1)
  hdrBg:SetHeight(HEADER_H)
  hdrBg:SetColorTexture(T.panel[1], T.panel[2], T.panel[3], 0.95)

  local hdrLine = box:CreateTexture(nil, "ARTWORK")
  hdrLine:SetPoint("TOPLEFT", 1, -HEADER_H)
  hdrLine:SetPoint("TOPRIGHT", -1, -HEADER_H)
  hdrLine:SetHeight(1)
  hdrLine:SetColorTexture(T.gold[1], T.gold[2], T.gold[3], 0.35)

  box.treeIcon = box:CreateTexture(nil, "ARTWORK")
  box.treeIcon:SetSize(16, 16)
  box.treeIcon:SetPoint("TOPLEFT", 6, -5)
  if box.treeIcon.SetTexCoord then box.treeIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

  box.treeTitle = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  box.treeTitle:SetPoint("LEFT", box.treeIcon, "RIGHT", 5, 0)
  box.treeTitle:SetTextColor(T.gold[1], T.gold[2], T.gold[3])

  box.resetBtn = UI.MakeButton(box, 18, 16, "x", { tipAnchor = "ANCHOR_TOP" })
  box.resetBtn:SetPoint("TOPRIGHT", -4, -5)
  box.resetBtn:SetScript("OnClick", function(self)
    if self.className and self.treeIdx then
      resetTree(self.className, self.treeIdx)
      if ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_OFF") end
      refresh()
    end
  end)

  box.treePts = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  box.treePts:SetPoint("RIGHT", box.resetBtn, "LEFT", -5, 0)
  box.treePts:SetTextColor(0.82, 0.84, 0.88)

  -- Subtle tier point markers on the left margin (0, 5, 10, 15, 20, 25, 30)
  box.tierLabels = {}
  for r = 1, 7 do
    local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local _, cy = tileCenter(1, r, treeW)
    fs:SetPoint("LEFT", box, "TOPLEFT", 5, cy)
    fs:SetText(tostring((r - 1) * 5))
    fs:SetTextColor(0.40, 0.43, 0.48)
    box.tierLabels[r] = fs
  end

  box.treeW = treeW
  box.arrows = {}
  box.tiles = {}
  return box
end

local function createGridWidget(parent)
  local w = ns.CONTENT_WIDTH or 720
  local treeW = math.floor((w - 2 * TREE_GAP) / 3)
  local wrap = CreateFrame("Frame", nil, parent)
  wrap:SetSize(w, GRID_H)
  wrap.panels = {}
  for ti = 1, 3 do
    local p = createTreePanel(wrap, treeW)
    p:SetPoint("TOPLEFT", (ti - 1) * (treeW + TREE_GAP), 0)
    wrap.panels[ti] = p
  end
  return wrap
end

local function takeArrow(box, idx)
  local a = box.arrows[idx]
  if not a then
    a = box:CreateTexture(nil, "ARTWORK", nil, 1)
    box.arrows[idx] = a
  end
  a:Show()
  return a
end

local function takeTile(box, idx)
  local b = box.tiles[idx]
  if b then b:Show(); return b end
  local UI = ns.UI
  local T = UI.THEME
  b = CreateFrame("Button", nil, box, UI.TEMPLATE)
  b:SetSize(TILE_SIZE, TILE_SIZE)
  if b.SetBackdrop then
    b:SetBackdrop(UI.BACKDROP)
    b:SetBackdropColor(0.05, 0.06, 0.08, 1)
    b:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], 1)
  end
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end

  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  if b.icon.SetTexCoord then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(T.gold[1], T.gold[2], T.gold[3], 0.22)

  -- Active spell pip in top-left corner
  b.activePip = b:CreateTexture(nil, "OVERLAY")
  b.activePip:SetSize(6, 6)
  b.activePip:SetPoint("TOPLEFT", 3, -3)
  b.activePip:SetColorTexture(0.95, 0.78, 0.28, 0.95)
  b.activePip:Hide()

  -- Rank badge pill in bottom-right corner
  b.badgeBg = b:CreateTexture(nil, "OVERLAY")
  b.badgeBg:SetSize(22, 12)
  b.badgeBg:SetPoint("BOTTOMRIGHT", 2, -2)
  b.badgeBg:SetColorTexture(0.05, 0.06, 0.08, 0.94)

  b.badge = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.badge:SetPoint("CENTER", b.badgeBg, "CENTER", 0, 0)

  b:SetScript("OnEnter", function(self) showTalentTooltip(self) end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnClick", function(self, mouse)
    if not self.talent then return end
    local changed = false
    if mouse == "RightButton" then
      changed = removePoint(self.className, self.treeIdx, self.talentIdx)
      if changed and ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_OFF") end
    else
      local shift = IsShiftKeyDown and safe(IsShiftKeyDown)
      changed = addPoint(self.className, self.treeIdx, self.talentIdx, shift)
      if changed and ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
    end
    if changed then
      refresh()
      if GameTooltip and GameTooltip.IsOwned and safe(GameTooltip.IsOwned, GameTooltip, self) then
        showTalentTooltip(self)
      end
    end
  end)

  box.tiles[idx] = b
  return b
end

local function drawTreePanel(box, className, treeIdx)
  local grid = getTrees(className)
  local tr = grid and grid[treeIdx]
  if not tr then box:Hide(); return end
  box:Show()
  local w = box.treeW or 234
  local d = getDraft(className)[treeIdx]
  local tPts = treePoints(className, treeIdx)

  if tr.icon and tr.icon > 0 then
    box.treeIcon:SetTexture(tr.icon)
    box.treeIcon:Show()
  else
    box.treeIcon:SetTexture(ICON)
    box.treeIcon:Show()
  end
  box.treeTitle:SetText(tr.name)
  box.treePts:SetText(tostring(tPts))
  if tPts > 0 then box.treePts:SetTextColor(0.95, 0.78, 0.28) else box.treePts:SetTextColor(0.54, 0.57, 0.62) end
  box.resetBtn.className = className
  box.resetBtn.treeIdx = treeIdx
  box.resetBtn.tip = "Reset " .. tr.name .. " points"

  -- Highlight unlocked tier numbers
  for r = 1, 7 do
    local req = (r - 1) * 5
    local unlocked = pointsBelowTier(className, treeIdx, r) >= req
    if unlocked then
      box.tierLabels[r]:SetTextColor(0.88, 0.66, 0.25)
    else
      box.tierLabels[r]:SetTextColor(0.36, 0.39, 0.44)
    end
  end

  -- Draw prerequisite connectors first
  local aIdx = 0
  for idx, t in ipairs(tr.talents) do
    if t.p and tr.talents[t.p] then
      local pre = tr.talents[t.p]
      local x1, y1 = tileCenter(pre.c, pre.r, w)
      local x2, y2 = tileCenter(t.c, t.r, w)
      local met = (d[t.p] or 0) >= (t.pr or 1)
      local ar, ag, ab, aa = 0.26, 0.29, 0.34, 0.85
      if met then ar, ag, ab, aa = 0.88, 0.68, 0.26, 0.95 end

      if pre.c == t.c then
        aIdx = aIdx + 1
        local seg = takeArrow(box, aIdx)
        seg:ClearAllPoints()
        local topY = y1 - TILE_SIZE * 0.5
        local botY = y2 + TILE_SIZE * 0.5
        seg:SetPoint("TOP", box, "TOPLEFT", x1, topY)
        seg:SetSize(2, math.max(2, topY - botY))
        seg:SetColorTexture(ar, ag, ab, aa)
      elseif pre.r == t.r then
        aIdx = aIdx + 1
        local seg = takeArrow(box, aIdx)
        seg:ClearAllPoints()
        local leftX = math.min(x1, x2) + TILE_SIZE * 0.5
        local rightX = math.max(x1, x2) - TILE_SIZE * 0.5
        seg:SetPoint("LEFT", box, "TOPLEFT", leftX, y1)
        seg:SetSize(math.max(2, rightX - leftX), 2)
        seg:SetColorTexture(ar, ag, ab, aa)
      else
        aIdx = aIdx + 1
        local hSeg = takeArrow(box, aIdx)
        hSeg:ClearAllPoints()
        local sx = x2 > x1 and (x1 + TILE_SIZE * 0.5) or x2
        local ex = x2 > x1 and (x2 + 1) or (x1 - TILE_SIZE * 0.5)
        hSeg:SetPoint("LEFT", box, "TOPLEFT", sx, y1)
        hSeg:SetSize(math.max(2, ex - sx), 2)
        hSeg:SetColorTexture(ar, ag, ab, aa)

        aIdx = aIdx + 1
        local vSeg = takeArrow(box, aIdx)
        vSeg:ClearAllPoints()
        local botY = y2 + TILE_SIZE * 0.5
        vSeg:SetPoint("TOP", box, "TOPLEFT", x2, y1)
        vSeg:SetSize(2, math.max(2, y1 - botY))
        vSeg:SetColorTexture(ar, ag, ab, aa)
      end
    end
  end
  for i = aIdx + 1, #box.arrows do box.arrows[i]:Hide() end

  -- Place & style talent tiles
  for idx, t in ipairs(tr.talents) do
    local b = takeTile(box, idx)
    local cx, cy = tileCenter(t.c, t.r, w)
    b:ClearAllPoints()
    b:SetPoint("CENTER", box, "TOPLEFT", cx, cy)

    local cur = d[idx] or 0
    local maxR = t.m or 1
    local avail = canAddPoint(className, treeIdx, idx)
    b.className, b.treeIdx, b.talentIdx = className, treeIdx, idx
    b.tree, b.talent, b.cur = tr, t, cur

    b.icon:SetTexture((t.i and t.i > 0) and t.i or ICON)
    if t.a then b.activePip:Show() else b.activePip:Hide() end
    b.badge:SetText(cur .. "/" .. maxR)

    if cur >= maxR then
      if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
      b.icon:SetVertexColor(1, 1, 1, 1)
      if b.SetBackdropBorderColor then b:SetBackdropBorderColor(0.95, 0.75, 0.25, 1) end
      b.badge:SetTextColor(1.0, 0.82, 0.28)
    elseif cur > 0 then
      if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
      b.icon:SetVertexColor(1, 1, 1, 1)
      if b.SetBackdropBorderColor then b:SetBackdropBorderColor(0.30, 0.85, 0.45, 1) end
      b.badge:SetTextColor(0.35, 0.90, 0.48)
    elseif avail then
      if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
      b.icon:SetVertexColor(0.92, 0.92, 0.92, 1)
      if b.SetBackdropBorderColor then b:SetBackdropBorderColor(0.28, 0.62, 0.36, 0.95) end
      b.badge:SetTextColor(0.70, 0.78, 0.72)
    else
      if b.icon.SetDesaturated then b.icon:SetDesaturated(true) end
      b.icon:SetVertexColor(0.44, 0.44, 0.44, 0.90)
      if b.SetBackdropBorderColor then b:SetBackdropBorderColor(0.22, 0.24, 0.28, 0.85) end
      b.badge:SetTextColor(0.46, 0.48, 0.52)
    end
  end
  for i = #tr.talents + 1, #box.tiles do box.tiles[i]:Hide() end
end

local function drawGrid(wrap, className)
  for ti = 1, 3 do
    drawTreePanel(wrap.panels[ti], className, ti)
  end
end

------------------------------------------------------------------------------
-- Main tab render
------------------------------------------------------------------------------
local function render(frame, snap)
  local ui = ns.UI.Begin(frame)
  local playerClass = (snap and snap.class) or ""
  local activeClass = viewClass or (CLASS_BY_NAME[playerClass] and playerClass) or "Warrior"
  local isOwn = (activeClass == playerClass)
  local level = (snap and snap.level) or 1

  -- Seed the player's own class draft from live talents once on first view.
  if isOwn and not seededOwn and snap and snap.talents and #snap.talents > 0 then
    loadFromSnap(activeClass, snap)
    seededOwn = true
  end

  local allBuilds = ns.TALENT_BUILDS and ns.TALENT_BUILDS[activeClass] or {}
  local builds = filterBuilds(allBuilds, viewCat)
  if #builds == 0 and #allBuilds > 0 then builds = allBuilds end
  local trees = treeLookup(activeClass)
  local byExact, byLower, spent = playerTalentMap(snap)
  local spec = isOwn and (ns.talentIdeas and ns.talentIdeas(snap, 0) or nil) or nil
  local expectedPts = level >= 10 and math.min(MAX_POINTS, level - 9) or 0
  local unspent = math.max(0, expectedPts - spent)

  local build = selectedBuild(builds, spec, activeClass, isOwn)
  local matched, total, pct, missing, done = 0, 0, 0, {}, {}
  if build and isOwn then matched, total, pct, missing, done = scoreBuild(build, byExact, byLower) end

  local p1, p2, p3 = treePoints(activeClass, 1), treePoints(activeClass, 2), treePoints(activeClass, 3)
  local draftTotal = p1 + p2 + p3
  local splitStr = p1 .. "/" .. p2 .. "/" .. p3

  if isOwn then
    local matchColor = pct >= 80 and "green" or (pct >= 40 and "gold" or "blue")
    ui:Stats({
      { label = "Spec", value = spec or "Unspent", color = spec and "gold" or "grey" },
      { label = "Live Points", value = spent .. (expectedPts > 0 and (" / " .. expectedPts) or ""),
        color = unspent > 0 and "orange" or "green",
        tooltip = unspent > 0 and (unspent .. " unspent talent point" .. (unspent == 1 and "" or "s") .. " available.") or "All points for your level spent." },
      { label = "Planner", value = splitStr, color = draftTotal > 0 and "gold" or "grey",
        tooltip = draftTotal .. " / " .. MAX_POINTS .. " points allocated in the interactive tree below." },
      { label = "Build match", value = build and (pct .. "%") or "-", color = build and matchColor or "grey",
        tooltip = build and (matched .. " of " .. total .. " core points matched for " .. build.name) or nil },
    })
  else
    ui:Stats({
      { label = "Viewing", value = activeClass, color = "gold" },
      { label = "Planner Split", value = splitStr, color = draftTotal > 0 and "green" or "grey" },
      { label = "Points Used", value = draftTotal .. " / " .. MAX_POINTS, color = draftTotal > 0 and "blue" or "grey" },
    })
  end

  -- 9-Class selector on ONE compact row across 720px
  local clsBtns = {}
  for _, info in ipairs(CLASSES) do
    local sel = (info.name == activeClass)
    local mine = (info.name == playerClass)
    local label = sel and ("|cff" .. info.hex .. "[" .. info.name .. "]|r")
      or ("|cff" .. info.hex .. info.name .. "|r" .. (mine and (C.GREY .. "*|r") or ""))
    clsBtns[#clsBtns + 1] = {
      text = label,
      tip = mine and (info.name .. " (your character)") or ("Inspect " .. info.name .. " talents & builds"),
      onClick = function()
        viewClass = (info.name == playerClass) and nil or info.name
        refresh()
      end,
    }
  end
  ui:Buttons(clsBtns, 9)

  -- All 3 Spec Trees Side-by-Side (7 tiers x 4 columns each)
  local gridData = getTrees(activeClass)
  if gridData and #gridData > 0 then
    if not frame.fl_talentGrid then
      frame.fl_talentGrid = createGridWidget(frame)
    end
    drawGrid(frame.fl_talentGrid, activeClass)
    ui:Place(frame.fl_talentGrid, GRID_H)

    -- Compact single-row planner toolbar
    local reqLv = draftTotal > 0 and (9 + draftTotal) or 10
    local ctrl = {
      {
        text = "Reset All",
        color = "red",
        tip = "Clear all " .. activeClass .. " planner points (" .. splitStr .. " · Req Lv " .. reqLv .. ")",
        onClick = function() resetAll(activeClass); refresh() end,
      },
    }
    if isOwn then
      ctrl[#ctrl + 1] = {
        text = "Load My Talents",
        color = "green",
        tip = "Load your character's currently spent talents into the planner",
        onClick = function() loadFromSnap(activeClass, snap); refresh() end,
      }
    end
    if build then
      ctrl[#ctrl + 1] = {
        text = "Load: " .. build.name,
        color = "blue",
        tip = "Load \"" .. build.name .. "\" (" .. build.split .. ") core talents into all 3 trees",
        onClick = function() loadFromBuild(activeClass, build); refresh() end,
      }
    end
    ui:Buttons(ctrl, #ctrl)
  elseif frame.fl_talentGrid then
    frame.fl_talentGrid:Hide()
  end

  if #allBuilds == 0 then
    ui:Header("Spec templates")
    ui:Text("No spec templates found for class \"" .. tostring(activeClass) .. "\".")
    ui:Finish()
    return
  end

  -- Template category filter bar (All / PvP / PvE / Leveling)
  local catCounts = { all = #allBuilds, pvp = 0, pve = 0, leveling = 0 }
  for _, b in ipairs(allBuilds) do
    local c = buildCategory(b)
    catCounts[c] = (catCounts[c] or 0) + 1
  end
  ui:Header("Spec templates for " .. activeClass, "left-click inspect · right-click load")
  local fBtns = {}
  for _, f in ipairs(CAT_FILTERS) do
    local count = catCounts[f.id] or 0
    local active = (viewCat == f.id)
    local text = active and ("[" .. f.label .. " (" .. count .. ")]") or (f.label .. " (" .. count .. ")")
    fBtns[#fBtns + 1] = {
      text = text,
      color = active and f.color or "grey",
      tip = "Show " .. f.label .. " spec templates (" .. count .. ")",
      onClick = function()
        viewCat = f.id
        if ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
        refresh()
      end,
    }
  end
  ui:Buttons(fBtns, #fBtns)

  -- Template selector grid (2 columns, color-coded role badges, right-click to load)
  local btns = {}
  for _, b in ipairs(builds) do
    local isSel = build and b.id == build.id
    local badge, badgeHex = roleBadge(b)
    local label
    if isSel then
      label = "|cffe0a940" .. badge .. " " .. b.name .. " (" .. b.split .. ")|r"
    else
      label = "|cff" .. badgeHex .. badge .. "|r |cffdddad4" .. b.name .. "|r |cff888c94(" .. b.split .. ")|r"
    end
    local function selectThis()
      if isOwn then
        local store = ns.charStore and ns.charStore()
        if store then store.talentBuild = b.id end
      else
        viewBuild[activeClass] = b.id
      end
    end
    btns[#btns + 1] = {
      text = label,
      tip = b.spec .. " - " .. b.tag .. " (" .. b.split .. ")\n" .. b.summary .. "\nLeft-click: Inspect  |  Right-click: Load into planner",
      onClick = function()
        selectThis()
        refresh()
      end,
      onRightClick = function()
        selectThis()
        loadFromBuild(activeClass, b)
        if ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
        refresh()
      end,
    }
  end
  ui:Buttons(btns, 2)

  -- Selected template overview
  if build then
    local tc = tagColor(build.tag)
    ui:Card({
      icon = ICON,
      stripe = tc,
      title = build.name .. C.GREY .. "  (" .. build.spec .. " " .. build.split .. ")|r",
      sub = build.summary,
      tag = build.tag:upper(),
      tagColor = tc,
      button = {
        text = "Load",
        tip = "Load \"" .. build.name .. "\" (" .. build.split .. ") into the 3-tree planner above",
        onClick = function()
          loadFromBuild(activeClass, build)
          if ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
          refresh()
        end,
      },
    })

    if isOwn then
      local matchColor = pct >= 80 and "green" or (pct >= 40 and "gold" or "blue")
      ui:Bar({
        label = "Core build progress",
        value = matched,
        max = math.max(1, total),
        text = matched .. " / " .. total .. " core pts (" .. pct .. "%)",
        color = matchColor,
      })

      if #missing > 0 then
        ui:Header("Core talents to pick up", #missing .. " remaining")
        local nextShown = 0
        for _, m in ipairs(missing) do
          local tree = trees[m.name] or build.spec
          local tag, tagColor, stripe
          if m.cur > 0 then
            tag, tagColor, stripe = "IN PROGRESS", "gold", "gold"
          elseif m.avail and nextShown < 3 then
            nextShown = nextShown + 1
            tag, tagColor, stripe = "NEXT", "blue", "blue"
          else
            tag, tagColor, stripe = "CORE", "grey", nil
          end
          ui:Card({
            icon = ns.UI.ICONS.star,
            stripe = stripe,
            title = m.name,
            sub = tree .. " tree",
            right = m.cur .. " / " .. m.target,
            tag = tag,
            tagColor = tagColor,
          })
        end
      else
        ui:Card({
          icon = ns.UI.ICONS.star,
          stripe = "green",
          title = "All core talents maxed",
          sub = "Spend remaining points in the flex talents below to match your gear and group.",
          tag = "COMPLETE",
          tagColor = "green",
        })
      end

      if #done > 0 then
        local parts = {}
        for _, d in ipairs(done) do
          parts[#parts + 1] = C.GREEN .. d.name .. "|r" .. C.GREY .. " (" .. d.cur .. "/" .. d.target .. ")|r"
        end
        ui:Header("Core talents complete", #done .. " maxed")
        ui:Text(table.concat(parts, C.GREY .. ",  |r"))
      end
    else
      -- Other class preview: compact core talent list
      local parts = {}
      for _, entry in ipairs(build.core or {}) do
        parts[#parts + 1] = C.WHITE .. entry[1] .. "|r" .. C.GREY .. " (" .. (entry[2] or 1) .. ")|r"
      end
      ui:Header("Core talents", #(build.core or {}) .. " picks")
      ui:Text(table.concat(parts, C.GREY .. ",  |r"))
    end

    -- Flex / situational talents
    if build.flex and #build.flex > 0 then
      local parts = {}
      for _, name in ipairs(build.flex) do
        local cur = 0
        if isOwn then
          local t = lookupPlayer(byExact, byLower, name)
          cur = (t and tonumber(t.v)) or 0
        end
        if cur > 0 then
          parts[#parts + 1] = C.GREEN .. name .. " (" .. cur .. ")|r"
        else
          parts[#parts + 1] = C.WHITE .. name .. "|r"
        end
      end
      ui:Header("Flex & situational points", "remaining points")
      ui:Text(table.concat(parts, C.GREY .. ",  |r"))
      ui:Text("Adjust flex points for spell hit cap, survivability, PvP utility, or dungeon AoE.", "small")
    end
  end

  -- Optional full list of currently spent talents (for player's own class)
  if showSpent and isOwn then
    ui:Header("Your spent talents", spent .. " points")
    local any = false
    for _, t in ipairs((snap and snap.talents) or {}) do
      if (tonumber(t.v) or 0) > 0 then
        any = true
        local tree = trees[t.n] or ""
        ui:KV(t.n .. (tree ~= "" and (C.GREY .. " (" .. tree .. ")|r") or ""), t.v .. " / " .. (t.max or "?"))
      end
    end
    if not any then ui:Text("No talent points spent yet.", "small") end
  end

  ui:Finish()
end

ns.talentsMod = {
  scoreBuild = scoreBuild,
  selectedBuild = selectedBuild,
  canAddPoint = canAddPoint,
  canRemovePoint = canRemovePoint,
  addPoint = addPoint,
  removePoint = removePoint,
  resetTree = resetTree,
  resetAll = resetAll,
  treePoints = treePoints,
  totalPoints = totalPoints,
  loadFromBuild = loadFromBuild,
  filterBuilds = filterBuilds,
  buildCategory = buildCategory,
  tagColor = tagColor,
  setViewClass = function(cls) viewClass = cls end,
  setViewCat = function(cat) viewCat = cat or "all" end,
  getViewCat = function() return viewCat end,
}

ns.RegisterTab({
  id = "talents",
  title = "Talents",
  order = 35,
  icon = ICON,
  render = render,
  toggle = {
    label = function() return showSpent and "Hide spent" or "Show spent" end,
    onClick = function() showSpent = not showSpent end,
  },
})

SLASH_FOREVERLEDGERTALENTS1 = "/talents"
SlashCmdList.FOREVERLEDGERTALENTS = function(msg)
  if msg and msg ~= "" then
    for tok in msg:gmatch("%S+") do
      local low = tok:lower()
      if low == "all" or low == "pvp" or low == "pve" or low == "leveling" then
        viewCat = low
      elseif low == "lvl" then
        viewCat = "leveling"
      else
        for _, info in ipairs(CLASSES) do
          if info.name:lower() == low then viewClass = info.name; break end
        end
      end
    end
  end
  if ns.openLedgerTab then ns.openLedgerTab("talents") end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function()
  seededOwn = false
  if ns.RefreshIfShowing then ns.RefreshIfShowing("talents") end
end)
