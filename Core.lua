-- Forever BG: core (settings, events, battleground detection, helpers)
local ADDON, ns = ...
ns = ns or {}
ForeverBG = ns            -- global for /run and the tests
ns.name = "Forever BG"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON or "ForeverBG", "Version")) or "dev"

ns.DEFAULTS = {
  -- timer bars
  bars = true, locked = false, width = 240, height = 20, scale = 1, fontSize = 12, spacing = 2,
  growUp = false, icons = true, fill = false, report = true,
  clickShift = "SAY", clickCtrl = "INSTANCE_CHAT",   -- like Capping: Shift-click /say, Ctrl-click battleground chat
  colors = {
    alliance = { 0.20, 0.45, 1.00 }, horde = { 0.90, 0.15, 0.15 },
    queue = { 0.45, 0.45, 0.45 }, other = { 0.95, 0.70, 0.10 },
    warn = { 1.00, 0.95, 0.20 },   -- a capture's last 10 seconds: still time to retake it
  },
  -- what gets a bar
  queue = true, start = true, caps = true, rez = true, capWarn = true, rezWaves = true, bodyRez = true, flag = true, flagDrop = true, avbuff = true, estimate = true,
  queueSoundMaster = true,
  -- win math panel
  panel = true, panelLocked = false, panelScale = 1, clock = true, repReport = true, repPanel = true, legacyRep = "auto", legacyPct = 10, minimap = true, minimapAngle = 200,
  -- alerts
  alerts = true, sounds = true,
}

