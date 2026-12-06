-- Forever BG: one module per battleground. Everything reads the score widgets and the map -
-- never battleground chat, which this client marks "secret" (touching it breaks the chat window).
local _, ns = ...
ns = ns or ForeverBG
local WM, B, P, T = ns.WinMath, ns.Bars, ns.Panel, ns.Timers
local G = {}
ns.BG = G

local GREEN, YELLOW, RED, GREY = "|cff33ff33", "|cffffcc00", "|cffff4444", "|cff9e998f"
local function now() return GetTime() end
local function isAlliance() return ns.myFaction() == "Alliance" end
local function matchTime()
  if C_PvP and C_PvP.GetActiveMatchDuration then
    local ok, d = pcall(C_PvP.GetActiveMatchDuration)
    d = ok and ns.safe(d)
    if type(d) == "number" and d > 0 then return d end
  end
end

-- a 1-second ticker for whichever module is active
local tick = CreateFrame("Frame")
local acc = 0
tick:SetScript("OnUpdate", function(_, e)
  acc = acc + e
  if acc < 1 then return end
  acc = 0
  local m = ns.current
  if m and m.update then pcall(m.update, m) end
end)
ns.on("UPDATE_UI_WIDGET", function()
  local m = ns.current
  if m and m.update then m:update() end
end)

-- ================================================================= Arathi Basin
local AB = { caps = true, name = "Arathi Basin" }
G.AB = AB
AB.SCORE_WIDGET, AB.BASE_WIDGET = 7467, 1645   -- WoW Forever

-- our/their score and bases from the widgets (Alliance is the left side)
function AB.read()
  local sc = ns.widget(AB.SCORE_WIDGET, "double")
  local ba = ns.widget(AB.BASE_WIDGET, "icons")
  if not (sc and sc.leftBarMax and ba and ba.leftIcons and ba.rightIcons) then return end
  local L, R, max = ns.safe(sc.leftBarValue), ns.safe(sc.rightBarValue), ns.safe(sc.leftBarMax)
  if type(L) ~= "number" or type(R) ~= "number" or type(max) ~= "number" or max <= 0 then return end
  local function held(icons) local n = 0; for _, i in ipairs(icons) do if i.iconState == 2 then n = n + 1 end end; return n end
  local lb, rb = held(ba.leftIcons), held(ba.rightIcons)
  if isAlliance() then return L, R, lb, rb, max end
  return R, L, rb, lb, max
end

-- the panel's three lines for a given state (pure: tested directly)
function AB.lines(our, their, ob, tb, max)
  local s = WM.AB.summary(our, their, ob, tb, max)
  local l1, l3
  if s.need == 0 then l1 = GREEN .. "Won|r"
  elseif not s.need then l1 = RED .. "Lost|r"
  else
    l1 = string.format("%sHold %d base%s to win|r  (you have %d)", ob >= s.need and GREEN or YELLOW, s.need, s.need == 1 and "" or "s", ob)
    if s.take > 0 then l3 = string.format("%sTake %d more|r", YELLOW, s.take)
    elseif s.need < 5 then l3 = string.format("Can lose %d base%s and still win", s.spare, s.spare == 1 and "" or "s") end
  end
  local l2
  if s.winner == "us" then l2 = string.format("%sWinning|r in %s  -  %d to %d", GREEN, ns.mmss(s.secs), s.finalUs, s.finalThem)
  elseif s.winner == "them" then l2 = string.format("%sLosing|r in %s  -  %d to %d", RED, ns.mmss(s.secs), s.finalUs, s.finalThem)
  elseif s.winner == "tie" then l2 = "Dead even at this rate"
  else l2 = string.format("%d - %d, nobody holds a base", our, their) end
  return l1, l2, l3, s
end

function AB:enter()
  T.startCaps(60)
  self.lastScore, self.lastTick = {}, {}
  self:update()
