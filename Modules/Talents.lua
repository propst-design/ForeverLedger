-- Forever Ledger module: Talents (/talents or /ledger talents).
-- Reference builds for all 9 WoW: Forever classes (from TalentData.lua / talent-builds.json),
-- compared live against your character's spent talents so you can see build progress, next core
-- picks, and flex points at a glance.
local _, ns = ...
ns.parts = ns.parts or {}; ns.parts["Modules/Talents.lua"] = true -- restart check (ForeverLedger.lua)

local C = ns.C
local ICON = "Interface\\Icons\\INV_Misc_Book_07"

local TAG_COLOR = {
  ["Leveling"] = "green",
  ["Leveling / DPS"] = "green",
  ["Leveling / PvE"] = "green",
  ["Leveling / Raid"] = "green",
  ["Raid DPS"] = "purple",
  ["Raid / Dungeon"] = "purple",
  ["Burst / Raid"] = "purple",
  ["Raid Healer"] = "blue",
  ["Healer / Leveling"] = "blue",
  ["Tank"] = "orange",
  ["PvE / Solo"] = "gold",
  ["Melee / Hybrid"] = "gold",
  ["Burst / PvP"] = "red",
}

local showSpent = false

local function refresh() if ns.refreshLedger then ns.refreshLedger() end end

-- Build a lookup: talentName -> treeName for a class.
local function treeLookup(className)
  local map = {}
  local trees = ns.TALENT_TREES and ns.TALENT_TREES[className or ""]
  if not trees then return map end
  for treeName, list in pairs(trees) do
    for _, name in ipairs(list) do map[name] = treeName end
  end
  return map
end

-- Map player's live talents by exact name (and lowercase fallback).
local function playerTalentMap(snap)
  local byExact, byLower, spent = {}, {}, 0
  for _, t in ipairs((snap and snap.talents) or {}) do
    local v = tonumber(t.v) or 0
    spent = spent + v
    if t.n then
      byExact[t.n] = t
      byLower[t.n:lower()] = t
    end
  end
  return byExact, byLower, spent
end

local function lookupPlayer(byExact, byLower, name)
  return byExact[name] or byLower[name:lower()]
end

