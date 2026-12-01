-- Forever Ledger module: Professions
-- Skill/max and the next trainer breakpoint for every profession, a recipe cache captured when you
-- open a profession window, skill-ups you can craft from your bags right now, and the shortest
-- material path to the next breakpoint.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Professions.lua"] = true -- restart check (ForeverLedger.lua)
local C, safe = ns.C, ns.safe

------------------------------------------------------------------------------
-- Static data
------------------------------------------------------------------------------
local PRIMARY = { Alchemy = 1, Blacksmithing = 1, Enchanting = 1, Engineering = 1, Herbalism = 1,
  Leatherworking = 1, Mining = 1, Skinning = 1, Tailoring = 1 }
local SECONDARY = { Cooking = 1, ["First Aid"] = 1, Fishing = 1 }
local GATHERING = { Herbalism = 1, Skinning = 1, Fishing = 1 } -- no recipe window to cache
-- Original Classic trainer ranks, keyed by the current max skill
local BREAKPOINTS = {
  [75] = { rank = "Journeyman", skill = 50, level = 10, newMax = 150 },
  [150] = { rank = "Expert", skill = 125, level = 20, newMax = 225 },
  [225] = { rank = "Artisan", skill = 200, level = 35, newMax = 300 },
}
local DIFF = { -- normalised difficulty -> colour, label, expected skill points per craft
  optimal = { "|cffff8040", "orange", 1 }, medium = { "|cffffff00", "yellow", 0.5 },
  easy = { "|cff40bf40", "green", 0 }, trivial = { "|cff808080", "grey", 0 },
}
-- Card stripe colour per difficulty (the UI kit has no yellow; gold is closest)
local DIFF_UI = { optimal = "orange", medium = "gold", easy = "green", trivial = "grey" }
local DIFF_ORDER = { optimal = 1, medium = 2, easy = 3, trivial = 4 }
-- Enum.TradeskillRelativeDifficulty: Optimal 0, Medium 1, Easy 2, Trivial 3
local DIFF_NUM = { [0] = "optimal", [1] = "medium", [2] = "easy", [3] = "trivial" }

local function normDiff(v)
  if type(v) == "number" then return DIFF_NUM[v] end
  if type(v) == "string" then
    v = v:lower()
    if DIFF[v] then return v end
    if v == "difficult" then return "optimal" end
  end
  return nil
end

local function store()
  local s = ns.charStore()
  s.professions = s.professions or {}
  return s.professions
end

local function idFromLink(link)
  return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function itemName(id)
  if not id then return nil end
  if C_Item and C_Item.GetItemNameByID then
    local n = safe(C_Item.GetItemNameByID, id)
    if n then return n end
  end
  local n = C_Item and C_Item.GetItemInfo and safe(C_Item.GetItemInfo, id)
  return n
end

------------------------------------------------------------------------------
-- Recipe cache capture (runs only while a profession window is open)
------------------------------------------------------------------------------
local function nonEmpty(s)
  return (type(s) == "string" and s ~= "" and s ~= "UNKNOWN" and s ~= "Unknown") and s or nil
end

-- "Classic Tailoring" / "Journeyman First Aid" -> "Tailoring" / "First Aid"
local function normProfName(raw)
  if not raw then return nil end
  if PRIMARY[raw] or SECONDARY[raw] then return raw end
  local lo = raw:lower()
  for k in pairs(PRIMARY) do if lo:find(k:lower(), 1, true) then return k end end
  for k in pairs(SECONDARY) do if lo:find(k:lower(), 1, true) then return k end end
  return raw
end

ns.profLog = {}

