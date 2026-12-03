-- Forever Ledger module: Endgame
-- Raid unlock countdown, Onyxia attunement and UBRS key step lists, reputation goals,
-- Legacy points (from the achievement API) and a Hardcore readiness note.
-- Below level 50 this is a calm "what's ahead" preview; advice only fires at 55+ or when the
-- raid unlock is under 14 days away.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Endgame.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

------------------------------------------------------------------------------
-- Dates
------------------------------------------------------------------------------
-- Raids (Onyxia's Lair + two new raids) unlock on 9 December 2026. The hour is not known, so we
-- count to local midnight. Fallback: 2026-12-09 00:00 UTC.
local RAID_UNLOCK_UTC = 1796774400
local RAID_UNLOCK_TEXT = "Wednesday 9 December 2026"

local function raidUnlockTime()
  local t = safe(time, { year = 2026, month = 12, day = 9, hour = 0, min = 0, sec = 0 })
  -- Trust the local-midnight value only if it is sane (within 2 days of the UTC fallback)
  if type(t) == "number" and math.abs(t - RAID_UNLOCK_UTC) <= 2 * 86400 then return t end
  return RAID_UNLOCK_UTC
end

local function countdown(now)
  local left = raidUnlockTime() - (now or 0)
  if left <= 0 then return left, "Raids are open." end
  local d, h = math.floor(left / 86400), math.floor((left % 86400) / 3600)
  local m = math.floor((left % 3600) / 60)
  if d > 0 then return left, string.format("%d day%s %d hour%s", d, d == 1 and "" or "s", h, h == 1 and "" or "s") end
  return left, string.format("%d hour%s %d min", h, h == 1 and "" or "s", m)
end

------------------------------------------------------------------------------
-- Step lists (quest IDs checked against the QuestieDB Forever database; title is a fallback match)
------------------------------------------------------------------------------
local ONY_HORDE = {
  { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath (Badlands). New first step in Forever (level 55+)." },
  { 4903, "Warlord's Command", "Warlord Goretooth, Kargath (Badlands). Level 60." },
  { 4941, "Eitrigg's Wisdom", "Talk to Eitrigg in Orgrimmar." },
  { 4974, "For The Horde!", "Kill Warchief Rend Blackhand in Upper Blackrock Spire." },
  { 6566, "What the Wind Carries", "Thrall, Orgrimmar." },
  { 6567, "The Champion of the Horde", "Find Rexxar walking Desolace." },
  { 6568, "The Testament of Rexxar", "Back to Myranda the Hag, Western Plaguelands." },
  { 6569, "Oculus Illusions", "Black Dragonspawn eyes from Lower Blackrock Spire." },
  { 6570, "Emberstrife", "Use the amulet; meet Emberstrife in Wyrmbog, Dustwallow Marsh." },
  { 6582, "The Test of Skulls, Scryer", "Kill Scryer in Winterspring." },
  { 6583, "The Test of Skulls, Somnus", "Kill Somnus in the Swamp of Sorrows." },
  { 6584, "The Test of Skulls, Chronalis", "Kill Chronalis in the Caverns of Time, Tanaris." },
  { 6585, "The Test of Skulls, Axtroz", "Kill Axtroz in the Wetlands." },
  { 6601, "Ascension", "Return to Rexxar." },
  { 6602, "Blood of the Black Dragon Champion", "Kill General Drakkisath in UBRS. Reward: Drakefire Amulet." },
}
local ONY_ALLIANCE = {
  { 4182, "Dragonkin Menace", "Helendis Riverhorn, Burning Steppes." },
  { 4183, "The True Masters", "Part 1: Magistrate Solomon, Lakeshire." },
  { 4184, "The True Masters", "Part 2: Highlord Bolvar, Stormwind." },
  { 4185, "The True Masters", "Part 3: Lady Prestor, Stormwind." },
  { 4186, "The True Masters", "Part 4: back to Solomon." },
  { 4223, "The True Masters", "Part 5: Marshal Maxwell, Burning Steppes." },
  { 4224, "The True Masters", "Part 6: Ragged John, Burning Steppes." },
  { 4241, "Marshal Windsor", "Find Marshal Windsor at Thorium Point." },
  { 4242, "Abandoned Hope", "Windsor is in Blackrock Depths." },
  { 4264, "A Crumpled Up Note", "Drops in Blackrock Depths." },
  { 4282, "A Shred of Hope", "Lost Information from Golem Lord Argelmach and General Angerforge." },
  { 4322, "Jail Break!", "Escort Windsor out of BRD's prison." },
  { 6402, "Stormwind Rendezvous", "Meet Windsor at Stormwind's gates." },
  { 6403, "The Great Masquerade", "Escort him to Bolvar." },
  { 6501, "The Dragon's Eye", "Haleh, Winterspring." },
  { 6502, "Drakefire Amulet", "Kill General Drakkisath in UBRS for his blood." },
}
-- UBRS key (Seal of Ascension, item 12344). Quest IDs 4742/4743 confirmed in the Forever quest DB.
local UBRS_KEY = {
  { 4742, "Seal of Ascension: the three gemstones", "Vaelan, inside Lower Blackrock Spire: bring the gemstones of Spirestone (Highlord Omokk), Smolderthorn (War Master Voone) and Bloodaxe (Overlord Wyrmthalak)." },
  { 4743, "Seal of Ascension: forge the seal", "Forge the Unadorned Seal: weaken Emberstrife in Wyrmbog (Dustwallow) and use the Orb of Draconic Energy, then return to Vaelan." },
}
local ITEM_DRAKEFIRE, ITEM_SEAL = 16309, 12344

local function itemCount(id)
  local n = (C_Item and C_Item.GetItemCount and safe(C_Item.GetItemCount, id, true)) or safe(GetItemCount, id, true)
  return tonumber(n) or 0
end

-- Returns steps {title, note, done}, doneCount, nextIndex
local function walk(chain, completed, titles, allDone)
  local steps, n, nextI = {}, 0, nil
  -- Quest chains are linear: a later step done implies the earlier ones are too
  local last = 0
  for i, s in ipairs(chain) do
    if completed[s[1]] or (titles[s[2]] and s[2] ~= "The True Masters") then last = i end
  end
  if allDone then last = #chain end
  for i, s in ipairs(chain) do
    local d = i <= last
    if d then n = n + 1 elseif not nextI then nextI = i end
    steps[i] = { title = s[2], note = s[3], done = d }
  end
  return steps, n, nextI
end

------------------------------------------------------------------------------
-- Reputation goals
------------------------------------------------------------------------------
local STANDING = { Hated = 1, Hostile = 2, Unfriendly = 3, Neutral = 4, Friendly = 5, Honored = 6, Revered = 7, Exalted = 8 }
for i = 1, 8 do local l = _G["FACTION_STANDING_LABEL" .. i]; if l then STANDING[l] = i end end
local LABEL = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

-- Reputation goals that matter in Forever (ForeverData.lua), filtered to the player's faction
local function repGoals(faction)
  local out = {}
  for _, r in ipairs((ns.FOREVER and ns.FOREVER.reputations) or {}) do
    if not r.faction or r.faction == faction then
      out[#out + 1] = { n = r.name, goal = STANDING[r.goal] or 6, why = r.why, level = r.level }
    end
  end
  return out
end

local function findRep(snap, name)
  for _, r in ipairs(snap.reps or {}) do if r.n == name then return r end end
end

------------------------------------------------------------------------------
-- Legacy points (Forever's Legacy challenges are achievements: the Legacy window lists achievement
-- IDs and rewards read like "Earn 1 Legacy Point"). Scanned once, rescanned on ACHIEVEMENT_EARNED.
------------------------------------------------------------------------------
local legacyCache
local MAX_SCAN = 3000

local function legacyPointsFrom(reward)
  if type(reward) ~= "string" then return end
  local n = reward:match("(%d+)%s+[Ll]egacy%s+[Pp]oint")
  return tonumber(n)
end

local function scanLegacy()
  if legacyCache then return legacyCache end
  local res = { available = false, points = nil, earned = 0, possible = 0, done = 0, total = 0, open = {} }
  res.points = tonumber((safe(GetTotalAchievementPoints)))
  local tot, comp = safe(GetNumCompletedAchievements)
  res.achTotal, res.achDone = tonumber(tot), tonumber(comp)
  if type(GetCategoryList) == "function" and type(GetCategoryNumAchievements) == "function" and type(GetAchievementInfo) == "function" then
    local scanned = 0
    for _, cat in ipairs(safe(GetCategoryList) or {}) do
      local catName = safe(GetCategoryInfo, cat)
      local legacyCat = type(catName) == "string" and catName:lower():find("legacy", 1, true)
      local n = tonumber((safe(GetCategoryNumAchievements, cat, true))) or 0
      for i = 1, n do
        scanned = scanned + 1
        if scanned > MAX_SCAN then break end
        local id, name, points, completed, _, _, _, desc, _, _, reward = safe(GetAchievementInfo, cat, i)
        local lp = legacyPointsFrom(reward)
        if id and (lp or legacyCat) then
          res.total = res.total + 1
          res.possible = res.possible + (lp or 0)
          if completed then
            res.done = res.done + 1
            res.earned = res.earned + (lp or 0)
          elseif #res.open < 5 then
            res.open[#res.open + 1] = { id = id, name = name, lp = lp, desc = desc }
          end
        end
      end
      if scanned > MAX_SCAN then break end
    end
  end
  res.available = res.total > 0 or res.points ~= nil
  legacyCache = res
  return res
end

------------------------------------------------------------------------------
-- Build the endgame state once per render/snapshot
------------------------------------------------------------------------------
local function state(snap)
  local completed, titles = {}, {}
  for _, id in ipairs(snap.completed or {}) do completed[id] = true end
  for _, t in ipairs(snap.completedTitles or {}) do titles[t] = true end
  local horde = snap.faction ~= "Alliance"
  local chain = horde and ONY_HORDE or ONY_ALLIANCE
  local s = { now = snap.time or safe(time) or 0, level = snap.level or 0 }
  s.left, s.cd = countdown(s.now)
  s.ony, s.onyDone, s.onyNext = walk(chain, completed, titles, itemCount(ITEM_DRAKEFIRE) > 0)
  s.ubrs, s.ubrsDone, s.ubrsNext = walk(UBRS_KEY, completed, titles, itemCount(ITEM_SEAL) > 0)
  s.reps = {}
  for _, g in ipairs(repGoals(snap.faction)) do
    local r = findRep(snap, g.n)
    local cur = r and (STANDING[r.st] or 4) or nil
    s.reps[#s.reps + 1] = { n = g.n, goal = g.goal, why = g.why, cur = cur, st = r and r.st, p = r and r.p, max = r and r.max,
      met = cur ~= nil and cur >= g.goal }
  end
  s.legacy = scanLegacy()
  return s
end

------------------------------------------------------------------------------
-- Render
------------------------------------------------------------------------------
local ICONS = ns.UI.ICONS
local ICON_SKULL = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
local STANDING_COLOR = { "red", "red", "orange", "gold", "green", "green", "green", "purple" }

-- Header + gold progress bar + one compact card per step (done = dim, next = highlighted)
local function chainSection(ui, title, steps, doneCount, nextI, preview, icon, doneTitle, doneSub)
  local total = #steps
  ui:Header(title, doneCount .. " / " .. total)
  ui:Bar({ value = doneCount, max = total, color = "gold",
    text = doneCount == total and "Complete" or (math.floor(doneCount / math.max(1, total) * 100) .. "% done"),
    tooltip = function(tt)
      for i, st in ipairs(steps) do
        if st.done then tt:AddLine(i .. ". " .. st.title, 0.5, 0.5, 0.5) else tt:AddLine(i .. ". " .. st.title, 1, 1, 1) end
      end
    end })
  if doneCount == total then
    ui:Card({ icon = icon, stripe = "green", title = doneTitle, sub = doneSub, tag = "DONE", tagColor = "green" })
    return
  end
  -- Below level 50 the full list is noise: show the first step and fold the rest into the bar tooltip
  local folded = 0
  for i, st in ipairs(steps) do
    local isNext = i == nextI
    if preview and not isNext then
      if not st.done then folded = folded + 1 end
    elseif isNext then
      ui:Card({ icon = icon, stripe = preview and "blue" or "orange", title = i .. ".  " .. st.title, sub = st.note,
        tag = preview and "FIRST" or "NEXT", tagColor = preview and "blue" or "orange" })
    else
      ui:Card({ title = i .. ".  " .. st.title, tag = st.done and "DONE" or nil, tagColor = "grey",
        dim = st.done, tooltip = st.note })
    end
  end
  if folded > 0 then
    ui:Text("+" .. folded .. " more step" .. (folded == 1 and "" or "s") .. " after this. Hover the bar for the full list.", "small")
  end
end

local function render(frame, snap)
  local s = state(snap)
  local atEndgame = s.level >= 58
  local horde = snap.faction ~= "Alliance"
  local lg = s.legacy
  local ui = ns.UI.Begin(frame)

  -- Summary tiles
  local raidValue, raidColor
  if s.left <= 0 then raidValue, raidColor = "Open", "green"
  elseif s.left < 86400 then raidValue, raidColor = s.cd, "red"
  else
    local d = math.floor(s.left / 86400)
    raidValue, raidColor = d .. (d == 1 and " day" or " days"), d < 14 and "orange" or "blue"
  end
  local lgValue, lgLabel = "-", "Legacy points"
  if lg.possible > 0 then lgValue = lg.earned .. " / " .. lg.possible
  elseif lg.points then lgValue, lgLabel = lg.points, "Achievement points" end
  if atEndgame then
    ui:Stats({
      { label = s.left > 0 and "Until raids" or "Raids", value = raidValue, color = raidColor,
        tooltip = "Onyxia's Lair, The Barrow Deeps and Hyjal Summit unlock " .. RAID_UNLOCK_TEXT .. "." },
      { label = "Onyxia attunement", value = s.onyDone .. " / " .. #s.ony,
        color = s.onyDone == #s.ony and "green" or (s.onyDone > 0 and "orange" or "white") },
      { label = "UBRS key", value = s.ubrsDone == #s.ubrs and "Have it" or (s.ubrsDone .. " / " .. #s.ubrs),
        color = s.ubrsDone == #s.ubrs and "green" or "white" },
      { label = lgLabel, value = lgValue, color = "purple" },
    })
  else
    ui:Stats({
      { label = s.left > 0 and "Until raids" or "Raids", value = raidValue, color = raidColor,
        tooltip = "Onyxia's Lair, The Barrow Deeps and Hyjal Summit unlock " .. RAID_UNLOCK_TEXT .. "." },
      { label = "Level", value = s.level .. " / 60", color = "gold",
        tooltip = "Onyxia attunement and UBRS key tracking unlock here at level 58." },
      { label = lgLabel, value = lgValue, color = "purple" },
    })
  end

  if atEndgame and s.left > 0 and s.left < 14 * 86400 then
    ui:Card({ icon = ICONS.clock, stripe = "orange", title = "Under two weeks to raids",
      sub = "Finish the attunement and UBRS key first, they gate Onyxia.", tag = "SOON", tagColor = "orange" })
  end
  if not atEndgame then
    ui:Text(C.GOLD .. "Focused on leveling.|r " .. C.GREY .. "Onyxia attunement, the UBRS key, and pre-raid prep unlock here at level 58.|r", "small")
  end

  -- Raid unlock
  ui:Header("Raid unlock", RAID_UNLOCK_TEXT)
  if s.left > 0 then
    ui:Card({ icon = ICONS.clock, stripe = s.left < 14 * 86400 and "orange" or "blue", title = s.cd .. " to go",
      sub = "Onyxia's Lair, The Barrow Deeps and Hyjal Summit. Counted to local midnight; the exact hour has not been announced.",
      tag = "COUNTDOWN", tagColor = "blue" })
  else
    ui:Card({ icon = ICONS.dragon, stripe = "green", title = "Raids are open",
      sub = "Onyxia's Lair, The Barrow Deeps and Hyjal Summit.", tag = "OPEN", tagColor = "green" })
  end

  -- Attunement chains (shown once you reach 58+)
  if atEndgame then
    chainSection(ui, "Onyxia attunement (" .. (horde and "Horde" or "Alliance") .. ")", s.ony, s.onyDone, s.onyNext, false,
      ICONS.dragon, "Attuned", "You hold the Drakefire Amulet.")
    chainSection(ui, "Upper Blackrock Spire key", s.ubrs, s.ubrsDone, s.ubrsNext, false,
      ICONS.key, "Seal of Ascension", "You have the UBRS key.")
  end

  -- Raid prep: Keys & Consumables bag scanner (keys always at 50+; full consumables at 55+)
  local function bagCount(ids)
    local total = 0
    for _, id in ipairs(ids) do
      local n = (C_Item and C_Item.GetItemCount and safe(C_Item.GetItemCount, id))
        or (GetItemCount and safe(GetItemCount, id)) or 0
      if type(n) == "number" and n > 0 then total = total + n end
    end
    return total
  end
  if s.level >= 50 then
    local RAID_KEYS = {
      { name = "Drakefire Amulet",  ids = { 16309 }, where = "Onyxia's Lair",          req = 60 },
      { name = "Seal of Ascension", ids = { 12344 }, where = "Upper Blackrock Spire",  req = 58 },
      { name = "Shadowforge Key",   ids = { 11000 }, where = "Blackrock Depths",       req = 52 },
      { name = "Skeleton Key",      ids = { 13704 }, where = "Scholomance",            req = 58 },
      { name = "Key to the City",   ids = { 12382 }, where = "Stratholme Service Gate",req = 58 },
      { name = "Crescent Key",      ids = { 18249 }, where = "Dire Maul North / West", req = 56 },
    }
    local keysHave = 0
    for _, k in ipairs(RAID_KEYS) do
      k.have = bagCount(k.ids) > 0
      if k.have then keysHave = keysHave + 1 end
    end
    ui:Header("Dungeon & raid keys", keysHave .. " / " .. #RAID_KEYS .. " in bags")
    for _, k in ipairs(RAID_KEYS) do
      ui:Card({
        icon = ICONS.key,
        stripe = k.have and "green" or (s.level >= k.req and "orange" or "grey"),
        title = k.name,
        sub = k.where,
        tag = k.have and "IN BAGS" or "MISSING",
        tagColor = k.have and "green" or (s.level >= k.req and "orange" or "grey"),
        dim = not k.have and s.level < k.req,
      })
    end
  end
  if s.level >= 55 then
    local cf = snap.classFile or ""
    local usesMana = (cf ~= "WARRIOR" and cf ~= "ROGUE")
    local checks = {
      { name = "Healing Potions",    ids = { 13446, 3928, 1710 }, target = 5, icon = ICONS.alchemy, note = "Major / Superior / Greater Healing" },
      { name = "Bandages",           ids = { 14530, 14529, 8545 }, target = 10, icon = ICONS.bandage, note = "Heavy Runecloth / Runecloth / Heavy Mageweave" },
      { name = "Flasks & Elixirs",   ids = { 13510, 13511, 13512, 13452, 13454, 9155, 13445, 9264, 20007, 13453, 9206 }, target = 2, icon = ICONS.alchemy, note = "Titans, Wisdom, Supreme Power, Mongoose, Arcane, Giants, Defense" },
      { name = "Protection Potions", ids = { 13457, 13458, 13459, 13456, 13461 }, target = 2, icon = ICONS.alchemy, note = "Greater Fire / Nature / Shadow / Frost / Arcane" },
      { name = "Raid Food & Water",  ids = { 13931, 13928, 18254, 21023, 20452, 8079, 8766 }, target = 5, icon = ICONS.cooking, note = "Nightfin, Squid, Runn Tum, Dumplings, Water" },
    }
    if usesMana then
      table.insert(checks, 2, { name = "Mana Potions", ids = { 13444, 13443, 6149 }, target = 5, icon = ICONS.alchemy, note = "Major / Superior / Greater Mana" })
    end
    local CLASS_REAG = {
      WARLOCK = { name = "Soul Shards",       ids = { 6265 }, target = 15, icon = ICONS.shard, note = "Summons, Healthstones, Soulstones" },
      MAGE    = { name = "Arcane / Portals",  ids = { 17020, 17031, 17032 }, target = 10, icon = ICONS.alchemy, note = "Arcane Powder, Runes of Teleportation / Portals" },
      PRIEST  = { name = "Sacred Candles",    ids = { 17029, 17028 }, target = 10, icon = ICONS.alchemy, note = "Prayer of Fortitude / Spirit" },
      SHAMAN  = { name = "Ankhs",             ids = { 17030 }, target = 3, icon = ICONS.alchemy, note = "Reincarnation" },
      PALADIN = { name = "Symbols",           ids = { 21177, 17033 }, target = 10, icon = ICONS.alchemy, note = "Symbol of Kings / Divinity" },
      DRUID   = { name = "Wild Seeds/Berries",ids = { 17026, 17038, 17037 }, target = 10, icon = ICONS.herbalism, note = "Gift of the Wild & Rebirth" },
      ROGUE   = { name = "Blinding / Flash",  ids = { 5530, 5140 }, target = 10, icon = ICONS.alchemy, note = "Blind & Vanish" },
    }
    if CLASS_REAG[cf] then checks[#checks + 1] = CLASS_REAG[cf] end
    local readyN = 0
    for _, c in ipairs(checks) do
      c.have = bagCount(c.ids)
      if c.have >= c.target then readyN = readyN + 1 end
    end
    ui:Header("Raid consumables check", readyN .. " / " .. #checks .. " stocked")
    for _, c in ipairs(checks) do
      local ok = c.have >= c.target
      local some = c.have > 0
      ui:Card({
        icon = c.icon,
        stripe = ok and "green" or (some and "orange" or "red"),
        title = c.name,
        sub = c.note,
        tag = ok and "STOCKED" or (some and "LOW" or "MISSING"),
        tagColor = ok and "green" or (some and "orange" or "red"),
        right = c.have .. " / " .. c.target,
      })
    end
  end

  -- Reputation goals
  ui:Header("Reputation goals")
  for _, r in ipairs(s.reps) do
    local goal = LABEL[r.goal]
    if r.cur then
      ui:Bar({ label = r.n .. (r.met and (C.GREEN .. "  goal met|r") or ""), value = r.p or 0, max = r.max or 0,
        text = (r.st or "?") .. "  " .. (r.p or 0) .. " / " .. (r.max or 0) .. "  -  goal " .. goal,
        color = STANDING_COLOR[r.cur] or "gold", tooltip = r.why })
    else
      ui:Bar({ label = C.GREY .. r.n .. "|r", value = 0, max = 1, text = "not discovered  -  goal " .. goal,
        color = "grey", tooltip = r.why })
    end
  end
  ui:Text("Hover a bar to see why each faction matters.", "small")

  -- Legacy
  if lg.total > 0 then
    ui:Header("Legacy", lg.done .. " / " .. lg.total .. " challenges")
    if lg.possible > 0 then
      ui:Bar({ label = "Legacy points", value = lg.earned, max = lg.possible, text = lg.earned .. " / " .. lg.possible, color = "purple" })
    else
      ui:Bar({ label = "Legacy challenges", value = lg.done, max = lg.total, text = lg.done .. " / " .. lg.total, color = "purple" })
    end
    for _, o in ipairs(lg.open) do
      ui:Card({ icon = ICONS.star, title = o.name or ("#" .. o.id), sub = o.desc,
        right = o.lp and ("+" .. o.lp .. " LP") or nil, tag = "OPEN", tagColor = "purple" })
    end
  else
    ui:Header("Legacy")
    if lg.points then
      ui:KV("Achievement points", lg.points, "purple")
      if lg.achDone then ui:KV("Achievements", lg.achDone .. " / " .. (lg.achTotal or "?")) end
      ui:Text("No achievement here names a Legacy Point reward yet; open the Legacy window to see challenges.", "small")
    else
      ui:Text("The achievement API is not available here. Legacy challenges live in the Legacy window.", "small")
    end
  end

  -- Hardcore
  ui:Header("Hardcore", "after the raids")
  local hc = "One life. Ready means knowing your escape buttons and never pulling blind."
  if snap.classFile == "WARLOCK" then
    hc = hc .. "\nWarlock: keep a Soulstone on yourself, a Healthstone in your bag, and Fear or Death Coil ready to break a bad pull."
  end
  ui:Card({ icon = ICON_SKULL, title = "The Hardcore ruleset arrives after the raid launch", sub = hc })
  ui:Finish()
end

ns.RegisterTab({ id = "endgame", title = "Endgame", order = 80, icon = ICONS.dragon, render = render })

------------------------------------------------------------------------------
-- Advice: only when relevant (58-59 as soft LATER prep, 60 as UP NEXT)
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local s = state(snap)
  if s.level < 58 then return end
  local soon = s.left > 0 and s.left < 14 * 86400
  if soon then
    add(s.level >= 60 and 2 or 3, "Raids open in " .. s.cd, "Onyxia's Lair, The Barrow Deeps and Hyjal Summit unlock " .. RAID_UNLOCK_TEXT .. ".", ns.UI.ICONS.clock)
  end
  local pri = s.level >= 60 and 2 or 3
  if s.ubrsNext then
    add(pri, "Get the UBRS key", s.ubrs[s.ubrsNext].note, ns.UI.ICONS.key)
  end
  if s.onyNext then
    add(pri, "Onyxia attunement: " .. s.ony[s.onyNext].title, s.ony[s.onyNext].note, ns.UI.ICONS.dragon)
  end
end)

------------------------------------------------------------------------------
-- Snapshot: small endgame summary for the website
------------------------------------------------------------------------------
ns.RegisterSnapshotHook(function(snap)
  local s = state(snap)
  local reps = {}
  for _, r in ipairs(s.reps) do
    reps[#reps + 1] = { n = r.n, st = r.st or false, goal = LABEL[r.goal], met = r.met }
  end
  snap.endgame = {
    raidUnlock = raidUnlockTime(), raidSecondsLeft = math.max(0, s.left),
    onyxia = { done = s.onyDone, total = #s.ony, next = s.onyNext and s.ony[s.onyNext].title or false },
    ubrsKey = { done = s.ubrsDone, total = #s.ubrs, has = s.ubrsDone == #s.ubrs },
    reps = reps,
    legacy = { challengesDone = s.legacy.done, challenges = s.legacy.total, points = s.legacy.earned,
      pointsPossible = s.legacy.possible, achievementPoints = s.legacy.points or false },
  }
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("ACHIEVEMENT_EARNED")
ev:RegisterEvent("UPDATE_FACTION")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:SetScript("OnEvent", function(_, event)
  if event == "ACHIEVEMENT_EARNED" then legacyCache = nil end
  ns.RefreshIfShowing("endgame")
end)