-- Pick the active reference build for this character (saved choice, else first build matching spec, else #1).
local function selectedBuild(builds, spec)
  if not builds or #builds == 0 then return nil end
  local store = ns.charStore and ns.charStore()
  local savedId = store and store.talentBuild
  if savedId then
    for _, b in ipairs(builds) do if b.id == savedId then return b end end
  end
  if spec then
    for _, b in ipairs(builds) do if b.spec == spec then return b end end
  end
  return builds[1]
end

local function scoreBuild(build, byExact, byLower)
  local matched, total = 0, 0
  local missing, done = {}, {}
  for _, entry in ipairs(build.core or {}) do
    local name, target = entry[1], entry[2] or 1
    total = total + target
    local t = lookupPlayer(byExact, byLower, name)
    local cur = (t and tonumber(t.v)) or 0
    local avail = t and t.avail ~= false
    matched = matched + math.min(cur, target)
    if cur >= target then
      done[#done + 1] = { name = name, cur = cur, target = target }
    else
      missing[#missing + 1] = { name = name, cur = cur, target = target, avail = avail }
    end
  end
  local pct = total > 0 and math.floor(matched / total * 100 + 0.5) or 0
  return matched, total, pct, missing, done
end

local function render(frame, snap)
  local ui = ns.UI.Begin(frame)
  local className = (snap and snap.class) or ""
  local level = (snap and snap.level) or 1
  local builds = ns.TALENT_BUILDS and ns.TALENT_BUILDS[className] or {}
  local trees = treeLookup(className)
  local byExact, byLower, spent = playerTalentMap(snap)
  local spec = ns.talentIdeas and ns.talentIdeas(snap, 0) or nil
  local expectedPts = level >= 10 and math.min(51, level - 9) or 0
  local unspent = math.max(0, expectedPts - spent)

  local build = selectedBuild(builds, spec)
  local matched, total, pct, missing, done = 0, 0, 0, {}, {}
  if build then matched, total, pct, missing, done = scoreBuild(build, byExact, byLower) end

  local matchColor = pct >= 80 and "green" or (pct >= 40 and "gold" or "blue")
  ui:Stats({
    { label = "Spec", value = spec or "Unspent", color = spec and "gold" or "grey" },
    { label = "Points", value = spent .. (expectedPts > 0 and (" / " .. expectedPts) or ""),
      color = unspent > 0 and "orange" or "green",
      tooltip = unspent > 0 and (unspent .. " unspent talent point" .. (unspent == 1 and "" or "s") .. " available.") or "All points for your level spent." },
    { label = "Build match", value = build and (pct .. "%") or "-", color = build and matchColor or "grey",
      tooltip = build and (matched .. " of " .. total .. " core points matched for " .. build.name) or nil },
  })

  if #builds == 0 then
    ui:Header("Reference builds")
    ui:Text("No reference builds found for class \"" .. tostring(className) .. "\".")
    ui:Finish()
    return
  end

  -- Build selector
  ui:Header("Reference builds for " .. className, "click to compare")
  local btns = {}
  for _, b in ipairs(builds) do
    local isSel = build and b.id == build.id
    btns[#btns + 1] = {
      text = b.name .. " (" .. b.split .. ")",
      color = isSel and "gold" or "grey",
      tip = b.spec .. " - " .. b.tag .. "\n" .. b.summary,
      onClick = function()
        local store = ns.charStore and ns.charStore()
        if store then store.talentBuild = b.id end
        refresh()
      end,
    }
  end
  ui:Buttons(btns, 2)

  -- Selected build overview
  if build then
    local tc = TAG_COLOR[build.tag] or "blue"
    ui:Card({
      icon = ICON,
      stripe = tc,
      title = build.name .. C.GREY .. "  (" .. build.spec .. " " .. build.split .. ")|r",
      sub = build.summary,
      tag = build.tag:upper(),
      tagColor = tc,
    })
    ui:Bar({
      label = "Core build progress",
      value = matched,
      max = math.max(1, total),
      text = matched .. " / " .. total .. " core pts (" .. pct .. "%)",
      color = matchColor,
    })

    -- Next / missing core talents
    if #missing > 0 then
      ui:Header("Core talents to pick up", #missing .. " remaining")
      local nextShown = 0
      for _, m in ipairs(missing) do
        local tree = trees[m.name] or build.spec
        local tag, tagColor, stripe
        if m.cur > 0 then
          tag, tagColor, stripe = "IN PROGRESS", "gold", "gold"
        elseif m.avail and nextShown < 3 then
          nextShown = nextShown + 1
          tag, tagColor, stripe = "NEXT", "blue", "blue"
        else
          tag, tagColor, stripe = "CORE", "grey", nil
        end
        ui:Card({
          icon = ns.UI.ICONS.star,
          stripe = stripe,
          title = m.name,
          sub = tree .. " tree",
          right = m.cur .. " / " .. m.target,
          tag = tag,
          tagColor = tagColor,
        })
      end
    else
      ui:Card({
        icon = ns.UI.ICONS.star,
        stripe = "green",
        title = "All core talents maxed",
        sub = "Spend remaining points in the flex talents below to match your gear and group.",
        tag = "COMPLETE",
        tagColor = "green",
      })
    end

    -- Completed core talents (compact summary so the tab stays readable)
    if #done > 0 then
      local parts = {}
      for _, d in ipairs(done) do
        parts[#parts + 1] = C.GREEN .. d.name .. "|r" .. C.GREY .. " (" .. d.cur .. "/" .. d.target .. ")|r"
      end
      ui:Header("Core talents complete", #done .. " maxed")
      ui:Text(table.concat(parts, C.GREY .. ",  |r"))
    end

    -- Flex / situational talents
    if build.flex and #build.flex > 0 then
      local parts = {}
      for _, name in ipairs(build.flex) do
        local t = lookupPlayer(byExact, byLower, name)
        local cur = (t and tonumber(t.v)) or 0
        if cur > 0 then
          parts[#parts + 1] = C.GREEN .. name .. " (" .. cur .. ")|r"
        else
          parts[#parts + 1] = C.WHITE .. name .. "|r"
        end
      end
      ui:Header("Flex & situational points", "remaining points")
      ui:Text(table.concat(parts, C.GREY .. ",  |r"))
      ui:Text("Adjust flex points for spell hit cap, survivability, PvP utility, or dungeon AoE.", "small")
    end
  end

  -- Optional full list of currently spent talents
  if showSpent then
    ui:Header("Your spent talents", spent .. " points")
    local any = false
    for _, t in ipairs((snap and snap.talents) or {}) do
      if (tonumber(t.v) or 0) > 0 then
        any = true
        local tree = trees[t.n] or ""
        ui:KV(t.n .. (tree ~= "" and (C.GREY .. " (" .. tree .. ")|r") or ""), t.v .. " / " .. (t.max or "?"))
      end
    end
    if not any then ui:Text("No talent points spent yet.", "small") end
  end

  ui:Finish()
end

ns.talentsMod = { scoreBuild = scoreBuild, selectedBuild = selectedBuild }

ns.RegisterTab({
  id = "talents",
  title = "Talents",
  order = 35,
  icon = ICON,
  render = render,
  toggle = {
    label = function() return showSpent and "Hide spent" or "Show spent" end,
    onClick = function() showSpent = not showSpent end,
  },
})

SLASH_FOREVERLEDGERTALENTS1 = "/talents"
SlashCmdList.FOREVERLEDGERTALENTS = function()
  if ns.openLedgerTab then ns.openLedgerTab("talents") end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function()
  if ns.RefreshIfShowing then ns.RefreshIfShowing("talents") end
end)
