# Changelog

## v1.2.12
- Legacy talent setting is named for the talent, Diplomat (+2% rep per rank, 10% at 5/5); its slider goes 0-10% in
  2% steps, one per rank. Auto-detect also matches it by name.

## v1.2.11
- Warsong Gulch rez bar is up from the start: both graveyards rez on one 30 s cycle that starts when the gates
  open (waves at 0:30, 1:00, ...), so the bar no longer waits for your first death. After a /reload mid-game it
  uses the game's match clock. A death still gives the exact timing and replaces it.
- Rez log: each time a spirit guide brings you back, the match time and what the bar said are saved
  (ForeverBGDB.rezLog), to check the timing against real games.
- Legacy talent: new "Rep bonus %" slider sets the % used when the talent is set to "on" (was fixed at 10%).

## v1.2.10
- Turn-ins are now counted as marks: a win gives 3 marks and a loss 1 (measured from your bags before and after
  each game), and 3 marks turn in for 100 rep (measured at your turn-ins). Before, it counted +100 per 3 wins,
  a third of what a win's marks are worth, so games left came out too high.
- Calculator: marks per win / loss and rep per mark are editable; "Marks you hold" is its own (editable) row, "Rep to exalted" is your real number, and the result
  shows where the rep comes from: games, turn-ins and the marks you hold.

## v1.2.9
- Wins left now take off the rep the marks you hold will give when turned in (Stats, panel, minimap, /fbg rep).
- Settings window redesigned: sidebar with icons, page header with the bonus week, settings grouped in cards,
  sliders with a gold fill. Stats: one card per battleground with its icon, a standing-colored bar and the wins
  left as a big number. Calculator: inputs card and a results card with the big answer.

## v1.2.8
- Minimap button: left-click opens the settings, right-click the Stats tab, hover for the bonus week and wins
  to exalted; drag it around the minimap. Hide it on the Panel tab or with `/fbg minimap`.
- Also in the minimap's addon menu.

## v1.2.7
- In a battleground the panel shows the wins left to exalted for its reputation ("Exalted in 68 wins (bonus
  week)"). Toggle on the Panel tab.
- Legacy +10% reputation talent: found automatically in your legacy talent trees, or set it on / off on the Panel
  tab. It scales the assumed rep and the turn-in; your own measured games already include it.

## v1.2.6
- Warsong Gulch: a dropped flag gets a 10 s "Our flag returns" / "Their flag returns" bar; it goes away when the
  flag is picked up. (Battleground chat is hidden from addons here, so it reads the score widgets instead.)
- Bonus week: the battleground of the week (Warsong Gulch, Darkspear Islands, Arathi Basin, moving on at the
  Tuesday reset) is shown on the Stats tab and in `/fbg rep`. Rep per game is kept apart for bonus and normal weeks, and games to exalted are shown for both. A week you
  haven't played yet is estimated from the bonus ratio seen in your other battlegrounds (marked "est.").
- Calculator tab: pick a battleground, edit rep per win / loss (bonus and normal week), win rate, games a day and
  the quest turn-in (every 3 wins -> +100 rep, repeatable or once a week); it walks the real bonus-week rotation
  and shows the days, games and date to exalted.
- Games to exalted counts the turn-in, and starts from assumptions (Warsong Gulch: +135 a bonus-week win) until
  your own games replace them.
- Darkspear Islands rep: its faction is found from your first finished game there.
- Settings window redone with tabs: Bars, Timers, Panel, Stats. Labels fit their column now.
- Stats tab: your record per battleground, rep bar, rep per win / loss, games left to exalted, marks and what
  they're worth.

## v1.2.5
- Games to exalted: after each game (and `/fbg rep`) - wins or losses left to exalted for each battleground
  faction, the mix at your win rate, and what the marks in your bags and bank are worth. Measured from your own
  games and turn-ins, not assumed.
- Match clock in the panel's top-right corner: how long the game has run, in every battleground (replaces the
  "game time" line in Warsong Gulch and Alterac Valley). Uses the game's own match timer, else counts from the
  battle start. Toggle: "Match clock" in /fbg.

