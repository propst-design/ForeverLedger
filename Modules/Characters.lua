-- Forever Ledger module: Characters
-- Every character on the account: level, class, gold, estimated rested XP, professions, last seen.
-- Data: ForeverLedgerDB.roster[key] (written by the snapshot hook below each time a character
-- is captured), falling back to ForeverLedgerDB.chars[key] for characters captured before this
-- module existed, plus Syndicator's gold for characters Forever Ledger has never seen.
-- Optional: Syndicator item search ("which character/bank holds X?").
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Characters.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

local PROFESSIONS = {
  Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true, Herbalism = true,
  Leatherworking = true, Mining = true, Skinning = true, Tailoring = true, Jewelcrafting = true,
  Cooking = true, ["First Aid"] = true, Fishing = true,
}

-- Classic rested rules: 5% of the level's XP per 8 hours while resting (inn/city), a quarter of
-- that when logged out elsewhere, capped at 150% of a level. Forever may differ: always "estimate".
local RESTED_PER_8H, RESTED_PER_8H_AWAY, RESTED_CAP = 0.05, 0.0125, 1.5
local MAX_LEVEL = 60

local function now() return safe(time) or 0 end

local function db()
  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.roster = ForeverLedgerDB.roster or {}
  return ForeverLedgerDB
end

local function normRealm(r) return ((r or ""):gsub("[%s%-']", "")):lower() end

