-- Forever Ledger: in-game bridge for the Forever Ledger website.
-- Collects a character snapshot, stores it as JSON in SavedVariables (written to disk
-- on logout or /reload), and can show the same JSON in a copy box via /ledger.

local ADDON_NAME, ns = ...
ns = ns or {}
local PREFIX = "FLEDGER1:"

-- Restart check. WoW reads an addon's .toc (its file list and Version) only when the game starts;
-- /reload re-runs the files it already knows. So after an update that adds files or bumps the
-- version, a /reload leaves the .toc version stale and new files unloaded. Keep VERSION equal to
-- the .toc's "## Version" and EXPECTED equal to its file list (devtools/check51.js verifies both).
ns.VERSION = "3.3.1"
-- Edition: "personal" (with the private extras and the website) or "public" (devtools/build-release.js
-- sets it). Lines between --[[personal]] and --[[/personal]] are cut out of the public build.
ns.EDITION = "public"
ns.WEBSITE = ns.EDITION ~= "public" -- website copy/snapshot buttons
ns.EXPECTED = { "UI.lua", "TalentData.lua", "ForeverData.lua", "BiSData.lua", "ServicesData.lua", "Ledger.lua", "Bag.lua", "Antics.lua",
  "Modules/Session.lua", "Modules/Gold.lua", "Modules/Quests.lua", "Modules/Dungeons.lua", "Modules/Services.lua", "Modules/Talents.lua",
  "Modules/Gear.lua", "Modules/Professions.lua", "Modules/Emotes.lua", "Modules/Characters.lua", "Modules/Endgame.lua", "Modules/Camera.lua", "Modules/Nameplates.lua", "Modules/HUD.lua", "Modules/Settings.lua" }
ns.parts = ns.parts or {}

------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------
local function unpackOk(ok, ...)
  if ok then return ... end
end

-- Call f safely; returns nothing if f is missing or errors.
local function safe(f, ...)
  if type(f) ~= "function" then return end
  return unpackOk(pcall(f, ...))
end

