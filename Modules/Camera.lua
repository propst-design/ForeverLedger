-- Forever Ledger: Immersive Camera (/cam or /ledger camera).
-- Adapts WoW's ActionCam and camera follow CVars to what you're doing:
--   * Exploring: dynamic pitch (lifts view toward the horizon), free-look (never snaps back
--     when moving), and an over-the-shoulder angle so your character doesn't block the world.
--   * Talking to NPCs: gently focuses on the NPC (pairs nicely with voiceover addons).
--   * Mounted / flight path: opens up for sweeping scenic views.
--   * Combat / dungeons: smoothly centers the camera so you never lose situational awareness.
-- All changes use standard CVars (no protected functions, no taint) and restore cleanly on off/reset.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Camera.lua"] = true -- restart check (ForeverLedger.lua)

local safe = ns.safe
local ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"

local PRESETS = {
  subtle = {
    label = "Subtle",
    tip = "Gentle horizon lift, slight shoulder offset, no head sway.",
    freeLook = true,
    dynamicPitch = true,
    pitchPad = 0.20,
    shoulder = 0.4,
    headBob = 0.0,
    npcFocus = true,
    combatCenter = true,
    instanceClassic = true,
    maxZoom = true,
  },
  scenic = {
    label = "Scenic",
    tip = "Balanced RPG camera: free-look, horizon lift, over-the-shoulder, light sway.",
    freeLook = true,
    dynamicPitch = true,
    pitchPad = 0.35,
    shoulder = 0.8,
    headBob = 0.15,
    npcFocus = true,
    combatCenter = true,
    instanceClassic = true,
    maxZoom = true,
  },
  cinematic = {
    label = "Cinematic",
    tip = "Wider over-the-shoulder framing, higher horizon tilt, noticeable head sway.",
    freeLook = true,
    dynamicPitch = true,
    pitchPad = 0.45,
    shoulder = 1.2,
    headBob = 0.25,
    npcFocus = true,
    combatCenter = true,
    instanceClassic = true,
    maxZoom = true,
  },
}
local PRESET_ORDER = { "subtle", "scenic", "cinematic" }

local MANAGED_CVARS = {
  "CameraKeepCharacterCentered",
  "CameraReduceUnexpectedMovement",
  "cameraSmoothStyle",
  "cameraDistanceMaxZoomFactor",
  "test_cameraDynamicPitch",
  "test_cameraDynamicPitchBaseFovPad",
  "test_cameraDynamicPitchBaseFovPadFlying",
  "test_cameraOverShoulder",
  "test_cameraHeadMovementStrength",
  "test_cameraTargetFocusInteractEnable",
  "test_cameraTargetFocusEnemyEnable",
}

local SITUATION_LABEL = {
  world = "Exploring",
  mounted = "Mounted",
  taxi = "Flight path",
  dialogue = "Talking to NPC",
  cast = "Cinematic cast",
  combat = "In combat",
  instance = "In instance",
  off = "Off",
}

local SITUATION_COLOR = {
  world = "green",
  mounted = "blue",
  taxi = "purple",
  dialogue = "gold",
  cast = "purple",
  combat = "red",
  instance = "orange",
  off = "grey",
}

local function say(msg) if ns.say then ns.say(msg) end end

local function getCVar(name)
  if C_CVar and C_CVar.GetCVar then return safe(C_CVar.GetCVar, name) end
  if GetCVar then return safe(GetCVar, name) end
end

local function setCVar(name, val)
  local s = tostring(val)
  if C_CVar and C_CVar.SetCVar then return safe(C_CVar.SetCVar, name, s) end
  if SetCVar then return safe(SetCVar, name, s) end
end

local function copyPreset(dst, name)
  local p = PRESETS[name] or PRESETS.scenic
  dst.preset = PRESETS[name] and name or "scenic"
  dst.freeLook = p.freeLook
  dst.dynamicPitch = p.dynamicPitch
  dst.pitchPad = p.pitchPad
  dst.shoulder = p.shoulder
  dst.headBob = p.headBob
  dst.npcFocus = p.npcFocus
  dst.combatCenter = p.combatCenter
  dst.instanceClassic = p.instanceClassic
  dst.maxZoom = p.maxZoom
end