-- Modern path: C_TradeSkillUI (what CharacterExport-Forever uses on this client)
local function captureModern()
  local T = C_TradeSkillUI
  if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo) then return nil, "no C_TradeSkillUI" end
  if T.IsTradeSkillLinked and safe(T.IsTradeSkillLinked) then return nil, "linked" end
  if T.IsTradeSkillGuild and safe(T.IsTradeSkillGuild) then return nil, "guild" end
  if T.IsNPCCrafting and safe(T.IsNPCCrafting) then return nil, "npc" end
  local child = T.GetChildProfessionInfo and safe(T.GetChildProfessionInfo)
  local base = T.GetBaseProfessionInfo and safe(T.GetBaseProfessionInfo)
  child = type(child) == "table" and child or nil
  base = type(base) == "table" and base or nil
  if not child and not base then return nil, "no profession info" end
  local rawName = (child and nonEmpty(child.parentProfessionName))
    or (base and nonEmpty(base.parentProfessionName))
    or (base and nonEmpty(base.professionName))
    or (child and nonEmpty(child.professionName))
  local name = normProfName(rawName)
  if not name then return nil, "no profession name" end
  local rank = tonumber((child and child.skillLevel) or (base and base.skillLevel))
  local max = tonumber((child and child.maxSkillLevel) or (base and base.maxSkillLevel))
  local out = { name = name, rank = rank, max = max, recipes = {} }
  local seen = {}
  for _, rid in pairs(safe(T.GetAllRecipeIDs) or {}) do
    rid = tonumber(rid)
    if rid and not seen[rid] then
      seen[rid] = true
      local r = safe(T.GetRecipeInfo, rid)
      local rname = type(r) == "table" and nonEmpty(r.name)
      if not rname and C_Spell and C_Spell.GetSpellName then rname = nonEmpty(safe(C_Spell.GetSpellName, rid)) end
      if type(r) == "table" and r.learned ~= false and rname then
        local entry = { id = rid, n = rname, d = normDiff(r.relativeDifficulty) or normDiff(r.difficulty) or "trivial", r = {} }
        if T.GetRecipeSchematic then
          local sch = safe(T.GetRecipeSchematic, rid, false)
          for _, slot in ipairs(type(sch) == "table" and sch.reagentSlotSchematics or {}) do
            -- reagentType 1 = basic (required); optional/finishing reagents are skipped
            local req = slot.required ~= false and (slot.reagentType == nil or slot.reagentType == 1)
            local rg = type(slot.reagents) == "table" and slot.reagents[1]
            if req and rg and rg.itemID then
              entry.r[#entry.r + 1] = { id = rg.itemID, n = itemName(rg.itemID) or ("item " .. rg.itemID), c = tonumber(slot.quantityRequired) or 1 }
            end
          end
        end
        out.recipes[#out.recipes + 1] = entry
      end
    end
  end
  if #out.recipes == 0 then return nil, "modern 0 recipes for " .. name end
  return out
end

-- Classic path: GetTradeSkillInfo / GetCraftInfo (era-style API), used if the modern one is absent or empty
local function captureClassic(craft)
  local P = craft and {
    line = function() local n, r, m = safe(GetCraftDisplaySkillLine); return n or safe(GetCraftName), r, m end,
    num = GetNumCrafts, info = function(i) local n, _, t, a = safe(GetCraftInfo, i); return n, t, a end,
    nr = GetCraftNumReagents, rinfo = GetCraftReagentInfo, rlink = GetCraftReagentItemLink,
  } or {
    line = function() return safe(GetTradeSkillLine) end,
    num = GetNumTradeSkills, info = function(i) return safe(GetTradeSkillInfo, i) end,
    nr = GetTradeSkillNumReagents, rinfo = GetTradeSkillReagentInfo, rlink = GetTradeSkillReagentItemLink,
  }
  if type(P.num) ~= "function" then return nil, "no classic API" end
  local rawName, rank, max = P.line()
  local name = normProfName(nonEmpty(rawName))
  if not name then return nil, "no classic name" end
  local out = { name = name, rank = tonumber(rank), max = tonumber(max), recipes = {} }
  for i = 1, (safe(P.num) or 0) do
    local n, typ = P.info(i)
    if n and typ ~= "header" and typ ~= "subheader" then
      local entry = { n = n, d = normDiff(typ) or "trivial", r = {} }
      for j = 1, (safe(P.nr, i) or 0) do
        local rn, _, cnt = safe(P.rinfo, i, j)
        local id = idFromLink(safe(P.rlink, i, j))
        if rn or id then entry.r[#entry.r + 1] = { id = id, n = rn or itemName(id) or "?", c = tonumber(cnt) or 1 } end
      end
      out.recipes[#out.recipes + 1] = entry
    end
  end
  if #out.recipes == 0 then return nil, "classic 0 recipes for " .. name end
  return out
end

local function saveCapture(cap)
  if not cap or #cap.recipes == 0 then return false end
  cap.t = safe(time)
  local first = not store()[cap.name]
  store()[cap.name] = cap
  ns.profLog.result = "cached " .. #cap.recipes .. " recipes for " .. cap.name
  if first and ns.say then ns.say("cached " .. #cap.recipes .. " recipes for " .. cap.name .. ".") end
  return true
end

local pending = false
local function capture(craft)
  if pending then return end
  pending = true
  -- recipe lists fill in asynchronously; try twice (0.3s and 1.2s) like the trainer scan
  local function attempt(final)
    if final then pending = false end
    local cap, whyM, whyC
    if not craft then cap, whyM = captureModern() end
    if not cap then cap, whyC = captureClassic(craft) end
    if cap and saveCapture(cap) then
      pending = false
      if ns.RefreshIfShowing then ns.RefreshIfShowing("professions") end
      return true
    end
    ns.profLog.result = "no capture (" .. tostring(whyM or "-") .. " / " .. tostring(whyC or "-") .. ")"
    return false
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.3, function()
      if not attempt(false) then C_Timer.After(0.9, function() attempt(true) end) end
    end)
  else
    attempt(true)
  end
end

------------------------------------------------------------------------------
-- Analysis
------------------------------------------------------------------------------
-- Optional: reagents on alts / in the bank via Syndicator's documented API (API/Main.lua)
local function elsewhere(id)
  if not (id and Syndicator and Syndicator.API and Syndicator.API.GetInventoryInfoByItemID) then return 0 end
  if Syndicator.API.IsReady and not safe(Syndicator.API.IsReady) then return 0 end
  local info = safe(Syndicator.API.GetInventoryInfoByItemID, id, true, true)
  if type(info) ~= "table" then return 0 end
  local me, total = safe(UnitName, "player"), 0
  for _, ch in ipairs(info.characters or {}) do
    if ch.character == me then total = total + (ch.bank or 0) + (ch.mail or 0) -- my bags are counted already
    else total = total + (ch.bags or 0) + (ch.bank or 0) + (ch.mail or 0) end
  end
  for _, g in ipairs(info.guilds or {}) do total = total + (g.bank or 0) end
  return total
end

local function bagCount(id)
  if not id then return nil end
  if C_Item and C_Item.GetItemCount then return safe(C_Item.GetItemCount, id, false) or 0 end
  return safe(GetItemCount, id, false) or 0
end

local function nextBreakpoint(v, max, level)
  local bp = BREAKPOINTS[max]
  if not bp then return nil end
  return { rank = bp.rank, skill = bp.skill, level = bp.level, newMax = bp.newMax,
    ready = v >= bp.skill and level >= bp.level, skillOk = v >= bp.skill, levelOk = level >= bp.level }
end

local function analyseProfession(p, cap, level)
  local a = { n = p.n, v = p.v, max = p.max, cap = cap, secondary = SECONDARY[p.n] ~= nil, gathering = GATHERING[p.n] ~= nil }
  a.bp = nextBreakpoint(p.v, p.max, level)
  -- target: the breakpoint skill if not reached yet, otherwise the current cap
  a.target = (a.bp and not a.bp.skillOk) and a.bp.skill or p.max
  a.need = math.max(0, a.target - p.v)
  if not cap then return a end
  a.counts = { optimal = 0, medium = 0, easy = 0, trivial = 0 }
  a.stale = cap.rank and p.v > cap.rank
  local useful = {}
  for _, r in ipairs(cap.recipes) do
    a.counts[r.d] = (a.counts[r.d] or 0) + 1
    if r.d == "optimal" or r.d == "medium" then
      local crafts, missing, total, known = math.huge, {}, 0, #r.r > 0
      for _, rg in ipairs(r.r) do
        if rg.id == nil then known = false end
        local have = bagCount(rg.id) or 0
        crafts = math.min(crafts, math.floor(have / rg.c))
        total = total + rg.c
        if have < rg.c then missing[#missing + 1] = { n = rg.n, id = rg.id, need = rg.c - have, alt = elsewhere(rg.id) } end
      end
      if #r.r == 0 then crafts = 0 end -- no reagent data captured: can't promise anything
      useful[#useful + 1] = { r = r, crafts = crafts, missing = missing, total = total, known = known }
    end
  end
  table.sort(useful, function(x, y)
    if (x.crafts > 0) ~= (y.crafts > 0) then return x.crafts > 0 end
    if x.r.d ~= y.r.d then return DIFF_ORDER[x.r.d] < DIFF_ORDER[y.r.d] end
    if #x.missing ~= #y.missing then return #x.missing < #y.missing end
    return x.total < y.total
  end)
  a.useful = useful
  a.craftNow = {}
  for _, u in ipairs(useful) do if u.crafts > 0 then a.craftNow[#a.craftNow + 1] = u end end

  -- Path to target: craftable oranges, then craftable yellows, then the leanest orange to buy for.
  -- A shared reagent pool stops two steps from spending the same Fine Thread twice.
  local pool = {}
  local function have(id) if id == nil then return 0 end if pool[id] == nil then pool[id] = bagCount(id) or 0 end return pool[id] end
  local function fromPool(r)
    local n = math.huge
    for _, rg in ipairs(r.r) do n = math.min(n, math.floor(have(rg.id) / rg.c)) end
    return #r.r > 0 and n or 0
  end
  local function spend(r, n) for _, rg in ipairs(r.r) do if rg.id ~= nil then pool[rg.id] = have(rg.id) - rg.c * n end end end
  local left, plan, byRecipe = a.need, {}, {}
  for _, pass in ipairs({ "optimal", "medium" }) do
    for _, u in ipairs(a.craftNow) do
      if left <= 0 then break end
      if u.r.d == pass then
        local per = DIFF[pass][3]
        local n = math.min(fromPool(u.r), math.ceil(left / per))
        if n > 0 then
          spend(u.r, n)
          local step = { r = u.r, n = n, have = true }
          plan[#plan + 1] = step; byRecipe[u.r] = step
          left = left - n * per
        end
      end
    end
  end
  if left > 0 then
    local lean
    for _, u in ipairs(useful) do
      if u.r.d == "optimal" and u.known and (not lean or u.total < lean.total) then lean = u end
    end
    lean = lean or (function() for _, u in ipairs(useful) do if u.known then return u end end end)()
    if lean then
      local per = DIFF[lean.r.d][3]
      local n = math.ceil(left / per)
      local shop = {}
      for _, rg in ipairs(lean.r.r) do
        local short = rg.c * n - math.max(0, have(rg.id))
        if short > 0 then shop[#shop + 1] = { n = rg.n, need = short, alt = elsewhere(rg.id) } end
      end
      local step = byRecipe[lean.r]
      if step then step.n, step.have, step.shop = step.n + n, false, shop
      else plan[#plan + 1] = { r = lean.r, n = n, shop = shop } end
      left = 0
    end
  end
  a.plan, a.planShort = plan, left > 0
  local pool2, pts = {}, 0
  for _, u in ipairs(a.craftNow) do
    local n = math.huge
    for _, rg in ipairs(u.r.r) do
      local avail = 0
      if rg.id ~= nil then
        if pool2[rg.id] == nil then pool2[rg.id] = bagCount(rg.id) or 0 end
        avail = pool2[rg.id]
      end
      n = math.min(n, math.floor(avail / rg.c))
    end
    for _, rg in ipairs(u.r.r) do if rg.id ~= nil then pool2[rg.id] = pool2[rg.id] - rg.c * n end end
    pts = pts + n * DIFF[u.r.d][3]
  end
  a.nowPts = math.floor(pts)
  return a
end

local function analyse(snap)
  local level = (snap and snap.level) or safe(UnitLevel, "player") or 1
  local caps = store()
  local list = {}
  for _, s in ipairs((snap and snap.skills) or {}) do
    if PRIMARY[s.n] or SECONDARY[s.n] then
      list[#list + 1] = analyseProfession({ n = s.n, v = tonumber(s.v) or 0, max = tonumber(s.max) or 0 }, caps[s.n], level)
    end
  end
  table.sort(list, function(x, y)
    if x.secondary ~= y.secondary then return not x.secondary end
    return x.n < y.n
  end)
  return list, level
end

------------------------------------------------------------------------------
-- Tab
------------------------------------------------------------------------------
local function ago(t)
  local now = safe(time)
  if not (t and now) then return "" end
  local d = now - t
  if d < 3600 then return math.max(1, math.floor(d / 60)) .. "m ago"
  elseif d < 86400 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

local function reagentText(r)
  local parts = {}
  for _, rg in ipairs(r.r) do
    local have = bagCount(rg.id) or 0
    parts[#parts + 1] = (have >= rg.c and C.WHITE or C.RED) .. rg.n .. " " .. have .. "/" .. rg.c .. "|r"
  end
  return table.concat(parts, C.GREY .. ", |r")
end

local function render(frame, snap)
  local list = analyse(snap)
  local UI = ns.UI
  local ui = UI.Begin(frame)
  if #list == 0 then
    ui:Text(C.GREY .. "No professions found in your skill list.|r")
    ui:Finish()
    return
  end

  -- Summary tiles
  local ready, pts, cached, recipeProfs = 0, 0, 0, 0
  for _, a in ipairs(list) do
    if a.bp and a.bp.ready then ready = ready + 1 end
    if a.cap then cached = cached + 1; pts = pts + math.min(a.nowPts or 0, a.need) end
    if not a.gathering then recipeProfs = recipeProfs + 1 end
  end
  ui:Stats({
    { label = "Ready to train", value = ready, color = ready > 0 and "green" or "grey" },
    { label = "Skill-ups in bags", value = pts, color = pts > 0 and "orange" or "grey",
      tooltip = "Points you can craft right now from the materials in your bags." },
    { label = "Recipes cached", value = cached .. " / " .. recipeProfs, color = cached < recipeProfs and "orange" or "green",
      tooltip = "Open a profession window once so Forever Ledger can remember its recipes." },
  })

  for _, a in ipairs(list) do
    local icon = UI.ProfessionIcon(a.n)
    ui:Header(a.n, a.cap and (#a.cap.recipes .. " recipes, captured " .. ago(a.cap.t)) or (a.secondary and "secondary" or ""))
    ui:Bar({ label = "Skill", value = a.v, max = a.max, text = a.v .. " / " .. a.max,
      color = (a.max > 0 and a.v >= a.max) and "green" or "blue" })

    -- Next trainer breakpoint
    local bp = a.bp
    if not bp then
      if a.max >= 300 then
        ui:Card({ icon = icon, stripe = "green", title = "Artisan - fully trained", tag = "MAXED", tagColor = "green" })
      else
        ui:Card({ icon = icon, dim = true, title = "No trainer breakpoint known", sub = "Current max skill " .. a.max .. "." })
      end
    else
      local how = (a.secondary and bp.rank ~= "Journeyman") and "Secondary skills get this rank from a book or quest." or nil
      if bp.ready then
        ui:Card({ icon = icon, stripe = "green", title = "Train " .. bp.rank .. " now",
          sub = "Raises your cap from " .. a.max .. " to " .. bp.newMax .. "." .. (how and ("\n" .. how) or ""),
          tag = "TRAIN NOW", tagColor = "green", right = "cap " .. bp.newMax })
      else
        local subBits = {}
        subBits[#subBits + 1] = bp.skillOk and (C.GREEN .. "Skill " .. bp.skill .. " reached|r")
          or (C.ORANGE .. "Skill " .. bp.skill .. " needed, " .. (bp.skill - a.v) .. " to go|r")
        subBits[#subBits + 1] = bp.levelOk and (C.GREEN .. "level " .. bp.level .. " ok|r")
          or (C.RED .. "needs level " .. bp.level .. "|r")
        local tag, tagColor
        if not bp.levelOk and bp.skillOk then tag, tagColor = "LEVEL " .. bp.level, "red"
        elseif not bp.skillOk then tag, tagColor = (bp.skill - a.v) .. " TO GO", "orange" end
        ui:Card({ icon = icon, stripe = tagColor, title = "Next: " .. bp.rank .. " at " .. bp.skill,
          sub = table.concat(subBits, ", ") .. (how and ("\n" .. how) or ""),
          tag = tag, tagColor = tagColor, right = "cap " .. bp.newMax })
      end
    end

    if a.cap then
      local c = a.counts
      ui:KV("Recipe colours", DIFF.optimal[1] .. c.optimal .. " orange|r  " .. DIFF.medium[1] .. c.medium .. " yellow|r  " ..
        DIFF.easy[1] .. c.easy .. " green|r  " .. DIFF.trivial[1] .. c.trivial .. " grey|r")
      if a.stale then
        ui:Text(C.ORANGE .. "Colours are from skill " .. a.cap.rank .. "; reopen the " .. a.n .. " window to refresh.|r", "small")
      end

      -- Skill-ups craftable right now
      if #a.craftNow > 0 then
        for i, u in ipairs(a.craftNow) do
          if i > 6 then ui:Text("...and " .. (#a.craftNow - 6) .. " more craftable recipes.", "small"); break end
          local per = DIFF[u.r.d][3]
          local right
          if per >= 1 then right = u.crafts .. " skill-up" .. (u.crafts == 1 and "" or "s") .. " possible"
          else right = u.crafts .. " craft" .. (u.crafts == 1 and "" or "s") .. ", ~" .. math.floor(u.crafts * per + 0.5) .. " skill-ups" end
          ui:Card({ icon = icon, stripe = DIFF_UI[u.r.d],
            title = DIFF[u.r.d][1] .. u.r.n .. "|r", sub = reagentText(u.r),
            tag = "CRAFT NOW", tagColor = "green", right = right })
        end
        if #a.craftNow > 1 then ui:Text("Each count assumes you craft only that recipe; they may share materials.", "small") end
      elseif a.need > 0 or (a.useful and #a.useful > 0) then
        ui:Text("Nothing orange or yellow is craftable from your bags right now.", "small")
      end

      -- Shortest material path to the target
      if a.need > 0 and #a.plan > 0 then
        ui:Text(C.WHITE .. "Path to " .. a.target .. "|r" .. C.GREY .. "  (" .. a.need .. " points, fewest materials; no auction prices)|r", "small")
        for _, step in ipairs(a.plan) do
          local sub, tag, tagColor
          if step.have then
            sub, tag, tagColor = "Materials are in your bags.", "IN BAGS", "green"
          elseif step.shop and #step.shop > 0 then
            local need = {}
            for _, s in ipairs(step.shop) do
              need[#need + 1] = s.need .. " " .. s.n .. (s.alt > 0 and (C.BLUE .. " (" .. s.alt .. " on alts/bank)|r") or "")
            end
            sub, tag, tagColor = "Need " .. table.concat(need, ", "), "BUY MATS", "orange"
          end
          ui:Card({ icon = icon, stripe = DIFF_UI[step.r.d], title = DIFF[step.r.d][1] .. step.r.n .. "|r",
            sub = sub, tag = tag, tagColor = tagColor, right = "x" .. step.n })
        end
        if a.plan[#a.plan] and DIFF[a.plan[#a.plan].r.d][3] < 1 then
          ui:Text("Yellow recipes give a point about half the time, so counts are estimates.", "small")
        end
        if a.need > 5 then
          ui:Text("Recipes turn yellow then green as you climb: reopen the window now and then to re-plan.", "small")
        end
      elseif a.need > 0 then
        ui:Text(C.ORANGE .. "No orange or yellow recipe left: train new recipes or the next rank.|r", "small")
      end

      -- Short list of recipes still giving points (quick reference)
      local names = {}
      for _, r in ipairs(a.cap.recipes) do
        if r.d == "optimal" or r.d == "medium" then
          if #names >= 10 then names[#names + 1] = C.GREY .. "...|r"; break end
          names[#names + 1] = DIFF[r.d][1] .. r.n .. "|r"
        end
      end
      if #names > 0 then ui:Text("Still giving points: " .. table.concat(names, C.GREY .. ", |r"), "small") end
    elseif a.gathering then
      ui:Text("Gathering skill: it rises as you gather, no recipes to track.", "small")
    else
      ui:Text(C.ORANGE .. "Open your " .. a.n .. " window once to fill this in.|r", "small")
    end
  end
  ui:Finish()
end

ns.RegisterTab({ id = "professions", title = "Professions", order = 45, icon = ns.UI.ICONS.book, render = render })

------------------------------------------------------------------------------
-- Advice, snapshot, events
------------------------------------------------------------------------------
ns.RegisterAdvice(function(snap, done, add)
  local list = analyse(snap)
  for _, a in ipairs(list) do
    if a.bp and a.bp.ready then
      add(a.secondary and 2 or 1, "Train " .. a.bp.rank .. " " .. a.n,
        "You're " .. a.v .. "/" .. a.max .. "; the trainer raises your cap to " .. a.bp.newMax ..
        (a.secondary and a.bp.rank ~= "Journeyman" and " (secondary skills get this rank from a book or quest)." or "."),
        ns.UI.ProfessionIcon(a.n))
    elseif a.bp and a.bp.skillOk and not a.bp.levelOk then
      add(3, a.n .. " is waiting on level " .. a.bp.level, a.bp.rank .. " needs character level " .. a.bp.level .. ".", ns.UI.ProfessionIcon(a.n))
    end
    if a.craftNow and #a.craftNow > 0 and a.need > 0 then
      local names = {}
      for i, u in ipairs(a.craftNow) do
        if i <= 3 then names[#names + 1] = u.r.n .. " x" .. u.crafts end
      end
      add(2, "Craft " .. a.n .. " skill-ups from your bags",
        table.concat(names, ", ") .. " - about " .. math.min(a.nowPts or 0, a.need) .. " of the " .. a.need ..
        " points to " .. a.target .. ", mats already in your bags.", ns.UI.ProfessionIcon(a.n))
    end
    if not a.cap and not a.gathering and PRIMARY[a.n] then
      add(3, "Open your " .. a.n .. " window once", "Forever Ledger will remember your recipes and show craftable skill-ups.", ns.UI.ProfessionIcon(a.n))
    end
  end
end)

ns.RegisterSnapshotHook(function(snap)
  local out = {}
  for _, a in ipairs(analyse(snap)) do
    local p = { n = a.n, v = a.v, max = a.max, need = a.need, target = a.target, cached = a.cap ~= nil }
    if a.cap then p.nowPts = a.nowPts end
    if a.bp then p.next = { rank = a.bp.rank, skill = a.bp.skill, level = a.bp.level, ready = a.bp.ready } end
    if a.cap then
      p.orange, p.yellow, p.recipes = a.counts.optimal, a.counts.medium, #a.cap.recipes
      p.craftNow = {}
      for i, u in ipairs(a.craftNow) do
        if i > 5 then break end
        p.craftNow[#p.craftNow + 1] = { n = u.r.n, x = u.crafts, d = DIFF[u.r.d][2] }
      end
    end
    out[#out + 1] = p
  end
  snap.professions = out
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
  "TRADE_SKILL_DETAILS_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
  if event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE"
    or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "TRADE_SKILL_DETAILS_UPDATE" then capture(false)
  elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then capture(true)
  elseif ns.RefreshIfShowing then ns.RefreshIfShowing("professions") end
end)
