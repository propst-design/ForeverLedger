-- Forever Ledger module: Towns & Services
-- Shows available services, vendors, trainers, repair NPCs, flight masters, innkeepers,
-- bankers, auctioneers, stable masters, barbers/transmogrifiers, mailboxes, and forges/anvils
-- in any settlement, town, or zone across WoW: Forever.
--
-- Hybrid data model:
--   1. Instant 0 ms load from bundled ServicesData.lua (generated from QuestieDB Forever DB, GPL-3.0).
--   2. Optional non-blocking live overlay from QuestieDB (_G.NpcDB) when installed, automatically
--      picking up newly added or corrected Forever NPCs without blocking login or rendering.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Services.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe
local UI = ns.UI
local ICONS = UI.ICONS

------------------------------------------------------------------------------
-- Bitmask constants (must match build-services.js)
------------------------------------------------------------------------------
local BIT = {
  VENDOR  = 1,
  REPAIR  = 2,
  TRAINER = 4,
  INN     = 8,
  FLIGHT  = 16,
  BANK    = 32,
  AH      = 64,
  STABLE  = 128,
  BG      = 256,
  GUILD   = 512,
  STYLE   = 1024,
  MAIL    = 2048,
  FORGE   = 4096,
}
local CORE_BITS = BIT.INN + BIT.FLIGHT + BIT.BANK + BIT.AH + BIT.STABLE + BIT.BG + BIT.GUILD + BIT.STYLE + BIT.MAIL
local OBJECT_BITS = BIT.MAIL + BIT.FORGE
ns.SVC_BITS = BIT

local floor = math.floor
local function hasBit(mask, b)
  if not mask or mask == 0 then return false end
  return floor(mask / b) % 2 == 1
end
local function hasAnyBit(mask, list)
  if not mask or mask == 0 then return false end
  for i = 1, #list do
    if floor(mask / list[i]) % 2 == 1 then return true end
  end
  return false
end

local CORE_LIST = { BIT.INN, BIT.FLIGHT, BIT.BANK, BIT.AH, BIT.STABLE, BIT.BG, BIT.GUILD, BIT.STYLE, BIT.MAIL }
local OBJ_LIST  = { BIT.MAIL, BIT.FORGE }

------------------------------------------------------------------------------
-- Icons (all verified Classic-era paths used across Forever Ledger)
------------------------------------------------------------------------------
local CLASS_ICONS = {
  warrior = "Interface\\Icons\\INV_Sword_27",
  paladin = "Interface\\Icons\\Spell_Holy_HolyBolt",
  hunter  = "Interface\\Icons\\INV_Weapon_Bow_07",
  rogue   = "Interface\\Icons\\INV_ThrowingKnife_04",
  priest  = "Interface\\Icons\\INV_Staff_30",
  shaman  = "Interface\\Icons\\Spell_Nature_BloodLust",
  mage    = "Interface\\Icons\\INV_Staff_13",
  warlock = "Interface\\Icons\\Spell_Nature_FaerieFire",
  druid   = "Interface\\Icons\\Ability_Druid_Maul",
}
local ICON_FLIGHT = ICONS.map
local ICON_INN    = ICONS.sleep
local ICON_BANK   = ICONS.coin
local ICON_AH     = ICONS.coin
local ICON_REPAIR = ICONS.repair
local ICON_VENDOR = ICONS.bag
local ICON_MAIL   = ICONS.note
local ICON_FORGE  = ICONS.blacksmithing
local ICON_STABLE = ICONS.skinning
local ICON_STYLE  = ICONS.star
local ICON_BG     = "Interface\\Icons\\INV_Sword_27"
local ICON_GUILD  = ICONS.star
local ICON_TRAIN  = ICONS.book

local KNOWN_PROFS = {
  "alchemy", "blacksmithing", "enchanting", "engineering", "herbalism",
  "leatherworking", "mining", "skinning", "tailoring", "cooking", "fishing", "first aid",
}
local PROF_MATCH = {
  alchemy        = { "alchem" },
  blacksmithing  = { "blacksmith", "smith", "armorsmith", "weaponsmith", "weapon crafter", "armor crafter" },
  enchanting     = { "enchant" },
  engineering    = { "engineer" },
  herbalism      = { "herbalis" },
  leatherworking = { "leatherwork" },
  mining         = { "mining", "miner" },
  skinning       = { "skinning", "skinner" },
  tailoring      = { "tailor" },
  cooking        = { "cooking", "cook", "chef" },
  fishing        = { "fishing", "fisher" },
  ["first aid"]  = { "first aid", "surgeon", "doctor", "medic" },
}
local PROF_TAG = {
  alchemy = "ALCHEMY", blacksmithing = "BLACKSMITH", enchanting = "ENCHANTING",
  engineering = "ENGINEERING", herbalism = "HERBALISM", leatherworking = "LEATHERWORK",
  mining = "MINING", skinning = "SKINNING", tailoring = "TAILORING",
  cooking = "COOKING", fishing = "FISHING", ["first aid"] = "FIRST AID",
}

local function matchClassInTitle(subLower)
  if not subLower or subLower == "" then return nil end
  if subLower:find("pet trainer", 1, true) then return "hunter" end
  if subLower:find("demon trainer", 1, true) then return "warlock" end
  if subLower:find("portal trainer", 1, true) then return "mage" end
  for cls in pairs(CLASS_ICONS) do
    if subLower:find(cls, 1, true) then return cls end
  end
  return nil
end

local function matchProfInTitle(subLower)
  if not subLower or subLower == "" then return nil end
  for _, prof in ipairs(KNOWN_PROFS) do
    local pats = PROF_MATCH[prof]
    for i = 1, #pats do
      if subLower:find(pats[i], 1, true) then return prof end
    end
  end
  return nil
end

local function entryIcon(e)
  local b = e.bits
  if hasBit(b, BIT.INN) then return ICON_INN end
  if hasBit(b, BIT.FLIGHT) then return ICON_FLIGHT end
  if hasBit(b, BIT.AH) then return ICON_AH end
  if hasBit(b, BIT.BANK) then return ICON_BANK end
  if hasBit(b, BIT.MAIL) then return ICON_MAIL end
  if hasBit(b, BIT.FORGE) then return ICON_FORGE end
  if hasBit(b, BIT.STABLE) then return ICON_STABLE end
  if hasBit(b, BIT.STYLE) then return ICON_STYLE end
  if hasBit(b, BIT.BG) then return ICON_BG end
  if hasBit(b, BIT.GUILD) then return ICON_GUILD end
  local sl = e.subLower
  if hasBit(b, BIT.TRAINER) then
    local cls = matchClassInTitle(sl)
    if cls then return CLASS_ICONS[cls] end
    local prof = matchProfInTitle(sl)
    if prof then return UI.ProfessionIcon(prof) end
    return ICON_TRAIN
  end
  if hasBit(b, BIT.REPAIR) then return ICON_REPAIR end
  if sl and sl ~= "" then
    if sl:find("food", 1, true) or sl:find("drink", 1, true) or sl:find("baker", 1, true)
      or sl:find("butcher", 1, true) or sl:find("bartender", 1, true) or sl:find("inn", 1, true) then
      return ICONS.cooking
    end
    if sl:find("reagent", 1, true) or sl:find("poison", 1, true) or sl:find("alchemy", 1, true) then
      return ICONS.alchemy
    end
    if sl:find("fish", 1, true) then return ICONS.fishing end
    if sl:find("herb", 1, true) or sl:find("flower", 1, true) then return ICONS.herbalism end
    if sl:find("tailor", 1, true) or sl:find("cloth", 1, true) then return ICONS.tailoring end
    if sl:find("leather", 1, true) then return ICONS.leatherworking end
    if sl:find("engineer", 1, true) then return ICONS.engineering end
    if sl:find("enchant", 1, true) then return ICONS.enchanting end
    if sl:find("mining", 1, true) or sl:find("ore", 1, true) then return ICONS.mining end
  end
  return ICON_VENDOR
end

------------------------------------------------------------------------------
-- Runtime index (built lazily from ns.SERVICES_DATA + optional live QuestieDB)
------------------------------------------------------------------------------
local indexBuilt = false
local zonesByArea = {}   -- [areaId] = zoneRec
local zoneByMap = {}     -- [uiMapID] = zoneRec
local zoneByName = {}    -- [lowerName] = zoneRec
local zoneOrder = {}     -- ordered list of zoneRec
local groups = {}        -- ordered group names
local liveOverlayState = "idle" -- "idle" | "scanning" | "done"
local liveAddedCount = 0