-- Forever's client hands addons some chat text as "secret" values (in combat, instances, some group
-- chat): they can be passed on but not read, and type() still says "string". Check before reading.
local function readable(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil then
      if canaccessvalue then
        local ok, r = pcall(canaccessvalue, v)
        if ok and not r then return false end
      elseif issecretvalue then
        local ok, r = pcall(issecretvalue, v)
        if ok and r then return false end
      end
    end
  end
  return true
end
ns.readable = readable

local ESCAPES = { ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function jsonString(s)
  s = tostring(s)
  s = s:gsub('[%c"\\]', function(c) return ESCAPES[c] or string.format("\\u%04x", c:byte()) end)
  return '"' .. s .. '"'
end

local function encode(v)
  local t = type(v)
  if t == "nil" then return "null" end
  if t == "boolean" then return v and "true" or "false" end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 2^53 then return string.format("%d", v) end
    return string.format("%.4f", v)
  end
  if t == "string" then return jsonString(v) end
  if t == "table" then
    local out = {}
    if #v > 0 or next(v) == nil then
      for i = 1, #v do out[i] = encode(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    for k, val in pairs(v) do
      out[#out + 1] = jsonString(k) .. ":" .. encode(val)
    end
    return "{" .. table.concat(out, ",") .. "}"
  end
  return "null"
end

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffe0a940Forever Ledger:|r " .. msg)
end

------------------------------------------------------------------------------
-- Collectors (each guarded so one failing API never breaks the snapshot)
------------------------------------------------------------------------------
local function collectSkills()
  -- Forever's skill list shows each profession twice (under two headers), so keep one row per
  -- skill name, the higher rank if they ever differ.
  local list, seen = {}, {}
  local function add(name, rank, maxRank)
    local row = seen[name]
    if row then
      if rank > row.v then row.v = rank end
      if maxRank > row.max then row.max = maxRank end
    else
      row = { n = name, v = rank, max = maxRank }
      seen[name] = row
      list[#list + 1] = row
    end
  end
  if C_SkillInfo and C_SkillInfo.GetNumSkillLines then
    for i = 1, (safe(C_SkillInfo.GetNumSkillLines) or 0) do
      local s = safe(C_SkillInfo.GetSkillLineInfo, i)
      if type(s) == "table" and not s.isHeader and s.name then add(s.name, s.rank or 0, s.maxRank or 0) end
    end
  elseif GetNumSkillLines then
    for i = 1, (safe(GetNumSkillLines) or 0) do
      local name, isHeader, _, rank, _, _, maxRank = safe(GetSkillLineInfo, i)
      if name and not isHeader then add(name, rank or 0, maxRank or 0) end
    end
  end
  return list
end

local function collectReputations()
  local list = {}
  if not (C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex) then return list end
  -- Expand collapsed headers so child factions are visible, then restore them.
  local expanded = {}
  local i = 1
  while i <= (safe(C_Reputation.GetNumFactions) or 0) and i < 400 do
    local d = safe(C_Reputation.GetFactionDataByIndex, i)
    if d and d.isHeader and d.isCollapsed and C_Reputation.ExpandFactionHeader then
      expanded[d.factionID or d.name] = true
      safe(C_Reputation.ExpandFactionHeader, i)
    end
    i = i + 1
  end
  local n = safe(C_Reputation.GetNumFactions) or 0
  for j = 1, n do
    local d = safe(C_Reputation.GetFactionDataByIndex, j)
    if d and d.name and (not d.isHeader or d.isHeaderWithRep) then
      local lo, hi, cur = d.currentReactionThreshold or 0, d.nextReactionThreshold or 0, d.currentStanding or 0
      list[#list + 1] = {
        n = d.name,
        st = _G["FACTION_STANDING_LABEL" .. (d.reaction or 4)] or tostring(d.reaction),
        p = cur - lo,
        max = math.max(1, hi - lo),
      }
    end
  end
  if C_Reputation.CollapseFactionHeader then
    for j = n, 1, -1 do
      local d = safe(C_Reputation.GetFactionDataByIndex, j)
      if d and d.isHeader and expanded[d.factionID or d.name] then
        safe(C_Reputation.CollapseFactionHeader, j)
      end
    end
  end
  return list
end

local function collectQuests()
  local list, zone = {}, ""
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return list end
  local n = safe(C_QuestLog.GetNumQuestLogEntries) or 0
  for i = 1, n do
    local q = safe(C_QuestLog.GetInfo, i)
    if q then
      if q.isHeader then
        zone = q.title or ""
      elseif not q.isHidden and q.title then
        local ready = (C_QuestLog.ReadyForTurnIn and safe(C_QuestLog.ReadyForTurnIn, q.questID))
          or (C_QuestLog.IsComplete and safe(C_QuestLog.IsComplete, q.questID))
        list[#list + 1] = { n = q.title, lv = q.level or 0, id = q.questID, zone = zone, ready = ready and true or false }
      end
    end
  end
  return list
end

local function collectCompleted()
  local ids, titles = {}, {}
  if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    ids = safe(C_QuestLog.GetAllCompletedQuestIDs) or {}
    if C_QuestLog.GetTitleForQuestID then
      for _, id in ipairs(ids) do
        local t = safe(C_QuestLog.GetTitleForQuestID, id)
        if t and t ~= "" then titles[#titles + 1] = t end
      end
    end
  end
  return ids, titles
end

local function spellName(id)
  if not id then return end
  if C_Spell and C_Spell.GetSpellName then return safe(C_Spell.GetSpellName, id) end
  if GetSpellInfo then return (safe(GetSpellInfo, id)) end
end

local function collectTalents()
  local list = {}
  if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits then
    local cfg = safe(C_ClassTalents.GetActiveConfigID)
    local info = cfg and safe(C_Traits.GetConfigInfo, cfg)
    if info and info.treeIDs then
      for _, tree in ipairs(info.treeIDs) do
        for _, nodeID in ipairs(safe(C_Traits.GetTreeNodes, tree) or {}) do
          local node = safe(C_Traits.GetNodeInfo, cfg, nodeID)
          -- Keep every visible node (spent or not) so the advisor can suggest the next points.
          if node and (node.maxRanks or 0) > 0 and node.isVisible ~= false then
            local entryID = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
            local entry = entryID and safe(C_Traits.GetEntryInfo, cfg, entryID)
            local def = entry and entry.definitionID and safe(C_Traits.GetDefinitionInfo, entry.definitionID)
            local name = def and def.overrideName
            if not name or name == "" then name = def and spellName(def.overriddenSpellID or def.spellID) end
            if name then
              local avail = node.canPurchaseRank
              if avail == nil then avail = node.isAvailable end
              list[#list + 1] = { n = name, v = node.activeRank or 0, max = node.maxRanks, avail = avail ~= false }
            end
          end
        end
      end
    end
  end
  if #list == 0 and GetNumTalentTabs then -- classic-style talent API fallback
    for tab = 1, (safe(GetNumTalentTabs) or 0) do
      for i = 1, (safe(GetNumTalents, tab) or 0) do
        local name, _, _, _, rank, maxRank, _, meetsPrereq = safe(GetTalentInfo, tab, i)
        if name and maxRank then list[#list + 1] = { n = name, v = rank or 0, max = maxRank, avail = meetsPrereq ~= false } end
      end
    end
  end
  return list
end

local SLOTS = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
  "Finger 1", "Finger 2", "Trinket 1", "Trinket 2", "Back", "Main Hand", "Off Hand", "Ranged", "Tabard" }

local function collectEquipment()
  local list, twoHand = {}, false
  for slot = 1, #SLOTS do
    local link = safe(GetInventoryItemLink, "player", slot)
    local name = link and link:match("%[(.-)%]")
    if link and C_Item and C_Item.GetItemInfoInstant then
      local _, _, _, equipLoc = safe(C_Item.GetItemInfoInstant, link)
      if slot == 16 and equipLoc == "INVTYPE_2HWEAPON" then twoHand = true end
    end
    list[#list + 1] = { slot = SLOTS[slot], item = name or false }
  end
  return list, twoHand
end

local function collectBags()
  local used, total, sUsed, sTotal = 0, 0, 0, 0
  local C = C_Container
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    local slots = (C and safe(C.GetContainerNumSlots, bag)) or safe(GetContainerNumSlots, bag) or 0
    if slots > 0 then
      local free, family
      if C and C.GetContainerNumFreeSlots then free, family = safe(C.GetContainerNumFreeSlots, bag)
      else free, family = safe(GetContainerNumFreeSlots, bag) end
      free = free or 0
      if family and family ~= 0 then
        sUsed, sTotal = sUsed + (slots - free), sTotal + slots
      else
        used, total = used + (slots - free), total + slots
      end
    end
  end
  return used, total, sUsed, sTotal
end

local function countMounts()
  local count = 0
  if C_MountJournal and C_MountJournal.GetMountIDs then
    for _, id in ipairs(safe(C_MountJournal.GetMountIDs) or {}) do
      local isCollected = select(11, safe(C_MountJournal.GetMountInfoByID, id))
      if isCollected then count = count + 1 end
    end
  end
  return count
end

-- Spells the website's advice checks for (classic spell IDs).
local WATCHED_SPELLS = { [691] = "Summon Felhunter", [5784] = "Summon Felsteed", [23161] = "Summon Dreadsteed",
  [13819] = "Summon Warhorse", [23214] = "Summon Charger" }

local function collectSpells()
  local list = {}
  for id, name in pairs(WATCHED_SPELLS) do
    local known = safe(IsSpellKnown, id) or safe(IsPlayerSpell, id)
    if known then list[#list + 1] = spellName(id) or name end
  end
  return list
end

------------------------------------------------------------------------------
-- Snapshot
------------------------------------------------------------------------------
local function buildSnapshot()
  local d = { v = 1, source = "ForeverLedger", version = "1.0.0", time = time() }
  d.name = UnitName("player")
  d.realm = safe(GetRealmName)
  d.faction = UnitFactionGroup("player")
  d.level = UnitLevel("player")
  d.race, _, d.raceId = UnitRace("player")
  d.class, d.classFile = UnitClass("player")
  d.xp, d.xpMax = UnitXP("player"), UnitXPMax("player")
  d.rested = safe(GetXPExhaustion) or 0
  d.money = safe(GetMoney) or 0
  d.ilvl = safe(GetAverageItemLevel) or 0
  d.healthMax = UnitHealthMax("player")
  d.zone, d.subzone, d.hearth = safe(GetZoneText), safe(GetSubZoneText), safe(GetBindLocation)
  d.skills = collectSkills()
  d.reps = collectReputations()
  d.quests = collectQuests()
  d.completed, d.completedTitles = collectCompleted()
  d.talents = collectTalents()
  d.equip, d.twoHand = collectEquipment()
  d.bagUsed, d.bagTotal, d.soulUsed, d.soulTotal = collectBags()
  d.mounts = countMounts()
  d.spells = collectSpells()
  return d
end

-- Per-character store; keeps in-game checklist ticks across snapshots.
local function charStore()
  ForeverLedgerDB = ForeverLedgerDB or {}
  ForeverLedgerDB.chars = ForeverLedgerDB.chars or {}
  local key = (UnitName("player") or "?") .. "-" .. (safe(GetRealmName) or "")
  local c = ForeverLedgerDB.chars[key] or {}
  c.done = c.done or {}
  ForeverLedgerDB.chars[key] = c
  return c
end

local function capture()
  local ok, snap = pcall(buildSnapshot)
  if not ok or not snap or not snap.name then return end
  local store = charStore()
  if ns.autoTick then pcall(ns.autoTick, snap, store.done) end
  if ns.trainSummary then pcall(ns.trainSummary, snap) end
  for _, hook in ipairs(ns.snapshotHooks or {}) do pcall(hook, snap) end
  local done = {}
  for id in pairs(store.done) do done[#done + 1] = id end
  snap.done = done
  local json = encode(snap)
  store.name, store.realm, store.level, store.updated, store.json = snap.name, snap.realm, snap.level, snap.time, json
  ns.last = snap
  return json, snap
end

------------------------------------------------------------------------------
-- Copy window (/ledger)
------------------------------------------------------------------------------
local frame
local function showExport()
  local json = capture()
  if not json then say("couldn't build a snapshot right now. Try again in a moment.") return end
  if not frame then
    frame = CreateFrame("Frame", "ForeverLedgerFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(560, 320)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    if ns.UI and ns.UI.StyleWindow then
      ns.UI.StyleWindow(frame, { headerHeight = 32 })
    elseif frame.SetBackdrop then
      frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
      })
    end
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 16, -12)
    if ns.UI and ns.UI.THEME then title:SetTextColor(ns.UI.THEME.gold[1], ns.UI.THEME.gold[2], ns.UI.THEME.gold[3]) end
    title:SetText("Forever Ledger: press Ctrl+C, then paste into the website's Import box")
    if ns.UI and ns.UI.MakeCloseButton then
      local x = ns.UI.MakeCloseButton(frame)
      x:SetPoint("TOPRIGHT", -5, -5)
    end

    local scroll = CreateFrame("ScrollFrame", "ForeverLedgerScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -38)
    scroll:SetPoint("BOTTOMRIGHT", -36, 46)

    local eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetMaxLetters(0)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(496)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function() frame:Hide() end)
    eb:SetScript("OnTextChanged", function(self, userInput) if userInput then self:SetText(frame.text or "") self:HighlightText() end end)
    scroll:SetScrollChild(eb)
    frame.eb = eb

    local close = (ns.UI and ns.UI.MakeButton) and ns.UI.MakeButton(frame, 110, 24, CLOSE or "Close")
      or CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOM", 0, 12)
    close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() frame:Hide() end)

    tinsert(UISpecialFrames, "ForeverLedgerFrame")
  end
  frame.text = PREFIX .. json
  frame.eb:SetText(frame.text)
  frame:Show()
  frame.eb:SetFocus()
  frame.eb:HighlightText()
end

------------------------------------------------------------------------------
-- Events and slash commands
------------------------------------------------------------------------------
local pending = false
local function scheduleCapture(delay)
  if pending or not C_Timer then return end
  pending = true
  C_Timer.After(delay or 3, function() pending = false capture() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:RegisterEvent("SKILL_LINES_CHANGED")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGOUT" then
    capture()
  elseif event == "PLAYER_ENTERING_WORLD" then
    scheduleCapture(5)
    if not ns.restartWarned and C_Timer then
      ns.restartWarned = true
      C_Timer.After(4, function() if ns.warnIfRestartNeeded then ns.warnIfRestartNeeded() end end)
    end
  else
    scheduleCapture(3)
  end
end)

-- Returns nil when everything loaded, else { missing = {files}, tocVersion = "x", fileVersion = "y" }
function ns.restartCheck()
  local missing = {}
  for _, f in ipairs(ns.EXPECTED) do if not ns.parts[f] then missing[#missing + 1] = f end end
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local toc = getMeta and safe(getMeta, ADDON_NAME, "Version")
  local stale = type(toc) == "string" and toc ~= "" and toc ~= ns.VERSION
  if #missing == 0 and not stale then ns.restartNeeded = nil; return nil end
  ns.restartNeeded = { missing = missing, tocVersion = toc, fileVersion = ns.VERSION }
  return ns.restartNeeded
end

function ns.warnIfRestartNeeded()
  local r = ns.restartCheck()
  if not r then return end
  local why = #r.missing > 0 and (#r.missing .. " new file" .. (#r.missing > 1 and "s" or "") .. " didn't load")
    or ("the game still has version " .. tostring(r.tocVersion) .. " cached, files are " .. r.fileVersion)
  say("|cfff07067Updated, but WoW needs a full restart|r (" .. why .. "). Exit the game and start it again; /reload isn't enough when an addon adds files.")
end

-- Shared with Ledger.lua (window, minimap button, advisor)
ns.safe, ns.say, ns.capture, ns.showExport, ns.charStore, ns.encode = safe, say, capture, showExport, charStore, encode

ns.HELP = {
  { "/ledger", "open or close the ledger" },
  { "/ledger settings", "settings (minimap, button bag, emotes, tongues)" },
  { "/ledger copy", "copy text for the website", "web" },
  { "/ledger save", "update the snapshot", "web" },
  { "/ledger bag", "open the button bag (/ledger bag help)" },
  { "/ledger minimap", "show or hide the minimap button" },
  { "/ledger antics", "random sneezes, farts and burps (/ledger antics help)" },
  { "/ledger trainer", "what the last class trainer scan saw" },
  { "/emotes", "emote buttons: click to emote, right-click to favorite" },
  { "/talents", "recommended talent builds for all 9 classes" },
  { "/cam", "immersive camera (free-look, horizon pitch, over-the-shoulder, NPC focus)" },
  { "/plates", "combat nameplates (health/resource numbers, cast bars, PvP class badges)" },
  { "/hud", "HUD declutter, Obsidian Info Bar & movable/scalable native panels" },
  { "/town [query]", "towns & services directory (vendors, trainers, repair, banks, flights, mailboxes)" },
  { "/tongue", "speak a forgotten tongue (/tongue lang lists them, /tongue 6 <words> for a channel)" },
}
for i = #ns.HELP, 1, -1 do -- hide lines for parts this edition doesn't have
  local need = ns.HELP[i][3]
  if need == "web" and not ns.WEBSITE then table.remove(ns.HELP, i) end
end

SLASH_FOREVERLEDGER1 = "/ledger"
SLASH_FOREVERLEDGER2 = "/fledger"
SlashCmdList.FOREVERLEDGER = function(arg)
  arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if ns.WEBSITE and arg == "save" then
    capture()
    say("snapshot updated. Type /reload or log out to write it to disk, then load ForeverLedger.lua on the website.")
  elseif ns.WEBSITE and (arg == "copy" or arg == "export") then
    showExport()
  elseif arg == "minimap" then
    if ns.toggleMinimap then ns.toggleMinimap() end
  elseif arg == "bag" or arg:sub(1, 4) == "bag " then
    if ns.bagCommand then ns.bagCommand(arg:sub(5)) end
  elseif arg == "antics" or arg:sub(1, 7) == "antics " then
    if ns.anticsCommand then ns.anticsCommand(arg:sub(8)) end
  elseif arg == "trainer" then
    if ns.trainerReport then ns.trainerReport() end
  elseif arg == "emotes" or arg == "emote" then
    if ns.openLedgerTab then ns.openLedgerTab("emotes") end
  elseif arg == "talents" or arg == "talent" or arg == "builds" then
    if ns.openLedgerTab then ns.openLedgerTab("talents") end
  elseif arg == "camera" or arg == "cam" then
    if ns.openLedgerTab then ns.openLedgerTab("camera") end
  elseif arg:sub(1, 7) == "camera " then
    if ns.cameraCommand then ns.cameraCommand(arg:sub(8)) end
  elseif arg:sub(1, 4) == "cam " then
    if ns.cameraCommand then ns.cameraCommand(arg:sub(5)) end
  elseif arg == "plates" or arg == "nameplates" or arg == "np" then
    if ns.openLedgerTab then ns.openLedgerTab("nameplates") end
  elseif arg:sub(1, 7) == "plates " then
    if ns.nameplatesCommand then ns.nameplatesCommand(arg:sub(8)) end
  elseif arg:sub(1, 11) == "nameplates " then
    if ns.nameplatesCommand then ns.nameplatesCommand(arg:sub(12)) end
  elseif arg == "hud" or arg == "panels" then
    if ns.openLedgerTab then ns.openLedgerTab("hud") end
  elseif arg:sub(1, 4) == "hud " then
    if ns.hudCommand then ns.hudCommand(arg:sub(5)) end
  elseif arg == "town" or arg == "towns" or arg == "services" then
    if ns.servicesCommand then ns.servicesCommand("") elseif ns.openLedgerTab then ns.openLedgerTab("services") end
  elseif arg:sub(1, 5) == "town " then
    if ns.servicesCommand then ns.servicesCommand(arg:sub(6)) end
  elseif arg:sub(1, 6) == "towns " then
    if ns.servicesCommand then ns.servicesCommand(arg:sub(7)) end
  elseif arg:sub(1, 9) == "services " then
    if ns.servicesCommand then ns.servicesCommand(arg:sub(10)) end
  elseif arg == "settings" or arg == "options" or arg == "config" or arg == "setup" then
    if ns.openLedgerTab then ns.openLedgerTab("settings") end
  elseif arg == "" then
    if ns.toggleLedger then ns.toggleLedger() else showExport() end
  else
    if arg ~= "help" and arg ~= "?" then say("\"" .. arg .. "\" isn't a command. Here's what is:") end
    for _, line in ipairs(ns.HELP) do say("  " .. line[1] .. " - " .. line[2]) end
  end
end
