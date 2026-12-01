-- Forever Ledger module: Dungeons
-- Dungeons for your level and faction, which of your log quests belong to each, notable loot for
-- your class, a copyable LFG line, lockouts, and the best dungeon to run next.
--
-- Data, best first: (1) read live from ForeverDungeonJournal when it is loaded (it publishes its
-- namespace as the global ForeverDungeonJournal_NS; DB = its Data/Dungeons.lua); (2) personal
-- edition only, MIRROR below; (3) our own list in ForeverData.lua (levels, zones, quest IDs, no loot).
-- MIRROR: quests (id, faction, level, name) and boss loot (id, name, slot, quality, boss)
-- generated from ForeverDungeonJournal 2.0.4 by Exehn, Data/Dungeons.lua (trash drops and
-- recipes left out). Level ranges for the original dungeons follow the core checklist
-- now come from ForeverData.lua for every dungeon.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Dungeons.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

-- Forever level ranges and checklist ids for every dungeon (ForeverData.lua, from ForeverDungeonJournal
-- and the QuestieDB Forever database)
local CLASSIC = {}
for _, fd in ipairs((ns.FOREVER and ns.FOREVER.dungeons) or {}) do CLASSIC[fd.name] = { fd.min, fd.max, fd.id } end
-- Prefix matches for split dungeons (journal ranges per wing are kept)
local CHECK_PREFIX = { { "Scarlet Monastery", "d-sm" }, { "Dire Maul", "d-dmaul" }, { "Stratholme", "d-strat" } }
-- Dungeons inside or next to one faction's capital: hidden for the other side unless you hold a quest
local HOME = { ["Ragefire Chasm"] = "Horde", ["The Stockade"] = "Alliance", ["The Deadmines"] = "Alliance",
  ["Hall of Thanes"] = "Alliance" }
local SHORT = {
  ["Ragefire Chasm"] = "RFC", ["Wailing Caverns"] = "WC", ["The Deadmines"] = "DM", ["Shadowfang Keep"] = "SFK",
  ["Blackfathom Deeps"] = "BFD", ["The Stockade"] = "Stocks", ["Gnomeregan"] = "Gnomer", ["Razorfen Kraul"] = "RFK",
  ["Scarlet Monastery: Graveyard"] = "SM GY", ["Scarlet Monastery: Library"] = "SM Lib",
  ["Scarlet Monastery: Armory"] = "SM Arm", ["Scarlet Monastery: Cathedral"] = "SM Cath",
  ["Razorfen Downs"] = "RFD", ["Uldaman"] = "Ulda", ["Zul'Farrak"] = "ZF", ["Maraudon"] = "Mara",
  ["Sunken Temple"] = "ST", ["Blackrock Depths"] = "BRD", ["Lower Blackrock Spire"] = "LBRS",
  ["Upper Blackrock Spire"] = "UBRS", ["Dire Maul: East"] = "DM East", ["Dire Maul: North"] = "DM North",
  ["Dire Maul: West"] = "DM West", ["Scholomance"] = "Scholo", ["Stratholme: Living"] = "Strat Live",
  ["Stratholme: Undead"] = "Strat UD", ["Hall of Thanes"] = "Thanes", ["Ruins of Lordaeron"] = "Ruins",
  ["City of Dalaran"] = "Dalaran", ["Excavation Site: Wetlands"] = "Excavation", ["The Drowned City"] = "Drowned City",
}

-- What a class can wear/wield (for "loot for you")
local ARMOR = { MAGE = "Cloth", PRIEST = "Cloth", WARLOCK = "Cloth", ROGUE = "Leather", DRUID = "Leather",
  HUNTER = "Leather", SHAMAN = "Leather", WARRIOR = "Mail", PALADIN = "Mail" }
