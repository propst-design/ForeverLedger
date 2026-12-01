-- Forever Ledger: minimap button bag.
-- Every LibDBIcon minimap button (Questie, RareScanner, Spoken, Leatrix, ...) moves into one
-- dropdown behind a single bag button. Buttons are borrowed, not rebuilt: each one keeps its
-- own clicks and tooltip, and goes back to the minimap exactly as it was when released.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Bag.lua"] = true -- restart check (ForeverLedger.lua)

local BAG = "ForeverLedgerBag"
local SIZE, GAP, PAD, PER_ROW = 31, 4, 8, 4
local CLOSE_DELAY = 1.0 -- seconds after the pointer leaves before the dropdown closes

local bag = { collected = {}, saved = {} }
ns.bag = bag
local panel, empty

local function say(msg) if ns.say then ns.say(msg) end end
local function icons() return LibStub and LibStub("LibDBIcon-1.0", true) end

local function db()
  ForeverLedgerDB = ForeverLedgerDB or {}
  local b = ForeverLedgerDB.bag
  if type(b) ~= "table" then b = {}; ForeverLedgerDB.bag = b end
  if b.enabled == nil then b.enabled = true end
  if b.minimapPos == nil then b.minimapPos = 225 end
  b.exclude = b.exclude or {}
  return b
end

-- LibDBIcon locks each button at MEDIUM strata (SetFixedFrameStrata/Level), which would leave it
-- drawn underneath the bag panel. Unlock, move, lock again.
local function setLayer(b, strata, level)
  if b.SetFixedFrameStrata then b:SetFixedFrameStrata(false) end
  if b.SetFixedFrameLevel then b:SetFixedFrameLevel(false) end
  b:SetFrameStrata(strata)
  b:SetFrameLevel(level)
  if b.SetFixedFrameStrata then b:SetFixedFrameStrata(true) end
  if b.SetFixedFrameLevel then b:SetFixedFrameLevel(true) end
end

