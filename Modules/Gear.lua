-- Forever Ledger module: Gear
-- Equipped gear summary (avg ilvl, quality mix, total stats, weakest slots), durability,
-- repair cost, enchant checks (45+), dungeon drop hints, and stat-diff bag upgrades.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Gear.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

------------------------------------------------------------------------------
-- Static data
------------------------------------------------------------------------------
-- Inventory slot ids 1-18 (4 = shirt and 19 = tabard are cosmetic and skipped)
local SLOTS = {
  { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulder" }, { 15, "Back" }, { 5, "Chest" }, { 9, "Wrist" },
  { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Finger 1" }, { 12, "Finger 2" },
  { 13, "Trinket 1" }, { 14, "Trinket 2" }, { 16, "Main Hand" }, { 17, "Off Hand" }, { 18, "Ranged" },
}
local SLOT_NAME = {}
for _, s in ipairs(SLOTS) do SLOT_NAME[s[1]] = s[2] end

local EQUIP_SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

-- Slots that take standard Classic/Forever enchants (Off Hand skips held-in-offhand frills)
local ENCHANTABLE = { [5] = true, [8] = true, [9] = true, [10] = true, [15] = true, [16] = true, [17] = true }

-- Armor subclass (classID 4): 0 misc (neck/ring/trinket/off-hand), 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield,
-- 7-11 librams/idols/totems/sigils. Weapon subclass (classID 2): 0 1h axe, 1 2h axe, 2 bow, 3 gun, 4 1h mace,
-- 5 2h mace, 6 polearm, 7 1h sword, 8 2h sword, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand.
local CLASS_GEAR = {
  WARLOCK = { armor = { [0] = 1, [1] = 1 }, weapon = { [7] = 1, [10] = 1, [15] = 1, [19] = 1 } },
  MAGE    = { armor = { [0] = 1, [1] = 1 }, weapon = { [7] = 1, [10] = 1, [15] = 1, [19] = 1 } },
  PRIEST  = { armor = { [0] = 1, [1] = 1 }, weapon = { [4] = 1, [10] = 1, [15] = 1, [19] = 1 } },
  ROGUE   = { armor = { [0] = 1, [1] = 1, [2] = 1 }, weapon = { [2] = 1, [3] = 1, [4] = 1, [7] = 1, [13] = 1, [15] = 1, [16] = 1, [18] = 1 } },
  DRUID   = { armor = { [0] = 1, [1] = 1, [2] = 1, [8] = 1 }, weapon = { [4] = 1, [5] = 1, [10] = 1, [13] = 1, [15] = 1 } },
  HUNTER  = { armor = { [0] = 1, [1] = 1, [2] = 1, [3] = 1 }, weapon = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [6] = 1, [7] = 1, [8] = 1, [10] = 1, [13] = 1, [15] = 1, [16] = 1, [18] = 1 } },
  SHAMAN  = { armor = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [6] = 1, [9] = 1 }, weapon = { [0] = 1, [1] = 1, [4] = 1, [5] = 1, [10] = 1, [13] = 1, [15] = 1 } },
  WARRIOR = { armor = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 1, [6] = 1 }, weapon = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 1, [7] = 1, [8] = 1, [10] = 1, [13] = 1, [15] = 1, [16] = 1, [18] = 1 } },
  PALADIN = { armor = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 1, [6] = 1, [7] = 1 }, weapon = { [0] = 1, [1] = 1, [4] = 1, [5] = 1, [6] = 1, [7] = 1, [8] = 1 } },
}
local CLASS_STATS = {
  WARLOCK = { Int = 1, Sta = 1, SP = 1, Spi = 1 }, MAGE = { Int = 1, Sta = 1, SP = 1, Spi = 1 },
  PRIEST = { Int = 1, Sta = 1, SP = 1, Spi = 1, Heal = 1 }, DRUID = { Int = 1, Sta = 1, Spi = 1, Agi = 1, Str = 1, SP = 1, Heal = 1 },
  SHAMAN = { Int = 1, Sta = 1, Str = 1, Agi = 1, SP = 1, Heal = 1 }, PALADIN = { Str = 1, Sta = 1, Int = 1, Heal = 1 },
  ROGUE = { Agi = 1, Sta = 1, AP = 1, Hit = 1, Crit = 1, DPS = 1 }, HUNTER = { Agi = 1, Sta = 1, Int = 1, AP = 1, Hit = 1, Crit = 1, DPS = 1 },
  WARRIOR = { Str = 1, Sta = 1, Agi = 1, AP = 1, Hit = 1, Crit = 1, DPS = 1 },
}
-- Ordered patterns over GetItemStats keys (ITEM_MOD_*_SHORT, RESISTANCE0_NAME, ...)
local STAT_KEYS = {
  { "STRENGTH", "Str" }, { "AGILITY", "Agi" }, { "STAMINA", "Sta" }, { "INTELLECT", "Int" }, { "SPIRIT", "Spi" },
  { "SPELL_POWER", "SP" }, { "SPELL_DAMAGE", "SP" }, { "HEALING", "Heal" }, { "ATTACK_POWER", "AP" },
  { "CRIT", "Crit" }, { "HIT", "Hit" }, { "DAMAGE_PER_SECOND", "DPS" }, { "RESISTANCE0", "Armor" },
}
local STAT_ORDER = { "Int", "Sta", "SP", "Spi", "Heal", "Str", "Agi", "AP", "Crit", "Hit", "DPS", "Armor" }
local QUALITY_HEX = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000", [6] = "e6cc80" }
local QUALITY_NAME = { [0] = "grey", [1] = "white", [2] = "green", [3] = "blue", [4] = "epic", [5] = "legendary" }
local QUALITY_MULT = { [0] = 0.5, [1] = 0.75, [2] = 1.0, [3] = 1.15, [4] = 1.3, [5] = 1.45, [6] = 1.3 }
local SLOT_WEIGHT = {
  [1] = 1.0, [2] = 0.5625, [3] = 0.75, [15] = 0.5625, [5] = 1.0, [9] = 0.5625,
  [10] = 0.75, [6] = 0.75, [7] = 1.0, [8] = 0.75, [11] = 0.5625, [12] = 0.5625,
  [13] = 0.5625, [14] = 0.5625, [16] = 1.0, [17] = 1.0, [18] = 0.5,
}
local CLASS_HEX = {
  WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569",
  PRIEST = "ffffff", SHAMAN = "0070de", MAGE = "69ccf0", WARLOCK = "9482c9", DRUID = "ff7d0a",
}
local HEX_QUALITY = {}
for q, h in pairs(QUALITY_HEX) do HEX_QUALITY[h] = q end

local LOW_ILVL_GAP = 10        -- "far below your level": item level more than this under character level
local REPAIR_WARN, REPAIR_URGENT = 50, 20
local ENCHANT_MIN_LEVEL = 45   -- only flag missing enchants at 45+
local coloured, hasClassStat   -- defined below with item helpers

-- Map WoW inventory slot IDs to BiSData slot keys
local BIS_SLOT_KEY = {
  [1] = "head", [2] = "neck", [3] = "shoulder", [15] = "back", [5] = "chest",
  [9] = "wrist", [10] = "hands", [6] = "waist", [7] = "legs", [8] = "feet",
  [11] = "finger", [12] = "finger", [13] = "trinket", [14] = "trinket",
  [16] = "mainhand", [17] = "offhand", [18] = "ranged",
}
-- Minimum level where an empty slot counts against your gear grade
local SLOT_MIN_LEVEL = { [1] = 18, [2] = 20, [3] = 16, [12] = 20, [13] = 30, [14] = 40 }

local function normName(s)
  return type(s) == "string" and s:lower():gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "") or ""
end

local function detectSpecId(classFile, snap, specs)
  if not specs or #specs == 0 then return nil end
  -- Remember user's chosen spec on this character
  local store = ns.charStore and ns.charStore()
  local saved = store and store.gear and store.gear.bisSpec
  if saved then
    for _, sp in ipairs(specs) do if sp.id == saved then return saved end end
  end
  -- Otherwise match the talent tree with the most points spent
  local trees = ns.TALENT_TREES and ns.TALENT_TREES[classFile]
  if trees and snap and snap.talents then
    local spent = {}
    for _, t in ipairs(snap.talents) do
      if (t.v or 0) > 0 and t.n then
        for treeName, list in pairs(trees) do
          for _, tn in ipairs(list) do
            if tn == t.n then spent[treeName] = (spent[treeName] or 0) + t.v; break end
          end
        end
      end
    end
    local bestTree, bestPts = nil, 0
    for treeName, pts in pairs(spent) do
      if pts > bestPts then bestTree, bestPts = treeName, pts end
    end
    if bestTree then
      for _, sp in ipairs(specs) do
        if sp.tree == bestTree then return sp.id end
      end
    end
  end
  return specs[1].id
