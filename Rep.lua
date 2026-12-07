-- Forever BG: games to exalted. Rep per game is measured, not assumed (Forever changes the numbers): your rep when
-- you enter a battleground vs when you leave, filed as a win or a loss - and as a bonus-week game or a normal one,
-- since the battleground of the week pays more. Marks: rep per turn-in is learned the same way (a battleground
-- faction going up while that battleground's marks go down, outside a battleground).
local _, ns = ...
ns = ns or ForeverBG
local R = { KEEP = 20, EXALTED = 42000, WEEK = 7 * 86400 }
ns.RepTrack = R

-- battleground -> { Horde faction, Alliance faction, mark item }. Darkspear Islands (Forever's own) has its faction
-- learned from your first finished game there: whichever faction went up the most.
R.BG = {
  ["Warsong Gulch"]     = { horde = 889, alliance = 890, mark = 20558 },
  ["Arathi Basin"]      = { horde = 510, alliance = 509, mark = 20559 },
  ["Alterac Valley"]    = { horde = 729, alliance = 730, mark = 20560 },
  ["Darkspear Islands"] = { learn = true },
}
R.ORDER = { "Warsong Gulch", "Darkspear Islands", "Arathi Basin", "Alterac Valley" }

-- Battleground of the week: a fixed rotation that moves on at the weekly reset (Tuesday). No Alterac Valley week.
R.ROTATION = { "Warsong Gulch", "Darkspear Islands", "Arathi Basin" }
R.ANCHOR = 1796137200   -- Tue 1 Dec 2026 15:00 UTC: a Warsong Gulch week

local function now() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
-- start of the current reset week (the client knows exactly when the next reset is)
function R.weekStart()
  local t = now()
  if C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
    local ok, s = pcall(C_DateAndTime.GetSecondsUntilWeeklyReset)
    s = ok and ns.safe(s)
    if type(s) == "number" and s > 0 then return t + s - R.WEEK end
  end
  return R.ANCHOR + math.floor((t - R.ANCHOR) / R.WEEK) * R.WEEK
end
-- battleground of the week `ahead` weeks from now (0 = this week), and when that week starts
function R.weekBG(ahead)
  local ws = R.weekStart() + (ahead or 0) * R.WEEK
  local k = math.floor((ws - R.ANCHOR) / R.WEEK + 0.5) % #R.ROTATION
  return R.ROTATION[k + 1], ws
end
-- next bonus week for bg: weeks ahead (0 = now) and its start time
function R.nextBonus(bg)
  for k = 0, #R.ROTATION - 1 do
    local b, ws = R.weekBG(k)
    if b == bg then return k, ws end
  end
end

local function side() return ns.myFaction() == "Alliance" and "alliance" or "horde" end
function R.faction(bg)
  local b = R.BG[bg]
  if not b then return end
  if b.learn then return ns.db and ns.db.repFaction and ns.db.repFaction[bg] end
  return b[side()]
end

-- standing, name, exalted, tier or nil
function R.standing(fid)
  if not (fid and C_Reputation and C_Reputation.GetFactionDataByID) then return end
  local ok, d = pcall(C_Reputation.GetFactionDataByID, fid)
  if not ok or type(d) ~= "table" then return end
  local s, reaction = ns.safe(d.currentStanding), ns.safe(d.reaction)
  if type(s) ~= "number" then return end
  local lo, hi = ns.safe(d.currentReactionThreshold), ns.safe(d.nextReactionThreshold)
  local tier = { reaction = reaction, lo = type(lo) == "number" and lo or nil, hi = type(hi) == "number" and hi or nil }
  return s, ns.safe(d.name), (type(reaction) == "number" and reaction >= 8) or s >= R.EXALTED, tier
end

-- every faction in the reputation list: id -> standing (to find which one a battleground pays)
function R.allStandings()
  local out = {}
  if not (C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex) then return out end
  local okN, n = pcall(C_Reputation.GetNumFactions)
  n = okN and ns.safe(n)
  if type(n) ~= "number" then return out end
  for i = 1, n do
    local ok, d = pcall(C_Reputation.GetFactionDataByIndex, i)
    if ok and type(d) == "table" and (not d.isHeader or d.isHeaderWithRep) then
      local id, s = ns.safe(d.factionID), ns.safe(d.currentStanding)
      if type(id) == "number" and type(s) == "number" then out[id] = s end
    end
  end
  return out
end

function R.marks(bg)
  local b = R.BG[bg]
  if not (b and b.mark) then return 0 end
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f, b.mark, true)
  n = ok and ns.safe(n)
  return type(n) == "number" and n or 0
end

local function stats(bg)
  ns.db.rep = ns.db.rep or {}
  local st = ns.db.rep[bg]
  if not st then st = { v = 2 }; ns.db.rep[bg] = st end
  st.win, st.loss, st.bwin, st.bloss = st.win or {}, st.loss or {}, st.bwin or {}, st.bloss or {}
  st.mw, st.ml = st.mw or {}, st.ml or {}      -- marks gained per win / per loss
  if not st.v then
    -- v1.2.5 didn't tell bonus weeks apart; it only ran during a Warsong Gulch week, so those games were bonus games
    if bg == "Warsong Gulch" then st.bwin, st.bloss, st.win, st.loss = st.win, st.loss, {}, {} end
    st.v = 2
  end
  return st
end
R.stats = stats

local function avg(t) if #t == 0 then return end; local s = 0; for _, v in ipairs(t) do s = s + v end; return s / #t end
local function push(t, v) t[#t + 1] = v; while #t > R.KEEP do table.remove(t, 1) end end

-- how much more a bonus-week game pays than a normal one, from battlegrounds where you've played both (nil until then)
function R.bonusRatio()
  local rs = {}
  for bg in pairs(R.BG) do
    local st = ns.db.rep and ns.db.rep[bg]
    if st then
      st = stats(bg)
      local b, n = avg(st.bwin), avg(st.win)
      if b and n and n > 0 then rs[#rs + 1] = b / n end
    end
  end
  if #rs == 0 then return end
  table.sort(rs)
  return rs[math.floor((#rs + 1) / 2)]
end

-- Starting assumptions for a normal week, until your own games replace them (Forever's numbers aren't published).
-- Warsong Gulch: a bonus-week win measured +135, a loss +0; 1.5x for the bonus week gives the normal-week win.
R.ASSUME = {
  ["Warsong Gulch"]     = { win = 90,  loss = 0 },
  ["Darkspear Islands"] = { win = 90,  loss = 0 },
  ["Arathi Basin"]      = { win = 100, loss = 40 },
  ["Alterac Valley"]    = { win = 400, loss = 150 },
}
R.BONUS_ASSUME = 1.5
-- Marks: a game gives marks (3 for a win, 1 for a loss to start with; measured from your bags before and after each
-- game), and turning 3 in gives 100 rep (rep per mark measured at your turn-ins).
R.MARKS = { win = 3, loss = 1 }
R.MARK_REP = 100 / 3

-- Legacy talent Diplomat (Resourcefulness tree): +2% reputation per rank, 10% at 5/5. Read from the legacy talent trees (Professions / Adventure / Progression): a learned
-- node whose name or description mentions reputation, and the percent in it. Settings: auto (this), on (+the
-- "Rep bonus" slider, ns.db.legacyPct, default 10%), off.
R.LEGACY_TREES = { 1187, 1188, 1189 }
R.LEGACY_DEFAULT = 10
function R.detectLegacy()
  local T = C_Traits
  if not (T and T.GetConfigIDByTreeID and T.GetTreeNodes and T.GetNodeInfo and T.GetEntryInfo and T.GetDefinitionInfo) then return end
  local readable = false
  for _, tree in ipairs(R.LEGACY_TREES) do
    local okC, cfg = pcall(T.GetConfigIDByTreeID, tree)
    local okN, nodes = pcall(T.GetTreeNodes, tree)
    if okC and cfg and okN and type(nodes) == "table" then
      readable = true
      for _, node in ipairs(nodes) do
        local ok, info = pcall(T.GetNodeInfo, cfg, node)
        local rank = ok and type(info) == "table" and ns.safe(info.activeRank) or 0
        local entry = ok and type(info) == "table" and info.activeEntry and ns.safe(info.activeEntry.entryID)
        if type(rank) == "number" and rank > 0 and entry then
          local okE, e = pcall(T.GetEntryInfo, cfg, entry)
          local okD, d = pcall(T.GetDefinitionInfo, okE and e and e.definitionID or 0)
          if okD and type(d) == "table" then
            local spell = ns.safe(d.overriddenSpellID) or ns.safe(d.spellID)
            local text = (ns.safe(d.overrideName) or "") .. " " .. (ns.safe(d.overrideDescription) or "")
            if spell and C_Spell then
              local okS, n = pcall(C_Spell.GetSpellName, spell); text = text .. " " .. tostring(okS and ns.safe(n) or "")
              local okDs, ds = pcall(C_Spell.GetSpellDescription, spell); text = text .. " " .. tostring(okDs and ns.safe(ds) or "")
            end
            if text:lower():find("reputation") or text:find("Diplomat") then
              local pct = tonumber(text:match("(%d+)%%"))
              return pct or R.LEGACY_DEFAULT
            end
          end
        end
      end
    end
  end
  return readable and 0 or nil       -- 0: trees read, no rep talent; nil: couldn't read them
end
-- the bonus % set by hand for "on"
function R.bonusPct()
  local p = ns.db and tonumber(ns.db.legacyPct)
  return p or R.LEGACY_DEFAULT
end
-- the multiplier for numbers that aren't your own measured games (assumptions, the turn-in), and where it came from
function R.legacy()
  local mode = ns.db and ns.db.legacyRep or "auto"
  if mode == "on" then return 1 + R.bonusPct() / 100, "on" end
  if mode == "off" then return 1, "off" end
  if R.legacyPct == nil or (GetTime() - (R.legacyAt or -999)) > 60 then
    R.legacyPct, R.legacyAt = R.detectLegacy(), GetTime()
  end
  return 1 + (R.legacyPct or 0) / 100, R.legacyPct == nil and "not readable" or (R.legacyPct > 0 and "detected" or "none")
end

-- rep per win / loss for a bonus week or a normal one: w, l, wins counted, losses counted, how ("measured",
-- "scaled" = the other kind of week times the bonus ratio, "assumed" = R.ASSUME)
function R.rates(bg, bonus)
  local st = stats(bg)
  local W, L = bonus and st.bwin or st.win, bonus and st.bloss or st.loss
  if #W + #L > 0 then return avg(W), avg(L), #W, #L, "measured" end
  local ratio = R.bonusRatio() or R.BONUS_ASSUME
  local W2, L2 = bonus and st.win or st.bwin, bonus and st.loss or st.bloss
  if #W2 + #L2 > 0 then
    local w, l = avg(W2), avg(L2)
    local k = bonus and ratio or 1 / ratio
    return w and w * k, l and l * k, #W2, #L2, "scaled"
  end
  local a = R.ASSUME[bg]
  if not a then return nil, nil, 0, 0, nil end
  local k = (bonus and ratio or 1) * R.legacy()
  return a.win * k, a.loss * k, 0, 0, "assumed"
end

-- marks per win / loss and rep per mark for bg (Calculator edits, else measured, else R.MARKS / R.MARK_REP), and the
-- rep that adds to a win and to a loss
function R.turnin(bg)
  local b = R.BG[bg]
  local c = ns.db and ns.db.calc and ns.db.calc[bg] or {}
  local st = stats(bg)
  local t = {}
  if not (b and b.mark) then
    t.marksWin, t.marksLoss, t.perMark = 0, 0, 0
  else
    t.marksWin = c.marksWin or avg(st.mw) or R.MARKS.win
    t.marksLoss = c.marksLoss or avg(st.ml) or R.MARKS.loss
    t.perMark = c.perMark or st.perMark or R.MARK_REP * R.legacy()
    t.measured = (#st.mw + #st.ml > 0) and st.perMark ~= nil
  end
  t.perWin, t.perLoss = t.marksWin * t.perMark, t.marksLoss * t.perMark
  return t
end

-- rep the marks you hold will give when turned in (measured rep per mark, else the turn-in's rep / wins)
function R.marksRep(bg)
  local n = R.marks(bg)
  if n <= 0 then return 0 end
  local st = stats(bg)
  return n * R.turnin(bg).perMark
end
-- rep still to earn by playing: to exalted, minus what your marks will bring
function R.toEarn(bg, s) return math.max(0, R.EXALTED - s - R.marksRep(bg)) end

-- Calculator: day by day through the real rotation until exalted.
-- p = { left, winB, winN, lossB, lossN, wr (0-1), perDay, every, turnRep, weekly, bonusAt = fn(t) -> bool, t0, maxDays }
-- -> { games, wins, days, reached (bool), onlyBonusGames, allWinsBonus, allWinsNormal }
function R.calc(p)
  local fromMarks = math.max(0, (p.marks or 0) * (p.perMark or 0))
  local left = p.left - fromMarks
  local out = { games = 0, wins = 0, days = 0, fromMarks = math.min(fromMarks, math.max(0, p.left)), fromGames = 0, fromTurnins = 0 }
  local turnWin, turnLoss = p.marksWin * p.perMark, p.marksLoss * p.perMark
  local function g(rep) return rep > 0 and math.ceil(math.max(0, left) / rep) or nil end
  out.allWinsBonus, out.allWinsNormal = g(p.winB + turnWin), g(p.winN + turnWin)
  local perGameB = p.wr * (p.winB + turnWin) + (1 - p.wr) * (p.lossB + turnLoss)
  out.onlyBonusGames = perGameB > 0 and math.ceil(math.max(0, left) / perGameB) or nil
  if left <= 0 then out.reached = true; return out end
  if p.perDay <= 0 then return out end
  for d = 0, (p.maxDays or 730) - 1 do
    local bonus = p.bonusAt(p.t0 + d * 86400)
    for _ = 1, p.perDay do
      local win = p.wr
      local game = win * (bonus and p.winB or p.winN) + (1 - win) * (bonus and p.lossB or p.lossN)
      local turn = win * turnWin + (1 - win) * turnLoss
      out.games, out.wins = out.games + 1, out.wins + win
      out.fromGames, out.fromTurnins = out.fromGames + game, out.fromTurnins + turn
      left = left - game - turn
      if left <= 0 then
        out.days, out.reached = d + 1, true
        out.wins = math.ceil(out.wins)
        return out
      end
    end
  end
  out.days = p.maxDays or 730
  out.wins = math.ceil(out.wins)
  return out
end

-- the Calculator tab's inputs for bg: your own numbers (or the assumptions), with the tab's edits on top
R.CALC_FIELDS = { "left", "marks", "winB", "winN", "lossB", "lossN", "wrPct", "perDay", "marksWin", "marksLoss", "perMark" }
function R.calcInputs(bg)
  local c = ns.db.calc and ns.db.calc[bg] or {}
  local s = R.standing(R.faction(bg))
  local st = stats(bg)
  local wb, lb = R.rates(bg, true)
  local wn, ln = R.rates(bg, false)
  local W = math.max(st.wins or 0, #st.win + #st.bwin)
  local L = math.max(st.losses or 0, #st.loss + #st.bloss)
  local t = R.turnin(bg)
  local d = {
    left = s and math.max(0, R.EXALTED - s) or R.EXALTED - 21000,
    marks = R.marks(bg),
    winB = wb or 0, winN = wn or 0, lossB = lb or 0, lossN = ln or 0,
    wrPct = (W + L > 0) and math.floor(W / (W + L) * 100 + 0.5) or 50,
    perDay = 10, marksWin = t.marksWin, marksLoss = t.marksLoss, perMark = t.perMark,
  }
  local out = { auto = {} }
  for _, k in ipairs(R.CALC_FIELDS) do
    out[k] = c[k] or d[k]
    out.auto[k] = c[k] == nil
  end
  out.marksRep = out.marks * out.perMark
  return out
end

function R.calcFor(bg)
  local i = R.calcInputs(bg)
  local ws0 = R.weekStart()
  local function weekOf(t) return math.floor((t - ws0) / R.WEEK) end
  local r = R.calc({
    left = i.left, marks = i.marks, perMark = i.perMark,
    winB = i.winB, winN = i.winN, lossB = i.lossB, lossN = i.lossN, wr = math.max(0, math.min(100, i.wrPct)) / 100,
    perDay = math.floor(i.perDay), marksWin = i.marksWin, marksLoss = i.marksLoss,
    t0 = now(), weekOf = weekOf, bonusAt = function(t) return R.weekBG(weekOf(t)) == bg end,
  })
  return r, i
end

-- ------------------------------------------------------------- per game
function R.enter(m)
  R.game = nil
  local bg = m and m.name
  if not (bg and R.BG[bg]) then return end
  local g = { bg = bg, bonus = R.weekBG(0) == bg, marks0 = R.BG[bg].mark and R.marks(bg) }
  local fid = R.faction(bg)
  if fid then
    g.fid, g.start = fid, R.standing(fid)
    if not g.start then return end
  else
    g.all = R.allStandings()            -- faction not known yet: compare them all when the game is over
  end
  R.game = g
end

-- 0 = Horde, 1 = Alliance (polled while inside: it's gone once you leave)
function R.checkWinner()
  if not (R.game and GetBattlefieldWinner) then return end
  local ok, w = pcall(GetBattlefieldWinner)
  w = ok and ns.safe(w)
  if w == 0 or w == 1 then R.game.won = (w == 1) == (side() == "alliance") end
end

function R.leave()
  local g = R.game
  R.game = nil
  if not g then return end
  R.checkWinner()
  if g.won == nil then return end            -- left before the end: not a full game
  local gain
  if g.fid then
    local s = R.standing(g.fid)
    if not s then return end
    gain = s - g.start
  else
    local best, bestGain = nil, 0
    for id, s in pairs(R.allStandings()) do
      local d = g.all[id] and s - g.all[id] or 0
      if d > bestGain then best, bestGain = id, d end
    end
    if not best then return end              -- nothing went up: can't tell which faction it is yet
    ns.db.repFaction = ns.db.repFaction or {}
    ns.db.repFaction[g.bg] = best
    gain = bestGain
  end
  if gain < 0 then return end
  local st = stats(g.bg)
  push(st[(g.bonus and "b" or "") .. (g.won and "win" or "loss")], gain)
  if g.marks0 then
    local dm = R.marks(g.bg) - g.marks0
    if dm >= 0 and dm <= 10 then push(st[g.won and "mw" or "ml"], dm) end
  end
  if g.won then st.wins = (st.wins or 0) + 1 else st.losses = (st.losses or 0) + 1 end
  R.save()
  local o = ns.Options and ns.Options.frame
  if o and o.stats and o:IsShown() then pcall(o.stats.refresh) end
  if ns.db.repReport ~= false then
    ns.say(string.format("%s: +%d rep%s. %s", g.won and "Win" or "Loss", gain, g.bonus and " (bonus week)" or "", R.line(g.bg) or ""))
  end
end

-- ------------------------------------------------------------- your standing, kept in the saved settings
function R.save()
  if not ns.db then return end
  local who = UnitName and UnitName("player") or "?"
  ns.db.standing = ns.db.standing or {}
  local t = { t = now() }
  for bg in pairs(R.BG) do t[bg] = R.standing(R.faction(bg)) end
  ns.db.standing[who] = t
end

-- ------------------------------------------------------------- marks: learn rep per mark from a turn-in
R.last, R.pend = {}, {}
function R.watch()
  if not ns.db then return end
  if not ns.current then
    local t = GetTime()
    for bg in pairs(R.BG) do
      local s = R.standing(R.faction(bg))
      local n = R.marks(bg)
      local prev = R.last[bg]
      if s and prev then
        -- the rep and the bag update arrive as separate events, in either order: pair them within a few seconds
        local p = R.pend[bg]
        if not p or t - p.t > 10 then p = { rep = 0, marks = 0, t = t }; R.pend[bg] = p end
        if s > prev.s then p.rep, p.t = p.rep + (s - prev.s), t end
        if n < prev.marks then p.marks, p.t = p.marks + (prev.marks - n), t end
        if p.rep > 0 and p.marks > 0 then stats(bg).perMark = p.rep / p.marks; R.pend[bg] = nil end
      end
      if s then R.last[bg] = { s = s, marks = n } end
    end
  end
  R.save()
end
ns.on("UPDATE_FACTION", function() R.watch() end)
ns.on("BAG_UPDATE_DELAYED", function() R.watch() end)
ns.on("PLAYER_ENTERING_WORLD", function() R.save() end)

-- ------------------------------------------------------------- the counter
local function games(left, per) return per and per > 0 and math.ceil(left / per) or nil end
local function num(n) n = math.floor(n + 0.5); return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
local function day(t) return date and date("%a %b %d", t) or "" end

-- "12 wins or 31 losses (~18 games at your 55% win rate)" for `left` rep; nil when nothing is measured yet
function R.gamesText(bg, left, bonus)
  local w, l, nw, nl = R.rates(bg, bonus)
  local t = R.turnin(bg)
  local tp, tl = t.perWin, t.perLoss
  local gw, gl = games(left, w and (w + tp)), games(left, l and (l + tl))
  local parts = {}
  if gw then parts[#parts + 1] = gw .. " wins" end
  if gl then parts[#parts + 1] = gl .. " losses" end
  if #parts == 0 then return end
  local txt = table.concat(parts, " or ")
  if w and l and nw + nl >= 4 then
    local wr = nw / (nw + nl)
    local g = games(left, wr * (w + tp) + (1 - wr) * (l + tl))
    if g then txt = txt .. string.format(" (~%d games at your %d%% win rate)", g, math.floor(wr * 100 + 0.5)) end
  end
  return txt
end

-- one line: "Warsong Outriders: 14,320 to exalted - 12 wins or 31 losses; 9 marks = +900"
function R.line(bg)
  local s, name, done = R.standing(R.faction(bg))
  if not s then return end
  if done then return (name or bg) .. ": Exalted" end
  local left = R.toEarn(bg, s)
  local bonus = R.weekBG(0) == bg
  local txt = string.format("%s: %s to exalted", name or bg, num(left))
  local g = R.gamesText(bg, left, bonus)
  txt = txt .. (g and (" - " .. g .. (bonus and " at bonus-week rep" or "")) or " - finish a game to learn rep per game")
  if g then
    local w2, _, _, _, how2 = R.rates(bg, not bonus)
    local g2 = games(left, w2 and (w2 + R.turnin(bg).perWin))
    if g2 then txt = txt .. string.format(" (%s: %d wins%s)", bonus and "normal weeks" or "bonus week", g2, how2 ~= "measured" and ", est." or "") end
  end
  local st, n = stats(bg), R.marks(bg)
  if n > 0 then
    txt = txt .. (st.perMark and string.format("; %d marks = +%d", n, math.floor(n * st.perMark)) or string.format("; %d marks (turn some in to learn their rep)", n))
  end
  return txt
end

-- everything the Stats tab shows for one battleground
function R.summary(bg)
  local out = { record = "", rates = "Rep per game: finish a game here", left = "", marks = "", week = "" }
  local s, name, done, tier = R.standing(R.faction(bg))
  local st = stats(bg)
  local bonus = R.weekBG(0) == bg
  local W, L = st.wins or (#st.win + #st.bwin), st.losses or (#st.loss + #st.bloss)
  out.record = (W + L > 0) and string.format("Record: |cff33ff33%d won|r, |cffff4444%d lost|r  (%d%%)", W, L, math.floor(W / (W + L) * 100 + 0.5))
               or "Record: no finished games yet"
  local function per(b)
    local w, l, _, _, how = R.rates(bg, b)
    if not how then return end
    local est = how == "assumed" and " (assumed)" or how ~= "measured" and " est." or ""
    return string.format("%s %s win, %s loss%s", b and "bonus week" or "normal week",
      w and ("+" .. num(w)) or "?", l and ("+" .. num(l)) or "?", est)
  end
  local pb, pn = per(true), per(false)
  if pb or pn then
    out.rates = "Rep per game:  " .. table.concat({ pb or "bonus week ?", pn or "normal week ?" }, "   ·   ")
  end
  if R.BG[bg].mark then
    local n = R.marks(bg)
    out.marks = n > 0 and (st.perMark and string.format("Marks: %d  (worth +%s rep)", n, num(n * st.perMark))
                            or string.format("Marks: %d  (turn some in to learn their rep)", n)) or "Marks: none"
  end
  local k, ws = R.nextBonus(bg)
  if k == 0 then out.week = "|cff33ff33Bonus week now|r - until " .. day(ws + R.WEEK)
  elseif k then out.week = "Next bonus week starts " .. day(ws)
  else out.week = "No bonus week" end
  if not s then
    if R.BG[bg].learn and not R.faction(bg) then out.left = "Finish a game here to find its reputation" end
    return out
  end
  out.name = name
  out.exalted = done
  local label = tier.reaction and _G["FACTION_STANDING_LABEL" .. tier.reaction] or ""
  if done then
    out.progress, out.barText, out.left = 1, "Exalted", "|cff33ccffExalted - nothing left to earn here|r"
  else
    if tier.lo and tier.hi and tier.hi > tier.lo then
      out.progress = (s - tier.lo) / (tier.hi - tier.lo)
      out.barText = string.format("%s  %s / %s", label, num(s - tier.lo), num(tier.hi - tier.lo))
    end
    local left = R.toEarn(bg, s)
    local function wins(b)
      local w, _, _, _, how = R.rates(bg, b)
      local g = games(left, w and (w + R.turnin(bg).perWin))
      return g and string.format("%s%d wins%s", b and "bonus week " or "normal week ", g, how ~= "measured" and " (est.)" or "")
    end
    local g = R.gamesText(bg, left, bonus)
    if g then
      local other = wins(not bonus)
      local mk = R.marksRep(bg)
      out.left = string.format("To earn: %s rep%s  =  %s%s", num(left), mk > 0 and (" (after +" .. num(mk) .. " from marks)") or "", g, bonus and " now" or "")
      if other then out.left = out.left .. "   ·   " .. other end
    else
      out.left = string.format("To earn: %s rep  -  finish a game here to estimate games left", num(left))
    end
  end
  return out
end

-- the panel line inside a battleground: "Exalted in 68 wins (bonus week)"
function R.short(bg)
  if not R.BG[bg] then return end
  local s, _, done = R.standing(R.faction(bg))
  if not s then return end
  if done then return "|cff33ccffExalted|r" end
  local bonus = R.weekBG(0) == bg
  local w = R.rates(bg, bonus)
  local g = games(R.toEarn(bg, s), w and (w + R.turnin(bg).perWin))
  if not g then return end
  return string.format("|cff9e998fExalted in|r %d win%s%s", g, g == 1 and "" or "s", bonus and " |cff33ff33(bonus week)|r" or "")
end

function R.report()
  local b = R.weekBG(0)
  local nb, nws = R.weekBG(1)
  ns.say(string.format("Bonus week: %s. From %s: %s", b, day(nws), nb))
  local any
  for _, bg in ipairs(R.ORDER) do
    local l = R.line(bg)
    if l then ns.say(l); any = true end
  end
  if not any then ns.say("no battleground reputation found yet") end
end

-- poll the winner while inside (cheap; the result vanishes when you leave)
local f = CreateFrame("Frame")
local acc = 0
f:SetScript("OnUpdate", function(_, e)
  acc = acc + e
  if acc < 2 then return end
  acc = 0
  if ns.current and R.game and R.game.won == nil then R.checkWinner() end
end)
ns.on("UPDATE_BATTLEFIELD_STATUS", function() if ns.current then R.checkWinner() end end)
