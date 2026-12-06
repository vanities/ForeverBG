-- Forever BG: timers that work everywhere - queue wait, time to enter, battle start, resurrection, base captures
local _, ns = ...
ns = ns or ForeverBG
local T = {}
ns.Timers = T
local B = ns.Bars

-- ---------------------------------------------------------------- queues
T.QUEUE_ICON = { ["Warsong Gulch"] = 134420, ["Arathi Basin"] = 133282, ["Alterac Valley"] = 133308, ["Darkspear Islands"] = 237427 }

function T.queueUpdate()
  if not GetMaxBattlefieldID then return end
  for i = 1, GetMaxBattlefieldID() do
    local status, mapName = GetBattlefieldStatus(i)
    mapName = ns.safe(mapName) or "Battleground"
    local key = "queue:" .. i
    if status == "confirm" and ns.db.queue then
      local secs = GetBattlefieldPortExpiration and GetBattlefieldPortExpiration(i) or 0
      if secs and secs > 0 then
        local bar = B.get(key)
        if not bar or bar.label ~= mapName .. ": enter!" then
          B.start(key, mapName .. ": enter!", secs, 132327, "other", { max = 90 })
          if ns.db.queueSoundMaster and PlaySound and SOUNDKIT and SOUNDKIT.PVP_THROUGH_QUEUE then
            PlaySound(SOUNDKIT.PVP_THROUGH_QUEUE, "Master")
          end
        end
      end
    elseif status == "queued" and ns.db.queue then
      local est = math.floor((GetBattlefieldEstimatedWaitTime(i) or 0) / 1000)
      local waited = math.floor((GetBattlefieldTimeWaited(i) or 0) / 1000)
      local left = est - waited
      local bar = B.get(key)
      local icon = T.QUEUE_ICON[mapName] or 134400
      if left > 1 then
        local cur = bar and not bar.paused and B.remaining(key)
        if not cur or math.abs(cur - left) > 10 or bar.label ~= mapName then
          B.start(key, mapName, left, icon, "queue", { max = est, keep = true })
        end
      elseif not bar or not bar.paused then
        B.start(key, mapName .. " (over estimate)", 1, icon, "queue", { paused = true })
      end
    else
      B.stop(key)
    end
  end
end
ns.on("UPDATE_BATTLEFIELD_STATUS", function() T.queueUpdate() end)

-- ---------------------------------------------------------------- battle begins
ns.on("START_TIMER", function(_, kind, secs, total)
  if kind ~= 0 then return end   -- 0 = PvP start
  if type(secs) == "number" and secs > 0 and ns.current then ns.startsAt = GetTime() + secs end   -- the match clock's fallback
  if not ns.db.start then return end
  if not secs or secs <= 0 then B.stop("start"); return end
  local cur = B.remaining("start")
  if not cur or math.abs(cur - secs) > 1 then B.start("start", "Battle begins", secs, 618859, "other", { max = total, zone = true }) end
end)

-- ---------------------------------------------------------------- resurrection wave (spirit healer)
function T.rezCheck()
  if not ns.db.rez or not ns.current then B.stop("rez"); return end
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
  local t = dead and GetAreaSpiritHealerTime and GetAreaSpiritHealerTime() or 0
  if t and t > 0 then
    local cur = B.remaining("rez")
    if not cur or math.abs(cur - t) > 1 then B.start("rez", "Resurrection", t, 237542, "other", { max = 30, zone = true }) end
  else
    B.stop("rez")
  end
end
for _, e in ipairs({ "AREA_SPIRIT_HEALER_IN_RANGE", "AREA_SPIRIT_HEALER_OUT_OF_RANGE", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
  ns.on(e, function() T.rezCheck() end)
end
-- the spirit healer restarts its 30 s wave: catch the next one while still dead
local rezFrame = CreateFrame("Frame")
local acc = 0
rezFrame:SetScript("OnUpdate", function(_, e)
  acc = acc + e
  if acc < 1 then return end
  acc = 0
  if ns.current and ns.db and ns.db.rez and UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and not B.get("rez") then T.rezCheck() end
end)

-- ---------------------------------------------------------------- base / tower / graveyard captures
-- map icon index of a contested node -> which side is taking it
T.CONTESTED = {
  [4] = "alliance", [14] = "horde",     -- graveyard
  [9] = "alliance", [12] = "horde",     -- tower
  [17] = "alliance", [19] = "horde",    -- mine
  [22] = "alliance", [24] = "horde",    -- lumber mill
  [27] = "alliance", [29] = "horde",    -- blacksmith
  [32] = "alliance", [34] = "horde",    -- farm
  [37] = "alliance", [39] = "horde",    -- stables
  [137] = "alliance", [139] = "horde",  -- workshop
  [147] = "alliance", [149] = "horde",  -- docks
  [152] = "alliance", [154] = "horde",  -- refinery
  [208] = "alliance", [209] = "horde",  -- market
  [213] = "alliance", [214] = "horde",  -- ruins
  [218] = "alliance", [219] = "horde",  -- shrine
}
T.capTime = 60
local seen = {}

-- read the map's points; start a bar when one turns contested, stop it when it settles.
-- prime = true just remembers the current state (joining mid-game: the time left is unknown)
function T.scanPOIs(prime)
  if not (C_Map and C_AreaPoiInfo) then return end
  local map = C_Map.GetBestMapForUnit("player")
  if not map then return end
  local pois = C_AreaPoiInfo.GetAreaPOIForMap(map) or {}
  for _, id in ipairs(pois) do
    local info = C_AreaPoiInfo.GetAreaPOIInfo(map, id)
    local name = info and ns.safe(info.name)
    local icon = info and info.textureIndex
    if name and icon and seen[name] ~= icon then
      local before = seen[name]
      seen[name] = icon
      local side = T.CONTESTED[icon]
      local key = "cap:" .. name
      if side and not prime and before and ns.db.caps then
        B.start(key, name, T.capTime, "poi:" .. icon, side, { zone = true, warn = 10 })
      elseif not side then
        B.stop(key)
      end
      if T.onPOI then pcall(T.onPOI, name, icon, before, id) end
      if ns.Rez then pcall(ns.Rez.onPOI, name, icon, before) end
    end
  end
end
ns.on("AREA_POIS_UPDATED", function() if ns.current and ns.current.caps then T.scanPOIs(false) end end)

function T.startCaps(capTime)
  T.capTime = capTime or 60
  seen = {}
  T.scanPOIs(true)
end
function T.stopCaps() seen = {}; T.onPOI = nil end
