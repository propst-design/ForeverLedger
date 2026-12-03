-- Forever Ledger module: Quests
-- Quest log triage (not a map; Questie does maps and routes): groups the log by zone, puts
-- turn-ins first, colours by difficulty with the standard Classic rules, flags grey quests to
-- drop and red ones to come back to, and suggests which zone to focus next.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Quests.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe
local YELLOW = "|cffffff00"

------------------------------------------------------------------------------
-- Difficulty (Classic GetQuestDifficultyColor rules)
--   diff >= 5 red, >= 3 orange, >= -2 yellow, within green range green, else grey
------------------------------------------------------------------------------
local function greenRange(L)
  local r = safe(GetQuestGreenRange)
  if type(r) == "number" and r > 0 then return r end
  r = safe(UnitQuestTrivialLevelRange, "player")
  if type(r) == "number" and r > 0 then return r end
  -- Fallback: the Classic grey level is L - floor(L/10) - 5 (from level 6), so a quest
  -- is green while it is at most this many levels below the player.
  if L <= 5 then return L end
  return math.floor(L / 10) + 4
end

local function difficulty(qlv, L, range)
  local d = (qlv or L) - L
  if d >= 5 then return "red" elseif d >= 3 then return "orange" elseif d >= -2 then return "yellow"
  elseif -d <= range then return "green" end
  return "grey"
end
local DCOL = { red = C.RED, orange = C.ORANGE, yellow = YELLOW, green = C.GREEN, grey = C.GREY }

-- Log headers that are not zones (no "focus this zone" suggestion for them)
local NOT_ZONES = { Dungeon = true, Dungeons = true, Raid = true, Raids = true, Seasonal = true,
  Battlegrounds = true, Miscellaneous = true, Class = true, Professions = true, Elite = true, Other = true }

-- All 44 WoW: Forever leveling zones (40 Classic + 4 Forever new zones; see research/forever-world.md)
-- { name, min, max, fac ("A"|"H"|"B"), cont, isNew, note }
local LEVEL_ZONES = {
  { "Zephras Isle",          1, 12, "B", "Forever", true,  "Skyborne start" },
  { "Elwynn Forest",         1, 10, "A", "EK",      false },
  { "Dun Morogh",            1, 10, "A", "EK",      false },
  { "Teldrassil",            1, 10, "A", "Kalimdor",false },
  { "Durotar",               1, 10, "H", "Kalimdor",false },
  { "Mulgore",               1, 10, "H", "Kalimdor",false },
  { "Tirisfal Glades",       1, 10, "H", "EK",      false },
  { "Westfall",             10, 20, "A", "EK",      false },
  { "Loch Modan",           10, 20, "A", "EK",      false },
  { "Darkshore",            10, 20, "A", "Kalimdor",false },
  { "Silverpine Forest",    10, 20, "H", "EK",      false },
  { "The Barrens",          10, 25, "H", "Kalimdor",false },
  { "Redridge Mountains",   15, 25, "A", "EK",      false },
  { "Stonetalon Mountains", 15, 27, "B", "Kalimdor",false },
  { "Ashenvale",            18, 30, "B", "Kalimdor",false },
  { "Duskwood",             18, 30, "A", "EK",      false },
  { "Wetlands",             20, 30, "A", "EK",      false },
  { "Hillsbrad Foothills",  20, 30, "B", "EK",      false },
  { "Thousand Needles",     25, 35, "B", "Kalimdor",false },
  { "Alterac Mountains",    30, 40, "B", "EK",      false, "City of Dalaran dungeon" },
  { "Arathi Highlands",     30, 40, "B", "EK",      false },
  { "Desolace",             30, 40, "B", "Kalimdor",false },
  { "Stranglethorn Vale",   30, 45, "B", "EK",      false },
  { "Dustwallow Marsh",     35, 45, "B", "Kalimdor",false },
  { "Badlands",             35, 45, "B", "EK",      false },
  { "Swamp of Sorrows",     35, 45, "B", "EK",      false },
  { "Riverglades",          35, 45, "B", "Forever", true,  "150+ quests, boat from Tanaris, Krol'dok Stronghold" },
  { "Shen'dralas",          35, 45, "B", "Forever", true,  "Hidden zone between Mulgore and Desolace" },
  { "Feralas",              40, 50, "B", "Kalimdor",false },
  { "Tanaris",              40, 50, "B", "Kalimdor",false },
  { "The Hinterlands",      40, 50, "B", "EK",      false },
  { "Searing Gorge",        43, 50, "B", "EK",      false },
  { "Azshara",              45, 55, "B", "Kalimdor",false },
  { "Blasted Lands",        45, 55, "B", "EK",      false },
  { "Un'Goro Crater",       48, 55, "B", "Kalimdor",false },
  { "Felwood",              48, 55, "B", "Kalimdor",false },
  { "Burning Steppes",      50, 58, "B", "EK",      false },
  { "Western Plaguelands",  51, 58, "B", "EK",      false },
  { "Eastern Plaguelands",  53, 60, "B", "EK",      false },
  { "Winterspring",         53, 60, "B", "Kalimdor",false },
  { "Silithus",             55, 60, "B", "Kalimdor",false },
  { "Mount Hyjal",          55, 60, "B", "Forever", true,  "Guardians of Hyjal, Barrow Deeps & Hyjal Summit" },
}