local ARMOR40 = { HUNTER = "Mail", SHAMAN = "Mail", WARRIOR = "Plate", PALADIN = "Plate" }
local WEAPONS = {
  WARLOCK = { Staff = 1, Dagger = 1, Sword = 1, Wand = 1, Held = 1 },
  MAGE = { Staff = 1, Dagger = 1, Sword = 1, Wand = 1, Held = 1 },
  PRIEST = { Staff = 1, Dagger = 1, Mace = 1, Wand = 1, Held = 1 },
  ROGUE = { Dagger = 1, Sword = 1, Mace = 1, ["Fist Weapon"] = 1, Bow = 1, Crossbow = 1, Gun = 1, Thrown = 1 },
  DRUID = { Staff = 1, Dagger = 1, Mace = 1, ["Fist Weapon"] = 1, Polearm = 1, Held = 1 },
  HUNTER = { Axe = 1, Sword = 1, Polearm = 1, Staff = 1, Dagger = 1, ["Fist Weapon"] = 1, Bow = 1, Crossbow = 1, Gun = 1 },
  SHAMAN = { Axe = 1, Mace = 1, Staff = 1, Dagger = 1, ["Fist Weapon"] = 1, Shield = 1, Held = 1 },
  PALADIN = { Axe = 1, Sword = 1, Mace = 1, Polearm = 1, Shield = 1 },
  WARRIOR = { Axe = 1, Sword = 1, Mace = 1, Polearm = 1, Staff = 1, Dagger = 1, ["Fist Weapon"] = 1, Shield = 1,
    Bow = 1, Crossbow = 1, Gun = 1, Thrown = 1 },
}
local ANYONE = { Back = 1, Neck = 1, Finger = 1, Trinket = 1 }
local TANKS = { WARRIOR = true, PALADIN = true, DRUID = true }
local HEALERS = { PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }


------------------------------------------------------------------------------
-- Dungeon list: live journal data if loaded, else MIRROR. Built once.
------------------------------------------------------------------------------
local LIST, SRC, BY_ID, BY_TITLE, BY_NAME

local function rangeOf(name, levelStr)
  local c = CLASSIC[name]
  if c then return c[1], c[2] end
  local lo, hi = tostring(levelStr or ""):match("(%d+)%s*%-%s*(%d+)")
  return tonumber(lo) or 1, tonumber(hi) or 60
end