local function db()
  ForeverLedgerDB = ForeverLedgerDB or {}
  local c = ForeverLedgerDB.camera
  if type(c) ~= "table" then
    c = { on = ns.EDITION ~= "public" }
    copyPreset(c, "scenic")
    ForeverLedgerDB.camera = c
  end
  if c.freeLook == nil then c.freeLook = true end
  if c.dynamicPitch == nil then c.dynamicPitch = true end
  if c.pitchPad == nil then c.pitchPad = 0.35 end
  if c.shoulder == nil then c.shoulder = 0.8 end
  if c.headBob == nil then c.headBob = 0.15 end
  if c.npcFocus == nil then c.npcFocus = true end
  if c.castOrbit == nil then c.castOrbit = true end
  if c.orbitSpeed == nil then c.orbitSpeed = 0.16 end
  if c.combatCenter == nil then c.combatCenter = true end
  if c.instanceClassic == nil then c.instanceClassic = true end
  if c.maxZoom == nil then c.maxZoom = true end
  if c.preset == nil then c.preset = "scenic" end
  return c
end

local function snapshotOriginals()
  local c = db()
  if c.saved then return end
  local saved = {}
  for _, name in ipairs(MANAGED_CVARS) do
    local v = getCVar(name)
    if v ~= nil then saved[name] = v end
  end
  c.saved = saved
end

local function suppressPopup()
  if UIParent and UIParent.UnregisterEvent then
    safe(UIParent.UnregisterEvent, UIParent, "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED")
  end
end

-- Track open NPC interaction frames so gossip -> quest transitions don't flicker.
local openNpc = {}
local function npcOpenCount()
  local n = 0
  for _ in pairs(openNpc) do n = n + 1 end
  return n
end

local function inInstance()
  if not IsInInstance then return false end
  local ok, kind = safe(IsInInstance)
  if not ok then return false end
  return kind == "party" or kind == "raid" or kind == "pvp" or kind == "arena"
end

local function inCombat()
  if InCombatLockdown and safe(InCombatLockdown) then return true end
  if UnitAffectingCombat and safe(UnitAffectingCombat, "player") then return true end
  return false
end

local function onTaxi()
  return UnitOnTaxi and safe(UnitOnTaxi, "player") and true or false
end

local function isMounted()
  return IsMounted and safe(IsMounted) and true or false
end

-- Cinematic orbit during long, safe out-of-combat casts (Hearthstone, portals, summons, etc.)
local ORBIT_MIN_SPEED, ORBIT_MAX_SPEED = 0.05, 0.50
local ORBIT_MIN_SECS = 4.0
local SAFE_CAST_WORDS = { "hearth", "astral recall", "teleport", "portal", "ritual", "summon", "camp", "sleeping bag" }
local orbiting = false
local orbitGen = 0

local function clampOrbitSpeed(v)
  local n = tonumber(v) or 0.16
  if n < ORBIT_MIN_SPEED then n = ORBIT_MIN_SPEED end
  if n > ORBIT_MAX_SPEED then n = ORBIT_MAX_SPEED end
  return math.floor(n * 100 + 0.5) / 100
end

local function isSafeUtilitySpell(name)
  if type(name) ~= "string" then return false end
  local lo = name:lower()
  for _, w in ipairs(SAFE_CAST_WORDS) do
    if lo:find(w, 1, true) then return true end
  end
  return false
end

local function stopOrbit()
  orbitGen = orbitGen + 1
  if not orbiting then return end
  orbiting = false
  if MoveViewRightStop then safe(MoveViewRightStop) end
end

local function startOrbit(durationSecs)
  if not MoveViewRightStart then return end
  orbitGen = orbitGen + 1
  local gen = orbitGen
  orbiting = true
  safe(MoveViewRightStart, clampOrbitSpeed(db().orbitSpeed))
  -- Failsafe stop in case a cast-end event is missed across a loading screen.
  if C_Timer and C_Timer.After and durationSecs and durationSecs > 0 then
    C_Timer.After(durationSecs + 0.5, function()
      if gen == orbitGen and orbiting then
        stopOrbit()
        if db().on and ns.camera then ns.camera.apply(false) end
      end
    end)
  end
end