end
function AB:exit() T.stopCaps(); B.stop("estimate"); P.hide() end
function AB:update()
  local our, their, ob, tb, max = AB.read()
  if not our then P.hide(); return end
  -- a side's points arrive in ticks: count time since its last tick so the countdown runs smoothly
  local t = now()
  if self.lastScore.us ~= our then self.lastScore.us, self.lastTick.us = our, t end
  if self.lastScore.them ~= their then self.lastScore.them, self.lastTick.them = their, t end
  local pu = WM.AB.PPS[ob] or 0
  local pt = WM.AB.PPS[tb] or 0
  local eu = math.min(our + pu * (t - (self.lastTick.us or t)), our + 9)     -- never more than one tick ahead
  local et = math.min(their + pt * (t - (self.lastTick.them or t)), their + 9)
  local l1, l2, l3, s = AB.lines(eu, et, ob, tb, max)
  P.set(l1, l2, l3)
  P.winner(s.winner)
  P.estimateBar(s.winner, s.secs, s.finalUs, s.finalThem)
end
ns.registerZone({ 529, 2107, 1681, 2177 }, AB)

-- ================================================================= Warsong Gulch
local WSG = { caps = false, name = "Warsong Gulch", RESPAWN = 12, RETURN = 10, rezSync = true }   -- rezSync: one rez timer
G.WSG = WSG