local function checkId(name)
  if CLASSIC[name] then return CLASSIC[name][3] end
  for _, p in ipairs(CHECK_PREFIX) do if name:sub(1, #p[1]) == p[1] then return p[2] end end
  return "d-new"
end

local function addDungeon(name, levelStr, loc, quests, loot)
  local lo, hi = rangeOf(name, levelStr)
  local d = { name = name, short = SHORT[name] or name, lo = lo, hi = hi, loc = loc or "", quests = quests,
    loot = loot, check = checkId(name), home = HOME[name] }
  LIST[#LIST + 1] = d
  BY_NAME[name:lower()] = d
  for _, q in ipairs(quests) do
    if q.id then BY_ID[q.id] = BY_ID[q.id] or {}; table.insert(BY_ID[q.id], d) end
    local k = (q.name or ""):lower()
    if k ~= "" then
      BY_TITLE[k] = BY_TITLE[k] or {}
      table.insert(BY_TITLE[k], { d = d, fac = q.fac })
    end
  end
end

local function build()
  if LIST then return end
  LIST, BY_ID, BY_TITLE, BY_NAME = {}, {}, {}, {}
  local FDJ = rawget(_G, "ForeverDungeonJournal_NS")
  local DB = type(FDJ) == "table" and type(FDJ.DB) == "table" and FDJ.DB or nil
  if DB and next(DB) then
    SRC = "journal"
    for name, d in pairs(DB) do
      if type(name) == "string" and type(d) == "table" then
        local quests, loot = {}, {}
        for _, q in ipairs(type(d.quests) == "table" and d.quests or {}) do
          if type(q) == "table" and q.name then
            quests[#quests + 1] = { id = tonumber(q.id), fac = tostring(q.faction or "Both"):sub(1, 1), lv = tonumber(q.level) or 0, name = q.name }
          end
        end
        for _, b in ipairs(type(d.bosses) == "table" and d.bosses or {}) do
          if type(b) == "table" and not b.trash then
            for _, it in ipairs(type(b.loot) == "table" and b.loot or {}) do
              if type(it) == "table" and it[2] then
                loot[#loot + 1] = { id = it[1], name = it[2], slot = tostring(it[3] or ""), q = tonumber(it[4]) or 3, boss = b.name }
              end
            end
          end
        end
        addDungeon(name, d.level, d.location, quests, loot)
      end
    end
  elseif ns.DungeonMirror then
    SRC = "mirror"
    for _, m in ipairs(ns.DungeonMirror) do
      local quests, loot = {}, {}
      for _, q in ipairs(m.q) do quests[#quests + 1] = { id = q[1], fac = q[2], lv = q[3], name = q[4] } end
      for _, it in ipairs(m.l) do loot[#loot + 1] = { id = it[1], name = it[2], slot = it[3], q = it[4], boss = it[5] } end
      addDungeon(m[1], m[2], m[3], quests, loot)
    end
  else
    -- Our own list (ForeverData.lua): levels, zones and quest IDs, no loot. Quests in both lists are
    -- for both factions; titles come from the game when it knows them (log matching uses IDs).
    SRC = "builtin"
    for _, fd in ipairs((ns.FOREVER and ns.FOREVER.dungeons) or {}) do
      local quests, seen = {}, {}
      local hq, aq = (fd.quests or {}).Horde or {}, (fd.quests or {}).Alliance or {}
      local inH, inA = {}, {}
      for _, id in ipairs(hq) do inH[id] = true end
      for _, id in ipairs(aq) do inA[id] = true end
      for _, list in ipairs({ hq, aq }) do
        for _, id in ipairs(list) do
          if not seen[id] then
            seen[id] = true
            local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and safe(C_QuestLog.GetTitleForQuestID, id) or ""
            quests[#quests + 1] = { id = id, fac = (inH[id] and inA[id]) and "B" or (inH[id] and "H" or "A"), lv = fd.min or 0, name = title or "" }
          end
        end
      end
      addDungeon(fd.name, (fd.min or 0) .. "-" .. (fd.max or 0), fd.zone, quests, {})
    end
  end
  table.sort(LIST, function(a, b) if a.lo ~= b.lo then return a.lo < b.lo end return a.name < b.name end)
end

local function facOk(fac, faction) return fac == "B" or fac == (faction or "?"):sub(1, 1) end

-- Dungeons a log quest belongs to (by ID, else by title for your faction)
local function dungeonsFor(id, title, faction)
  build()
  if id and BY_ID[id] then return BY_ID[id] end
  local hits = title and BY_TITLE[title:lower()]
  if not hits then return nil end
  local out = {}
  for _, h in ipairs(hits) do if not faction or facOk(h.fac, faction) then out[#out + 1] = h.d end end
  return #out > 0 and out or nil
end

-- Shared with the Quests tab (tags) - nil when the quest is not a dungeon quest
function ns.DungeonForQuest(id, title)
  local ds = dungeonsFor(id, title, ns.last and ns.last.faction or (UnitFactionGroup and safe(UnitFactionGroup, "player")))
  if not ds then return nil end
  local s = {}
  for i = 1, math.min(2, #ds) do s[i] = ds[i].short end
  return table.concat(s, "/") .. (#ds > 2 and "/..." or "")
end
function ns.IsDungeonName(name)
  build()
  return name and BY_NAME[name:lower()] ~= nil or false
end

------------------------------------------------------------------------------
-- Plan: per-snapshot analysis (shared by render, advice and snapshot hook)
------------------------------------------------------------------------------
local cache = setmetatable({}, { __mode = "k" })

local function lockouts()
  local out = {}
  local n = safe(GetNumSavedInstances)
  for i = 1, (type(n) == "number" and n or 0) do
    local name, _, reset, _, locked, _, _, isRaid, _, diffName, numEnc, encProg = safe(GetSavedInstanceInfo, i)
    if name and locked ~= false and (reset or 0) > 0 then
      out[#out + 1] = { n = name, reset = reset, raid = isRaid and true or false, diff = diffName, enc = numEnc, prog = encProg }
    end
  end
  return out
end

local function lockFor(d, locks)
  local dn = d.name:lower()
  for _, l in ipairs(locks) do
    local ln = l.n:lower()
    if ln == dn or dn:sub(1, #ln) == ln or ln:sub(1, #dn) == dn then return l end
  end
end

local function itemName(s)
  if type(s) ~= "string" then return nil end
  return s:match("%[(.-)%]") or s
end

local function usable(slot, classFile, L)
  local a, b = slot:match("^([^,]+),%s*(.+)$")
  a = a or slot
  if ANYONE[a] then return 3 end
  if a:find("Held In Off") then return (WEAPONS[classFile] or {}).Held and 2 or nil end
  if not b then return nil end
  local armor = (L >= 40 and ARMOR40[classFile]) or ARMOR[classFile]
  if b == armor then return 1 end
  if (WEAPONS[classFile] or {})[b] then
    if classFile ~= "WARRIOR" and classFile ~= "PALADIN" and classFile ~= "HUNTER" and a == "Two-Hand" and b ~= "Staff" and b ~= "Polearm" then
      return nil -- casters and rogues: no two-handed swords/maces/axes
    end
    return 2
  end
end

local function lootFor(d, snap, n)
  local worn = {}
  for _, e in ipairs(snap.equip or {}) do local nm = itemName(e.item); if nm then worn[nm] = true end end
  local picks = {}
  for _, it in ipairs(d.loot) do
    local rank = not worn[it.name] and usable(it.slot, snap.classFile, snap.level or 1)
    if rank then picks[#picks + 1] = { it = it, rank = rank } end
  end
  table.sort(picks, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.it.q ~= b.it.q then return a.it.q > b.it.q end
    return a.it.name < b.it.name
  end)
  local out = {}
  for i = 1, math.min(n, #picks) do out[i] = picks[i].it end
  return out, #picks
end

function ns.dungeonPlan(snap)
  if cache[snap] then return cache[snap] end
  build()
  local L, faction = snap.level or 1, snap.faction
  local completed = {}
  for _, id in ipairs(snap.completed or {}) do completed[id] = true end
  local locks = lockouts()

  -- Held quests per dungeon
  local held = {}
  for _, q in ipairs(snap.quests or {}) do
    for _, d in ipairs(dungeonsFor(q.id, q.n, faction) or {}) do
      held[d] = held[d] or {}
      table.insert(held[d], q)
    end
  end

  local p = { src = SRC, list = {}, fits = {}, soon = {}, elsewhere = {}, locks = locks }
  for _, d in ipairs(LIST) do
    local h = held[d] or {}
    local mine, doneN = 0, 0
    for _, q in ipairs(d.quests) do
      if facOk(q.fac, faction) then
        mine = mine + 1
        if q.id and completed[q.id] then doneN = doneN + 1 end
      end
    end
    local ready = 0
    for _, q in ipairs(h) do if q.ready then ready = ready + 1 end end
    local e = { d = d, held = h, ready = ready, mine = mine, doneQ = doneN, lock = lockFor(d, locks),
      ticked = d.check ~= "d-new" and (ns.charStore and ns.charStore().done or {})[d.check] or false }
    local otherHome = d.home and faction and d.home ~= faction
    e.fits = L >= d.lo - 1 and L <= d.hi
    e.soon = not e.fits and d.lo - 1 > L and d.lo - 1 <= L + 4
    if not otherHome or #h > 0 then
      if e.fits then
        e.score = 10 + #h * 3 - ready + math.min(5, mine - doneN) + ((L - d.lo) >= 0 and 1 or 0)
          - (e.lock and 30 or 0) - (e.ticked and 2 or 0)
        p.fits[#p.fits + 1] = e
      elseif e.soon then p.soon[#p.soon + 1] = e
      elseif #h > 0 then p.elsewhere[#p.elsewhere + 1] = e end
    end
    p.list[#p.list + 1] = e
  end
  table.sort(p.fits, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.d.lo < b.d.lo end)
  p.best = p.fits[1]
  cache[snap] = p
  return p
end

-- Cross-module helper for Gear.lua: short names of level-appropriate dungeons that drop usable loot for a slot.
local SLOT_MATCH = {
  ["Head"] = { "Head" }, ["Neck"] = { "Neck" }, ["Shoulder"] = { "Shoulder" }, ["Back"] = { "Back" },
  ["Chest"] = { "Chest" }, ["Wrist"] = { "Wrist" }, ["Hands"] = { "Hands" }, ["Waist"] = { "Waist" },
  ["Legs"] = { "Legs" }, ["Feet"] = { "Feet" }, ["Finger 1"] = { "Finger" }, ["Finger 2"] = { "Finger" },
  ["Trinket 1"] = { "Trinket" }, ["Trinket 2"] = { "Trinket" },
  ["Main Hand"] = { "Main Hand", "One-Hand", "Two-Hand" },
  ["Off Hand"] = { "Off Hand", "Held In Off" },
  ["Ranged"] = { "Ranged", "Thrown" },
}

function ns.DungeonDropsForSlot(snap, slotLabel)
  local pats = SLOT_MATCH[slotLabel]
  if not (pats and snap) then return nil end
  local p = ns.dungeonPlan(snap)
  local cf, L = snap.classFile, snap.level or 1
  local found, seen = {}, {}
  local function scan(bucket)
    for _, e in ipairs(bucket or {}) do
      if #found >= 3 then return end
      if not seen[e.d.short] then
        for _, it in ipairs(e.d.loot or {}) do
          if usable(it.slot, cf, L) then
            for _, pat in ipairs(pats) do
              if it.slot:find(pat, 1, true) then
                seen[e.d.short] = true
                found[#found + 1] = e.d.short
                break
              end
            end
            if seen[e.d.short] then break end
          end
        end
      end
    end
  end
  scan(p.fits)
  if #found == 0 then scan(p.soon) end
  return #found > 0 and table.concat(found, ", ") or nil
end

------------------------------------------------------------------------------
-- LFG line
------------------------------------------------------------------------------
local lfgName = nil
local lfgAll = false
local lfgMode = "LFM"  -- "LFM" | "LFG"
local lfgRole = nil    -- nil (auto) | "TANK" | "HEALER" | "DPS"
local lfgQuests = true

local function defaultRole(cf)
  if TANKS[cf] and not HEALERS[cf] then return "TANK" end
  if HEALERS[cf] and not TANKS[cf] then return "HEALER" end
  return "DPS"
end

local function lfgLine(e, snap)
  if not e then return "" end
  local role = lfgRole or defaultRole(snap.classFile)
  local s
  if lfgMode == "LFG" then
    local rn = role == "TANK" and "tank" or (role == "HEALER" and "healer" or "dps")
    local lv = snap.level and (tostring(snap.level) .. " ") or ""
    local cls = (snap.class and snap.class ~= "") and (snap.class .. " ") or ""
    s = "LFG " .. e.d.name .. ", " .. lv .. cls .. rn
  else
    local need
    if role == "TANK" then need = "tank here, need heals + 3 dps"
    elseif role == "HEALER" then need = "healer here, need tank + 3 dps"
    else need = "need tank + heals" end
    s = "LFM " .. e.d.name .. ", " .. need
  end
  if lfgQuests and #e.held > 0 then
    local nm = {}
    for i = 1, math.min(3, #e.held) do nm[i] = e.held[i].n end
    s = s .. ", have quests (" .. table.concat(nm, ", ") .. ")"
  end
  if #s > 250 then s = s:sub(1, 247) .. "..." end
  return s
end

local function lfgChoices(p)
  if lfgAll then return p.list end
  local out, seen = {}, {}
  local function push(list)
    for _, x in ipairs(list) do
      if not seen[x.d.name] then seen[x.d.name] = true; out[#out + 1] = x end
    end
  end
  push(p.fits); push(p.soon); push(p.elsewhere)
  return out
end

local function lfgEntry(p)
  if lfgName then
    for _, x in ipairs(p.list) do if x.d.name == lfgName then return x end end
  end
  if p.best then return p.best end
  local choices = lfgChoices(p)
  return choices[1] or p.list[1]
end

------------------------------------------------------------------------------
-- Render
------------------------------------------------------------------------------
local function fmtReset(sec)
  sec = math.floor(sec or 0)
  if sec >= 86400 then return math.floor(sec / 86400) .. "d " .. math.floor(sec % 86400 / 3600) .. "h" end
  if sec >= 3600 then return math.floor(sec / 3600) .. "h " .. math.floor(sec % 3600 / 60) .. "m" end
  return math.max(1, math.floor(sec / 60)) .. "m"
end

local QCOL = { [2] = C.GREEN, [3] = C.BLUE, [4] = C.PURPLE }
local ICONS = ns.UI.ICONS

local function plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end

-- Sub lines for a dungeon card: your quests, quest count, notable loot (full = include loot)
local function dungeonSub(e, snap, full)
  local d, lines = e.d, {}
  if #e.held > 0 then
    local nm = {}
    for _, q in ipairs(e.held) do nm[#nm + 1] = q.n .. (q.ready and (C.GREEN .. " (ready)|r") or "") end
    lines[#lines + 1] = C.GREEN .. "You hold:|r " .. table.concat(nm, ", ")
  end
  if e.mine > 0 then
    lines[#lines + 1] = plural(e.mine, "quest") .. " for " .. (snap.faction or "you")
      .. (e.doneQ > 0 and (", " .. e.doneQ .. " done") or "") .. (d.loc ~= "" and (C.GREY .. "  -  " .. d.loc .. "|r") or "")
  elseif d.loc ~= "" then
    lines[#lines + 1] = C.GREY .. d.loc .. "|r"
  end
  local loot, total = {}, 0
  if full then
    loot, total = lootFor(d, snap, 3)
    if #loot > 0 then
      local s = {}
      for i, it in ipairs(loot) do s[i] = (QCOL[it.q] or C.WHITE) .. it.name .. "|r" end
      lines[#lines + 1] = C.GOLD .. "Loot:|r " .. table.concat(s, ", ") .. (total > #loot and (C.GREY .. "  +" .. (total - #loot) .. " more|r") or "")
    end
  end
  return table.concat(lines, "\n"), loot, total
end

-- Tooltip: full loot list for your class with slot and boss
local function lootTooltip(e, snap)
  return function(tt)
    tt:AddLine(e.d.name, 1, 0.82, 0.3)
    tt:AddLine("Level " .. e.d.lo .. "-" .. e.d.hi .. (e.d.loc ~= "" and ("  -  " .. e.d.loc) or ""), 0.8, 0.8, 0.8)
    local loot, total = lootFor(e.d, snap, 10)
    if #loot > 0 then
      tt:AddLine(" ")
      tt:AddLine("Loot for you" .. (total > #loot and (" (" .. #loot .. " of " .. total .. ")") or ""), 1, 0.82, 0.3)
      for _, it in ipairs(loot) do
        tt:AddLine((QCOL[it.q] or C.WHITE) .. it.name .. "|r" .. C.GREY .. "  " .. it.slot .. ", " .. tostring(it.boss) .. "|r")
      end
    end
  end
end

-- Status tag + stripe for a dungeon that fits your level
local function fitTag(e, snap)
  if e.lock then return "LOCKED " .. fmtReset(e.lock.reset), "red", "red" end
  if e.ticked then return "DONE", "grey", "grey" end
  if (snap.level or 0) < e.d.lo then return "A BIT HIGH", "orange", "orange" end
  return "RIGHT FOR YOU", "green", "green"
end

local function lfgPickButton(e)
  return {
    text = "LFG",
    tip = "Select " .. e.d.name .. " for the LFG line",
    onClick = function()
      lfgName = e.d.name
      ns.RefreshIfShowing("dungeons")
    end,
  }
end

local function dungeonCard(ui, e, snap, best)
  local tag, tagColor, stripe = fitTag(e, snap)
  if best and not e.lock then tag, tagColor, stripe = "BEST NEXT", "gold", "gold" end
  local sub = dungeonSub(e, snap, true)
  ui:Card({
    icon = ICONS.key, stripe = stripe,
    title = (best and "Best next: " or "") .. e.d.name, titleColor = best and "gold" or nil,
    sub = sub, tag = tag, tagColor = tagColor,
    right = e.d.lo .. "-" .. e.d.hi,
    dim = e.ticked and not best,
    button = lfgPickButton(e),
    tooltip = lootTooltip(e, snap),
  })
end

-- Copyable LFG line: styled Obsidian & Gold EditBox inside a holder frame, created once and placed with ui:Place
local function lfgWidget(frame)
  if frame.dg_wrap then return frame.dg_wrap, frame.dg_box end
  local UI = ns.UI
  local T = UI and UI.THEME
  local w = (ns.CONTENT_WIDTH or 450)
  local wrap = CreateFrame("Frame", nil, frame, UI and UI.TEMPLATE)
  wrap:SetSize(w, 26)
  if wrap.SetBackdrop and UI and UI.BACKDROP and T then
    wrap:SetBackdrop(UI.BACKDROP)
    wrap:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    wrap:SetBackdropBorderColor(T.borderGold[1], T.borderGold[2], T.borderGold[3], 0.65)
  end
  local box = CreateFrame("EditBox", nil, wrap)
  box:SetPoint("TOPLEFT", 8, -3)
  box:SetPoint("BOTTOMRIGHT", -8, 3)
  box:SetFontObject(ChatFontNormal)
  box:SetAutoFocus(false)
  box:SetMaxLetters(255)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  -- read-only: typing puts the generated line back
  box:SetScript("OnTextChanged", function(self, user) if user and self.fl_line then self:SetText(self.fl_line); self:HighlightText() end end)
  wrap:EnableMouse(true)
  wrap:SetScript("OnMouseDown", function() box:SetFocus(); box:HighlightText() end)
  frame.dg_wrap, frame.dg_box = wrap, box
  return wrap, box
end

local function render(frame, snap)
  local p = ns.dungeonPlan(snap)
  local e = lfgEntry(p)
  local line = lfgLine(e, snap)
  local L = snap.level or 0
  local ui = ns.UI.Begin(frame)
  local wrap, box = lfgWidget(frame)

  local held = 0
  for _, x in ipairs(p.fits) do held = held + #x.held end
  ui:Stats({
    { label = "Best next", value = p.best and p.best.d.short or "none", color = p.best and "gold" or "grey",
      tooltip = p.best and p.best.d.name or "No dungeon fits your level right now." },
    { label = "For level " .. L, value = #p.fits, color = #p.fits > 0 and "green" or "grey",
      tooltip = plural(held, "quest") .. " in your log for these" },
    { label = "Lockouts", value = #p.locks, color = #p.locks > 0 and "red" or "grey" },
  })

  if p.best then
    dungeonCard(ui, p.best, snap, true)
  else
    ui:Card({ icon = ICONS.key, stripe = "grey", title = "No dungeon fits your level right now",
      sub = #p.soon > 0 and ("Next up: " .. p.soon[1].d.name .. " around level " .. (p.soon[1].d.lo - 1) .. ".") or nil, dim = true })
  end

  if e then
    local role = lfgRole or defaultRole(snap.classFile)
    ui:Header("LFG line", e.d.name .. "  (" .. e.d.lo .. "-" .. e.d.hi .. ")")
    ui:Buttons({
      { text = "LFM", color = lfgMode == "LFM" and "gold" or "grey", tip = "Forming a group (LFM ...)",
        onClick = function() lfgMode = "LFM"; ns.RefreshIfShowing("dungeons") end },
      { text = "LFG", color = lfgMode == "LFG" and "gold" or "grey", tip = "Looking for a group (LFG ...)",
        onClick = function() lfgMode = "LFG"; ns.RefreshIfShowing("dungeons") end },
      { text = "Tank", color = role == "TANK" and "gold" or "grey", tip = "List yourself as Tank",
        onClick = function() lfgRole = "TANK"; ns.RefreshIfShowing("dungeons") end },
      { text = "Healer", color = role == "HEALER" and "gold" or "grey", tip = "List yourself as Healer",
        onClick = function() lfgRole = "HEALER"; ns.RefreshIfShowing("dungeons") end },
      { text = "DPS", color = role == "DPS" and "gold" or "grey", tip = "List yourself as DPS",
        onClick = function() lfgRole = "DPS"; ns.RefreshIfShowing("dungeons") end },
    }, 5)
    local choices = lfgChoices(p)
    if #choices > 0 then
      local picks = {}
      for _, x in ipairs(choices) do
        local active = x.d.name == e.d.name
        local col = active and "gold" or (x.lock and "red" or (x.fits and "white" or "grey"))
        picks[#picks + 1] = {
          text = x.d.short, color = col,
          tip = x.d.name .. " (Lv " .. x.d.lo .. "-" .. x.d.hi .. ")" .. (#x.held > 0 and ("\n" .. #x.held .. " quest(s) held") or ""),
          onClick = function() lfgName = x.d.name; ns.RefreshIfShowing("dungeons") end,
        }
      end
      ui:Buttons(picks, 4)
    end
    box.fl_line = line
    box:SetText(line)
    box:SetCursorPosition(0)
    ui:Place(wrap, 26)
    if #e.held > 0 then
      ui:Check({ checked = lfgQuests, label = "Include held quests in LFG line", right = plural(#e.held, "quest"),
        onClick = function(v) lfgQuests = v; ns.RefreshIfShowing("dungeons") end })
    end
    ui:Text("Click the box, Ctrl+C, paste in chat. Use the footer button to browse all " .. #p.list .. " dungeons.", "small")
  else
    wrap:Hide()
  end

  local others = {}
  for _, x in ipairs(p.fits) do if x ~= p.best then others[#others + 1] = x end end
  if #others > 0 then
    ui:Header(p.best and "Also right for your level" or "Right for your level", plural(#others, "dungeon"))
    for _, x in ipairs(others) do dungeonCard(ui, x, snap, false) end
  end

  if #p.soon > 0 then
    ui:Header("Coming up", plural(#p.soon, "dungeon"))
    for _, x in ipairs(p.soon) do
      local sub = dungeonSub(x, snap, false)
      ui:Card({ icon = ICONS.key, stripe = "blue", title = x.d.name, right = x.d.lo .. "-" .. x.d.hi,
        sub = "Opens around level " .. (x.d.lo - 1) .. (sub ~= "" and ("\n" .. sub) or ""),
        tag = #x.held > 0 and "KEEP QUESTS" or "SOON", tagColor = #x.held > 0 and "purple" or "blue",
        button = lfgPickButton(x),
        tooltip = lootTooltip(x, snap) })
    end
  end

  if #p.elsewhere > 0 then
    ui:Header("Quests you hold for other dungeons", plural(#p.elsewhere, "dungeon"))
    for _, x in ipairs(p.elsewhere) do
      local nm = {}
      for _, q in ipairs(x.held) do nm[#nm + 1] = q.n .. (q.ready and (C.GREEN .. " (ready)|r") or "") end
      local over = L > x.d.hi
      ui:Card({ icon = ICONS.quest, stripe = over and "grey" or "red", title = x.d.name, right = x.d.lo .. "-" .. x.d.hi,
        sub = table.concat(nm, ", "), tag = over and "OUTLEVELED" or "TOO HIGH", tagColor = over and "grey" or "red",
        dim = over, button = lfgPickButton(x) })
    end
  end

  ui:Header("Lockouts", #p.locks > 0 and plural(#p.locks, "instance") or nil)
  if #p.locks == 0 then
    ui:Text(GetNumSavedInstances and "None saved." or "Lockout info not available on this client.", "small")
  else
    for _, l in ipairs(p.locks) do
      ui:Card({ icon = l.raid and ICONS.dragon or ICONS.clock, stripe = "red",
        title = l.n .. (l.diff and (C.GREY .. "  " .. l.diff .. "|r") or ""),
        sub = (l.enc and l.enc > 0) and ((l.prog or 0) .. " / " .. l.enc .. " bosses killed") or nil,
        tag = "LOCKED", tagColor = "red", right = "resets " .. fmtReset(l.reset) })
    end
  end

  ui:Space(4)
  ui:Text(p.src == "builtin" and "Loot lists appear when the Forever Dungeon Journal addon is installed."
    or ("Data: " .. (p.src == "journal" and "DungeonJournal (live)" or "built-in copy of DungeonJournal") .. ". Hover a dungeon for its full loot list."), "small")
  ui:Finish()
end

ns.RegisterTab({ id = "dungeons", title = "Dungeons", order = 55, icon = ns.UI.ICONS.key, render = render,
  toggle = {
    label = function()
      return lfgAll and "Suggested only" or "All dungeons"
    end,
    onClick = function() lfgAll = not lfgAll; ns.RefreshIfShowing("dungeons") end,
  },
})

------------------------------------------------------------------------------
-- Advice + snapshot
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local p = ns.dungeonPlan(snap)
  local b = p.best
  if b and #b.held > 0 then
    local nm = {}
    for i = 1, math.min(3, #b.held) do nm[i] = b.held[i].n end
    add(2, "Run " .. b.d.name .. " next", "You hold " .. #b.held .. " of its quests: " .. table.concat(nm, ", ")
      .. (#b.held > 3 and ", ..." or "") .. ". Level " .. b.d.lo .. "-" .. b.d.hi .. ". LFG line on the Dungeons tab.", ICONS.key)
  end
  for _, x in ipairs(p.soon) do
    if #x.held > 0 then
      add(3, "Hold on to your " .. x.d.short .. " quests", x.d.name .. " opens up around level " .. (x.d.lo - 1) .. ".", ICONS.quest)
      break
    end
  end
end)

ns.RegisterSnapshotHook(function(snap)
  local p = ns.dungeonPlan(snap)
  local list = {}
  local function push(x, state)
    if #list >= 8 then return end
    list[#list + 1] = { n = x.d.name, lo = x.d.lo, hi = x.d.hi, state = state, held = #x.held, ready = x.ready,
      quests = x.mine, done = x.doneQ, locked = x.lock and true or false }
  end
  for _, x in ipairs(p.fits) do push(x, "fits") end
  for _, x in ipairs(p.soon) do push(x, "soon") end
  for _, x in ipairs(p.elsewhere) do push(x, "held") end
  local locks = {}
  for i = 1, math.min(10, #p.locks) do locks[i] = { n = p.locks[i].n, reset = p.locks[i].reset } end
  snap.dungeons = { src = p.src, best = p.best and p.best.d.name or nil, lfg = lfgLine(p.best, snap),
    list = list, lockouts = locks }
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("UPDATE_INSTANCE_INFO")
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then safe(RequestRaidInfo) -- fills GetSavedInstanceInfo
  else ns.RefreshIfShowing("dungeons") end
end)