local function checkCastOrbit()
  local c = db()
  if not (c.on and c.castOrbit) or inCombat() then
    stopOrbit()
    return false
  end
  if not UnitCastingInfo then return false end
  local name, _, _, startMS, endMS = safe(UnitCastingInfo, "player")
  if not name or not tonumber(startMS) or not tonumber(endMS) then
    stopOrbit()
    return false
  end
  local dur = (tonumber(endMS) - tonumber(startMS)) / 1000
  if dur < ORBIT_MIN_SECS then
    stopOrbit()
    return false
  end
  -- Don't spin if you're pre-casting a long offensive spell at a hostile target.
  local hostileTarget = UnitExists and safe(UnitExists, "target")
    and UnitCanAttack and safe(UnitCanAttack, "player", "target")
  if hostileTarget and not isSafeUtilitySpell(name) then
    stopOrbit()
    return false
  end
  startOrbit(dur)
  return true
end

-- Smoothly ease shoulder offset so combat/NPC transitions glide instead of snapping.
local animFrame = CreateFrame("Frame")
local shoulderCur, shoulderTarget = 0, 0
local animActive = false

local function setShoulderSmooth(target, instant)
  shoulderTarget = target or 0
  if instant then
    shoulderCur = shoulderTarget
    animActive = false
    animFrame:SetScript("OnUpdate", nil)
    setCVar("test_cameraOverShoulder", string.format("%.3f", shoulderCur))
    return
  end
  if math.abs(shoulderCur - shoulderTarget) < 0.005 then
    shoulderCur = shoulderTarget
    animActive = false
    animFrame:SetScript("OnUpdate", nil)
    setCVar("test_cameraOverShoulder", string.format("%.3f", shoulderCur))
    return
  end
  if not animActive then
    animActive = true
    animFrame:SetScript("OnUpdate", function(_, elapsed)
      local dt = math.min(0.1, tonumber(elapsed) or 0.016)
      local step = math.min(1, dt * 8)
      shoulderCur = shoulderCur + (shoulderTarget - shoulderCur) * step
      if math.abs(shoulderCur - shoulderTarget) < 0.005 then
        shoulderCur = shoulderTarget
        animActive = false
        animFrame:SetScript("OnUpdate", nil)
      end
      setCVar("test_cameraOverShoulder", string.format("%.3f", shoulderCur))
    end)
  end
end

local cam = { PRESETS = PRESETS, PRESET_ORDER = PRESET_ORDER, currentSituation = "off" }
ns.camera = cam

function cam.detectSituation()
  local c = db()
  if not c.on then return "off" end
  if inCombat() then return "combat" end
  if orbiting then return "cast" end
  if inInstance() and c.instanceClassic then return "instance" end
  if onTaxi() then return "taxi" end
  if npcOpenCount() > 0 then return "dialogue" end
  if isMounted() then return "mounted" end
  return "world"
end

local function applyDefaults()
  stopOrbit()
  local c = db()
  local saved = c.saved or {}
  setShoulderSmooth(0, true)
  setCVar("test_cameraDynamicPitch", 0)
  setCVar("test_cameraDynamicPitchBaseFovPad", saved.test_cameraDynamicPitchBaseFovPad or 0.4)
  setCVar("test_cameraDynamicPitchBaseFovPadFlying", saved.test_cameraDynamicPitchBaseFovPadFlying or 0.75)
  setCVar("test_cameraHeadMovementStrength", 0)
  setCVar("test_cameraTargetFocusInteractEnable", 0)
  setCVar("test_cameraTargetFocusEnemyEnable", 0)
  setCVar("cameraSmoothStyle", saved.cameraSmoothStyle or 4)
  setCVar("CameraKeepCharacterCentered", saved.CameraKeepCharacterCentered or 1)
  setCVar("CameraReduceUnexpectedMovement", saved.CameraReduceUnexpectedMovement or 0)
  if saved.cameraDistanceMaxZoomFactor then
    setCVar("cameraDistanceMaxZoomFactor", saved.cameraDistanceMaxZoomFactor)
  end
  cam.currentSituation = "off"
end

