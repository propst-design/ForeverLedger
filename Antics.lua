-- Forever Ledger: antics. Your character sneezes, farts, burps and so on at random times.
-- /ledger antics [on|off|now|every <min>-<max>|list|help]; also in the Settings tab.
-- Starts on in the personal edition and off in the public one (strangers opt in).
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Antics.lua"] = true -- restart check (ForeverLedger.lua)

-- Emote tokens (what DoEmote takes) and what they look like in chat.
local ALL = {
  { "SNEEZE", "sneeze" }, { "FART", "fart" }, { "BURP", "burp" }, { "COUGH", "cough" },
  { "YAWN", "yawn" }, { "SIGH", "sigh" }, { "SCRATCH", "scratch" }, { "STRETCH", "stretch" },
  { "GROAN", "groan" }, { "SNIFF", "sniff" },
}
local DEFAULT_ON = { SNEEZE = true, FART = true, BURP = true, COUGH = true, YAWN = true }

local function say(msg) if ns.say then ns.say(msg) end end

local function db()
  ForeverLedgerDB = ForeverLedgerDB or {}
  local a = ForeverLedgerDB.antics
  if type(a) ~= "table" then
    a = { on = ns.EDITION ~= "public", min = 8, max = 25, emotes = {} }
    for k in pairs(DEFAULT_ON) do a.emotes[k] = true end
    ForeverLedgerDB.antics = a
  end
  a.min = math.max(1, tonumber(a.min) or 8)
  a.max = math.max(a.min, tonumber(a.max) or 25)
  a.emotes = a.emotes or {}
  return a
end

local antics = { ALL = ALL }
ns.antics = antics
local timerGen = 0 -- bumping it cancels the waiting timer

