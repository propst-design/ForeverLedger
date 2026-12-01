-- Forever Ledger module: Session
-- Tracks this play session (XP, gold, quests, kills, time), rested XP, a "before you log off"
-- checklist, and keeps short per-session and per-day history in ns.charStore().session.
-- Exposes ns.Session.stats() and ns.Session.days() for the Gold module.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Session.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

local M = {}
ns.Session = M

local HISTORY_KEEP, DAYS_KEEP = 10, 14
local RESUME_WINDOW = 300   -- a /reload or quick relog within 5 minutes continues the same session
local RATE_MIN_SECS = 300   -- don't show per-hour rates until 5 minutes in

------------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------------
local function clock() return safe(GetTime) or time() end   -- monotonic seconds for durations

local function commas(n)
  n = math.floor((n or 0) + 0.5)
  local s, neg = tostring(math.abs(n)), n < 0
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return (neg and "-" or "") .. s
end
M.commas = commas

local function dur(secs)
  secs = math.floor(secs or 0)
  if secs < 60 then return secs .. "s" end
  local d, h, m = math.floor(secs / 86400), math.floor(secs / 3600) % 24, math.floor(secs / 60) % 60
  if d > 0 then return d .. "d " .. h .. "h" end
  if h > 0 then return h .. "h " .. m .. "m" end
  return m .. "m"
end
M.dur = dur

-- Signed money: "+1g 20s" / "-35s"
local function smoney(c)
  c = math.floor(c or 0)
  if c == 0 then return "0c" end
  return (c > 0 and "+" or "-") .. ns.money(math.abs(c))
end
M.smoney = smoney

local function dayKey(t)
  local fmt = date or (os and os.date)
  return safe(fmt, "%Y-%m-%d", t or time()) or ("day" .. math.floor((t or time()) / 86400))
end
M.dayKey = dayKey

-- "Wolf dies, you gain 120 experience." -> Lua pattern capturing the XP number
local function killPattern()
  local tpl = COMBATLOG_XPGAIN_FIRSTPERSON or "%s dies, you gain %d experience."
  local i = tpl:find("%d", 1, true)
  local head = i and tpl:sub(1, i - 1) or tpl
  head = head:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("%%%%s", ".-")
  return "^" .. head .. "(%d+)"
end
local KILL_PAT = killPattern()

-- Turns a chat template like "You receive loot: %sx%d." into a pattern capturing each %s / %d.
local function templatePattern(tpl)
  if type(tpl) ~= "string" then return nil end
  local p = tpl:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. p .. "$"