local function buildSearchKey(name, sub, bits, hubName, zoneName)
  local tags = {}
  if hasBit(bits, BIT.INN) then tags[#tags + 1] = "innkeeper inn hearth" end
  if hasBit(bits, BIT.FLIGHT) then tags[#tags + 1] = "flight master taxi fly" end
  if hasBit(bits, BIT.BANK) then tags[#tags + 1] = "bank banker vault" end
  if hasBit(bits, BIT.AH) then tags[#tags + 1] = "auctioneer auction house ah" end
  if hasBit(bits, BIT.STABLE) then tags[#tags + 1] = "stable master pet" end
  if hasBit(bits, BIT.TRAINER) then tags[#tags + 1] = "trainer train" end
  if hasBit(bits, BIT.REPAIR) then tags[#tags + 1] = "repair anvil smith" end
  if hasBit(bits, BIT.VENDOR) then tags[#tags + 1] = "vendor merchant buy sell" end
  if hasBit(bits, BIT.MAIL) then tags[#tags + 1] = "mailbox mail post" end
  if hasBit(bits, BIT.FORGE) then tags[#tags + 1] = "forge anvil smelt" end
  if hasBit(bits, BIT.BG) then tags[#tags + 1] = "battlemaster pvp battleground" end
  if hasBit(bits, BIT.GUILD) then tags[#tags + 1] = "guild master tabard" end
  if hasBit(bits, BIT.STYLE) then tags[#tags + 1] = "transmog transmogrifier barber" end
  return (name .. " " .. (sub or "") .. " " .. table.concat(tags, " ") .. " " .. (hubName or "") .. " " .. (zoneName or "")):lower()
end

local function matchHubForZone(z, x, y)
  if not (z and z.hubs and #z.hubs > 0 and x and y and (x > 0 or y > 0)) then return 0 end
  local best, bestD = 0, 1e9
  local unlimited = (z.group == "Capitals")
  for i = 1, #z.hubs do
    local h = z.hubs[i]
    local dx, dy = x - h[2], y - h[3]
    local d = math.sqrt(dx * dx + dy * dy)
    if (unlimited or d <= h[4]) and d < bestD then
      best, bestD = i, d
    end
  end
  return best
end

local function makeEntry(z, id, name, sub, bits, fac, x, y, hubIdx, live)
  local hName = (hubIdx and hubIdx > 0 and z.hubs[hubIdx]) and z.hubs[hubIdx][1] or nil
  return {
    id = id,
    name = name,
    sub = sub or "",
    subLower = (sub or ""):lower(),
    bits = bits or 0,
    fac = fac or "N",
    x = x or 0,
    y = y or 0,
    hubIdx = hubIdx or 0,
    hubName = hName,
    zone = z,
    live = live and true or false,
    search = buildSearchKey(name, sub, bits, hName, z.name),
  }
end

local function addDiscoveredEntries()
  local saved = ForeverLedgerDB and ForeverLedgerDB.discoveredServices
  if type(saved) ~= "table" then return end
  for areaId, list in pairs(saved) do
    local z = zonesByArea[areaId]
    if z and type(list) == "table" then
      for npcId, rec in pairs(list) do
        if type(rec) == "table" and rec.name and (rec.bits or 0) > 0 then
          local existing = z.byNpcId[npcId]
          if existing then
            -- Merge any newly discovered service bits (e.g. a Forever NPC promoted to trainer)
            local merged = existing.bits
            for _, b in pairs(BIT) do
              if hasBit(rec.bits, b) and not hasBit(merged, b) then merged = merged + b end
            end
            if merged ~= existing.bits then
              existing.bits = merged
              existing.search = buildSearchKey(existing.name, existing.sub, existing.bits, existing.hubName, z.name)
            end
          else
            local hubIdx = matchHubForZone(z, rec.x, rec.y)
            local e = makeEntry(z, npcId, rec.name, rec.sub or "", rec.bits, rec.fac or "N", rec.x or 0, rec.y or 0, hubIdx, true)
            z.entries[#z.entries + 1] = e
            z.byNpcId[npcId] = e
          end
        end
      end
    end
  end
end

local function ensureIndex()
  if indexBuilt then return end
  indexBuilt = true
  local raw = ns.SERVICES_DATA
  if not raw or not raw.zones then return end
  groups = raw.groups or { "Forever", "Capitals", "Kalimdor", "Eastern Kingdoms" }
  for _, areaId in ipairs(raw.zoneOrder or {}) do
    local rz = raw.zones[areaId]
    if rz then
      local z = {
        areaId = areaId,
        name = rz.name,
        nameLower = rz.name:lower(),
        map = rz.map or 0,
        group = rz.group or "Other",
        hubs = rz.hubs or {},
        entries = {},
        byNpcId = {},
      }
      for _, row in ipairs(rz.list or {}) do
        local e = makeEntry(z, row[1], row[2], row[3], row[4], row[5], row[6], row[7], row[8], false)
        z.entries[#z.entries + 1] = e
        if row[1] and row[1] > 0 then z.byNpcId[row[1]] = e end
      end
      zonesByArea[areaId] = z
      if z.map > 0 then zoneByMap[z.map] = z end
      zoneByName[z.nameLower] = z
      zoneOrder[#zoneOrder + 1] = z
    end
  end
  addDiscoveredEntries()
end

------------------------------------------------------------------------------
-- Optional non-blocking live QuestieDB overlay
-- Runs lazily on first open when _G.NpcDB is available; adds any service NPCs
-- added/corrected in QuestieDB since ServicesData.lua was generated.
------------------------------------------------------------------------------
local function questieNpcBits(flags, name, sub)
  local bits = 0
  if flags and flags > 0 then
    if hasBit(flags, 4) then bits = bits + BIT.VENDOR end
    if hasBit(flags, 16384) then bits = bits + BIT.REPAIR end
    if hasBit(flags, 16) then bits = bits + BIT.TRAINER end
    if hasBit(flags, 128) then bits = bits + BIT.INN end
    if hasBit(flags, 8) then bits = bits + BIT.FLIGHT end
    if hasBit(flags, 256) then bits = bits + BIT.BANK end
    if hasBit(flags, 4096) then bits = bits + BIT.AH end
    if hasBit(flags, 8192) then bits = bits + BIT.STABLE end
    if hasBit(flags, 2048) then bits = bits + BIT.BG end
    if hasBit(flags, 512) or hasBit(flags, 1024) then bits = bits + BIT.GUILD end
    if hasBit(flags, 33554432) or hasBit(flags, 536870912) then bits = bits + BIT.STYLE end
  end
  local sl = type(sub) == "string" and sub:lower() or ""
  if sl ~= "" then
    if sl:find("innkeeper", 1, true) and not hasBit(bits, BIT.INN) then bits = bits + BIT.INN end
    if sl:find("stable master", 1, true) and not hasBit(bits, BIT.STABLE) then bits = bits + BIT.STABLE end
    if sl:find("banker", 1, true) and not hasBit(bits, BIT.BANK) then bits = bits + BIT.BANK end
    if sl:find("auctioneer", 1, true) and not hasBit(bits, BIT.AH) then bits = bits + BIT.AH end
    if (sl:find("flight master", 1, true) or sl:find("wind rider master", 1, true) or sl:find("gryphon master", 1, true)
        or sl:find("bat handler", 1, true) or sl:find("hippogryph master", 1, true)) and not hasBit(bits, BIT.FLIGHT) then
      bits = bits + BIT.FLIGHT
    end
    if (sl:find("transmogrifier", 1, true) or sl:find("barber", 1, true)) and not hasBit(bits, BIT.STYLE) then
      bits = bits + BIT.STYLE
    end
    if (sl:find("trainer", 1, true) or sl:find("weapon master", 1, true)) and not hasBit(bits, BIT.TRAINER) then
      bits = bits + BIT.TRAINER
    end
    if sl:find("repair", 1, true) and not hasBit(bits, BIT.REPAIR) then bits = bits + BIT.REPAIR end
  end
  if bits == 0 and type(name) == "string" and name:sub(1, 10):lower() == "innkeeper " then
    bits = BIT.INN
  end
  return bits
end

local function isJunkNpcName(name)
  if type(name) ~= "string" or name == "" then return true end
  local l = name:lower()
  return l:find("[dnd]", 1, true) ~= nil or l:find("[dnt]", 1, true) ~= nil
    or l:find("waypoint", 1, true) ~= nil or l:find("spawn point", 1, true) ~= nil
    or l:find("programmer", 1, true) ~= nil or l:find("kill credit", 1, true) ~= nil
end

local function startLiveQuestieOverlay()
  if liveOverlayState ~= "idle" then return end
  local NpcDB = rawget(_G, "NpcDB")
  if type(NpcDB) ~= "table" or type(NpcDB.GetAllIds) ~= "function" then
    liveOverlayState = "done"
    return
  end
  local ids = safe(NpcDB.GetAllIds)
  if type(ids) ~= "table" or #ids == 0 then
    liveOverlayState = "done"
    return
  end
  liveOverlayState = "scanning"
  local idx, total = 1, #ids
  local BATCH = 350

  local function step()
    if InCombatLockdown and safe(InCombatLockdown) then
      if C_Timer and C_Timer.After then C_Timer.After(1.0, step) end
      return
    end
    local limit = math.min(total, idx + BATCH - 1)
    for i = idx, limit do
      local id = ids[i]
      local flags = safe(NpcDB.npcFlags, id) or 0
      local sub = safe(NpcDB.subName, id)
      if flags >= 4 or (type(sub) == "string" and sub ~= "") then
        local name = safe(NpcDB.name, id)
        if not isJunkNpcName(name) then
          local bits = questieNpcBits(flags, name, sub)
          if bits > 0 then
            local spawns = safe(NpcDB.spawns, id)
            if type(spawns) == "table" then
              local rawFac = safe(NpcDB.friendlyToFaction, id)
              local fac = rawFac == "A" and "A" or rawFac == "H" and "H" or rawFac == "AH" and "B" or "N"
              for areaId, pts in pairs(spawns) do
                local z = zonesByArea[areaId]
                if z and not z.byNpcId[id] and type(pts) == "table" and pts[1] then
                  local p = pts[1]
                  local x = type(p) == "table" and tonumber(p[1]) or 0
                  local y = type(p) == "table" and tonumber(p[2]) or 0
                  if x > 0 or y > 0 then
                    x = floor(x * 10 + 0.5) / 10
                    y = floor(y * 10 + 0.5) / 10
                    local hubIdx = matchHubForZone(z, x, y)
                    local e = makeEntry(z, id, name, sub or "", bits, fac, x, y, hubIdx, true)
                    z.entries[#z.entries + 1] = e
                    z.byNpcId[id] = e
                    liveAddedCount = liveAddedCount + 1
                  end
                end
              end
            end
          end
        end
      end
    end
    idx = limit + 1
    if idx <= total then
      if C_Timer and C_Timer.After then
        C_Timer.After(0.02, step)
      else
        step()
      end
    else
      liveOverlayState = "done"
      if liveAddedCount > 0 then
        for _, z in ipairs(zoneOrder) do
          table.sort(z.entries, function(a, b) return a.name < b.name end)
        end
        ns.RefreshIfShowing("services")
      end
    end
  end

  if C_Timer and C_Timer.After then
    C_Timer.After(0.05, step)
  else
    step()
  end
end

------------------------------------------------------------------------------
-- State & player context
------------------------------------------------------------------------------
local state = {
  areaId = nil,        -- selected zone areaId (nil = auto follow player)
  hubIdx = 0,          -- 0 = all in zone, >0 = specific settlement/district
  followHere = true,   -- auto-track current zone when player moves
  browsingZones = false,
  cat = "all",         -- "all" | "core" | "trainers" | "repair" | "vendors" | "objects"
  query = "",
  showEnemy = false,   -- toggle in footer: friendly+neutral vs all factions
}

local function playerFactionCode(snap)
  local f = (snap and snap.faction) or safe(UnitFactionGroup, "player")
  if f == "Alliance" then return "A" end
  if f == "Horde" then return "H" end
  return nil
end

local function isFriendlyEntry(e, myFac)
  if state.showEnemy or not myFac then return true end
  return e.fac == "B" or e.fac == "N" or e.fac == myFac
end

local function playerProfSet(snap)
  local set = {}
  local function mark(rawName)
    if type(rawName) ~= "string" or rawName == "" then return end
    local lo = rawName:lower()
    if PROF_MATCH[lo] then set[lo] = true; return end
    for _, prof in ipairs(KNOWN_PROFS) do
      if lo:find(prof, 1, true) then set[prof] = true; return end
    end
  end
  for _, sk in ipairs((snap and snap.skills) or {}) do
    if type(sk) == "table" then mark(sk.n) end
  end
  -- Live fallback if snapshot hasn't refreshed after learning a new profession
  if C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
    local n = safe(C_SkillInfo.GetNumSkillLines) or 0
    for i = 1, n do
      local info = safe(C_SkillInfo.GetSkillLineInfo, i)
      if type(info) == "table" and not info.isHeader and info.name then mark(info.name) end
    end
  end
  return set
end

local function playerClassLower(snap)
  local c = (snap and snap.classFile) or (snap and snap.class) or select(2, safe(UnitClass, "player"))
  return type(c) == "string" and c:lower() or ""
end

local function detectHere(snap)
  ensureIndex()
  local mapID = C_Map and C_Map.GetBestMapForUnit and safe(C_Map.GetBestMapForUnit, "player")
  local z = mapID and zoneByMap[mapID] or nil
  if not z then
    local zt = safe(GetRealZoneText) or (snap and snap.zone) or ""
    if type(zt) == "string" and zt ~= "" then
      z = zoneByName[zt:lower()]
    end
  end
  if not z then return nil, 0, nil, nil end

  -- Try matching current subzone name against the zone's settlements/districts
  local sub = safe(GetSubZoneText) or (snap and snap.subzone) or ""
  local hubIdx = 0
  if type(sub) == "string" and sub ~= "" then
    local sl = sub:lower()
    for i, h in ipairs(z.hubs) do
      local hl = h[1]:lower()
      if sl == hl or hl:find(sl, 1, true) or sl:find(hl, 1, true) then
        hubIdx = i
        break
      end
    end
  end
  -- Fallback: player coordinates on current map
  local px, py
  if mapID and C_Map and C_Map.GetPlayerMapPosition then
    local pos = safe(C_Map.GetPlayerMapPosition, mapID, "player")
    if pos and pos.GetXY then
      local x, y = safe(pos.GetXY, pos)
      if type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then
        px, py = x * 100, y * 100
        if hubIdx == 0 then hubIdx = matchHubForZone(z, px, py) end
      end
    end
  end
  return z, hubIdx, px, py
end

------------------------------------------------------------------------------
-- Map pin / waypoint helper (zero combat taint)
------------------------------------------------------------------------------
local function pinEntry(e)
  local z = e.zone
  if not z then return end
  local where = e.hubName and (e.hubName .. ", " .. z.name) or z.name
  local coordStr = (e.x > 0 or e.y > 0) and string.format("(%.1f, %.1f)", e.x, e.y) or ""
  local pinned = false
  if z.map > 0 and (e.x > 0 or e.y > 0) then
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
      local pt = safe(UiMapPoint.CreateFromCoordinates, z.map, e.x / 100, e.y / 100)
      if pt then
        local ok = pcall(C_Map.SetUserWaypoint, pt)
        if ok then
          pinned = true
          if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            safe(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
          end
        end
      end
    end
    local tt = rawget(_G, "TomTom")
    if type(tt) == "table" and type(tt.AddWaypoint) == "function" then
      safe(tt.AddWaypoint, tt, z.map, e.x / 100, e.y / 100, {
        title = e.name .. (e.sub ~= "" and (" <" .. e.sub .. ">") or ""),
        persistent = false, minimap = true, world = true,
      })
      pinned = true
    end
  end
  local label = e.name .. (e.sub ~= "" and (" <" .. e.sub .. ">") or "")
  if pinned then
    ns.say("Pinned " .. C.GOLD .. label .. "|r — " .. where .. " " .. C.BLUE .. coordStr .. "|r")
  else
    ns.say(C.GOLD .. label .. "|r — " .. where .. " " .. C.BLUE .. coordStr .. "|r")
  end
  if UI and UI.PlaySound then UI.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
end

------------------------------------------------------------------------------
-- Classification, tags, sorting, and filtering
------------------------------------------------------------------------------
local function isQuartermaster(e)
  local sl, nl = e.subLower, e.name:lower()
  return sl:find("quartermaster", 1, true) ~= nil
    or nl:find("quartermaster", 1, true) ~= nil
    or sl:find("supply officer", 1, true) ~= nil
    or sl:find("argent dawn", 1, true) ~= nil
    or sl:find("thorium brotherhood", 1, true) ~= nil
    or sl:find("timbermaw", 1, true) ~= nil
    or sl:find("commerce authority", 1, true) ~= nil
    or sl:find("supply and logistics", 1, true) ~= nil
end

local function primaryRole(e, myClass, myProfs)
  local b = e.bits
  if hasBit(b, BIT.INN) then return "INN", "gold", 10 end
  if hasBit(b, BIT.FLIGHT) then return "FLIGHT", "blue", 11 end
  if hasBit(b, BIT.BANK) then return "BANK", "gold", 12 end
  if hasBit(b, BIT.AH) then return "AUCTION", "gold", 13 end
  if hasBit(b, BIT.MAIL) then return "MAIL", "blue", 14 end
  if hasBit(b, BIT.STABLE) then return "STABLE", "orange", 15 end
  if hasBit(b, BIT.STYLE) then
    local isTmog = e.subLower:find("transmog", 1, true) ~= nil
    return isTmog and "TRANSMOG" or "BARBER", "purple", 16
  end
  if hasBit(b, BIT.GUILD) then return "GUILD", "purple", 17 end
  if hasBit(b, BIT.BG) then return "PVP", "red", 18 end
  if hasBit(b, BIT.TRAINER) then
    local cls = matchClassInTitle(e.subLower)
    if cls and cls == myClass then return "YOUR CLASS", "green", 5 end
    local prof = matchProfInTitle(e.subLower)
    if prof and myProfs[prof] then return "YOUR PROF", "green", 6 end
    if cls then return "CLASS", "purple", 23 end
    if prof then return PROF_TAG[prof] or "PROFESSION", "blue", 25 end
    return "TRAINER", "purple", 26
  end
  if hasBit(b, BIT.REPAIR) then return "REPAIR", "orange", 30 end
  if hasBit(b, BIT.FORGE) then return "FORGE", "orange", 45 end
  if hasBit(b, BIT.VENDOR) then
    if isQuartermaster(e) then return "QUARTERMASTER", "purple", 33 end
    if e.subLower:find("reagent", 1, true) or e.subLower:find("poison", 1, true) then return "REAGENTS", "blue", 35 end
    if e.subLower:find("bags", 1, true) or e.subLower:find("sacks", 1, true) then return "BAGS", "blue", 36 end
    return "VENDOR", "grey", 40
  end
  return "SERVICE", "grey", 50
end

local function serviceSummaryList(bits)
  local out = {}
  if hasBit(bits, BIT.INN) then out[#out + 1] = "Innkeeper" end
  if hasBit(bits, BIT.FLIGHT) then out[#out + 1] = "Flight Master" end
  if hasBit(bits, BIT.BANK) then out[#out + 1] = "Banker" end
  if hasBit(bits, BIT.AH) then out[#out + 1] = "Auctioneer" end
  if hasBit(bits, BIT.STABLE) then out[#out + 1] = "Stable Master" end
  if hasBit(bits, BIT.TRAINER) then out[#out + 1] = "Trainer" end
  if hasBit(bits, BIT.REPAIR) then out[#out + 1] = "Repair" end
  if hasBit(bits, BIT.VENDOR) then out[#out + 1] = "Vendor" end
  if hasBit(bits, BIT.STYLE) then out[#out + 1] = "Barber / Transmog" end
  if hasBit(bits, BIT.GUILD) then out[#out + 1] = "Guild / Tabard" end
  if hasBit(bits, BIT.BG) then out[#out + 1] = "Battlemaster" end
  if hasBit(bits, BIT.MAIL) then out[#out + 1] = "Mailbox" end
  if hasBit(bits, BIT.FORGE) then out[#out + 1] = "Forge / Anvil" end
  return table.concat(out, ", ")
end

local function matchesCategory(e, cat)
  local b = e.bits
  if cat == "all" then return true end
  if cat == "core" then return hasAnyBit(b, CORE_LIST) end
  if cat == "trainers" then return hasBit(b, BIT.TRAINER) end
  if cat == "repair" then return hasBit(b, BIT.REPAIR) end
  if cat == "vendors" then return hasBit(b, BIT.VENDOR) end
  if cat == "objects" then return hasAnyBit(b, OBJ_LIST) end
  return true
end

local function facLabel(fac)
  if fac == "A" then return "Alliance" end
  if fac == "H" then return "Horde" end
  return "Neutral / Both"
end

local function summarizeServices(entries, myClass, myProfs)
  local s = {
    total = 0, inn = false, flight = false, bank = false, ah = false,
    mail = false, stable = false, style = false, forge = false,
    trainers = 0, myTrainers = 0, repair = 0, vendors = 0,
  }
  for _, e in ipairs(entries) do
    local b = e.bits
    s.total = s.total + 1
    if hasBit(b, BIT.INN) then s.inn = true end
    if hasBit(b, BIT.FLIGHT) then s.flight = true end
    if hasBit(b, BIT.BANK) then s.bank = true end
    if hasBit(b, BIT.AH) then s.ah = true end
    if hasBit(b, BIT.MAIL) then s.mail = true end
    if hasBit(b, BIT.STABLE) then s.stable = true end
    if hasBit(b, BIT.STYLE) then s.style = true end
    if hasBit(b, BIT.FORGE) then s.forge = true end
    if hasBit(b, BIT.REPAIR) then s.repair = s.repair + 1 end
    if hasBit(b, BIT.VENDOR) then s.vendors = s.vendors + 1 end
    if hasBit(b, BIT.TRAINER) then
      s.trainers = s.trainers + 1
      local cls = matchClassInTitle(e.subLower)
      local prof = matchProfInTitle(e.subLower)
      if (cls and cls == myClass) or (prof and myProfs[prof]) then
        s.myTrainers = s.myTrainers + 1
      end
    end
  end
  return s
end

------------------------------------------------------------------------------
-- Custom Obsidian & Gold top bar (created once per tab frame)
------------------------------------------------------------------------------
local function buildControlBar(frame)
  if frame.fl_svcBar then return frame.fl_svcBar end
  local T = UI.THEME
  local bar = CreateFrame("Frame", nil, frame)
  bar:SetSize(ns.CONTENT_WIDTH, 28)

  -- Right-side action buttons: [All Zones] and [Here]
  local zonesBtn = UI.MakeButton(bar, 82, 24, "All Zones", {
    tip = "Browse all 50 zones across Forever, Capitals, Kalimdor, and Eastern Kingdoms.",
    tipAnchor = "ANCHOR_TOP",
  })
  zonesBtn:SetPoint("RIGHT", 0, 0)
  zonesBtn:SetScript("OnClick", function()
    state.browsingZones = not state.browsingZones
    if state.browsingZones then state.query = ""; if bar.edit then bar.edit:SetText("") end end
    ns.RefreshIfShowing("services")
  end)
  bar.zonesBtn = zonesBtn

  local hereBtn = UI.MakeButton(bar, 56, 24, "Here", {
    tip = "Jump back to your current zone and settlement.",
    tipAnchor = "ANCHOR_TOP",
  })
  hereBtn:SetPoint("RIGHT", zonesBtn, "LEFT", -4, 0)
  hereBtn:SetScript("OnClick", function()
    state.followHere = true
    state.browsingZones = false
    state.areaId = nil
    state.hubIdx = 0
    state.query = ""
    if bar.edit then bar.edit:SetText("") end
    ns.RefreshIfShowing("services")
  end)
  bar.hereBtn = hereBtn

  -- Recessed Obsidian search input wrapper
  local wrap = CreateFrame("Frame", nil, bar, UI.TEMPLATE)
  wrap:SetPoint("LEFT", 0, 0)
  wrap:SetPoint("RIGHT", hereBtn, "LEFT", -6, 0)
  wrap:SetHeight(24)
  if wrap.SetBackdrop then
    wrap:SetBackdrop(UI.BACKDROP)
    wrap:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    wrap:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], 0.95)
  end

  local clearBtn = UI.MakeButton(wrap, 20, 18, "x", { tip = "Clear search", tipAnchor = "ANCHOR_TOP" })
  clearBtn:SetPoint("RIGHT", -3, 0)
  clearBtn:Hide()
  bar.clearBtn = clearBtn

  local eb = CreateFrame("EditBox", nil, wrap)
  eb:SetPoint("LEFT", 8, 0)
  eb:SetPoint("RIGHT", clearBtn, "LEFT", -4, 0)
  eb:SetHeight(20)
  eb:SetFontObject(GameFontHighlight)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(50)

  local ph = wrap:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ph:SetPoint("LEFT", 8, 0)
  ph:SetText("Search NPC, service, town, or zone (e.g. alchemy, bank, ratchet)...")
  ph:SetTextColor(0.48, 0.51, 0.57)
  bar.placeholder = ph

  local function syncQuery(txt)
    txt = txt or ""
    state.query = txt
    local trimmed = txt:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed ~= "" then
      ph:Hide(); clearBtn:Show(); state.browsingZones = false
    elseif txt ~= "" then
      ph:Hide(); clearBtn:Show()
    else
      ph:Show(); clearBtn:Hide()
    end
  end

  clearBtn:SetScript("OnClick", function()
    eb:SetText("")
    eb:ClearFocus()
    syncQuery("")
    ns.RefreshIfShowing("services")
  end)
  eb:SetScript("OnEditFocusGained", function()
    if wrap.SetBackdropBorderColor then
      wrap:SetBackdropBorderColor(T.borderGold[1], T.borderGold[2], T.borderGold[3], 1)
    end
  end)
  eb:SetScript("OnEditFocusLost", function()
    if wrap.SetBackdropBorderColor then
      wrap:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], 0.95)
    end
  end)
  eb:SetScript("OnTextChanged", function(self, userInput)
    if not userInput then return end
    syncQuery(self:GetText())
    ns.RefreshIfShowing("services")
  end)
  eb:SetScript("OnEnterPressed", function(self)
    syncQuery(self:GetText())
    self:ClearFocus()
    ns.RefreshIfShowing("services")
  end)
  eb:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)

  bar.edit = eb
  bar.syncQuery = syncQuery
  frame.fl_svcBar = bar
  return bar
end

------------------------------------------------------------------------------
-- Card helper
------------------------------------------------------------------------------
local function renderEntryCard(ui, e, myClass, myProfs, showZone)
  local tag, tagColor = primaryRole(e, myClass, myProfs)
  local subParts = {}
  if e.sub ~= "" then subParts[#subParts + 1] = "<" .. e.sub .. ">" end
  if showZone and e.zone then
    subParts[#subParts + 1] = e.hubName and (e.hubName .. ", " .. e.zone.name) or e.zone.name
  elseif state.hubIdx == 0 then
    subParts[#subParts + 1] = e.hubName or "Outposts / Road"
  end
  if state.showEnemy and (e.fac == "A" or e.fac == "H") then
    subParts[#subParts + 1] = e.fac == "A" and (C.BLUE .. "Alliance|r") or (C.RED .. "Horde|r")
  end
  local coord = (e.x > 0 or e.y > 0) and string.format("%.1f, %.1f", e.x, e.y) or ""
  local stripe = (tagColor == "grey") and nil or tagColor

  ui:Card({
    icon = entryIcon(e),
    stripe = stripe,
    title = e.name,
    sub = table.concat(subParts, "  -  "),
    tag = tag,
    tagColor = tagColor,
    right = coord,
    button = (e.x > 0 or e.y > 0) and {
      text = "Pin",
      tip = "Drop a map pin at " .. coord .. " and print location in chat.",
      onClick = function() pinEntry(e) end,
    } or nil,
    tooltip = function(tt)
      tt:AddLine(e.name, 0.93, 0.80, 0.40)
      if e.sub ~= "" then tt:AddLine("<" .. e.sub .. ">", 0.9, 0.9, 0.9) end
      tt:AddLine("Services: " .. serviceSummaryList(e.bits), 0.75, 0.85, 0.98)
      local loc = e.hubName and (e.hubName .. ", " .. e.zone.name) or e.zone.name
      if coord ~= "" then loc = loc .. " (" .. coord .. ")" end
      tt:AddLine("Location: " .. loc, 0.8, 0.8, 0.8)
      tt:AddLine("Faction: " .. facLabel(e.fac), 0.7, 0.7, 0.7)
      if e.live then tt:AddLine("Source: Live QuestieDB overlay", 0.35, 0.82, 0.45) end
    end,
  })
end

------------------------------------------------------------------------------
-- Render: Zone Browser (all 50 zones grouped by Forever / Capitals / Kalimdor / EK)
------------------------------------------------------------------------------
local function fitStat(s, maxLen)
  s = tostring(s or "")
  maxLen = maxLen or 16
  if #s <= maxLen then return s end
  return s:sub(1, maxLen - 2) .. ".."
end

local function renderZoneBrowser(ui, hereZone, myFac)
  local totalZones, totalEntries = #zoneOrder, 0
  for _, z in ipairs(zoneOrder) do
    for _, e in ipairs(z.entries) do
      if isFriendlyEntry(e, myFac) then totalEntries = totalEntries + 1 end
    end
  end
  ui:Stats({
    { label = "Zones & Cities", value = totalZones, color = "gold" },
    { label = "Services Indexed", value = totalEntries, color = "blue",
      tooltip = "NPCs and utility objects matching your current faction filter." },
    { label = "Your Location", value = hereZone and fitStat(hereZone.name, 15) or "Unknown", color = "green",
      tooltip = hereZone and ("Currently in " .. hereZone.name) or "Not in a mapped world zone." },
    { label = "Data Mode", value = liveOverlayState == "scanning" and "Syncing..." or (liveAddedCount > 0 and "Hybrid+" or "Ready"),
      color = liveAddedCount > 0 and "green" or "white",
      tooltip = "Instant bundled Forever DB" .. (liveAddedCount > 0 and (" + " .. liveAddedCount .. " live QuestieDB entries.") or ".") },
  })

  for _, gName in ipairs(groups) do
    local btns = {}
    for _, z in ipairs(zoneOrder) do
      if z.group == gName then
        local cnt = 0
        for _, e in ipairs(z.entries) do
          if isFriendlyEntry(e, myFac) then cnt = cnt + 1 end
        end
        local isHere = hereZone and hereZone.areaId == z.areaId
        local hubNames = {}
        for _, h in ipairs(z.hubs) do hubNames[#hubNames + 1] = h[1] end
        local tip = z.name .. " (" .. cnt .. " services)"
        if #hubNames > 0 then tip = tip .. "\nSettlements: " .. table.concat(hubNames, ", ") end
        if isHere then tip = tip .. "\nYou are here." end
        btns[#btns + 1] = {
          text = (isHere and "* " or "") .. z.name .. " (" .. cnt .. ")",
          color = isHere and "green" or (state.areaId == z.areaId and "gold" or nil),
          tip = tip,
          onClick = function()
            state.areaId = z.areaId
            state.hubIdx = 0
            state.followHere = false
            state.browsingZones = false
            ns.RefreshIfShowing("services")
          end,
        }
      end
    end
    if #btns > 0 then
      local heading = gName == "Forever" and "WoW: Forever Zones"
        or (gName == "Capitals" and "Capital Cities" or gName)
      ui:Header(heading, #btns .. " zones")
      ui:Buttons(btns, 3)
    end
  end
end

------------------------------------------------------------------------------
-- Render: Global search across all zones, towns, NPCs, and services
------------------------------------------------------------------------------
local function renderSearch(ui, q, hereZone, myFac, myClass, myProfs)
  local ql = q:lower()
  local matchedHubs = {}
  local hereMatches, otherMatches = {}, {}

  for _, z in ipairs(zoneOrder) do
    if z.nameLower:find(ql, 1, true) then
      matchedHubs[#matchedHubs + 1] = {
        text = z.name .. " (Zone)",
        color = (hereZone and hereZone.areaId == z.areaId) and "green" or "gold",
        tip = "Open " .. z.name,
        onClick = function()
          state.areaId = z.areaId; state.hubIdx = 0; state.followHere = false; state.query = ""
          ns.RefreshIfShowing("services")
        end,
      }
    end
    for i, h in ipairs(z.hubs) do
      if h[1]:lower():find(ql, 1, true) then
        matchedHubs[#matchedHubs + 1] = {
          text = h[1] .. " (" .. z.name .. ")",
          color = "gold",
          tip = "Open " .. h[1] .. " in " .. z.name,
          onClick = function()
            state.areaId = z.areaId; state.hubIdx = i; state.followHere = false; state.query = ""
            ns.RefreshIfShowing("services")
          end,
        }
      end
    end
    for _, e in ipairs(z.entries) do
      if isFriendlyEntry(e, myFac) and matchesCategory(e, state.cat) and e.search:find(ql, 1, true) then
        if hereZone and z.areaId == hereZone.areaId then
          hereMatches[#hereMatches + 1] = e
        else
          otherMatches[#otherMatches + 1] = e
        end
      end
    end
  end

  if #matchedHubs > 0 then
    local shown = {}
    for i = 1, math.min(#matchedHubs, 12) do shown[i] = matchedHubs[i] end
    ui:Header("Matching Towns & Zones", #matchedHubs .. " found")
    ui:Buttons(shown, 2)
  end

  local total = #hereMatches + #otherMatches
  if total == 0 and #matchedHubs == 0 then
    ui:Header("Search Results", "0 found")
    ui:Text("No towns, NPCs, or services matched \"" .. q .. "\". Try a town name (Ratchet, Rog'mar), profession (Alchemy, Mining), or service (Bank, Repair, Inn, Mail).", "small")
    return
  end

  local function sortByPriority(list)
    table.sort(list, function(a, b)
      local _, _, pa = primaryRole(a, myClass, myProfs)
      local _, _, pb = primaryRole(b, myClass, myProfs)
      if pa ~= pb then return pa < pb end
      return a.name < b.name
    end)
  end

  local MAX_CARDS = 60
  local shownCount = 0
  if #hereMatches > 0 then
    sortByPriority(hereMatches)
    ui:Header("In Your Current Zone (" .. hereZone.name .. ")", #hereMatches .. " found")
    for _, e in ipairs(hereMatches) do
      if shownCount >= MAX_CARDS then break end
      renderEntryCard(ui, e, myClass, myProfs, true)
      shownCount = shownCount + 1
    end
  end
  if #otherMatches > 0 and shownCount < MAX_CARDS then
    sortByPriority(otherMatches)
    ui:Header("Other Zones", #otherMatches .. " found")
    for _, e in ipairs(otherMatches) do
      if shownCount >= MAX_CARDS then break end
      renderEntryCard(ui, e, myClass, myProfs, true)
      shownCount = shownCount + 1
    end
  end
  if total > MAX_CARDS then
    ui:Text("Showing first " .. MAX_CARDS .. " of " .. total .. " matches. Type a more specific query or select a zone to narrow results.", "small")
  end
end

------------------------------------------------------------------------------
-- Transport hubs (Boats, Zeppelins, Trams, Portals) & Zone Adjacency for Nearest
------------------------------------------------------------------------------
-- { title, kind ("BOAT"|"ZEPPELIN"|"TRAM"|"PORTAL"), fac ("A"|"H"|"B"), x, y, destZone }
local ZONE_TRAVEL = {
  ["Zephras Isle"] = {
    { "Boat to Alterac Mountains (Dalaran Coast)", "BOAT", "A", 65.8, 83.8, "Alterac Mountains" },
    { "Zeppelin to Thunder Bluff, Mulgore", "ZEPPELIN", "H", 57.7, 81.0, "Mulgore" },
  },
  ["Riverglades"] = {
    { "Boat to Steamwheedle Port, Tanaris", "BOAT", "B", 80.6, 54.6, "Tanaris" },
  },
  ["Tanaris"] = {
    { "Boat to Powderfuse Port, Riverglades", "BOAT", "B", 68.6, 23.0, "Riverglades" },
  },
  ["Alterac Mountains"] = {
    { "Boat to Zephras Isle", "BOAT", "A", 12.8, 51.2, "Zephras Isle" },
    { "Portal to Stormwind City", "PORTAL", "A", 12.0, 56.2, "Stormwind City" },
  },
  ["Mulgore"] = {
    { "Zeppelin to Zephras Isle", "ZEPPELIN", "H", 34.3, 26.1, "Zephras Isle" },
  },
  ["Durotar"] = {
    { "Zeppelin to Brill / Undercity, Tirisfal", "ZEPPELIN", "H", 51.0, 13.9, "Tirisfal Glades" },
    { "Zeppelin to Grom'gol, Stranglethorn Vale", "ZEPPELIN", "H", 50.5, 12.7, "Stranglethorn Vale" },
  },
  ["Tirisfal Glades"] = {
    { "Zeppelin to Orgrimmar, Durotar", "ZEPPELIN", "H", 60.6, 58.9, "Durotar" },
    { "Zeppelin to Grom'gol, Stranglethorn Vale", "ZEPPELIN", "H", 61.9, 58.9, "Stranglethorn Vale" },
  },
  ["Stranglethorn Vale"] = {
    { "Boat to Ratchet, The Barrens", "BOAT", "B", 25.7, 73.1, "The Barrens" },
    { "Zeppelin to Orgrimmar, Durotar", "ZEPPELIN", "H", 31.5, 29.9, "Durotar" },
    { "Zeppelin to Undercity, Tirisfal Glades", "ZEPPELIN", "H", 31.3, 30.1, "Tirisfal Glades" },
  },
  ["The Barrens"] = {
    { "Boat to Booty Bay, Stranglethorn Vale", "BOAT", "B", 63.7, 38.6, "Stranglethorn Vale" },
  },
  ["Wetlands"] = {
    { "Boat to Auberdine, Darkshore", "BOAT", "A", 4.7, 57.3, "Darkshore" },
    { "Boat to Theramore Isle, Dustwallow Marsh", "BOAT", "A", 5.0, 63.5, "Dustwallow Marsh" },
  },
  ["Darkshore"] = {
    { "Boat to Menethil Harbor, Wetlands", "BOAT", "A", 32.4, 43.8, "Wetlands" },
    { "Boat to Rut'theran Village, Teldrassil", "BOAT", "A", 33.2, 40.1, "Teldrassil" },
  },
  ["Teldrassil"] = {
    { "Boat to Auberdine, Darkshore", "BOAT", "A", 54.9, 96.8, "Darkshore" },
    { "Portal to Darnassus", "PORTAL", "A", 55.9, 89.8, "Darnassus" },
  },
  ["Darnassus"] = {
    { "Portal to Rut'theran Village, Teldrassil", "PORTAL", "A", 30.3, 41.4, "Teldrassil" },
  },
  ["Dustwallow Marsh"] = {
    { "Boat to Menethil Harbor, Wetlands", "BOAT", "A", 71.6, 56.4, "Wetlands" },
  },
  ["Hillsbrad Foothills"] = {
    { "Boat to Auberdine / Menethil Harbor", "BOAT", "A", 50.7, 70.4, "Darkshore" },
  },
  ["Stormwind City"] = {
    { "Deeprun Tram to Ironforge", "TRAM", "A", 63.9, 8.2, "Ironforge" },
  },
  ["Ironforge"] = {
    { "Deeprun Tram to Stormwind City", "TRAM", "A", 76.5, 51.2, "Stormwind City" },
  },
}

-- Direct zone connections (land borders + cross-continent boats/zeppelins/trams)
local ZONE_ADJ = {
  ["Zephras Isle"]         = { "Alterac Mountains", "Mulgore", "Thunder Bluff" },
  ["Riverglades"]          = { "Badlands", "Redridge Mountains", "Tanaris" },
  ["Mount Hyjal"]          = { "Winterspring", "Felwood", "Azshara" },
  ["Shen'dralas"]          = { "Mulgore", "Desolace", "Feralas" },
  ["Orgrimmar"]            = { "Durotar", "Azshara" },
  ["Durotar"]              = { "Orgrimmar", "The Barrens", "Tirisfal Glades", "Stranglethorn Vale" },
  ["Mulgore"]              = { "Thunder Bluff", "The Barrens", "Shen'dralas", "Zephras Isle" },
  ["Thunder Bluff"]        = { "Mulgore", "Zephras Isle" },
  ["The Barrens"]          = { "Durotar", "Mulgore", "Ashenvale", "Stonetalon Mountains", "Dustwallow Marsh", "Thousand Needles", "Stranglethorn Vale" },
  ["Teldrassil"]           = { "Darnassus", "Darkshore" },
  ["Darnassus"]            = { "Teldrassil" },
  ["Darkshore"]            = { "Teldrassil", "Ashenvale", "Felwood", "Wetlands" },
  ["Ashenvale"]            = { "Darkshore", "The Barrens", "Stonetalon Mountains", "Felwood", "Azshara" },
  ["Stonetalon Mountains"] = { "Ashenvale", "The Barrens", "Desolace" },
  ["Desolace"]             = { "Stonetalon Mountains", "Feralas", "Shen'dralas" },
  ["Feralas"]              = { "Desolace", "Thousand Needles", "Shen'dralas" },
  ["Thousand Needles"]     = { "The Barrens", "Feralas", "Tanaris" },
  ["Dustwallow Marsh"]     = { "The Barrens", "Wetlands" },
  ["Tanaris"]              = { "Thousand Needles", "Un'Goro Crater", "Riverglades" },
  ["Un'Goro Crater"]       = { "Tanaris", "Silithus" },
  ["Silithus"]             = { "Un'Goro Crater" },
  ["Azshara"]              = { "Ashenvale", "Orgrimmar", "Mount Hyjal" },
  ["Felwood"]              = { "Ashenvale", "Darkshore", "Winterspring", "Moonglade", "Mount Hyjal" },
  ["Moonglade"]            = { "Felwood", "Winterspring" },
  ["Winterspring"]         = { "Felwood", "Moonglade", "Mount Hyjal" },
  ["Stormwind City"]       = { "Elwynn Forest", "Ironforge" },
  ["Elwynn Forest"]        = { "Stormwind City", "Westfall", "Duskwood", "Redridge Mountains" },
  ["Westfall"]             = { "Elwynn Forest", "Duskwood" },
  ["Duskwood"]             = { "Elwynn Forest", "Westfall", "Redridge Mountains", "Deadwind Pass", "Stranglethorn Vale" },
  ["Redridge Mountains"]   = { "Elwynn Forest", "Duskwood", "Burning Steppes", "Riverglades" },
  ["Deadwind Pass"]        = { "Duskwood", "Swamp of Sorrows" },
  ["Swamp of Sorrows"]     = { "Deadwind Pass", "Blasted Lands" },
  ["Blasted Lands"]        = { "Swamp of Sorrows" },
  ["Stranglethorn Vale"]   = { "Duskwood", "The Barrens", "Durotar", "Tirisfal Glades" },
  ["Burning Steppes"]      = { "Redridge Mountains", "Searing Gorge" },
  ["Searing Gorge"]        = { "Burning Steppes", "Badlands", "Loch Modan" },
  ["Badlands"]             = { "Searing Gorge", "Loch Modan", "Riverglades" },
  ["Loch Modan"]           = { "Dun Morogh", "Wetlands", "Badlands", "Searing Gorge" },
  ["Dun Morogh"]           = { "Ironforge", "Loch Modan", "Wetlands" },
  ["Ironforge"]            = { "Dun Morogh", "Stormwind City" },
  ["Wetlands"]             = { "Dun Morogh", "Loch Modan", "Arathi Highlands", "Darkshore", "Dustwallow Marsh" },
  ["Arathi Highlands"]     = { "Wetlands", "Hillsbrad Foothills" },
  ["Hillsbrad Foothills"]  = { "Arathi Highlands", "Silverpine Forest", "Alterac Mountains", "The Hinterlands", "Darkshore" },
  ["The Hinterlands"]      = { "Hillsbrad Foothills", "Western Plaguelands" },
  ["Alterac Mountains"]    = { "Hillsbrad Foothills", "Western Plaguelands", "Zephras Isle" },
  ["Silverpine Forest"]    = { "Tirisfal Glades", "Hillsbrad Foothills" },
  ["Tirisfal Glades"]      = { "Undercity", "Silverpine Forest", "Western Plaguelands", "Durotar", "Stranglethorn Vale" },
  ["Undercity"]            = { "Tirisfal Glades" },
  ["Western Plaguelands"]  = { "Tirisfal Glades", "Alterac Mountains", "The Hinterlands", "Eastern Plaguelands" },
  ["Eastern Plaguelands"]  = { "Western Plaguelands" },
}

local NEAREST_KINDS = {
  { id = "repair",  label = "Nearest Repair",   tip = "Find the closest Repair NPC to your current location." },
  { id = "mail",    label = "Nearest Mail",     tip = "Find the closest Mailbox." },
  { id = "bank",    label = "Nearest Bank/AH",  tip = "Find the closest Banker or Auctioneer." },
  { id = "flight",  label = "Nearest Flight",   tip = "Find the closest Flight Master." },
  { id = "class",   label = "My Class",         tip = "Find the closest trainer for your class." },
  { id = "prof",    label = "My Prof",          tip = "Find the closest trainer for your learned professions." },
}

local function entryMatchesNearest(e, kind, myClass, myProfs)
  local b = e.bits
  if kind == "repair" then return hasBit(b, BIT.REPAIR) end
  if kind == "mail"   then return hasBit(b, BIT.MAIL) end
  if kind == "bank"   then return hasBit(b, BIT.BANK) or hasBit(b, BIT.AH) end
  if kind == "flight" then return hasBit(b, BIT.FLIGHT) end
  if kind == "class"  then
    return hasBit(b, BIT.TRAINER) and matchClassInTitle(e.subLower) == myClass
  end
  if kind == "prof"   then
    if not hasBit(b, BIT.TRAINER) then return false end
    local prof = matchProfInTitle(e.subLower)
    return prof ~= nil and myProfs[prof] == true
  end
  return false
end

local function findNearest(kind, snap)
  ensureIndex()
  local hereZone, _, px, py = detectHere(snap)
  local myFac = playerFactionCode(snap)
  local myClass = playerClassLower(snap)
  local myProfs = playerProfSet(snap)

  -- BFS over ZONE_ADJ starting from hereZone (or fallback to all zones)
  local startName = hereZone and hereZone.name or nil
  local queue, visited, head = {}, {}, 1
  if startName then
    queue[1] = { name = startName, hops = 0 }
    visited[startName] = true
  else
    for _, z in ipairs(zoneOrder) do
      queue[#queue + 1] = { name = z.name, hops = 1 }
      visited[z.name] = true
    end
  end

  local best, bestHops, bestDist = nil, 999, 1e9
  while head <= #queue do
    local cur = queue[head]; head = head + 1
    if cur.hops > bestHops then break end
    local z = zoneByName[cur.name:lower()]
    if z then
      for _, e in ipairs(z.entries) do
        if isFriendlyEntry(e, myFac) and entryMatchesNearest(e, kind, myClass, myProfs) then
          local d = 50
          if cur.hops == 0 and px and py and (e.x > 0 or e.y > 0) then
            local dx, dy = e.x - px, e.y - py
            d = math.sqrt(dx * dx + dy * dy)
          elseif e.x == 0 and e.y == 0 then
            d = 99
          end
          if cur.hops < bestHops or (cur.hops == bestHops and d < bestDist) then
            best, bestHops, bestDist = e, cur.hops, d
          end
        end
      end
    end
    if cur.hops < bestHops then
      for _, nxt in ipairs(ZONE_ADJ[cur.name] or {}) do
        if not visited[nxt] then
          visited[nxt] = true
          queue[#queue + 1] = { name = nxt, hops = cur.hops + 1 }
        end
      end
    end
  end
  return best, bestHops
end

local function renderTransportSection(ui, z, myFac)
  local routes = ZONE_TRAVEL[z.name]
  if not routes or #routes == 0 then return 0 end
  local visible = {}
  for _, tr in ipairs(routes) do
    local f = tr[3]
    if state.showEnemy or not myFac or f == "B" or f == myFac then
      visible[#visible + 1] = tr
    end
  end
  if #visible == 0 then return 0 end
  ui:Header("Transport & Travel", tostring(#visible))
  for _, tr in ipairs(visible) do
    local title, kind, fac, x, y, dest = tr[1], tr[2], tr[3], tr[4], tr[5], tr[6]
    local coord = string.format("%.1f, %.1f", x, y)
    local tagColor = kind == "PORTAL" and "purple" or (kind == "TRAM" and "gold" or "blue")
    local destZone = dest and zoneByName[dest:lower()]
    ui:Card({
      icon = ICONS.map,
      stripe = tagColor,
      title = title,
      sub = "Coordinates " .. coord .. (fac ~= "B" and ("  -  " .. facLabel(fac)) or "  -  Neutral / Both"),
      tag = kind,
      tagColor = tagColor,
      right = coord,
      button = {
        text = "Pin",
        tip = "Drop a map pin at " .. coord .. (destZone and ("\nDestination: " .. destZone.name) or ""),
        onClick = function()
          pinEntry({ name = title, sub = kind, x = x, y = y, zone = z, hubName = nil })
        end,
      },
    })
  end
  return #visible
end

------------------------------------------------------------------------------
-- Render: Active Zone / Settlement Detail
------------------------------------------------------------------------------
local CAT_DEFS = {
  { id = "all",      label = "All",       tip = "Show every service, trainer, vendor, mailbox, and forge." },
  { id = "core",     label = "Core",      tip = "Innkeepers, Flight Masters, Bankers, Auctioneers, Mail, Stables, Transmog/Barber, Guild, PvP." },
  { id = "trainers", label = "Trainers",  tip = "Class, profession, weapon, pet, and riding trainers." },
  { id = "repair",   label = "Repair",    tip = "Merchants and smiths who can repair your gear." },
  { id = "vendors",  label = "Vendors",   tip = "All general, trade, food, reagent, weapon, and armor vendors." },
  { id = "objects",  label = "Forge/Mail", tip = "Mailboxes, Forges, and Anvils." },
}

local function renderZoneDetail(ui, z, hereZone, hereHubIdx, myFac, myClass, myProfs)
  -- Validate hubIdx for this zone
  if state.hubIdx > #z.hubs then state.hubIdx = 0 end

  -- Collect friendly entries in the selected scope (settlement or entire zone)
  local scopeEntries = {}
  local hubCounts = {}
  local zoneFriendlyTotal = 0
  for _, e in ipairs(z.entries) do
    if isFriendlyEntry(e, myFac) then
      zoneFriendlyTotal = zoneFriendlyTotal + 1
      local hi = e.hubIdx or 0
      hubCounts[hi] = (hubCounts[hi] or 0) + 1
      if state.hubIdx == 0 or hi == state.hubIdx then
        scopeEntries[#scopeEntries + 1] = e
      end
    end
  end

  local sum = summarizeServices(scopeEntries, myClass, myProfs)
  local activeLabel = (state.hubIdx > 0 and z.hubs[state.hubIdx]) and z.hubs[state.hubIdx][1] or z.name
  local coreTags = {}
  if sum.inn then coreTags[#coreTags + 1] = "Inn" end
  if sum.flight then coreTags[#coreTags + 1] = "Flight" end
  if sum.bank then coreTags[#coreTags + 1] = "Bank" end
  if sum.ah then coreTags[#coreTags + 1] = "AH" end
  if sum.mail then coreTags[#coreTags + 1] = "Mail" end
  if sum.stable then coreTags[#coreTags + 1] = "Stable" end
  if sum.style then coreTags[#coreTags + 1] = "Style" end
  local coreCount = #coreTags
  local coreLabel = coreCount > 0 and table.concat(coreTags, ", ") or "No core facilities"
  if #coreLabel > 26 then coreLabel = coreLabel:sub(1, 24) .. ".." end

  local function coreTip()
    local lines = { activeLabel .. " — Facilities:" }
    local checks = {
      { "Innkeeper", sum.inn }, { "Flight Master", sum.flight }, { "Banker", sum.bank },
      { "Auction House", sum.ah }, { "Mailbox", sum.mail }, { "Stable Master", sum.stable },
      { "Barber / Transmog", sum.style }, { "Forge / Anvil", sum.forge },
    }
    for _, c in ipairs(checks) do
      lines[#lines + 1] = (c[2] and "[Yes] " or "[ - ] ") .. c[1]
    end
    return table.concat(lines, "\n")
  end

  ui:Stats({
    {
      label = state.hubIdx > 0 and z.name or z.group,
      value = fitStat(activeLabel, 15),
      color = "gold",
      tooltip = activeLabel .. " (" .. z.name .. ", " .. z.group .. ")\n" .. #z.hubs .. " named settlements/districts.",
    },
    {
      label = coreLabel,
      value = coreCount > 0 and (coreCount .. " core") or "None",
      color = coreCount > 0 and "blue" or "grey",
      tooltip = coreTip(),
    },
    {
      label = sum.myTrainers > 0 and ("Trainers (" .. sum.myTrainers .. " yours)") or "Trainers",
      value = sum.trainers,
      color = sum.myTrainers > 0 and "green" or (sum.trainers > 0 and "purple" or "grey"),
      tooltip = sum.myTrainers > 0 and "Includes trainers for your class or learned professions." or "Class, profession, and weapon trainers here.",
    },
    {
      label = "Repair / Vendors",
      value = sum.repair .. " / " .. sum.vendors,
      color = sum.repair > 0 and "orange" or "white",
      tooltip = sum.repair .. " repair NPCs and " .. sum.vendors .. " total vendors.",
    },
  })

  -- Settlement / district selector pills
  if #z.hubs > 0 then
    local hubBtns = {
      {
        text = "All " .. z.name .. " (" .. zoneFriendlyTotal .. ")",
        color = state.hubIdx == 0 and "gold" or nil,
        tip = "Show every service across " .. z.name .. ".",
        onClick = function()
          state.hubIdx = 0; state.followHere = false
          ns.RefreshIfShowing("services")
        end,
      },
    }
    local isHereZone = hereZone and hereZone.areaId == z.areaId
    for i, h in ipairs(z.hubs) do
      local c = hubCounts[i] or 0
      -- Show settlement if it has friendly entries, or if showing all factions, or if player is right there
      if c > 0 or state.showEnemy or (isHereZone and hereHubIdx == i) then
        local mark = (isHereZone and hereHubIdx == i) and "* " or ""
        local colName = (state.hubIdx == i) and "gold" or ((isHereZone and hereHubIdx == i) and "green" or nil)
        hubBtns[#hubBtns + 1] = {
          text = mark .. h[1] .. " (" .. c .. ")",
          color = colName,
          tip = h[1] .. " — " .. c .. " services" .. ((isHereZone and hereHubIdx == i) and "\nYou are here." or ""),
          onClick = function()
            state.hubIdx = i; state.followHere = false
            ns.RefreshIfShowing("services")
          end,
        }
      end
    end
    if #hubBtns > 1 then
      ui:Buttons(hubBtns, math.min(#hubBtns, 4))
    end
  end

  -- Category filter pills
  local catBtns = {}
  for _, cd in ipairs(CAT_DEFS) do
    catBtns[#catBtns + 1] = {
      text = cd.label,
      color = state.cat == cd.id and "gold" or nil,
      tip = cd.tip,
      onClick = function()
        state.cat = cd.id
        ns.RefreshIfShowing("services")
      end,
    }
  end
  ui:Buttons(catBtns, 6)

  -- Partition filtered entries into clean sections (split Class vs Profession trainers)
  local forYou, coreList, classTrainList, profTrainList, repairList, vendorList, forgeList = {}, {}, {}, {}, {}, {}, {}
  for _, e in ipairs(scopeEntries) do
    if matchesCategory(e, state.cat) then
      local b = e.bits
      local tag = primaryRole(e, myClass, myProfs)
      if tag == "YOUR CLASS" or tag == "YOUR PROF" then
        forYou[#forYou + 1] = e
      elseif hasAnyBit(b, CORE_LIST) then
        coreList[#coreList + 1] = e
      elseif hasBit(b, BIT.TRAINER) then
        if matchClassInTitle(e.subLower) then
          classTrainList[#classTrainList + 1] = e
        else
          profTrainList[#profTrainList + 1] = e
        end
      elseif hasBit(b, BIT.REPAIR) then
        repairList[#repairList + 1] = e
      elseif hasBit(b, BIT.FORGE) then
        forgeList[#forgeList + 1] = e
      else
        vendorList[#vendorList + 1] = e
      end
    end
  end

  local function sortCore(list)
    table.sort(list, function(a, b)
      local _, _, pa = primaryRole(a, myClass, myProfs)
      local _, _, pb = primaryRole(b, myClass, myProfs)
      if pa ~= pb then return pa < pb end
      return a.name < b.name
    end)
  end

  local totalShown = #forYou + #coreList + #classTrainList + #profTrainList + #repairList + #vendorList + #forgeList
  local showTravel = (state.cat == "all" or state.cat == "core") and state.hubIdx == 0
  local travelCount = showTravel and renderTransportSection(ui, z, myFac) or 0

  if totalShown == 0 and travelCount == 0 then
    ui:Header(activeLabel, "0 matching")
    ui:Text("No services match this filter here. Try switching to All, picking another settlement, or toggling All factions in the footer.", "small")
    return
  end

  local function drawGroup(title, list, needSort)
    if #list == 0 then return end
    if needSort then sortCore(list) end
    ui:Header(title, tostring(#list))
    for _, e in ipairs(list) do
      renderEntryCard(ui, e, myClass, myProfs, false)
    end
  end

  drawGroup("For Your Character", forYou, true)
  drawGroup("Core Services", coreList, true)
  drawGroup("Profession Trainers", profTrainList, true)
  drawGroup("Class Trainers", classTrainList, true)
  drawGroup("Repair & Smiths", repairList, false)
  drawGroup("Vendors & Merchants", vendorList, false)
  drawGroup("Forges & Anvils", forgeList, false)
end

------------------------------------------------------------------------------
-- Main tab render
------------------------------------------------------------------------------
local function render(frame, snap)
  ensureIndex()
  startLiveQuestieOverlay()

  local ui = ns.UI.Begin(frame)
  local bar = buildControlBar(frame)
  local hereZone, hereHubIdx = detectHere(snap)
  local myFac = playerFactionCode(snap)
  local myClass = playerClassLower(snap)
  local myProfs = playerProfSet(snap)

  -- Sync search box text if changed programmatically (never fight the user while typing)
  local hasFocus = bar.edit and bar.edit.HasFocus and safe(bar.edit.HasFocus, bar.edit)
  if bar.edit and not hasFocus and bar.edit:GetText() ~= state.query then
    bar.edit:SetText(state.query)
    if state.query ~= "" then bar.placeholder:Hide(); bar.clearBtn:Show()
    else bar.placeholder:Show(); bar.clearBtn:Hide() end
  end
  local qTrim = (state.query or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local fallbackToBrowser = false
  local activeZone
  if qTrim == "" and not state.browsingZones then
    if state.followHere and hereZone then
      activeZone = hereZone
      state.areaId = activeZone.areaId
      state.hubIdx = hereHubIdx
    elseif state.areaId and zonesByArea[state.areaId] then
      activeZone = zonesByArea[state.areaId]
    elseif hereZone then
      activeZone = hereZone
      state.areaId = activeZone.areaId
      state.hubIdx = hereHubIdx
    else
      fallbackToBrowser = true
    end
  end
  local showingBrowser = state.browsingZones or fallbackToBrowser
  bar.zonesBtn:SetText(showingBrowser and (activeZone or state.areaId or hereZone) and "Back" or "All Zones")
  bar.hereBtn.tip = hereZone
    and ("Jump to your current location: " .. (hereHubIdx > 0 and (hereZone.hubs[hereHubIdx][1] .. ", ") or "") .. hereZone.name)
    or "Jump to your current zone and settlement."

  ui:Place(bar, 28)

  -- 1-click "Find Nearest..." strip (works from anywhere)
  local nearBtns = {}
  for _, nk in ipairs(NEAREST_KINDS) do
    nearBtns[#nearBtns + 1] = {
      text = nk.label,
      color = state.nearestKind == nk.id and "green" or nil,
      tip = nk.tip,
      onClick = function()
        local found, hops = findNearest(nk.id, snap)
        if found then
          state.nearestKind = nk.id
          state.nearestEntry = found
          state.nearestHops = hops
          state.areaId = found.zone.areaId
          state.hubIdx = found.hubIdx or 0
          state.followHere = false
          state.browsingZones = false
          state.query = ""
          pinEntry(found)
        else
          state.nearestKind = nil
          state.nearestEntry = nil
          ns.say("No friendly match found for " .. nk.label .. ".")
        end
        ns.RefreshIfShowing("services")
      end,
    }
  end
  ui:Buttons(nearBtns, 6)

  if state.nearestEntry and qTrim == "" and not showingBrowser then
    local ne = state.nearestEntry
    local hopTxt = (state.nearestHops == 0) and "In your current zone"
      or (state.nearestHops == 1 and "1 zone away" or (tostring(state.nearestHops) .. " zones away"))
    local where = ne.hubName and (ne.hubName .. ", " .. ne.zone.name) or ne.zone.name
    ui:Card({
      icon = entryIcon(ne),
      stripe = "green",
      titleColor = "green",
      title = "Nearest match: " .. ne.name .. (ne.sub ~= "" and (" <" .. ne.sub .. ">") or ""),
      sub = hopTxt .. "  -  " .. where .. ((ne.x > 0 or ne.y > 0) and string.format(" (%.1f, %.1f)", ne.x, ne.y) or ""),
      tag = "PINNED",
      tagColor = "green",
      button = {
        text = "x",
        tip = "Dismiss nearest highlight",
        onClick = function()
          state.nearestKind = nil; state.nearestEntry = nil
          ns.RefreshIfShowing("services")
        end,
      },
    })
  end

  if qTrim ~= "" then
    renderSearch(ui, qTrim, hereZone, myFac, myClass, myProfs)
  elseif showingBrowser then
    renderZoneBrowser(ui, hereZone, myFac)
  else
    renderZoneDetail(ui, activeZone, hereZone, hereHubIdx, myFac, myClass, myProfs)
  end

  ui:Finish()
end

------------------------------------------------------------------------------
-- Tab registration, events, slash commands, and testable API
------------------------------------------------------------------------------
ns.RegisterTab({
  id = "services",
  title = "Towns",
  order = 57,
  icon = ICONS.map,
  render = render,
  toggle = {
    label = function() return state.showEnemy and "All factions" or "Friendly only" end,
    onClick = function()
      state.showEnemy = not state.showEnemy
      ns.RefreshIfShowing("services")
    end,
  },
})

function ns.servicesCommand(arg)
  ensureIndex()
  arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if arg == "" or arg:lower() == "here" then
    state.followHere = true
    state.browsingZones = false
    state.query = ""
  elseif arg:lower() == "zones" or arg:lower() == "all" then
    state.browsingZones = true
    state.query = ""
  else
    local al = arg:lower()
    -- Jump straight to an exact zone or settlement if named; otherwise search globally
    local jumped = false
    if zoneByName[al] then
      state.areaId = zoneByName[al].areaId
      state.hubIdx = 0
      state.followHere = false
      state.browsingZones = false
      state.query = ""
      jumped = true
    else
      for _, z in ipairs(zoneOrder) do
        for i, h in ipairs(z.hubs) do
          if h[1]:lower() == al then
            state.areaId = z.areaId
            state.hubIdx = i
            state.followHere = false
            state.browsingZones = false
            state.query = ""
            jumped = true
            break
          end
        end
        if jumped then break end
      end
    end
    if not jumped then
      state.query = arg
      state.browsingZones = false
    end
  end
  if ns.openLedgerTab then ns.openLedgerTab("services") end
end

SLASH_FOREVERLEDGERTOWNS1 = "/town"
SLASH_FOREVERLEDGERTOWNS2 = "/towns"
SLASH_FOREVERLEDGERTOWNS3 = "/services"
SlashCmdList.FOREVERLEDGERTOWNS = ns.servicesCommand

-- Passive discovery: record any live WoW: Forever trainer/vendor/service NPC you interact with
-- so brand-new Forever NPCs not yet flagged in QuestieDB immediately appear in Towns.
local function recordLiveNpc(bit)
  if not bit then return end
  ensureIndex()
  local name = safe(UnitName, "npc")
  if type(name) ~= "string" or name == "" then return end
  if ns.readable and not ns.readable(name) then return end
  local guid = safe(UnitGUID, "npc")
  if type(guid) ~= "string" or (ns.readable and not ns.readable(guid)) then return end
  local npcId = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
  if not npcId then return end
  local z, _, px, py = detectHere(ns.last)
  if not z then return end
  local existing = z.byNpcId[npcId]
  if existing and hasBit(existing.bits, bit) then return end

  local x = px and (floor(px * 10 + 0.5) / 10) or 0
  local y = py and (floor(py * 10 + 0.5) / 10) or 0
  local fac = playerFactionCode(ns.last) or "N"
  local sub = ""
  if bit == BIT.TRAINER and GetTrainerGreetingText then
    -- Keep existing subName if known
    sub = existing and existing.sub or "Trainer"
  elseif existing then
    sub = existing.sub
  end

  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.discoveredServices = ForeverLedgerDB.discoveredServices or {}
  ForeverLedgerDB.discoveredServices[z.areaId] = ForeverLedgerDB.discoveredServices[z.areaId] or {}
  local rec = ForeverLedgerDB.discoveredServices[z.areaId][npcId] or {
    name = name, sub = sub, bits = existing and existing.bits or 0, fac = fac, x = x, y = y,
  }
  if not hasBit(rec.bits, bit) then rec.bits = rec.bits + bit end
  if bit == BIT.VENDOR and CanMerchantRepair and safe(CanMerchantRepair) and not hasBit(rec.bits, BIT.REPAIR) then
    rec.bits = rec.bits + BIT.REPAIR
  end
  if rec.x == 0 and x > 0 then rec.x, rec.y = x, y end
  ForeverLedgerDB.discoveredServices[z.areaId][npcId] = rec
  addDiscoveredEntries()
  ns.RefreshIfShowing("services")
end

-- Auto-update when crossing into a new zone/settlement + passive live discovery
local ev = CreateFrame("Frame")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("ZONE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_INDOORS")
ev:RegisterEvent("TRAINER_SHOW")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("BANKFRAME_OPENED")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("TAXIMAP_OPENED")
ev:SetScript("OnEvent", function(_, event)
  if event == "TRAINER_SHOW" then recordLiveNpc(BIT.TRAINER)
  elseif event == "MERCHANT_SHOW" then recordLiveNpc(BIT.VENDOR)
  elseif event == "BANKFRAME_OPENED" then recordLiveNpc(BIT.BANK)
  elseif event == "AUCTION_HOUSE_SHOW" then recordLiveNpc(BIT.AH)
  elseif event == "TAXIMAP_OPENED" then recordLiveNpc(BIT.FLIGHT)
  elseif state.followHere and state.query == "" and not state.browsingZones then
    ns.RefreshIfShowing("services")
  end
end)

-- Expose clean test/debug + cross-module API
ns.Services = {
  state = state,
  ensureIndex = ensureIndex,
  zones = zonesByArea,
  zoneOrder = zoneOrder,
  detectHere = detectHere,
  pinEntry = pinEntry,
  findNearest = findNearest,
  openZone = function(name)
    ensureIndex()
    local z = type(name) == "string" and zoneByName[name:lower()]
    if z then
      state.areaId = z.areaId; state.hubIdx = 0; state.followHere = false; state.browsingZones = false; state.query = ""
      if ns.openLedgerTab then ns.openLedgerTab("services") end
      return true
    end
    return false
  end,
  overlayStatus = function() return liveOverlayState, liveAddedCount end,
}