local function chosen()
  local list = {}
  for _, e in ipairs(ALL) do if db().emotes[e[1]] then list[#list + 1] = e[1] end end
  return list
end

-- Guarded boolean test: WoW Forever can return "secret" booleans (e.g. UnitIsAFK in restricted states)
-- that error if used directly in an `if`. Treat unreadable secret values as false.
local function flag(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, ...)
  if not ok or v == nil then return false end
  if ns.readable and not ns.readable(v) then return false end
  return v and true or false
end

-- Not while it would be rude or weird: combat, dead, AFK, on a taxi, or in a cutscene.
local function blocked()
  if flag(InCombatLockdown) then return "combat" end
  if flag(UnitIsDeadOrGhost, "player") then return "dead" end
  if flag(UnitIsAFK, "player") then return "afk" end
  if flag(UnitOnTaxi, "player") then return "taxi" end
  if flag(InCinematic) or (MovieFrame and flag(MovieFrame.IsShown, MovieFrame)) then return "cinematic" end
  return nil
end

function antics.doOne(force)
  local list = chosen()
  if #list == 0 then return false, "no emotes picked" end
  if not force then local why = blocked(); if why then return false, why end end
  local token = list[math.random(#list)]
  if not DoEmote then return false, "no DoEmote" end
  local ok = pcall(DoEmote, token, "none") -- "none": sneeze into the air, not at your target
  antics.last = token
  return ok, token
end

local schedule
local function fire(gen)
  if gen ~= timerGen or not db().on then return end
  local ok, why = antics.doOne(false)
  if not ok and (why == "combat" or why == "dead" or why == "taxi" or why == "cinematic") then
    if C_Timer then C_Timer.After(30, function() fire(gen) end) end -- try again soon
    return
  end
  schedule()
end

function schedule()
  timerGen = timerGen + 1
  local a = db()
  if not (a.on and C_Timer) then return end
  local gen = timerGen
  local secs = math.random(a.min * 60, a.max * 60)
  antics.nextAt = (time() or 0) + secs
  C_Timer.After(secs, function() fire(gen) end)
end
antics.schedule = schedule

function antics.isOn() return db().on == true end
function antics.setOn(v) db().on = v and true or false; schedule() end
function antics.setEmote(token, v) db().emotes[token] = v and true or nil end
function antics.hasEmote(token) return db().emotes[token] == true end
function antics.range() local a = db(); return a.min, a.max end
function antics.setRange(lo, hi)
  local a = db()
  lo, hi = tonumber(lo), tonumber(hi or lo)
  if not lo then return false end
  a.min, a.max = math.max(1, math.floor(lo)), math.max(1, math.floor(hi or lo))
  if a.max < a.min then a.min, a.max = a.max, a.min end
  schedule()
  return true
end

function ns.anticsCommand(arg)
  arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local a = db()
  if arg == "on" then antics.setOn(true); say("antics on: a random emote every " .. a.min .. "-" .. a.max .. " minutes.")
  elseif arg == "off" then antics.setOn(false); say("antics off.")
  elseif arg == "now" then
    local ok, why = antics.doOne(true)
    if not ok then say("couldn't emote: " .. tostring(why)) end
  elseif arg:match("^every") then
    local lo, hi = arg:match("^every%s+(%d+)%s*%-?%s*(%d*)")
    if lo and antics.setRange(lo, hi ~= "" and hi or lo) then say("antics: every " .. a.min .. "-" .. a.max .. " minutes.")
    else say("try /ledger antics every 10-30") end
  elseif arg == "list" then
    local names = {}
    for _, e in ipairs(ALL) do names[#names + 1] = (a.emotes[e[1]] and "|cff9fd7ff" or "|cff777777") .. e[2] .. "|r" end
    say("antics (" .. (a.on and "on" or "off") .. ", every " .. a.min .. "-" .. a.max .. " min): " .. table.concat(names, ", ") .. ". Pick them in /ledger settings.")
  elseif arg:match("^%a+$") and arg ~= "help" then
    local token = arg:upper()
    for _, e in ipairs(ALL) do if e[1] == token then
      antics.setEmote(token, not antics.hasEmote(token))
      say(e[2] .. (antics.hasEmote(token) and " added to" or " removed from") .. " your antics.")
      return
    end end
    say("\"" .. arg .. "\" isn't one of the antics. /ledger antics list shows them.")
  else
    say("antics: /ledger antics on | off | now | every 10-30 | list | <emote> (toggles one)")
  end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(_, event)
  if event ~= "PLAYER_LOGIN" then return end
  db()
  schedule()
end)

-- ---------------------------------------------------------------- forgotten tongues
-- /tongue <text> says it in a made-up language no playable race speaks. Each English word always
-- turns into the same fake word of the same length, so it reads like one of WoW's real languages.
-- You send it yourself (one keypress = one message), in whatever chat your chat box is on, or:
-- /tongue s|y|p|g|r <text>, /tongue 6 <text>, /tongue draconic <text>. /tongue lang picks a language.
-- Players with Forever Ledger see the translation under the line; nobody else can read it.
-- Every syllable set is made up here: nothing is copied from Blizzard's language word lists.
local LANGS = {
  { id = "demonic", name = "Demonic", mutter = "mutters in a guttural, demonic tongue...",
    one = { "a", "o", "u", "x", "k", "z" },
    onset = { "k", "kr", "th", "z", "zh", "g", "gr", "x", "dr", "kh", "r", "m", "n", "sk", "az", "or", "ul", "v" },
    vowel = { "a", "o", "u", "e", "a", "o", "aa", "ue", "i", "or" },
    coda = { "", "", "x", "th", "k", "r", "z", "g", "n", "rak", "gar", "zul", "mos", "kar" } },
  { id = "draconic", name = "Draconic", mutter = "rumbles something in an ancient, draconic tongue...",
    one = { "a", "y", "o", "e", "s", "v" },
    onset = { "dr", "th", "v", "k", "s", "r", "n", "g", "sh", "x", "l", "z", "ch", "ny" },
    vowel = { "a", "o", "e", "i", "ae", "au", "y", "a", "ei" },
    coda = { "", "", "x", "s", "th", "r", "n", "k", "rath", "dor", "vax", "gos", "nyx" } },
  { id = "titan", name = "Titan", mutter = "intones something in a deep, resonant tongue...",
    one = { "a", "o", "u", "e", "i", "m" },
    onset = { "t", "k", "h", "m", "n", "r", "l", "s", "th", "d", "b", "a", "o", "u", "kh" },
    vowel = { "a", "o", "u", "e", "i", "ah", "ou", "eu", "aa" },
    coda = { "", "", "", "n", "m", "r", "s", "l", "dar", "mun", "ros", "tok", "hal" } },
  { id = "kalimag", name = "Kalimag", mutter = "speaks in a crackling, elemental tongue...",
    one = { "a", "u", "k", "g", "o", "i" },
    onset = { "k", "g", "t", "b", "kh", "gr", "zz", "sh", "r", "f", "p", "h", "kr", "bh" },
    vowel = { "a", "u", "o", "i", "aa", "uu", "a" },
    coda = { "", "k", "g", "sh", "z", "t", "ff", "rr", "kak", "zuk", "gor", "mak" } },
  { id = "shathyar", name = "Shath'Yar", mutter = "whispers in a slithering, maddening tongue...",
    one = { "y", "h", "a", "o", "g", "n" },
    onset = { "sh", "th", "y", "g", "n", "h", "z", "ph", "k", "q", "az", "ul", "ny", "gh" },
    vowel = { "a", "o", "u", "yo", "ag", "oth", "ii", "e", "aa" },
    coda = { "", "", "th", "g", "n", "sh", "h", "rr", "zz", "ath", "oth", "yar", "ghl" } },
  { id = "nerubian", name = "Nerubian", mutter = "clicks and hisses in a chittering tongue...",
    one = { "i", "k", "x", "e", "t", "z" },
    onset = { "k", "t", "x", "z", "s", "ch", "tch", "kk", "n", "r", "sk", "tz", "ik" },
    vowel = { "i", "e", "a", "ee", "ix", "u", "i" },
    coda = { "", "k", "x", "t", "s", "ss", "ch", "kk", "rix", "nek", "tik", "zik" } },
}
local BY_ID = {}
for i, l in ipairs(LANGS) do l.index = i - 1; BY_ID[l.id] = l end
BY_ID["shath'yar"] = BY_ID.shathyar
antics.LANGS = LANGS

-- Each class starts with the tongue that fits it best; change it any time.
local CLASS_LANG = { WARLOCK = "demonic", SHAMAN = "kalimag", PRIEST = "shathyar", MAGE = "draconic",
  DRUID = "draconic", PALADIN = "titan", WARRIOR = "titan", HUNTER = "nerubian", ROGUE = "nerubian" }
local PREFIX = "FLTongue"

local function tdb()
  local a = db()
  if a.tongueEmote == nil then a.tongueEmote = true end
  if a.tongueShow == nil then a.tongueShow = true end
  if a.tongueTagOn == nil then a.tongueTagOn = a.tongueTag ~= "" end -- older versions: tongueTag "" meant off
  if not BY_ID[a.tongueLang or ""] then
    local cls = UnitClass and select(2, UnitClass("player"))
    a.tongueLang = CLASS_LANG[cls or ""] or "demonic"
  end
  return a
end

local function hash(s)
  local h = 7
  for i = 1, #s do h = (h * 31 + s:byte(i)) % 2147483647 end
  return h
end

-- Like WoW's own languages: every word becomes a fake word with exactly as many letters, picked by
-- hashing the word from a fixed list of fake words for that length. Short lengths have small lists,
-- so common short words repeat ("lol" -> "kek" style) and it reads like a real language.
local function rng(h) return (h * 48271) % 2147483647 end -- small multiplier: stays exact in Lua numbers

local function build(lang, len, seed)
  local h, s = seed, ""
  while #s < len do
    h = rng(h); local on = lang.onset[h % #lang.onset + 1]
    h = rng(h); local vo = lang.vowel[h % #lang.vowel + 1]
    h = rng(h); local co = lang.coda[h % #lang.coda + 1]
    s = s .. on .. vo .. co
  end
  s = s:sub(1, len)
  if len >= 6 then -- one apostrophe inside long words, still the same length
    h = rng(h)
    local cut = 3 + h % (len - 4)
    s = s:sub(1, cut - 1) .. "'" .. s:sub(cut + 1)
  end
  return s
end

-- Fake words must not be real English ("not", "go"), or the illusion breaks.
local ENGLISH = {}
for w in ("an at be by do go he if in is it me my no of oh ok on or so to up us we ax ox ma la ha hi ow yo " ..
  "the and you for are but not had his her was one our out can use man new now old see two way who boy did its let put say " ..
  "she too how any day get has him may run set try ask big end far few got red sun sat war ran ago art arm bad bag bat bed " ..
  "box bus car cat cow cry cup cut dog dry ear eat egg eye fan fat fit fix fly fox fun gas god gun guy hat hit hot ice job " ..
  "key kid kit lag lay leg lie lip lot low mad mix mob mud net nor nut odd oil own pay pen pet pie pig pot raw rod rot row " ..
  "rub sad sea sex shy sit six sky son tax tea ten tie tip toe top toy van wet win won yes yet zoo zap orc ore ogre dork " ..
  "kurt goth dude rude dark doom gore rage kill dead dumb grub drag drug grog moron git skit rue zag gig " ..
  "hah huh hum ah eh uh um am as ye ya tu da di la lo sha she shy than then thin this thus tick tock tusk task " ..
  "dose dot tot nun none noon moon moan loan lean neat seat sick sock sack kiss kick tuck duck dusk husk " ..
  "dead deed seed send sent rent tent test text taxi exit next nix six sex sax tax tux ass hoe ho"):gmatch("%a+") do ENGLISH[w] = true end

local POOLS = {}
local function pool(len, lang)
  lang = lang or BY_ID[tdb().tongueLang]
  local byLen = POOLS[lang.id]
  if not byLen then byLen = { [1] = lang.one }; POOLS[lang.id] = byLen end
  local p = byLen[len]
  if p then return p end
  p = {}
  local size, seen, i = (len == 2 and 16 or 48), {}, 0
  while #p < size and i < size * 20 do
    i = i + 1
    local w = build(lang, len, len * 7919 + i * 104729 + lang.index * 15485863)
    if not seen[w] and not ENGLISH[w] then seen[w] = true; p[#p + 1] = w end
  end
  byLen[len] = p
  return p
end
antics.tonguePool = pool

-- One English word -> one fake word of the same length, always the same (per language).
local function fakeWord(w, lang)
  local lw = w:lower()
  local p = pool(#lw, lang)
  local word = p[hash(lw) % #p + 1]
  if #w > 1 and w == w:upper() then word = word:upper()
  elseif w:match("^%u") then word = word:sub(1, 1):upper() .. word:sub(2) end
  return word
end

function antics.translate(text, langId)
  local lang = BY_ID[langId or ""] or BY_ID[tdb().tongueLang]
  local out = text:gsub("%a+", function(w) return fakeWord(w, lang) end) -- punctuation stays put
  return (out:gsub("^%l", string.upper))
end

-- Split at spaces into chat-sized pieces (WoW allows 255 bytes per message).
local function split(text, size)
  local out = {}
  while #text > size do
    local cut = text:sub(1, size):match(".*() ") or size + 1
    out[#out + 1] = text:sub(1, cut - 1)
    text = text:sub(cut + 1)
  end
  out[#out + 1] = text
  return out
end

-- Where to speak: an explicit s/y/p/g/r/<channel#> first word, else whatever the chat box is on.
local SHORT = { s = "SAY", say = "SAY", y = "YELL", yell = "YELL", p = "PARTY", party = "PARTY",
  g = "GUILD", guild = "GUILD", r = "RAID", raid = "RAID" }
local function target(text)
  local first, rest = text:match("^(%S+)%s+(.+)$")
  if first then
    if SHORT[first:lower()] then return SHORT[first:lower()], nil, rest end
    if first:match("^%d+$") then return "CHANNEL", tonumber(first), rest end
  end
  local eb = (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) or (ChatEdit_GetLastActiveWindow and ChatEdit_GetLastActiveWindow())
  local kind = eb and eb.GetAttribute and eb:GetAttribute("chatType")
  if kind == "CHANNEL" then return kind, eb:GetAttribute("channelTarget"), text end
  if kind == "WHISPER" then return kind, eb:GetAttribute("tellTarget"), text end
  if kind == "SAY" or kind == "YELL" or kind == "PARTY" or kind == "GUILD" or kind == "RAID" or kind == "INSTANCE_CHAT" then return kind, nil, text end
  return "SAY", nil, text
end

-- Translations we know: "<sender>|<fake text>" -> English. Ours, plus ones friends' addons send us.
local CACHE_MAX = 200
local known, knownRing = {}, {}
local function putBounded(tbl, ring, k, v)
  if tbl[k] == nil then
    if #ring >= CACHE_MAX then
      local old = table.remove(ring, 1)
      if old ~= nil then tbl[old] = nil end
    end
    ring[#ring + 1] = k
  end
  tbl[k] = v
end
local function shortName(n) return (tostring(n or ""):gsub("%-.*$", "")) end
local function keyFor(sender, fake) return shortName(sender):lower() .. "|" .. fake end
antics.tongueKnown = known

local ADDON_KIND = { PARTY = "PARTY", RAID = "RAID", GUILD = "GUILD", WHISPER = "WHISPER", CHANNEL = "CHANNEL", INSTANCE_CHAT = "INSTANCE_CHAT" }
local function shareTranslation(kind, dest, fake, plain)
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  local akind = ADDON_KIND[kind]
  if not (send and akind) then return end -- say/yell have no addon channel; only you see those translations
  local msg = (hash(fake) .. "\t" .. plain):sub(1, 250)
  pcall(send, PREFIX, msg, akind, dest)
end

local lastMutter = 0
function antics.speak(text)
  text = (text or ""):gsub("|", "/"):match("^%s*(.-)%s*$")
  -- "/tongue titan hello" speaks one line in another language without switching
  local lang = BY_ID[tdb().tongueLang]
  local first, rest = text:match("^(%S+)%s+(.+)$")
  if first and BY_ID[first:lower()] then lang, text = BY_ID[first:lower()], rest end
  if text == "" then say("usage: /tongue <words>  (or /tongue p|g|s|y|r|6 <words>, /tongue lang)"); return false end
  local kind, dest, words = target(text)
  local fake = antics.translate(words, lang.id)
  local sendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not sendChat then return false end
  local me = UnitName and UnitName("player") or "?"
  if tdb().tongueEmote and (time() or 0) - lastMutter > 600 and (kind == "SAY" or kind == "YELL") then
    lastMutter = time() or 0
    pcall(sendChat, lang.mutter, "EMOTE")
  end
  -- "[Draconic] ..." sits where WoW shows a real language tag, so the line looks like the game's own.
  local tag = tdb().tongueTagOn and ("[" .. lang.name .. "] ") or ""
  local pieces, plains = split(fake, 250 - #tag), split(words, 250)
  for i, p in ipairs(pieces) do
    local plain = (#pieces == #plains and plains[i]) or (i == 1 and words or "")
    p = tag .. p
    putBounded(known, knownRing, keyFor(me, p), plain)
    if plain ~= "" then shareTranslation(kind, dest, p, plain) end
    pcall(sendChat, p, kind, nil, dest)
  end
  return true
end

-- Friends' addons tell us what their lines mean; the chat filter shows it under the line.
local fakeByHash, fakeRing = {}, {}
local listener = CreateFrame("Frame")
listener:RegisterEvent("CHAT_MSG_ADDON")
listener:RegisterEvent("PLAYER_LOGIN")
listener:SetScript("OnEvent", function(_, event, prefix, msg, _, sender)
  if event == "PLAYER_LOGIN" then
    local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if reg then pcall(reg, PREFIX) end
    return
  end
  if event ~= "CHAT_MSG_ADDON" or not ns.readable(prefix, msg, sender) or prefix ~= PREFIX or type(msg) ~= "string" then return end
  local h, plain = msg:match("^(%d+)\t(.*)$")
  if h then putBounded(fakeByHash, fakeRing, shortName(sender):lower() .. "|" .. h, plain) end
end)

local function translated(_, _, msg, sender, ...)
  if not tdb().tongueShow or type(msg) ~= "string" or not ns.readable(msg, sender) then return false end
  local plain = known[keyFor(sender, msg)] or fakeByHash[shortName(sender):lower() .. "|" .. hash(msg)]
  if not plain then return false end
  return false, msg .. "  |cff8f8f8f(" .. plain .. ")|r", sender, ...
end
antics.tongueFilter = translated
if ChatFrame_AddMessageEventFilter then
  for _, ev in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_GUILD",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_CHANNEL", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }) do
    ChatFrame_AddMessageEventFilter(ev, translated)
  end
end

function antics.tongueEmote() return tdb().tongueEmote end
function antics.setTongueEmote(v) tdb().tongueEmote = v and true or false end
function antics.tongueShow() return tdb().tongueShow end
function antics.setTongueShow(v) tdb().tongueShow = v and true or false end
function antics.tongueTagOn() return tdb().tongueTagOn end
function antics.setTongueTagOn(v) tdb().tongueTagOn = v and true or false end
-- The tag text is the language's name: "Demonic", "Draconic"... ("" when tags are off)
function antics.tongueTag() return tdb().tongueTagOn and BY_ID[tdb().tongueLang].name or "" end
function antics.tongueLang() return BY_ID[tdb().tongueLang] end
function antics.setTongueLang(id)
  local l = BY_ID[tostring(id or ""):lower()]
  if not l then return false end
  tdb().tongueLang = l.id
  return true
end

local function langList()
  local names = {}
  for _, l in ipairs(LANGS) do names[#names + 1] = (l.id == tdb().tongueLang and "|cffffd24d" or "|cff9f9f9f") .. l.id .. "|r" end
  return table.concat(names, ", ")
end

SLASH_FLTONGUE1 = "/tongue"
SLASH_FLTONGUE2 = "/tg"
SlashCmdList.FLTONGUE = function(msg)
  local t = (msg or ""):match("^%s*tag%s*(.-)%s*$")
  if t then
    t = t:lower()
    if t == "off" or t == "on" then antics.setTongueTagOn(t == "on") end
    say("tongue tag " .. (antics.tongueTagOn() and "on: [" .. antics.tongueLang().name .. "]" or "off") .. ". /tongue tag on|off")
    return
  end
  local l = (msg or ""):match("^%s*lang%s*(.-)%s*$")
  if l then
    if l ~= "" and not antics.setTongueLang(l) then say("\"" .. l .. "\" isn't a tongue I know.") end
    say("tongue: " .. antics.tongueLang().name .. ". Languages: " .. langList() .. ". /tongue lang <name> switches; /tongue <name> <words> speaks one line in it.")
    return
  end
  antics.speak(msg)
end
