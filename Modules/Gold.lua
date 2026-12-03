-- Forever Ledger module: Gold
-- Mount fund (editable goal), trainer costs to level 40, income by day (from the Session
-- module), and a "worth selling" breakdown of the bags. Read-only: never sells anything
-- (Leatrix Plus already auto-sells junk and repairs).
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Gold.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

local M = {}
ns.Gold = M

local MOUNT = (ns.FOREVER and ns.FOREVER.mount) or {}
local DEFAULT_GOAL, GOAL_LEVEL, MAX_GOAL = MOUNT.costCopper or 1000000, MOUNT.level or 40, 9999990000 -- Forever riding cost (100g) up to 999,999g
local CLOTH = { [2589] = "Linen", [2592] = "Wool", [4306] = "Silk", [4338] = "Mageweave", [14047] = "Runecloth", [14256] = "Felcloth" }
local ENCHANT_MATS = { [10940] = 1, [11083] = 1, [11137] = 1, [11176] = 1, [16204] = 1,               -- dusts
  [10938] = 1, [10939] = 1, [10998] = 1, [11082] = 1, [11134] = 1, [11135] = 1, [11174] = 1, [11175] = 1, -- essences
  [16202] = 1, [16203] = 1, [10978] = 1, [11084] = 1, [11138] = 1, [11139] = 1, [11177] = 1, [11178] = 1, -- shards
  [14343] = 1, [14344] = 1, [20725] = 1 }
local CLASS_CONSUMABLE, CLASS_TRADE, CLASS_RECIPE, CLASS_WEAPON, CLASS_ARMOR, CLASS_QUEST = 0, 7, 9, 2, 4, 12

local function goldStore()
  local s = ns.charStore()
  s.gold = s.gold or {}
  s.gold.goal = s.gold.goal or DEFAULT_GOAL
  return s.gold
end

local function hasSkill(snap, name)
  for _, s in ipairs(snap and snap.skills or {}) do if s.n == name then return s.v end end
end

------------------------------------------------------------------------------
-- Bag scan (cached; marked dirty by bag events)
------------------------------------------------------------------------------
local cache, dirty = nil, true

local function itemInfo(id)
  local name, _, quality, _, _, _, subType, _, equipLoc, _, sellPrice, classID, subclassID =
    safe(C_Item and C_Item.GetItemInfo, id)
  if not name then
    name, _, quality, _, _, _, subType, _, equipLoc, _, sellPrice, classID, subclassID = safe(GetItemInfo, id)
  end
  if not name then return nil end
  return { name = name, quality = quality or 1, subType = subType, equipLoc = equipLoc, sell = sellPrice or 0,
    classID = classID, subclassID = subclassID }
end

local function slotInfo(bag, slot)
  local info = safe(C_Container and C_Container.GetContainerItemInfo, bag, slot)
  if type(info) == "table" then return info.itemID, info.stackCount or 1, info.hasNoValue end
end