local function sortedNames()
  local list = {}
  for name, button in pairs(bag.collected) do
    if not (button.db and button.db.hide) and button:IsShown() then list[#list + 1] = name end
  end
  table.sort(list, function(a, b)
    if a == "ForeverLedger" or b == "ForeverLedger" then return a == "ForeverLedger" end
    return a:lower() < b:lower()
  end)
  return list
end

-- Opens away from the screen edge the bag button is nearest to.
local function anchorPanel()
  local owner = icons() and icons():GetMinimapButton(BAG)
  if not (panel and owner and UIParent) then return end
  local x, y = owner:GetCenter()
  local w, h = UIParent:GetWidth(), UIParent:GetHeight()
  local right, top = (x or 0) > w / 2, (y or 0) > h / 2
  local v1, v2 = top and "TOP" or "BOTTOM", top and "BOTTOM" or "TOP"
  local h1, h2 = right and "RIGHT" or "LEFT", right and "RIGHT" or "LEFT"
  panel:ClearAllPoints()
  panel:SetPoint(v1 .. h1, owner, v2 .. h2, 0, top and -2 or 2)
end

function bag.layout()
  if not panel then return end
  local list = sortedNames()
  local strata, level = panel:GetFrameStrata(), panel:GetFrameLevel() + 2
  for i, name in ipairs(list) do
    local b = bag.collected[name]
    local col, row = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + col * (SIZE + GAP), -(PAD + row * (SIZE + GAP)))
    setLayer(b, strata, level)
  end
  local cols = math.max(1, math.min(PER_ROW, #list))
  local rows = math.max(1, math.ceil(#list / PER_ROW))
  panel:SetSize(PAD * 2 + cols * SIZE + (cols - 1) * GAP, PAD * 2 + rows * SIZE + (rows - 1) * GAP)
  if empty then if #list == 0 then empty:Show() else empty:Hide() end end
  bag.count = #list
end

local function buildPanel()
  if panel then return end
  local template = BackdropTemplateMixin and "BackdropTemplate" or nil
  panel = CreateFrame("Frame", "ForeverLedgerBagPanel", UIParent, template)
  panel:SetFrameStrata("DIALOG")
  panel:SetClampedToScreen(true)
  panel:Hide()
  if ns.UI and ns.UI.StyleWindow then
    ns.UI.StyleWindow(panel, { headerHeight = 14, noTopLine = true })
  elseif panel.SetBackdrop then
    panel:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
    panel:SetBackdropBorderColor(0.55, 0.45, 0.3, 1)
  end
  empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  empty:SetPoint("CENTER")
  empty:SetText("Empty")
  if UISpecialFrames then table.insert(UISpecialFrames, "ForeverLedgerBagPanel") end -- Escape closes it

  local idle = 0
  panel:SetScript("OnShow", function() idle = 0 end)
  panel:SetScript("OnUpdate", function(self, elapsed)
    if db().stayOpen then return end
    local owner = icons() and icons():GetMinimapButton(BAG)
    if self:IsMouseOver() or (owner and owner:IsMouseOver()) then idle = 0; return end
    idle = idle + (elapsed or 0)
    if idle >= CLOSE_DELAY then self:Hide() end
  end)
end

-- Borrow one button into the bag.
function bag.collect(name)
  local lib = icons()
  if not lib or name == BAG or bag.collected[name] or not db().enabled then return end
  if db().exclude[name:lower()] then return end
  local b = lib:GetMinimapButton(name)
  if not b then return end
  buildPanel()
  bag.saved[name] = {
    parent = b:GetParent(), strata = b:GetFrameStrata(), level = b:GetFrameLevel(),
    mouseover = b.showOnMouseover,
  }
  bag.collected[name] = b
  -- Leatrix "Hide addon buttons" fades buttons out until the minimap is hovered; inside the bag
  -- they must stay visible. The request is remembered and handed back on release.
  b.showOnMouseover = false
  if b.fadeOut then b.fadeOut:Stop() end
  b:SetAlpha(1)
  b:SetScript("OnDragStart", nil) -- dragging would drop it back on the minimap ring
  b:SetScript("OnDragStop", nil)
  b:SetParent(panel)
  bag.layout()
end

-- Hand a button back to the minimap, as it was.
function bag.release(name)
  local lib, b, s = icons(), bag.collected[name], bag.saved[name]
  if not (lib and b) then return end
  bag.collected[name], bag.saved[name] = nil, nil
  b:SetParent(s and s.parent or Minimap)
  if s then setLayer(b, s.strata, s.level) end
  lib:Refresh(name) -- puts it back on the ring and restores dragging (respecting its lock)
  if s and s.mouseover then lib:ShowOnEnter(name, true) end
  bag.layout()
end

function bag.collectAll()
  local lib = icons()
  if not lib then return end
  for _, name in ipairs(lib:GetButtonList()) do bag.collect(name) end
end

function bag.releaseAll()
  local names = {}
  for name in pairs(bag.collected) do names[#names + 1] = name end
  for _, name in ipairs(names) do bag.release(name) end
  if panel then panel:Hide() end
end

function bag.setEnabled(on)
  db().enabled = on and true or false
  if on then bag.collectAll() else bag.releaseAll() end
end

-- excluded = true keeps that button on the minimap
function bag.setExcluded(name, excluded)
  db().exclude[name:lower()] = excluded and true or nil
  if excluded then bag.release(name) else bag.collect(name) end
end

function bag.isExcluded(name) return db().exclude[name:lower()] and true or false end
function bag.isEnabled() return db().enabled and true or false end
function bag.stayOpen(v) if v ~= nil then db().stayOpen = v or nil end return db().stayOpen and true or false end
function bag.names()
  local lib, out = icons(), {}
  if not lib then return out end
  for _, n in ipairs(lib:GetButtonList()) do if n ~= BAG then out[#out + 1] = n end end
  table.sort(out, function(a, b) return a:lower() < b:lower() end)
  return out
end

function bag.toggle()
  buildPanel()
  if panel:IsShown() then panel:Hide(); return end
  bag.layout(); anchorPanel(); panel:Show()
end

-- Keep borrowed buttons in the bag when their addon (or another library copy) moves them.
local hooked
local function hookLibrary(lib)
  if hooked == lib then return end
  hooked = lib
  local function relayout(_, name) if bag.collected[name] then bag.layout() end end
  hooksecurefunc(lib, "Show", relayout)
  hooksecurefunc(lib, "Hide", relayout)
  hooksecurefunc(lib, "Refresh", function(_, name)
    local b = bag.collected[name]
    if b then b:SetScript("OnDragStart", nil); b:SetScript("OnDragStop", nil); bag.layout() end
  end)
  hooksecurefunc(lib, "SetButtonRadius", function() bag.layout() end)
  hooksecurefunc(lib, "ShowOnEnter", function(_, name, value)
    local b = bag.collected[name]
    if not b then return end
    bag.saved[name].mouseover = value and true or false
    b.showOnMouseover = false
    if b.fadeOut then b.fadeOut:Stop() end
    b:SetAlpha(1)
  end)
  lib.RegisterCallback(bag, "LibDBIcon_IconCreated", function(_, _, name)
    -- Next frame, so the creating addon (and Leatrix) finish setting the button up first.
    if C_Timer then C_Timer.After(0, function() bag.collect(name) end) else bag.collect(name) end
  end)
end

local function tooltip(tt)
  tt:AddLine("Addon buttons")
  tt:AddLine((bag.count or 0) .. " button" .. (bag.count == 1 and "" or "s") .. " in the bag", 1, 1, 1)
  tt:AddLine("Left-click: open or close", 0.8, 0.8, 0.8)
  tt:AddLine("Right-click: keep it open" .. (db().stayOpen and " (on)" or ""), 0.8, 0.8, 0.8)
  tt:AddLine("/ledger bag help: settings", 0.6, 0.6, 0.6)
end

local function registerBagButton(lib)
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  if not LDB or lib:IsRegistered(BAG) then return end
  local obj = LDB:NewDataObject(BAG, {
    type = "launcher", text = "Addon buttons", icon = "Interface\\Icons\\INV_Misc_Bag_10",
    OnClick = function(_, button)
      if button == "RightButton" then
        db().stayOpen = not db().stayOpen or nil
        if db().stayOpen and not (panel and panel:IsShown()) then bag.toggle() end
        say(db().stayOpen and "button bag stays open. Right-click again to let it close on its own."
          or "button bag closes when your mouse leaves it.")
      else
        bag.toggle()
      end
    end,
    OnTooltipShow = tooltip,
  })
  if obj then lib:Register(BAG, obj, db()) end
end

function bag.setup()
  local lib = icons()
  if not lib or not hooksecurefunc then return end
  hookLibrary(lib)
  registerBagButton(lib)
  if db().enabled then bag.collectAll() end
end

-- /ledger bag [on | off | list | <button name>]
function ns.bagCommand(rest)
  rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local lib = icons()
  if not lib then say("the button bag needs LibDBIcon, which didn't load.") return end
  local s = db()
  if rest == "" then
    bag.toggle()
  elseif rest == "on" or rest == "off" then
    bag.setEnabled(rest == "on")
    say(s.enabled and "button bag on: addon buttons are collected behind the bag button."
      or "button bag off: addon buttons are back on the minimap.")
  elseif rest == "list" then
    local names = lib:GetButtonList()
    table.sort(names)
    for _, name in ipairs(names) do
      if name ~= BAG then
        say("  " .. name .. ": " .. (bag.collected[name] and "in the bag" or s.exclude[name:lower()] and "kept on the minimap" or "on the minimap"))
      end
    end
  elseif rest == "help" then
    say("/ledger bag: open or close the bag")
    say("/ledger bag list: every addon button and where it is")
    say("/ledger bag <name>: keep that button on the minimap, or put it back in the bag")
    say("/ledger bag off (or on): turn the bag off or back on")
  else
    local match
    for _, name in ipairs(lib:GetButtonList()) do
      if name ~= BAG and name:lower():find(rest, 1, true) then
        if name:lower() == rest then match = name; break end
        match = match or name
      end
    end
    if not match then say("no addon button matches \"" .. rest .. "\". Try /ledger bag list.") return end
    local key = match:lower()
    if s.exclude[key] then
      bag.setExcluded(match, false)
      say(match .. " is back in the bag.")
    else
      bag.setExcluded(match, true)
      say(match .. " stays on the minimap now.")
    end
  end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
  -- A moment after login, once every addon (and Leatrix's own minimap pass) has set its button up.
  if C_Timer then C_Timer.After(1, bag.setup) else bag.setup() end
end)
