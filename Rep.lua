-- Forever BG: games to exalted. Rep per game is measured, not assumed (Forever changes the numbers): your rep when
-- you enter a battleground vs when you leave, filed as a win or a loss. Marks: rep per turn-in is learned the same way
-- (a battleground faction going up while that battleground's marks go down, outside a battleground).
local _, ns = ...
ns = ns or ForeverBG
local R = { KEEP = 20, EXALTED = 42000 }
ns.RepTrack = R

-- battleground -> { Horde faction, Alliance faction, mark item }
R.BG = {
  ["Warsong Gulch"]  = { horde = 889, alliance = 890, mark = 20558 },
  ["Arathi Basin"]   = { horde = 510, alliance = 509, mark = 20559 },
  ["Alterac Valley"] = { horde = 729, alliance = 730, mark = 20560 },
}
R.ORDER = { "Warsong Gulch", "Arathi Basin", "Alterac Valley" }

local function side() return ns.myFaction() == "Alliance" and "alliance" or "horde" end
function R.faction(bg) local b = R.BG[bg]; return b and b[side()] end

-- { standing, name, exalted } or nil
function R.standing(fid)
  if not (fid and C_Reputation and C_Reputation.GetFactionDataByID) then return end
  local ok, d = pcall(C_Reputation.GetFactionDataByID, fid)
  if not ok or type(d) ~= "table" then return end
  local s, reaction = ns.safe(d.currentStanding), ns.safe(d.reaction)
  if type(s) ~= "number" then return end
  return s, ns.safe(d.name), (type(reaction) == "number" and reaction >= 8) or s >= R.EXALTED
end

function R.marks(bg)
  local b = R.BG[bg]
  if not b then return 0 end
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f, b.mark, true)
  n = ok and ns.safe(n)
  return type(n) == "number" and n or 0
end

local function stats(bg)
  ns.db.rep = ns.db.rep or {}
  ns.db.rep[bg] = ns.db.rep[bg] or { win = {}, loss = {}, perMark = nil }
  return ns.db.rep[bg]
end

local function avg(t) if #t == 0 then return end; local s = 0; for _, v in ipairs(t) do s = s + v end; return s / #t end
local function push(t, v) t[#t + 1] = v; while #t > R.KEEP do table.remove(t, 1) end end

-- ------------------------------------------------------------- per game
function R.enter(m)
  local fid = m and R.faction(m.name)
  R.game = nil
  if not fid then return end
  local s = R.standing(fid)
  if s then R.game = { bg = m.name, fid = fid, start = s } end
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
  local s = R.standing(g.fid)
  if not s then return end
  local gain = s - g.start
  if gain < 0 then return end
  push(stats(g.bg)[g.won and "win" or "loss"], gain)
  if ns.db.repReport ~= false then
    ns.say(string.format("%s: +%d rep. %s", g.won and "Win" or "Loss", gain, R.line(g.bg) or ""))
  end
end

-- ------------------------------------------------------------- marks: learn rep per mark from a turn-in
R.last, R.pend = {}, {}
function R.watch()
  if ns.current then return end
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
ns.on("UPDATE_FACTION", function() R.watch() end)
ns.on("BAG_UPDATE_DELAYED", function() R.watch() end)

-- ------------------------------------------------------------- the counter
local function games(left, per) return per and per > 0 and math.ceil(left / per) or nil end

-- one line: "Warsong Outriders: 14,320 to exalted - 12 wins / 31 losses (~18 at your 55% win rate); 9 marks = +900"
function R.line(bg)
  local s, name, done = R.standing(R.faction(bg))
  if not s then return end
  if done then return (name or bg) .. ": Exalted" end
  local left = R.EXALTED - s
  local st = stats(bg)
  local w, l = avg(st.win), avg(st.loss)
  local parts = {}
  local gw, gl = games(left, w), games(left, l)
  if gw then parts[#parts + 1] = gw .. " wins" end
  if gl then parts[#parts + 1] = gl .. " losses" end
  local txt = string.format("%s: %s to exalted", name or bg, BreakUpLargeNumbers and BreakUpLargeNumbers(left) or tostring(left))
  if #parts > 0 then
    txt = txt .. " - " .. table.concat(parts, " or ")
    local nw, nl = #st.win, #st.loss
    if w and l and nw + nl >= 4 then
      local wr = nw / (nw + nl)
      txt = txt .. string.format(" (~%d games at your %d%% win rate)", games(left, wr * w + (1 - wr) * l), math.floor(wr * 100 + 0.5))
    end
  else
    txt = txt .. " - finish a game to learn rep per game"
  end
  local n = R.marks(bg)
  if n > 0 then
    txt = txt .. (st.perMark and string.format("; %d marks = +%d", n, math.floor(n * st.perMark)) or string.format("; %d marks (turn some in to learn their rep)", n))
  end
  return txt
end

function R.report()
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