function cam.apply(instant)
  local c = db()
  if not c.on then
    applyDefaults()
    if ns.RefreshIfShowing then ns.RefreshIfShowing("camera") end
    return "off"
  end

  snapshotOriginals()
  suppressPopup()

  -- Modern WoW clients default CameraKeepCharacterCentered=1, which silently blocks all ActionCam CVars.
  setCVar("CameraKeepCharacterCentered", 0)
  setCVar("CameraReduceUnexpectedMovement", 0)

  local sit = cam.detectSituation()
  cam.currentSituation = sit

  -- Follow style: 0 = never snap back while moving; saved/4 = WoW default.
  local savedStyle = (c.saved and c.saved.cameraSmoothStyle) or 4
  setCVar("cameraSmoothStyle", c.freeLook and 0 or savedStyle)

  if c.maxZoom then
    setCVar("cameraDistanceMaxZoomFactor", 2.6)
  elseif c.saved and c.saved.cameraDistanceMaxZoomFactor then
    setCVar("cameraDistanceMaxZoomFactor", c.saved.cameraDistanceMaxZoomFactor)
  end

  local shoulder = c.shoulder or 0
  local pitch = c.dynamicPitch and 1 or 0
  local pitchPad = c.pitchPad or 0.35
  local headBob = c.headBob or 0
  local npcFocus = c.npcFocus and 1 or 0

  if sit == "combat" then
    stopOrbit()
    if c.combatCenter then shoulder = 0 end
    headBob = math.min(headBob, 0.1)
    npcFocus = 0
  elseif sit == "cast" then
    shoulder = 0
    headBob = 0
    pitch = 1
    npcFocus = 0
  elseif sit == "instance" then
    shoulder = 0
    headBob = 0
    pitch = 0
    npcFocus = 0
  elseif sit == "taxi" then
    shoulder = 0
    headBob = 0
    pitch = 1
    npcFocus = 0
  elseif sit == "dialogue" then
    if c.npcFocus then
      if shoulder == 0 then shoulder = 0.6
      elseif shoulder > 0 then shoulder = math.min(1.5, shoulder + 0.3)
      else shoulder = math.max(-1.5, shoulder - 0.3) end
    end
    headBob = 0
  elseif sit == "mounted" then
    shoulder = shoulder * 0.5
  end

  setCVar("test_cameraDynamicPitch", pitch)
  setCVar("test_cameraDynamicPitchBaseFovPad", string.format("%.2f", pitchPad))
  setCVar("test_cameraDynamicPitchBaseFovPadFlying", string.format("%.2f", math.min(0.8, pitchPad + 0.2)))
  setCVar("test_cameraHeadMovementStrength", string.format("%.2f", headBob))
  setCVar("test_cameraTargetFocusInteractEnable", npcFocus)
  setCVar("test_cameraTargetFocusEnemyEnable", 0)
  setShoulderSmooth(shoulder, instant)

  if ns.RefreshIfShowing then ns.RefreshIfShowing("camera") end
  return sit
end

function cam.isOn() return db().on == true end
function cam.setOn(v)
  local c = db()
  c.on = v and true or false
  cam.apply(not c.on)
end

function cam.setPreset(name)
  if not PRESETS[name] then return false end
  local c = db()
  copyPreset(c, name)
  c.on = true
  cam.apply(false)
  return true
end

function cam.isOrbiting() return orbiting end
function cam.setOrbitSpeed(v)
  local c = db()
  c.orbitSpeed = clampOrbitSpeed(v)
  if orbiting and MoveViewRightStart then safe(MoveViewRightStart, c.orbitSpeed) end
  return c.orbitSpeed
end
function cam.previewOrbit()
  if orbiting then
    stopOrbit()
    if db().on then cam.apply(false) end
    return false
  end
  if inCombat() then return false end
  startOrbit(2.5) -- 2.5 + 0.5 failsafe = 3s preview
  if db().on then cam.apply(false) end
  return true
end
function cam.setOption(key, val)
  local c = db()
  c[key] = val
  c.preset = "custom"
  if key == "castOrbit" and not val then stopOrbit() end
  if c.on then cam.apply(false) end
end

function cam.resetToDefaults()
  local c = db()
  c.on = false
  applyDefaults()
  if ns.RefreshIfShowing then ns.RefreshIfShowing("camera") end
end

function cam.store() return db() end

