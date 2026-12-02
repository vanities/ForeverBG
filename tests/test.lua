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
test("rez waves: a spirit guide's resurrect in the combat log marks the enemy wave", function()
  local ns = M.boot()
  M.ab(0, 0, 1, 1); abMap(); M.fire("PLAYER_ENTERING_WORLD")
  M.world.cleu = { 0, "SPELL_CAST_SUCCESS", false, "Creature-0-1-529-1-13116-0001", "Spirit Guide", 0, 0, nil, nil, 0, 0, 22012 }
  M.fire("COMBAT_LOG_EVENT_UNFILTERED")
  M.advance(0.5)
  local bar = ns.Bars.get("wave:Farm")
  ok(bar, "farm wave"); eq(bar.label, "Enemy rez: Farm"); eq(bar.colorID, "alliance")
  ok(math.abs(ns.Bars.remaining("wave:Farm") - 29.5) < 0.6)
  -- other combat log lines are ignored
  M.world.cleu = { 0, "SPELL_DAMAGE", false, "Player-1-2", "x" }; M.fire("COMBAT_LOG_EVENT_UNFILTERED")
  M.world.cleu = { 0, "SPELL_CAST_SUCCESS", false, "Creature-0-1-529-1-999-0001", "x", 0, 0, nil, nil, 0, 0, 22012 }
  M.fire("COMBAT_LOG_EVENT_UNFILTERED")
  local n = 0; for _ in pairs(ns.Rez.waves) do n = n + 1 end; eq(n, 1)
end)
test("rez waves: a base changing hands forgets its cycle; leaving clears all", function()
  local ns = M.boot()
  M.ab(0, 0, 1, 1); abMap(); M.fire("PLAYER_ENTERING_WORLD")
  M.world.cleu = { 0, "SPELL_RESURRECT", false, "Creature-0-1-529-1-13116-0001", "Spirit Guide" }
  M.fire("COMBAT_LOG_EVENT_UNFILTERED"); ok(ns.Rez.waves.Farm)
  M.world.pois[1].textureIndex = 34; M.fire("AREA_POIS_UPDATED")   -- horde assaults the farm
  eq(ns.Rez.waves.Farm, nil); eq(ns.Bars.get("wave:Farm"), nil)
  M.advance(10)
  M.world.pois[1].textureIndex = 35; M.fire("AREA_POIS_UPDATED")   -- horde caps it
  M.advance(0.5)
  local bar = ns.Bars.get("wave:Farm")
  ok(bar, "capped base gets an estimated wave"); eq(bar.label, "Our rez: Farm (est.)"); eq(bar.colorID, "horde")
  ok(math.abs(ns.Bars.remaining("wave:Farm") - 29.5) < 0.6)
  M.world.cleu = { 0, "SPELL_RESURRECT", false, "Creature-0-1-529-1-13117-0002", "Spirit Guide" }
  M.fire("COMBAT_LOG_EVENT_UNFILTERED"); M.advance(0.5)
  eq(ns.Bars.get("wave:Farm").label, "Our rez: Farm", "a real sighting replaces the estimate")
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }; M.fire("PLAYER_ENTERING_WORLD")
  eq(next(ns.Rez.waves), nil); eq(ns.Bars.get("wave:Farm"), nil)
end)
test("rez waves: no position -> named by side (WSG); off when the option is off", function()
  local ns = M.boot()
  M.world.instance = { "Warsong Gulch", "pvp", 0, "", 20, 0, false, 489 }; M.fire("PLAYER_ENTERING_WORLD")
  M.world.cleu = { 0, "SPELL_RESURRECT", false, "Creature-0-1-489-1-13117-0001", "Spirit Guide" }
  M.fire("COMBAT_LOG_EVENT_UNFILTERED"); M.advance(0.5)
  local bar = ns.Bars.get("wave:Horde graveyard"); ok(bar); eq(bar.label, "Our rez: Horde graveyard")
  ns.db.rezWaves = false; M.advance(0.5); eq(ns.Bars.get("wave:Horde graveyard"), nil)
end)
test("rez waves: nothing outside a battleground", function()
  local ns = M.boot()
  M.world.instance = { "Orgrimmar", "none", 0, "", 0, 0, false, 1 }; M.fire("PLAYER_ENTERING_WORLD")
  M.world.cleu = { 0, "SPELL_RESURRECT", false, "Creature-0-1-489-1-13117-0001", "Spirit Guide" }
  M.fire("COMBAT_LOG_EVENT_UNFILTERED"); M.advance(1)
  eq(next(ns.Rez.waves), nil)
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
test("shift-clicking a bar reports it to the instance group; a plain click doesn't", function()
  local ns = M.boot()
  local b = ns.Bars.start("x", "Stables", 42, 1, "horde")
  b.scripts.OnMouseUp(b, "LeftButton"); eq(#M.world.sent, 0, "plain click posted")
  M.world.shift = true
  b.scripts.OnMouseUp(b, "LeftButton")
  eq(M.world.sent[1][2], "INSTANCE_CHAT"); eq(M.world.sent[1][1], "Forever BG: Stables 0:42")
  -- typing in chat already: the text goes into the box instead
  local box = { Insert = function(s, t) s.got = t end }
  ChatEdit_GetActiveWindow = function() return box end
  b.scripts.OnMouseUp(b, "LeftButton"); ok(box.got and box.got:find("Stables"), "not inserted into the open chat box")
  eq(#M.world.sent, 1, "sent as well as inserted"); ChatEdit_GetActiveWindow = nil
  -- addon chat locked (battlegrounds on this client): never send, put it in the chat box instead
  C_ChatInfo = { InChatMessagingLockdown = function() return true end, SendChatMessage = function() error("sent while locked") end }
  b.scripts.OnMouseUp(b, "LeftButton")
  eq(M.world.opened[1], "/i Forever BG: Stables 0:42"); eq(#M.world.sent, 1)
  ok(M.printed[#M.printed]:find("press Enter"), "explains once")
  C_ChatInfo = nil
  M.fire("ADDON_ACTION_BLOCKED", "ForeverBG", "SendChatMessage()"); eq(ns.db.lastBlocked, "SendChatMessage()")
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
