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
local DEFAULT_GOAL, GOAL_LEVEL, MAX_GOAL = MOUNT.costCopper or 1000000, MOUNT.level or 40, 50000000   -- Forever riding cost (100g, mount included)
local CLOTH = { [2589] = "Linen", [2592] = "Wool", [4306] = "Silk", [4338] = "Mageweave", [14047] = "Runecloth", [14256] = "Felcloth" }
local ENCHANT_MATS = { [10940] = 1, [11083] = 1, [11137] = 1, [11176] = 1, [16204] = 1,               -- dusts
  [10938] = 1, [10939] = 1, [10998] = 1, [11082] = 1, [11134] = 1, [11135] = 1, [11174] = 1, [11175] = 1, -- essences
  [16202] = 1, [16203] = 1, [10978] = 1, [11084] = 1, [11138] = 1, [11139] = 1, [11177] = 1, [11178] = 1, -- shards
  [14343] = 1, [14344] = 1, [20725] = 1 }
local CLASS_TRADE, CLASS_RECIPE, CLASS_WEAPON, CLASS_ARMOR = 7, 9, 2, 4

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
  local r = { junk = {}, ah = {}, gear = {}, vendor = {}, junkValue = 0, vendorValue = 0, ahValue = 0,
    matStacks = 0, pending = pending, items = #order }
  for _, e in ipairs(order) do
    e.value = (e.noValue and 0 or e.sell) * e.count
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
  local p = { goal = g.goal, goalLevel = GOAL_LEVEL, money = snap.money or 0 }
  if L < GOAL_LEVEL then p.train, p.trainCount = M.trainingTo(snap, GOAL_LEVEL) else p.train, p.trainCount = 0, 0 end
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
local function setGoal(v)
  goldStore().goal = math.max(0, math.min(MAX_GOAL, v))
  ns.RefreshIfShowing("gold")
end

local BUTTONS = {
  { "-10g", function(g) return g - 100000 end }, { "-1g", function(g) return g - 10000 end },
  { "+1g", function(g) return g + 10000 end }, { "+10g", function(g) return g + 100000 end },
  { "Reset " .. math.floor(DEFAULT_GOAL / 10000) .. "g", function() return DEFAULT_GOAL end },
}
local ICONS = ns.UI and ns.UI.ICONS or {}
local ROW_H = 22

-- Goal buttons: created once on the tab frame, placed into the flow by ui:Place each render
local function buildWidgets(frame)
  if frame.fl_goldRow then return end
  local row = CreateFrame("Frame", nil, frame)
  row:SetSize(ns.CONTENT_WIDTH or 450, ROW_H)
  local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("LEFT", 4, 0)
  label:SetText("Change goal:")
  local x = 80
  frame.fl_goldBtns = {}
  for i, def in ipairs(BUTTONS) do
    local w = i == #BUTTONS and 80 or 48
    local b = (ns.UI and ns.UI.MakeButton) and ns.UI.MakeButton(row, w, 20, def[1])
      or CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    b:SetSize(w, 20)
    b:SetPoint("LEFT", x, 0)
    b:SetText(def[1])
    b:SetScript("OnClick", function() setGoal(def[2](goldStore().goal)) end)
    x = x + w + 4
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

  ui:Stats({
    { label = "You have", value = ns.money(p.money), color = "gold" },
    { label = "Need by " .. p.goalLevel, value = ns.money(p.need), color = "white",
      tooltip = "Mount " .. ns.money(p.goal) .. " + class training " .. ns.money(p.train) },
    { label = "Still to save", value = p.short > 0 and ns.money(p.short) or "Covered",
      color = p.short > 0 and "orange" or "green" },
    { label = "Per level", value = (p.short > 0 and p.levels > 0) and ns.money(math.ceil(p.short / p.levels)) or "-",
      color = "blue", tooltip = p.levels > 0 and ("Over the next " .. p.levels .. " levels") or nil },
  })

  -- Mount fund
  ui:Header("Mount fund", "goal " .. ns.money(p.goal) .. " by level " .. p.goalLevel)
  ui:Bar({ label = "Saved toward the mount", value = p.money, max = p.goal > 0 and p.goal or 1,
    text = ns.money(p.money) .. " / " .. ns.money(p.goal) .. "  (" .. math.floor(pct * 100) .. "%)", color = "gold" })
  ui:Place(frame.fl_goldRow, ROW_H)
  if p.levels > 0 then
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
    ui:Text(C.GREEN .. "Covered! Don't spend it before " .. p.goalLevel .. ".|r", "small")
  end
  if snap.classFile == "WARLOCK" or snap.classFile == "PALADIN" then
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

  -- Bags
  local b = M.scanBags()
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
  if p.levels > 0 and p.short > 0 then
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
  snap.gold = { goal = p.goal, goalLevel = p.goalLevel, trainTo40 = p.train, needBy40 = p.need, short = p.short,
    perHour = p.perHour and math.floor(p.perHour) or nil, junkValue = b.junkValue, vendorValue = b.vendorValue,
    ahValue = b.ahValue, matStacks = b.matStacks, ah = top }
end)
