-- Forever BG: rez waves - when and where each side comes back.
-- Every spirit guide resurrects everyone waiting at it on its own 30-second cycle. Once we know a
-- graveyard's cycle it keeps a repeating bar: "Enemy rez: Farm 0:12". A cycle is learned from
--   * your own death (the game tells you the time until your guide's next wave),
--   * a spirit guide's resurrect showing up in the combat log near you (if this client allows it).
-- "Where" comes from the map: the graveyard (or base) closest to you, and who owns it.
local _, ns = ...
ns = ns or ForeverBG
local R = { WAVE = 30, NEAR = 0.08 }
ns.Rez = R
local B, T = ns.Bars, ns.Timers

R.waves = {}   -- name -> { next = time of the next wave, owner = "alliance"/"horde"/nil, mine = true when you died there }

-- spirit guide creature ids -> their side
R.GUIDES = { [13116] = "alliance", [13117] = "horde", [6491] = false }
R.REZ_SPELLS = { [22012] = true }   -- Spirit Heal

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
  local name, owner = R.nearest()
  owner = owner or side
  if not name then
    if not owner then return end
    name = (owner == "alliance" and "Alliance" or "Horde") .. " graveyard"
  end
  B.stop("wave:" .. name)
  R.waves[name] = { next = GetTime() + secs, owner = owner, mine = mine }
  R.update()
  return name
end

function R.label(name, w)
  local est = w.guess and " (est.)" or ""
  if not w.owner then return "Rez: " .. name .. est end
  return (w.owner == myside() and "Our rez: " or "Enemy rez: ") .. name .. est
end

-- keep one looping bar per known graveyard
function R.update()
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

-- combat log: a spirit guide resurrecting near you (skipped if this client hides or blocks it)
local function npcID(guid)
  if type(guid) ~= "string" then return end
  local kind, id = guid:match("^(%a+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)")
  if kind ~= "Creature" and kind ~= "Vehicle" then return end
  return tonumber(id)
end
R.npcID = npcID
R.lastSeen = {}
function R.combatLog()
  if not (ns.current and CombatLogGetCurrentEventInfo) then return end
  local ok, _, sub, _, guid, _, _, _, _, _, _, _, spell = pcall(CombatLogGetCurrentEventInfo)
  if not ok then return end
  sub, guid, spell = ns.safe(sub), ns.safe(guid), ns.safe(spell)
  if sub ~= "SPELL_CAST_SUCCESS" and sub ~= "SPELL_RESURRECT" then return end
  local side = R.GUIDES[npcID(guid)]
  if side == nil then return end
  if sub == "SPELL_CAST_SUCCESS" and not R.REZ_SPELLS[spell] then return end
  local now = GetTime()
  if R.lastSeen[guid] and now - R.lastSeen[guid] < 5 then return end   -- one wave rezzes many people
  R.lastSeen[guid] = now
  R.learn(0, side or nil)
end
ns.on("COMBAT_LOG_EVENT_UNFILTERED", function() R.combatLog() end)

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
