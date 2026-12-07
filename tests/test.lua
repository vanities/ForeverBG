local HERE = debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./"
dofile(HERE .. "mock.lua")
local test, eq, ok = M.test, M.eq, M.ok

print = print -- (mock replaces print; tests read M.printed)

io.write("Win math\n")
test("AB: bases needed to win", function()
  local ns = M.boot(); local AB = ns.WinMath.AB
  eq(AB.need(0, 0, 2000), 3, "even start")
  eq(AB.need(1500, 0, 2000), 2, "1 base ties 4 bases at 600 s; a tie is not a win")
  eq(AB.need(1510, 0, 2000), 1)
  eq(AB.need(0, 1900, 2000), 5, "holding all 5 stops their score")
  eq(AB.need(0, 2000, 2000), nil, "already lost")
  eq(AB.need(2000, 0, 2000), 0, "already won")
end)
test("AB: projection and final score", function()
  local ns = M.boot(); local AB = ns.WinMath.AB
  local who, t, fu, ft = AB.project(1000, 1000, 3, 2, 2000)
  eq(who, "us"); ok(math.abs(t - 600) < 0.01); eq(fu, 2000); eq(ft, 1660)
  eq((AB.project(1000, 1000, 2, 3, 2000)), "them")
  eq(AB.project(0, 0, 0, 0, 2000), nil)
  eq((AB.project(100, 100, 2, 2, 2000)), "tie")
end)
test("AB: take more / can lose", function()
  local ns = M.boot(); local AB = ns.WinMath.AB
  local s = AB.summary(1000, 1000, 2, 3, 2000)
  eq(s.need, 3); eq(s.take, 1); eq(s.spare, 0)
  s = AB.summary(1000, 1000, 4, 1, 2000)
  eq(s.take, 0); eq(s.spare, 1)
end)
test("WSG status lines", function()
  local ns = M.boot(); local wsg = ns.WinMath.wsg
  eq(wsg(2, 1), "your next cap wins")
  eq(wsg(1, 2), "their next cap wins - stop it")
  eq(wsg(2, 2), "next cap wins - either side")
  eq(wsg(3, 1), "won"); eq(wsg(0, 3), "lost")
  eq(wsg(0, 0), "even - 3 caps to win")
  eq(wsg(1, 0), "up 1 - 2 caps to go")
  eq(select(1, ns.WinMath.parseScore("Flags: 2/3")), 2)
  eq(ns.WinMath.parseScore(nil), nil)
end)
test("tick learner: rate, flag jumps, projection", function()
  local ns = M.boot(); local WM = ns.WinMath
  local st = WM.newTicker()
  eq(WM.tick(st, "us", 0, 0), false)
  WM.tick(st, "us", 10, 0)            -- first step: time not known yet
  WM.tick(st, "us", 20, 5)
  ok(math.abs(WM.rate(st, "us") - 2) < 1e-9, "10 per 5 s = 2/s")
  eq(WM.tick(st, "us", 120, 6), true, "+100 is a flag capture")
  local who, t = WM.raceProject(1000, 1000, 2, 1, 1500)
  eq(who, "us"); eq(t, 250)
end)
test("AV buff stacks", function()
  local ns = M.boot()
  eq(ns.WinMath.avStacks(0), 4); eq(ns.WinMath.avStacks(3), 1); eq(ns.WinMath.avStacks(9), 0)
end)

io.write("\nIn a battleground\n")
test("nothing shows outside a battleground", function()
  local ns = M.boot()
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }
  M.fire("PLAYER_ENTERING_WORLD")
  eq(ns.current, nil)
  M.advance(2)
  ok(not ForeverBGPanel.shown, "panel visible outside a battleground")
  ok(not ForeverBGAnchor.bg.shown, "drag handle visible outside a battleground")
  ns.Panel.set("x", "y")   -- even if something asks
  ok(not ForeverBGPanel.shown, "panel.set showed outside a battleground")
end)
test("Arathi Basin: panel, estimate bar, flip alert, leaving clears it", function()
  local ns = M.boot()
  M.ab(1000, 1000, 2, 3)   -- we're Horde: 1000 vs 1000, we hold 3
  M.fire("PLAYER_ENTERING_WORLD")
  eq(ns.current, ns.BG.AB)
  M.advance(1.1)
  ok(ForeverBGPanel.shown, "panel hidden in AB")
  ok(ns.Panel.text(1):find("Hold 3 bases"), ns.Panel.text(1))
  ok(ns.Panel.text(2):find("Winning"), ns.Panel.text(2))
  ok(ns.Bars.get("estimate"), "no final score bar")
  ok(ns.Bars.get("estimate").label:find("Final: 2000"), ns.Bars.get("estimate").label)
  M.ab(1000, 1000, 4, 1)   -- they took two
  M.advance(1.1)
  ok(ns.Panel.text(2):find("Losing"), ns.Panel.text(2))
  ok(ns.Panel.text(3):find("Take 2 more"), tostring(ns.Panel.text(3)))
  eq(#M.world.warnings, 1, "one flip alert")
  ok(M.world.warnings[1]:find("LOSING"))
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }
  M.fire("PLAYER_ENTERING_WORLD")
  ok(not ForeverBGPanel.shown, "panel stayed after leaving")
  eq(ns.Bars.get("estimate"), nil, "estimate bar stayed after leaving")
end)
test("Arathi Basin as Alliance reads the left side", function()
  local ns = M.boot()
  M.world.faction = "Alliance"
  M.ab(1500, 200, 3, 2)
  M.fire("PLAYER_ENTERING_WORLD"); M.advance(1.1)
  ok(ns.Panel.text(2):find("Winning"), ns.Panel.text(2))
end)
test("base capture timer: starts when contested, not for bases already contested on arrival", function()
  local ns = M.boot()
  M.ab(0, 0, 0, 0)
  M.world.pois[1] = { name = "Stables", textureIndex = 37 }   -- already contested when we arrive
  M.world.pois[2] = { name = "Farm", textureIndex = 30 }
  M.fire("PLAYER_ENTERING_WORLD")
  eq(ns.Bars.get("cap:Stables"), nil, "unknown time left -> no bar")
  M.world.pois[2] = { name = "Farm", textureIndex = 34 }      -- Horde assaults the farm
  M.fire("AREA_POIS_UPDATED")
  local b = ns.Bars.get("cap:Farm")
  ok(b, "no capture bar"); eq(b.colorID, "horde"); ok(math.abs(ns.Bars.remaining("cap:Farm") - 60) < 0.01)
  local H, W = ns.db.colors.horde, ns.db.colors.warn
  eq(b.sb.color[1], H[1], "horde color while there's time")
  M.advance(49); eq(b.sb.color[1], H[1], "11 s left: still horde")
  M.advance(1.5); eq(b.sb.color[2], W[2], "last 10 s: warning color"); eq(b.sb.color[3], W[3])
  ns.db.capWarn = false; M.advance(0.2); eq(b.sb.color[3], H[3], "warning off -> faction color")
  ns.db.capWarn = true
  M.world.pois[2] = { name = "Farm", textureIndex = 35 }      -- captured
  M.fire("AREA_POIS_UPDATED")
  eq(ns.Bars.get("cap:Farm"), nil, "bar stayed after the capture")
end)
test("WSG: score from widgets, next-cap alert, flag respawn bar", function()
  local ns = M.boot()
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }
  M.world.widgets[10] = { text = "Flags: 1/3" }   -- Alliance
  M.world.widgets[11] = { text = "Flags: 1/3" }   -- Horde
  M.fire("PLAYER_ENTERING_WORLD"); M.advance(1.1)
  ok(ns.Panel.text(1):find("Horde 1 %- 1"), ns.Panel.text(1))
  M.world.widgets[11] = { text = "Flags: 2/3" }
  M.fire("UPDATE_UI_WIDGET")
  eq(ns.Panel.text(2), "your next cap wins")
  ok(M.world.warnings[1] and M.world.warnings[1]:find("WINS"), "no alert")
  ok(ns.Bars.get("flag"), "no flag respawn bar"); eq(ns.Bars.get("flag").colorID, "horde")
  M.advance(12.5)
  eq(ns.Bars.get("flag"), nil, "flag bar should end after 12 s")