end
local LOOT_PATS = { templatePattern(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d."), templatePattern(LOOT_ITEM_SELF or "You receive loot: %s.") }
local SKILL_PAT = templatePattern(SKILL_RANK_UP or "Your skill in %s has increased to %d.")

------------------------------------------------------------------------------
-- Live session state (persisted in store.session.live so /reload doesn't reset it)
------------------------------------------------------------------------------
local store, live
local segStart            -- clock() at which live.secs was last flushed
local last = {}           -- last seen xp / xpMax / level / money
local recent = {}         -- { t, xp, c } events for the rolling last hour (runtime only)
local played              -- { total, level, at } from TIME_PLAYED_MSG, if another addon asked

local function newLive()
  return { started = time(), secs = 0, xp = 0, gain = 0, loss = 0, quests = 0, kills = 0, qxp = 0, kxp = 0,
    deaths = 0, items = 0, q2 = 0, q3 = 0, q4 = 0, lootValue = 0, coin = 0, rested = 0, skills = 0,
    levelFrom = UnitLevel("player"), levelTo = UnitLevel("player"), seen = time() }
end

local function today()
  local k = dayKey()
  local d = store.days[k]
  if not d then d = { xp = 0, c = 0, secs = 0 }; store.days[k] = d end
  return d
end

local function pruneDays()
  local keys = {}
  for k in pairs(store.days) do keys[#keys + 1] = k end
  table.sort(keys)
  for i = 1, #keys - DAYS_KEEP do store.days[keys[i]] = nil end
end

-- Moves elapsed time into live.secs and today's total
local function flush()
  if not live then return end
  local n = clock()
  local dt = math.max(0, n - (segStart or n))
  segStart = n
  live.secs = live.secs + dt
  today().secs = today().secs + dt
  live.seen = time()
end

local function finalize(l)
  if not l or ((l.secs or 0) < 60 and (l.xp or 0) == 0 and (l.gain or 0) == 0 and (l.loss or 0) == 0) then return end
  table.insert(store.history, 1, { started = l.started, secs = math.floor(l.secs or 0), xp = l.xp or 0,
    c = (l.gain or 0) - (l.loss or 0), quests = l.quests or 0, kills = l.kills or 0, deaths = l.deaths or 0, items = l.items or 0,
    levelFrom = l.levelFrom, levelTo = l.levelTo })
  for i = #store.history, HISTORY_KEEP + 1, -1 do store.history[i] = nil end
end

local function begin()
  store = ns.charStore()
  store.session = store.session or {}
  store = store.session
  store.history = store.history or {}
  store.days = store.days or {}
  if store.live and (time() - (store.live.seen or 0)) <= RESUME_WINDOW then
    live = store.live                        -- /reload: keep counting the same session
  else
    finalize(store.live)
    live = newLive()
    store.live = live
  end
  pruneDays()
  segStart = clock()
  last.xp, last.max, last.level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
  last.money = safe(GetMoney) or 0
end

-- Counters added in 2.8.1 may be missing from a session saved by an older version.
local function inc(k, n) live[k] = (live[k] or 0) + (n or 1) end
local lootOpen, lootGen = false, 0

-- "You receive loot: [Linen Cloth]x2." -> count it, its quality and its vendor price
local function onLoot(msg)
  if type(msg) ~= "string" then return end
  local link, n
  for _, pat in ipairs(LOOT_PATS) do
    local a, b = msg:match(pat)
    if a then link, n = a, tonumber(b) or 1; break end
  end
  if not link then return end
  inc("items", n)
  local _, _, quality, _, _, _, _, _, _, _, price = safe(GetItemInfo, link)
  if quality and quality >= 2 then inc("q" .. math.min(quality, 4), n) end
  if tonumber(price) then inc("lootValue", price * n) end
end

local function trimRecent()
  local cut = clock() - 3600
  while recent[1] and recent[1].t < cut do table.remove(recent, 1) end
end

local function addXP(d)
  live.xp = live.xp + d
  today().xp = today().xp + d
  recent[#recent + 1] = { t = clock(), xp = d, c = 0 }
end

local function onXP()
  local xp, mx, lv = UnitXP("player") or 0, UnitXPMax("player") or 0, UnitLevel("player") or 0
  local d
  if lv > last.level then
    d = (last.max - last.xp) + xp + math.max(0, lv - last.level - 1) * last.max
  elseif xp < last.xp then
    -- XP wrapped but UnitLevel hasn't caught up yet: count it as a level-up now
    d = (last.max - last.xp) + xp
    lv = last.level + 1
  else
    d = xp - last.xp
  end
  if d > 0 then addXP(d) end
  live.levelTo = math.max(live.levelTo or 0, lv)
  last.xp, last.max, last.level = xp, mx, lv
end

local function onMoney()
  local m = safe(GetMoney) or last.money
  local d = m - last.money
  last.money = m
  if d == 0 then return end
  if d > 0 then live.gain = live.gain + d else live.loss = live.loss - d end
  if d > 0 and lootOpen then inc("coin", d) end
  today().c = today().c + d
  recent[#recent + 1] = { t = clock(), xp = 0, c = d }
end

------------------------------------------------------------------------------
-- Stats (shared with Gold and the snapshot)
------------------------------------------------------------------------------
function M.stats()
  if not live then return nil end
  flush()
  trimRecent()
  local s = { secs = live.secs, xp = live.xp, gain = live.gain, loss = live.loss, net = live.gain - live.loss,
    quests = live.quests, kills = live.kills, qxp = live.qxp, kxp = live.kxp, levelFrom = live.levelFrom,
    deaths = live.deaths or 0, items = live.items or 0, q2 = live.q2 or 0, q3 = live.q3 or 0, q4 = live.q4 or 0,
    lootValue = live.lootValue or 0, coin = live.coin or 0, rested = live.rested or 0, skills = live.skills or 0 }
  if s.kills > 0 then s.xpPerKill = s.kxp / s.kills end
  local hours = live.secs / 3600
  s.haveRate = live.secs >= RATE_MIN_SECS
  if s.haveRate then
    s.xpPerHour = live.xp / hours
    s.copperPerHour = s.net / hours
    s.killsPerHour = s.kills / hours
    s.questsPerHour = s.quests / hours
  end
  local hx, hc = 0, 0
  for _, e in ipairs(recent) do hx, hc = hx + e.xp, hc + e.c end
  s.hourXP, s.hourC = hx, hc
  return s
end

-- Last n days, newest first: { { d = "2026-11-14", xp, c, secs }, ... }
function M.days(n)
  if not store then return {} end
  local keys = {}
  for k in pairs(store.days) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return a > b end)
  local out = {}
  for i = 1, math.min(n or 7, #keys) do
    local d = store.days[keys[i]]
    out[i] = { d = keys[i], xp = d.xp or 0, c = d.c or 0, secs = math.floor(d.secs or 0) }
  end
  return out
end

function M.history() return store and store.history or {} end

local function restedInfo(snap)
  local r = safe(GetXPExhaustion) or 0
  local mx = (snap and snap.xpMax) or UnitXPMax("player") or 0
  local cap = math.floor(mx * 1.5)
  local resting = safe(IsResting) and true or false
  local info = { rested = r, cap = cap, resting = resting, pctOfLevel = mx > 0 and r / mx or 0 }
  if mx > 0 and r < cap then
    -- 5% of a level per 8 hours in an inn or city, four times slower anywhere else
    local bubbles = (cap - r) / (mx * 0.05)
    info.fullSecs = bubbles * 8 * 3600 * (resting and 1 or 4)
  end
  return info
end
M.restedInfo = restedInfo

local function durability()
  local low, sumC, sumM, n = nil, 0, 0, 0
  for slot = 1, 18 do
    local cur, max = safe(GetInventoryItemDurability, slot)
    if cur and max and max > 0 then
      local p = cur / max
      if not low or p < low then low = p end
      sumC, sumM, n = sumC + cur, sumM + max, n + 1
    end
  end
  if n == 0 then return nil end
  return { low = low, avg = sumC / sumM }
end

------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_MONEY", "QUEST_TURNED_IN",
  "CHAT_MSG_COMBAT_XP_GAIN", "TIME_PLAYED_MSG", "PLAYER_UPDATE_RESTING", "PLAYER_LOGOUT",
  "PLAYER_DEAD", "CHAT_MSG_LOOT", "CHAT_MSG_SKILL", "LOOT_OPENED", "LOOT_CLOSED" }) do
  ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
  if event == "PLAYER_LOGIN" then begin() return end
  if not live then return end
  if not ns.readable(a1, a2) then return end -- secret chat text (combat, instances): skip, don't break
  if event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
    onXP()
  elseif event == "PLAYER_MONEY" then
    onMoney()
  elseif event == "QUEST_TURNED_IN" then
    live.quests = live.quests + 1
    live.qxp = live.qxp + (tonumber(a2) or 0)
  elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
    local n = type(a1) == "string" and a1:match(KILL_PAT)
    if n then live.kills = live.kills + 1; live.kxp = live.kxp + (tonumber(n) or 0) end
    -- "(+60 exp Rested bonus)": the part of the XP that came from the rested pool
    local bonus = type(a1) == "string" and a1:match("%+(%d+) exp Rested")
    if bonus then inc("rested", tonumber(bonus)) end
  elseif event == "PLAYER_DEAD" then
    inc("deaths")
  elseif event == "CHAT_MSG_LOOT" then
    onLoot(a1)
  elseif event == "CHAT_MSG_SKILL" then
    if type(a1) == "string" and SKILL_PAT and a1:match(SKILL_PAT) then inc("skills") end
  elseif event == "LOOT_OPENED" then
    lootGen = lootGen + 1
    lootOpen = true
    return
  elseif event == "LOOT_CLOSED" then
    lootGen = lootGen + 1
    local gen = lootGen
    -- coin is credited a moment after the window closes on some clients
    if C_Timer then C_Timer.After(1, function() if gen == lootGen then lootOpen = false end end) else lootOpen = false end
    return
  elseif event == "TIME_PLAYED_MSG" then
    -- Passive only: we never call RequestTimePlayed (it prints to chat). Other addons
    -- (RareScanner's LibTime) request it silently, and we just listen.
    if tonumber(a1) then played = { total = tonumber(a1), level = tonumber(a2) or 0, at = clock() } end
  elseif event == "PLAYER_LOGOUT" then
    -- Only flush elapsed time below. During logout teardown GetMoney() and UnitXP() can
    -- return 0, which would record the player's entire gold balance as a loss (and fake XP).
  end
  flush()
  if event ~= "PLAYER_LOGOUT" then ns.RefreshIfShowing("session") end
end)

------------------------------------------------------------------------------
-- Tab
------------------------------------------------------------------------------
local ICONS = ns.UI and ns.UI.ICONS or {}
-- level -> stripe colour, tag text, tag colour
local LEVEL_STYLE = {
  ok = { "green", "OK", "green" }, warn = { "orange", "CHECK", "orange" }, bad = { "red", "FIX", "red" },
  info = { "blue", "INFO", "blue" },
}

local function toLevel(snap, s)
  if not s or not s.haveRate or (s.xpPerHour or 0) <= 0 or (snap.level or 0) >= 60 then return nil end
  return ((snap.xpMax or 0) - (snap.xp or 0)) / s.xpPerHour * 3600
end
M.toLevel = toLevel

-- Computed "before you log off" items: list of { level, title, sub, icon }
local function logoffChecks(snap)
  local out = {}
  local function add(l, t, sub, icon) out[#out + 1] = { l, t, sub, icon } end
  local r = restedInfo(snap)
  if r.resting then
    add("ok", "In a rest area", (snap.zone or "?") .. ": rested XP builds at full speed", ICONS.sleep)
  else
    add("warn", "Not in an inn or city", "Rested XP builds 4x slower here. Hearth: " .. (snap.hearth or "?"), ICONS.sleep)
  end
  if r.rested >= r.cap and r.cap > 0 then add("ok", "Rested XP is already full", nil, ICONS.sleep)
  elseif r.fullSecs then add("info", "Rested pool full in about " .. dur(r.fullSecs), "If you log off here", ICONS.clock) end

  local free = (snap.bagTotal or 0) - (snap.bagUsed or 0)
  if (snap.bagTotal or 0) > 0 then
    local bags = "Bags " .. snap.bagUsed .. "/" .. snap.bagTotal
    if free <= 2 then add("bad", bags, "Only " .. free .. " free. Sell or bank first", ICONS.bag)
    elseif free <= 6 then add("warn", bags, free .. " free", ICONS.bag)
    else add("ok", bags, free .. " free", ICONS.bag) end
  end

  local d = durability()
  if d then
    local p = math.floor(d.low * 100)
    if d.low <= 0.25 then add("bad", "Lowest item durability " .. p .. "%", "Repair before your next session", ICONS.repair)
    elseif d.low <= 0.5 then add("warn", "Lowest item durability " .. p .. "%", nil, ICONS.repair)
    else add("ok", "Durability fine", "Lowest item " .. p .. "%", ICONS.repair) end
  end

  local scan = ns.Gold and ns.Gold.scanBags and ns.Gold.scanBags()
  if scan and scan.matStacks > 0 then
    add(r.resting and "warn" or "info", scan.matStacks .. " stack" .. (scan.matStacks > 1 and "s" or "") ..
      " of crafting materials", "Bank them or post them on the Auction House", ICONS.coin)
  end

  local ready = 0
  for _, q in ipairs(snap.quests or {}) do if q.ready then ready = ready + 1 end end
  if ready > 0 then add("warn", ready .. " finished quest" .. (ready > 1 and "s" or "") .. " to turn in", nil, ICONS.quest) end
  if snap.trainNow and snap.trainNow.count > 0 and r.resting then
    add("warn", "Trainer has " .. snap.trainNow.count .. " spell" .. (snap.trainNow.count > 1 and "s" or "") .. " for you",
      "Costs " .. ns.money(snap.trainNow.cost), ICONS.book)
  end
  if snap.classFile == "WARLOCK" and (snap.soulTotal or 0) > 0 then
    local shards = snap.soulUsed or 0
    add(shards >= 3 and "ok" or "warn", "Soul shards: " .. shards, shards < 3 and "Farm a few before you go out" or nil, ICONS.shard)
  end
  return out, r
end

local function render(frame, snap)
  local ui = ns.UI.Begin(frame)
  local s = M.stats()
  if not s then
    ui:Text(C.GREY .. "Session tracking starts at login.|r")
    ui:Finish()
    return
  end

  local tl = toLevel(snap, s)
  local maxed = (snap.level or 0) >= 60
  ui:Stats({
    { label = "XP / hour", value = s.haveRate and commas(s.xpPerHour) or "...", color = s.haveRate and "blue" or "grey",
      tooltip = s.haveRate and nil or ("Shown after " .. math.floor(RATE_MIN_SECS / 60) .. " minutes of play") },
    { label = maxed and "Level" or ("To level " .. ((snap.level or 0) + 1)), value = maxed and "60" or (tl and dur(tl) or "..."),
      color = tl and "gold" or "grey",
      tooltip = tl and (commas((snap.xpMax or 0) - (snap.xp or 0)) .. " XP to go at this pace") or nil },
    { label = "Gold / hour", value = s.haveRate and smoney(s.copperPerHour) or "...",
      color = not s.haveRate and "grey" or (s.copperPerHour >= 0 and "green" or "red") },
    { label = "Session", value = dur(s.secs), color = "white", tooltip = "Since level " .. (s.levelFrom or "?") },
  })

  -- Second row: combat pace
  local left = math.max(0, (snap.xpMax or 0) - (snap.xp or 0))
  local killsToLevel = (not maxed and s.xpPerKill and s.xpPerKill > 0) and math.ceil(left / s.xpPerKill) or nil
  ui:Stats({
    { label = "Kills / hour", value = s.haveRate and commas(s.killsPerHour) or "...", color = s.haveRate and "white" or "grey" },
    { label = "XP per kill", value = s.xpPerKill and commas(s.xpPerKill) or "-", color = s.xpPerKill and "blue" or "grey",
      tooltip = "Average over this session's kills, rested bonus included" },
    { label = "Kills to level", value = killsToLevel and commas(killsToLevel) or "-", color = killsToLevel and "gold" or "grey",
      tooltip = killsToLevel and "At this session's average XP per kill" or nil },
    { label = "Deaths", value = tostring(s.deaths), color = s.deaths == 0 and "green" or (s.deaths >= 3 and "red" or "orange") },
  })

  ui:Header("This session", "since level " .. (s.levelFrom or "?"))
  local pctLevel = (snap.xpMax or 0) > 0 and (s.xp / snap.xpMax * 100) or nil
  ui:KV("XP gained", "+" .. commas(s.xp) .. (pctLevel and string.format("  (%.0f%% of a level)", pctLevel) or ""), "green")
  if s.kills > 0 then ui:KV("Kills", s.kills .. "  (" .. commas(s.kxp) .. " XP)") end
  if s.quests > 0 then
    ui:KV("Quests turned in", s.quests .. "  (" .. commas(s.qxp) .. " XP" ..
      (s.haveRate and string.format(", %.1f an hour", s.questsPerHour) or "") .. ")")
  end
  if s.rested > 0 then ui:KV("Rested bonus", "+" .. commas(s.rested) .. " XP" .. (s.xp > 0 and string.format("  (%.0f%% of your XP)", s.rested / s.xp * 100) or ""), "blue") end
  ui:KV("Gold", smoney(s.net) .. "   (" .. ns.money(s.gain) .. " in, " .. ns.money(s.loss) .. " out)", s.net >= 0 and "green" or "red")
  if s.coin > 0 then ui:KV("Coin looted", ns.money(s.coin)) end
  if s.items > 0 then
    local q = {}
    if s.q2 > 0 then q[#q + 1] = C.GREEN .. s.q2 .. " green|r" end
    if s.q3 > 0 then q[#q + 1] = "|cff0070dd" .. s.q3 .. " blue|r" end
    if s.q4 > 0 then q[#q + 1] = "|cffa335ee" .. s.q4 .. " epic|r" end
    ui:KV("Items looted", s.items .. (#q > 0 and ("  (" .. table.concat(q, ", ") .. ")") or ""))
    if s.lootValue > 0 then ui:KV("Loot vendor value", ns.money(s.lootValue)) end
  end
  if s.skills > 0 then ui:KV("Skill-ups", tostring(s.skills)) end
  if s.secs > 3600 then ui:KV("Last hour", "+" .. commas(s.hourXP) .. " XP, " .. smoney(s.hourC)) end
  if played then
    local extra = clock() - played.at
    ui:KV("Played", dur(played.total + extra) .. " total, " .. dur(played.level + extra) .. " this level")
  end
  if not tl and not maxed then
    ui:Text("Rates and time to level appear after " .. math.floor(RATE_MIN_SECS / 60) .. " minutes of play.", "small")
  end

  local checks, r = logoffChecks(snap)
  ui:Header("Rested XP", r.resting and "resting" or "not resting")
  if r.rested > 0 then
    ui:Bar({ label = commas(r.rested) .. " rested XP  (" .. math.floor(r.pctOfLevel * 100) .. "% of a level)",
      value = r.rested, max = r.cap, text = "cap " .. commas(r.cap), color = "blue",
      tooltip = "Kills give double XP until the rested pool is used up." })
  else
    ui:Bar({ label = "No rested XP", value = 0, max = 1, text = "cap " .. commas(r.cap), color = "blue" })
    ui:Text("Log off in an inn or city to build it.", "small")
  end

  local issues = 0
  for _, c in ipairs(checks) do if c[1] == "warn" or c[1] == "bad" then issues = issues + 1 end end
  ui:Header("Before you log off", issues > 0 and (issues .. " to check") or "all good")
  for _, c in ipairs(checks) do
    local st = LEVEL_STYLE[c[1]] or LEVEL_STYLE.info
    ui:Card({ icon = c[4], stripe = st[1], title = c[2], sub = c[3], tag = st[2], tagColor = st[3] })
  end

  -- Last 7 days and best session
  local days = M.days(7)
  if #days > 1 then
    local tx, tc, ts = 0, 0, 0
    for _, d in ipairs(days) do tx, tc, ts = tx + d.xp, tc + d.c, ts + d.secs end
    ui:Header("Last 7 days", #days .. " days played")
    ui:KV("Played", dur(ts) .. "  (" .. dur(ts / #days) .. " a day)")
    ui:KV("XP", "+" .. commas(tx) .. (ts >= RATE_MIN_SECS and ("  (" .. commas(tx / ts * 3600) .. " an hour)") or ""), "green")
    ui:KV("Gold", smoney(tc), tc >= 0 and "green" or "red")
  end
  local hist = M.history()
  local best
  for _, h in ipairs(hist) do
    if (h.secs or 0) >= 900 then
      local r = h.xp / h.secs * 3600
      if not best or r > best.rate then best = { rate = r, h = h } end
    end
  end
  if best then
    local when = safe(date or (os and os.date), "%b %d", best.h.started) or ""
    local cmp = s.haveRate and (s.xpPerHour >= best.rate and C.GREEN .. "  (beating it now)|r" or "") or ""
    ui:KV("Best session", commas(best.rate) .. " XP an hour, " .. when .. cmp, "gold")
  end
  if #hist > 0 then
    ui:Header("Last sessions", math.min(5, #hist) .. " of " .. #hist)
    for i = 1, math.min(5, #hist) do
      local h = hist[i]
      local when = safe(date or (os and os.date), "%b %d %H:%M", h.started) or ""
      local bits = { dur(h.secs) }
      if (h.quests or 0) > 0 then bits[#bits + 1] = h.quests .. " quests" end
      if (h.kills or 0) > 0 then bits[#bits + 1] = h.kills .. " kills" end
      if (h.deaths or 0) > 0 then bits[#bits + 1] = h.deaths .. (h.deaths > 1 and " deaths" or " death") end
      if h.levelTo and h.levelFrom and h.levelTo > h.levelFrom then bits[#bits + 1] = "level " .. h.levelFrom .. "->" .. h.levelTo end
      ui:Card({ icon = ICONS.clock, stripe = (h.c or 0) >= 0 and "green" or "red", title = when,
        sub = table.concat(bits, ", "),
        tag = "+" .. commas(h.xp) .. " XP", tagColor = "green",
        right = ((h.c or 0) >= 0 and C.GREEN or C.RED) .. smoney(h.c) .. "|r" })
    end
  end
  ui:Finish()
end

ns.RegisterTab({
  id = "session", title = "Session", order = 12, icon = ICONS.clock,
  render = render,
  toggle = {
    label = function() return "New session" end,
    onClick = function()
      if not live then return end
      flush()
      finalize(live)
      live = newLive()
      store.live = live
      recent = {}
      segStart = clock()
      ns.say("started a new session.")
    end,
  },
})

------------------------------------------------------------------------------
-- Advice and snapshot
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local s = M.stats()
  local tl = toLevel(snap, s)
  if tl then
    add(3, "About " .. dur(tl) .. " to level " .. ((snap.level or 0) + 1),
      "At " .. commas(s.xpPerHour) .. " XP/hour this session" ..
      ((s.kills > 0 or s.quests > 0) and (" (" .. s.kills .. " kills, " .. s.quests .. " quests)") or "") .. ".", ICONS.clock)
  end
  local r = restedInfo(snap)
  if not r.resting and r.rested < r.cap * 0.5 and s and s.secs > 1800 then
    add(3, "Log off in an inn or city", "Rested XP builds four times faster there (hearth: " .. (snap.hearth or "?") .. ").", ICONS.sleep)
  end
end)

ns.RegisterSnapshotHook(function(snap)
  local s = M.stats()
  if not s then return end
  local r = restedInfo(snap)
  local out = { secs = math.floor(s.secs), xp = s.xp, copper = s.net, gain = s.gain, loss = s.loss,
    quests = s.quests, kills = s.kills, rested = r.rested, restedCap = r.cap, resting = r.resting,
    deaths = s.deaths, items = s.items, lootValue = s.lootValue, restedBonus = s.rested, skills = s.skills }
  if s.haveRate then
    out.xpPerHour = math.floor(s.xpPerHour)
    out.copperPerHour = math.floor(s.copperPerHour)
    local tl = toLevel(snap, s)
    if tl then out.toLevelSecs = math.floor(tl) end
  end
  local h = M.history()[1]
  if h then out.last = { started = h.started, secs = h.secs, xp = h.xp, copper = h.c, quests = h.quests } end
  out.days = M.days(7)
  snap.session = out
end)