local function classColor(classFile)
  local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
  if not c then return C.WHITE end
  if c.colorStr then return "|c" .. c.colorStr end
  return string.format("|cff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
end

local function ago(t)
  if not t or t <= 0 then return "never" end
  local d = now() - t
  if d < 120 then return "now" end
  if d < 3600 then return math.floor(d / 60) .. "m ago" end
  if d < 86400 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

local function fmtLeft(secs)
  secs = math.floor(secs or 0)
  if secs <= 0 then return "Ready" end
  local d = math.floor(secs / 86400)
  local h = math.floor((secs % 86400) / 3600)
  local m = math.floor((secs % 3600) / 60)
  if d > 0 then return d .. "d " .. h .. "h" end
  if h > 0 then return h .. "h " .. m .. "m" end
  return math.max(1, m) .. "m"
end

-- Long Classic/Forever profession cooldowns tracked across characters
local SPELL_CDS = {
  { key = "mooncloth", label = "Mooncloth", prof = "Tailoring", ids = { 18560 } },
  { key = "transmute", label = "Transmute", prof = "Alchemy",
    ids = { 17187, 17562, 17560, 17559, 17561, 17564, 17563, 17565, 17566, 11479, 11480 } },
}
local ITEM_CDS = {
  { key = "saltshaker", label = "Salt Shaker", prof = "Leatherworking", id = 15846 },
  { key = "snowmaster", label = "Snowmaster 9000", prof = "Engineering", id = 17716 },
}

local function spellCooldownRemaining(spellId)
  local start, dur
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = safe(C_Spell.GetSpellCooldown, spellId)
    if type(info) == "table" then start, dur = info.startTime, info.duration end
  elseif GetSpellCooldown then
    start, dur = safe(GetSpellCooldown, spellId)
  end
  if not (start and dur) or (ns.readable and not ns.readable(start, dur)) then return nil end
  if type(start) ~= "number" or type(dur) ~= "number" then return nil end
  if start <= 0 or dur <= 60 then return 0 end
  local gt = safe(GetTime) or 0
  return math.max(0, math.floor((start + dur) - gt))
end

local function itemCooldownRemaining(itemId)
  local start, dur
  if C_Container and C_Container.GetItemCooldown then
    start, dur = safe(C_Container.GetItemCooldown, itemId)
  elseif GetItemCooldown then
    start, dur = safe(GetItemCooldown, itemId)
  end
  if not (start and dur) or (ns.readable and not ns.readable(start, dur)) then return nil end
  if type(start) ~= "number" or type(dur) ~= "number" then return nil end
  if start <= 0 or dur <= 60 then return 0 end
  local gt = safe(GetTime) or 0
  return math.max(0, math.floor((start + dur) - gt))
end

local function knowsAnySpell(ids)
  for _, id in ipairs(ids) do
    local ok = (IsPlayerSpell and safe(IsPlayerSpell, id))
      or (IsSpellKnown and safe(IsSpellKnown, id))
    if ok then return true end
  end
  return false
end

local function hasBagItem(itemId)
  if C_Item and C_Item.GetItemCount then
    local n = safe(C_Item.GetItemCount, itemId)
    if type(n) == "number" and n > 0 then return true end
  elseif GetItemCount then
    local n = safe(GetItemCount, itemId)
    if type(n) == "number" and n > 0 then return true end
  end
  return false
end

local function collectCooldowns(profs)
  local profSet = {}
  for _, p in ipairs(profs or {}) do if p.n then profSet[p.n] = p.v or 0 end end
  local cds, t = {}, now()
  for _, sc in ipairs(SPELL_CDS) do
    if profSet[sc.prof] and profSet[sc.prof] >= 200 then
      local known = knowsAnySpell(sc.ids)
      local bestRem
      for _, id in ipairs(sc.ids) do
        local rem = spellCooldownRemaining(id)
        if rem and rem > 0 and (not bestRem or rem > bestRem) then bestRem = rem end
      end
      if bestRem and bestRem > 0 then
        cds[#cds + 1] = { key = sc.key, label = sc.label, prof = sc.prof, readyAt = t + bestRem }
      elseif known then
        cds[#cds + 1] = { key = sc.key, label = sc.label, prof = sc.prof, readyAt = 0 }
      end
    end
  end
  for _, ic in ipairs(ITEM_CDS) do
    if hasBagItem(ic.id) then
      local rem = itemCooldownRemaining(ic.id)
      if rem and rem > 0 then
        cds[#cds + 1] = { key = ic.key, label = ic.label, prof = ic.prof, readyAt = t + rem }
      elseif rem == 0 then
        cds[#cds + 1] = { key = ic.key, label = ic.label, prof = ic.prof, readyAt = 0 }
      end
    end
  end
  return cds
end

local function collectLockouts()
  local out, t = {}, now()
  local n = GetNumSavedInstances and safe(GetNumSavedInstances) or 0
  if type(n) ~= "number" or n <= 0 then return out end
  for i = 1, n do
    local name, _, reset, _, locked, extended, _, isRaid, maxP, _, numEnc, encProg = safe(GetSavedInstanceInfo, i)
    if name and (locked or extended) and type(reset) == "number" and reset > 0 then
      out[#out + 1] = {
        name = name,
        resetAt = t + reset,
        isRaid = isRaid and true or false,
        maxPlayers = tonumber(maxP) or 0,
        done = tonumber(encProg) or 0,
        total = tonumber(numEnc) or 0,
      }
    end
  end
  return out
end

-- Rested XP estimate for an offline character, as {xp, pctOfLevel, capped}
local function restedEstimate(r, isCurrent)
  if (r.level or 0) >= MAX_LEVEL or not r.xpMax or r.xpMax <= 0 then return end
  local base = r.rested or 0
  if not isCurrent and r.restedAt and r.restedAt > 0 then
    local hours = math.max(0, now() - r.restedAt) / 3600
    local rate = r.resting and RESTED_PER_8H or RESTED_PER_8H_AWAY
    base = base + r.xpMax * rate * hours / 8
  end
  local cap = r.xpMax * RESTED_CAP
  local capped = base >= cap
  base = math.min(base, cap)
  return math.floor(base), math.floor(base / r.xpMax * 100 + 0.5), capped
end

------------------------------------------------------------------------------
-- Snapshot hook: keep this character's roster summary fresh
------------------------------------------------------------------------------
local function currentKey(snap)
  return (snap.name or "?") .. "-" .. (snap.realm or "")
end

ns.RegisterSnapshotHook(function(snap)
  local profs = {}
  for _, s in ipairs(snap.skills or {}) do
    if PROFESSIONS[s.n] then profs[#profs + 1] = { n = s.n, v = s.v, max = s.max } end
  end
  local resting = safe(IsResting)
  local prev = db().roster[currentKey(snap)]
  local cds = collectCooldowns(profs)
  if #cds == 0 and prev and prev.cooldowns then cds = prev.cooldowns end
  local locks = collectLockouts()
  local r = {
    name = snap.name, realm = snap.realm, faction = snap.faction,
    class = snap.class, classFile = snap.classFile, level = snap.level,
    money = snap.money or 0, xp = snap.xp, xpMax = snap.xpMax,
    rested = snap.rested or 0, resting = resting and true or false, restedAt = snap.time,
    zone = snap.zone, professions = profs, cooldowns = cds, lockouts = locks, updated = snap.time,
  }
  db().roster[currentKey(snap)] = r
  -- Small account summary for the website (one entry per character)
  local list, total = {}, 0
  for key, c in pairs(db().roster) do
    total = total + (c.money or 0)
    list[#list + 1] = { key = key, name = c.name, level = c.level, classFile = c.classFile, money = c.money or 0, updated = c.updated }
  end
  table.sort(list, function(a, b) return (a.updated or 0) > (b.updated or 0) end)
  snap.roster = { chars = list, totalMoney = total }
end)

------------------------------------------------------------------------------
-- Gather every known character (roster > chars fallback > Syndicator-only)
------------------------------------------------------------------------------
local function fromCharsEntry(key, e)
  -- Characters captured before this module existed: cheap pattern reads from the stored JSON
  local j = type(e.json) == "string" and e.json or ""
  return {
    name = e.name or key:match("^[^-]+"), realm = e.realm, level = e.level,
    classFile = j:match('"classFile":"(%u+)"'), class = j:match('"class":"([^"]+)"'),
    money = tonumber(j:match('"money":(%d+)')), xpMax = tonumber(j:match('"xpMax":(%d+)')),
    rested = tonumber(j:match('"rested":(%d+)')), restedAt = e.updated, zone = j:match('"zone":"([^"]*)"'),
    updated = e.updated, partial = true,
  }
end

local function syndicatorChars()
  local out = {}
  if not (Syndicator and Syndicator.API and Syndicator.API.GetAllCharacters) then return out end
  for _, full in ipairs(safe(Syndicator.API.GetAllCharacters) or {}) do
    local d = safe(Syndicator.API.GetByCharacterFullName, full)
    local det = type(d) == "table" and d.details
    if det and not det.hidden then
      out[#out + 1] = { name = det.character or full:match("^[^-]+"), realm = det.realm, classFile = det.className,
        faction = det.faction, money = d.money, syndicator = true }
    end
  end
  return out
end

-- Syndicator and the game disagree on Forever's realm naming: the game reports
-- "Thrall" on "Some Realm US1 PvE" while Syndicator stores "Thrall Warchief" on "PvE".
-- Treat them as one character when the first names match and the realms are compatible
-- (equal, one ends with the other, or either unknown), and class/faction don't conflict.
local function firstName(n) return ((n or ""):match("^[^%s%-]+") or ""):lower() end
local function realmsCompatible(a, b)
  a, b = normRealm(a), normRealm(b)
  if a == "" or b == "" or a == b then return true end
  return a:sub(-#b) == b or b:sub(-#a) == a
end
local function sameCharacter(a, b)
  if firstName(a.name) == "" or firstName(a.name) ~= firstName(b.name) then return false end
  if not realmsCompatible(a.realm, b.realm) then return false end
  if a.classFile and b.classFile and a.classFile ~= b.classFile then return false end
  if a.faction and b.faction and a.faction ~= b.faction then return false end
  return true
end

local function gather(snap)
  local d, list = db(), {}
  local curKey = currentKey(snap)
  for key, r in pairs(d.roster) do
    list[#list + 1] = setmetatable({ key = key, current = key == curKey }, { __index = r })
  end
  for key, e in pairs(d.chars or {}) do
    if not d.roster[key] and type(e) == "table" then
      local r = fromCharsEntry(key, e)
      r.key, r.current = key, key == curKey
      local dup = false
      for _, known in ipairs(list) do if sameCharacter(known, r) then dup = true end end
      if not dup then list[#list + 1] = r end
    end
  end
  for _, r in ipairs(syndicatorChars()) do
    local dup = false
    for _, known in ipairs(list) do if sameCharacter(known, r) then dup = true end end
    if not dup then list[#list + 1] = r end
  end
  table.sort(list, function(a, b)
    if a.current ~= b.current then return a.current and true or false end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    return (a.name or "") < (b.name or "")
  end)
  return list
end

------------------------------------------------------------------------------
-- Syndicator item search (async; results are drawn into the tab when they arrive)
------------------------------------------------------------------------------
local function hasSyndicatorSearch()
  return Syndicator and Syndicator.Search and type(Syndicator.Search.RequestSearchEverywhereResults) == "function"
    and type(Syndicator.Search.CombineSearchEverywhereResults) == "function"
end

local CONTAINER = { bag = "bags", bank = "bank", mail = "mail", equipped = "equipped", void = "void storage" }

local function describeSource(s)
  local count = (s.itemCount and s.itemCount > 1) and (" x" .. s.itemCount) or ""
  if s.character then
    return (s.character:gsub("%-.*$", "")) .. " - " .. (CONTAINER[s.container] or tostring(s.container or "?")) .. count
  elseif s.guild then
    return "guild bank " .. s.guild .. count
  elseif s.warband then
    return "warband bank" .. count
  end
  return "?"
end

local render -- forward: search results redraw the tab when they arrive

local function redraw(frame)
  if frame.cl_snap and render then render(frame, frame.cl_snap) end
end

local function setSearch(frame, st)
  frame.cl_state = st
  redraw(frame)
end

local function itemIcon(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  local tex = id and C_Item and C_Item.GetItemIconByID and safe(C_Item.GetItemIconByID, id)
  if not tex and id then tex = safe(GetItemIcon, id) end
  return tex or ns.UI.ICONS.bag
end

local function runSearch(frame, term)
  term = (term or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if #term < 2 then setSearch(frame, { msg = "Type at least 2 letters and press Enter." }) return end
  if term:find("|H", 1, true) then setSearch(frame, { msg = "Type an item name, not a link." }) return end
  setSearch(frame, { msg = "Searching every character for \"" .. term .. "\"..." })
  local ok = pcall(Syndicator.Search.RequestSearchEverywhereResults, term, function(results)
    local ok2 = pcall(Syndicator.Search.CombineSearchEverywhereResults, results or {}, function(combined)
      local st = { term = term, items = {}, more = 0 }
      for i, r in ipairs(combined or {}) do
        if i > 12 then st.more = #combined - 12 break end
        local where = {}
        for j, s in ipairs(r.sources or {}) do
          if j > 6 then where[#where + 1] = "..." break end
          where[#where + 1] = describeSource(s)
        end
        st.items[#st.items + 1] = { link = r.itemLink or "?", count = r.itemCount or 0, where = table.concat(where, ", ") }
      end
      if #st.items == 0 then st.msg = "Nothing found on any character for \"" .. term .. "\"." end
      setSearch(frame, st)
    end)
    if not ok2 then setSearch(frame, { msg = "Syndicator could not combine the results.", color = "red" }) end
  end)
  if not ok then setSearch(frame, { msg = "Syndicator search failed. Try /syns " .. term, color = "red" }) end
end

-- The search box is a custom widget: built once on the tab frame, placed with ui:Place each render
local function buildSearch(frame)
  if frame.cl_box or not hasSyndicatorSearch() then return frame.cl_box end
  local box = CreateFrame("Frame", nil, frame)
  box:SetSize(ns.CONTENT_WIDTH, 24)
  box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  box.label:SetPoint("LEFT", 4, 0)
  box.label:SetText("Find an item:")
  local eb = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
  eb:SetSize(220, 20)
  eb:SetPoint("LEFT", 100, 0)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(60)
  eb:SetScript("OnEnterPressed", function(self) runSearch(frame, self:GetText()) self:ClearFocus() end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box.edit = eb
  frame.cl_box = box
  return box
end

------------------------------------------------------------------------------
-- Render
------------------------------------------------------------------------------
-- Vanilla-era class icons (present in every Classic client, unlike the later ClassIcon_* set)
local CLASS_ICONS = {
  WARRIOR = "Interface\\Icons\\INV_Sword_27", PALADIN = "Interface\\Icons\\Spell_Holy_HolyBolt",
  HUNTER = "Interface\\Icons\\INV_Weapon_Bow_07", ROGUE = "Interface\\Icons\\INV_ThrowingKnife_04",
  PRIEST = "Interface\\Icons\\INV_Staff_30", SHAMAN = "Interface\\Icons\\Spell_Nature_BloodLust",
  MAGE = "Interface\\Icons\\INV_Staff_13", WARLOCK = "Interface\\Icons\\Spell_Nature_FaerieFire",
  DRUID = "Interface\\Icons\\Ability_Druid_Maul",
}
local function classIcon(classFile)
  if type(classFile) ~= "string" or classFile == "" then return ns.UI.ICONS.question end
  return CLASS_ICONS[classFile:upper()] or ns.UI.ICONS.question
end

local function className(r)
  return r.class or (r.classFile and (r.classFile:sub(1, 1) .. r.classFile:sub(2):lower())) or ""
end

render = function(frame, snap)
  frame.cl_snap = snap
  local ui = ns.UI.Begin(frame)
  local list = gather(snap)

  -- Summary numbers
  local total, top, topName, bestPct, bestName = 0, 0, nil, -1, nil
  for _, r in ipairs(list) do
    total = total + (r.money or 0)
    if (r.level or 0) > top then top, topName = r.level, r.name end
    if not r.current then
      local _, pct = restedEstimate(r, false)
      if pct and pct > bestPct then bestPct, bestName = pct, r.name end
    end
  end
  ui:Stats({
    { label = "Characters", value = #list, color = "white" },
    { label = "Account gold", value = ns.money(total), color = "gold" },
    { label = topName and ("Highest: " .. topName) or "Highest level", value = top > 0 and top or "-", color = "blue" },
    { label = bestName and ("Most rested: " .. bestName) or "Most rested alt", value = bestName and (bestPct .. "%") or "-",
      color = bestPct >= 150 and "green" or "purple",
      tooltip = "Estimated rested XP as a share of a level (Classic rules, capped at 150%)." },
  })

  -- Syndicator item search
  local box = buildSearch(frame)
  if box then
    local st = frame.cl_state
    ui:Header("Find an item", "bags, bank and mail")
    ui:Place(box, 24)
    if not st then
      ui:Text("Searches every character's bags, bank and mail via Syndicator. Press Enter to search.", "small")
    else
      if st.msg then ui:Text((st.color == "red" and C.RED or C.GREY) .. st.msg .. "|r", "small") end
      for _, it in ipairs(st.items or {}) do
        ui:Card({ icon = itemIcon(it.link), title = it.link, sub = it.where, right = "x" .. it.count,
          tooltip = function(tt)
            if tt.SetHyperlink and it.link:find("|H", 1, true) then tt:SetHyperlink(it.link) else tt:AddLine(it.link) end
          end })
      end
      if (st.more or 0) > 0 then ui:Text(C.GREY .. "... and " .. st.more .. " more items. Narrow the search.|r", "small") end
    end
  end

  -- Cross-alt profession cooldowns & active raid/dungeon lockouts
  local cdRows, lockRows = {}, {}
  local tNow = now()
  for _, r in ipairs(list) do
    for _, cd in ipairs(r.cooldowns or {}) do
      local left = math.max(0, (cd.readyAt or 0) - tNow)
      cdRows[#cdRows + 1] = { char = r, label = cd.label, prof = cd.prof, left = left }
    end
    for _, lk in ipairs(r.lockouts or {}) do
      local left = (lk.resetAt or 0) - tNow
      if left > 0 then
        lockRows[#lockRows + 1] = { char = r, lk = lk, left = left }
      end
    end
  end
  if #cdRows > 0 or #lockRows > 0 then
    table.sort(cdRows, function(a, b) return a.left < b.left end)
    table.sort(lockRows, function(a, b) return a.left < b.left end)
    ui:Header("Cooldowns & Lockouts", (#cdRows + #lockRows) .. " tracked")
    for _, row in ipairs(cdRows) do
      local ready = row.left <= 0
      ui:Card({
        icon = ns.UI.ProfessionIcon(row.prof),
        stripe = ready and "green" or "blue",
        title = row.label .. "  -  " .. classColor(row.char.classFile) .. (row.char.name or "?") .. "|r",
        sub = row.prof .. (ready and " cooldown is ready to craft" or (" ready in " .. fmtLeft(row.left))),
        tag = ready and "READY" or fmtLeft(row.left),
        tagColor = ready and "green" or "blue",
      })
    end
    for _, row in ipairs(lockRows) do
      local lk = row.lk
      local prog = (lk.total and lk.total > 0) and (lk.done .. "/" .. lk.total .. " bosses  -  ") or ""
      ui:Card({
        icon = lk.isRaid and ns.UI.ICONS.dragon or ns.UI.ICONS.key,
        stripe = lk.isRaid and "purple" or "orange",
        title = lk.name .. "  -  " .. classColor(row.char.classFile) .. (row.char.name or "?") .. "|r",
        sub = prog .. "Resets in " .. fmtLeft(row.left),
        tag = lk.isRaid and "RAID" or "LOCKED",
        tagColor = lk.isRaid and "purple" or "orange",
        right = fmtLeft(row.left),
      })
    end
  end

  -- One card per character
  ui:Header("Characters", #list .. " on this account")
  for _, r in ipairs(list) do
    local name = classColor(r.classFile) .. (r.name or "?") .. "|r"
    local sub = {}
    local lvl = (r.level and ("Level " .. r.level) or "Level ?") .. " " .. className(r)
    if r.syndicator then
      sub[#sub + 1] = lvl .. "  -  gold from Syndicator"
      sub[#sub + 1] = "Log in once with Forever Ledger to fill in the rest."
    else
      local line = { lvl }
      if r.realm and r.realm ~= snap.realm then line[#line + 1] = r.realm end
      if r.zone and r.zone ~= "" then line[#line + 1] = r.zone end
      sub[#sub + 1] = table.concat(line, "  -  ")
      if r.professions and #r.professions > 0 then
        local p = {}
        local shown = {} -- rosters saved before 2.3.1 list each profession twice
        for _, s in ipairs(r.professions) do
          if not shown[s.n] then shown[s.n] = true; p[#p + 1] = s.n .. " " .. (s.v or 0) .. "/" .. (s.max or 0) end
        end
        sub[#sub + 1] = C.BLUE .. table.concat(p, ", ") .. "|r"
      elseif r.partial then
        sub[#sub + 1] = "Log in with this character to fill in professions" .. (((r.level or 0) < MAX_LEVEL) and " and rested XP" or "") .. "."
      end
    end
    local tag, tagColor
    if r.current then tag, tagColor = "ONLINE", "green"
    elseif r.syndicator then tag, tagColor = "SYNDICATOR", "grey"
    else tag, tagColor = ago(r.updated), "grey" end
    ui:Card({
      icon = classIcon(r.classFile), stripe = r.current and "green" or nil,
      title = name, sub = table.concat(sub, "\n"),
      tag = tag, tagColor = tagColor, right = ns.money(r.money or 0),
      dim = r.syndicator and true or false,
    })
    local rx, pct, capped = restedEstimate(r, r.current)
    if rx then
      local where = r.current and "now" or (r.resting and "estimate, logged out resting" or "estimate, logged out in the open")
      ui:Bar({ label = "Rested XP (" .. where .. ")", value = pct, max = 150,
        text = rx .. " XP  -  " .. pct .. "% of a level" .. (capped and ", full" or ""),
        color = capped and "green" or "purple" })
    end
  end
  if #list <= 1 then ui:Text("Log in on your other characters once and they appear here.", "small") end
  ui:Text("Rested XP for offline characters is an estimate using Classic rules (5% of a level per 8 hours in an inn or city, up to 150%).", "small")
  if not hasSyndicatorSearch() then
    ui:Text("Install Syndicator to search every character's bags and bank from here.", "small")
  end
  ui:Finish()
end

ns.RegisterTab({ id = "characters", title = "Characters", order = 70, icon = "Interface\\Icons\\INV_Misc_Head_Human_01", render = render })

-- Advice: an alt sitting on full rested XP or a ready profession cooldown
ns.RegisterAdvice(function(snap, done, add)
  local curKey = currentKey(snap)
  local tNow = now()
  local restedAdded, cdAdded = false, false
  for key, r in pairs(db().roster) do
    if key ~= curKey then
      if not restedAdded then
        local _, _, capped = restedEstimate(r, false)
        if capped then
          add(3, (r.name or "An alt") .. " has full rested XP", "Estimated 150% of a level banked. Play them when you want fast levels.", ns.UI.ICONS.sleep)
          restedAdded = true
        end
      end
      if not cdAdded then
        for _, cd in ipairs(r.cooldowns or {}) do
          if (cd.readyAt or 0) <= tNow then
            add(3, (r.name or "An alt") .. ": " .. (cd.label or "Craft") .. " ready",
              (cd.prof or "Profession") .. " cooldown is off cooldown on " .. (r.name or "your alt") .. ".", ns.UI.ProfessionIcon(cd.prof))
            cdAdded = true
            break
          end
        end
      end
      if restedAdded and cdAdded then return end
    end
  end
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_MONEY")
ev:RegisterEvent("PLAYER_UPDATE_RESTING")
ev:RegisterEvent("UPDATE_INSTANCE_INFO")
ev:RegisterEvent("TRADE_SKILL_UPDATE")
ev:SetScript("OnEvent", function() ns.RefreshIfShowing("characters") end)