function M.scanBags()
  if cache and not dirty then return cache end
  local byId, order, pending = {}, {}, 0
  local bags = NUM_BAG_SLOTS or 4
  for bag = 0, bags do
    local n = safe(C_Container and C_Container.GetContainerNumSlots, bag) or 0
    for slot = 1, n do
      local id, count, noValue = slotInfo(bag, slot)
      if id then
        local e = byId[id]
        if not e then
          local info = itemInfo(id)
          if not info then
            pending = pending + 1
            safe(C_Item and C_Item.RequestLoadItemDataByID, id)
          else
            e = info; e.id = id; e.count = 0; e.stacks = 0; e.noValue = noValue
            byId[id] = e; order[#order + 1] = e
          end
        end
        if e then e.count, e.stacks = e.count + count, e.stacks + 1 end
      end
    end
  end
  local r = { junk = {}, ah = {}, gear = {}, vendor = {}, questItems = {},
    junkValue = 0, vendorValue = 0, ahValue = 0,
    matStacks = 0, pending = pending, items = #order,
    slots = { total = 0, trade = 0, gear = 0, consumable = 0, quest = 0, junk = 0, other = 0 } }
  for _, e in ipairs(order) do
    e.value = (e.noValue and 0 or e.sell) * e.count
    r.slots.total = r.slots.total + e.stacks
    if e.classID == CLASS_QUEST then
      r.slots.quest = r.slots.quest + e.stacks
      r.questItems[#r.questItems + 1] = e
    elseif e.quality == 0 and e.value > 0 then
      r.slots.junk = r.slots.junk + e.stacks
    elseif e.classID == CLASS_TRADE or e.classID == CLASS_RECIPE or CLOTH[e.id] or ENCHANT_MATS[e.id] then
      r.slots.trade = r.slots.trade + e.stacks
    elseif e.classID == CLASS_WEAPON or e.classID == CLASS_ARMOR then
      r.slots.gear = r.slots.gear + e.stacks
    elseif e.classID == CLASS_CONSUMABLE then
      r.slots.consumable = r.slots.consumable + e.stacks
    else
      r.slots.other = r.slots.other + e.stacks
    end
    if CLOTH[e.id] then e.kind = "cloth"
    elseif ENCHANT_MATS[e.id] then e.kind = "enchanting"
    elseif e.classID == CLASS_TRADE then e.kind = "trade"
    elseif e.classID == CLASS_RECIPE then e.kind = "recipe" end
    if e.kind then
      r.ah[#r.ah + 1] = e; r.ahValue = r.ahValue + e.value
      if e.kind ~= "recipe" then r.matStacks = r.matStacks + e.stacks end
    elseif e.quality == 0 and e.value > 0 then
      r.junk[#r.junk + 1] = e; r.junkValue = r.junkValue + e.value
    elseif (e.classID == CLASS_WEAPON or e.classID == CLASS_ARMOR) and e.quality >= 2 then
      r.gear[#r.gear + 1] = e
    elseif e.value > 0 then
      r.vendor[#r.vendor + 1] = e; r.vendorValue = r.vendorValue + e.value
    end
  end
  local byValue = function(a, b) return a.value > b.value end
  table.sort(r.junk, byValue); table.sort(r.ah, byValue); table.sort(r.gear, byValue); table.sort(r.vendor, byValue)
  cache = r
  dirty = pending > 0      -- re-scan next time if some items weren't cached yet
  return r
end

------------------------------------------------------------------------------
-- Money maths
------------------------------------------------------------------------------
local trainCache = {}
-- Trainer cost of every class spell from now up to `toLevel` (excludes books, quests, talents)
function M.trainingTo(snap, toLevel)
  toLevel = toLevel or GOAL_LEVEL
  local key = (snap.level or 0) .. ":" .. (snap.trainNow and snap.trainNow.count or 0) .. ":" .. toLevel
  if trainCache.key == key then return trainCache.cost, trainCache.count end
  local cost, count = 0, 0
  for _, row in ipairs((ns.classSpells(snap))) do
    if (row.status == "train" or row.status == "future") and row.sp.cost and row.sp.level <= toLevel then
      cost, count = cost + row.sp.cost, count + 1
    end
  end
  trainCache = { key = key, cost = cost, count = count }
  return cost, count
end

-- Recent gold/hour: last 7 days of session data (includes the live session)
function M.recentRate()
  if not (ns.Session and ns.Session.days) then return nil end
  local c, secs = 0, 0
  for _, d in ipairs(ns.Session.days(7)) do c, secs = c + d.c, secs + d.secs end
  if secs < 600 then return nil end
  return c / secs * 3600, secs
end

function M.plan(snap)
  local g = goldStore()
  local L = snap.level or 1
  local isCustom = (g.goalName and g.goalName ~= "") or (g.goal ~= DEFAULT_GOAL)
  local p = {
    goal = g.goal,
    goalName = (g.goalName and g.goalName ~= "") and g.goalName or nil,
    isCustom = isCustom,
    goalLevel = GOAL_LEVEL,
    money = snap.money or 0,
  }
  if not isCustom and L < GOAL_LEVEL then
    p.train, p.trainCount = M.trainingTo(snap, GOAL_LEVEL)
  else
    p.train, p.trainCount = 0, 0
  end
  p.need = p.goal + p.train
  p.short = math.max(0, p.need - p.money)
  p.levels = math.max(0, GOAL_LEVEL - L)
  p.perHour = M.recentRate()
  if p.short > 0 and p.perHour and p.perHour > 0 then p.hours = p.short / p.perHour end
  return p
end

------------------------------------------------------------------------------
-- Tab
------------------------------------------------------------------------------
local function setGoal(v, name)
  local g = goldStore()
  g.goal = math.max(0, math.min(MAX_GOAL, math.floor(v or 0)))
  if name ~= nil then
    local trimmed = tostring(name):match("^%s*(.-)%s*$")
    g.goalName = trimmed ~= "" and trimmed or nil
  end
  ns.RefreshIfShowing("gold")
end
M.setGoal = setGoal

local function resetGoal()
  local g = goldStore()
  g.goal = DEFAULT_GOAL
  g.goalName = nil
  ns.RefreshIfShowing("gold")
end

local BUTTONS = {
  { "-100g", function(g) return g - 1000000 end },
  { "-10g",  function(g) return g - 100000 end },
  { "+10g",  function(g) return g + 100000 end },
  { "+100g", function(g) return g + 1000000 end },
  { "Reset " .. math.floor(DEFAULT_GOAL / 10000) .. "g", function() return DEFAULT_GOAL end, true },
}
local ICONS = ns.UI and ns.UI.ICONS or {}
local ROW_H = 22
local CUSTOM_H = 26

local function makeInputBox(parent, w, h, maxChars, numeric)
  local UI = ns.UI
  local T = UI and UI.THEME
  local box = CreateFrame("Frame", nil, parent, UI and UI.TEMPLATE)
  box:SetSize(w, h)
  if box.SetBackdrop and UI then
    box:SetBackdrop(UI.BACKDROP)
    box:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    box:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end
  local eb = CreateFrame("EditBox", nil, box)
  eb:SetPoint("TOPLEFT", 6, -3)
  eb:SetPoint("BOTTOMRIGHT", -6, 3)
  eb:SetFontObject(ChatFontNormal)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(maxChars or 32)
  if numeric and eb.SetNumeric then eb:SetNumeric(true) end
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() eb:SetFocus() end)
  box.edit = eb
  return box, eb
end

-- Goal controls: custom amount + label input row + quick nudge buttons (created once per tab frame)
local function buildWidgets(frame)
  if frame.fl_goldRow then return end
  local w = ns.CONTENT_WIDTH or 450

  -- Custom gold goal input row: [Amount (g)] [Label (optional)] [Set Goal]
  local crow = CreateFrame("Frame", nil, frame)
  crow:SetSize(w, CUSTOM_H)

  local amtLabel = crow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  amtLabel:SetPoint("LEFT", 4, 0)
  amtLabel:SetText("Custom:")

  local amtBox, amtEdit = makeInputBox(crow, 72, 22, 7, false)
  amtBox:SetPoint("LEFT", amtLabel, "RIGHT", 6, 0)

  local gUnit = crow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  gUnit:SetPoint("LEFT", amtBox, "RIGHT", 3, 0)
  gUnit:SetText(C.GOLD .. "g|r")

  local nameBox, nameEdit = makeInputBox(crow, w - 220, 22, 40, false)
  nameBox:SetPoint("LEFT", gUnit, "RIGHT", 8, 0)

  local setBtn = (ns.UI and ns.UI.MakeButton) and ns.UI.MakeButton(crow, 68, 22, "Set Goal", { tipAnchor = "ANCHOR_TOP" })
    or CreateFrame("Button", nil, crow, "UIPanelButtonTemplate")
  setBtn:SetPoint("LEFT", nameBox, "RIGHT", 6, 0)
  setBtn.tip = "Set a custom gold goal (amount in gold + optional goal name)"

  local function applyCustom()
    local raw = (amtEdit:GetText() or ""):gsub("[^%d%.]", "")
    local num = tonumber(raw)
    local label = nameEdit:GetText() or ""
    if not num or num < 0 then
      if ns.say then ns.say("Enter a gold amount (e.g. 250 or 1000).") end
      return
    end
    setGoal(math.floor(num * 10000 + 0.5), label)
    if ns.UI and ns.UI.PlaySound then ns.UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
    amtEdit:ClearFocus()
    nameEdit:ClearFocus()
  end

  setBtn:SetScript("OnClick", applyCustom)
  amtEdit:SetScript("OnEnterPressed", applyCustom)
  nameEdit:SetScript("OnEnterPressed", applyCustom)

  frame.fl_customGoalRow = crow
  frame.fl_customGoalAmt = amtEdit
  frame.fl_customGoalName = nameEdit

  -- Quick nudge buttons row
  local row = CreateFrame("Frame", nil, frame)
  row:SetSize(w, ROW_H)
  local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("LEFT", 4, 0)
  label:SetText("Quick nudge:")
  local x = 80
  frame.fl_goldBtns = {}
  for i, def in ipairs(BUTTONS) do
    local bw = i == #BUTTONS and 84 or 52
    local b = (ns.UI and ns.UI.MakeButton) and ns.UI.MakeButton(row, bw, 20, def[1])
      or CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    b:SetSize(bw, 20)
    b:SetPoint("LEFT", x, 0)
    b:SetText(def[1])
    b:SetScript("OnClick", function()
      if def[3] then resetGoal() else setGoal(def[2](goldStore().goal)) end
    end)
    x = x + bw + 4
    frame.fl_goldBtns[i] = b
  end
  frame.fl_goldRow = row
end

local function itemIcon(id)
  return safe(C_Item and C_Item.GetItemIconByID, id) or safe(GetItemIcon, id) or ICONS.bag
end

local function itemTitle(e) return e.name .. (e.count > 1 and ("  x" .. e.count) or "") end
local function vendorText(e) return e.value > 0 and ("vendor " .. ns.money(e.value)) or "no vendor value" end

local function render(frame, snap)
  buildWidgets(frame)
  local ui = ns.UI.Begin(frame)
  local p = M.plan(snap)
  local pct = p.goal > 0 and math.min(1, p.money / p.goal) or 1
  local goalTitle = p.goalName or (p.isCustom and "Custom gold goal" or "Mount fund")

  -- Keep input boxes synced when not actively focused
  if frame.fl_customGoalAmt and (not frame.fl_customGoalAmt.HasFocus or not frame.fl_customGoalAmt:HasFocus()) then
    local gVal = p.goal / 10000
    frame.fl_customGoalAmt:SetText(gVal == math.floor(gVal) and tostring(math.floor(gVal)) or string.format("%.1f", gVal))
  end
  if frame.fl_customGoalName and (not frame.fl_customGoalName.HasFocus or not frame.fl_customGoalName:HasFocus()) then
    frame.fl_customGoalName:SetText(p.goalName or "")
  end

  if p.isCustom then
    ui:Stats({
      { label = "You have", value = ns.money(p.money), color = "gold" },
      { label = "Goal", value = ns.money(p.goal), color = "white", tooltip = goalTitle },
      { label = "Still to save", value = p.short > 0 and ns.money(p.short) or "Reached!",
        color = p.short > 0 and "orange" or "green" },
      { label = "Progress", value = math.floor(pct * 100) .. "%",
        color = pct >= 1 and "green" or "blue" },
    })
  else
    ui:Stats({
      { label = "You have", value = ns.money(p.money), color = "gold" },
      { label = "Need by " .. p.goalLevel, value = ns.money(p.need), color = "white",
        tooltip = "Mount " .. ns.money(p.goal) .. " + class training " .. ns.money(p.train) },
      { label = "Still to save", value = p.short > 0 and ns.money(p.short) or "Covered",
        color = p.short > 0 and "orange" or "green" },
      { label = "Per level", value = (p.short > 0 and p.levels > 0) and ns.money(math.ceil(p.short / p.levels)) or "-",
        color = "blue", tooltip = p.levels > 0 and ("Over the next " .. p.levels .. " levels") or nil },
    })
  end

  -- Gold goal section
  local subHdr = p.isCustom and ("goal " .. ns.money(p.goal)) or ("goal " .. ns.money(p.goal) .. " by level " .. p.goalLevel)
  ui:Header(goalTitle, subHdr)
  ui:Bar({
    label = "Saved toward " .. goalTitle,
    value = p.money,
    max = p.goal > 0 and p.goal or 1,
    text = ns.money(p.money) .. " / " .. ns.money(p.goal) .. "  (" .. math.floor(pct * 100) .. "%)",
    color = pct >= 1 and "green" or "gold",
  })
  ui:Place(frame.fl_customGoalRow, CUSTOM_H)
  ui:Place(frame.fl_goldRow, ROW_H)
  if not p.isCustom and p.levels > 0 then
    ui:KV("Class training to " .. p.goalLevel, ns.money(p.train) .. "  (" .. p.trainCount .. " ranks)")
    ui:KV("Gold needed by " .. p.goalLevel .. " (mount + training)", ns.money(p.need), "gold")
  end
  if p.short > 0 then
    if p.hours then
      ui:KV("At your recent " .. ns.money(math.floor(p.perHour)) .. "/hour", "about " .. ns.Session.dur(p.hours * 3600) .. " of play")
    elseif p.perHour and p.perHour <= 0 then
      ui:Text("You've spent more than you earned recently; selling materials below will help.", "small")
    end
  else
    ui:Text(C.GREEN .. (p.isCustom and ("Goal reached! You've saved " .. ns.money(p.goal) .. " for " .. goalTitle .. ".") or ("Covered! Don't spend it before " .. p.goalLevel .. ".")) .. "|r", "small")
  end
  if not p.isCustom and (snap.classFile == "WARLOCK" or snap.classFile == "PALADIN") then
    ui:Text("In Forever the Felsteed (Warlock) and Warhorse (Paladin) are free class quests at 40, so you may only need this if you want a racial mount too.", "small")
  end

  -- Income by day
  local days = ns.Session and ns.Session.days and ns.Session.days(7) or {}
  ui:Header("Income by day", #days > 0 and ("last " .. #days .. " day" .. (#days > 1 and "s" or "")) or nil)
  if #days == 0 then
    ui:Text("Builds up as you play (tracked by the Session tab).", "small")
  else
    local maxAbs = 1
    for _, d in ipairs(days) do maxAbs = math.max(maxAbs, math.abs(d.c)) end
    for _, d in ipairs(days) do
      local rate = d.secs >= 600 and ("   " .. ns.Session.smoney(d.c / d.secs * 3600) .. "/h") or ""
      ui:Bar({ label = d.d .. "   " .. ns.Session.dur(d.secs) .. rate, value = math.abs(d.c), max = maxAbs,
        text = ns.Session.smoney(d.c), color = d.c >= 0 and "green" or "red" })
    end
  end

  -- Bags: category breakdown + stale quest item check
  local b = M.scanBags()
  if b.slots and b.slots.total > 0 then
    local bagCap = math.max(b.slots.total, (snap and snap.bagTotal) or b.slots.total)
    ui:Header("What's eating your bags", b.slots.total .. " / " .. bagCap .. " slots used")
    local cats = {
      { label = "Trade Goods & Recipes", n = b.slots.trade,      color = "orange" },
      { label = "Consumables",           n = b.slots.consumable, color = "green" },
      { label = "Gear (Weapons / Armor)",n = b.slots.gear,       color = "blue" },
      { label = "Quest Items",           n = b.slots.quest,      color = "purple" },
      { label = "Grey Junk",             n = b.slots.junk,       color = "grey" },
    }
    for _, c in ipairs(cats) do
      if c.n > 0 then
        ui:Bar({
          label = c.label,
          value = c.n,
          max = bagCap,
          text = c.n .. " slot" .. (c.n == 1 and "" or "s"),
          color = c.color,
        })
      end
    end
    -- Check quest items against active quest titles & objectives
    if #(b.questItems or {}) > 0 then
      local activeText = {}
      for _, q in ipairs((snap and snap.quests) or {}) do
        if q.n then activeText[#activeText + 1] = q.n:lower() end
        if q.id and C_QuestLog and C_QuestLog.GetQuestObjectives then
          local objs = safe(C_QuestLog.GetQuestObjectives, q.id)
          for _, o in ipairs(type(objs) == "table" and objs or {}) do
            if type(o) == "table" and type(o.text) == "string" then
              activeText[#activeText + 1] = o.text:lower()
            end
          end
        end
      end
      local haystack = table.concat(activeText, "\n")
      local stale = {}
      for _, qi in ipairs(b.questItems) do
        local qn = (qi.name or ""):lower()
        if qn ~= "" and not haystack:find(qn, 1, true) then
          stale[#stale + 1] = qi
        end
      end
      if #stale > 0 then
        for i = 1, math.min(5, #stale) do
          local qi = stale[i]
          ui:Card({
            icon = itemIcon(qi.id),
            stripe = "orange",
            title = itemTitle(qi),
            sub = "Not listed in any active quest objective — check if from a dropped or finished quest.",
            tag = "STALE QUEST?",
            tagColor = "orange",
            right = qi.stacks .. " slot" .. (qi.stacks == 1 and "" or "s"),
          })
        end
      end
    end
  end

  local tailor, enchanter = hasSkill(snap, "Tailoring"), hasSkill(snap, "Enchanting")
  ui:Header("Bags: worth selling", b.pending > 0 and (b.pending .. " items still loading")
    or ("vendor value " .. ns.money(b.ahValue + b.vendorValue + b.junkValue)))
  if b.items == 0 then ui:Text("Nothing readable in your bags.", "small") end
  if #b.ah > 0 then
    ui:Text(C.ORANGE .. "Auction House, not the vendor|r  (vendor total only " .. ns.money(b.ahValue) .. ")", "small")
    for i = 1, math.min(8, #b.ah) do
      local e, note = b.ah[i], nil
      if e.kind == "cloth" then
        note = tailor and "You're a Tailor: keep what your next recipes need, AH the rest" or "Cloth sells well on the AH"
      elseif e.kind == "enchanting" then
        note = enchanter and "Enchanting mat: keep for skill-ups or AH" or "Enchanters buy these"
      elseif e.kind == "recipe" then note = "Recipe"
      else note = (e.subType and e.subType ~= "") and e.subType or "Trade good" end
      ui:Card({ icon = itemIcon(e.id), stripe = "orange", title = itemTitle(e), sub = note,
        tag = "AUCTION HOUSE", tagColor = "orange", right = vendorText(e) })
    end
  end
  if #b.gear > 0 then
    local note = enchanter and "Green+ gear: disenchant for mats, or AH" or "Green+ gear: AH, or vendor"
    for i = 1, math.min(5, #b.gear) do
      local e = b.gear[i]
      ui:Card({ icon = itemIcon(e.id), stripe = "blue", title = itemTitle(e), sub = note,
        tag = "AUCTION HOUSE", tagColor = "blue", right = vendorText(e) })
    end
  end
  if #b.vendor > 0 then
    for i = 1, math.min(5, #b.vendor) do
      local e = b.vendor[i]
      ui:Card({ icon = itemIcon(e.id), stripe = "grey", title = itemTitle(e), sub = e.subType ~= "" and e.subType or nil,
        tag = "VENDOR", tagColor = "grey", right = ns.money(e.value) })
    end
  end
  if #b.junk > 0 then
    ui:Card({ icon = ICONS.coin, stripe = "grey", dim = true,
      title = "Junk: " .. #b.junk .. " grey item" .. (#b.junk > 1 and "s" or ""),
      sub = "Sell these at any vendor", tag = "VENDOR", tagColor = "grey",
      right = ns.money(b.junkValue) })
  end
  ui:Finish()
end

ns.RegisterTab({ id = "gold", title = "Gold", order = 50, icon = ICONS.coin, render = render })

SLASH_FOREVERLEDGERGOLDGOAL1 = "/goldgoal"
SlashCmdList.FOREVERLEDGERGOLDGOAL = function(msg)
  local text = (msg or ""):match("^%s*(.-)%s*$")
  if text == "" then
    if ns.openLedgerTab then ns.openLedgerTab("gold") end
    return
  end
  if text:lower() == "reset" then
    resetGoal()
    if ns.say then ns.say("gold goal reset to " .. ns.money(DEFAULT_GOAL) .. " (Mount fund).") end
    return
  end
  local amtStr, label = text:match("^([%d%.]+)g?%s*(.*)$")
  local num = tonumber(amtStr)
  if not num or num < 0 then
    if ns.say then ns.say("Usage: /goldgoal <gold> [name]  (e.g. /goldgoal 1000 Epic Mount, or /goldgoal reset)") end
    return
  end
  local copper = math.floor(num * 10000 + 0.5)
  setGoal(copper, label)
  local g = goldStore()
  if ns.say then
    ns.say("gold goal set to " .. ns.money(g.goal) .. (g.goalName and (" (" .. g.goalName .. ")") or "") .. ".")
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "PLAYER_MONEY" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, event)
  if event ~= "PLAYER_MONEY" then dirty = true end
  if event == "GET_ITEM_INFO_RECEIVED" and cache and cache.pending == 0 then return end
  ns.RefreshIfShowing("gold")
end)

------------------------------------------------------------------------------
-- Advice and snapshot
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local p = M.plan(snap)
  if p.isCustom and p.short > 0 then
    local title = (p.goalName or "Gold goal") .. ": " .. math.ceil(p.short / 10000) .. "g to go"
    local body = "Goal " .. ns.money(p.goal) .. ", you have " .. ns.money(p.money) .. "."
    if p.hours then body = body .. " At " .. ns.money(math.floor(p.perHour)) .. "/hour that's about " .. ns.Session.dur(p.hours * 3600) .. " of play." end
    add(3, title, body, ICONS.coin)
  elseif not p.isCustom and p.levels > 0 and p.short > 0 then
    local body = "Mount " .. ns.money(p.goal) .. " + training " .. ns.money(p.train) .. ", you have " .. ns.money(p.money) .. "."
    if p.hours then body = body .. " At " .. ns.money(math.floor(p.perHour)) .. "/hour that's about " .. ns.Session.dur(p.hours * 3600) .. " of play." end
    add((snap.level or 0) >= 36 and 1 or 3, "You'll need ~" .. math.ceil(p.short / 10000) .. "g more by level " .. p.goalLevel, body, ICONS.coin)
  end
  local b = M.scanBags()
  if #b.ah > 0 then
    local names = {}
    for i = 1, math.min(3, #b.ah) do names[i] = b.ah[i].name end
    add(3, "Auction House instead of vendor: " .. #b.ah .. " item type" .. (#b.ah > 1 and "s" or ""),
      table.concat(names, ", ") .. (#b.ah > 3 and ", ..." or "") .. " sell for much more there than at a vendor.", itemIcon(b.ah[1].id))
  end
end)

ns.RegisterSnapshotHook(function(snap)
  local p = M.plan(snap)
  local b = M.scanBags()
  local top = {}
  for i = 1, math.min(5, #b.ah) do
    local e = b.ah[i]
    top[i] = { n = e.name, id = e.id, count = e.count, kind = e.kind, vendor = e.value }
  end
  snap.gold = { goal = p.goal, goalName = p.goalName, goalLevel = p.goalLevel, trainTo40 = p.train, needBy40 = p.need, short = p.short,
    perHour = p.perHour and math.floor(p.perHour) or nil, junkValue = b.junkValue, vendorValue = b.vendorValue,
    ahValue = b.ahValue, matStacks = b.matStacks, ah = top }
end)
