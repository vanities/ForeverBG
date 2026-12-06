-- A small stand-in for the WoW client so the addon can be loaded and tested with plain Lua 5.1.
-- M.boot() loads a fresh copy of every file listed in the .toc, with fresh saved variables.
M = {}
local HERE = debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./"
M.ROOT = HERE .. "../"

-- ---------------------------------------------------------------- time
local gt = 1000
function GetTime() return gt end
function time() return 1800000000 + math.floor(gt) end
local Q = {}
C_Timer = { After = function(sec, fn) Q[#Q + 1] = { at = gt + sec, fn = fn } end }

-- ---------------------------------------------------------------- frames: any method works; a few remember state
local allFrames
local function obj(kind)
  local o = { shown = true, scripts = {}, events = {}, kind = kind, points = {} }
  return setmetatable(o, { __index = function(t, k)
    if k == "Show" then return function(s) s.shown = true; if s.scripts.OnShow then s.scripts.OnShow(s) end end end
    if k == "Hide" then return function(s) local was = s.shown; s.shown = false; if was and s.scripts.OnHide then s.scripts.OnHide(s) end end end
    if k == "SetShown" then return function(s, v) if v then s:Show() else s:Hide() end end end
    if k == "IsShown" then return function(s) return s.shown end end
    if k == "SetScript" then return function(s, n, fn) s.scripts[n] = fn end end
    if k == "GetScript" then return function(s, n) return s.scripts[n] end end
    if k == "HookScript" then return function(s, n, fn) s.scripts[n] = fn end end
    if k == "RegisterEvent" then return function(s, e) s.events[e] = true end end
    if k == "SetText" then return function(s, v) s.text = v end end
    if k == "GetStringWidth" then return function(s) return s.text and #tostring(s.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) * 6 or 0 end end
    if k == "SetWidth" then return function(s, w) s.width = w end end
    if k == "GetWidth" then return function(s) return s.width end end
    if k == "GetText" then return function(s) return s.text end end
    if k == "SetValue" then return function(s, v) s.value = v; if s.scripts.OnValueChanged then s.scripts.OnValueChanged(s, v) end end end
    if k == "GetValue" then return function(s) return s.value end end
    if k == "SetChecked" then return function(s, v) s.checked = v end end
    if k == "GetChecked" then return function(s) return s.checked end end
    if k == "SetStatusBarColor" then return function(s, r, g, b) s.color = { r, g, b } end end
    if k == "SetColorTexture" then return function(s, r, g, b, a) s.color = { r, g, b, a } end end
    if k == "SetHeight" then return function(s, h) s.height = h end end
    if k == "GetHeight" then return function(s) return s.height end end
    if k == "SetPoint" then return function(s, ...) s.points[#s.points + 1] = { ... } end end
    if k == "ClearAllPoints" then return function(s) s.points = {} end end
    if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 10, 20 end end
    if k == "CreateTexture" or k == "CreateFontString" then return function() return obj("region") end end
    if type(k) == "string" and k:match("^%u") then return function() end end
  end })
end
function CreateFrame(kind, name, parent, template)
  local f = obj(kind)
  f.name, f.template = name, template
  if name then _G[name] = f end
  allFrames[#allFrames + 1] = f
  return f
end

-- ---------------------------------------------------------------- game state the tests set
M.world = {}
function M.reset()
  M.world = {
    instance = { "Arathi Basin", "pvp", 0, "", 15, 0, false, 529 }, faction = "Horde",
    widgets = {}, pois = {}, map = 1461, queues = {}, dead = false, healer = 0, matchTime = nil,
    sent = {}, opened = {}, warnings = {}, sounds = 0,
  }
end
function GetInstanceInfo() return unpack(M.world.instance) end
function UnitFactionGroup() return M.world.faction end
function UnitIsDeadOrGhost() return M.world.dead end
function GetAreaSpiritHealerTime() return M.world.healer end
function GetCorpseRecoveryDelay() return M.world.corpse or 0 end
C_UIWidgetManager = {
  GetDoubleStatusBarWidgetVisualizationInfo = function(id) local w = M.world.widgets[id]; return w and w.double end,
  GetDoubleStateIconRowVisualizationInfo = function(id) local w = M.world.widgets[id]; return w and w.icons end,
  GetIconAndTextWidgetVisualizationInfo = function(id) local w = M.world.widgets[id]; return w and w.text and { text = w.text, state = w.state or 1 } end,
  GetTopCenterWidgetSetID = function() return 1 end,
  GetAllWidgetsBySetID = function()
    local out = {}
    for id in pairs(M.world.widgets) do out[#out + 1] = { widgetID = id, widgetType = 0 } end
    table.sort(out, function(a, b) return a.widgetID < b.widgetID end)
    return out
  end,
}
local function vec(p) return p and { GetXY = function() return p[1], p[2] end } end
M.vec = vec
C_Map = {
  GetBestMapForUnit = function() return M.world.map end,
  GetPlayerMapPosition = function() return vec(M.world.pos) end,
}
C_AreaPoiInfo = {
  GetAreaPOIForMap = function() local ids = {}; for id in pairs(M.world.pois) do ids[#ids + 1] = id end; table.sort(ids); return ids end,
  GetAreaPOIInfo = function(_, id) return M.world.pois[id] end,
}
C_Minimap = { GetPOITextureCoords = function() return 0, 0.1, 0, 0.1 end }
C_PvP = { GetActiveMatchDuration = function() return M.world.matchTime end,
  GetBattlefieldFlagPosition = function(i) local f = (M.world.flags or {})[i]; if f then return f[1], f[2], f[3] end; return nil, nil, 0 end }
C_Reputation = {
  GetFactionDataByID = function(id) local r = (M.world.rep or {})[id]; if r then return { factionID = id, name = "F" .. id, currentStanding = r, reaction = r >= 42000 and 8 or 7, currentReactionThreshold = 21000, nextReactionThreshold = 42000 } end end,
  GetNumFactions = function() local n = 0; for _ in pairs(M.world.rep or {}) do n = n + 1 end; return n end,
  GetFactionDataByIndex = function(i)
    local ids = {}; for id in pairs(M.world.rep or {}) do ids[#ids + 1] = id end; table.sort(ids)
    return ids[i] and C_Reputation.GetFactionDataByID(ids[i])
  end,
}
function GetBattlefieldWinner() return M.world.winner end
function GetItemCount(id) return (M.world.items or {})[id] or 0 end
function GetNumBattlefieldFlagPositions() return #(M.world.flags or {}) end
function GetMaxBattlefieldID() return #M.world.queues end
function GetBattlefieldStatus(i) local q = M.world.queues[i]; return q.status, q.map end
function GetBattlefieldPortExpiration(i) return M.world.queues[i].port or 0 end
function GetBattlefieldEstimatedWaitTime(i) return (M.world.queues[i].est or 0) * 1000 end
function GetBattlefieldTimeWaited(i) return (M.world.queues[i].waited or 0) * 1000 end
function IsInGroup(cat) return cat == 2 end   -- in a battleground group only
function IsShiftKeyDown() return M.world.shift end
function IsInRaid() return false end
LE_PARTY_CATEGORY_INSTANCE = nil   -- not defined on this client
function SendChatMessage(msg, ch) M.world.sent[#M.world.sent + 1] = { msg, ch } end
function ChatFrame_OpenChat(text) M.world.opened[#M.world.opened + 1] = text end
RaidWarningFrame = {}
function RaidNotice_AddMessage(_, text) M.world.warnings[#M.world.warnings + 1] = text end
SOUNDKIT = { RAID_WARNING = 8959, PVP_THROUGH_QUEUE = 8459 }
function PlaySound() M.world.sounds = M.world.sounds + 1 end
function print(...) M.printed[#M.printed + 1] = table.concat({ ... }, " ") end
UIParent = obj("Frame")
GameTooltip = obj("GameTooltip")
Minimap = obj("Minimap")
function GetCursorPosition() return 0, 0 end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
SlashCmdList = {}
UISpecialFrames = {}

-- ---------------------------------------------------------------- loading
local function tocFiles()
  local files = {}
  for line in io.lines(M.ROOT .. "ForeverBG.toc") do
    if not line:match("^##") and line:match("%.lua$") then files[#files + 1] = line end
  end
  return files
end

function M.boot(db)
  allFrames, M.printed, Q, gt = {}, {}, {}, 1000
  M.reset()
  ForeverBGDB = db
  local ns = {}
  for _, f in ipairs(tocFiles()) do
    local chunk = assert(loadfile(M.ROOT .. f))
    chunk("ForeverBG", ns)
  end
  M.ns = ns
  M.fire("ADDON_LOADED", "ForeverBG")
  return ns
end
function M.fire(event, ...) M.ns.fire(event, ...) end
-- let time pass: runs OnUpdate scripts and due timers
function M.advance(sec)
  local step = 0.1
  local n = math.floor(sec / step + 0.5)
  for _ = 1, n do
    gt = gt + step
    for _, f in ipairs(allFrames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, step) end end
    local i = 1
    while i <= #Q do
      if Q[i].at <= gt then local q = table.remove(Q, i); q.fn() else i = i + 1 end
    end
  end
end

-- AB widgets: Alliance score/bases on the left
function M.ab(aScore, hScore, aBases, hBases)
  local function icons(n) local t = {}; for i = 1, 5 do t[i] = { iconState = i <= n and 2 or 0 } end; return t end
  M.world.widgets[7467] = { double = { leftBarValue = aScore, rightBarValue = hScore, leftBarMax = 2000 } }
  M.world.widgets[1645] = { icons = { leftIcons = icons(aBases), rightIcons = icons(hBases) } }
end

-- ---------------------------------------------------------------- assertions
local pass, fail, failures = 0, 0, {}
function M.test(name, fn)
  local ok, err = pcall(fn)
  if ok then pass = pass + 1; io.write("  ok   ", name, "\n")
  else fail = fail + 1; failures[#failures + 1] = name; io.write("  FAIL ", name, "\n       ", tostring(err), "\n") end
end
function M.eq(a, b, msg) if a ~= b then error((msg or "") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
function M.ok(v, msg) if not v then error(msg or "expected true", 2) end end
function M.finish()
  io.write(string.format("\n%d passed, %d failed\n", pass, fail))
  for _, n in ipairs(failures) do io.write("  failed: ", n, "\n") end
  os.exit(fail == 0 and 0 or 1)
end
function UnitName() return "Tester" end