## v1.2.4
- Warsong Gulch: one rez bar instead of two. Both graveyards rez on the same timer, so it's "Rez: both sides".

## v1.2.3
- Warsong Gulch: after your first death the enemy graveyard gets a rez timer too ("Enemy rez: Alliance graveyard (est.)"),
  on the same shared battleground timer as yours.

## v1.2.2
- Fix: Shift/Ctrl-clicking a bar while battleground chat was locked broke chat for the rest of the session
  (item links and messages failing). ForeverBG no longer touches the chat box at all: while the game has addon
  chat locked, the click shows the line only to you.

## v1.2.1
- While this client has addon chat locked (battlegrounds), Shift/Ctrl-click hands the line to the chat box again -
  the one way that got it posted in game (Capping's own click-to-chat does nothing on Forever: its issue #189).
  The game may still print "Interface action failed"; ForeverBG no longer adds its own "please report" for it.

## v1.2.0
- Bar clicks work like Capping: Shift-click posts to /say, Ctrl-click to battleground chat, as
  "ForeverBG: 0:42 - Farm (Horde)". Pick /say, battleground chat or nothing for each in /fbg.

## v1.1.9
- Shift-click on a bar posts straight to battleground chat, exactly like Capping. v1.1.8's "put it in your chat box"
  was itself what the game blocked - gone.
- No longer listens to the combat log (this client forbids it, which also caused "blocked" messages). Rez waves are
  learned from your own deaths and from caps.

## v1.1.8
- Shift-click a bar while this client has addon chat locked (battlegrounds): the message goes into your chat box,
  addressed to the battleground - press Enter to send it. Sending it directly is what the game was blocking.
- If the game ever blocks something ForeverBG does, it now says exactly what in chat.

## v1.1.7
- Fix: Shift-click on a bar now really posts to battleground chat. The battleground group check used a constant this
  client doesn't define, so the message went to raid chat, which a battleground refuses.

## v1.1.6
- Capture bars turn a warning color (yellow, changeable) for their last 10 seconds: still time to retake the base
  before it turns. Toggle: "Capture bars change color in their last 10 s" in /fbg.

## v1.1.5
- Shift-click a bar works the way DBM's timer bars do: posts to battleground / raid / party chat, or drops the
  text into your chat box if you're typing. Bars take the click as a mouse-up on a plain frame (like DBM).

## v1.1.4
- Shift-clicking a bar now puts its time in your chat box (addressed to battleground / raid / party chat): press Enter
  to send. The game blocks addons from sending chat in battlegrounds ("Interface action failed because of an AddOn").

## v1.1.3
- Posting a bar's time to chat is now Shift-click (a plain click does nothing), so stray clicks don't spam.

## v1.1.2
- When a base or graveyard is capped, its rez wave starts right away as an estimate
  ("Our rez: Farm (est.)": first wave 30 s after the cap) until a real rez there confirms the cycle.

## v1.1.1
- Body rez: a bar for the wait before you can rez at your corpse, and one for a res offer running out (60 s).
  Toggle: "Body rez" in /fbg.

## v1.1.0
- Rez waves: a looping 30 s bar per graveyard showing when and where each side comes back
  ("Enemy rez: Farm", "Our rez: Stables"). A graveyard's cycle is learned when you die there or
  when a spirit guide near you resurrects people. A base changing hands resets its cycle.
  Toggle: "Rez waves at each graveyard" in /fbg.

## v1.0.2
- The win math panel's background now fits its longest line; the drag handle fits its label.
- Tagged for WoW Forever only.

## v1.0.1
- Right-click a timer bar, the drag handle or the win math panel to open settings.

## v1.0.0
- First release: win math panel (Arathi Basin "hold N bases to win", final score, take-more / can-lose),
  Warsong Gulch score + "next cap wins", Alterac Valley general buff counts, Darkspear Islands score race.
- Timer bars: queue wait + time to enter, battle begins, base/tower/graveyard captures, resurrection wave,
  flag respawn, AV general buffs, final score. Click a bar to tell your team.
- Alerts when the game flips or the next cap wins. Settings window (/fbg).
