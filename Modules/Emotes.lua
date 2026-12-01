-- Forever Ledger: Emotes tab (/emotes or /ledger emotes). A grid of buttons, one click = one emote.
-- Each click is your own keypress, so it's the same as typing /wave. Right-click a button to pin it
-- to Favorites at the top. Emotes aim at your target like the slash commands do, unless you untick
-- "Aim at my target". Auto-discovers every emote token the client supports for search and "All emotes".
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Emotes.lua"] = true -- restart check (ForeverLedger.lua)

local ICON = "Interface\\Icons\\Ability_Warrior_BattleShout"

-- { token for DoEmote, label }. Tokens are the emote's slash command in capitals.
local GROUPS = {
  { "Warlock vibes", "purple", {
    { "CACKLE", "Cackle" }, { "GLOAT", "Gloat" }, { "THREATEN", "Threaten" }, { "GROWL", "Growl" },
    { "ROAR", "Roar" }, { "TAUNT", "Taunt" }, { "EYE", "Eye" }, { "GRIN", "Grin" },
  } },
  { "Friendly", "green", {
    { "WAVE", "Wave" }, { "HELLO", "Hello" }, { "BYE", "Bye" }, { "THANK", "Thank" },
    { "BOW", "Bow" }, { "CHEER", "Cheer" }, { "APPLAUD", "Applaud" }, { "HUG", "Hug" },
    { "SALUTE", "Salute" }, { "WELCOME", "Welcome" }, { "CONGRATULATE", "Congrats" }, { "NOD", "Nod" },
  } },
  { "Funny", "gold", {
    { "DANCE", "Dance" }, { "FART", "Fart" }, { "BURP", "Burp" }, { "SNEEZE", "Sneeze" },
    { "CHICKEN", "Chicken" }, { "FLEX", "Flex" }, { "SILLY", "Joke" }, { "TRAIN", "Train" },
    { "NOSEPICK", "Nosepick" }, { "DROOL", "Drool" }, { "TICKLE", "Tickle" }, { "POKE", "Poke" },
  } },
  { "Rude", "red", {
    { "RUDE", "Rude" }, { "SPIT", "Spit" }, { "SLAP", "Slap" }, { "LAUGH", "Laugh" },
    { "ROFL", "ROFL" }, { "BONK", "Bonk" }, { "SHOO", "Shoo" }, { "BORED", "Bored" },
  } },
  { "Moods", "blue", {
    { "CRY", "Cry" }, { "SIGH", "Sigh" }, { "SHRUG", "Shrug" }, { "SHY", "Shy" },
    { "COWER", "Cower" }, { "BEG", "Beg" }, { "GROVEL", "Grovel" }, { "VICTORY", "Victory" },
    { "SIT", "Sit" }, { "SLEEP", "Sleep" }, { "KNEEL", "Kneel" }, { "YAWN", "Yawn" },
  } },
  { "Battle calls (voice)", "orange", {
    { "CHARGE", "Charge" }, { "ATTACKMYTARGET", "Attack" }, { "OPENFIRE", "Open fire" }, { "INCOMING", "Incoming" },
    { "OOM", "Out of mana" }, { "HEALME", "Heal me" }, { "FOLLOW", "Follow" }, { "WAIT", "Wait" },
  } },
}

local LABEL, CURATED = {}, {}
for _, g in ipairs(GROUPS) do
  for _, e in ipairs(g[3]) do
    LABEL[e[1]] = e[2]
    CURATED[e[1]] = g[2]
  end
end

-- Auto-discover every built-in emote from the WoW client (EMOTE1_TOKEN..N + hash_EmoteTokenList).
local allCache, extraCache, cmdCache
local function niceLabel(token, cmd)
  if LABEL[token] then return LABEL[token] end
  local s = (type(cmd) == "string" and cmd:gsub("^/", "")) or token:lower()
  s = s:gsub("^%l", string.upper)
  return s
end