end

local function bisSlotItems(spec, slotId, isAlliance)
  if not spec then return nil end
  local key = BIS_SLOT_KEY[slotId]
  if not key then return nil end
  if isAlliance and spec.alliance and spec.alliance[key] then return spec.alliance[key] end
  return spec.slots and spec.slots[key]
end

local function bisMeta(itemName)
  local items = ns.BIS and ns.BIS.items
  return items and items[itemName]
end

local function bisColoured(itemName)
  local m = bisMeta(itemName)
  return coloured(itemName, (m and m.q) or 3)
end

local function evaluateBiS(a, snap)
  local bis = ns.BIS
  if not (bis and bis.classes and bis.classes[a.classFile]) then return nil end
  local specs = bis.classes[a.classFile]
  local specId = detectSpecId(a.classFile, snap, specs)
  local spec = specs[1]
  for _, sp in ipairs(specs) do if sp.id == specId then spec = sp; break end end
  local faction = (snap and snap.faction) or safe(UnitFactionGroup, "player") or "Horde"
  local isAlliance = faction == "Alliance"

  local have, alts, total = 0, 0, 0
  local bySlot = {}
  local seenPair = {} -- avoid double-counting identical ring/trinket names

  for _, row in ipairs(a.slots) do
    local list = bisSlotItems(spec, row.id, isAlliance)
    if list and #list > 0 then
      local isPair = (row.id == 11 or row.id == 12 or row.id == 13 or row.id == 14)
      local skip = (row.id == 17 and a.twoHand and not list)
      if not skip then
        total = total + 1
        local topCut = isPair and 2 or 1
        local eqNorm = row.name and normName(row.name) or nil
        local rank = nil
        if eqNorm then
          for i, name in ipairs(list) do
            if normName(name) == eqNorm then
              -- If wearing two of the same unique/pair slot name, only count once unless list repeats
              local pk = isPair and (BIS_SLOT_KEY[row.id] .. ":" .. eqNorm) or nil
              if not pk or not seenPair[pk] then
                rank = i
                if pk then seenPair[pk] = true end
              end
              break
            end
          end
        end
        local status = nil
        if rank and rank <= topCut then status = "bis"; have = have + 1
        elseif rank then status = "alt"; alts = alts + 1 end

        -- Pick the target BiS recommendation (for Finger 2 / Trinket 2, show #2 if available)
        local targetIdx = ((row.id == 12 or row.id == 14) and list[2]) and 2 or 1
        local target = list[targetIdx]
        if isPair and eqNorm and normName(target) == eqNorm and list[targetIdx == 1 and 2 or 1] then
          target = list[targetIdx == 1 and 2 or 1]
        end
        bySlot[row.id] = { list = list, rank = rank, status = status, target = target, meta = bisMeta(target) }
      end
    end
  end

  return {
    spec = spec, specs = specs, faction = faction, phase = bis.phase or "Pre-Raid",
    source = bis.source or "zockify.com/forever/bis",
    have = have, alts = alts, total = total, bySlot = bySlot,
  }
end

local function computeGearScore(a)
  local total = 0
  for _, row in ipairs(a.slots) do
    if row.link and (row.ilvl or 0) > 0 then
      local skipTwoHand = (row.id == 17 and a.twoHand)
      if not skipTwoHand then
        local w = SLOT_WEIGHT[row.id] or 0.5
        if row.id == 16 and a.twoHand then w = 2.0 end
        local mult = QUALITY_MULT[row.q or 1] or 1.0
        total = total + row.ilvl * w * mult
      end
    end
  end
  return math.floor(total + 0.5)
end

local function computeGrade(a)
  local level = math.max(1, a.level or 1)
  local pts, maxPts = 0, 0
  local emptyCount, weakCount, offStatCount = 0, 0, 0
  for _, row in ipairs(a.slots) do
    local skipTwoHand = (row.id == 17 and a.twoHand)
    local minLv = SLOT_MIN_LEVEL[row.id] or 1
    if not skipTwoHand and (row.link or level >= minLv) then
      maxPts = maxPts + 100
      if not row.link then
        emptyCount = emptyCount + 1
      else
        -- Item level score (0-75)
        local targetIlvl = level >= 60 and 58 or math.max(5, level - 2)
        local ilvl = row.ilvl or 0
        local gap = math.max(0, targetIlvl - ilvl)
        local s = math.max(10, 75 - gap * 3.2)
        if gap >= 8 then weakCount = weakCount + 1 end
        -- Quality bonus (0-15)
        local q = row.q or 1
        if q >= 4 then s = s + 15
        elseif q == 3 then s = s + 12
        elseif q == 2 then s = s + 7
        elseif level >= 15 then s = s - 10 end
        -- Class-stat fit (+10 if fits or weapon/wand, -12 if off-stat)
        local st = row.stats or {}
        if next(st) == nil or hasClassStat(st, a.classFile) then
          s = s + 10
        else
          s = s - 12
          offStatCount = offStatCount + 1
        end
        -- Enchant check at 45+
        if level >= ENCHANT_MIN_LEVEL and row.canEnchant and row.enchant == 0 then
          s = s - 6
        end
        pts = pts + math.max(0, math.min(100, s))
      end
    end
  end

  local score = maxPts > 0 and math.floor(pts / maxPts * 100 + 0.5) or 0
  local letter, color, verdict
  if score >= 92 then letter, color, verdict = "S", "purple", "Stacked for level " .. level .. "."
  elseif score >= 85 then letter, color, verdict = "A", "green", "Looking strong — well geared for level " .. level .. "."
  elseif score >= 78 then letter, color, verdict = "B+", "green", "Solid gear overall; only minor upgrades left."
  elseif score >= 70 then letter, color, verdict = "B", "green", "Decent shape, with a couple of aging slots."
  elseif score >= 62 then letter, color, verdict = "C+", "gold", "Passable, though a few slots are holding you back."
  elseif score >= 52 then letter, color, verdict = "C", "orange", "Rough around the edges — worth hunting upgrades."
  elseif score >= 40 then letter, color, verdict = "D", "orange", "Pretty scuffed — several empty or outdated slots."
  else letter, color, verdict = "F", "red", "Holding together with duct tape — check the AH or dungeons!" end

  local bits = {}
  if emptyCount > 0 then bits[#bits + 1] = emptyCount .. " empty" end
  if weakCount > 0 then bits[#bits + 1] = weakCount .. " under-leveled" end
  if offStatCount > 0 then bits[#bits + 1] = offStatCount .. " off-stat" end
  if a.unenchanted and a.unenchanted > 0 then bits[#bits + 1] = a.unenchanted .. " unenchanted" end
  return { score = score, letter = letter, color = color, verdict = verdict,
    detail = #bits > 0 and table.concat(bits, ", ") or "no major gaps" }
end

------------------------------------------------------------------------------
-- Item helpers (all guarded: Forever may lack some C_Item functions)
------------------------------------------------------------------------------
local function itemInfo(link)
  -- name, quality, itemLevel, reqLevel, equipLoc, classID, subclassID, bindType
  local name, _, quality, ilvl, req, _, _, _, equipLoc, _, _, classID, subclassID, bindType
  if C_Item and C_Item.GetItemInfo then
    name, _, quality, ilvl, req, _, _, _, equipLoc, _, _, classID, subclassID, bindType = safe(C_Item.GetItemInfo, link)
  elseif GetItemInfo then
    name, _, quality, ilvl, req, _, _, _, equipLoc, _, _, classID, subclassID, bindType = safe(GetItemInfo, link)
  end
  if C_Item and C_Item.GetDetailedItemLevelInfo then
    local d = safe(C_Item.GetDetailedItemLevelInfo, link)
    if type(d) == "number" and d > 0 then ilvl = d end
  end
  if not equipLoc or not classID then
    local _, _, _, loc, _, cid, scid = safe(C_Item and C_Item.GetItemInfoInstant, link)
    equipLoc, classID, subclassID = equipLoc or loc, classID or cid, subclassID or scid
  end
  if type(link) == "string" then
    name = name or link:match("%[(.-)%]")
    if not quality then
      local hex = link:match("|cff(%x%x%x%x%x%x)")
      quality = hex and HEX_QUALITY[hex:lower()]
    end
  end
  return name or "?", quality or 1, tonumber(ilvl) or 0, tonumber(req) or 0, equipLoc, classID, subclassID, tonumber(bindType) or 0
end

local function enchantId(link)
  if type(link) ~= "string" then return 0 end
  return tonumber(link:match("item:%d+:(%d+)")) or 0
end

function coloured(name, quality)
  return "|cff" .. (QUALITY_HEX[quality] or "ffffff") .. name .. "|r"
end

local function itemStats(link)
  local raw = C_Item and C_Item.GetItemStats and safe(C_Item.GetItemStats, link)
  if not raw and GetItemStats then raw = safe(GetItemStats, link) end
  local out = {}
  if type(raw) ~= "table" then return out end
  for key, v in pairs(raw) do
    if type(key) == "string" and tonumber(v) and tonumber(v) ~= 0 then
      for _, p in ipairs(STAT_KEYS) do
        if key:find(p[1], 1, true) then out[p[2]] = (out[p[2]] or 0) + tonumber(v); break end
      end
    end
  end
  return out
end

local function fmtVal(v)
  local n = math.floor(v * 10 + 0.5) / 10
  return (v > 0 and "+" or "") .. (n == math.floor(n) and string.format("%d", n) or string.format("%.1f", n))
end

local function statText(stats, classFile, skipArmor)
  local want, parts = CLASS_STATS[classFile] or {}, {}
  for _, k in ipairs(STAT_ORDER) do
    local v = stats[k]
    if v and v ~= 0 and not (skipArmor and k == "Armor") then
      parts[#parts + 1] = (want[k] and C.GREEN or C.GREY) .. fmtVal(v) .. " " .. k .. "|r"
    end
  end
  return table.concat(parts, "  ")
end

-- Delta between candidate item and currently equipped item (green = gain, red = class-stat loss)
local function statDiffText(newStats, oldStats, classFile)
  local want, parts = CLASS_STATS[classFile] or {}, {}
  for _, k in ipairs(STAT_ORDER) do
    local d = (newStats[k] or 0) - (oldStats[k] or 0)
    if math.abs(d) >= 0.05 then
      local col
      if d > 0 then col = want[k] and C.GREEN or C.GREY
      else col = want[k] and C.RED or C.GREY end
      parts[#parts + 1] = col .. fmtVal(d) .. " " .. k .. "|r"
    end
  end
  return table.concat(parts, "  ")
end

function hasClassStat(stats, classFile)
  local want = CLASS_STATS[classFile]
  if not want then return true end
  for k in pairs(stats) do if want[k] then return true end end
  return false
end

local function canUse(classFile, classID, subclassID, equipLoc, level)
  local g = CLASS_GEAR[classFile]
  if not g or classID == nil then return true end
  if equipLoc == "INVTYPE_CLOAK" then return true end
  if classID == 4 then
    if (level or 1) < 40 then
      if subclassID == 3 and (classFile == "HUNTER" or classFile == "SHAMAN") then return false end
      if subclassID == 4 and (classFile == "WARRIOR" or classFile == "PALADIN") then return false end
    end
    return g.armor[subclassID] ~= nil
  end
  if classID == 2 then return g.weapon[subclassID] ~= nil end
  return false
end

------------------------------------------------------------------------------
-- Analysis (cached until bags/equipment/durability change)
------------------------------------------------------------------------------
local cache, dirty = nil, true

local function repairFromTooltip(slot)
  if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
  local data = safe(C_TooltipInfo.GetInventoryItem, "player", slot)
  if type(data) ~= "table" then return nil end
  if tonumber(data.repairCost) then return tonumber(data.repairCost) end
  for _, a in ipairs(type(data.args) == "table" and data.args or {}) do
    if type(a) == "table" and a.field == "repairCost" then return tonumber(a.intVal) end
  end
  return nil
end

local function scanBags(level, classFile)
  local list = {}
  local Cn = C_Container
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    local n = (Cn and safe(Cn.GetContainerNumSlots, bag)) or safe(GetContainerNumSlots, bag) or 0
    for slot = 1, n do
      local link, isBound
      if Cn and Cn.GetContainerItemInfo then
        local info = safe(Cn.GetContainerItemInfo, bag, slot)
        if type(info) == "table" then link, isBound = info.hyperlink, info.isBound end
      end
      if not link and Cn and Cn.GetContainerItemLink then link = safe(Cn.GetContainerItemLink, bag, slot) end
      if link then
        local _, _, _, equipLoc = safe(C_Item and C_Item.GetItemInfoInstant, link)
        if equipLoc and EQUIP_SLOTS[equipLoc] then
          local equippable = true
          if C_Item and C_Item.IsEquippableItem then equippable = safe(C_Item.IsEquippableItem, link) ~= false end
          if equippable then
            local name, q, ilvl, req, _, classID, subclassID, bindType = itemInfo(link)
            if req <= level and canUse(classFile, classID, subclassID, equipLoc, level) then
              list[#list + 1] = { link = link, name = name, q = q, ilvl = ilvl, loc = equipLoc,
                boe = (bindType == 2 and not isBound) and true or false }
            end
          end
        end
      end
    end
  end
  return list
end

local function analyse(snap)
  if cache and not dirty then return cache end
  local level = (snap and snap.level) or safe(UnitLevel, "player") or 1
  local classFile = (snap and snap.classFile) or select(2, safe(UnitClass, "player")) or "WARLOCK"
  local a = { slots = {}, empty = {}, low = {}, upgrades = {}, totals = {}, qualities = {}, weakest = {},
    level = level, classFile = classFile, unenchanted = 0 }
  local durCur, durMax, lowest, repair, repairKnown, maxRepair = 0, 0, nil, 0, false, nil
  local ilvlSum, ilvlCount = 0, 0
  local twoHand = false

  for _, s in ipairs(SLOTS) do
    local id, label = s[1], s[2]
    local link = safe(GetInventoryItemLink, "player", id)
    local row = { id = id, label = label }
    if link then
      local name, q, ilvl, _, loc = itemInfo(link)
      row.link, row.name, row.q, row.ilvl, row.loc = link, name, q, ilvl, loc
      if id == 16 and loc == "INVTYPE_2HWEAPON" then twoHand = true end
      if ilvl > 0 then ilvlSum, ilvlCount = ilvlSum + ilvl, ilvlCount + 1 end
      a.qualities[q] = (a.qualities[q] or 0) + 1
      row.enchant = enchantId(link)
      row.canEnchant = ENCHANTABLE[id] and loc ~= "INVTYPE_HOLDABLE" or false
      if level >= ENCHANT_MIN_LEVEL and row.canEnchant and row.enchant == 0 then
        a.unenchanted = a.unenchanted + 1
      end
      local cur, max = safe(GetInventoryItemDurability, id)
      if tonumber(cur) and tonumber(max) and max > 0 then
        row.dur = math.floor(cur / max * 100 + 0.5)
        durCur, durMax = durCur + cur, durMax + max
        if not lowest or row.dur < lowest.dur then lowest = row end
      end
      local rc = repairFromTooltip(id)
      if rc then
        repairKnown = true; repair = repair + rc; row.repair = rc
        if rc > 0 and (not maxRepair or rc > maxRepair.repair) then maxRepair = row end
      end
      row.stats = itemStats(link)
      for k, v in pairs(row.stats) do
        if k ~= "DPS" then a.totals[k] = (a.totals[k] or 0) + v end
      end
      if ilvl > 0 and level >= 15 and ilvl < level - LOW_ILVL_GAP then
        row.isLow = true
        a.low[#a.low + 1] = row
      end
    end
    a.slots[#a.slots + 1] = row
  end
  for _, row in ipairs(a.slots) do
    if not row.link and not (row.id == 17 and twoHand) then a.empty[#a.empty + 1] = row end
  end
  a.twoHand = twoHand
  a.avgIlvl = ilvlCount > 0 and math.floor(ilvlSum / ilvlCount + 0.5) or nil
  a.durPct = durMax > 0 and math.floor(durCur / durMax * 100 + 0.5) or nil
  a.lowest = lowest
  a.repair = repairKnown and repair or nil
  a.maxRepair = maxRepair

  -- Priority replacement spotlight: empty slots first, then largest level-ilvl gap
  local weak = {}
  for _, row in ipairs(a.empty) do weak[#weak + 1] = { row = row, gap = 999 } end
  if level >= 12 then
    for _, row in ipairs(a.slots) do
      if row.link and (row.ilvl or 0) > 0 and row.ilvl < level - 5 then
        weak[#weak + 1] = { row = row, gap = level - row.ilvl }
      end
    end
  end
  table.sort(weak, function(x, y)
    if x.gap ~= y.gap then return x.gap > y.gap end
    return x.row.label < y.row.label
  end)
  for i = 1, math.min(3, #weak) do a.weakest[i] = weak[i].row end

  -- Bag upgrades: beat the weaker of the slots this item could go in (empty = item level 0)
  local bySlot = {}
  for _, row in ipairs(a.slots) do bySlot[row.id] = row end
  local best = {}
  for _, it in ipairs(scanBags(level, classFile)) do
    local target
    for _, sid in ipairs(EQUIP_SLOTS[it.loc]) do
      local row = bySlot[sid]
      if row and not (sid == 17 and twoHand) then
        if not target or (row.ilvl or 0) < (target.ilvl or 0) then target = row end
      end
    end
    if target and it.ilvl > (target.ilvl or 0) then
      it.slot, it.over = target, target.link and (it.ilvl - (target.ilvl or 0)) or nil
      it.stats = itemStats(it.link)
      it.fits = hasClassStat(it.stats, classFile) or next(it.stats) == nil
      it.diff = target.link and statDiffText(it.stats, target.stats or {}, classFile) or ""
      if it.loc == "INVTYPE_2HWEAPON" and bySlot[17] and bySlot[17].link then
        it.twoHandNote = "Two-hander: would also unequip " .. bySlot[17].name
      elseif (it.loc == "INVTYPE_WEAPON" or it.loc == "INVTYPE_WEAPONMAINHAND") and twoHand then
        it.twoHandNote = "One-hander: frees your Off Hand slot"
      end
      -- keep only the best candidate per target slot
      local cur = best[target.id]
      if not cur or (it.fits and not cur.fits) or (it.fits == cur.fits and it.ilvl > cur.ilvl) then best[target.id] = it end
    end
  end
  for _, s in ipairs(SLOTS) do if best[s[1]] then a.upgrades[#a.upgrades + 1] = best[s[1]] end end

  local store = ns.charStore and ns.charStore()
  -- A vendor quote only stays meaningful while you are still damaged
  local mr = store and store.gear and store.gear.merchantRepair
  if mr and a.durPct and a.durPct < 100 then a.merchantRepair = mr end
  a.gearScore = computeGearScore(a)
  a.grade = computeGrade(a)
  a.bis = evaluateBiS(a, snap)
  cache, dirty = a, false
  return a
end

------------------------------------------------------------------------------
-- Tab
------------------------------------------------------------------------------
-- Named UI colour for overall durability
local function durName(p)
  if not p then return "grey" elseif p <= REPAIR_URGENT then return "red" elseif p <= REPAIR_WARN then return "orange" end
  return "green"
end
-- Per-item durability: red under 30%, orange under 60%
local function itemDurName(p)
  if not p then return nil elseif p < 30 then return "red" elseif p < 60 then return "orange" end
  return nil
end
local DUR_CODE = { red = C.RED, orange = C.ORANGE }

local function itemIcon(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
  local tex
  if id and C_Item and C_Item.GetItemIconByID then tex = safe(C_Item.GetItemIconByID, id) end
  if not tex and id and GetItemIcon then tex = safe(GetItemIcon, id) end
  return tex or ns.UI.ICONS.slot
end

local function linkTooltip(link)
  return function(tt)
    if tt.SetHyperlink and link then tt:SetHyperlink(link) else tt:AddLine(link or "?") end
  end
end

local function qualityMix(q)
  local parts = {}
  for _, lv in ipairs({ 5, 4, 3, 2, 1, 0 }) do
    if (q[lv] or 0) > 0 then
      parts[#parts + 1] = "|cff" .. QUALITY_HEX[lv] .. q[lv] .. " " .. (QUALITY_NAME[lv] or "?") .. "|r"
    end
  end
  return table.concat(parts, C.GREY .. ", |r")
end

-- View mode: "all" (Equipped), "issues" (Needs attention), "bis" (Pre-Raid BiS checklist)
local viewMode = "all"
local VIEW_NEXT = { all = "issues", issues = "bis", bis = "all" }
local VIEW_LABEL = { all = "Needs attention", issues = "BiS checklist", bis = "Show all slots" }

local function setBisSpec(specId)
  local store = ns.charStore and ns.charStore()
  if store then
    store.gear = store.gear or {}
    store.gear.bisSpec = specId
  end
  dirty = true
  if ns.refreshLedger then ns.refreshLedger() end
end

local function render(frame, snap)
  local a = analyse(snap)
  local ui = ns.UI.Begin(frame)
  local g = a.grade
  local bis = a.bis

  -- Summary tiles
  local repairVal, repairTip = "?", "Visit a repair vendor once and the cost is remembered here."
  if a.repair then
    repairVal = ns.money(a.repair)
    repairTip = "Estimated from your equipped items." ..
      (a.maxRepair and (" Most expensive: " .. a.maxRepair.label .. " (" .. ns.money(a.maxRepair.repair) .. ").") or "")
  elseif a.merchantRepair and a.merchantRepair.cost then
    repairVal, repairTip = ns.money(a.merchantRepair.cost), "Quoted at your last repair vendor visit."
  end
  local qMix = qualityMix(a.qualities)
  local durTip = a.lowest and ("Lowest: " .. a.lowest.label .. " at " .. a.lowest.dur .. "%  -  Repair: " .. repairVal) or ("Repair: " .. repairVal)
  local gradeTip = g.verdict .. "\nGear score: " .. (a.gearScore or 0) .. "  -  Grade: " .. g.score .. "/100 (" .. g.detail .. ")" ..
    (a.avgIlvl and ("\nAvg ilvl: " .. a.avgIlvl .. " (you are Lv " .. a.level .. ")") or "") ..
    (qMix ~= "" and ("\nQuality mix: " .. qMix) or "")
  local bisTile = { label = "Avg ilvl", value = a.avgIlvl or "-", color = a.avgIlvl and (a.avgIlvl >= a.level - 4 and "green" or "gold") or "grey",
    tooltip = qMix ~= "" and ("Quality mix: " .. qMix) or nil }
  if bis then
    local bTip = bis.spec.name .. " (" .. bis.faction .. ") " .. bis.phase .. " BiS: " .. bis.have .. " of " .. bis.total ..
      (bis.alts > 0 and (" (+" .. bis.alts .. " listed alt" .. (bis.alts == 1 and "" or "s") .. ")") or "") ..
      "\nSource: " .. bis.source
    bisTile = {
      label = "Pre-Raid BiS",
      value = bis.have .. "/" .. bis.total,
      color = bis.have >= bis.total and "purple" or bis.have >= math.floor(bis.total / 2) and "green" or (bis.have > 0 or bis.alts > 0) and "gold" or "grey",
      tooltip = bTip,
    }
  end
  ui:Stats({
    { label = "Gear grade", value = g.letter .. " (" .. g.score .. "%)", color = g.color, tooltip = gradeTip },
    bisTile,
    { label = "Durability", value = a.durPct and (a.durPct .. "%") or "n/a", color = durName(a.durPct), tooltip = durTip },
    { label = "Bag upgrades", value = #a.upgrades, color = #a.upgrades > 0 and "green" or "grey",
      tooltip = #a.empty .. " empty slot" .. (#a.empty == 1 and "" or "s") .. ", " .. #a.low .. " far below your level" },
  })
  if a.lowest and a.lowest.dur <= REPAIR_WARN then
    local row = a.lowest
    local rSub = "A broken item gives no stats at all. Repair at any armor or weapon vendor."
    if a.maxRepair and a.maxRepair ~= row then
      rSub = rSub .. "\nCostliest piece: " .. a.maxRepair.label .. " (" .. ns.money(a.maxRepair.repair) .. ")."
    end
    ui:Card({ icon = ns.UI.ICONS.repair, stripe = durName(row.dur),
      title = row.label .. " at " .. row.dur .. "% durability",
      sub = rSub, tag = "REPAIR", tagColor = durName(row.dur), right = repairVal ~= "?" and repairVal or nil })
  end

  -- Gear grade verdict + stats summary
  local totText = statText(a.totals, a.classFile)
  local gsTag = "GS " .. (a.gearScore or 0)
  ui:Header("Gear summary", gsTag .. (a.avgIlvl and ("  -  avg ilvl " .. a.avgIlvl) or "") .. (qMix ~= "" and ("  -  " .. qMix) or ""))
  ui:Text(g.verdict .. (g.detail ~= "no major gaps" and (" (" .. g.detail .. ")") or ""))
  if totText ~= "" then ui:Text(totText) end
  if repairVal ~= "?" then ui:KV("Estimated repair", repairVal) end
  if a.level >= ENCHANT_MIN_LEVEL and a.unenchanted > 0 then
    ui:KV("Missing enchants", a.unenchanted .. " enchantable slot" .. (a.unenchanted == 1 and "" or "s"), "orange")
  end

  -- Pre-Raid BiS reference bar + spec picker
  if bis then
    ui:Header("Pre-Raid BiS reference", bis.spec.name .. " (" .. bis.faction .. ")")
    ui:Bar({
      label = bis.spec.name .. " Pre-Raid BiS",
      value = bis.have, max = math.max(1, bis.total),
      text = bis.have .. " / " .. bis.total .. (bis.alts > 0 and ("  (+" .. bis.alts .. " alt" .. (bis.alts == 1 and "" or "s") .. ")") or ""),
      color = bis.have >= bis.total and "purple" or bis.have > 0 and "green" or "blue",
    })
    if #bis.specs > 1 then
      local picks = {}
      for _, sp in ipairs(bis.specs) do
        picks[#picks + 1] = {
          text = sp.name,
          color = sp.id == bis.spec.id and "gold" or "grey",
          tip = "Compare your gear against " .. sp.name .. " Pre-Raid BiS",
          onClick = function() setBisSpec(sp.id) end,
        }
      end
      ui:Buttons(picks, math.min(4, #picks))
    end
    if a.level < 55 then
      ui:Text("Pre-Raid BiS targets are level 60 items — use the BiS checklist toggle below as a shopping list while you level.", "small")
    end
  end

  -- Dedicated BiS Checklist view
  if viewMode == "bis" and bis then
    ui:Header("BiS checklist", bis.have .. "/" .. bis.total .. " equipped")
    for _, row in ipairs(a.slots) do
      local info = bis.bySlot[row.id]
      if info and info.target then
        local tMeta = info.meta
        local src = tMeta and tMeta.s and tMeta.s ~= "" and tMeta.s or nil
        local lines = {}
        if info.status == "bis" then
          lines[#lines + 1] = C.GREEN .. "Wearing Pre-Raid BiS:|r " .. coloured(row.name, row.q)
        elseif info.status == "alt" then
          lines[#lines + 1] = C.BLUE .. "Wearing BiS alt (#" .. info.rank .. "):|r " .. coloured(row.name, row.q)
          lines[#lines + 1] = C.GOLD .. "Top BiS:|r " .. bisColoured(info.target) .. (src and (C.GREY .. "  (" .. src .. ")|r") or "")
        else
          lines[#lines + 1] = C.GOLD .. "BiS:|r " .. bisColoured(info.target) .. (src and (C.GREY .. "  (" .. src .. ")|r") or "")
          lines[#lines + 1] = C.GREY .. "Equipped:|r " .. (row.link and coloured(row.name, row.q) or (C.RED .. "Empty|r"))
        end
        -- Runner-up alternatives
        local alts = {}
        for i, n in ipairs(info.list) do
          if n ~= info.target and #alts < 2 then
            local m = bisMeta(n)
            alts[#alts + 1] = n .. (m and m.s and m.s ~= "" and (" (" .. m.s .. ")") or "")
          end
        end
        if #alts > 0 and info.status ~= "bis" then
          lines[#lines + 1] = C.GREY .. "Alts: " .. table.concat(alts, "  |  ") .. "|r"
        end
        local stripe = info.status == "bis" and "green" or info.status == "alt" and "blue" or (not row.link and "red" or "grey")
        local tag = info.status == "bis" and "BiS" or info.status == "alt" and "ALT" or (not row.link and "EMPTY" or nil)
        local tagColor = info.status == "bis" and "green" or info.status == "alt" and "blue" or "red"
        ui:Card({
          icon = row.link and itemIcon(row.link) or ns.UI.ICONS.slot,
          stripe = stripe, dim = info.status == "bis",
          title = row.label,
          sub = table.concat(lines, "\n"),
          tag = tag, tagColor = tagColor,
          tooltip = row.link and linkTooltip(row.link) or nil,
        })
      end
    end
    ui:Text("Source: " .. bis.source .. " (WoW: Forever Pre-Raid BiS).", "small")
    ui:Finish()
    return
  end

  local onlyIssues = (viewMode == "issues")

  -- Upgrades first: they are the actionable part
  if #a.upgrades > 0 then
    ui:Header("Upgrades in your bags", #a.upgrades .. " found")
    for _, u in ipairs(a.upgrades) do
      local lines = {}
      if u.slot.link then
        lines[#lines + 1] = C.GREY .. "Replaces:|r " .. coloured(u.slot.name, u.slot.q) .. C.GREY .. " (ilvl " .. (u.slot.ilvl or 0) .. ")|r"
        if u.diff and u.diff ~= "" then lines[#lines + 1] = C.GREY .. "Diff:|r " .. u.diff
        else
          local st = statText(u.stats, a.classFile)
          if st ~= "" then lines[#lines + 1] = st end
        end
      else
        local st = statText(u.stats, a.classFile)
        lines[#lines + 1] = st ~= "" and st or (C.GREY .. "Fills an empty slot|r")
      end
      if u.boe then lines[#lines + 1] = C.GOLD .. "Bind on Equip - sellable on the Auction House.|r" end
      if u.twoHandNote then lines[#lines + 1] = C.BLUE .. u.twoHandNote .. "|r" end
      if not u.fits then lines[#lines + 1] = C.ORANGE .. "None of your class's stats - probably skip it.|r" end
      ui:Card({
        icon = itemIcon(u.link), stripe = u.fits and "green" or "orange",
        title = coloured(u.name, u.q) .. C.GREY .. "  " .. u.slot.label .. "|r",
        sub = table.concat(lines, "\n"),
        tag = u.fits and (u.boe and "EQUIP / BoE" or "EQUIP") or "SKIP", tagColor = u.fits and "green" or "grey",
        right = "ilvl " .. u.ilvl .. (u.slot.link and (" (+" .. (u.over or 0) .. ")") or ", empty"),
        tooltip = linkTooltip(u.link),
      })
    end
    ui:Text("Green = gain for your class, red = loss vs. what you're wearing.", "small")
  end

  -- Replace next spotlight (top 3 weakest / empty slots with dungeon drop & BiS hints)
  if #a.weakest > 0 and not onlyIssues then
    ui:Header("Replace next", "weakest slots")
    for _, row in ipairs(a.weakest) do
      local drops = ns.DungeonDropsForSlot and ns.DungeonDropsForSlot(snap, row.label)
      local bInfo = bis and bis.bySlot[row.id]
      local sub
      if not row.link then
        sub = "Empty slot - even a cheap AH green or quest reward is free stats."
      else
        sub = coloured(row.name, row.q) .. C.GREY .. "  (ilvl " .. row.ilvl .. ", " .. (a.level - row.ilvl) .. " under your level)|r"
      end
      if drops then sub = sub .. "\n" .. C.BLUE .. "Dungeon drops:|r " .. drops end
      if bInfo and bInfo.target and bInfo.status ~= "bis" then
        local src = bInfo.meta and bInfo.meta.s and bInfo.meta.s ~= "" and (" (" .. bInfo.meta.s .. ")") or ""
        sub = sub .. "\n" .. C.GOLD .. "60 BiS:|r " .. bisColoured(bInfo.target) .. C.GREY .. src .. "|r"
      end
      ui:Card({
        icon = row.link and itemIcon(row.link) or ns.UI.ICONS.slot,
        stripe = not row.link and "red" or "orange",
        title = row.label, sub = sub,
        tag = not row.link and "EMPTY" or "UPGRADE", tagColor = not row.link and "red" or "orange",
        tooltip = row.link and linkTooltip(row.link) or nil,
      })
    end
  end

  -- Every slot (or only slots needing attention)
  local filled = 0
  for _, row in ipairs(a.slots) do if row.link then filled = filled + 1 end end
  local shownSlots = 0
  ui:Header(onlyIssues and "Needs attention" or "Equipped",
    filled .. " items" .. (#a.empty > 0 and (", " .. #a.empty .. " empty") or "") .. (#a.low > 0 and (", " .. #a.low .. " low") or ""))
  for _, row in ipairs(a.slots) do
    local bInfo = bis and bis.bySlot[row.id]
    local isIssue = (not row.link and not (row.id == 17 and a.twoHand))
      or row.isLow
      or (row.dur and row.dur < 60)
      or (a.level >= ENCHANT_MIN_LEVEL and row.canEnchant and row.enchant == 0)
    if not onlyIssues or isIssue then
      shownSlots = shownSlots + 1
      if row.link then
        local dn = itemDurName(row.dur)
        local meta = { row.label, "ilvl " .. (row.ilvl > 0 and row.ilvl or "?") }
        if row.repair and row.repair > 0 then meta[#meta + 1] = "repair " .. ns.money(row.repair) end
        if a.level >= ENCHANT_MIN_LEVEL and row.canEnchant then
          meta[#meta + 1] = row.enchant > 0 and (C.GREEN .. "Enchanted|r") or (C.ORANGE .. "No enchant|r")
        end
        local lines = { table.concat(meta, "  -  ") }
        local st = statText(row.stats or {}, a.classFile, true)
        if st ~= "" then lines[#lines + 1] = st end
        if row.isLow then
          local drops = ns.DungeonDropsForSlot and ns.DungeonDropsForSlot(snap, row.label)
          lines[#lines + 1] = C.ORANGE .. "Far below level " .. a.level .. ": replace when you can.|r" ..
            (drops and ("  " .. C.BLUE .. "Drops: " .. drops .. "|r") or "")
        end
        if bInfo and bInfo.target then
          local src = bInfo.meta and bInfo.meta.s and bInfo.meta.s ~= "" and (" (" .. bInfo.meta.s .. ")") or ""
          if bInfo.status == "bis" then
            lines[#lines + 1] = C.GREEN .. "Pre-Raid BiS for " .. bis.spec.name .. "|r"
          elseif bInfo.status == "alt" then
            lines[#lines + 1] = C.BLUE .. "BiS alt (#" .. bInfo.rank .. ")|r  " .. C.GREY .. "Top: " .. bInfo.target .. src .. "|r"
          else
            lines[#lines + 1] = C.GREY .. "BiS: " .. bInfo.target .. src .. "|r"
          end
        end
        local tag, tagColor
        if bInfo and bInfo.status == "bis" then tag, tagColor = "BiS", "green"
        elseif bInfo and bInfo.status == "alt" then tag, tagColor = "BiS ALT", "blue"
        elseif row.isLow then tag, tagColor = "LOW", "orange"
        elseif a.level >= ENCHANT_MIN_LEVEL and row.canEnchant and row.enchant == 0 then tag, tagColor = "ENCHANT", "blue" end
        ui:Card({
          icon = itemIcon(row.link), stripe = dn or (bInfo and bInfo.status == "bis" and "green") or (row.isLow and "orange" or nil),
          title = coloured(row.name, row.q), sub = table.concat(lines, "\n"),
          tag = tag, tagColor = tagColor,
          right = row.dur and ((DUR_CODE[dn] or "") .. row.dur .. "%" .. (DUR_CODE[dn] and "|r" or "")) or nil,
          tooltip = linkTooltip(row.link),
        })
      elseif row.id == 17 and a.twoHand then
        ui:Card({ icon = ns.UI.ICONS.slot, dim = true, title = row.label, sub = "Two-handed weapon equipped" })
      else
        local drops = ns.DungeonDropsForSlot and ns.DungeonDropsForSlot(snap, row.label)
        local sub = "Nothing equipped" .. (drops and ("\n" .. C.BLUE .. "Dungeon drops:|r " .. drops) or "")
        if bInfo and bInfo.target then
          local src = bInfo.meta and bInfo.meta.s and bInfo.meta.s ~= "" and (" (" .. bInfo.meta.s .. ")") or ""
          sub = sub .. "\n" .. C.GREY .. "60 BiS: " .. bInfo.target .. src .. "|r"
        end
        ui:Card({ icon = ns.UI.ICONS.slot, dim = true, title = row.label,
          sub = sub, tag = "EMPTY", tagColor = "red" })
      end
    end
  end
  if onlyIssues and shownSlots == 0 then
    ui:Text(C.GREEN .. "Every slot is filled, healthy and near your level.|r")
  end
  if #a.empty > 0 then
    ui:Text("Empty slots: even a green or a quest reward fills these with free stats. Check the Auction House for cheap pieces.", "small")
  end
  if #a.low > 0 then
    ui:Text("LOW = item level " .. LOW_ILVL_GAP .. "+ under your level.", "small")
  end
  ui:Finish()
end

ns.RegisterTab({
  id = "gear", title = "Gear", order = 40, icon = ns.UI.ICONS.slot, render = render,
  toggle = {
    label = function() return VIEW_LABEL[viewMode] or "Needs attention" end,
    onClick = function() viewMode = VIEW_NEXT[viewMode] or "all" end,
  },
})

------------------------------------------------------------------------------
-- Advice, snapshot, events
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local a = analyse(snap)
  -- Overall durability, or one piece close to breaking (a broken item gives no stats at all)
  local worst = a.lowest and a.lowest.dur or 100
  if a.durPct and (a.durPct <= REPAIR_WARN + 10 or worst <= REPAIR_URGENT + 10) then
    local cost = a.repair or (a.merchantRepair and a.merchantRepair.cost)
    add((a.durPct <= REPAIR_URGENT or worst <= 10) and 1 or 2, "Repair before your next dungeon",
      "Durability " .. a.durPct .. "%" .. (a.lowest and (" (" .. a.lowest.label .. " " .. a.lowest.dur .. "%)") or "") ..
      (cost and (", about " .. ns.money(cost)) or "") .. ".", ns.UI.ICONS.repair)
  end
  for _, u in ipairs(a.upgrades) do
    if u.fits then
      add(1, "Equip " .. u.name .. " from your bags",
        u.slot.label .. ": item level " .. u.ilvl .. (u.slot.link and (" vs " .. u.slot.ilvl) or " into an empty slot") ..
        (u.boe and " (BoE)" or "") .. ".", itemIcon(u.link))
    end
  end
  -- Empty slots: the core advisor (Ledger.lua) already says "Fill empty slots", so not repeated here.
  if #a.low >= 2 then
    add(3, #a.low .. " items far below your level", "Replace them from quest rewards or the Auction House.", ns.UI.ICONS.slot)
  end
end)

ns.RegisterSnapshotHook(function(snap)
  dirty = true
  local a = analyse(snap)
  local g = { avgIlvl = a.avgIlvl or false, gearScore = a.gearScore or 0, durabilityPct = a.durPct or false, unenchanted = a.unenchanted,
    grade = a.grade and a.grade.letter or false, gradeScore = a.grade and a.grade.score or 0,
    bisSpec = a.bis and a.bis.spec and a.bis.spec.id or false,
    bisHave = a.bis and a.bis.have or 0, bisAlts = a.bis and a.bis.alts or 0, bisTotal = a.bis and a.bis.total or 0,
    empty = {}, low = {}, upgrades = {}, totals = a.totals }
  if a.lowest then g.lowestSlot, g.lowestPct = a.lowest.label, a.lowest.dur end
  if a.repair then g.repairCost = a.repair
  elseif a.merchantRepair and a.merchantRepair.cost then g.repairCost, g.repairSeenAt = a.merchantRepair.cost, a.merchantRepair.t end
  for _, r in ipairs(a.empty) do g.empty[#g.empty + 1] = r.label end
  for _, r in ipairs(a.low) do g.low[#g.low + 1] = { slot = r.label, item = r.name, ilvl = r.ilvl } end
  for _, u in ipairs(a.upgrades) do
    g.upgrades[#g.upgrades + 1] = { slot = u.slot.label, item = u.name, ilvl = u.ilvl, over = u.slot.ilvl or 0, fits = u.fits, boe = u.boe }
  end
  snap.gear = g
end)

------------------------------------------------------------------------------
-- Friendly player inspect panel (docked to Blizzard's InspectFrame)
------------------------------------------------------------------------------
local INSPECT = { attached = false, pending = 0 }
ns.inspectGear = INSPECT

local function inspectColor(name)
  local c = ns.UI and ns.UI.COLORS and ns.UI.COLORS[name or ""]
  if c then return c[1], c[2], c[3] end
  return 0.88, 0.66, 0.25
end

local function isFriendlyPlayer(unit)
  if not unit or not safe(UnitExists, unit) then return false end
  if not safe(UnitIsPlayer, unit) then return false end
  if safe(UnitIsUnit, unit, "player") then return false end
  return safe(UnitIsFriend, "player", unit) and true or false
end

function INSPECT.analyse(unit)
  local name = safe(UnitName, unit) or "?"
  local rawLevel = safe(UnitLevel, unit)
  local levelUnknown = (type(rawLevel) ~= "number" or rawLevel <= 0)
  local level = levelUnknown and 60 or rawLevel
  local className, classFile = safe(UnitClass, unit)
  local guild = safe(GetGuildInfo, unit)
  local guid = safe(UnitGUID, unit)

  local a = {
    unit = unit, guid = guid, name = name, level = level, levelUnknown = levelUnknown,
    className = className or "Unknown", classFile = classFile or "", guild = guild,
    slots = {}, empty = {}, totals = {}, qualities = {},
    filled = 0, pending = 0, enchanted = 0, enchantTotal = 0, unenchanted = 0,
  }
  local ilvlSum, ilvlCount, twoHand = 0, 0, false

  for _, s in ipairs(SLOTS) do
    local id, label = s[1], s[2]
    local link = safe(GetInventoryItemLink, unit, id)
    local row = { id = id, label = label }
    if link then
      local iname, q, ilvl, _, loc = itemInfo(link)
      row.link, row.name, row.q, row.ilvl, row.loc = link, iname, q, ilvl, loc
      a.filled = a.filled + 1
      if id == 16 and loc == "INVTYPE_2HWEAPON" then twoHand = true end
      if ilvl > 0 then
        ilvlSum, ilvlCount = ilvlSum + ilvl, ilvlCount + 1
      else
        a.pending = a.pending + 1
      end
      a.qualities[q] = (a.qualities[q] or 0) + 1
      row.enchant = enchantId(link)
      row.canEnchant = ENCHANTABLE[id] and loc ~= "INVTYPE_HOLDABLE" or false
      if row.canEnchant then
        a.enchantTotal = a.enchantTotal + 1
        if row.enchant > 0 then a.enchanted = a.enchanted + 1
        elseif level >= ENCHANT_MIN_LEVEL then a.unenchanted = a.unenchanted + 1 end
      end
      row.stats = itemStats(link)
      for k, v in pairs(row.stats) do
        if k == "DPS" then
          if id == 16 then a.mhDps = v elseif id == 18 then a.rangedDps = v end
        else
          a.totals[k] = (a.totals[k] or 0) + v
        end
      end
    end
    a.slots[#a.slots + 1] = row
  end
  for _, row in ipairs(a.slots) do
    if not row.link and not (row.id == 17 and twoHand) then a.empty[#a.empty + 1] = row end
  end
  a.twoHand = twoHand
  a.slotCap = twoHand and (#SLOTS - 1) or #SLOTS
  a.avgIlvl = ilvlCount > 0 and math.floor(ilvlSum / ilvlCount + 0.5) or nil
  a.gearScore = computeGearScore(a)
  a.grade = computeGrade(a)
  return a
end

local function makeTile(parent, x, y, w, h)
  local T = ns.UI and ns.UI.THEME
  local tile = CreateFrame("Frame", nil, parent, ns.UI and ns.UI.TEMPLATE or nil)
  tile:SetSize(w, h)
  tile:SetPoint("TOPLEFT", x, y)
  if tile.SetBackdrop and ns.UI and ns.UI.BACKDROP and T then
    tile:SetBackdrop(ns.UI.BACKDROP)
    tile:SetBackdropColor(T.panel[1], T.panel[2], T.panel[3], T.panel[4])
    tile:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end
  tile.val = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  tile.val:SetPoint("TOP", 0, -6)
  tile.lbl = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  tile.lbl:SetPoint("BOTTOM", 0, 5)
  tile.lbl:SetTextColor(0.60, 0.63, 0.68)
  tile:EnableMouse(true)
  tile:SetScript("OnEnter", function(self)
    if not (self.tip and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.tip, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  tile:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return tile
end

local function makeDivider(parent)
  local d = parent:CreateTexture(nil, "ARTWORK")
  d:SetHeight(1)
  d:SetColorTexture(0.28, 0.30, 0.36, 0.70)
  return d
end

function INSPECT.buildPanel(parent)
  if INSPECT.panel then return INSPECT.panel end
  local W, PAD = 240, 12
  local p = CreateFrame("Frame", "ForeverLedgerInspectPanel", parent, ns.UI and ns.UI.TEMPLATE or nil)
  p:SetWidth(W)
  p:SetHeight(240)
  p:SetPoint("TOPLEFT", parent, "TOPRIGHT", 40, -12)
  if ns.UI and ns.UI.StyleWindow then ns.UI.StyleWindow(p, { headerHeight = 46 }) end

  p.brand = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.brand:SetPoint("TOPLEFT", PAD, -8)
  p.brand:SetText(C.GOLD .. "FOREVER LEDGER|r")

  p.badge = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.badge:SetPoint("TOPRIGHT", -PAD, -8)
  p.badge:SetText(C.GREY .. "Inspect|r")

  p.nameText = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.nameText:SetPoint("TOPLEFT", PAD, -22)
  p.nameText:SetWidth(W - PAD * 2)
  p.nameText:SetJustifyH("LEFT")

  p.subText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.subText:SetPoint("TOPLEFT", PAD, -37)
  p.subText:SetWidth(W - PAD * 2)
  p.subText:SetJustifyH("LEFT")
  p.subText:SetTextColor(0.68, 0.71, 0.76)

  p.div1 = makeDivider(p)
  p.div1:SetPoint("TOPLEFT", PAD, -54)
  p.div1:SetPoint("TOPRIGHT", -PAD, -54)

  local tw = math.floor((W - PAD * 2 - 8) / 3)
  p.tiles = {
    makeTile(p, PAD, -62, tw, 44),
    makeTile(p, PAD + tw + 4, -62, tw, 44),
    makeTile(p, PAD + (tw + 4) * 2, -62, tw, 44),
  }
  p.tiles[1].lbl:SetText("Gear Score")
  p.tiles[2].lbl:SetText("Grade")
  p.tiles[3].lbl:SetText("Avg ilvl")

  p.metaText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.metaText:SetPoint("TOPLEFT", PAD, -114)
  p.metaText:SetWidth(W - PAD * 2)
  p.metaText:SetJustifyH("LEFT")
  p.metaText:SetSpacing(2)

  p.div2 = makeDivider(p)
  p.statsHdr = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.statsHdr:SetText(C.GOLD .. "GEAR STATS|r")
  p.statsSub = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.statsSub:SetText(C.GREY .. "equipped items|r")

  p.statRows = {}
  local colW = math.floor((W - PAD * 2 - 6) / 2)
  for i = 1, 8 do
    local l = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    l:SetWidth(colW)
    l:SetJustifyH("LEFT")
    local r = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r:SetWidth(colW)
    r:SetJustifyH("LEFT")
    p.statRows[i] = { l = l, r = r }
  end

  p.emptyStats = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.emptyStats:SetWidth(W - PAD * 2)
  p.emptyStats:SetJustifyH("LEFT")
  p.emptyStats:SetTextColor(0.60, 0.63, 0.68)

  p.div3 = makeDivider(p)
  p.cmpText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.cmpText:SetWidth(W - PAD * 2)
  p.cmpText:SetJustifyH("LEFT")
  p.cmpText:SetTextColor(0.68, 0.71, 0.76)

  INSPECT.panel = p
  return p
end

local function orderedInspectStats(a)
  local want = CLASS_STATS[a.classFile] or {}
  local primary, other = {}, {}
  for _, k in ipairs(STAT_ORDER) do
    local v = a.totals[k]
    if v and v ~= 0 and k ~= "Armor" then
      local entry = { text = (want[k] and C.GREEN or C.GREY) .. fmtVal(v) .. " " .. k .. "|r" }
      if want[k] then primary[#primary + 1] = entry else other[#other + 1] = entry end
    end
  end
  for _, e in ipairs(other) do primary[#primary + 1] = e end
  if a.totals.Armor and a.totals.Armor > 0 then
    primary[#primary + 1] = { text = C.WHITE .. string.format("%d", math.floor(a.totals.Armor + 0.5)) .. " Armor|r" }
  end
  if a.mhDps and a.mhDps > 0 then
    primary[#primary + 1] = { text = C.GOLD .. string.format("%.1f", a.mhDps) .. " MH DPS|r" }
  end
  if a.rangedDps and a.rangedDps > 0 then
    primary[#primary + 1] = { text = C.GOLD .. string.format("%.1f", a.rangedDps) .. " Rng DPS|r" }
  end
  return primary
end

function INSPECT.render(a)
  local p = INSPECT.panel
  if not p then return end
  local PAD = 12
  local cHex = CLASS_HEX[a.classFile] or "ffffff"
  p.nameText:SetText("|cff" .. cHex .. a.name .. "|r")
  local lvStr = a.levelUnknown and "Lv ??" or ("Lv " .. a.level)
  p.subText:SetText(lvStr .. " " .. a.className .. (a.guild and ("  -  <" .. a.guild .. ">") or ""))

  local g = a.grade
  local r, gr, b = inspectColor(g.color)
  p.tiles[1].val:SetText(a.filled > 0 and tostring(a.gearScore or 0) or "-")
  p.tiles[1].val:SetTextColor(r, gr, b)
  p.tiles[1].tip = "Gear Score: " .. (a.gearScore or 0) .. "\nWeighted sum of equipped item levels and quality."

  p.tiles[2].val:SetText(a.filled > 0 and g.letter or "-")
  p.tiles[2].val:SetTextColor(r, gr, b)
  p.tiles[2].tip = g.verdict .. "\nScore: " .. g.score .. "/100 (" .. g.detail .. ")"

  local ilvlCol = a.avgIlvl and (a.avgIlvl >= a.level - 4 and "green" or "gold") or "grey"
  local ir, ig, ib = inspectColor(ilvlCol)
  p.tiles[3].val:SetText(a.avgIlvl and tostring(a.avgIlvl) or "-")
  p.tiles[3].val:SetTextColor(ir, ig, ib)
  local qMix = qualityMix(a.qualities)
  p.tiles[3].tip = "Average equipped item level" .. (qMix ~= "" and ("\n" .. qMix) or "")

  local meta = {}
  if a.filled == 0 then
    meta[#meta + 1] = C.GREY .. "Waiting for inspect data...|r"
  else
    meta[#meta + 1] = C.WHITE .. a.filled .. "/" .. a.slotCap .. " slots|r" .. (a.twoHand and (C.GREY .. " (2H)|r") or "") ..
      (qMix ~= "" and ("  -  " .. qMix) or "")
    if a.level >= ENCHANT_MIN_LEVEL and a.enchantTotal > 0 then
      local ec = a.unenchanted == 0 and C.GREEN or C.ORANGE
      meta[#meta + 1] = C.GREY .. "Enchants:|r " .. ec .. a.enchanted .. "/" .. a.enchantTotal .. "|r"
    end
    if g.detail and g.detail ~= "no major gaps" then
      meta[#meta + 1] = C.GREY .. "Notes:|r " .. C.ORANGE .. g.detail .. "|r"
    end
    if a.pending > 0 then
      meta[#meta + 1] = C.ORANGE .. "Loading " .. a.pending .. " item" .. (a.pending == 1 and "" or "s") .. "...|r"
    end
  end
  p.metaText:SetText(table.concat(meta, "\n"))
  local metaH = math.max(16, safe(p.metaText.GetStringHeight, p.metaText) or (#meta * 14))
  local y = 114 + metaH + 8

  p.div2:ClearAllPoints()
  p.div2:SetPoint("TOPLEFT", PAD, -y)
  p.div2:SetPoint("TOPRIGHT", -PAD, -y)
  y = y + 8

  p.statsHdr:ClearAllPoints()
  p.statsHdr:SetPoint("TOPLEFT", PAD, -y)
  p.statsSub:ClearAllPoints()
  p.statsSub:SetPoint("TOPRIGHT", -PAD, -y)
  y = y + 16

  local stats = orderedInspectStats(a)
  local colW = math.floor((240 - PAD * 2 - 6) / 2)
  if #stats == 0 then
    for i = 1, #p.statRows do p.statRows[i].l:Hide(); p.statRows[i].r:Hide() end
    p.emptyStats:ClearAllPoints()
    p.emptyStats:SetPoint("TOPLEFT", PAD, -y)
    p.emptyStats:SetText(a.filled == 0 and "Inspecting..." or "No bonus stats on equipped gear.")
    p.emptyStats:Show()
    y = y + 16
  else
    p.emptyStats:Hide()
    local rowsNeeded = math.min(#p.statRows, math.ceil(#stats / 2))
    for i = 1, #p.statRows do
      local row = p.statRows[i]
      if i <= rowsNeeded then
        local leftItem = stats[(i - 1) * 2 + 1]
        local rightItem = stats[(i - 1) * 2 + 2]
        row.l:ClearAllPoints()
        row.l:SetPoint("TOPLEFT", PAD, -y)
        row.l:SetText(leftItem and leftItem.text or "")
        row.l:Show()
        if rightItem then
          row.r:ClearAllPoints()
          row.r:SetPoint("TOPLEFT", PAD + colW + 6, -y)
          row.r:SetText(rightItem.text)
          row.r:Show()
        else
          row.r:Hide()
        end
        y = y + 15
      else
        row.l:Hide()
        row.r:Hide()
      end
    end
  end

  local me = cache or analyse()
  if me and me.gearScore and a.filled > 0 then
    y = y + 6
    p.div3:ClearAllPoints()
    p.div3:SetPoint("TOPLEFT", PAD, -y)
    p.div3:SetPoint("TOPRIGHT", -PAD, -y)
    p.div3:Show()
    y = y + 8
    local diff = (a.gearScore or 0) - me.gearScore
    local dCol = diff > 0 and C.GREEN or diff < 0 and C.ORANGE or C.GREY
    local dStr = (diff > 0 and "+" or "") .. diff .. " GS"
    p.cmpText:ClearAllPoints()
    p.cmpText:SetPoint("TOPLEFT", PAD, -y)
    p.cmpText:SetText("You: " .. C.WHITE .. me.gearScore .. "|r  (" .. dCol .. dStr .. "|r)")
    p.cmpText:Show()
    y = y + 16
  else
    p.div3:Hide()
    p.cmpText:Hide()
  end

  p:SetHeight(math.max(180, y + 10))
  p:Show()
end

function INSPECT.update(unit, expectedGuid)
  if not (InspectFrame and safe(InspectFrame.IsShown, InspectFrame)) then return end
  unit = unit or InspectFrame.unit or INSPECT.unit or "target"
  if not isFriendlyPlayer(unit) then
    if INSPECT.panel then INSPECT.panel:Hide() end
    return
  end
  local guid = safe(UnitGUID, unit)
  if expectedGuid and guid and guid ~= expectedGuid then return end
  INSPECT.unit, INSPECT.guid = unit, guid
  INSPECT.buildPanel(InspectFrame)
  local a = INSPECT.analyse(unit)
  INSPECT.last = a
  INSPECT.pending = a.pending
  INSPECT.render(a)
end

function INSPECT.attach()
  if INSPECT.attached or not InspectFrame then return end
  INSPECT.attached = true
  INSPECT.buildPanel(InspectFrame)
  if InspectFrame.HookScript then
    InspectFrame:HookScript("OnShow", function() INSPECT.update(InspectFrame.unit) end)
    InspectFrame:HookScript("OnHide", function()
      INSPECT.pending, INSPECT.unit, INSPECT.guid = 0, nil, nil
      if INSPECT.panel then INSPECT.panel:Hide() end
    end)
  end
  if hooksecurefunc and InspectFrame_Show then
    hooksecurefunc("InspectFrame_Show", function(unit) INSPECT.update(unit) end)
  end
end

INSPECT.attach()

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "UPDATE_INVENTORY_DURABILITY", "BAG_UPDATE_DELAYED",
  "GET_ITEM_INFO_RECEIVED", "MERCHANT_SHOW", "PLAYER_LEVEL_UP", "ADDON_LOADED", "INSPECT_READY" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == "Blizzard_InspectUI" then INSPECT.attach() end
    return
  end
  if event == "INSPECT_READY" then
    INSPECT.attach()
    INSPECT.update(nil, arg1)
    return
  end
  if event == "MERCHANT_SHOW" then
    -- Real repair total straight from the vendor; remembered for the tab and the website
    if safe(CanMerchantRepair) then
      local cost = safe(GetRepairAllCost)
      if tonumber(cost) then
        local store = ns.charStore()
        store.gear = store.gear or {}
        store.gear.merchantRepair = { cost = tonumber(cost), t = safe(time) }
      end
    end
  end
  if event == "GET_ITEM_INFO_RECEIVED" and INSPECT.panel and safe(INSPECT.panel.IsShown, INSPECT.panel) and INSPECT.pending > 0 then
    INSPECT.update(INSPECT.unit, INSPECT.guid)
  end
  dirty = true
  if ns.RefreshIfShowing then ns.RefreshIfShowing("gear") end
end)
