-- Forever Ledger: in-game window, minimap button and advisor.
local ADDON_NAME, ns = ...
ns.parts = ns.parts or {}; ns.parts["Ledger.lua"] = true -- restart check (ForeverLedger.lua)
local safe, say = ns.safe, ns.say

local GOLD, GREEN, RED, ORANGE, BLUE, GREY, WHITE =
  "|cffe0a940", "|cff4cc46a", "|cfff07067", "|cffe6a53a", "|cff5c9cf5", "|cff9aa0ab", "|cffffffff"

------------------------------------------------------------------------------
-- Checklist (same ids as the website, so ticks sync)
------------------------------------------------------------------------------
local F = ns.FOREVER or {}
local MOUNT = F.mount or {}
local function gold(c) return math.floor((c or 0) / 10000) end

-- Dungeon and raid lists come from ForeverData.lua (Forever's 35 dungeons and 3 raids)
local DUNGEON_ITEMS = {}
for _, d in ipairs(F.dungeons or {}) do
  DUNGEON_ITEMS[#DUNGEON_ITEMS + 1] = { d.id, d.name .. (d.isNew and "  (new)" or ""), d.min, d.max, d.faction }
end
local RAID_ITEMS = {
  { "r-ubrskey", "Seal of Ascension (UBRS key)", 58, 60 }, { "r-onyatt", "Onyxia attunement", 58, 60 },
}
for _, r in ipairs(F.raids or {}) do
  RAID_ITEMS[#RAID_ITEMS + 1] = { r.id, "Clear " .. r.name .. " (" .. r.size .. "-player)", r.level, r.level }
end
RAID_ITEMS[#RAID_ITEMS + 1] = { "r-prebis", "Pre-raid gear set mostly done", 60, 60 }
RAID_ITEMS[#RAID_ITEMS + 1] = { "r-consum", "Raid consumables stocked", 60, 60 }

local GROUPS = {
  { name = "Milestones", items = {
    { "m-start", "Finish your starting zone", 1, 10 },
    { "m-talent", "Spend your first talent point", 10, 10 },
    { "m-prof", "Pick two primary professions", 5, 15 },
    { "m-weapon", "Learn an extra weapon proficiency", 10, 30 },
    { "m-hearth", "Set hearthstone near your questing hub", 1, 60 },
    { "m-dual", "Learn Dual Talent Specialization", (F.dualSpec or {}).level or 40, (F.dualSpec or {}).level or 40 },
    { "m-mount", "Learn riding (" .. gold(MOUNT.costCopper) .. "g, includes your mount)", MOUNT.level or 40, MOUNT.level or 40 },
    { "m-60", "Reach level 60", 60, 60 },
    { "m-epic", "Epic riding (" .. gold(MOUNT.epicTrainCopper) .. "g + " .. gold(MOUNT.epicMountCopper) .. "g mount)", MOUNT.epicLevel or 60, MOUNT.epicLevel or 60 },
    { "m-legacy", "Complete a Legacy challenge", 1, 60 },
  } },
  { name = "Dungeons", items = DUNGEON_ITEMS },
  { name = "Attunements & raids", items = RAID_ITEMS },
  { name = "Reputation & world", items = {
    { "w-supply", "Supply faction to Honored", 10, 45 },
    { "w-river", "Quest in Riverglades", 35, 45 }, { "w-shen", "Quest in Shen'dralas", 35, 45 },
    { "w-hyjal", "Reach Mount Hyjal", 55, 60 }, { "w-guardians", "Guardians of Hyjal to Honored", 55, 60 },
    { "w-bg", "Win a Darkspear Islands battleground", 30, 60 }, { "w-camp", "Set up a camp", 4, 60 },
  } },
}
ns.GROUPS = GROUPS

-- Forever quest IDs per dungeon (QuestieDB Forever DB). Two completed quests count as proof of a
-- run, since a single quest can be a lead-in done outside; dungeons with one quest need that one.
local DUNGEON_QUEST_IDS = {}
for _, d in ipairs(F.dungeons or {}) do
  local list = {}
  for _, id in ipairs((d.quests or {}).Horde or {}) do list[#list + 1] = id end
  for _, id in ipairs((d.quests or {}).Alliance or {}) do list[#list + 1] = id end
  DUNGEON_QUEST_IDS[d.id] = list
end
local PRIMARY = { Alchemy = 1, Blacksmithing = 1, Enchanting = 1, Engineering = 1, Herbalism = 1,
  Leatherworking = 1, Mining = 1, Skinning = 1, Tailoring = 1 }

local function skill(snap, name)
  for _, s in ipairs(snap.skills or {}) do if s.n == name then return s end end
end

-- Tick what the snapshot proves (never unticks)
function ns.autoTick(snap, done)
  local L = snap.level or 1
  local prim = 0
  for _, s in ipairs(snap.skills or {}) do if PRIMARY[s.n] then prim = prim + 1 end end
  local pts = 0
  for _, t in ipairs(snap.talents or {}) do pts = pts + (t.v or 0) end
  if L >= 10 then done["m-start"] = true end
  if pts > 0 then done["m-talent"] = true end
  if prim >= 2 then done["m-prof"] = true end
  if L >= 60 then done["m-60"] = true end
  if (snap.mounts or 0) > 0 and L >= 40 then done["m-mount"] = true end
  local have = {}
  for _, id in ipairs(snap.completed or {}) do have[id] = true end
  for item, ids in pairs(DUNGEON_QUEST_IDS) do
    local n = 0
    for _, id in ipairs(ids) do if have[id] then n = n + 1 end end
    if n >= math.min(2, #ids) and n > 0 then done[item] = true end
  end
  for _, t in ipairs(snap.completedTitles or {}) do if t:find("^Camping") then done["w-camp"] = true end end
  for _, r in ipairs(snap.reps or {}) do
    if (r.n:find("Supply and Logistics") or r.n:find("Commerce Authority"))
      and (r.st == "Honored" or r.st == "Revered" or r.st == "Exalted") then done["w-supply"] = true end
    if r.n == "Guardians of Hyjal" and (r.st == "Honored" or r.st == "Revered" or r.st == "Exalted") then done["w-guardians"] = true end
  end
end

------------------------------------------------------------------------------
-- Advisor (mirrors the website's rules)
------------------------------------------------------------------------------
-- Talent suggestions: detect the spec from the tree holding the most spent points
-- (Forever trees from TalentData.lua), then rank buyable talents by that spec's
-- leveling priority list (finishing half-filled talents breaks ties). Names match exactly.
function ns.talentIdeas(snap, count)
  local specs = ns.TALENT_PRIORITY and ns.TALENT_PRIORITY[snap.class or ""]
  local trees = ns.TALENT_TREES and ns.TALENT_TREES[snap.class or ""]
  local talents = snap.talents or {}
  local function norm(s) return (s or ""):lower():gsub("^%s+", ""):gsub("%s+$", "") end
  local function match(name, keys)
    local n = norm(name)
    for i, k in ipairs(keys) do if norm(k) == n then return i end end
  end
  local spec, keys, bestPts = nil, {}, -1
  for name, list in pairs(trees or specs or {}) do
    local pts = 0
    for _, t in ipairs(talents) do if (t.v or 0) > 0 and match(t.n, list) then pts = pts + t.v end end
    if pts > bestPts then spec, bestPts = name, pts end
  end
  if spec and specs then keys = specs[spec] or {} end
  local cands = {}
  for _, t in ipairs(talents) do
    if (t.v or 0) < (t.max or 0) and t.avail ~= false then
      local score = match(t.n, keys) or 100
      if (t.v or 0) > 0 then score = score - 0.5 end
      cands[#cands + 1] = { t = t, s = score }
    end
  end
  table.sort(cands, function(a, b) if a.s == b.s then return a.t.n < b.t.n end return a.s < b.s end)
  local out = {}
  for i = 1, math.min(count or 3, #cands) do
    local t = cands[i].t
    out[i] = t.n .. " (" .. (t.v or 0) .. "/" .. t.max .. ")"
  end
  return spec, out
end

------------------------------------------------------------------------------
-- Class spells: every rank, its level, and whether you know / can train it
------------------------------------------------------------------------------
local function money(copper)
  copper = copper or 0
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g > 0 then return g .. "g " .. s .. "s" end
  if s > 0 then return s .. "s " .. c .. "c" end
  return c .. "c"
end
ns.money = money

local function isKnown(id)
  return (safe(IsPlayerSpell, id) or safe(IsSpellKnown, id)) and true or false
end

-- Spellbook slot -> name, rank text. Forever's client has C_SpellBook (banks in Enum.SpellBookSpellBank);
-- older clients have the GetSpellBookItemName / HasPetSpells globals. Try the new one first.
local function bookItem(i, pet)
  local CS = C_SpellBook
  if CS and (CS.GetSpellBookItemInfo or CS.GetSpellBookItemName) then
    local banks = (Enum and Enum.SpellBookSpellBank) or {}
    local bank = pet and (banks.Pet or 1) or (banks.Player or 0)
    if CS.GetSpellBookItemInfo then
      local info = safe(CS.GetSpellBookItemInfo, i, bank)
      if type(info) == "table" and info.name then return info.name, info.subName end
    end
    if CS.GetSpellBookItemName then return safe(CS.GetSpellBookItemName, i, bank) end
    return nil
  end
  local getName = GetSpellBookItemName or GetSpellName
  if not getName then return nil end
  return safe(getName, i, pet and (BOOKTYPE_PET or "pet") or (BOOKTYPE_SPELL or "spell"))
end
ns.bookItem = bookItem

local function petSpellCount()
  local n = C_SpellBook and C_SpellBook.HasPetSpells and safe(C_SpellBook.HasPetSpells)
  if not n then n = safe(HasPetSpells) end
  return tonumber(n) or 0
end

------------------------------------------------------------------------------
-- Trainer scan: when you open your class trainer, save every spell it lists (learned, ready and
-- not yet available) with its level and cost, so the Spells tab works without a shipped spell
-- list (the public edition has no SpellData.lua). Saved per class and race, account-wide.
------------------------------------------------------------------------------
local function scanKey(snap)
  return (snap.classFile or "?") .. ":" .. tostring(snap.raceId or 0)
end

local scanTip
local function serviceSpellId(i)
  if not scanTip then
    scanTip = CreateFrame("GameTooltip", "ForeverLedgerScanTip", nil, "GameTooltipTemplate")
  end
  if not (scanTip.SetTrainerService and scanTip.GetSpell) then return nil end
  scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
  pcall(scanTip.SetTrainerService, scanTip, i)
  local ok, _, id = pcall(scanTip.GetSpell, scanTip)
  scanTip:Hide()
  return ok and tonumber(id) or nil
end

-- Spell names in your own spellbook (not the pet's), to recognise your class trainer.
local function bookNames()
  local names = {}
  for i = 1, 400 do
    local n = bookItem(i)
    if not n then break end
    names[n] = true
  end
  return names
end

-- Class trainer, not a profession or pet trainer. It passes if its headers are your talent trees,
-- or it has no headers, or some spell it lists is already in your spellbook.
-- Returns ok, reason (the reason goes to /ledger trainer).
local function isClassTrainer(headers, names)
  if IsTradeskillTrainer and safe(IsTradeskillTrainer) then return false, "profession trainer" end
  if #headers == 0 then return true, "no headers" end
  if GetTalentTabInfo then
    for t = 1, 3 do
      local a, b = safe(GetTalentTabInfo, t)
      local tree = type(a) == "string" and a or (type(b) == "string" and b) or nil -- old API: name first; newer: id, name
      for _, h in ipairs(headers) do if tree and h == tree then return true, "talent tree headers" end end
    end
  end
  local book = bookNames()
  for _, n in ipairs(names) do if book[n] then return true, "spells you know" end end
  return false, "headers " .. table.concat(headers, ", ") .. " match no talent tree or known spell"
end

-- What the last scan saw, for /ledger trainer.
ns.trainerLog = { tried = 0 }

local scanning = false
function ns.scanTrainer()
  if scanning then return false end
  local log = ns.trainerLog
  log.tried = log.tried + 1
  if not (GetNumTrainerServices and GetTrainerServiceInfo) then log.result = "this client has no trainer API"; return false end
  scanning = true
  local ok, saved, count = pcall(ns.doScanTrainer, log)
  scanning = false
  if not ok then log.result = "error: " .. tostring(saved); return false end
  return saved, count
end

function ns.doScanTrainer(log)
  -- Show every kind of service while we read, then put the player's filters back.
  local saved = {}
  if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for _, kind in ipairs({ "available", "unavailable", "used" }) do
      saved[kind] = GetTrainerServiceTypeFilter(kind)
      if not saved[kind] then pcall(SetTrainerServiceTypeFilter, kind, 1) end
    end
  end
  if ExpandTrainerSkillLine then pcall(ExpandTrainerSkillLine, 0) end

  local tabs, tabIndex, spells, byNameRank, headers, names, kinds = {}, {}, {}, {}, {}, {}, {}
  local tab = 0
  local total = GetNumTrainerServices() or 0
  for i = 1, total do
    local name, rankText, kind = GetTrainerServiceInfo(i)
    kinds[tostring(kind)] = (kinds[tostring(kind)] or 0) + 1
    if name and kind ~= "header" then names[#names + 1] = name end
    if kind == "header" and name then
      headers[#headers + 1] = name
      if not tabIndex[name] then tabs[#tabs + 1] = name; tabIndex[name] = #tabs end
      tab = tabIndex[name]
    elseif name and (kind == "available" or kind == "unavailable" or kind == "used") then
      local rank = tonumber(tostring(rankText or ""):match("(%d+)"))
      local cost = GetTrainerServiceCost and tonumber((GetTrainerServiceCost(i))) or 0
      local sp = { id = serviceSpellId(i) or -i, level = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or 1,
        tab = math.max(tab, 1), rank = rank, cost = cost, n = name, used = kind == "used" or nil }
      if not rank then sp.general = true end
      spells[#spells + 1] = sp
      byNameRank[name .. "#" .. tostring(rank)] = sp
    end
  end

  for kind, was in pairs(saved) do if not was then pcall(SetTrainerServiceTypeFilter, kind, 0) end end

  local kindText = {}
  for k, n in pairs(kinds) do kindText[#kindText + 1] = k .. " " .. n end
  log.services, log.kinds, log.headers = total, table.concat(kindText, ", "), table.concat(headers, ", ")
  if #spells == 0 then log.result = "no spells listed yet"; return false end
  if ns.savePetTrainer and ns.savePetTrainer(spells, names, log) then return true, #spells end
  local isClass, why = isClassTrainer(headers, names)
  log.why = why
  if not isClass then log.result = "skipped: " .. why; return false end
  for _, sp in ipairs(spells) do -- each rank points at the one before it, like SpellData does
    local prev = sp.rank and sp.rank > 1 and byNameRank[sp.n .. "#" .. (sp.rank - 1)]
    if prev then sp.prev = prev.id end
  end
  table.sort(spells, function(a, b)
    if a.level ~= b.level then return a.level < b.level end
    if a.n ~= b.n then return a.n < b.n end
    return (a.rank or 0) < (b.rank or 0)
  end)
  if #tabs == 0 then tabs = { "General" } end
  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.trainer = ForeverLedgerDB.trainer or {}
  local snap = { classFile = select(2, safe(UnitClass, "player")), raceId = select(3, safe(UnitRace, "player")) }
  local key = scanKey(snap)
  local first = not ForeverLedgerDB.trainer[key]
  ForeverLedgerDB.trainer[key] = { tabs = tabs, spells = spells, at = time and time() or 0 }
  log.result = "saved " .. #spells .. " spells as " .. key
  if first and ns.say then ns.say("read " .. #spells .. " spells from your trainer. The Spells tab is ready.") end
  if ns.RefreshIfShowing then ns.RefreshIfShowing() end
  return true, #spells
end

-- Scan on the next frame and again a moment later: some clients fill the list after the event.
local trainerWatch = CreateFrame("Frame")
trainerWatch:RegisterEvent("TRAINER_SHOW")
trainerWatch:SetScript("OnEvent", function()
  if not C_Timer then ns.scanTrainer() return end
  C_Timer.After(0, function() ns.scanTrainer() end)
  C_Timer.After(1, function() ns.scanTrainer() end)
end)

-- /ledger trainer: what the last scan saw and what's saved.
function ns.trainerReport()
  local log, say = ns.trainerLog, ns.say or print
  if log.tried == 0 then
    say("no trainer opened since the last /reload. Open your class trainer, then run /ledger trainer again.")
  else
    say("trainer scan: " .. tostring(log.result or "?"))
    if log.services then say("  " .. log.services .. " lines (" .. (log.kinds or "") .. "); headers: " .. (log.headers ~= "" and log.headers or "none")) end
  end
  local n = 0
  for k, v in pairs(ForeverLedgerDB and ForeverLedgerDB.trainer or {}) do
    n = n + 1
    say("  saved " .. k .. ": " .. #(v.spells or {}) .. " spells")
  end
  if n == 0 then say("  nothing saved yet") end
  for k, v in pairs(ForeverLedgerDB and ForeverLedgerDB.petTrainer or {}) do
    say("  saved pet training for " .. k .. ": " .. #(v.spells or {}) .. " abilities")
  end
end

------------------------------------------------------------------------------
-- Pet training. Warlock demons learn from Grimoire books sold by the demon trainer (a vendor
-- window); hunter pets learn from a pet trainer (a trainer window). Both lists are saved per
-- class, account-wide, in ForeverLedgerDB.petTrainer[CLASS] = { spells = { {n, rank, level, cost, pet} } }.
-- What each pet already knows is read from its spellbook whenever it's out, and saved per character
-- in charStore().pets[key] = { family, known = { [ability] = highest rank } } (key: demon type for
-- warlocks, the pet's name for hunters, since every hunter pet is different).
------------------------------------------------------------------------------
-- Which demon each grimoire teaches (anything else goes under "Other demons").
local DEMON_OF = {
  ["Firebolt"] = "Imp", ["Blood Pact"] = "Imp", ["Fire Shield"] = "Imp", ["Phase Shift"] = "Imp",
  ["Torment"] = "Voidwalker", ["Sacrifice"] = "Voidwalker", ["Consume Shadows"] = "Voidwalker", ["Suffering"] = "Voidwalker",
  ["Lash of Pain"] = "Succubus", ["Soothing Kiss"] = "Succubus", ["Seduction"] = "Succubus", ["Lesser Invisibility"] = "Succubus",
  ["Devour Magic"] = "Felhunter", ["Tainted Blood"] = "Felhunter", ["Spell Lock"] = "Felhunter", ["Paranoia"] = "Felhunter",
}
local DEMON_ORDER = { "Imp", "Voidwalker", "Succubus", "Felhunter", "Other demons" }
ns.DEMON_OF = DEMON_OF

local function playerClass() return select(2, safe(UnitClass, "player")) end

local function petStore()
  local c = ns.charStore()
  c.pets = c.pets or {}
  return c.pets
end

-- Merge a fresh list into the saved one (keyed by name + rank) so nothing seen before is lost.
local function savePetList(class, list)
  ForeverLedgerDB.petTrainer = ForeverLedgerDB.petTrainer or {}
  local old = ForeverLedgerDB.petTrainer[class] or { spells = {} }
  local by = {}
  for _, sp in ipairs(old.spells) do by[sp.n .. "#" .. tostring(sp.rank)] = sp end
  for _, sp in ipairs(list) do
    local k = sp.n .. "#" .. tostring(sp.rank)
    local was = by[k]
    if was then
      sp.level = sp.level or was.level
      sp.cost = (sp.cost and sp.cost > 0) and sp.cost or was.cost
    end
    by[k] = sp
  end
  local spells = {}
  for _, sp in pairs(by) do spells[#spells + 1] = sp end
  table.sort(spells, function(a, b)
    local la, lb = a.level or 99, b.level or 99
    if la ~= lb then return la < lb end
    if a.n ~= b.n then return a.n < b.n end
    return (a.rank or 0) < (b.rank or 0)
  end)
  local first = not ForeverLedgerDB.petTrainer[class]
  ForeverLedgerDB.petTrainer[class] = { spells = spells, at = time and time() or 0 }
  return first, #spells
end

-- Hunter pet trainer: a trainer window with Growl or the resistances.
function ns.savePetTrainer(spells, names, log)
  if playerClass() ~= "HUNTER" then return false end
  local looks = false
  for _, n in ipairs(names) do if n == "Growl" or n:find(" Resistance$") then looks = true end end
  if not looks then return false end
  local list = {}
  for _, sp in ipairs(spells) do
    list[#list + 1] = { n = sp.n, rank = sp.rank, level = sp.level, cost = sp.cost, pet = "Pet trainer" }
  end
  local first, n = savePetList("HUNTER", list)
  log.result = "saved " .. n .. " pet trainer abilities"
  if first and ns.say then ns.say("read " .. n .. " abilities from the pet trainer. See the Spells tab.") end
  if ns.RefreshIfShowing then ns.RefreshIfShowing() end
  return true
end

-- Warlock demon trainer: a vendor selling "Grimoire of Firebolt (Rank 2)" books.
local function merchantItem(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = safe(C_MerchantFrame.GetItemInfo, i)
    if type(info) == "table" then return info.name, info.price end
  end
  local name, _, price = safe(GetMerchantItemInfo, i)
  return name, price
end

function ns.scanGrimoires()
  if playerClass() ~= "WARLOCK" or not GetMerchantNumItems then return false end
  local list = {}
  for i = 1, safe(GetMerchantNumItems) or 0 do
    local name, price = merchantItem(i)
    local what = type(name) == "string" and name:match("^Grimoire of (.+)$")
    if what then
      local ability, rank = what:match("^(.-)%s*%(Rank (%d+)%)$")
      ability = ability or what
      local link = safe(GetMerchantItemLink, i)
      local minLevel = link and select(5, safe(GetItemInfo, link)) or nil
      list[#list + 1] = { n = ability, rank = tonumber(rank), level = tonumber(minLevel), cost = tonumber(price) or 0,
        pet = DEMON_OF[ability] or "Other demons", item = name }
    end
  end
  if #list == 0 then return false end
  local first, n = savePetList("WARLOCK", list)
  if first and ns.say then ns.say("read " .. n .. " grimoires from the demon trainer. See the Spells tab.") end
  if ns.RefreshIfShowing then ns.RefreshIfShowing() end
  return true, n
end

-- Read the summoned pet's spellbook.
function ns.readPetBook()
  if not (UnitExists and safe(UnitExists, "pet")) then return false end
  local num = petSpellCount()
  if num == 0 then return false end
  local class = playerClass()
  local family = safe(UnitCreatureFamily, "pet") or "Pet"
  local key = class == "WARLOCK" and family or (safe(UnitName, "pet") or family)
  local known = {}
  for i = 1, num do
    local n, sub = bookItem(i, true)
    if n then
      local r = tonumber(tostring(sub or ""):match("(%d+)")) or 1
      known[n] = math.max(known[n] or 0, r)
    end
  end
  if not next(known) then return false end -- book not loaded yet; SPELLS_CHANGED comes again
  petStore()[key] = { family = family, known = known, at = time and time() or 0 }
  if ns.RefreshIfShowing then ns.RefreshIfShowing() end
  return true, key
end

local petWatch = CreateFrame("Frame")
for _, e in ipairs({ "MERCHANT_SHOW", "UNIT_PET", "PET_BAR_UPDATE", "PLAYER_LOGIN", "SPELLS_CHANGED" }) do
  pcall(petWatch.RegisterEvent, petWatch, e)
end
petWatch:SetScript("OnEvent", function(_, event, unit)
  if event == "MERCHANT_SHOW" then
    -- again a moment later: item levels need the item cache
    if C_Timer then
      C_Timer.After(0, function() ns.scanGrimoires() end)
      C_Timer.After(1, function() ns.scanGrimoires() end)
    else ns.scanGrimoires() end
  elseif event ~= "UNIT_PET" or unit == "player" then
    if C_Timer then C_Timer.After(0.5, function() ns.readPetBook() end) else ns.readPetBook() end
  end
end)

-- Rows for the Spells tab: { { title, seen, rows = { { sp, status } } } } grouped by demon or pet.
-- status: known | train | future | check (level reached, but that pet hasn't been summoned yet)
function ns.petSpells(snap)
  local data = ForeverLedgerDB.petTrainer and ForeverLedgerDB.petTrainer[snap.classFile or ""]
  if not data then return nil end
  local pets, L = petStore(), snap.level or 1
  local groups, byTitle = {}, {}
  local function group(title)
    if not byTitle[title] then byTitle[title] = { title = title, rows = {} }; groups[#groups + 1] = byTitle[title] end
    return byTitle[title]
  end
  if snap.classFile == "WARLOCK" then for _, d in ipairs(DEMON_ORDER) do group(d) end end
  -- Hunters: what the pet you have out (or the last one seen) knows
  local hunterPet
  if snap.classFile == "HUNTER" then
    local cur = safe(UnitName, "pet")
    hunterPet = cur and pets[cur] and cur
    if not hunterPet then
      local best = -1
      for k, v in pairs(pets) do if (v.at or 0) > best then best, hunterPet = v.at or 0, k end end
    end
  end
  for _, sp in ipairs(data.spells) do
    local title = snap.classFile == "WARLOCK" and (sp.pet or "Other demons") or (hunterPet or "Your pet")
    local g = group(title)
    local seen = pets[snap.classFile == "WARLOCK" and title or hunterPet or ""]
    g.seen = seen and true or false
    local status
    if seen and (seen.known[sp.n] or 0) >= (sp.rank or 1) then status = "known"
    elseif (sp.level or 99) <= L then status = seen and "train" or "check"
    else status = "future" end
    g.rows[#g.rows + 1] = { sp = sp, status = status }
  end
  -- Grimoires teach one rank and ranks can be skipped, so per ability only the highest rank you can
  -- get now matters (lower ones become "skip"), and only the next future rank is worth listing ("later").
  for _, g in ipairs(groups) do
    local best, nextUp = {}, {}
    for _, row in ipairs(g.rows) do
      local n, r = row.sp.n, row.sp.rank or 1
      if row.status == "train" or row.status == "check" then
        if not best[n] or r > (best[n].sp.rank or 1) then best[n] = row end
      elseif row.status == "future" then
        if not nextUp[n] or r < (nextUp[n].sp.rank or 1) then nextUp[n] = row end
      end
    end
    for _, row in ipairs(g.rows) do
      local n = row.sp.n
      if (row.status == "train" or row.status == "check") and best[n] ~= row then row.status = "skip"
      elseif row.status == "future" and nextUp[n] ~= row then row.status = "later" end
    end
  end
  local out = {}
  for _, g in ipairs(groups) do if #g.rows > 0 then out[#out + 1] = g end end
  return out
end

-- Grimoires / pet abilities you can get right now (only counts pets you've summoned).
function ns.petTrainSummary(snap)
  local groups = ns.petSpells(snap)
  if not groups then return nil end
  local n, cost = 0, 0
  for _, g in ipairs(groups) do
    for _, row in ipairs(g.rows) do if row.status == "train" then n, cost = n + 1, cost + (row.sp.cost or 0) end end
  end
  return { count = n, cost = cost }
end

-- The spell list: shipped SpellData (personal edition) first, else what your trainer showed you.
function ns.spellData(snap)
  local shipped = ns.SPELLS and ns.SPELLS[snap.classFile or ""]
  if shipped then return shipped, "shipped" end
  local scanned = ForeverLedgerDB and ForeverLedgerDB.trainer and ForeverLedgerDB.trainer[scanKey(snap)]
  if scanned then return scanned, "trainer" end
  return nil
end

-- Returns a list of { spell, status } for the player's class, faction and race.
-- status: known | train | quest | book | talent | future
function ns.classSpells(snap)
  local data = ns.spellData(snap)
  if not data then return {}, nil end
  local L = snap.level or 1
  local list, byId, known = {}, {}, {}
  for _, sp in ipairs(data.spells) do
    if (not sp.faction or sp.faction == snap.faction) and (not sp.race or sp.race == snap.raceId) then
      list[#list + 1] = { sp = sp }
      byId[sp.id] = sp
      if isKnown(sp.id) or (sp.id < 0 and sp.used) then known[sp.id] = true end -- id < 0: trainer gave no spell id
    end
  end
  -- A known higher rank means every lower rank is learned too
  for id in pairs(known) do
    local cur = byId[id]
    while cur and cur.prev do
      known[cur.prev] = true
      if cur.prevAlt then for _, alt in ipairs(cur.prevAlt) do known[alt] = true end end
      cur = byId[cur.prev]
    end
  end
  for _, row in ipairs(list) do
    local sp = row.sp
    if known[sp.id] then row.status = "known"
    elseif sp.requires and not isKnown(sp.requires) then row.status = "talent"
    elseif sp.quest then row.status = "quest"
    elseif sp.book then row.status = "book"
    elseif sp.level <= L and (not sp.prev or known[sp.prev]) and (not sp.needs or known[sp.needs[1]]) then row.status = "train"
    else row.status = "future" end
  end
  return list, data.tabs
end

-- Adds trainer counts and costs to the snapshot (used by both advisors)
function ns.trainSummary(snap)
  if not ns.spellData(snap) then snap.trainNow, snap.nextTrain = nil, nil; return end
  local list = ns.classSpells(snap)
  local now, nowCost, names = 0, 0, {}
  local nextLevel, nextCount, nextCost = nil, 0, 0
  local L = snap.level or 1
  for _, row in ipairs(list) do
    if row.status == "train" then
      now, nowCost = now + 1, nowCost + (row.sp.cost or 0)
      names[#names + 1] = row.sp.n .. (row.sp.rank and (" " .. row.sp.rank) or "")
    elseif row.status == "future" and row.sp.cost and row.sp.level > L then
      if not nextLevel or row.sp.level < nextLevel then nextLevel, nextCount, nextCost = row.sp.level, 0, 0 end
      if row.sp.level == nextLevel then nextCount, nextCost = nextCount + 1, nextCost + row.sp.cost end
    end
  end
  snap.trainNow = { count = now, cost = nowCost, names = names }
  if nextLevel then snap.nextTrain = { level = nextLevel, count = nextCount, cost = nextCost } end
end

local TIERS = { [75] = { "Journeyman", 50, 10 }, [150] = { "Expert", 125, 20 }, [225] = { "Artisan", 200, 35 } }

local function advise(snap, done)
  local m, L = {}, snap.level or 1
  local function add(p, title, body, icon) m[#m + 1] = { p = p, t = title, b = body, icon = icon } end
  local gold = math.floor((snap.money or 0) / 10000)

  local ready, readyXP = {}, 0
  for _, q in ipairs(snap.quests or {}) do
    if q.ready then
      ready[#ready + 1] = q.n
      if L < 60 and q.id and GetQuestLogRewardXP then
        local qxp = safe(GetQuestLogRewardXP, q.id)
        if type(qxp) == "number" and qxp > 0 then readyXP = readyXP + math.floor(qxp) end
      end
    end
  end
  if #ready > 0 then
    local xpNote = ""
    if readyXP > 0 and L < 60 then
      local xpMax = snap.xpMax or 0
      if xpMax > 0 and ((snap.xp or 0) + readyXP) >= xpMax then
        xpNote = "  (+" .. readyXP .. " XP - enough to ding " .. (L + 1) .. "!)"
      elseif xpMax > 0 then
        xpNote = "  (+" .. readyXP .. " XP, " .. math.floor(readyXP / xpMax * 100 + 0.5) .. "% of level)"
      else
        xpNote = "  (+" .. readyXP .. " XP)"
      end
    end
    add(1, "Turn in " .. #ready .. " finished quest" .. (#ready > 1 and "s" or ""), table.concat(ready, ", ") .. xpNote)
  end

  local tn, nt = snap.trainNow, snap.nextTrain
  if tn and tn.count > 0 then
    local shown = {}
    for i = 1, math.min(4, #tn.names) do shown[i] = tn.names[i] end
    add(1, "Train " .. tn.count .. " spell" .. (tn.count > 1 and "s" or "") .. " now (" .. money(tn.cost) .. ")",
      table.concat(shown, ", ") .. (#tn.names > 4 and ", ..." or "") .. (math.floor((snap.money or 0)) < tn.cost and " You're short on gold for all of them." or ""))
  elseif nt then
    add(3, "Next trainer visit: level " .. nt.level, nt.count .. " spell" .. (nt.count > 1 and "s" or "") .. ", about " .. money(nt.cost) .. ". See the Spells tab.")
  elseif L < 60 and not tn then
    if L % 2 == 0 then add(1, "Train at level " .. L, "New ranks are not learned automatically.")
    else add(2, "Train again at level " .. (L + 1), "Visit your class trainer every even level.") end
  end

  local pet = ns.petTrainSummary and ns.petTrainSummary(snap)
  if pet and pet.count > 0 then
    local who = snap.classFile == "WARLOCK" and "grimoire" or "pet ability"
    add(2, "Buy " .. pet.count .. " " .. who .. (pet.count > 1 and "s" or "") .. " (" .. money(pet.cost) .. ")",
      snap.classFile == "WARLOCK" and "From the demon trainer. See Pet training on the Spells tab." or "From a pet trainer. See Pet training on the Spells tab.")
  end

  local pts = 0
  for _, t in ipairs(snap.talents or {}) do pts = pts + (t.v or 0) end
  local spec, ideas = ns.talentIdeas(snap, 3)
  local ideaText = #ideas > 0 and ("Suggested: " .. table.concat(ideas, ", ") .. ".") or "Open your talents (N)."
  if L >= 10 and pts < L - 9 then
    add(1, "Spend " .. (L - 9 - pts) .. " talent point" .. ((L - 9 - pts) > 1 and "s" or ""), ideaText)
  elseif L >= 10 and L < 60 and #ideas > 0 then
    add(3, "Next talent points" .. (spec and (" (" .. spec .. ")") or ""), ideaText)
  end

  -- Profession breakpoints: the Professions module gives richer advice when it is loaded
  for _, s in ipairs((ns.hasTab and ns.hasTab("professions")) and {} or (snap.skills or {})) do
    local t = TIERS[s.max]
    if t and (PRIMARY[s.n] or s.n == "First Aid" or s.n == "Cooking" or s.n == "Fishing") then
      if s.v >= t[2] and L >= t[3] then
        add(s.v >= s.max - 5 and 1 or 2, "Train " .. t[1] .. " " .. s.n, s.v .. "/" .. s.max .. ": the trainer can raise your cap.")
      elseif s.v >= t[2] - 10 and L >= t[3] then
        add(3, s.n .. ": " .. (t[2] - s.v) .. " points to " .. t[1], "At " .. t[2] .. " the trainer can raise your cap.")
      end
    end
  end
  if not skill(snap, "First Aid") and L >= 8 then add(1, "Learn First Aid", "Free healing from the cloth you loot. Any major city.") end

  if (snap.bagTotal or 0) > 0 and snap.bagUsed >= snap.bagTotal - 2 then
    add(2, "Bags are full (" .. snap.bagUsed .. "/" .. snap.bagTotal .. ")", "Vendor greys and bank crafting materials.")
  end

  local empty = {}
  for _, e in ipairs(snap.equip or {}) do
    if not e.item and e.slot ~= "Shirt" and e.slot ~= "Tabard" and e.slot ~= "Ranged"
      and not (e.slot == "Off Hand" and snap.twoHand) then empty[#empty + 1] = e.slot end
  end
  if #empty > 0 then add(2, "Fill empty slots: " .. table.concat(empty, ", "), "Check quest rewards and the Auction House.") end

  -- Class milestones from ForeverData (Felhunter at 30, Felsteed / Warhorse quests at 40, ...)
  local known = {}
  for _, s in ipairs(snap.spells or {}) do known[s] = true end
  local milestones = (F.classMilestones or {})[snap.classFile or ""] or {}
  local classMount
  for _, ms in ipairs(milestones) do
    if ms.key == "mount" then classMount = ms end
    if ms.spell and not known[ms.spell] and L >= ms.level - 2 and L < ms.level + 10 then
      add(L >= ms.level and 1 or 3, ms.spell .. " (level " .. ms.level .. ")", (ms.note or "Class quest") .. (L < ms.level and (". Opens at " .. ms.level .. ".") or "."))
    end
  end

  local mountLevel, mountGold = MOUNT.level or 40, math.floor((MOUNT.costCopper or 1000000) / 10000)
  if L >= mountLevel - 15 and L < mountLevel and gold < mountGold then
    add(L >= mountLevel - 4 and 1 or 2, "Save for riding at " .. mountLevel,
      mountGold .. "g and the training includes your first mount. You have " .. gold .. "g: save ~" ..
      math.ceil((mountGold - gold) / math.max(1, mountLevel - L)) .. "g per level." ..
      (classMount and (" Your " .. classMount.spell:gsub("^Summon ", "") .. " is a free class quest.") or ""))
  end
  if L >= mountLevel and not done["m-mount"] then add(1, "Learn riding (" .. mountGold .. "g, mount included)", "The biggest levelling speed-up.") end
  if L >= ((F.dualSpec or {}).level or 40) and not done["m-dual"] then
    add(2, "Learn Dual Talent Specialization", "From your class trainer (reported around " .. math.floor(((F.dualSpec or {}).costCopper or 500000) / 10000) .. "g).")
  end

  local dungeons = 0
  for _, it in ipairs(GROUPS[2].items) do
    local id, name, lo, hi, fac = it[1], it[2], it[3], it[4], it[5]
    if dungeons < 2 and not done[id] and (not fac or fac == snap.faction) and L >= lo - 1 and L <= hi then
      add(2, "Run " .. name:gsub("  %(new%)", ""), "Level " .. lo .. "-" .. hi .. (name:find("%(new%)") and ". New in Forever." or "."), ns.UI and ns.UI.ICONS.key)
      dungeons = dungeons + 1
    end
  end
  if (snap.soulTotal or 0) > 0 and snap.soulUsed >= snap.soulTotal - 1 then
    add(3, "Soul bag full (" .. snap.soulUsed .. "/" .. snap.soulTotal .. ")", "Use spare shards on Healthstones.")
  end
  if L >= 58 and not done["r-onyatt"] and not (ns.hasTab and ns.hasTab("endgame")) then
    add(L >= 60 and 2 or 3, "Start Onyxia attunement", "Long chain (LBRS/UBRS + world dragons). Finish before raids open Dec 9.")
  end
  if (snap.rested or 0) > 0 and L < 60 then add(3, snap.rested .. " rested XP banked", "Spend it on kill quests.") end

  local rs = ns.restartCheck and ns.restartCheck()
  if rs then
    add(1, "Restart WoW to finish updating Forever Ledger",
      (#rs.missing > 0 and ("Not loaded yet: " .. table.concat(rs.missing, ", ") .. ". ") or "") ..
      "Exit the game and start it again; /reload can't load files an update added.", ns.UI and ns.UI.ICONS.clock)
  end
  for _, fn in ipairs(ns.adviceHooks or {}) do pcall(fn, snap, done, add) end
  -- Keep the most urgent copy when two sources give the same advice
  table.sort(m, function(a, b) return a.p < b.p end)
  local seen, out = {}, {}
  for _, mv in ipairs(m) do
    local key = (mv.t or ""):lower()
    if not seen[key] then seen[key] = true; out[#out + 1] = mv end
  end
  return out
end

------------------------------------------------------------------------------
-- Module registry (contract documented in MODULES.md)
------------------------------------------------------------------------------
ns.tabs = ns.tabs or {}
ns.adviceHooks = ns.adviceHooks or {}
ns.snapshotHooks = ns.snapshotHooks or {}
ns.C = { GOLD = GOLD, GREEN = GREEN, RED = RED, ORANGE = ORANGE, BLUE = BLUE, GREY = GREY, WHITE = WHITE, PURPLE = "|cffb67ef0" }
ns.CONTENT_WIDTH = 720

-- def = { id, title, order, render = function(frame, snap, done) end,
--         toggle = { label = function() return "text" end, onClick = function() end } (optional) }
function ns.RegisterTab(def)
  assert(type(def) == "table" and def.id and def.title and def.render, "RegisterTab needs id, title, render")
  for i, t in ipairs(ns.tabs) do
    if t.id == def.id then ns.tabs[i] = def; return end
  end
  ns.tabs[#ns.tabs + 1] = def
  table.sort(ns.tabs, function(a, b) return (a.order or 50) < (b.order or 50) end)
end

function ns.hasTab(id)
  for _, t in ipairs(ns.tabs) do if t.id == id then return true end end
  return false
end

-- fn(snap, done, add) where add(priority 1|2|3, title, body)
function ns.RegisterAdvice(fn) ns.adviceHooks[#ns.adviceHooks + 1] = fn end

-- fn(snap): add fields to the snapshot before it is saved/exported (keep them JSON-friendly)
function ns.RegisterSnapshotHook(fn) ns.snapshotHooks[#ns.snapshotHooks + 1] = fn end

-- Text-only tabs: one wrapped FontString per frame; sizes the frame to fit.
function ns.SetTabText(frame, str)
  if ns.UI then ns.UI.HideAll(frame) end
  if not frame.fl_text then
    frame.fl_text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.fl_text:SetPoint("TOPLEFT", 4, -4)
    frame.fl_text:SetWidth(ns.CONTENT_WIDTH - 8)
    frame.fl_text:SetJustifyH("LEFT")
    frame.fl_text:SetSpacing(2)
  end
  frame.fl_text:SetText(str or "")
  frame.fl_text:Show()
  frame:SetHeight(math.max(10, (frame.fl_text:GetStringHeight() or 0) + 10))
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------
local win
local UI, ICONS = ns.UI, ns.UI.ICONS
local PRI = { { "red", "DO NOW" }, { "orange", "UP NEXT" }, { "blue", "LATER" } }

local function snapAndDone()
  local _, snap = ns.capture()
  return snap or ns.last, ns.charStore().done
end

-- Pick an icon for advice that didn't bring one (modules can pass a 4th arg to add())
local ICON_RULES = {
  { "turn in", ICONS.quest }, { "felhunter", "Interface\\Icons\\Spell_Shadow_SummonFelHunter" },
  { "talent", ICONS.note }, { "spell", ICONS.book }, { "train", ICONS.book }, { "bag", ICONS.bag },
  { "equip", ICONS.slot }, { "slot", ICONS.slot }, { "below your level", ICONS.slot },
  { "repair", ICONS.repair }, { "durability", ICONS.repair }, { "run ", ICONS.key }, { "dungeon", ICONS.key },
  { "mount", ICONS.coin }, { "gold", ICONS.coin }, { "sell", ICONS.coin }, { "save", ICONS.coin },
  { "rested", ICONS.sleep }, { "onyxia", ICONS.dragon }, { "raid", ICONS.dragon }, { "attunement", ICONS.dragon },
  { "soul", ICONS.shard }, { "focus", ICONS.map }, { "quest", ICONS.quest }, { "zone", ICONS.map },
  { "legacy", ICONS.star }, { "reputation", ICONS.star }, { "log off", ICONS.clock }, { "level ", ICONS.clock },
}
local PROFESSIONS = { "first aid", "tailoring", "enchanting", "alchemy", "blacksmithing", "engineering",
  "herbalism", "mining", "skinning", "leatherworking", "cooking", "fishing" }
local function adviceIcon(mv)
  if mv.icon then return mv.icon end
  local t = (mv.t or ""):lower()
  for _, prof in ipairs(PROFESSIONS) do
    if t:find(prof, 1, true) then return UI.ProfessionIcon(prof) end
  end
  for _, r in ipairs(ICON_RULES) do if t:find(r[1], 1, true) then return r[2] end end
  return ICONS.star
end

-- Dismissed advice, per character, keyed by the advice title. Titles carry their
-- numbers ("Train 11 spells now"), so a dismissed item comes back when it changes.
local DISMISS_DAYS = 7
local function dismissedStore()
  local store = ns.charStore()
  store.dismissed = store.dismissed or {}
  return store.dismissed
end
ns.dismissedStore = dismissedStore
local function adviceKey(mv) return (mv.t or ""):lower() end
local showDismissed = false

-- Send dismissals to the website: [{k = lowercased title, at = unix seconds}]
ns.RegisterSnapshotHook(function(snap)
  local list = {}
  for k, at in pairs(dismissedStore()) do
    if type(k) == "string" then list[#list + 1] = { k = k, at = tonumber(at) or 0 } end
  end
  snap.dismissed = list
end)

-- Live advice with expired/obsolete dismissals pruned; returns list, dismissed map, hidden count
local function currentAdvice(snap, done)
  local d, now = dismissedStore(), time()
  local list, live, hidden = advise(snap, done), {}, 0
  for _, mv in ipairs(list) do live[adviceKey(mv)] = true end
  for k, at in pairs(d) do
    if not live[k] or now - (tonumber(at) or 0) > DISMISS_DAYS * 86400 then d[k] = nil end
  end
  for _, mv in ipairs(list) do if d[adviceKey(mv)] then hidden = hidden + 1 end end
  return list, d, hidden
end

------------------------------------------------------------------------------
-- Built-in tabs
------------------------------------------------------------------------------
local function renderMoves(frame, snap, done)
  local ui = UI.Begin(frame)
  local list, d = currentAdvice(snap, done)
  local counts = { 0, 0, 0 }
  for _, mv in ipairs(list) do if not d[adviceKey(mv)] then counts[mv.p] = (counts[mv.p] or 0) + 1 end end
  ui:Stats({
    { label = "Do now", value = counts[1], color = counts[1] > 0 and "red" or "grey" },
    { label = "Up next", value = counts[2], color = counts[2] > 0 and "orange" or "grey" },
    { label = "Later", value = counts[3], color = counts[3] > 0 and "blue" or "grey" },
  })
  local shown = 0
  for _, mv in ipairs(list) do
    local key = adviceKey(mv)
    local isDis = d[key] ~= nil
    if (not isDis or showDismissed) and shown < 20 then
      shown = shown + 1
      local pri = PRI[mv.p] or PRI[3]
      ui:Card({
        icon = adviceIcon(mv),
        stripe = (not isDis) and pri[1] or nil,
        title = mv.t, sub = mv.b,
        tag = isDis and "DISMISSED" or pri[2], tagColor = isDis and "grey" or pri[1],
        dim = isDis,
        button = {
          text = isDis and "+" or "x",
          tip = isDis and "Bring this back" or ("Dismiss. It comes back if it changes, or after " .. DISMISS_DAYS .. " days."),
          onClick = function()
            local store = dismissedStore()
            if store[key] then store[key] = nil else store[key] = time() end
            ns.refreshLedger()
          end,
        },
      })
    end
  end
  if shown == 0 then ui:Text(ns.C.GREEN .. "Nothing urgent. Go have fun.|r") end
  ui:Finish()
end

-- Personal To-Do / Notes (per-character + account-wide). Leading "!" pins a note to Next moves.
local function charTodos()
  local s = ns.charStore()
  s.todos = s.todos or {}
  return s.todos
end

local function acctTodos()
  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.todos = ForeverLedgerDB.todos or {}
  return ForeverLedgerDB.todos
end

local function addTodo(list, raw)
  local text = tostring(raw or ""):gsub("|", "/"):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return false end
  local pin = text:sub(1, 1) == "!"
  if pin then text = text:sub(2):gsub("^%s+", "") end
  if text == "" then return false end
  table.insert(list, 1, { text = text:sub(1, 140), pin = pin or nil, at = time and time() or 0 })
  return true
end

local function clearDoneTodos(list)
  local removed = 0
  for i = #list, 1, -1 do
    if list[i].done then table.remove(list, i); removed = removed + 1 end
  end
  return removed
end

local function countDoneTodos()
  local n = 0
  for _, it in ipairs(charTodos()) do if it.done then n = n + 1 end end
  for _, it in ipairs(acctTodos()) do if it.done then n = n + 1 end end
  return n
end

ns.RegisterAdvice(function(_, _, add)
  for _, it in ipairs(charTodos()) do
    if it.pin and not it.done then add(2, it.text, "Pinned note (this character). Tick it off on the To-Do tab.", ICONS.note) end
  end
  for _, it in ipairs(acctTodos()) do
    if it.pin and not it.done then add(2, it.text, "Pinned note (account-wide). Tick it off on the To-Do tab.", ICONS.note) end
  end
end)

local function todoAddWidget(frame)
  if frame.fl_todoRow then return frame.fl_todoRow end
  local T = UI.THEME
  local w = ns.CONTENT_WIDTH or 450
  local row = CreateFrame("Frame", nil, frame)
  row:SetSize(w, 26)

  local box = CreateFrame("Frame", nil, row, UI.TEMPLATE)
  box:SetPoint("LEFT", 0, 0)
  box:SetSize(w - 134, 24)
  if box.SetBackdrop then
    box:SetBackdrop(UI.BACKDROP)
    box:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    box:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end
  local eb = CreateFrame("EditBox", nil, box)
  eb:SetPoint("TOPLEFT", 7, -3)
  eb:SetPoint("BOTTOMRIGHT", -7, 3)
  eb:SetFontObject(ChatFontNormal)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(140)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local function submit(isAcct)
    local ok = addTodo(isAcct and acctTodos() or charTodos(), eb:GetText())
    if ok then
      eb:SetText("")
      UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
      ns.refreshLedger()
    end
  end
  eb:SetScript("OnEnterPressed", function(self)
    submit(IsShiftKeyDown and IsShiftKeyDown())
    self:ClearFocus()
  end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() eb:SetFocus() end)

  local btnChar = UI.MakeButton(row, 58, 24, "+ Char", { tipAnchor = "ANCHOR_TOP" })
  btnChar.tip = "Add to this character's To-Do list (Enter). Start with ! to pin to Next moves."
  btnChar:SetPoint("LEFT", box, "RIGHT", 6, 0)
  btnChar:SetScript("OnClick", function() submit(false) end)

  local btnAcct = UI.MakeButton(row, 64, 24, "+ Acct", { tipAnchor = "ANCHOR_TOP" })
  btnAcct.tip = "Add to your Account-wide To-Do list (Shift+Enter). Shared across all alts."
  btnAcct:SetPoint("LEFT", btnChar, "RIGHT", 4, 0)
  btnAcct:SetScript("OnClick", function() submit(true) end)

  row.edit = eb
  frame.fl_todoRow = row
  return row
end

-- Parse shopping/farming goals from To-Do text:
--   "Runecloth x60", "60x Runecloth", "Farm Silk Cloth x 40" -> itemName, qty
local function parseFarmGoal(text)
  if type(text) ~= "string" then return nil end
  local name, qty = text:match("^(.+)%s+[xX]%s*(%d+)$")
  if not name then
    qty, name = text:match("^(%d+)[xX]%s+(.+)$")
  end
  qty = tonumber(qty)
  if not (name and qty and qty > 0) then return nil end
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  -- Strip optional leading verb ("Buy ", "Farm ", "Collect ", "Get ")
  name = name:gsub("^[Bb]uy%s+", ""):gsub("^[Ff]arm%s+", ""):gsub("^[Cc]ollect%s+", ""):gsub("^[Gg]et%s+", "")
  if #name < 2 then return nil end
  return name, qty
end

local function scanBagNameCounts()
  local counts, ids = {}, {}
  local bags = NUM_BAG_SLOTS or 4
  for bag = 0, bags do
    local n = safe(C_Container and C_Container.GetContainerNumSlots, bag) or 0
    for slot = 1, n do
      local info = safe(C_Container and C_Container.GetContainerItemInfo, bag, slot)
      local id = type(info) == "table" and info.itemID
      local cnt = type(info) == "table" and (info.stackCount or 1) or 0
      if id and cnt > 0 then
        local nm = (C_Item and C_Item.GetItemNameByID and safe(C_Item.GetItemNameByID, id))
          or (GetItemInfo and safe(GetItemInfo, id))
        if type(nm) == "string" and nm ~= "" then
          local nl = nm:lower()
          counts[nl] = (counts[nl] or 0) + cnt
          ids[nl] = ids[nl] or id
        end
      end
    end
  end
  return counts, ids
end

local function countOwnedItem(itemName, bagCounts, bagIds)
  local nl = itemName:lower()
  local inBags = bagCounts[nl] or 0
  local total = inBags
  local id = bagIds[nl]
  if not id and C_Item and C_Item.GetItemInfoInstant then
    local resolved = safe(C_Item.GetItemInfoInstant, itemName)
    if type(resolved) == "number" and resolved > 0 then id = resolved end
  end
  local altCount = 0
  if id and Syndicator and Syndicator.API and Syndicator.API.GetInventoryInfoByItemID then
    local ready = (not Syndicator.API.IsReady) or safe(Syndicator.API.IsReady)
    if ready then
      local sInfo = safe(Syndicator.API.GetInventoryInfoByItemID, id, true, true)
      if type(sInfo) == "table" then
        local sum = 0
        for _, c in ipairs(sInfo.characters or {}) do
          sum = sum + (c.bags or 0) + (c.bank or 0) + (c.mail or 0)
        end
        for _, g in ipairs(sInfo.guilds or {}) do sum = sum + (g.bank or 0) end
        if sum > inBags then altCount = sum - inBags; total = sum end
      end
    end
  end
  return inBags, total, altCount
end

local function renderTodoList(ui, list, emptyMsg, bagCounts, bagIds)
  if #list == 0 then
    ui:Text(emptyMsg, "small")
    return
  end
  -- Show open items first, then ticked items dimmed below
  for pass = 1, 2 do
    for idx, it in ipairs(list) do
      if (pass == 1 and not it.done) or (pass == 2 and it.done) then
        local item, listRef, i = it, list, idx
        local farmItem, farmNeed
        if not item.done then farmItem, farmNeed = parseFarmGoal(item.text) end
        local inBags, totalHave, altHave
        if farmItem then
          inBags, totalHave, altHave = countOwnedItem(farmItem, bagCounts, bagIds)
        end
        local rightTxt = item.done and "done" or (item.pin and "PINNED" or "")
        local rightCol = item.done and "grey" or (item.pin and "orange" or "grey")
        if farmItem and not item.done then
          rightTxt = totalHave .. " / " .. farmNeed
          rightCol = totalHave >= farmNeed and "green" or (totalHave > 0 and "blue" or "grey")
        end
        ui:Check({
          checked = item.done,
          label = item.text,
          color = (farmItem and totalHave >= farmNeed) and "green" or (item.pin and "gold" or "white"),
          right = rightTxt,
          rightColor = rightCol,
          onClick = function(checked)
            item.done = checked and true or nil
            ns.refreshLedger()
          end,
          onDelete = function()
            table.remove(listRef, i)
            ns.refreshLedger()
          end,
        })
        if farmItem and not item.done then
          local extra = altHave > 0 and (" (" .. inBags .. " bags + " .. altHave .. " bank/alts)") or " in bags"
          ui:Bar({
            label = farmItem .. extra,
            value = math.min(totalHave, farmNeed),
            max = farmNeed,
            text = totalHave >= farmNeed and (totalHave .. " / " .. farmNeed .. "  READY") or (totalHave .. " / " .. farmNeed),
            color = totalHave >= farmNeed and "green" or "blue",
          })
        end
      end
    end
  end
end

local function renderTodos(frame, snap)
  local ui = UI.Begin(frame)
  local cList, aList = charTodos(), acctTodos()
  local bagCounts, bagIds = scanBagNameCounts()
  local openN, pinN, doneN = 0, 0, 0
  for _, list in ipairs({ cList, aList }) do
    for _, it in ipairs(list) do
      if it.done then doneN = doneN + 1
      else openN = openN + 1; if it.pin then pinN = pinN + 1 end end
    end
  end
  ui:Stats({
    { label = "Open", value = openN, color = openN > 0 and "gold" or "grey" },
    { label = "Pinned (!)", value = pinN, color = pinN > 0 and "orange" or "grey",
      tooltip = "Start a note with ! to pin it to Next moves until you tick it off." },
    { label = "Done", value = doneN, color = doneN > 0 and "green" or "grey" },
  })

  ui:Header("Add a note or shopping goal", "/todo <text>")
  ui:Place(todoAddWidget(frame), 26)
  ui:Text("Start with ! to pin to Next moves. Add xQty (e.g. Runecloth x60) for a live bag/alt progress bar. Enter = Char, Shift+Enter = Account.", "small")

  ui:Header((snap and snap.name or "This character") .. "'s to-do", #cList > 0 and (#cList .. " item" .. (#cList == 1 and "" or "s")) or nil)
  renderTodoList(ui, cList, "No notes for this character yet.", bagCounts, bagIds)

  ui:Header("Account-wide", #aList > 0 and (#aList .. " shared") or "shared across all alts")
  renderTodoList(ui, aList, "No account-wide notes yet.", bagCounts, bagIds)
  ui:Finish()
end

SLASH_FLTODO1 = "/todo"
SlashCmdList.FLTODO = function(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "" then
    ns.openLedgerTab("checklist")
    return
  end
  local acctRest = msg:match("^[Aa]ccount%s+(.+)$") or msg:match("^[Aa]cct%s+(.+)$")
  if acctRest then
    if addTodo(acctTodos(), acctRest) then
      say("added account note: " .. acctRest)
      ns.RefreshIfShowing("checklist")
    end
  elseif addTodo(charTodos(), msg) then
    say("added note: " .. msg)
    ns.RefreshIfShowing("checklist")
  end
end

local STATUS = {
  known  = { "grey", "Known" },
  train  = { "green", "TRAIN NOW" },
  quest  = { "purple", "Quest" },
  book   = { "blue", "Book" },
  talent = { "orange", "Talent" },
  future = { "white", "" },
}

local PET_STATUS = {
  known  = { "grey", "Known" },
  train  = { "green", "BUY NOW" },
  check  = { "orange", "SUMMON TO CHECK" },
  future = { "white", "" },
}
local PET_ICON = { Imp = "Interface\\Icons\\Spell_Shadow_SummonImp", Voidwalker = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker",
  Succubus = "Interface\\Icons\\Spell_Shadow_SummonSuccubus", Felhunter = "Interface\\Icons\\Spell_Shadow_SummonFelHunter" }

-- Pet training: warlock grimoires per demon, or the hunter pet trainer list for your pet.
local function renderPetSection(ui, snap)
  local cls = snap.classFile
  if cls ~= "WARLOCK" and cls ~= "HUNTER" then return end
  local groups = ns.petSpells(snap)
  if not groups then
    ui:Header("Pet training")
    ui:Card({ icon = ICONS.book, stripe = "blue",
      title = cls == "WARLOCK" and "Visit your demon trainer once" or "Visit a pet trainer once",
      sub = cls == "WARLOCK" and "Open the demon trainer's shop and this section lists every grimoire for your demons, with level and price."
        or "Open a pet trainer's window and this section lists what it teaches. Other abilities (Bite, Claw, Dash...) are learned from wild beasts." })
    return
  end
  local showKnown = ForeverLedgerDB.showKnownSpells
  local sum = ns.petTrainSummary(snap)
  ui:Header("Pet training", sum.count > 0 and (sum.count .. " to buy  -  " .. ns.money(sum.cost)) or "nothing to buy now")
  -- One header per demon/pet. Cards only for what to buy (and known ranks when "show known" is on);
  -- checks and the next upcoming rank are summed up in the header line.
  for _, g in ipairs(groups) do
    local shown, buy, check, soon = {}, 0, 0, nil
    for _, row in ipairs(g.rows) do
      local s = row.status
      if s == "train" or (s == "known" and showKnown) then shown[#shown + 1] = row end
      if s == "train" then buy = buy + 1 end
      if s == "check" then check = check + 1 end
      if s == "future" and (not soon or (row.sp.level or 99) < (soon.level or 99)) then soon = row.sp end
    end
    local bits = {}
    if not g.seen then
      bits[#bits + 1] = check > 0 and ("summon it once to check " .. check .. " grimoire" .. (check > 1 and "s" or ""))
        or "not summoned yet"
    elseif buy > 0 then bits[#bits + 1] = buy .. " to buy"
    else bits[#bits + 1] = "up to date" end
    if soon then bits[#bits + 1] = "next: " .. soon.n .. (soon.rank and (" " .. soon.rank) or "") .. " at " .. (soon.level or "?") end
    ui:Header(g.title, table.concat(bits, "  -  "))
    for _, row in ipairs(shown) do
      local sp, st = row.sp, PET_STATUS[row.status]
      ui:Card({
        icon = PET_ICON[sp.pet] or ICONS.book,
        stripe = row.status == "train" and "green" or (row.status == "check" and "orange" or nil),
        title = sp.n .. (sp.rank and ("  " .. ns.C.GREY .. "Rank " .. sp.rank .. "|r") or ""),
        sub = sp.level and ("Level " .. sp.level) or nil,
        tag = st[2] ~= "" and st[2] or nil, tagColor = st[1],
        right = (sp.cost and sp.cost > 0 and row.status ~= "known") and ns.money(sp.cost) or nil,
        dim = row.status == "known",
      })
    end
  end
  if cls == "HUNTER" then ui:Text("Pet trainers teach Growl and resistances. Bite, Claw, Dash and the rest come from taming wild beasts that know them.", "small") end
end
ns.renderPetSection = renderPetSection

local SPELL_CLASSES = {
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
local SPELL_CLASS_NAME = {}
for _, sc in ipairs(SPELL_CLASSES) do SPELL_CLASS_NAME[sc.file] = sc.name end

local spellViewClass = nil  -- nil = follow player's current class
local spellTabFilter = nil  -- nil = all schools, else tab index
local spellBaseOnly = false -- true = show only Rank 1 / unranked base spells

local function renderSpells(frame, snap)
  local ui = UI.Begin(frame)
  local playerFile = (snap and snap.classFile) or ""
  local activeFile = spellViewClass or (SPELL_CLASS_NAME[playerFile] and playerFile) or "WARRIOR"
  local isOwn = (activeFile == playerFile)
  local activeName = SPELL_CLASS_NAME[activeFile] or (snap and snap.class) or activeFile

  local list, tabs
  if isOwn then
    list, tabs = ns.classSpells(snap)
  else
    local data = ns.SPELLS and ns.SPELLS[activeFile]
    tabs = data and data.tabs or {}
    list = {}
    if data and data.spells then
      for _, sp in ipairs(data.spells) do
        list[#list + 1] = { sp = sp, status = sp.quest and "quest" or "future" }
      end
    end
  end

  local showKnown = ForeverLedgerDB.showKnownSpells
  local L, tn, nt = (snap and snap.level) or 1, snap and snap.trainNow, snap and snap.nextTrain

  if isOwn then
    local rest = 0
    for _, row in ipairs(list) do if row.status == "future" or row.status == "train" then rest = rest + (row.sp.cost or 0) end end
    ui:Stats({
      { label = "Ready to train", value = tn and tn.count or 0, color = (tn and tn.count > 0) and "green" or "grey" },
      { label = "Costs now", value = ns.money(tn and tn.cost or 0), color = "gold" },
      { label = nt and ("Next at level " .. nt.level) or "Next visit", value = nt and (nt.count .. " spells") or "-", color = "white" },
      { label = "Training to 60", value = ns.money(rest), color = "gold" },
    })
  else
    local totalCost, uniq, uniqCount = 0, {}, 0
    for _, row in ipairs(list) do
      local sp = row.sp
      totalCost = totalCost + (sp.cost or 0)
      local key = sp.n or tostring(sp.id)
      if not uniq[key] then uniq[key] = true; uniqCount = uniqCount + 1 end
    end
    ui:Stats({
      { label = "Viewing", value = activeName, color = "gold" },
      { label = "Spells", value = uniqCount, color = "blue" },
      { label = "Total ranks", value = #list, color = "white" },
      { label = "Training 1-60", value = ns.money(totalCost), color = "gold" },
    })
  end

  -- 9-Class selector (single compact row across 720px)
  ui:Header("Class", isOwn and "your class" or ("browsing " .. activeName))
  local clsBtns = {}
  for _, sc in ipairs(SPELL_CLASSES) do
    local sel = (sc.file == activeFile)
    local mine = (sc.file == playerFile)
    local label = sel and ("|cff" .. sc.hex .. "[" .. sc.name .. "]|r")
      or ("|cff" .. sc.hex .. sc.name .. "|r" .. (mine and (ns.C.GREY .. "*|r") or ""))
    clsBtns[#clsBtns + 1] = {
      text = label,
      tip = mine and (sc.name .. " (your character)") or ("Browse all " .. sc.name .. " spells"),
      onClick = function()
        spellViewClass = (sc.file == playerFile) and nil or sc.file
        spellTabFilter = nil
        if ns.refreshLedger then ns.refreshLedger() end
      end,
    }
  end
  ui:Buttons(clsBtns, 9)

  -- School/tab filter + base-rank toggle (single compact row)
  if tabs and #tabs > 0 then
    if spellTabFilter and not tabs[spellTabFilter] then spellTabFilter = nil end
    local fBtns = {
      {
        text = "All",
        color = spellTabFilter == nil and "gold" or "grey",
        tip = "Show spells from all schools",
        onClick = function() spellTabFilter = nil; if ns.refreshLedger then ns.refreshLedger() end end,
      },
    }
    for i, tname in ipairs(tabs) do
      fBtns[#fBtns + 1] = {
        text = tname,
        color = spellTabFilter == i and "gold" or "grey",
        tip = "Filter to " .. tname .. " spells",
        onClick = function() spellTabFilter = i; if ns.refreshLedger then ns.refreshLedger() end end,
      }
    end
    fBtns[#fBtns + 1] = {
      text = spellBaseOnly and "Base only" or "All ranks",
      color = spellBaseOnly and "blue" or "grey",
      tip = "Toggle between showing every spell rank or only Rank 1 / base spells",
      onClick = function() spellBaseOnly = not spellBaseOnly; if ns.refreshLedger then ns.refreshLedger() end end,
    }
    ui:Buttons(fBtns, math.min(6, #fBtns))
  end

  if #list == 0 then
    ui:Card({ icon = ICONS.book, stripe = "blue", title = isOwn and "Visit your class trainer once" or ("No spell data for " .. activeName),
      sub = isOwn and "Open the trainer window and this tab fills in with every spell for your class: what to train now, what's next and what it costs." or "Spell data is missing for this class." })
    if isOwn then renderPetSection(ui, snap) end
    ui:Finish(); return
  end

  -- group rows by level
  local groups, order = {}, {}
  for _, row in ipairs(list) do
    local sp = row.sp
    local passKnown = (not isOwn) or showKnown or row.status ~= "known"
    local passTab = (spellTabFilter == nil) or (sp.tab == spellTabFilter)
    local passRank = (not spellBaseOnly) or (not sp.rank) or (sp.rank == 1)
    if passKnown and passTab and passRank then
      local lv = sp.level or 1
      if not groups[lv] then groups[lv] = { n = 0, cost = 0 }; order[#order + 1] = lv end
      local g = groups[lv]
      g[#g + 1] = row
      g.n = g.n + 1
      if (not isOwn) or row.status ~= "known" then g.cost = g.cost + (sp.cost or 0) end
    end
  end
  if #order == 0 then
    ui:Text("No spells match the current filter.", "small")
  end
  for _, lv in ipairs(order) do
    local g = groups[lv]
    local label = "Level " .. lv .. (isOwn and lv <= L and "  (reached)" or "")
    ui:Header(label, g.n .. " spell" .. (g.n > 1 and "s" or "") .. (g.cost > 0 and ("  -  " .. ns.money(g.cost)) or ""))
    for _, row in ipairs(g) do
      local sp = row.sp
      local name = (C_Spell and C_Spell.GetSpellName and safe(C_Spell.GetSpellName, sp.id)) or sp.n
      local tag, tagColor, stripe, dim
      if isOwn then
        local st = STATUS[row.status]
        tag = st[2] ~= "" and st[2] or nil
        tagColor = st[1]
        stripe = row.status == "train" and "green" or nil
        dim = row.status == "known"
      else
        if sp.quest then tag, tagColor = "QUEST", "purple"
        elseif sp.general then tag, tagColor = "GENERAL", "blue" end
      end
      ui:Card({
        icon = (C_Spell and C_Spell.GetSpellTexture and safe(C_Spell.GetSpellTexture, sp.id)) or ICONS.book,
        stripe = stripe,
        title = name .. (sp.rank and ("  " .. ns.C.GREY .. "Rank " .. sp.rank .. "|r") or ""),
        sub = tabs and tabs[sp.tab] or nil,
        tag = tag, tagColor = tagColor,
        right = (sp.cost and sp.cost > 0 and (not isOwn or row.status ~= "known")) and ns.money(sp.cost) or nil,
        dim = dim,
        tooltip = function(tt)
          if tt.SetSpellByID then tt:SetSpellByID(sp.id) else tt:AddLine(name) end
        end,
      })
    end
  end
  if isOwn then renderPetSection(ui, snap) end -- after your own spells, so it never pushes them down
  ui:Finish()
end
ns.spellsMod = {
  setViewClass = function(file) spellViewClass = file end,
  setTabFilter = function(idx) spellTabFilter = idx end,
  setBaseOnly = function(v) spellBaseOnly = v and true or false end,
}

SLASH_FOREVERLEDGERSPELLS1 = "/spells"
SlashCmdList.FOREVERLEDGERSPELLS = function(msg)
  local arg = msg and msg:match("^%s*(%S+)")
  if arg then
    local low = arg:lower()
    for _, sc in ipairs(SPELL_CLASSES) do
      if sc.name:lower() == low then spellViewClass = sc.file; spellTabFilter = nil; break end
    end
  end
  if ns.openLedgerTab then ns.openLedgerTab("spells") end
end

local STANDING_COLOR = { Hated = "red", Hostile = "red", Unfriendly = "orange", Neutral = "gold",
  Friendly = "green", Honored = "green", Revered = "green", Exalted = "purple" }
local PRIMARY_SKILLS = { Alchemy = 1, Blacksmithing = 1, Enchanting = 1, Engineering = 1, Herbalism = 1,
  Leatherworking = 1, Mining = 1, Skinning = 1, Tailoring = 1, Cooking = 1, Fishing = 1, ["First Aid"] = 1 }

local function renderCharacter(frame, snap)
  local ui = UI.Begin(frame)
  ui:Stats({
    { label = "Rested XP", value = snap.rested and snap.rested > 0 and tostring(snap.rested) or "none", color = "blue" },
    { label = "Bag space", value = snap.bagTotal and ((snap.bagTotal - snap.bagUsed) .. " free") or "-",
      color = (snap.bagTotal and snap.bagTotal - snap.bagUsed <= 2) and "red" or "white" },
    { label = "Soul shards", value = (snap.soulTotal or 0) > 0 and snap.soulUsed or "-", color = "purple" },
    { label = "Quests done", value = #(snap.completed or {}), color = "gold" },
  })
  ui:Header("Where you are")
  ui:KV("Location", (snap.subzone and snap.subzone ~= "" and (snap.subzone .. ", ") or "") .. (snap.zone or ""))
  ui:KV("Hearthstone", snap.hearth)
  ui:Header("Professions and skills")
  for _, s in ipairs(snap.skills or {}) do
    if s.v > 1 then
      ui:Bar({ label = s.n, value = s.v, max = s.max, text = s.v .. " / " .. s.max, color = PRIMARY_SKILLS[s.n] and "blue" or "grey" })
    end
  end
  ui:Header("Reputation")
  for _, r in ipairs(snap.reps or {}) do
    ui:Bar({ label = r.n, value = r.p, max = r.max, text = r.st .. "  " .. r.p .. " / " .. r.max, color = STANDING_COLOR[r.st] or "gold" })
  end
  local spec, ideas = ns.talentIdeas(snap, 5)
  local spent = 0
  for _, t in ipairs(snap.talents or {}) do spent = spent + (t.v or 0) end
  ui:Header("Talents" .. (spec and (" - " .. spec) or ""), spent .. " points spent")
  for _, t in ipairs(snap.talents or {}) do
    if (t.v or 0) > 0 then ui:KV(t.n, t.v .. " / " .. (t.max or t.v), t.v == t.max and "green" or "white") end
  end
  if #ideas > 0 then
    ui:Header("Suggested next talents")
    for i, s in ipairs(ideas) do ui:Card({ icon = ICONS.note, stripe = "green", title = i .. ".  " .. s }) end
    ui:Text("Ranked by original-Classic builds for your spec. Forever reworked some trees.", "small")
  end
  ui:Finish()
end

ns.RegisterTab({ id = "moves", title = "Next moves", order = 10, icon = ICONS.star,
  render = renderMoves,
  toggle = {
    label = function()
      if showDismissed then return "Hide dismissed" end
      local n = 0
      for _ in pairs(dismissedStore()) do n = n + 1 end
      return "Dismissed (" .. n .. ")"
    end,
    onClick = function() showDismissed = not showDismissed end,
  } })
ns.RegisterTab({ id = "checklist", title = "To-Do", order = 20, icon = ICONS.note,
  render = renderTodos,
  toggle = {
    label = function()
      local n = countDoneTodos()
      return n > 0 and ("Clear done (" .. n .. ")") or "Clear done"
    end,
    onClick = function()
      local n = clearDoneTodos(charTodos()) + clearDoneTodos(acctTodos())
      if n > 0 then say("cleared " .. n .. " finished note" .. (n == 1 and "" or "s") .. ".") end
    end,
  } })
ns.RegisterTab({ id = "spells", title = "Spells", order = 30, icon = ICONS.book,
  render = function(frame, snap) renderSpells(frame, snap) end,
  toggle = {
    label = function() return ForeverLedgerDB.showKnownSpells and "Hide known" or "Show known" end,
    onClick = function() ForeverLedgerDB.showKnownSpells = not ForeverLedgerDB.showKnownSpells end,
  } })
ns.RegisterTab({ id = "character", title = "Character", order = 90, icon = ICONS.slot,
  render = function(frame, snap) renderCharacter(frame, snap) end })

------------------------------------------------------------------------------
-- Window chrome: portrait header, XP bar, tab list, footer
------------------------------------------------------------------------------
local function currentTab()
  local want = ForeverLedgerDB and ForeverLedgerDB.lastTab
  for _, t in ipairs(ns.tabs) do if t.id == want then return t end end
  return ns.tabs[1]
end

local function classRGB(classFile)
  local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
  if c and c.r then return c.r, c.g, c.b end
  return UI.THEME.gold[1], UI.THEME.gold[2], UI.THEME.gold[3]
end

local NAV_GROUPS = {
  { id = "core",  title = "CORE",         match = function(o) return o < 30 end },
  { id = "class", title = "CLASS & GEAR", match = function(o) return o >= 30 and o < 55 end },
  { id = "world", title = "WORLD",        match = function(o) return o >= 55 and o < 85 end },
  { id = "sys",   title = "SYSTEM",       match = function(o) return o >= 85 end },
}

local function navButton()
  local b = CreateFrame("Button", nil, win)
  b:SetSize(136, 20)
  b.sel = b:CreateTexture(nil, "BACKGROUND")
  b.sel:SetAllPoints()
  UI.SetGradient(b.sel, "HORIZONTAL", UI.THEME.gold[1], UI.THEME.gold[2], UI.THEME.gold[3], 0.24, UI.THEME.gold[1], UI.THEME.gold[2], UI.THEME.gold[3], 0.03)
  b.bar = b:CreateTexture(nil, "ARTWORK")
  b.bar:SetPoint("TOPLEFT", 0, -2)
  b.bar:SetPoint("BOTTOMLEFT", 0, 2)
  b.bar:SetWidth(3)
  b.bar:SetColorTexture(UI.THEME.gold[1], UI.THEME.gold[2], UI.THEME.gold[3], 1)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(1, 1, 1, 0.06)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(13, 13)
  b.icon:SetPoint("LEFT", 8, 0)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("LEFT", 26, 0)
  b.label:SetJustifyH("LEFT")
  b.badgeBg = CreateFrame("Frame", nil, b, UI.TEMPLATE)
  b.badgeBg:SetSize(18, 14)
  b.badgeBg:SetPoint("RIGHT", -5, 0)
  if b.badgeBg.SetBackdrop then
    b.badgeBg:SetBackdrop(UI.BACKDROP)
    b.badgeBg:SetBackdropColor(0.94, 0.32, 0.30, 0.24)
    b.badgeBg:SetBackdropBorderColor(0.94, 0.44, 0.40, 0.65)
  end
  b.badgeBg:Hide()
  b.badge = b.badgeBg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.badge:SetPoint("CENTER", 0, 0)
  b.badge:SetTextColor(1, 0.72, 0.68)
  b:SetScript("OnClick", function(self)
    if ForeverLedgerDB.lastTab ~= self.tabId then UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
    ForeverLedgerDB.lastTab = self.tabId
    ns.refreshLedger()
  end)
  return b
end

local function layoutNav(cur, badges)
  win.nav = win.nav or {}
  win.navHdrs = win.navHdrs or {}
  local y = -66
  local btnIdx, hdrIdx = 0, 0
  for gi, grp in ipairs(NAV_GROUPS) do
    local items = {}
    for _, t in ipairs(ns.tabs) do
      if grp.match(t.order or 99) then items[#items + 1] = t end
    end
    if #items > 0 then
      if hdrIdx > 0 then y = y - 6 end
      hdrIdx = hdrIdx + 1
      local hdr = win.navHdrs[hdrIdx]
      if not hdr then
        hdr = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdr:SetTextColor(0.52, 0.56, 0.63)
        win.navHdrs[hdrIdx] = hdr
      end
      hdr:ClearAllPoints()
      hdr:SetPoint("TOPLEFT", 12, y)
      hdr:SetText(grp.title)
      hdr:Show()
      y = y - 16
      for _, t in ipairs(items) do
        btnIdx = btnIdx + 1
        local b = win.nav[btnIdx]
        if not b then
          b = navButton()
          win.nav[btnIdx] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 6, y)
        b.tabId = t.id
        b.label:SetText(t.title)
        b.icon:SetTexture(t.icon or ICONS.note)
        local on = t.id == cur.id
        b.sel:SetShown(on)
        b.bar:SetShown(on)
        if on then b.label:SetTextColor(UI.THEME.gold[1], UI.THEME.gold[2], UI.THEME.gold[3]) else b.label:SetTextColor(0.84, 0.86, 0.90) end
        local badge = badges[t.id]
        if badge and badge ~= "" then
          b.badge:SetText(badge)
          b.badgeBg:SetWidth(math.max(16, (b.badge:GetStringWidth() or 10) + 8))
          b.badgeBg:Show()
        else
          b.badge:SetText("")
          b.badgeBg:Hide()
        end
        b:Show()
        y = y - 21
      end
    end
  end
  for i = btnIdx + 1, #win.nav do win.nav[i]:Hide() end
  for i = hdrIdx + 1, #win.navHdrs do win.navHdrs[i]:Hide() end
end

local function applyWindowScale(sc)
  ForeverLedgerDB = ForeverLedgerDB or {}
  sc = math.max(0.70, math.min(1.15, math.floor((sc or 0.90) * 20 + 0.5) / 20))
  ForeverLedgerDB.uiScale = sc
  if win then
    win:SetScale(sc)
    if win.scaleLabel then win.scaleLabel:SetText(math.floor(sc * 100 + 0.5) .. "%") end
  end
end
ns.setLedgerScale = applyWindowScale

function ns.refreshLedger()
  if not win or not win:IsShown() then return end
  local snap, done = snapAndDone()
  if not snap then return end

  -- Header
  local cr, cg, cb = classRGB(snap.classFile)
  if win.portrait then safe(SetPortraitTexture, win.portrait, "player") end
  if win.portraitFrame and win.portraitFrame.SetBackdropBorderColor then
    win.portraitFrame:SetBackdropBorderColor(cr, cg, cb, 0.75)
  end
  if win.heroGlow then
    UI.SetGradient(win.heroGlow, "HORIZONTAL", cr, cg, cb, 0.14, cr, cg, cb, 0.0)
  end
  win.name:SetText(snap.name or "")
  win.name:SetTextColor(cr, cg, cb)
  local spec = ns.talentIdeas(snap, 0)
  win.sub:SetText(string.format("Lv %d %s %s%s", snap.level or 0, snap.race or "", snap.class or "", spec and ("  -  " .. spec) or ""))
  local coins = (GetCoinTextureString and safe(GetCoinTextureString, snap.money or 0)) or ns.money(snap.money or 0)
  win.gold:SetText(coins)
  local maxXP = snap.xpMax or 0
  local pct = maxXP > 0 and (snap.xp / maxXP) or 1
  local readyXP = 0
  if (snap.level or 0) < 60 and GetQuestLogRewardXP then
    for _, q in ipairs(snap.quests or {}) do
      if q.ready and q.id then
        local qxp = safe(GetQuestLogRewardXP, q.id)
        if type(qxp) == "number" and qxp > 0 then readyXP = readyXP + math.floor(qxp) end
      end
    end
  end
  local willDing = (snap.level or 0) < 60 and maxXP > 0 and readyXP > 0 and ((snap.xp or 0) + readyXP) >= maxXP
  win.xp:SetValue(pct)
  if win.questXP then
    win.questXP:SetValue((maxXP > 0 and readyXP > 0) and math.min(1, ((snap.xp or 0) + readyXP) / maxXP) or 0)
    if willDing then win.questXP:SetStatusBarColor(0.30, 0.77, 0.42, 0.78)
    else win.questXP:SetStatusBarColor(0.88, 0.66, 0.25, 0.72) end
  end
  win.rest:SetValue(maxXP > 0 and math.min(1, ((snap.xp or 0) + (snap.rested or 0)) / maxXP) or 0)
  if (snap.level or 0) >= 60 then
    win.xpText:SetText("Max level")
  else
    local readyBit = readyXP > 0 and ("  -  +" .. readyXP .. " ready" .. (willDing and " (DING!)" or "")) or ""
    win.xpText:SetText(string.format("%d%%  -  %s XP to %d%s%s", math.floor(pct * 100), maxXP - (snap.xp or 0), (snap.level or 0) + 1,
      readyBit,
      (snap.rested or 0) > 0 and ("  -  " .. snap.rested .. " rested") or ""))
  end

  -- Tab list with a "do now" count on Next moves
  local cur = currentTab()
  local list, d = currentAdvice(snap, done)
  local urgent = 0
  for _, mv in ipairs(list) do if mv.p == 1 and not d[adviceKey(mv)] then urgent = urgent + 1 end end
  layoutNav(cur, { moves = urgent > 0 and tostring(urgent) or nil })

  for _, t in ipairs(ns.tabs) do if t.frame then t.frame:Hide() end end
  if not cur.frame then
    cur.frame = CreateFrame("Frame", nil, win.scroll)
    cur.frame:SetSize(ns.CONTENT_WIDTH, 10)
  else
    cur.frame:SetWidth(ns.CONTENT_WIDTH)
  end
  cur.frame:Show()
  win.scroll:SetScrollChild(cur.frame)
  if win.tabTitle then win.tabTitle:SetText(cur.title) end

  if cur.toggle then
    win.tabToggle.onClick = cur.toggle.onClick
    win.tabToggle:SetText(cur.toggle.label())
    win.tabToggle:Show()
  else
    win.tabToggle:Hide()
  end

  -- Same tab redrawn (a click in Settings, an event): keep the scroll position. New tab: start at the top.
  local sameTab = win.lastTabId == cur.id
  local prev = sameTab and (win.scroll:GetVerticalScroll() or 0) or 0
  win.lastTabId = cur.id
  local ok, err = pcall(cur.render, cur.frame, snap, done)
  if not ok then ns.SetTabText(cur.frame, ns.C.RED .. "This tab hit an error:|r\n" .. tostring(err)) end
  local room = math.max(0, (cur.frame:GetHeight() or 0) - (win.scroll:GetHeight() or 0))
  win.scroll:SetVerticalScroll(math.min(prev, room))
end

local function buildWindow()
  local T = UI.THEME
  win = CreateFrame("Frame", "ForeverLedgerWindow", UIParent, UI.TEMPLATE)
  win:SetSize(920, 620)
  win:SetPoint("CENTER", 0, 20)
  win:SetFrameStrata("HIGH")
  win:SetMovable(true); win:EnableMouse(true); win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  UI.StyleWindow(win, { headerHeight = 58 })

  -- Compact combined header strip (portrait + name/spec + gold + scale + close)
  win.heroGlow = win:CreateTexture(nil, "BACKGROUND", nil, 2)
  win.heroGlow:SetPoint("TOPLEFT", 1, -1)
  win.heroGlow:SetPoint("TOPRIGHT", -1, -1)
  win.heroGlow:SetHeight(42)

  win.portraitFrame = CreateFrame("Frame", nil, win, UI.TEMPLATE)
  win.portraitFrame:SetSize(30, 30)
  win.portraitFrame:SetPoint("TOPLEFT", 10, -6)
  if win.portraitFrame.SetBackdrop then
    win.portraitFrame:SetBackdrop(UI.BACKDROP)
    win.portraitFrame:SetBackdropColor(0.04, 0.04, 0.06, 1)
    win.portraitFrame:SetBackdropBorderColor(T.gold[1], T.gold[2], T.gold[3], 0.75)
  end
  win.portrait = win.portraitFrame:CreateTexture(nil, "ARTWORK")
  win.portrait:SetPoint("TOPLEFT", 1, -1)
  win.portrait:SetPoint("BOTTOMRIGHT", -1, 1)

  win.name = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.name:SetPoint("TOPLEFT", 48, -7)
  win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.sub:SetPoint("TOPLEFT", 48, -22)
  win.sub:SetTextColor(0.74, 0.77, 0.82)

  local close = UI.MakeCloseButton(win)
  close:SetPoint("TOPRIGHT", -6, -10)

  -- Built-in UI scale controls (- 90% +)
  local scPlus = UI.MakeButton(win, 20, 20, "+", { tipAnchor = "ANCHOR_BOTTOM" })
  scPlus:SetPoint("RIGHT", close, "LEFT", -8, 0)
  scPlus.tip = "Increase Ledger window scale (+5%)"
  scPlus:SetScript("OnClick", function()
    applyWindowScale(((ForeverLedgerDB and ForeverLedgerDB.uiScale) or 0.90) + 0.05)
  end)

  win.scaleLabel = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.scaleLabel:SetWidth(34)
  win.scaleLabel:SetJustifyH("CENTER")
  win.scaleLabel:SetPoint("RIGHT", scPlus, "LEFT", -2, 0)
  win.scaleLabel:SetTextColor(0.68, 0.72, 0.78)

  local scMinus = UI.MakeButton(win, 20, 20, "-", { tipAnchor = "ANCHOR_BOTTOM" })
  scMinus:SetPoint("RIGHT", win.scaleLabel, "LEFT", -2, 0)
  scMinus.tip = "Decrease Ledger window scale (-5%)"
  scMinus:SetScript("OnClick", function()
    applyWindowScale(((ForeverLedgerDB and ForeverLedgerDB.uiScale) or 0.90) - 0.05)
  end)

  win.gold = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.gold:SetPoint("RIGHT", scMinus, "LEFT", -14, 0)

  -- Slim 12px full-width XP bar with rested & ready-quest overlays
  local xpTrack = CreateFrame("Frame", nil, win, UI.TEMPLATE)
  xpTrack:SetPoint("TOPLEFT", 10, -43); xpTrack:SetPoint("TOPRIGHT", -10, -43); xpTrack:SetHeight(12)
  if xpTrack.SetBackdrop then
    xpTrack:SetBackdrop(UI.BACKDROP)
    xpTrack:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], 0.96)
    xpTrack:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], 0.90)
  end
  win.rest = CreateFrame("StatusBar", nil, xpTrack)
  win.rest:SetPoint("TOPLEFT", 1, -1); win.rest:SetPoint("BOTTOMRIGHT", -1, 1)
  win.rest:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  win.rest:SetStatusBarColor(0.24, 0.45, 0.92, 0.48)
  win.rest:SetMinMaxValues(0, 1)
  win.questXP = CreateFrame("StatusBar", nil, win.rest)
  win.questXP:SetAllPoints()
  win.questXP:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  win.questXP:SetStatusBarColor(0.88, 0.66, 0.25, 0.72)
  win.questXP:SetMinMaxValues(0, 1)
  win.xp = CreateFrame("StatusBar", nil, win.questXP)
  win.xp:SetAllPoints()
  win.xp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  win.xp:SetStatusBarColor(0.56, 0.24, 0.78, 0.92)
  win.xp:SetMinMaxValues(0, 1)
  local xpSheen = win.xp:CreateTexture(nil, "ARTWORK")
  xpSheen:SetPoint("TOPLEFT", 0, 0); xpSheen:SetPoint("TOPRIGHT", 0, 0); xpSheen:SetHeight(4)
  UI.SetGradient(xpSheen, "VERTICAL", 1, 1, 1, 0.0, 1, 1, 1, 0.16)
  local barW = 898
  for i = 1, 19 do
    local tick = win.xp:CreateTexture(nil, "OVERLAY")
    tick:SetSize(1, i % 5 == 0 and 10 or 6)
    tick:SetPoint("BOTTOMLEFT", math.floor(barW * i / 20), 0)
    tick:SetColorTexture(0, 0, 0, i % 5 == 0 and 0.40 or 0.20)
  end
  win.xpText = win.xp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.xpText:SetPoint("CENTER", 0, 0)

  local bodyRule = win:CreateTexture(nil, "ARTWORK")
  bodyRule:SetPoint("TOPLEFT", 1, -58)
  bodyRule:SetPoint("TOPRIGHT", -1, -58)
  bodyRule:SetHeight(1)
  bodyRule:SetColorTexture(T.border[1], T.border[2], T.border[3], 0.70)

  -- Recessed grouped sidebar + vertical divider
  win.navBg = win:CreateTexture(nil, "BACKGROUND", nil, 1)
  win.navBg:SetPoint("TOPLEFT", 1, -59)
  win.navBg:SetPoint("BOTTOMLEFT", 1, 32)
  win.navBg:SetWidth(148)
  win.navBg:SetColorTexture(T.sidebar[1], T.sidebar[2], T.sidebar[3], T.sidebar[4])
  local navDiv = win:CreateTexture(nil, "ARTWORK")
  navDiv:SetPoint("TOPLEFT", 149, -59)
  navDiv:SetPoint("BOTTOMLEFT", 149, 32)
  navDiv:SetWidth(1)
  navDiv:SetColorTexture(T.border[1], T.border[2], T.border[3], 0.70)

  -- Spacious content scroll area (720px content width x 516px height)
  win.scroll = CreateFrame("ScrollFrame", "ForeverLedgerWindowScroll", win, "UIPanelScrollFrameTemplate")
  win.scroll:SetPoint("TOPLEFT", 162, -66)
  win.scroll:SetPoint("BOTTOMRIGHT", -32, 38)

  -- Slim 32px footer bar
  local footDiv = win:CreateTexture(nil, "ARTWORK")
  footDiv:SetPoint("BOTTOMLEFT", 1, 32)
  footDiv:SetPoint("BOTTOMRIGHT", -1, 32)
  footDiv:SetHeight(1)
  footDiv:SetColorTexture(T.border[1], T.border[2], T.border[3], 0.70)
  local footBg = win:CreateTexture(nil, "BACKGROUND", nil, 1)
  footBg:SetPoint("BOTTOMLEFT", 1, 1)
  footBg:SetPoint("BOTTOMRIGHT", -1, 1)
  footBg:SetHeight(31)
  footBg:SetColorTexture(T.sidebar[1], T.sidebar[2], T.sidebar[3], 0.90)

  local footBrand = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  footBrand:SetPoint("BOTTOMLEFT", 12, 10)
  footBrand:SetTextColor(0.46, 0.50, 0.56)
  footBrand:SetText("Forever Ledger v" .. (ns.VERSION or ""))

  if ns.WEBSITE then
    local copy = UI.MakeButton(win, 136, 22, "Copy for website")
    copy:SetPoint("LEFT", footBrand, "RIGHT", 12, 0)
    copy:SetScript("OnClick", function() ns.showExport() end)
  end
  local refresh = UI.MakeButton(win, 82, 22, "Refresh")
  refresh:SetPoint("BOTTOMRIGHT", -10, 5)
  refresh:SetScript("OnClick", function() UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON"); ns.refreshLedger() end)
  win.tabToggle = UI.MakeButton(win, 124, 22, "")
  win.tabToggle:SetPoint("BOTTOMRIGHT", refresh, "BOTTOMLEFT", -6, 0)
  win.tabToggle:SetScript("OnClick", function(self)
    UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    if self.onClick then self.onClick() end
    ns.refreshLedger()
  end)

  applyWindowScale((ForeverLedgerDB and ForeverLedgerDB.uiScale) or 0.90)

  win:Hide()
  win:SetScript("OnShow", function() UI.PlaySound("IG_QUEST_LOG_OPEN"); ns.refreshLedger() end)
  win:HookScript("OnHide", function() win.lastTabId = nil; UI.PlaySound("IG_QUEST_LOG_CLOSE") end) -- reopening starts at the top
  tinsert(UISpecialFrames, "ForeverLedgerWindow")
end

function ns.toggleLedger()
  if not win then buildWindow() end
  if win:IsShown() then win:Hide() else win:Show() end
end

-- Open the window on a given tab (e.g. "settings")
function ns.openLedgerTab(id)
  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.lastTab = id
  if not win then buildWindow() end
  if win:IsShown() then ns.refreshLedger() else win:Show() end
end

-- Lets modules redraw when their data changes (no-op while the window is closed)
function ns.RefreshIfShowing(tabId)
  if win and win:IsShown() and (not tabId or currentTab().id == tabId) then ns.refreshLedger() end
end

------------------------------------------------------------------------------
-- Minimap button + addon compartment
------------------------------------------------------------------------------
local mmb
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function settings()
  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.minimap = ForeverLedgerDB.minimap or { angle = 200, hide = false }
  return ForeverLedgerDB.minimap
end

local function placeButton()
  if not mmb or not Minimap then return end
  local a = math.rad(settings().angle or 200)
  local r = (Minimap:GetWidth() / 2) + 6
  mmb:ClearAllPoints()
  mmb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local DBI -- LibDBIcon handle when the standard libraries are available

-- Right-click: the website copy box (personal edition) or Settings (public edition)
local function rightClick() if ns.WEBSITE then ns.showExport() else ns.openLedgerTab("settings") end end
local RIGHT_TIP = ns.WEBSITE and "Right-click: copy text for the website" or "Right-click: settings"

local function tooltipLines(tt)
  tt:AddLine("Forever Ledger")
  tt:AddLine("Left-click: open your ledger", 1, 1, 1)
  tt:AddLine(RIGHT_TIP, 1, 1, 1)
end

-- Preferred path: a LibDataBroker launcher shown through LibDBIcon, so minimap
-- button collectors (Leatrix Plus, button bags) can manage it like any other.
local function registerWithLibDBIcon()
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  local icon = LibStub and LibStub("LibDBIcon-1.0", true)
  if not (LDB and icon) then return false end
  local s = settings()
  if s.minimapPos == nil then s.minimapPos = s.angle or 200 end
  local obj = LDB:NewDataObject("ForeverLedger", {
    type = "launcher",
    text = "Forever Ledger",
    icon = "Interface\\Icons\\INV_Misc_Book_09",
    OnClick = function(_, button)
      if button == "RightButton" then rightClick() else ns.toggleLedger() end
    end,
    OnTooltipShow = tooltipLines,
  })
  if not obj then return false end
  icon:Register("ForeverLedger", obj, s)
  DBI = icon
  return true
end

local function buildMinimapButton()
  if mmb or DBI or not Minimap then return end
  if registerWithLibDBIcon() then return end
  mmb = CreateFrame("Button", "ForeverLedgerMinimapButton", Minimap)
  mmb:SetSize(31, 31)
  mmb:SetFrameStrata("MEDIUM")
  mmb:SetFrameLevel(8)
  mmb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mmb:RegisterForDrag("LeftButton")
  mmb:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local bg = mmb:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20); bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background"); bg:SetPoint("TOPLEFT", 7, -5)
  local icon = mmb:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17); icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09"); icon:SetPoint("TOPLEFT", 7, -6)
  local border = mmb:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); border:SetPoint("TOPLEFT")

  mmb:SetScript("OnClick", function(_, button)
    if button == "RightButton" then rightClick() else ns.toggleLedger() end
  end)
  mmb:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      settings().angle = math.deg(atan2(cy / s - my, cx / s - mx))
      placeButton()
    end)
  end)
  mmb:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  mmb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Forever Ledger")
    GameTooltip:AddLine("Left-click: open your ledger", 1, 1, 1)
    GameTooltip:AddLine(RIGHT_TIP, 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  mmb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  placeButton()
  if settings().hide then mmb:Hide() end
end

function ns.toggleMinimap()
  local s = settings()
  s.hide = not s.hide
  if DBI then if s.hide then DBI:Hide("ForeverLedger") else DBI:Show("ForeverLedger") end end
  if mmb then if s.hide then mmb:Hide() else mmb:Show() end end
  say(s.hide and "minimap button hidden. Type /ledger minimap to bring it back." or "minimap button shown.")
end

-- Addon compartment (the addons dropdown by the minimap)
function ForeverLedger_OnCompartmentClick()
  ns.toggleLedger()
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("QUEST_LOG_UPDATE")
boot:RegisterEvent("BAG_UPDATE_DELAYED")
boot:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    buildMinimapButton()
  elseif event == "BAG_UPDATE_DELAYED" then
    ns.RefreshIfShowing("checklist")
  elseif win and win:IsShown() and not boot.pending and C_Timer then
    boot.pending = true
    C_Timer.After(1, function() boot.pending = false; ns.refreshLedger() end)
  end
end)
