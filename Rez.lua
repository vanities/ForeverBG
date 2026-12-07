-- Forever BG: rez waves - when and where each side comes back.
-- Every spirit guide resurrects everyone waiting at it on its own 30-second cycle. Once we know a
-- graveyard's cycle it keeps a repeating bar: "Enemy rez: Farm 0:12". A cycle is learned from
--   * your own death (the game tells you the time until your guide's next wave),
--   * a base being capped (the new spirit guide's first wave, estimated),
--   * in Warsong Gulch both graveyards rez together, so one bar covers both sides, and the shared cycle runs from
--     the gates opening (waves at 0:30, 1:00, ...): the bar is up from the start, before anyone dies.
--     (How the server does it: one 30 s timer per battleground that starts when the gates open; everyone waiting
--     comes back about half a second after each wave - see AzerothCore Battleground::_ProcessResurrect.)
-- (Not the combat log: this client forbids addons from listening to it.)
-- "Where" comes from the map: the graveyard (or base) closest to you, and who owns it.
local _, ns = ...
ns = ns or ForeverBG
local R = { WAVE = 30, NEAR = 0.08, BOTH = "both sides" }
ns.Rez = R
local B, T = ns.Bars, ns.Timers

R.waves = {}   -- name -> { next = time of the next wave, owner = "alliance"/"horde"/nil, mine = true when you died there }


-- map icon -> owner of the graveyard / base at that spot (contested = nobody rezzes there)
R.OWNER = { [15] = "alliance", [13] = "horde" }
for _, base in ipairs({ 16, 21, 26, 31, 36 }) do      -- mine, lumber mill, blacksmith, farm, stables
  R.OWNER[base + 2], R.OWNER[base + 4] = "alliance", "horde"
end
R.GRAVEYARD = { [4] = true, [13] = true, [14] = true, [15] = true }
for i = 16, 40 do R.GRAVEYARD[i] = true end

local function myside() return ns.myFaction() == "Alliance" and "alliance" or "horde" end

local function xy(v)
  if type(v) ~= "table" then return end
  if v.GetXY then local ok, x, y = pcall(v.GetXY, v); if ok then return ns.safe(x), ns.safe(y) end end
  return ns.safe(v.x), ns.safe(v.y)
end

-- the graveyard nearest to you on the map: name, owner (nil when contested / unknown)
function R.nearest()
  if not (C_Map and C_AreaPoiInfo and C_Map.GetPlayerMapPosition) then return end
  local map = C_Map.GetBestMapForUnit("player")
  if not map then return end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  local px, py = xy(ok and pos)
  if type(px) ~= "number" or type(py) ~= "number" then return end
  local best, bestD, owner
  for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(map) or {}) do
    local info = C_AreaPoiInfo.GetAreaPOIInfo(map, id)
    local name = info and ns.safe(info.name)
    if name and R.GRAVEYARD[info.textureIndex] then
      local x, y = xy(info.position)
      if type(x) == "number" and type(y) == "number" then
        local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
        if d <= R.NEAR and (not bestD or d < bestD) then best, bestD, owner = name, d, R.OWNER[info.textureIndex] end
      end
    end
  end
  return best, owner
end

-- remember a wave: secs until it happens (0 = just happened), side = owner if already known
function R.learn(secs, side, mine)
  local z = ns.current
  if z and z.rezSync then   -- Warsong Gulch: every graveyard rezzes on one shared timer -> one bar for both sides
    B.stop("wave:" .. R.BOTH)
    R.waves[R.BOTH] = { next = GetTime() + secs, mine = mine, both = true }
    R.update()
    return R.BOTH
  end
  local name, owner = R.nearest()
  owner = owner or side
  if not name then
    if not owner then return end
    name = (owner == "alliance" and "Alliance" or "Horde") .. " graveyard"
  end
  B.stop("wave:" .. name)
  if mine then R.lastMine = name end
  R.waves[name] = { next = GetTime() + secs, owner = owner, mine = mine }
  R.update()
  return name
end

function R.label(name, w)
  if w.both then return "Rez: both sides" end
  local est = w.guess and " (est.)" or ""
  if not w.owner then return "Rez: " .. name .. est end
  return (w.owner == myside() and "Our rez: " or "Enemy rez: ") .. name .. est
end

-- Warsong Gulch before anyone has died: the shared cycle from the gates opening (the countdown's end when we saw it,
-- else the game's match clock)
function R.fromStart()
  local z = ns.current
  if not (z and z.rezSync) or R.waves[R.BOTH] then return end
  local d
  if ns.startsAt and GetTime() >= ns.startsAt then d = GetTime() - ns.startsAt
  elseif ns.matchClock then d = ns.matchClock() end
  if type(d) ~= "number" or d <= 0 then return end
  R.waves[R.BOTH] = { next = GetTime() + (R.WAVE - d % R.WAVE), both = true, fromStart = true }
end

-- keep one looping bar per known graveyard
function R.update()
  R.fromStart()
  local on = ns.current and ns.db and ns.db.rezWaves
  local now = GetTime()
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
  for name, w in pairs(R.waves) do
    local key = "wave:" .. name
    while w.next <= now do w.next = w.next + R.WAVE end
    -- while you wait at it yourself the "Resurrection" bar already says it
    if not on or (dead and w.mine and B.get("rez")) then
      B.stop(key)
    else
      local left = w.next - now
      local label = R.label(name, w)
      local bar = B.get(key)
      if not bar or bar.label ~= label or math.abs(B.remaining(key) - left) > 0.5 then
        B.start(key, label, left, 237542, w.owner or "other", { max = R.WAVE, zone = true })
      end
    end
  end
end

function R.reset()
  for name in pairs(R.waves) do B.stop("wave:" .. name) end
  R.waves = {}
  R.lastMine = nil
end

-- a base changing hands gets a new spirit guide with a new cycle: forget the old one.
-- When it's capped we assume the new guide's first wave comes 30 s after it appears ("est."),
-- until a death there or a combat-log rez gives the real cycle.
function R.onPOI(name, icon, before)
  local w = R.waves[name]
  local owner = R.OWNER[icon]
  if w and owner ~= w.owner then
    R.waves[name] = nil
    B.stop("wave:" .. name)
  end
  if owner and before and T.CONTESTED[before] and R.GRAVEYARD[icon] then
    R.waves[name] = { next = GetTime() + R.WAVE, owner = owner, guess = true }
    R.update()
  end
end

-- ---------------------------------------------------------------- sources
-- your own death: the game tells you when your guide's next wave is
function R.selfCheck()
  if not ns.current then return end
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
  local t = dead and GetAreaSpiritHealerTime and ns.safe(GetAreaSpiritHealerTime()) or 0
  if type(t) == "number" and t > 0 then R.learn(t, myside(), true) end
end
for _, e in ipairs({ "AREA_SPIRIT_HEALER_IN_RANGE", "PLAYER_DEAD" }) do
  ns.on(e, function() R.selfCheck() end)
end

-- rez log (ForeverBGDB.rezLog, last 40): each time a spirit guide brings you back, how far into the match that was
-- (from the countdown and from the game's clock) and what the bar had left, so the timing can be checked against
-- real games
R.LOG_MAX = 40
function R.logRez()
  if not (ns.current and ns.db) then return end
  local now = GetTime()
  local w = R.waves[R.BOTH] or R.waves[R.lastMine or ""]
  local fromCount = ns.startsAt and now - ns.startsAt
  local clock
  if C_PvP and C_PvP.GetActiveMatchDuration then
    local ok, d = pcall(C_PvP.GetActiveMatchDuration); clock = ok and ns.safe(d) or nil
  end
  local function f(x) return type(x) == "number" and string.format("%.1f", x) or "-" end
  local log = ns.db.rezLog or {}
  ns.db.rezLog = log
  log[#log + 1] = string.format("%s %s countdown=%s clock=%s barLeft=%s",
    date and date("%m-%d %H:%M:%S") or "", ns.current.name or "?", f(fromCount), f(clock), f(w and (w.next - now)))
  while #log > R.LOG_MAX do table.remove(log, 1) end
end
ns.on("PLAYER_UNGHOST", function() R.logRez() end)

-- ---------------------------------------------------------------- body rez
-- after a death the game makes you wait before you can rez at your corpse (longer after PvP deaths);
-- a res offer from a healer runs out after 60 s
R.OFFER = 60
function R.bodyCheck()
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
  if not (ns.current and ns.db and ns.db.bodyRez and dead) then B.stop("body"); B.stop("offer"); return end
  local d = GetCorpseRecoveryDelay and ns.safe(GetCorpseRecoveryDelay()) or 0
  if type(d) == "number" and d > 0 then
    local cur = B.remaining("body")
    if not cur or math.abs(cur - d) > 1 then
      local bar = B.get("body")
      B.start("body", "Body rez", d, 136187, "other", { max = bar and bar.duration or d, zone = true })
    end
  else
    B.stop("body")
  end
end
ns.on("RESURRECT_REQUEST", function()
  if ns.current and ns.db.bodyRez then B.start("offer", "Res offer expires", R.OFFER, 135955, "other", { zone = true }) end
end)
for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CORPSE_IN_RANGE", "CORPSE_OUT_OF_RANGE" }) do
  ns.on(e, function() R.bodyCheck() end)
end

-- tick the bars and pick up death timers while dead
local f = CreateFrame("Frame")
local acc = 0
f:SetScript("OnUpdate", function(_, e)
  acc = acc + e
  if acc < 0.5 then return end
  acc = 0
  if not ns.current then return end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then R.selfCheck() end
  R.bodyCheck()
  R.update()
end)