local function discoverEmotes()
  if allCache then return allCache, extraCache end
  local byToken, cmds = {}, {}
  local function add(tok, cmd)
    if type(tok) ~= "string" then return end
    tok = tok:upper():gsub("^%s+", ""):gsub("%s+$", "")
    if tok == "" or tok == "UNUSED" or tok:find("%s") then return end
    if type(cmd) == "string" and cmd ~= "" and not cmds[tok] then cmds[tok] = cmd end
    if not byToken[tok] then byToken[tok] = { tok, niceLabel(tok, cmds[tok]) } end
  end
  for _, g in ipairs(GROUPS) do
    for _, e in ipairs(g[3]) do add(e[1], "/" .. e[1]:lower()) end
  end
  local limit = math.max(tonumber(MAXEMOTEINDEX) or 0, 600)
  for i = 1, limit do
    local tok = _G["EMOTE" .. i .. "_TOKEN"]
    if tok then add(tok, _G["EMOTE" .. i .. "_CMD1"]) end
  end
  if type(hash_EmoteTokenList) == "table" then
    for cmd, tok in pairs(hash_EmoteTokenList) do add(tok, cmd) end
  end
  allCache, extraCache, cmdCache = {}, {}, cmds
  for tok, entry in pairs(byToken) do
    entry[2] = niceLabel(tok, cmds[tok])
    allCache[#allCache + 1] = entry
    if not CURATED[tok] then extraCache[#extraCache + 1] = entry end
  end
  local byName = function(a, b) return a[2]:lower() < b[2]:lower() end
  table.sort(allCache, byName)
  table.sort(extraCache, byName)
  return allCache, extraCache
end

local function db()
  ForeverLedgerDB = ForeverLedgerDB or {}
  local e = ForeverLedgerDB.emotes
  if type(e) ~= "table" then e = {}; ForeverLedgerDB.emotes = e end
  if type(e.fav) ~= "table" then e.fav = {} end
  if e.aim == nil then e.aim = true end
  return e
end

local emotes = {}
ns.emotes = emotes
emotes.GROUPS = GROUPS
emotes.discover = discoverEmotes

function emotes.play(token)
  if not DoEmote then return false end
  local ok, res
  if db().aim then ok, res = pcall(DoEmote, token) else ok, res = pcall(DoEmote, token, "none") end
  if not ok or res == false then
    if ns.say then ns.say("this client doesn't know /" .. token:lower() .. ".") end
    return false
  end
  return true
end

function emotes.isFav(token) return db().fav[token] and true or false end
function emotes.toggleFav(token)
  local f = db().fav
  if f[token] then f[token] = nil else f[token] = true end
  ns.RefreshIfShowing("emotes")
end
function emotes.aim() return db().aim end
function emotes.setAim(v) db().aim = v and true or false end

local showAll = false
local filterText = ""

local function button(token, label, color)
  local slash = (cmdCache and cmdCache[token]) or ("/" .. token:lower())
  return { text = label, color = color,
    tip = slash .. "\n|cff8f8f8fRight-click: " .. (emotes.isFav(token) and "remove from" or "add to") .. " Favorites|r",
    onClick = function() emotes.play(token) end,
    onRightClick = function() emotes.toggleFav(token) end }
end

local function buildSearch(frame)
  if frame.em_search then return frame.em_search end
  local UI = ns.UI
  local T = UI and UI.THEME
  local w = ns.CONTENT_WIDTH or 450
  local row = CreateFrame("Frame", nil, frame)
  row:SetSize(w, 24)
  local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  lbl:SetPoint("LEFT", 4, 0)
  lbl:SetText("Search:")
  lbl:SetTextColor(0.66, 0.69, 0.74)

  local box = CreateFrame("Frame", nil, row, UI and UI.TEMPLATE)
  box:SetPoint("LEFT", 52, 0)
  box:SetSize(w - 114, 22)
  if box.SetBackdrop and UI and UI.BACKDROP and T then
    box:SetBackdrop(UI.BACKDROP)
    box:SetBackdropColor(T.inset[1], T.inset[2], T.inset[3], T.inset[4])
    box:SetBackdropBorderColor(T.border[1], T.border[2], T.border[3], T.border[4])
  end
  local eb = CreateFrame("EditBox", nil, box)
  eb:SetPoint("TOPLEFT", 6, -2)
  eb:SetPoint("BOTTOMRIGHT", -6, 2)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(40)
  eb:SetFontObject(ChatFontNormal)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnTextChanged", function(self, user)
    if not user then return end
    filterText = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    ns.RefreshIfShowing("emotes")
  end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() eb:SetFocus() end)

  local clr = (UI and UI.MakeButton) and UI.MakeButton(row, 54, 22, "Clear")
    or CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  clr:SetSize(54, 22)
  clr:SetPoint("RIGHT", 0, 0)
  clr:SetText("Clear")
  clr:SetScript("OnClick", function()
    filterText = ""
    eb:SetText("")
    eb:ClearFocus()
    ns.RefreshIfShowing("emotes")
  end)
  row.edit, row.clear = eb, clr
  frame.em_search = row
  return row
end

local function render(frame)
  local ui = ns.UI.Begin(frame)
  local allEmotes, extraEmotes = discoverEmotes()
  local favs, favSeen = {}, {}
  for _, g in ipairs(GROUPS) do
    for _, e in ipairs(g[3]) do
      if emotes.isFav(e[1]) then favSeen[e[1]] = true; favs[#favs + 1] = button(e[1], e[2]) end
    end
  end
  for _, e in ipairs(extraEmotes) do
    if emotes.isFav(e[1]) and not favSeen[e[1]] then favs[#favs + 1] = button(e[1], e[2]) end
  end
  local tname = UnitExists and UnitExists("target") and UnitName("target")

  ui:Stats({
    { label = "Emotes", value = #allEmotes, color = "gold",
      tooltip = #extraEmotes > 0 and ("60 curated + " .. #extraEmotes .. " discovered from the client") or nil },
    { label = "Favorites", value = #favs, color = #favs > 0 and "green" or "grey" },
    { label = "Aimed at", value = (emotes.aim() and tname) or "nobody", color = (emotes.aim() and tname) and "blue" or "grey" },
  })
  ui:Check({ checked = emotes.aim(), label = "Aim at my target (like typing /wave)",
    right = tname and ("target: " .. tname) or "no target",
    onClick = function(v) emotes.setAim(v); ns.RefreshIfShowing("emotes") end })

  local search = buildSearch(frame)
  search.clear:SetShown(filterText ~= "")
  ui:Place(search, 24)

  if filterText ~= "" then
    local matches = {}
    for _, e in ipairs(allEmotes) do
      local slash = (cmdCache and cmdCache[e[1]]) or ("/" .. e[1]:lower())
      if e[2]:lower():find(filterText, 1, true) or e[1]:lower():find(filterText, 1, true) or slash:lower():find(filterText, 1, true) then
        matches[#matches + 1] = button(e[1], e[2], CURATED[e[1]])
      end
    end
    ui:Header("Search results", #matches .. " matching \"" .. filterText .. "\"")
    if #matches > 0 then ui:Buttons(matches, 4) else ui:Text("No emotes match \"" .. filterText .. "\".", "small") end
    ui:Finish()
    return
  end

  ui:Header("Favorites", #favs > 0 and (#favs .. " pinned") or "right-click any button to pin it")
  if #favs > 0 then ui:Buttons(favs, 4) else ui:Text("Nothing pinned yet.", "small") end

  for _, g in ipairs(GROUPS) do
    ui:Header(g[1])
    local list = {}
    for _, e in ipairs(g[3]) do list[#list + 1] = button(e[1], e[2], g[2]) end
    ui:Buttons(list, 4)
  end

  if showAll and #extraEmotes > 0 then
    ui:Header("All other emotes", #extraEmotes .. " from client")
    local list = {}
    for _, e in ipairs(extraEmotes) do list[#list + 1] = button(e[1], e[2]) end
    ui:Buttons(list, 4)
  elseif #extraEmotes > 0 then
    ui:Text("There are " .. #extraEmotes .. " more emotes in the client. Use Search above or click \"All emotes\" below to browse them.", "small")
  end

  ui:Text("Battle calls play your character's voice line too. /emotes opens this tab.", "small")
  ui:Finish()
end

ns.RegisterTab({
  id = "emotes", title = "Emotes", order = 60, icon = ICON, render = render,
  toggle = {
    label = function()
      local _, extra = discoverEmotes()
      if #extra == 0 then return showAll and "Curated only" or "All emotes" end
      return showAll and "Curated only" or ("All emotes (+" .. #extra .. ")")
    end,
    onClick = function() showAll = not showAll end,
  },
})

local watch = CreateFrame("Frame")
watch:RegisterEvent("PLAYER_TARGET_CHANGED")
watch:SetScript("OnEvent", function() ns.RefreshIfShowing("emotes") end)

SLASH_FLEMOTES1 = "/emotes"
SlashCmdList.FLEMOTES = function() if ns.openLedgerTab then ns.openLedgerTab("emotes") end end