------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------
local NPC_OPEN = {
  GOSSIP_SHOW = "gossip",
  QUEST_DETAIL = "quest",
  QUEST_PROGRESS = "quest",
  QUEST_COMPLETE = "quest",
  QUEST_GREETING = "greeting",
  MERCHANT_SHOW = "merchant",
  TRAINER_SHOW = "trainer",
  BANKFRAME_OPENED = "bank",
}
local NPC_CLOSE = {
  GOSSIP_CLOSED = "gossip",
  QUEST_FINISHED = "quest",
  MERCHANT_CLOSED = "merchant",
  TRAINER_CLOSED = "trainer",
  BANKFRAME_CLOSED = "bank",
}

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_CONTROL_LOST")
ev:RegisterEvent("PLAYER_CONTROL_GAINED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
pcall(ev.RegisterEvent, ev, "PLAYER_MOUNT_DISPLAY_CHANGED")
pcall(ev.RegisterEvent, ev, "UNIT_AURA")
for _, ce in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
  "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
  pcall(ev.RegisterEvent, ev, ce)
end
for e in pairs(NPC_OPEN) do pcall(ev.RegisterEvent, ev, e) end
for e in pairs(NPC_CLOSE) do pcall(ev.RegisterEvent, ev, e) end

local lastMounted = nil
ev:SetScript("OnEvent", function(_, event, unit)
  if event == "UNIT_AURA" then
    if unit ~= "player" then return end
    local m = isMounted()
    if m == lastMounted then return end
    lastMounted = m
  elseif event == "UNIT_SPELLCAST_START" then
    if unit ~= "player" then return end
    checkCastOrbit()
  elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_SUCCEEDED"
      or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
    if unit ~= "player" then return end
    if not orbiting then return end
    stopOrbit()
  end

  if NPC_OPEN[event] then
    openNpc[NPC_OPEN[event]] = true
  elseif NPC_CLOSE[event] then
    openNpc[NPC_CLOSE[event]] = nil
  elseif event == "PLAYER_REGEN_DISABLED" then
    stopOrbit()
  elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then
    openNpc = {}
    stopOrbit()
    lastMounted = isMounted()
    local cur = tonumber(getCVar("test_cameraOverShoulder"))
    if cur then shoulderCur = cur end
    cam.apply(true)
    return
  end

  if db().on then cam.apply(false) end
end)

------------------------------------------------------------------------------
-- Slash command (/cam and /ledger camera)
------------------------------------------------------------------------------
function ns.cameraCommand(arg)
  arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local c = db()
  if arg == "" then
    if ns.openLedgerTab then ns.openLedgerTab("camera") else say("camera is " .. (c.on and "on" or "off") .. ".") end
  elseif arg == "on" then
    cam.setOn(true)
    say("immersive camera on (" .. (PRESETS[c.preset] and PRESETS[c.preset].label or "Custom") .. " — " .. (SITUATION_LABEL[cam.currentSituation] or cam.currentSituation) .. ").")
  elseif arg == "off" then
    cam.setOn(false)
    say("immersive camera off (WoW defaults restored).")
  elseif arg == "reset" then
    cam.resetToDefaults()
    say("camera reset to WoW defaults.")
  elseif PRESETS[arg] then
    cam.setPreset(arg)
    say("camera preset: " .. PRESETS[arg].label .. ".")
  elseif arg:match("^speed%s+") then
    local n = tonumber(arg:match("^speed%s+([%d%.]+)"))
    if n then
      local s = cam.setOrbitSpeed(n)
      say("cast spin speed set to " .. string.format("%.2f", s) .. ".")
    else
      say("try /cam speed 0.16 (range 0.05 to 0.50)")
    end
  elseif arg == "preview" then
    cam.previewOrbit()
  elseif arg == "status" then
    say("camera: " .. (c.on and "on" or "off") .. ", preset " .. (c.preset or "custom")
      .. ", now " .. (SITUATION_LABEL[cam.currentSituation] or cam.currentSituation)
      .. ", shoulder " .. tostring(c.shoulder) .. ", free-look " .. (c.freeLook and "on" or "off") .. ".")
  else
    say("camera: /cam [on | off | subtle | scenic | cinematic | status | reset]")
  end
end

SLASH_FOREVERLEDGERCAM1 = "/cam"
SLASH_FOREVERLEDGERCAM2 = "/camera"
SlashCmdList.FOREVERLEDGERCAM = ns.cameraCommand

------------------------------------------------------------------------------
-- Tab UI
------------------------------------------------------------------------------
local function refresh() if ns.refreshLedger then ns.refreshLedger() end end

local SHOULDER_PICKS = {
  { label = "Left", val = -0.8, tip = "Over your left shoulder (-0.8)" },
  { label = "Center", val = 0, tip = "Centered behind your character (0)" },
  { label = "Subtle", val = 0.4, tip = "Slight right offset (0.4)" },
  { label = "Medium", val = 0.8, tip = "RPG over-the-shoulder (0.8)" },
  { label = "Wide", val = 1.2, tip = "Strong cinematic offset (1.2)" },
}

local SWAY_PICKS = {
  { label = "Off", val = 0, tip = "Completely steady camera" },
  { label = "Light", val = 0.15, tip = "Subtle breathing & stride sway (0.15)" },
  { label = "Medium", val = 0.25, tip = "Noticeable head movement (0.25)" },
}

local function near(a, b) return math.abs((tonumber(a) or 0) - b) < 0.02 end

local function getSpeedRow(parent)
  if parent.__flOrbitRow then return parent.__flOrbitRow end
  local T = ns.UI.THEME
  local row = CreateFrame("Frame", nil, parent, ns.UI.TEMPLATE)
  row:SetHeight(34)
  if row.SetBackdrop then
    row:SetBackdrop(ns.UI.BACKDROP)
    row:SetBackdropColor(T.panel[1], T.panel[2], T.panel[3], T.panel[4])
    row:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end

  local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  lbl:SetPoint("LEFT", 10, 0)
  lbl:SetText("Spin speed")
  lbl:SetTextColor(0.88, 0.85, 0.78)

  local valTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  valTxt:SetPoint("RIGHT", -78, 0)
  valTxt:SetWidth(36)
  valTxt:SetJustifyH("RIGHT")
  valTxt:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
  row.valTxt = valTxt

  local btn = ns.UI.MakeButton(row, 62, 22, "Preview", { tip = "Spin for 3 seconds at this speed (click again to stop)" })
  btn:SetPoint("RIGHT", -8, 0)
  btn:SetScript("OnClick", function()
    cam.previewOrbit()
    refresh()
  end)
  row.previewBtn = btn

  local sl = CreateFrame("Slider", nil, row, ns.UI.TEMPLATE)
  sl:SetPoint("LEFT", lbl, "RIGHT", 12, 0)
  sl:SetPoint("RIGHT", valTxt, "LEFT", -10, 0)
  sl:SetHeight(14)
  if sl.SetOrientation then sl:SetOrientation("HORIZONTAL") end
  if sl.SetMinMaxValues then sl:SetMinMaxValues(ORBIT_MIN_SPEED, ORBIT_MAX_SPEED) end
  if sl.SetValueStep then sl:SetValueStep(0.01) end
  if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
  if sl.SetBackdrop then
    sl:SetBackdrop(ns.UI.BACKDROP)
    sl:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    sl:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end
  local thumb = sl:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(12, 18)
  thumb:SetColorTexture(T.gold[1], T.gold[2], T.gold[3], 1)
  if sl.SetThumbTexture then sl:SetThumbTexture(thumb) end
  sl:SetScript("OnValueChanged", function(self, value)
    if self.__syncing then return end
    local s = cam.setOrbitSpeed(value)
    valTxt:SetText(string.format("%.2f", s))
  end)
  row.slider = sl

  parent.__flOrbitRow = row
  return row
end

local function render(frame)
  local ui = ns.UI.Begin(frame)
  local c = db()
  local sit = c.on and cam.detectSituation() or "off"
  local presetName = PRESETS[c.preset] and PRESETS[c.preset].label or "Custom"

  ui:Stats({
    { label = "Camera", value = c.on and "Active" or "Off", color = c.on and "green" or "grey" },
    { label = "Situation", value = SITUATION_LABEL[sit] or sit, color = SITUATION_COLOR[sit] or "grey" },
    { label = "Preset", value = c.on and presetName or "Default", color = c.on and "gold" or "grey" },
  })

  ui:Header("Immersive camera", "/cam")
  ui:Check({
    checked = c.on,
    label = "Enable immersive camera",
    right = "/cam on | off",
    color = "green",
    onClick = function(v) cam.setOn(v); refresh() end,
  })

  -- Presets
  ui:Header("Presets", "one-click camera feel")
  local presetBtns = {}
  for _, id in ipairs(PRESET_ORDER) do
    local p = PRESETS[id]
    presetBtns[#presetBtns + 1] = {
      text = p.label,
      color = (c.on and c.preset == id) and "gold" or "grey",
      tip = p.tip,
      onClick = function() cam.setPreset(id); refresh() end,
    }
  end
  ui:Buttons(presetBtns, 3)

  -- World look & feel
  ui:Header("Looking around the world")
  ui:Check({
    checked = c.freeLook,
    label = "Free-look while moving (never snap back behind you)",
    right = "cameraSmoothStyle 0",
    onClick = function(v) cam.setOption("freeLook", v); refresh() end,
  })
  ui:Check({
    checked = c.dynamicPitch,
    label = "Lift view toward the horizon (Dynamic Pitch)",
    right = "sees more sky & world",
    onClick = function(v) cam.setOption("dynamicPitch", v); refresh() end,
  })
  ui:Check({
    checked = c.maxZoom,
    label = "Extended max zoom distance",
    right = "2.6x zoom out",
    onClick = function(v) cam.setOption("maxZoom", v); refresh() end,
  })

  ui:Header("Over-the-shoulder angle")
  local sBtns = {}
  for _, s in ipairs(SHOULDER_PICKS) do
    sBtns[#sBtns + 1] = {
      text = s.label,
      color = near(c.shoulder, s.val) and "gold" or "grey",
      tip = s.tip,
      onClick = function() cam.setOption("shoulder", s.val); refresh() end,
    }
  end
  ui:Buttons(sBtns, 5)

  ui:Header("Head movement sway")
  local bBtns = {}
  for _, b in ipairs(SWAY_PICKS) do
    bBtns[#bBtns + 1] = {
      text = b.label,
      color = near(c.headBob, b.val) and "gold" or "grey",
      tip = b.tip,
      onClick = function() cam.setOption("headBob", b.val); refresh() end,
    }
  end
  ui:Buttons(bBtns, 3)

  -- Context-aware rules
  ui:Header("Automatic situations")
  ui:Check({
    checked = c.npcFocus,
    label = "Focus on NPCs when talking to quest givers & vendors",
    right = "great with voiceovers",
    onClick = function(v) cam.setOption("npcFocus", v); refresh() end,
  })
  ui:Check({
    checked = c.castOrbit,
    label = "Cinematic spin during long, safe casts (Hearthstone, portals, summons)",
    right = "4s+ out of combat",
    onClick = function(v) cam.setOption("castOrbit", v); refresh() end,
  })
  local speedRow = getSpeedRow(frame)
  if c.castOrbit then
    local spd = clampOrbitSpeed(c.orbitSpeed)
    speedRow.slider.__syncing = true
    if speedRow.slider.SetValue then speedRow.slider:SetValue(spd) end
    speedRow.slider.__syncing = false
    speedRow.valTxt:SetText(string.format("%.2f", spd))
    speedRow.previewBtn:SetText(orbiting and "Stop" or "Preview")
    ui:Place(speedRow, 34)
  else
    speedRow:Hide()
  end
  ui:Check({
    checked = c.combatCenter,
    label = "Center camera automatically during combat",
    right = "smoothly eases back",
    onClick = function(v) cam.setOption("combatCenter", v); refresh() end,
  })
  ui:Check({
    checked = c.instanceClassic,
    label = "Use classic centered camera in dungeons & raids",
    right = "clear sightlines",
    onClick = function(v) cam.setOption("instanceClassic", v); refresh() end,
  })

  ui:Header("Reset")
  ui:Card({
    icon = ICON,
    stripe = "grey",
    title = "Restore stock WoW camera",
    sub = "Turns off ActionCam and restores your original follow style.",
    button = {
      text = "Reset",
      tip = "Turn off immersive camera and restore defaults (/cam reset)",
      onClick = function() cam.resetToDefaults(); refresh() end,
    },
  })
  ui:Text("Tip: hold left-click to pan around while running or flying — with Free-look on, the camera stays where you point it instead of snapping back.", "small")
  ui:Finish()
end

ns.RegisterTab({ id = "camera", title = "Camera", order = 85, icon = ICON, render = render })