local function recommendedZones(snap, triage)
  local L = (snap and snap.level) or 1
  if L >= 60 then return {} end
  local fac = (snap and snap.faction == "Alliance") and "A" or ((snap and snap.faction == "Horde") and "H" or nil)
  local heldByZone = {}
  for _, z in ipairs((triage and triage.zones) or {}) do
    heldByZone[z.z:lower()] = z
  end
  local dungsByZone = {}
  for _, d in ipairs((ns.FOREVER and ns.FOREVER.dungeons) or {}) do
    if L >= (d.min or 1) - 2 and L <= (d.max or 60) + 2 and d.zone then
      local zl = d.zone:lower()
      dungsByZone[#dungsByZone + 1] = { name = d.name, zl = zl, min = d.min, max = d.max }
    end
  end
  local out = {}
  for _, z in ipairs(LEVEL_ZONES) do
    local name, lo, hi, zfac, cont, isNew, note = z[1], z[2], z[3], z[4], z[5], z[6], z[7]
    if (not fac or zfac == "B" or zfac == fac) and L >= lo - 2 and L <= hi + 1 then
      local mid = (lo + hi) * 0.5
      local dist = math.abs(L - mid)
      local held = heldByZone[name:lower()]
      local score = 100 - dist * 6 + (held and (held.n * 8) or 0) + (isNew and 6 or 0)
      local dNames = {}
      local nl = name:lower():gsub("^the ", "")
      for _, dg in ipairs(dungsByZone) do
        if dg.zl:find(nl, 1, true) then dNames[#dNames + 1] = dg.name end
      end
      local fit, fitColor
      if snap and snap.zone == name then fit, fitColor = "YOU'RE HERE", "green"
      elseif L < lo then fit, fitColor = "STRETCH", "orange"
      elseif L >= hi - 1 then fit, fitColor = "FINISHING", "blue"
      else fit, fitColor = "SWEET SPOT", "green" end
      out[#out + 1] = {
        name = name, min = lo, max = hi, cont = cont, isNew = isNew, note = note,
        held = held and held.n or 0, ready = held and held.ready or 0,
        dungeons = dNames, fit = fit, fitColor = fitColor, score = score,
      }
    end
  end
  table.sort(out, function(a, b) return a.score > b.score end)
  local top = {}
  for i = 1, math.min(5, #out) do top[i] = out[i] end
  return top
end

------------------------------------------------------------------------------
-- Triage: read the log once per snapshot (render and snapshot hook share it)
------------------------------------------------------------------------------
local cache = setmetatable({}, { __mode = "k" })

local function questCap()
  local cap = (C_QuestLog and safe(C_QuestLog.GetMaxNumQuestsCanAccept))
    or (C_QuestLog and safe(C_QuestLog.GetMaxNumQuests))
  if type(cap) == "number" and cap > 0 then return cap, true end
  cap = MAX_QUESTLOG_QUESTS or MAX_QUESTS
  if type(cap) == "number" and cap > 0 then return cap, true end
  return (ns.FOREVER and ns.FOREVER.questLogCap) or 40, false -- Forever quest log size (ForeverData)
end

local function questRewardXP(id, level)
  if not id or (level or 0) >= 60 or not GetQuestLogRewardXP then return 0 end
  local xp = safe(GetQuestLogRewardXP, id)
  return (type(xp) == "number" and xp > 0) and math.floor(xp) or 0
end

local function questRewardMoney(id)
  if not id or not GetQuestLogRewardMoney then return 0 end
  local m = safe(GetQuestLogRewardMoney, id)
  return (type(m) == "number" and m > 0) and math.floor(m) or 0
end

local function fmtNum(n)
  if ns.Session and ns.Session.commas then return ns.Session.commas(n) end
  local s = tostring(math.floor((n or 0) + 0.5))
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return s
end

local function readLog(snap)
  local list, collapsed, numQuests = {}, 0, nil
  local L = (snap and snap.level) or 1
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    local entries, nq = safe(C_QuestLog.GetNumQuestLogEntries)
    numQuests = type(nq) == "number" and nq or nil
    local zone = ""
    for i = 1, (entries or 0) do
      local q = safe(C_QuestLog.GetInfo, i)
      if q then
        if q.isHeader then
          zone = q.title or ""
          if q.isCollapsed then collapsed = collapsed + 1 end
        elseif q.title and not q.isHidden then
          local id = q.questID
          local ready = q.isComplete == 1 or q.isComplete == true
            or (id and C_QuestLog.ReadyForTurnIn and safe(C_QuestLog.ReadyForTurnIn, id))
            or (id and C_QuestLog.IsComplete and safe(C_QuestLog.IsComplete, id))
          local failed = q.isComplete == -1 or (id and C_QuestLog.IsFailed and safe(C_QuestLog.IsFailed, id))
          local tag
          if id and C_QuestLog.GetQuestTagInfo then
            local t = safe(C_QuestLog.GetQuestTagInfo, id)
            if type(t) == "table" then tag = t.tagName end
          end
          list[#list + 1] = { n = q.title, lv = q.level or 0, dlv = q.difficultyLevel, id = id, zone = zone,
            ready = ready and true or false, failed = failed and true or false,
            xp = questRewardXP(id, L), money = questRewardMoney(id),
            group = tonumber(q.suggestedGroup) or 0, tag = tag, idx = i }
        end
      end
    end
  else
    -- No live log API: fall back to what the core snapshot collected
    for _, q in ipairs(snap.quests or {}) do
      list[#list + 1] = { n = q.n, lv = q.lv or 0, id = q.id, zone = q.zone or "", ready = q.ready,
        xp = questRewardXP(q.id, L), money = questRewardMoney(q.id), group = 0 }
    end
  end
  return list, collapsed, numQuests
end

local function objectivesFor(id)
  if not (id and C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
  local objs = safe(C_QuestLog.GetQuestObjectives, id)
  return type(objs) == "table" and objs or nil
end

function ns.questTriage(snap)
  if cache[snap] then return cache[snap] end
  local L = snap.level or 1
  local range = greenRange(L)
  local list, collapsed, numQuests = readLog(snap)
  local skip = { [snap.class or ""] = true }
  for _, s in ipairs(snap.skills or {}) do skip[s.n] = true end

  local t = { quests = list, collapsed = collapsed, zones = {}, ready = {}, grey = {}, red = {},
    counts = { grey = 0, green = 0, yellow = 0, orange = 0, red = 0 }, group = 0, failed = 0, range = range,
    readyXP = 0, totalXP = 0, readyMoney = 0, totalMoney = 0, willDing = false }
  t.count = numQuests or #list
  t.cap, t.capKnown = questCap()

  local byZone = {}
  for _, q in ipairs(list) do
    q.diff = difficulty((q.dlv and q.dlv > 0) and q.dlv or q.lv, L, range)
    t.counts[q.diff] = t.counts[q.diff] + 1
    t.totalXP = t.totalXP + (q.xp or 0)
    t.totalMoney = t.totalMoney + (q.money or 0)
    if q.group > 1 or q.tag == "Elite" or q.tag == "Group" or q.tag == "Dungeon" or q.tag == "Raid" then
      q.isGroup = true; t.group = t.group + 1
    end
    if ns.DungeonForQuest then q.dungeon = ns.DungeonForQuest(q.id, q.n) end
    if q.failed then t.failed = t.failed + 1 end
    if q.ready then
      t.ready[#t.ready + 1] = q
      t.readyXP = t.readyXP + (q.xp or 0)
      t.readyMoney = t.readyMoney + (q.money or 0)
    elseif q.diff == "grey" then t.grey[#t.grey + 1] = q
    elseif q.diff == "red" then t.red[#t.red + 1] = q end

    local z = byZone[q.zone]
    if not z then
      z = { z = q.zone, n = 0, ready = 0, doable = 0, red = 0, grey = 0, quests = {} }
      byZone[q.zone] = z; t.zones[#t.zones + 1] = z
    end
    z.n = z.n + 1
    z.quests[#z.quests + 1] = q
    if q.ready then z.ready = z.ready + 1
    elseif q.diff == "red" or q.failed then z.red = z.red + (q.diff == "red" and 1 or 0)
    else
      z.doable = z.doable + 1
      if q.diff == "grey" then z.grey = z.grey + 1 end
    end
  end

  for _, z in ipairs(t.zones) do
    z.score = z.ready + z.doable
    z.isZone = z.z ~= "" and not NOT_ZONES[z.z] and not skip[z.z] and not (ns.IsDungeonName and ns.IsDungeonName(z.z))
    table.sort(z.quests, function(a, b)
      if a.ready ~= b.ready then return a.ready end
      if a.lv ~= b.lv then return a.lv < b.lv end
      return a.n < b.n
    end)
  end
  table.sort(t.zones, function(a, b)
    if a.isZone ~= b.isZone then return a.isZone end
    if a.score ~= b.score then return a.score > b.score end
    return a.z < b.z
  end)
  local f = t.zones[1]
  if f and f.isZone and f.score > 0 then t.focus = f end
  table.sort(t.grey, function(a, b) return a.lv < b.lv end)
  table.sort(t.red, function(a, b) return a.lv > b.lv end)
  local xpMax = snap.xpMax or 0
  if L < 60 and xpMax > 0 and t.readyXP > 0 then
    t.willDing = ((snap.xp or 0) + t.readyXP) >= xpMax
  end
  cache[snap] = t
  return t
end

------------------------------------------------------------------------------
-- Render
------------------------------------------------------------------------------
local function names(list, n)
  local out = {}
  for i = 1, math.min(n, #list) do out[i] = list[i].n .. " (" .. list[i].lv .. ")" end
  return table.concat(out, ", ") .. (#list > n and ", ..." or "")
end

local ICONS = ns.UI.ICONS
-- Difficulty -> UI kit colour (the kit has gold, not yellow)
local STRIPE = { red = "red", orange = "orange", yellow = "gold", green = "green", grey = "grey" }

-- One line of objective progress ("3/8 Kobold Miners slain, Candle 2/4")
local function objectivesText(q)
  local objs = objectivesFor(q.id)
  if not objs then return nil end
  local parts = {}
  for _, o in ipairs(objs) do
    if #parts >= 3 then break end
    local txt = o.text
    if (not txt or txt == "") and o.numRequired and o.numRequired > 0 then
      txt = (o.numFulfilled or 0) .. "/" .. o.numRequired
    end
    if txt and txt ~= "" then parts[#parts + 1] = (o.finished and C.GREEN or C.WHITE) .. txt .. "|r" end
  end
  if #parts == 0 then return nil end
  return table.concat(parts, C.GREY .. ",  |r")
end

-- Status tag (one per card) + extra info for the right column
local function questTag(q)
  if q.failed then return "FAILED", "red" end
  if q.ready then return "READY", "green" end
  if q.diff == "grey" then return "DROP", "grey" end
  if q.diff == "red" then return "LATER", "red" end
  if q.isGroup then
    if q.tag == "Elite" then return "ELITE", "purple" end
    if q.tag == "Dungeon" or q.tag == "Raid" then return q.tag:upper(), "purple" end
    return (q.group > 1 and ("GROUP " .. q.group) or "GROUP"), "purple"
  end
end

local function questRight(q, tag)
  local r = {}
  if (q.xp or 0) > 0 then r[#r + 1] = C.GOLD .. "+" .. fmtNum(q.xp) .. " XP|r" end
  if q.dungeon then r[#r + 1] = C.BLUE .. q.dungeon .. "|r" end
  -- group info that the tag slot had no room for
  if q.isGroup and tag ~= "ELITE" and tag ~= "DUNGEON" and tag ~= "RAID" and (not tag or not tag:find("GROUP")) then
    r[#r + 1] = C.PURPLE .. (q.group > 1 and ("Group " .. q.group) or (q.tag or "Group")) .. "|r"
  end
  return #r > 0 and table.concat(r, "  ") or nil
end

local function questCard(ui, q, ready)
  local tag, tagColor = questTag(q)
  local sub
  if ready then
    sub = (q.zone ~= "" and q.zone or "Turn in") .. (q.zone ~= "" and "  -  turn in for XP" or "")
  else
    sub = objectivesText(q)
  end
  ui:Card({
    icon = ready and ICONS.quest or (q.dungeon and ICONS.key) or ICONS.note,
    stripe = q.failed and "red" or (ready and "green" or STRIPE[q.diff]),
    title = "[" .. q.lv .. "] " .. q.n,
    sub = sub,
    tag = tag, tagColor = tagColor,
    right = questRight(q, tag),
    dim = (not ready) and q.diff == "grey",
  })
end

local function render(frame, snap)
  local t = ns.questTriage(snap)
  local ui = ns.UI.Begin(frame)
  local free = t.cap - t.count
  ui:Stats({
    { label = "Quest log" .. (t.capKnown and "" or " (cap?)"), value = t.count .. " / " .. t.cap,
      color = free <= 0 and "red" or (free <= 3 and "orange" or "green"),
      tooltip = t.capKnown and (free .. " free slots") or "The log cap could not be read; assuming " .. t.cap .. "." },
    { label = "Ready to turn in", value = #t.ready, color = #t.ready > 0 and "green" or "grey" },
    { label = "To drop (grey)", value = #t.grey, color = #t.grey > 0 and "orange" or "grey",
      tooltip = "Grey quests give almost no XP. Dropping them frees log space." },
    { label = "Too hard (red)", value = #t.red, color = #t.red > 0 and "red" or "grey",
      tooltip = "Red quests are 5+ levels above you. Come back later." },
  })

  if t.collapsed > 0 then
    ui:Card({ icon = ICONS.question, stripe = "orange", title = t.collapsed .. " collapsed header" .. (t.collapsed > 1 and "s" or ""),
      sub = "Expand them in your quest log so every quest is triaged.", tag = "CHECK", tagColor = "orange" })
  end

  if #t.quests == 0 then
    ui:Text("Your quest log is empty. Grab quests in the zone you level in next.")
    ui:Finish(); return
  end

  local L, curXP, xpMax = snap.level or 1, snap.xp or 0, snap.xpMax or 0
  if L < 60 and xpMax > 0 and (t.readyXP > 0 or t.totalXP > 0) then
    local after = curXP + t.readyXP
    local pctGain = math.floor(t.readyXP / xpMax * 100 + 0.5)
    local afterPct = math.min(100, math.floor(after / xpMax * 100))
    if t.readyXP > 0 then
      local headRight = "+" .. fmtNum(t.readyXP) .. " XP (" .. pctGain .. "% of level)" ..
        (t.readyMoney > 0 and ("  -  " .. ns.money(t.readyMoney)) or "")
      ui:Header("Turn-in XP calculator", headRight)
      local barLabel, barText
      if t.willDing then
        local over = after - xpMax
        barLabel = C.GREEN .. "Turning in reaches level " .. (L + 1) .. "!|r" ..
          (over > 0 and (C.GREY .. "  (~" .. fmtNum(over) .. " XP into " .. (L + 1) .. ")|r") or "")
        barText = "DING! Lv " .. (L + 1)
      else
        barLabel = "After turn-ins: " .. afterPct .. "%  (" .. fmtNum(xpMax - after) .. " XP left to " .. (L + 1) .. ")"
        barText = fmtNum(after) .. " / " .. fmtNum(xpMax)
      end
      ui:Bar({
        label = barLabel, value = math.min(after, xpMax), max = xpMax, text = barText,
        color = t.willDing and "green" or "gold",
        tooltip = "Current XP (" .. fmtNum(curXP) .. ") + " .. #t.ready .. " ready quest" .. (#t.ready == 1 and "" or "s") ..
          " (+" .. fmtNum(t.readyXP) .. " XP). Quest XP can shift slightly if you level up mid-turn-in.",
      })
      if t.totalXP > t.readyXP then
        local fullPct = math.floor(t.totalXP / xpMax * 100 + 0.5)
        ui:Text("Full quest log potential: +" .. fmtNum(t.totalXP) .. " XP (" .. fullPct .. "% of level)" ..
          (t.totalMoney > 0 and (", " .. ns.money(t.totalMoney) .. " in rewards") or "") .. ".", "small")
      end
    else
      local fullPct = math.floor(t.totalXP / xpMax * 100 + 0.5)
      ui:Header("Log XP potential", "+" .. fmtNum(t.totalXP) .. " XP (" .. fullPct .. "% of level)")
      ui:Bar({
        label = "If you finish all " .. #t.quests .. " quests in your log",
        value = math.min(curXP + t.totalXP, xpMax), max = xpMax,
        text = (curXP + t.totalXP >= xpMax) and ("DING! Lv " .. (L + 1)) or (math.floor((curXP + t.totalXP) / xpMax * 100) .. "% of level"),
        color = "blue",
      })
    end
  end

  if t.focus then
    local f = t.focus
    ui:Card({
      icon = ICONS.map, stripe = "gold", titleColor = "gold",
      title = "Focus next: " .. f.z,
      sub = f.ready .. " ready, " .. f.doable .. " doable" .. (f.red > 0 and (", " .. f.red .. " too hard") or ""),
      tag = (snap.zone == f.z) and "YOU'RE HERE" or "FOCUS", tagColor = (snap.zone == f.z) and "green" or "gold",
      right = f.n .. " quest" .. (f.n > 1 and "s" or ""),
    })
  end

  if #t.ready > 0 then
    ui:Header("Ready to turn in", #t.ready .. " quest" .. (#t.ready > 1 and "s" or ""))
    for _, q in ipairs(t.ready) do questCard(ui, q, true) end
  end

  for _, z in ipairs(t.zones) do
    local rest = {}
    for _, q in ipairs(z.quests) do if not q.ready then rest[#rest + 1] = q end end
    if #rest > 0 then
      ui:Header(z.z ~= "" and z.z or "Other", z.n .. " quest" .. (z.n > 1 and "s" or "")
        .. (z.ready > 0 and (", " .. z.ready .. " ready") or "") .. ", " .. z.doable .. " doable")
      for _, q in ipairs(rest) do questCard(ui, q, false) end
    end
  end

  -- Where to level next (Forever zone bracket guide)
  local recs = recommendedZones(snap, t)
  if #recs > 0 then
    ui:Header("Where to level next", "Level " .. (snap.level or 1))
    for _, rz in ipairs(recs) do
      local bits = { rz.cont .. "  (Lv " .. rz.min .. "-" .. rz.max .. ")" }
      if rz.isNew then bits[#bits + 1] = C.PURPLE .. "New in Forever|r" end
      if rz.held > 0 then
        bits[#bits + 1] = rz.held .. " in log" .. (rz.ready > 0 and (" (" .. rz.ready .. " ready)") or "")
      end
      if #rz.dungeons > 0 then bits[#bits + 1] = "Dungeons: " .. table.concat(rz.dungeons, ", ") end
      if rz.note and #rz.dungeons == 0 then bits[#bits + 1] = rz.note end
      ui:Card({
        icon = ICONS.map,
        stripe = rz.isNew and "purple" or rz.fitColor,
        title = rz.name,
        sub = table.concat(bits, "  -  "),
        tag = rz.fit,
        tagColor = rz.fitColor,
        right = "Lv " .. rz.min .. "-" .. rz.max,
        button = (ns.Services and ns.Services.openZone) and {
          text = "Towns",
          tip = "View settlements, trainers, vendors, and travel in " .. rz.name .. ".",
          onClick = function() ns.Services.openZone(rz.name) end,
        } or nil,
      })
    end
  end

  ui:Space(4)
  ui:Text("Stripe colours: " .. C.RED .. "red|r " .. C.ORANGE .. "orange|r " .. YELLOW .. "yellow|r "
    .. C.GREEN .. "green|r " .. C.GREY .. "grey (" .. t.range .. "+ levels below you)|r", "small")
  ui:Finish()
end

ns.RegisterTab({ id = "quests", title = "Quests", order = 25, icon = ns.UI.ICONS.quest, render = render })

------------------------------------------------------------------------------
-- Advice
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local t = ns.questTriage(snap)
  if #t.quests == 0 then return end
  local free = t.cap - t.count
  if free <= 0 then
    add(1, "Quest log full (" .. t.count .. "/" .. t.cap .. ")",
      #t.grey > 0 and ("Drop grey quests: " .. names(t.grey, 4) .. ".") or "Turn in or drop something before picking up more.", ICONS.quest)
  elseif free <= 3 then
    add(2, "Quest log nearly full (" .. t.count .. "/" .. t.cap .. ")",
      #t.grey > 0 and ("Drop " .. names(t.grey, 3) .. " first.") or "Finish a zone before picking up more.", ICONS.quest)
  end
  if #t.grey > 0 and free > 3 then
    add(3, #t.grey .. " grey quest" .. (#t.grey > 1 and "s" or "") .. " to drop", names(t.grey, 4) .. ": little XP left, frees log space.", ICONS.quest)
  end
  if t.focus then
    local f = t.focus
    add(2, "Focus " .. f.z, f.ready .. " quest" .. (f.ready == 1 and "" or "s") .. " ready, " .. f.doable .. " doable there.", ICONS.map)
  end
  if #t.red > 0 then
    add(3, "Come back later: " .. #t.red .. " red quest" .. (#t.red > 1 and "s" or ""), names(t.red, 3) .. ".", ICONS.clock)
  end
end)

------------------------------------------------------------------------------
-- Snapshot (small, for the website)
------------------------------------------------------------------------------
ns.RegisterSnapshotHook(function(snap)
  local t = ns.questTriage(snap)
  local zones = {}
  for i = 1, math.min(8, #t.zones) do
    local z = t.zones[i]
    zones[i] = { z = z.z, n = z.n, ready = z.ready, doable = z.doable, red = z.red, grey = z.grey }
  end
  local function short(list)
    local o = {}
    for i = 1, math.min(5, #list) do o[i] = { n = list[i].n, lv = list[i].lv, id = list[i].id } end
    return o
  end
  snap.questsInfo = {
    count = t.count, cap = t.cap, capKnown = t.capKnown, ready = #t.ready, drop = #t.grey, later = #t.red, group = t.group, failed = t.failed,
    readyXP = t.readyXP, totalXP = t.totalXP, readyMoney = t.readyMoney, willDing = t.willDing,
    grey = t.counts.grey, green = t.counts.green, yellow = t.counts.yellow, orange = t.counts.orange, red = t.counts.red,
    focus = t.focus and { z = t.focus.z, ready = t.focus.ready, doable = t.focus.doable } or nil,
    zones = zones, greyList = short(t.grey), redList = short(t.red),
  }
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("QUEST_LOG_UPDATE")
ev:RegisterEvent("PLAYER_XP_UPDATE")
ev:SetScript("OnEvent", function() ns.RefreshIfShowing("quests") end)
