-- Forever Ledger: Settings tab (/ledger settings), also reachable from Options > AddOns.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Settings.lua"] = true -- restart check (ForeverLedger.lua)

local ICONS = ns.UI.ICONS
local GEAR = "Interface\\Icons\\INV_Misc_Gear_01"
local NICE = { ForeverLedger = "Forever Ledger" }

local function refresh() if ns.refreshLedger then ns.refreshLedger() end end
local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function icons() return LibStub and LibStub("LibDBIcon-1.0", true) end

local function ago(t)
  local s = math.max(0, (time() or 0) - (t or 0))
  if s < 60 then return s .. "s ago" end
  if s < 3600 then return math.floor(s / 60) .. "m ago" end
  if s < 86400 then return math.floor(s / 3600) .. "h ago" end
  return math.floor(s / 86400) .. "d ago"
end

local function render(frame)
  local ui = ns.UI.Begin(frame)
  local bag = ns.bag
  local mm = ForeverLedgerDB and ForeverLedgerDB.minimap or {}
  local third = { label = "Edition", value = ns.EDITION == "public" and "Public" or "Personal", color = "blue" }

  ui:Stats({
    { label = "Version", value = ns.VERSION or "?", color = ns.restartNeeded and "red" or "gold" },
    { label = "In the bag", value = bag and (bag.count or 0) or 0, color = "blue" },
    third,
  })
  if ns.restartNeeded then
    ui:Card({ icon = ICONS.clock, stripe = "red", title = "Restart WoW to finish updating",
      sub = "/reload isn't enough when an addon adds files.", tag = "RESTART", tagColor = "red" })
  end

  -- Minimap
  ui:Header("Minimap")
  ui:Check({ checked = not mm.hide, label = "Show the Forever Ledger button",
    right = "/ledger minimap", onClick = function() if ns.toggleMinimap then ns.toggleMinimap() end; refresh() end })
  if bag then
    ui:Check({ checked = bag.isEnabled(), label = "Collect addon buttons into one bag button",
      right = "/ledger bag off", onClick = function(v) bag.setEnabled(v); refresh() end })
    ui:Check({ checked = not bag.stayOpen(), label = "Close the bag when the mouse leaves it",
      right = "right-click the bag", onClick = function(v) bag.stayOpen(not v); refresh() end })

    if bag.isEnabled() then
      local names = bag.names()
      ui:Header("Buttons in the bag", "unticked buttons stay on the minimap")
      local lib = icons()
      for _, n in ipairs(names) do
        local b = lib and lib:GetMinimapButton(n)
        local hidden = b and b.db and b.db.hide
        ui:Check({ checked = not bag.isExcluded(n), label = NICE[n] or n:gsub("_", " "),
          right = hidden and "hidden by its addon" or (bag.isExcluded(n) and "on the minimap" or "in the bag"),
          onClick = function(v) bag.setExcluded(n, not v); refresh() end })
      end
      if #names == 0 then ui:Text("No addon buttons found yet.", "small") end
    end
  end


  -- Camera
  local cam = ns.camera
  if cam then
    local c = cam.store()
    ui:Header("Immersive camera", "/cam")
    ui:Check({ checked = cam.isOn(), label = "Enable immersive camera (free-look, dynamic pitch, over-the-shoulder)",
      right = "/cam on | off", onClick = function(v) cam.setOn(v); refresh() end })
    ui:Card({ icon = "Interface\\Icons\\INV_Misc_Spyglass_03", stripe = cam.isOn() and "green" or "grey",
      title = "Camera settings & presets",
      sub = "Switch between Subtle, Scenic and Cinematic, or fine-tune combat, dungeon and NPC focus.",
      button = { text = "Open", tip = "Open the Camera tab (/cam)", onClick = function() if ns.openLedgerTab then ns.openLedgerTab("camera") end end } })
  end

  -- Combat nameplates
  local np = ns.nameplates
  if np then
    ui:Header("Combat nameplates", "/plates")
    ui:Check({ checked = np.isOn(), label = "Enable Obsidian & Gold combat nameplates (health/resource, casts, PvP)",
      right = "/plates on | off", onClick = function(v) np.setOn(v); refresh() end })
    ui:Card({ icon = "Interface\\Icons\\Ability_Warrior_BattleShout", stripe = np.isOn() and "green" or "grey",
      title = "Nameplate style & clarity options",
      sub = "Pick Compact, Balanced or Bold, tune health/resource numbers, threat, debuffs and PvP badges.",
      button = { text = "Open", tip = "Open the Nameplates tab (/plates)", onClick = function() if ns.openLedgerTab then ns.openLedgerTab("nameplates") end end } })
  end

  -- HUD & Panels
  local hud = ns.hud
  if hud then
    ui:Header("HUD & Movable Panels", "/hud")
    ui:Check({ checked = hud.isOn(), label = "Enable Obsidian & Gold HUD declutter, Info Bar & movable native panels",
      right = "/hud on | off", onClick = function(v) hud.setOn(v); refresh() end })
    ui:Card({ icon = "Interface\\Icons\\INV_Misc_Map_01", stripe = hud.isOn() and "green" or "grey",
      title = "HUD layout, presets & native panels",
      sub = "Drag & scale Professions and all native panels, smart-fade bars, Info Bar, Minimap and Tooltips.",
      button = { text = "Open", tip = "Open the HUD & Panels tab (/hud)", onClick = function() if ns.openLedgerTab then ns.openLedgerTab("hud") end end } })
  end

  -- Antics
  local an = ns.antics
  if an then
    local lo, hi = an.range()
    ui:Header("Antics", "random emotes while you play")
    ui:Check({ checked = an.isOn(), label = "Emote at random times (every " .. lo .. "-" .. hi .. " minutes)",
      right = "/ledger antics every 10-30", onClick = function(v) an.setOn(v); refresh() end })
    if an.isOn() then
      for _, e in ipairs(an.ALL) do
        ui:Check({ checked = an.hasEmote(e[1]), label = e[2]:gsub("^%l", string.upper),
          right = "/" .. e[2], onClick = function(v) an.setEmote(e[1], v); refresh() end })
      end
      ui:Text("Skipped during combat, while dead, AFK, on a flight path or in a cutscene. /ledger antics now does one right away.", "small")
    end
    if an.translate then
      local lang = an.tongueLang()
      ui:Header("Forgotten tongues", "/tongue <words>")
      local picks = {}
      for _, l in ipairs(an.LANGS) do
        picks[#picks + 1] = { text = l.name, color = l.id == lang.id and "gold" or "grey",
          tip = l.mutter .. "\n|cff8f8f8f" .. an.translate("The shadows answer my call", l.id) .. "|r",
          onClick = function() an.setTongueLang(l.id); refresh() end }
      end
      ui:Buttons(picks, 3)
      ui:Check({ checked = an.tongueEmote(), label = "Mutter first (\"" .. lang.mutter .. "\")",
        right = "say/yell, once per 10 min", onClick = function(v) an.setTongueEmote(v); refresh() end })
      ui:Check({ checked = an.tongueShow(), label = "Show translations under tongue lines",
        right = "only you and addon users", onClick = function(v) an.setTongueShow(v); refresh() end })
      ui:Check({ checked = an.tongueTagOn(), label = "Start lines with a [" .. lang.name .. "] tag, like a real language",
        right = "/tongue tag on|off", onClick = function(v) an.setTongueTagOn(v); refresh() end })
      ui:KV("Example", (an.tongueTagOn() and "[" .. lang.name .. "] " or "") .. an.translate("The shadows answer my call"))
      ui:Text("/tongue speaks in whatever chat your chat box is on. Pick one with /tongue p, g, s, y, r or a channel number, e.g. /tongue 6 hello. /tongue titan hello speaks one line in another tongue.", "small")
    end
  end

  -- Advice
  local d = ns.dismissedStore and ns.dismissedStore() or {}
  local nd = count(d)
  ui:Header("Advice")
  ui:Card({ icon = ICONS.star, stripe = nd > 0 and "orange" or "grey", title = "Dismissed advice",
    sub = nd > 0 and (nd .. " item" .. (nd > 1 and "s" or "") .. " hidden from Next moves (they return on their own after 7 days)")
      or "Nothing dismissed.",
    dim = nd == 0,
    button = nd > 0 and { text = "Restore", tip = "Bring back every dismissed item", onClick = function()
      for k in pairs(d) do d[k] = nil end
      refresh()
    end } or nil })

  -- Website (personal edition only)
  if ns.WEBSITE then
  ui:Header("Website")
  ui:Card({ icon = ICONS.book, stripe = "blue", title = "Copy text for the website",
    sub = "Paste it into the Forever Ledger site's import box.",
    button = { text = "Copy", tip = "Open the copy box (/ledger copy)", onClick = function() if ns.showExport then ns.showExport() end end } })
  ui:Card({ icon = ICONS.clock, stripe = "blue", title = "Save a snapshot now",
    sub = "Written to disk on your next /reload or logout, for the website's file import.",
    button = { text = "Save", tip = "Update the snapshot (/ledger save)", onClick = function()
      if ns.capture then ns.capture() end
      if ns.say then ns.say("snapshot updated. It's written to disk on your next /reload or logout.") end
    end } })

  end

  ui:Header("Slash commands")
  for _, line in ipairs(ns.HELP or {}) do ui:KV(line[1], line[2]) end
  ui:Finish()
end

ns.RegisterTab({ id = "settings", title = "Settings", order = 95, icon = GEAR, render = render })

-- Options > AddOns > Forever Ledger: a small page that opens the real settings tab.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  local page = CreateFrame("Frame")
  local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Forever Ledger " .. (ns.VERSION or ""))
  local text = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  text:SetText("All settings live in the ledger window's Settings tab.")
  local btn = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  btn:SetSize(200, 26)
  btn:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
  btn:SetText("Open Forever Ledger settings")
  btn:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel.Hide then SettingsPanel:Hide() end
    ns.openLedgerTab("settings")
  end)
  local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, page, "Forever Ledger")
  if ok and category then pcall(Settings.RegisterAddOnCategory, category) end
end)