local function merge(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      merge(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end
ns.merge = merge

function ns.initDB()
  ForeverBGDB = merge(type(ForeverBGDB) == "table" and ForeverBGDB or {}, ns.DEFAULTS)
  ns.db = ForeverBGDB
  return ns.db
end

function ns.say(msg) print("|cff33ff99Forever BG|r: " .. tostring(msg)) end

-- values this client marks "secret" (chat text and some unit data) must never be touched
function ns.safe(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

function ns.mmss(s)
  s = math.max(0, math.floor((s or 0) + 0.5))
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

function ns.myFaction()
  return (UnitFactionGroup and UnitFactionGroup("player")) == "Alliance" and "Alliance" or "Horde"
end

-- ---------------------------------------------------------------- events: many handlers per event, each isolated
local frame = CreateFrame("Frame")
ns.frame = frame
local handlers = {}
function ns.on(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    pcall(frame.RegisterEvent, frame, event)
  end
  table.insert(handlers[event], fn)
end
function ns.fire(event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok and ns.db and ns.db.debug then ns.say("error in " .. event .. ": " .. tostring(err)) end
  end
end
frame:SetScript("OnEvent", function(_, event, ...) ns.fire(event, ...) end)

-- ---------------------------------------------------------------- battlegrounds: instance map id -> module
ns.zones = {}
function ns.registerZone(ids, mod)
  for _, id in ipairs(ids) do ns.zones[id] = mod end
end

-- how long the match has run (secs): the game's own clock, else since the "battle begins" countdown ended
function ns.matchClock()
  if C_PvP and C_PvP.GetActiveMatchDuration then
    local ok, d = pcall(C_PvP.GetActiveMatchDuration)
    d = ok and ns.safe(d)
    if type(d) == "number" and d > 0 then return d end
  end
  if ns.startsAt and GetTime() >= ns.startsAt then return GetTime() - ns.startsAt end
end

ns.current = nil
local function leave()
  if ns.current then
    local m = ns.current
    ns.current = nil
    ns.startsAt = nil
    if ns.RepTrack then pcall(ns.RepTrack.leave) end
    if m.exit then pcall(m.exit, m) end
    if ns.Rez then ns.Rez.reset() end
    if ns.Bars then ns.Bars.stopWhere(function(b) return b.zone end) end
    if ns.Panel then ns.Panel.hide() end
  end
  if ns.Bars then ns.Bars.refreshAnchor() end
end
ns.leave = leave

function ns.enterCheck()
  local _, instanceType, _, _, _, _, _, id = GetInstanceInfo()
  local m = ns.zones[id]
  if m == ns.current then return end
  leave()
  if m then
    ns.current = m
    ns.zoneID = id
    if ns.Bars then ns.Bars.refreshAnchor() end
    if ns.RepTrack then pcall(ns.RepTrack.enter, m) end
    if m.enter then
      local ok, err = pcall(m.enter, m, id)
      if not ok and ns.db.debug then ns.say("enter failed: " .. tostring(err)) end
    end
  end
end

ns.on("ADDON_LOADED", function(_, name)
  if name ~= ADDON and name ~= "ForeverBG" then return end
  ns.initDB()
  if ns.Bars then ns.Bars.applySettings() end
  if ns.Panel then ns.Panel.applySettings() end
  if ns.Options then ns.Options.register() end
end)
ns.on("PLAYER_ENTERING_WORLD", function() ns.enterCheck() end)
ns.on("ZONE_CHANGED_NEW_AREA", function() ns.enterCheck() end)
ns.on("PLAYER_LEAVING_WORLD", function() leave() end)

-- if the game ever blocks something this addon does, say exactly what (so it can be fixed)
local function blocked(_, addon, fn)
  if addon ~= ADDON and addon ~= "ForeverBG" then return end
  if ns.db then ns.db.lastBlocked = tostring(ns.safe(fn) or "?") end
  ns.say("|cffff6060the game blocked " .. tostring(ns.safe(fn) or "an action") .. "|r - please report this")
  if ns.db then ns.db.lastBlocked = tostring(ns.safe(fn) or "?") end
end
ns.on("ADDON_ACTION_BLOCKED", blocked)
ns.on("ADDON_ACTION_FORBIDDEN", blocked)

-- ---------------------------------------------------------------- alerts (raid-warning text + sound)
function ns.alert(text, r, g, b)
  if not ns.db or not ns.db.alerts then return end
  if RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, text, { r = r or 1, g = g or 0.82, b = b or 0 })
  else
    ns.say(text)
  end
  if ns.db.sounds and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
end

-- ---------------------------------------------------------------- widgets
-- every visible top-of-screen widget, read safely: { {id=, type=, text=, left=, right=, max=, leftIcons=, rightIcons=}, ... }
function ns.readWidgets()
  local W = C_UIWidgetManager
  if not (W and W.GetTopCenterWidgetSetID and W.GetAllWidgetsBySetID) then return {} end
  local out = {}
  local okSet, set = pcall(W.GetTopCenterWidgetSetID)
  if not okSet or not set then return out end
  local okAll, all = pcall(W.GetAllWidgetsBySetID, set)
  if not okAll or type(all) ~= "table" then return out end
  for _, w in ipairs(all) do
    local id = w.widgetID
    local e = { id = id, type = w.widgetType }
    local ok, t = pcall(W.GetIconAndTextWidgetVisualizationInfo, id)
    if ok and t and t.text then e.text = ns.safe(t.text); e.state = t.state end
    ok, t = pcall(W.GetDoubleStatusBarWidgetVisualizationInfo, id)
    if ok and t and t.leftBarMax then
      e.left, e.right, e.max = ns.safe(t.leftBarValue), ns.safe(t.rightBarValue), ns.safe(t.leftBarMax)
    end
    ok, t = pcall(W.GetDoubleStateIconRowVisualizationInfo, id)
    if ok and t and t.leftIcons then e.leftIcons, e.rightIcons = t.leftIcons, t.rightIcons end
    out[#out + 1] = e
  end
  return out
end

function ns.widget(id, kind)
  local W = C_UIWidgetManager
  if not W then return end
  local fn = kind == "double" and W.GetDoubleStatusBarWidgetVisualizationInfo
          or kind == "icons" and W.GetDoubleStateIconRowVisualizationInfo
          or W.GetIconAndTextWidgetVisualizationInfo
  if not fn then return end
  local ok, t = pcall(fn, id)
  if ok then return t end
end

-- ---------------------------------------------------------------- slash
SLASH_FOREVERBG1 = "/fbg"
SLASH_FOREVERBG2 = "/foreverbg"
SlashCmdList.FOREVERBG = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "" or msg == "config" or msg == "options" then
    if ns.Options then ns.Options.open() end
  elseif msg == "lock" or msg == "unlock" then
    ns.db.locked = msg == "lock"; ns.db.panelLocked = ns.db.locked
    if ns.Bars then ns.Bars.applySettings() end
    if ns.Panel then ns.Panel.applySettings() end
    ns.say(ns.db.locked and "locked" or "unlocked - drag the bars and the panel")
  elseif msg == "test" then
    if ns.Bars then ns.Bars.test() end
    if ns.Panel then ns.Panel.test() end
  elseif msg == "dump" then
    ns.db.dump = { t = time and time() or 0, zone = ns.zoneID, widgets = ns.readWidgets() }
    ns.say("saved " .. #ns.db.dump.widgets .. " widgets (written to SavedVariables on /reload or logout)")
  elseif msg == "minimap" then
    ns.db.minimap = not ns.db.minimap
    if ns.Minimap then ns.Minimap.create(); ns.Minimap.apply() end
    ns.say("minimap button " .. (ns.db.minimap and "shown" or "hidden"))
  elseif msg == "rep" then
    if ns.RepTrack then ns.RepTrack.report() end
  elseif msg == "reset" then
    ForeverBGDB = nil; ns.initDB()
    if ns.Bars then ns.Bars.applySettings() end
    if ns.Panel then ns.Panel.applySettings() end
    ns.say("settings reset")
  else
    ns.say("/fbg  options | /fbg rep (games to exalted) | minimap | lock | unlock | test | reset | dump")
  end
end