end)
test("WSG: a dropped flag shows its 10 s return; pick-up or capture cancels it (replays a real game's widgets)", function()
  local ns = M.boot()
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.world.map = 1460
  local function w(a, as, h, hs) M.world.widgets = { [1891] = { text = a .. "/3", state = as }, [1892] = { text = h .. "/3", state = hs } } end
  w(0, 1, 1, 1); M.fire("PLAYER_ENTERING_WORLD"); M.advance(1.1)
  w(0, 1, 1, 2); M.advance(1.1)                    -- Horde (us) picks up their flag
  eq(ns.Bars.get("drop:horde"), nil)
  w(0, 1, 1, 1); M.advance(1.1)                    -- our carrier drops it: same score
  local b = ns.Bars.get("drop:horde"); ok(b, "drop bar"); eq(b.label, "Their flag returns"); eq(b.colorID, "alliance")
  ok(math.abs(ns.Bars.remaining("drop:horde") - 10) < 1.2, tostring(ns.Bars.remaining("drop:horde")))
  w(0, 1, 1, 2); M.advance(1.1); eq(ns.Bars.get("drop:horde"), nil, "picked up again")
  w(0, 2, 1, 2); M.advance(1.1)                    -- they take ours
  w(0, 1, 1, 2); M.advance(1.1)
  b = ns.Bars.get("drop:alliance"); ok(b and b.label == "Our flag returns" and b.colorID == "horde", "our flag on the ground")
  M.advance(10); eq(ns.Bars.get("drop:alliance"), nil, "returned after 10 s")
  w(0, 1, 2, 2); M.advance(1.1); w(0, 1, 2, 1); M.advance(1.1)   -- a capture as the game shows it: score first, then state
  eq(ns.Bars.get("drop:horde"), nil, "a capture is not a drop")
  w(0, 1, 2, 2); M.advance(5); w(0, 1, 2, 1); M.advance(1.1)
  ok(ns.Bars.get("drop:horde"), "a drop well after the last capture is a drop"); M.advance(11)
  w(0, 1, 2, 2); M.advance(1.1); w(0, 1, 2, 1); M.advance(0.5); w(0, 1, 3, 1); M.advance(1.1)  -- state first, score after
  eq(ns.Bars.get("drop:horde"), nil, "score arriving late cancels it")
  ns.db.flagDrop = false; w(0, 1, 2, 2); M.advance(1.1); w(0, 1, 2, 1); M.advance(1.1)
  eq(ns.Bars.get("drop:horde"), nil, "off in settings")
  M.world.widgets = {}
end)
test("AV: general buff counts from destroyed towers", function()
  local ns = M.boot()
  M.world.instance = { "Alterac Valley", "pvp", 0, "", 40, 0, false, 30 }
  M.world.pois[1352] = { name = "Dun Baldar North Bunker", textureIndex = 6 }
  M.world.pois[1380] = { name = "Icewing Bunker", textureIndex = 6 }
  M.world.matchTime = 600
  M.fire("PLAYER_ENTERING_WORLD"); M.advance(1.1)
  ok(ns.Panel.text(1):find("x2 buffs"), ns.Panel.text(1))
  ok(ns.Panel.text(1):find("burn 2 more"), ns.Panel.text(1))
  ok(ns.Panel.text(2):find("x4"), ns.Panel.text(2))
  local b = ns.Bars.get("avbuff"); ok(b, "no buff bar")
  ok(math.abs(ns.Bars.remaining("avbuff") - 600) < 2, tostring(ns.Bars.remaining("avbuff")))
  eq(ns.Timers.capTime, 300, "Forever AV captures take 5 min")
end)
test("match clock: the game's own timer, else since the battle began; off in settings", function()
  local ns = M.boot()
  M.ab(100, 100, 1, 1); M.fire("PLAYER_ENTERING_WORLD")
  M.fire("START_TIMER", 0, 30, 120); M.advance(1.1)
  eq(ForeverBGPanel.clock:GetText(), "", "no clock before the battle begins")
  M.advance(30 + 125); ok(ForeverBGPanel.clock:GetText() == "2:05" or ForeverBGPanel.clock:GetText() == "2:06", ForeverBGPanel.clock:GetText())
  M.world.matchTime = 754; M.advance(1.1); eq(ForeverBGPanel.clock:GetText(), "12:34", "the game's clock wins")
  ns.db.clock = false; M.advance(1.1); eq(ForeverBGPanel.clock:GetText(), "")
  ns.db.clock = true; M.world.matchTime = nil
  M.world.instance = { "", "none", 0, "", 0, 0, false, 0 }; M.fire("PLAYER_ENTERING_WORLD")
  eq(ns.startsAt, nil, "leaving forgets the start")
end)
test("games to exalted: rep per win / loss measured per game, marks learned from a turn-in", function()
  local ns = M.boot()
  ns.RepTrack.MARKS = { win = 0, loss = 0 }   -- numbers below are without mark turn-ins
  local WSG = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }
  local OUT = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }
  M.world.rep = { [889] = 30000 }; M.world.map = 1460
  local function game(gain, winner)
    M.world.instance = WSG; M.fire("PLAYER_ENTERING_WORLD")
    M.world.rep[889] = M.world.rep[889] + gain; M.world.winner = winner; M.advance(2.1)
    M.world.winner = nil; M.world.instance = OUT; M.fire("PLAYER_ENTERING_WORLD")
  end
  game(1000, 0)    -- Horde won: a win for us
  ok(M.printed[#M.printed]:find("Win: %+1000 rep"), M.printed[#M.printed])
  ok(M.printed[#M.printed]:find("11000 to exalted %- 11 wins"), M.printed[#M.printed])
  game(400, 1)     -- loss
  game(1000, 0); game(400, 1)
  local line = ns.RepTrack.line("Warsong Gulch")
  ok(line:find("9200 to exalted %- 10 wins or 23 losses"), line)
  ok(line:find("~14 games at your 50%% win rate"), line)
  -- leaving early isn't a game
  M.world.instance = WSG; M.fire("PLAYER_ENTERING_WORLD"); M.world.rep[889] = M.world.rep[889] + 50
  M.world.instance = OUT; M.fire("PLAYER_ENTERING_WORLD")
  local st = ns.db.rep["Warsong Gulch"]
  eq(#st.bwin + #st.bloss, 4, "a game you left early is not counted"); eq(#st.win + #st.loss, 0, "all bonus-week games")
  -- marks: 6 in bags, turn in 3 -> +150 rep -> 50 a mark
  M.world.items = { [20558] = 6 }; M.fire("BAG_UPDATE_DELAYED")
  ok(ns.RepTrack.line("Warsong Gulch"):find("6 marks %(turn some in"), ns.RepTrack.line("Warsong Gulch"))
  M.world.items[20558] = 3; M.world.rep[889] = M.world.rep[889] + 150; M.fire("UPDATE_FACTION")
  ok(ns.RepTrack.line("Warsong Gulch"):find("3 marks = %+150"), ns.RepTrack.line("Warsong Gulch"))
  -- the other order: rep first, bags a moment later
  ns.db.rep["Warsong Gulch"].perMark = nil
  M.world.rep[889] = M.world.rep[889] + 210; M.fire("UPDATE_FACTION")
  M.advance(1); M.world.items[20558] = 0; M.fire("BAG_UPDATE_DELAYED")
  eq(ns.db.rep["Warsong Gulch"].perMark, 70, "rep then bags still pairs up")
  M.world.rep[889] = 42000; ok(ns.RepTrack.line("Warsong Gulch"):find("Exalted"))
  SlashCmdList.FOREVERBG("rep"); ok(M.printed[#M.printed], "rep report prints")
  M.world.rep, M.world.items = nil, nil
end)
test("Darkspear Islands: learns the rate, flag jump starts respawn bar", function()
  local ns = M.boot()
  M.world.instance = { "Darkspear Islands", "pvp", 0, "", 20, 0, false, 2997 }
  local function sc(a, h) M.world.widgets[7467] = { double = { leftBarValue = a, rightBarValue = h, leftBarMax = 1500 } } end
  sc(0, 0); M.fire("PLAYER_ENTERING_WORLD")
  sc(0, 10); M.advance(5); M.fire("UPDATE_UI_WIDGET")
  sc(0, 20); M.advance(5); M.fire("UPDATE_UI_WIDGET")
  ok(ns.Panel.text(2):find("Winning"), tostring(ns.Panel.text(2)))
  sc(0, 120); M.advance(1); M.fire("UPDATE_UI_WIDGET")
  ok(ns.Bars.get("flag"), "no flag respawn bar after a +100 jump")
end)

io.write("\nTimers\n")
test("queue: wait bar, then enter countdown with sound, then gone", function()
  local ns = M.boot()
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }
  M.world.queues = { { status = "queued", map = "Arathi Basin", est = 300, waited = 60 } }
  M.fire("UPDATE_BATTLEFIELD_STATUS")
  local b = ns.Bars.get("queue:1"); ok(b, "no queue bar"); eq(b.label, "Arathi Basin")
  ok(math.abs(ns.Bars.remaining("queue:1") - 240) < 0.01)
  M.world.queues[1] = { status = "confirm", map = "Arathi Basin", port = 85 }
  M.fire("UPDATE_BATTLEFIELD_STATUS")
  eq(ns.Bars.get("queue:1").label, "Arathi Basin: enter!"); eq(M.world.sounds, 1)
  M.world.queues[1] = { status = "none" }
  M.fire("UPDATE_BATTLEFIELD_STATUS")
  eq(ns.Bars.get("queue:1"), nil)
end)
test("queue bars can be turned off", function()
  local ns = M.boot({ queue = false })
  M.world.queues = { { status = "queued", map = "Warsong Gulch", est = 300, waited = 0 } }
  M.fire("UPDATE_BATTLEFIELD_STATUS")
  eq(ns.Bars.get("queue:1"), nil)
end)
test("battle begins + resurrection", function()
  local ns = M.boot()
  M.ab(0, 0, 0, 0); M.fire("PLAYER_ENTERING_WORLD")
  M.fire("START_TIMER", 0, 60, 120)
  ok(ns.Bars.get("start")); M.fire("START_TIMER", 1, 10, 10)
  M.world.dead, M.world.healer = true, 17
  M.fire("PLAYER_DEAD")
  ok(math.abs(ns.Bars.remaining("rez") - 17) < 0.01, "rez bar")
  M.world.dead = false; M.fire("PLAYER_ALIVE")
  eq(ns.Bars.get("rez"), nil)
end)
-- AB with the farm held by the Alliance and the stables by the Horde; you stand at the farm
local function abMap()
  M.world.pois = {
    [1] = { name = "Farm", textureIndex = 33, position = M.vec({ 0.5, 0.6 }) },
    [2] = { name = "Stables", textureIndex = 40, position = M.vec({ 0.3, 0.3 }) },
  }
  M.world.pos = { 0.51, 0.6 }
end
test("rez waves: your own death learns your graveyard's cycle", function()
  local ns = M.boot()
  M.ab(0, 0, 1, 1); abMap(); M.fire("PLAYER_ENTERING_WORLD")
  M.world.pos = { 0.3, 0.31 }
  M.world.dead, M.world.healer = true, 12
  M.fire("AREA_SPIRIT_HEALER_IN_RANGE")
  local w = ns.Rez.waves.Stables
  ok(w and w.owner == "horde", "learned the stables as a horde graveyard")
  eq(ns.Bars.get("wave:Stables"), nil, "your own Resurrection bar covers it while you wait")
  M.world.healer = 0; M.advance(12)                       -- the wave rezzes you
  M.world.dead = false; M.fire("PLAYER_ALIVE"); M.advance(1)
  local bar = ns.Bars.get("wave:Stables")
  ok(bar, "wave bar after you rez"); eq(bar.label, "Our rez: Stables")
  ok(math.abs(ns.Bars.remaining("wave:Stables") - 29) < 0.6, "next wave 30 s after the one that rezzed you: " .. ns.Bars.remaining("wave:Stables"))
  M.advance(45)
  local left = ns.Bars.remaining("wave:Stables")
  ok(left and left > 0 and left <= 30, "the bar loops every 30 s")
end)
test("rez waves: a base changing hands forgets its cycle; leaving clears all", function()
  local ns = M.boot()
  M.ab(0, 0, 1, 1); abMap(); M.fire("PLAYER_ENTERING_WORLD")
  M.world.dead, M.world.healer, M.world.pos = true, 10, { 0.5, 0.6 }; M.world.faction = "Alliance"
  M.fire("AREA_SPIRIT_HEALER_IN_RANGE"); ok(ns.Rez.waves.Farm, "learned the farm from your own death")
  M.world.dead, M.world.healer = false, 0; M.world.faction = "Horde"
  M.world.pois[1].textureIndex = 34; M.fire("AREA_POIS_UPDATED")   -- horde assaults the farm
  eq(ns.Rez.waves.Farm, nil); eq(ns.Bars.get("wave:Farm"), nil)
  M.advance(10)
  M.world.pois[1].textureIndex = 35; M.fire("AREA_POIS_UPDATED")   -- horde caps it
  M.advance(0.5)
  local bar = ns.Bars.get("wave:Farm")
  ok(bar, "capped base gets an estimated wave"); eq(bar.label, "Our rez: Farm (est.)"); eq(bar.colorID, "horde")
  ok(math.abs(ns.Bars.remaining("wave:Farm") - 29.5) < 0.6)
  M.world.faction = "Horde"; M.world.dead, M.world.healer = true, 7
  M.fire("AREA_SPIRIT_HEALER_IN_RANGE"); M.world.dead, M.world.healer = false, 0; M.advance(0.5)
  eq(ns.Bars.get("wave:Farm").label, "Our rez: Farm", "a real death there replaces the estimate")
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }; M.fire("PLAYER_ENTERING_WORLD")
  eq(next(ns.Rez.waves), nil); eq(ns.Bars.get("wave:Farm"), nil)
end)
test("rez waves in Warsong Gulch: one shared bar for both sides, not in Arathi Basin", function()
  local ns = M.boot()
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.world.map = 1460
  M.fire("PLAYER_ENTERING_WORLD"); ok(ns.current, "in Warsong Gulch")
  M.world.dead, M.world.healer = true, 12
  M.fire("AREA_SPIRIT_HEALER_IN_RANGE")
  eq(ns.Bars.get("wave:both sides"), nil, "while you wait, the Resurrection bar already says it")
  M.world.dead, M.world.healer = false, 0; M.advance(0.5)
  local bar = ns.Bars.get("wave:both sides")
  ok(bar, "one bar after you rez"); eq(bar.label, "Rez: both sides")
  eq(ns.Bars.get("wave:Alliance graveyard"), nil, "no second bar for the enemy graveyard")
  eq(ns.Bars.get("wave:Horde graveyard"), nil, "no per-graveyard bar")
  local w = 0; for _ in pairs(ns.Rez.waves) do w = w + 1 end
  eq(w, 1, "one wave tracked")
  M.advance(40); ok(ns.Bars.get("wave:both sides"), "keeps looping")
  -- Arathi Basin keeps separate cycles per graveyard: no mirroring there
  ns = M.boot(); M.ab(0, 0, 1, 1); M.fire("PLAYER_ENTERING_WORLD")
  M.world.dead, M.world.healer = true, 12; M.fire("AREA_SPIRIT_HEALER_IN_RANGE")
  local n = 0; for _ in pairs(ns.Rez.waves) do n = n + 1 end
  eq(n, 1, "only our own graveyard in Arathi Basin")
end)
test("rez waves in Warsong Gulch: the shared cycle runs from the gates opening, before anyone dies", function()
  local ns = M.boot()
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.world.map = 1460
  M.fire("PLAYER_ENTERING_WORLD")
  M.fire("START_TIMER", 0, 60, 120); M.advance(30)
  eq(ns.Bars.get("wave:both sides"), nil, "no rez bar before the gates open")
  M.advance(30 + 15)                                       -- 15 s after the gates open
  local left = ns.Bars.remaining("wave:both sides")
  ok(left and math.abs(left - 15) < 0.6, "first wave 30 s after the gates: " .. tostring(left))
  M.advance(20)                                            -- 35 s in: next wave at 60
  ok(math.abs(ns.Bars.remaining("wave:both sides") - 25) < 0.6, "loops every 30 s")
  -- a death reading replaces it
  M.world.dead, M.world.healer = true, 7; M.fire("AREA_SPIRIT_HEALER_IN_RANGE")
  M.world.dead, M.world.healer = false, 0; M.advance(7.5); M.fire("PLAYER_UNGHOST")
  local log = ns.db.rezLog
  ok(log and log[#log]:find("Warsong Gulch countdown=42.5"), "rez logged: " .. tostring(log and log[#log]))
  -- after a /reload mid-game: no countdown seen, the game's match clock still places it
  ns = M.boot(); M.world.matchTime = 50
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.world.map = 1460
  M.fire("PLAYER_ENTERING_WORLD"); M.advance(0.5)
  left = ns.Bars.remaining("wave:both sides")
  ok(left and math.abs(left - 10) < 0.6, "from the match clock: " .. tostring(left))
  M.world.matchTime = nil
end)
test("Warsong Gulch flag probe: logs each change of the flags on the map, once", function()
  local ns = M.boot()
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.world.map = 1460
  M.world.flags = { { 0.5, 0.2, 111 } }
  M.fire("PLAYER_ENTERING_WORLD"); M.advance(3)
  local log = ns.db.flagLog
  ok(log and log[1]:find("new game"), "game marker")
  local n = #log
  ok(log[n]:find("1:0.500,0.200:111"), "flag logged: " .. tostring(log[n]))
  M.advance(3); eq(#log, n, "unchanged flags are not logged again")
  M.world.flags = { { 0.4, 0.6, 222 } }; M.advance(1.1)
  eq(#log, n + 1); ok(log[n + 1]:find("1:0.400,0.600:222"))
  M.world.flags = nil
end)
test("body rez: corpse delay bar, res offer, gone when alive / off / outside a battleground", function()
  local ns = M.boot()
  M.ab(0, 0, 0, 0); M.fire("PLAYER_ENTERING_WORLD")
  M.world.dead, M.world.corpse = true, 25
  M.fire("PLAYER_DEAD")
  ok(math.abs(ns.Bars.remaining("body") - 25) < 0.01, "body bar"); eq(ns.Bars.get("body").label, "Body rez")
  M.world.corpse = 15; M.advance(1); ok(math.abs(ns.Bars.remaining("body") - 15) < 0.6, "follows the game's delay")
  M.world.corpse = 0; M.advance(1); eq(ns.Bars.get("body"), nil, "gone once you can rez")
  M.fire("RESURRECT_REQUEST", "x"); ok(ns.Bars.get("offer"), "res offer bar")
  M.world.dead = false; M.fire("PLAYER_ALIVE"); eq(ns.Bars.get("offer"), nil); eq(ns.Bars.get("body"), nil)
  ns.db.bodyRez = false; M.world.dead, M.world.corpse = true, 25; M.fire("PLAYER_DEAD"); eq(ns.Bars.get("body"), nil)
  ns.db.bodyRez = true
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }; M.fire("PLAYER_ENTERING_WORLD")
  M.fire("PLAYER_DEAD"); eq(ns.Bars.get("body"), nil)
end)
test("bar clicks like Capping: Shift = /say, Ctrl = battleground chat; plain click nothing; both changeable", function()
  local ns = M.boot()
  local b = ns.Bars.start("x", "Stables", 42, 1, "horde")
  b.scripts.OnMouseUp(b, "LeftButton"); eq(#M.world.sent, 0, "plain click posted")
  M.world.shift = true
  b.scripts.OnMouseUp(b, "LeftButton")
  eq(M.world.sent[1][2], "SAY"); eq(M.world.sent[1][1], "ForeverBG: 0:42 - Stables (Horde)")
  M.world.shift = false; IsControlKeyDown = function() return true end
  b.scripts.OnMouseUp(b, "LeftButton"); eq(M.world.sent[2][2], "INSTANCE_CHAT")
  -- addon chat locked (battlegrounds on Forever): never send, never touch the chat box (it taints it) - just show you
  C_ChatInfo = { InChatMessagingLockdown = function() return true end, SendChatMessage = function() error("sent while locked") end }
  local n = #M.printed
  b.scripts.OnMouseUp(b, "LeftButton"); eq(#M.world.opened, 0, "opened the chat box"); eq(#M.world.sent, 2)
  ok(M.printed[n + 1]:find("ForeverBG: 0:42 - Stables (Horde)", 1, true), "showed it locally")
  C_ChatInfo = nil
  -- settings: step Ctrl through battleground chat -> nothing
  SlashCmdList.FOREVERBG("")
  local cy = ForeverBGOptions.controls.clickCtrl.button; eq(cy.text, "battleground chat")
  cy.scripts.OnClick(cy); eq(ns.db.clickCtrl, "NONE"); eq(cy.text, "nothing")
  b.scripts.OnMouseUp(b, "LeftButton"); eq(#M.world.sent, 2, "Ctrl set to nothing still posted")
  IsControlKeyDown = nil; ForeverBGOptions:Hide()
  local nb = ns.Bars.start("y", "Battle begins", 30, 1, "other"); eq(ns.Bars.message(nb), "ForeverBG: 0:30 - Battle begins")
  M.advance(3); M.fire("ADDON_ACTION_BLOCKED", "ForeverBG", "SendChatMessage()"); eq(ns.db.lastBlocked, "SendChatMessage()")
  ok(M.printed[#M.printed]:find("blocked SendChatMessage"), "other blocks still reported")
end)
test("bars disabled -> no bars at all", function()
  local ns = M.boot({ bars = false })
  eq(ns.Bars.start("x", "y", 10), nil)
end)

test("right-click on a bar, the drag handle or the panel opens settings", function()
  local ns = M.boot()
  local b = ns.Bars.start("x", "Stables", 42, 1, "horde")
  b.scripts.OnMouseUp(b, "RightButton")
  ok(ForeverBGOptions and ForeverBGOptions.shown, "bar right-click didn't open settings")
  eq(#M.world.sent, 0, "right-click must not post to chat")
  ForeverBGOptions:Hide()
  ForeverBGAnchor.scripts.OnMouseUp(ForeverBGAnchor, "RightButton"); ok(ForeverBGOptions.shown, "drag handle")
  ForeverBGOptions:Hide()
  ForeverBGPanel.scripts.OnMouseUp(ForeverBGPanel, "RightButton"); ok(ForeverBGOptions.shown, "panel")
  ForeverBGOptions:Hide()
  ForeverBGPanel.scripts.OnMouseUp(ForeverBGPanel, "LeftButton"); ok(not ForeverBGOptions.shown, "left-click opened settings")
end)

test("panel background grows to fit the longest line", function()
  local ns = M.boot()
  M.ab(1000, 1000, 2, 3); M.fire("PLAYER_ENTERING_WORLD"); M.advance(1.1)
  ns.Panel.set("short", string.rep("x", 80))
  eq(ForeverBGPanel.width, 80 * 6 + ns.Panel.PAD)
  ns.Panel.set("hi")
  eq(ForeverBGPanel.width, ns.Panel.MIN_W, "never narrower than the minimum")
  ok(ForeverBGAnchor.width >= #ForeverBGAnchor.label.text * 6, "drag handle narrower than its label")
end)

io.write("\nSettings\n")
test("defaults fill in, saved choices survive", function()
  local ns = M.boot({ width = 300, colors = { horde = { 1, 0, 0 } } })
  eq(ns.db.width, 300); eq(ns.db.height, 20); eq(ns.db.colors.horde[1], 1); eq(ns.db.colors.alliance[3], 1)
end)
test("settings window builds; checkbox and slider write settings", function()
  local ns = M.boot()
  SlashCmdList.FOREVERBG("")
  local f = ForeverBGOptions; ok(f and f.shown, "window not shown")
  ok(ns.Options.isOpen); ok(ForeverBGAnchor.bg.shown, "drag handle should show while settings are open")
  local cb = f.controls.icons; cb:SetChecked(false); cb.scripts.OnClick(cb); eq(ns.db.icons, false)
  local sl = f.controls.width.slider; sl:SetValue(333); eq(ns.db.width, 330, "snapped to step 10")
  f:Hide(); ok(not ForeverBGAnchor.bg.shown, "drag handle stayed after closing settings")
  -- tabs: one page shown at a time, the choice is remembered
  eq(#f.pages, 5); eq(f.pages[4].title, "Stats"); eq(f.pages[5].title, "Calculator")
  f:Show(); ok(f.pages[1].shown and not f.pages[2].shown)
  f.tabs[4].scripts.OnClick(f.tabs[4]); ok(f.pages[4].shown and not f.pages[1].shown); eq(ns.db.optionsTab, 4)
  f:Hide(); f.current = nil; f:Show(); ok(f.pages[4].shown, "reopens on the last tab")
end)
test("bonus week: WSG, Darkspear Islands, Arathi Basin rotation at the weekly reset", function()
  local ns = M.boot()
  local RT = ns.RepTrack
  local t0 = RT.ANCHOR + 5 * 86400                          -- Sunday of a Warsong Gulch week
  local saved = time; time = function() return t0 end
  eq(RT.weekBG(0), "Warsong Gulch"); eq(RT.weekBG(1), "Darkspear Islands"); eq(RT.weekBG(2), "Arathi Basin"); eq(RT.weekBG(3), "Warsong Gulch")
  eq(select(2, RT.weekBG(1)), RT.ANCHOR + RT.WEEK, "next week starts at the reset")
  C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 2 * 86400 end }   -- the client's own reset clock wins
  eq(RT.weekBG(0), "Warsong Gulch"); eq(select(2, RT.weekBG(0)), t0 + 2 * 86400 - RT.WEEK)
  t0 = RT.ANCHOR + RT.WEEK + 3600; C_DateAndTime = nil
  eq(RT.weekBG(0), "Darkspear Islands", "Tuesday after the reset")
  eq(RT.nextBonus("Arathi Basin"), 1); eq(RT.nextBonus("Alterac Valley"), nil, "no AV week")
  time = saved
end)
test("rep: bonus-week games kept apart; old WSG data moves to bonus; Darkspear Islands faction learned", function()
  local ns = M.boot({ rep = { ["Warsong Gulch"] = { win = { 135 }, loss = { 0 } } } })
  local RT = ns.RepTrack
  local st = RT.stats("Warsong Gulch")
  eq(st.bwin[1], 135); eq(#st.win, 0, "v1.2.5 games were in a WSG week: bonus")
  local saved = time; local t0 = RT.ANCHOR + RT.WEEK + 3600; time = function() return t0 end   -- a Darkspear Islands week
  M.world.rep = { [889] = 30000, [999] = 5000, [123] = 100 }; M.world.map = 1460
  local OUT = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }
  -- normal-week WSG game: estimate borrows nothing once it has its own numbers
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.fire("PLAYER_ENTERING_WORLD")
  M.world.rep[889] = 30090; M.world.winner = 0; M.advance(2.1); M.world.winner = nil
  M.world.instance = OUT; M.fire("PLAYER_ENTERING_WORLD")
  eq(st.win[1], 90, "normal week"); eq(#st.bwin, 1)
  -- Darkspear Islands: no known faction; the one that went up the most is it
  M.world.instance = { "Darkspear Islands", "pvp", 0, "", 20, 0, false, 2997 }
  local di = ns.zones[2997]; ok(di, "Darkspear Islands zone")
  if di then
    M.fire("PLAYER_ENTERING_WORLD")
    M.world.rep[999] = 5300; M.world.rep[123] = 110; M.world.winner = 1; M.advance(2.1); M.world.winner = nil
    M.world.instance = OUT; M.fire("PLAYER_ENTERING_WORLD")
    eq(ns.db.repFaction["Darkspear Islands"], 999)
    eq(RT.stats("Darkspear Islands").bloss[1], 300, "a loss, in its bonus week")
    ok(RT.line("Darkspear Islands"):find("F999: 36700 to exalted"), RT.line("Darkspear Islands"))
  end
  ok(ns.db.standing and ns.db.standing[UnitName("player")], "standing saved")
  time = saved; M.world.rep = nil
end)
test("rep: bonus and normal weeks both shown; the missing one scaled by the bonus ratio seen elsewhere", function()
  local ns = M.boot({ rep = {
    ["Warsong Gulch"] = { v = 2, bwin = { 150 }, win = { 100 } },          -- bonus pays 1.5x here
    ["Arathi Basin"]  = { v = 2, win = { 200, 200 }, loss = { 80 } },     -- never played in a bonus week
  } })
  ns.RepTrack.MARKS = { win = 0, loss = 0 }   -- numbers below are without mark turn-ins
  local RT = ns.RepTrack
  eq(RT.bonusRatio(), 1.5)
  local w, l, _, _, how = RT.rates("Arathi Basin", true)
  eq(w, 300); eq(l, 120); eq(how, "scaled")
  eq(select(5, RT.rates("Arathi Basin", false)), "measured")
  M.world.rep = { [510] = 41000, [889] = 41850 }
  local d = RT.summary("Arathi Basin")         -- the mock clock is in a WSG week: AB is a normal week
  ok(d.left:find("1000 rep  =  5 wins or 13 losses") and d.left:find("bonus week 4 wins %(est.%)"), d.left)
  ok(d.rates:find("bonus week %+300 win, %+120 loss est.") and d.rates:find("normal week %+200 win, %+80 loss"), d.rates)
  local wsg = RT.summary("Warsong Gulch")
  ok(wsg.left:find("150 rep  =  1 wins now") and wsg.left:find("normal week 2 wins"), wsg.left)
  ok(RT.line("Warsong Gulch"):find("normal weeks: 2 wins"), RT.line("Warsong Gulch"))
  M.world.rep = nil
end)
test("marks: 3 a win / 1 a loss at 100 rep per 3, measured per game; calculator walks the real rotation", function()
  local ns = M.boot({ rep = { ["Warsong Gulch"] = { v = 2, bwin = { 150 }, bloss = { 0 }, win = { 100 }, loss = { 0 } } } })
  local RT = ns.RepTrack
  M.world.rep = { [889] = 42000 - 1000 }
  local t = RT.turnin("Warsong Gulch")
  eq(t.marksWin, 3); eq(t.marksLoss, 1); eq(t.perWin, 100); eq(t.perLoss, 100 / 3)
  -- bonus week (mock clock): 150 + 100 a win -> 4 wins; 0 + 33.3 a loss -> 30 losses
  ok(RT.line("Warsong Gulch"):find("1000 to exalted %- 4 wins or 30 losses"), RT.line("Warsong Gulch"))
  ns.db.calc = { ["Warsong Gulch"] = { marksWin = 1 } }
  ok(RT.line("Warsong Gulch"):find("1000 to exalted %- 6 wins"), "your own marks per win: " .. RT.line("Warsong Gulch"))
  ns.db.calc = nil
  -- marks per game are measured: a win that gave 2 marks
  M.world.items = { [20558] = 5 }; M.world.map = 1460
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.fire("PLAYER_ENTERING_WORLD")
  M.world.items[20558] = 7; M.world.winner = 0; M.advance(2.1); M.world.winner = nil
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }; M.fire("PLAYER_ENTERING_WORLD")
  eq(RT.stats("Warsong Gulch").mw[1], 2); eq(RT.turnin("Warsong Gulch").marksWin, 2)
  M.world.items = nil
  -- calculator: 4 bonus days then normal, 10 games a day, 50% wins
  local function p(over)
    local q = { left = 10000, winB = 150, winN = 100, lossB = 0, lossN = 0, wr = 0.5, perDay = 10, marksWin = 3, marksLoss = 1,
                perMark = 100 / 3, t0 = 0, bonusAt = function(t) return t < 4 * 86400 end }
    for k, v in pairs(over or {}) do q[k] = v end
    return q
  end
  local r = RT.calc(p())
  -- a game: 0.5 * (150 + 100) + 0.5 * 33.3 = 141.7 bonus, 0.5 * 200 + 16.7 = 116.7 normal
  -- days 1-4: 40 games = 5667; 4333 left at 116.7 -> 38 more games
  eq(r.reached, true); eq(r.games, 78); eq(r.days, 8)
  eq(r.allWinsBonus, 40); eq(r.allWinsNormal, 50); eq(r.onlyBonusGames, 71)
  ok(math.abs(r.fromGames + r.fromTurnins - 10000) < 150, "adds up")
  ok(r.fromTurnins > 2500, "marks give a good part of it: " .. r.fromTurnins)
  eq(RT.calc(p({ perDay = 0 })).reached, nil)
  eq(RT.calc(p({ left = 0 })).reached, true)
  M.world.rep = nil
end)
test("calculator tab: your numbers by default, edits stick, results follow", function()
  local ns = M.boot()
  M.world.rep = { [889] = 41000 }
  SlashCmdList.FOREVERBG(""); local f = ForeverBGOptions
  f.tabs[5].scripts.OnClick(f.tabs[5])
  local c = f.calc
  eq(c.bg, "Warsong Gulch", "starts on the bonus-week battleground")
  local i = ns.RepTrack.calcInputs("Warsong Gulch")
  eq(i.winB, 135, "assumed bonus win"); eq(i.winN, 90); eq(i.left, 1000); eq(i.marksWin, 3); eq(i.marksLoss, 1); ok(i.auto.winB)
  -- 1000 rep, 10 a day, half won at 135 + 100: done on day 1
  local r = ns.RepTrack.calcFor("Warsong Gulch"); eq(r.reached, true); eq(r.days, 1)
  -- type 100% win rate into its box and press Enter
  local box = c.boxes.wrPct; box:SetText("100"); box.scripts.OnEnterPressed(box)
  eq(ns.db.calc["Warsong Gulch"].wrPct, 100)
  eq(ns.RepTrack.calcInputs("Warsong Gulch").auto.wrPct, false)
  eq(ns.RepTrack.calcFor("Warsong Gulch").games, 5, "all won: 1000 / 235")
  eq(c.boxes.left:GetText(), "1000"); box:SetText("abc"); box.scripts.OnEnterPressed(box); eq(ns.db.calc["Warsong Gulch"].wrPct, 100, "junk ignored")
  -- marks you hold count, and the rep is split into games / turn-ins / marks
  M.world.items = { [20558] = 6 }
  local i2 = ns.RepTrack.calcInputs("Warsong Gulch"); eq(i2.marks, 6); eq(i2.perMark, 100 / 3); eq(i2.left, 1000, "rep to exalted is the real number")
  local r2 = ns.RepTrack.calcFor("Warsong Gulch")
  eq(math.floor(r2.fromMarks + 0.5), 200)
  ok(r2.fromGames > 0 and r2.fromTurnins > 0, "games and turn-ins both count")
  ok(math.abs(r2.fromGames + r2.fromTurnins + r2.fromMarks - 1000) < 170, "adds up to what was left")
  c.refresh(); ok(c.res[9]:GetText():find("6 marks you hold"), c.res[9]:GetText())
  M.world.items = { [20558] = 40 }; c.refresh(); ok(c.big:GetText():find("Turn in your marks"), c.big:GetText())
  M.world.items = nil
  -- "Use my numbers" clears edits; next battleground
  ns.db.calc = nil; c.refresh(); eq(ns.RepTrack.calcInputs("Warsong Gulch").wrPct, 50)
  M.world.rep = nil
end)
test("legacy +10% rep: found in the legacy trees (auto), or forced on / off; panel shows wins left in a battleground", function()
  local ns = M.boot()
  local RT = ns.RepTrack
  local learned = true
  C_Traits = {
    GetConfigIDByTreeID = function(tree) return 7 end,
    GetTreeNodes = function(tree) return tree == 1188 and { 1, 2 } or {} end,
    GetNodeInfo = function(cfg, node) return { activeRank = (node == 2 and learned) and 1 or 0, activeEntry = { entryID = node * 10, rank = 1 } } end,
    GetEntryInfo = function(cfg, e) return { definitionID = e } end,
    GetDefinitionInfo = function(d) return { spellID = d } end,
  }
  C_Spell = { GetSpellName = function(id) return id == 20 and "Renowned" or "Other" end,
              GetSpellDescription = function(id) return id == 20 and "Reputation gains increased by 10%." or "Run faster." end }
  eq(RT.detectLegacy(), 10)
  eq(RT.legacy(), 1.1); eq(select(2, RT.legacy()), "detected")
  eq(math.floor(RT.rates("Arathi Basin", false) + 0.5), 110, "assumption x1.1"); eq(math.floor(RT.turnin("Arathi Basin").perMark * 3 + 0.5), 110)
  learned = false; eq(RT.detectLegacy(), 0)
  RT.legacyPct = nil; eq(RT.legacy(), 1); eq(select(2, RT.legacy()), "none")
  ns.db.legacyRep = "on"; eq(RT.legacy(), 1.1)
  ns.db.legacyPct = 15; eq(math.floor(RT.legacy() * 100 + 0.5), 115, "the Rep bonus slider sets the % when on")
  ns.db.legacyPct = 10
  ns.db.legacyRep = "off"; learned = true; eq(RT.legacy(), 1)
  C_Traits, C_Spell = nil, nil; ns.db.legacyRep = "auto"; RT.legacyPct = nil
  eq(RT.detectLegacy(), nil, "can't read: no bonus"); eq(RT.legacy(), 1); eq(select(2, RT.legacy()), "not readable")
  -- in Warsong Gulch (bonus week on the mock clock): 1000 rep left at 135 + 3 marks (100) a win -> 5 wins
  M.world.rep = { [889] = 41000 }; M.world.map = 1460
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }
  M.world.widgets = { [1891] = { text = "0/3" }, [1892] = { text = "1/3" } }
  M.fire("PLAYER_ENTERING_WORLD"); M.advance(1.1)
  local found
  for i = 1, 4 do local t = ns.Panel.text(i); if t and t:find("Exalted in") then found = t end end
  ok(found and found:find("5 wins") and found:find("bonus week"), tostring(found))
  ns.db.repPanel = false; ns.Panel.repAt = nil; M.advance(1.1)
  for i = 1, 4 do ok(not (ns.Panel.text(i) or ""):find("Exalted in"), "off in settings") end
  M.world.rep, M.world.widgets = nil, {}
end)
test("stats tab: record, rep bar, games left, marks", function()
  local ns = M.boot()
  ns.RepTrack.MARKS = { win = 0, loss = 0 }   -- numbers below are without mark turn-ins
  M.world.rep = { [889] = 32800 }; M.world.items = { [20558] = 4 }
  ns.db.rep = { ["Warsong Gulch"] = { v = 2, bwin = { 1000, 1000 }, bloss = { 400, 400 }, wins = 7, losses = 3, perMark = 50 } }
  local d = ns.RepTrack.summary("Warsong Gulch")
  ok(d.record:find("7 won") and d.record:find("3 lost") and d.record:find("70%%"), d.record)
  ok(d.rates:find("bonus week %+1000 win, %+400 loss"), d.rates)
  ok(d.left:find("9000 rep %(after %+200 from marks%)  =  9 wins or 23 losses") and d.left:find("~13 games"), d.left)
  eq(d.marks, "Marks: 4  (worth +200 rep)")
  local a = ns.RepTrack.summary("Arathi Basin"); eq(a.marks, "Marks: none"); ok(a.record:find("no finished games"))
  SlashCmdList.FOREVERBG(""); ForeverBGOptions.select(4)
  M.world.rep, M.world.items = nil, nil
end)
test("minimap button: opens settings / stats, hides from settings or /fbg minimap; addon menu entry works", function()
  local ns = M.boot()
  M.fire("PLAYER_LOGIN")
  local b = ForeverBGMinimapButton; ok(b and b.shown, "button shown")
  b.scripts.OnClick(b, "LeftButton"); ok(ForeverBGOptions.shown, "left-click opens settings")
  b.scripts.OnClick(b, "LeftButton"); ok(not ForeverBGOptions.shown, "and closes them")
  b.scripts.OnClick(b, "RightButton"); ok(ForeverBGOptions.shown); eq(ForeverBGOptions.pages[ForeverBGOptions.current].title, "Stats")
  local lines = {}
  GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
  GameTooltip.AddDoubleLine = function(_, a, c) lines[#lines + 1] = a .. " " .. c end
  M.world.rep = { [889] = 41000 }
  b.scripts.OnEnter(b)
  local all = table.concat(lines, "\n")
  ok(all:find("Bonus week") and all:find("Warsong Gulch |cff9e998fExalted in|r 5 wins", 1, true), all)
  GameTooltip.AddLine, GameTooltip.AddDoubleLine = nil, nil
  SlashCmdList.FOREVERBG("minimap"); ok(not b.shown, "/fbg minimap hides it"); eq(ns.db.minimap, false)
  SlashCmdList.FOREVERBG("minimap"); ok(b.shown)
  ForeverBGOptions:Hide()
  ForeverBG_OnAddonCompartmentClick("ForeverBG", "LeftButton"); ok(ForeverBGOptions.shown, "addon menu opens settings")
  M.world.rep = nil
end)
test("slash: lock, unlock, test, reset, dump", function()
  local ns = M.boot()
  SlashCmdList.FOREVERBG("lock"); eq(ns.db.locked, true)
  SlashCmdList.FOREVERBG("unlock"); eq(ns.db.locked, false)
  SlashCmdList.FOREVERBG("test"); ok(ns.Bars.get("test:horde")); ok(ForeverBGPanel.shown, "test shows the panel")
  M.advance(16); ok(not ForeverBGPanel.shown, "test panel should go away outside a battleground")
  ns.db.width = 400; SlashCmdList.FOREVERBG("reset"); eq(ns.db.width, 240)
  M.world.widgets[5] = { text = "hi" }
  SlashCmdList.FOREVERBG("dump"); eq(ns.db.dump.widgets[1].text, "hi")
end)
test("secret values are never touched", function()
  local ns = M.boot()
  issecretvalue = function(v) return v == "SECRET" end
  eq(ns.safe("SECRET"), nil); eq(ns.safe("ok"), "ok")
  M.world.widgets[5] = { text = "SECRET" }
  eq(ns.readWidgets()[1].text, nil)
  issecretvalue = nil
end)

M.finish()