-- caps for each side. Tries a two-sided bar first, then the "x/3" texts (Alliance first, then Horde).
function WSG.read()
  local ws = ns.readWidgets()
  for _, w in ipairs(ws) do
    if w.max and w.max > 0 and w.max <= 5 and type(w.left) == "number" then
      if isAlliance() then return w.left, w.right, w.max end
      return w.right, w.left, w.max
    end
  end
  local found = {}
  for _, w in ipairs(ws) do
    local a, b = WM.parseScore(w.text)
    if a and b and b <= 5 then found[#found + 1] = { a, b } end
  end
  if #found >= 2 then
    local A, H = found[1], found[2]
    if isAlliance() then return A[1], H[1], A[2] end
    return H[1], A[1], H[2]
  end
end

-- Flag probe (temporary, to build a "dropped flag returns" timer): battleground chat is secret here, so the map's flag
-- positions are the only way to see a drop. Logs every change of the flags on the map (and of the score widgets) to
-- ForeverBGDB.flagLog with the match time; read it after a game to learn what a dropped flag looks like.
WSG.LOG_MAX = 600
function WSG.flagProbe()
  local log = ns.db and ns.db.flagLog
  if not log or not (C_PvP and C_PvP.GetBattlefieldFlagPosition) then return end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local n = GetNumBattlefieldFlagPositions and ns.safe(GetNumBattlefieldFlagPositions()) or 0
  if not map or type(n) ~= "number" then return end
  local parts = {}
  for i = 1, math.min(n, 4) do
    local ok, x, y, tex = pcall(C_PvP.GetBattlefieldFlagPosition, i, map)
    x, y, tex = ok and ns.safe(x), ok and ns.safe(y), ok and ns.safe(tex)
    parts[#parts + 1] = (type(x) == "number" and type(y) == "number")
        and string.format("%d:%.3f,%.3f:%s", i, x, y, tostring(tex)) or (i .. ":-:" .. tostring(tex))
  end
  local ws = {}
  for _, w in ipairs(ns.readWidgets()) do ws[#ws + 1] = tostring(w.id or "") .. "=" .. tostring(w.text or w.left or "") .. "/" .. tostring(w.state or "") end
  local line = table.concat(parts, " ") .. " | " .. table.concat(ws, ";")
  if line == WSG.lastProbe then return end
  WSG.lastProbe = line
  log[#log + 1] = string.format("%d %s", math.floor(matchTime() or 0), line)
  while #log > WSG.LOG_MAX do table.remove(log, 1) end
end

-- each side's "x/3" widget: score and state (2 = that side is carrying the other side's flag). Alliance first.
function WSG.flags()
  local out = {}
  for _, w in ipairs(ns.readWidgets()) do
    local a, b = WM.parseScore(w.text)
    if a and b and b <= 5 then out[#out + 1] = { score = a, state = ns.safe(w.state) } end
  end
  if #out >= 2 then return { alliance = out[1], horde = out[2] } end
end

-- A dropped flag goes back to its base after 10 s unless someone picks it up. The carrier's widget stops showing
-- "carrying" without the score moving (a capture moves the score) - that's the drop.
function WSG:dropCheck()
  local fl = WSG.flags()
  if not fl then return end
  local mine = isAlliance() and "alliance" or "horde"
  self.fprev = self.fprev or {}
  for carrier, cur in pairs(fl) do
    local key = "drop:" .. carrier
    local prev = self.fprev[carrier]
    local scored = prev and prev.scoredAt
    if prev and cur.score > prev.score then scored = now() end
    if prev then
      -- the score usually moves a moment before the carrier's state does: a cap, not a drop
      local justCapped = scored and now() - scored < 3
      if prev.state == 2 and cur.state ~= 2 and cur.score == prev.score and not justCapped and ns.db.flagDrop then
        local ours = carrier ~= mine          -- they were carrying OUR flag
        local owner = ours and mine or (mine == "horde" and "alliance" or "horde")
        B.start(key, ours and "Our flag returns" or "Their flag returns", WSG.RETURN, 136441, owner, { zone = true })
      elseif cur.state == 2 or cur.score > prev.score then
        B.stop(key)                            -- picked up again, or it was a capture after all
      end
    end
    self.fprev[carrier] = { score = cur.score, state = cur.state, scoredAt = scored }
  end
end

function WSG:enter()
  self.prev = nil; self.lastLine = nil; self.fprev = nil; WSG.lastProbe = nil
  if ns.db then ns.db.flagLog = ns.db.flagLog or {}; local l = ns.db.flagLog; l[#l + 1] = "--- new game " .. (date and date("%m-%d %H:%M") or "") end
  self:update()
end
function WSG:exit() P.hide() end
function WSG:update()
  pcall(WSG.flagProbe)
  pcall(self.dropCheck, self)
  local our, their, max = WSG.read()
  if not our then
    P.set(GREY .. "Warsong Gulch|r", "score not readable yet")
    return
  end
  -- a capture: the flag comes back after 12 s
  if self.prev and (our > self.prev[1] or their > self.prev[2]) then
    if ns.db.flag then B.start("flag", "Flag respawns", WSG.RESPAWN, { 136441, 0, 1, 0, 1 }, our > self.prev[1] and (isAlliance() and "alliance" or "horde") or (isAlliance() and "horde" or "alliance"), { zone = true }) end
  end
  self.prev = { our, their }
  local status = WM.wsg(our, their, max)
  local col = (our > their) and GREEN or (their > our) and RED or YELLOW
  local mine = isAlliance() and "Alliance" or "Horde"
  local l1 = string.format("%s%s %d - %d|r", col, mine, our, their)
  if status ~= self.lastLine then
    if status == "your next cap wins" then ns.alert("Your next cap WINS", 0.3, 1, 0.3)
    elseif status == "their next cap wins - stop it" then ns.alert("Their next cap wins - get the flag back!", 1, 0.3, 0.3) end
    self.lastLine = status
  end
  P.set(l1, status)
end
ns.registerZone({ 489, 2106, 726 }, WSG)

-- ================================================================= Alterac Valley (Forever)
-- At 20:00 each general is buffed once per bunker/tower of theirs still standing.
local AV = { caps = true, name = "Alterac Valley" }
G.AV = AV
AV.ALLIANCE_DOWN = { [1352] = true, [1355] = true, [1380] = true, [1389] = true }  -- Dun Baldar N/S, Icewing, Stonehearth (destroyed)
AV.HORDE_DOWN = { [1362] = true, [1377] = true, [1405] = true, [1528] = true }     -- East/West Frostwolf, Iceblood, Tower Point (destroyed)

function AV.destroyed()
  local a, h = 0, 0
  if not (C_Map and C_AreaPoiInfo) then return a, h end
  local map = C_Map.GetBestMapForUnit("player")
  if not map then return a, h end
  for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(map) or {}) do
    if AV.ALLIANCE_DOWN[id] then a = a + 1 end
    if AV.HORDE_DOWN[id] then h = h + 1 end
  end
  return a, h
end

-- lines for: their/our destroyed counts, seconds until the buffs (nil = unknown)
function AV.lines(theirDown, ourDown, untilBuff)
  local ts, os = WM.avStacks(theirDown), WM.avStacks(ourDown)
  local when = untilBuff and untilBuff > 0 and (" in " .. ns.mmss(untilBuff)) or ""
  local l1 = ts == 0 and (GREEN .. "Their general gets no buffs|r")
          or string.format("%sTheir general: x%d buffs%s|r - burn %d more", ts > 2 and RED or YELLOW, ts, when, ts)
  local l2 = os == 0 and (RED .. "Your general gets no buffs|r")
          or string.format("Your general: x%d buffs%s", os, when)
  return l1, l2, ts, os
end

function AV:enter(id)
  T.startCaps(id == 2197 and 241 or 300)    -- 5 min on Forever; Korrak's Revenge 4 min
  self.engagedAt = nil
  self:update()
end
function AV:exit() T.stopCaps(); P.hide(); B.stop("avbuff") end
function AV:update()
  local mine = isAlliance() and "alliance" or "horde"
  local a, h = AV.destroyed()
  local theirDown, ourDown = (mine == "horde") and a or h, (mine == "horde") and h or a
  local mt = matchTime()
  local left = mt and (WM.AV.BUFF_AT - mt) or nil
  local l1, l2, ts = AV.lines(theirDown, ourDown, left)
  P.set(l1, l2)
  if ns.db.avbuff and left and left > 0 and ts > 0 then
    local label = string.format("Enemy general buffs x%d", ts)
    local bar = B.get("avbuff")
    if not bar or bar.label ~= label or math.abs((B.remaining("avbuff") or 0) - left) > 3 then
      B.start("avbuff", label, left, 236452, mine == "horde" and "alliance" or "horde", { max = WM.AV.BUFF_AT, zone = true })
    end
  elseif not (left and left > 0 and ts > 0) then
    B.stop("avbuff")
  end
end
ns.registerZone({ 30, 2197 }, AV)

-- ================================================================= Darkspear Islands (Forever)
local DI = { caps = true, name = "Darkspear Islands", SCORE_WIDGET = 7467, RESPAWN = 23 }
G.DI = DI
function DI:enter() T.startCaps(60); self.st = WM.newTicker(); self:update() end
function DI:exit() T.stopCaps(); B.stop("estimate"); P.hide() end
function DI:update()
  local sc = ns.widget(DI.SCORE_WIDGET, "double")
  if not (sc and sc.leftBarMax) then P.hide(); return end
  local L, R, max = ns.safe(sc.leftBarValue), ns.safe(sc.rightBarValue), ns.safe(sc.leftBarMax)
  if type(L) ~= "number" or type(R) ~= "number" or type(max) ~= "number" or max <= 0 then return end
  local our, their = R, L
  if isAlliance() then our, their = L, R end
  local t = now()
  local capUs = WM.tick(self.st, "us", our, t)
  local capThem = WM.tick(self.st, "them", their, t)
  if (capUs or capThem) and ns.db.flag then
    local mine = isAlliance() and "alliance" or "horde"
    B.start("flag", "Flag respawns", DI.RESPAWN, { 136441, 0, 1, 0, 1 }, capUs and mine or (mine == "horde" and "alliance" or "horde"), { zone = true })
  end
  local who, secs, fu, ft = WM.raceProject(our, their, WM.rate(self.st, "us"), WM.rate(self.st, "them"), max)
  local l1 = string.format("%d - %d", our, their)
  local l2 = who == "us" and string.format("%sWinning|r in %s  -  %d to %d", GREEN, ns.mmss(secs), fu, ft)
          or who == "them" and string.format("%sLosing|r in %s  -  %d to %d", RED, ns.mmss(secs), fu, ft)
          or "learning the tick rate..."
  P.set(l1, l2)
  P.winner(who)
  P.estimateBar(who, secs, fu, ft)
end
ns.registerZone({ 2997 }, DI)
