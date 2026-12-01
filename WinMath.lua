-- Forever BG: the win math. Pure functions only (no game API), so they're easy to test.
local _, ns = ...
ns = ns or ForeverBG
local WM = {}
ns.WinMath = WM

-- ================================================================= Arathi Basin
-- WoW Forever rules: each team ticks on its own, +10 every 12/9/6/3 s for 1-4 bases, +30 every 1 s for 5.
WM.AB = { PPS = { 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 }, TOTAL = 5, MAX = 2000 }
local AB = WM.AB
local HUGE = math.huge

function AB.timeTo(score, bases, max)
  local pps = AB.PPS[bases]
  if not pps then return HUGE end
  return math.max(0, (max - score) / pps)
end

-- fewest bases we must hold (the enemy holding every other one) to reach max first; 0 = already won, nil = already lost
function AB.need(our, their, max)
  max = max or AB.MAX
  if our >= max then return 0 end
  if their >= max then return nil end
  for k = 1, AB.TOTAL do
    if AB.timeTo(our, k, max) < AB.timeTo(their, AB.TOTAL - k, max) then return k end
  end
end

-- how it ends if the bases stay as they are now: winner ("us"/"them"/"tie"/nil), seconds left, final scores (ours, theirs)
function AB.project(our, their, ob, tb, max)
  max = max or AB.MAX
  local tu, tt = AB.timeTo(our, ob, max), AB.timeTo(their, tb, max)
  if tu == HUGE and tt == HUGE then return nil end
  local function at(score, bases, t) return math.min(max - 10, 10 * math.floor((score + t * (AB.PPS[bases] or 0)) / 10)) end
  if tu < tt then return "us", tu, max, at(their, tb, tu) end
  if tt < tu then return "them", tt, at(our, ob, tt), max end
  return "tie", tu, max, max
end

-- the full picture for the panel
function AB.summary(our, their, ob, tb, max)
  max = max or AB.MAX
  local k = AB.need(our, their, max)
  local who, t, fu, ft = AB.project(our, their, ob, tb, max)
  local s = { need = k, have = ob, theirs = tb, winner = who, secs = t, finalUs = fu, finalThem = ft }
  if k and k > 0 then
    s.take = math.max(0, k - ob)          -- more bases to take
    s.spare = math.max(0, ob - k)         -- bases you can lose and still win
  end
  return s
end

-- ================================================================= tick-based score races (Darkspear Islands, other bar BGs)
-- Learns each side's points per tick from what it has seen, then projects.
function WM.newTicker() return { last = {}, step = {}, every = {}, at = {} } end
-- feed a side's score at time t; returns true if it was a flag-sized jump (>65)
function WM.tick(st, side, score, t)
  local prev = st.last[side]
  st.last[side] = score
  if not prev then st.at[side] = t; return false end
  local d = score - prev
  if d == 0 then return false end
  if d > 65 or d < 0 then st.at[side] = t; return d > 65 end
  if st.at[side] then
    local gap = t - st.at[side]
    if gap > 0.5 then st.every[side] = gap end
  end
  st.step[side] = d
  st.at[side] = t
  return false
end
function WM.rate(st, side)
  local s, e = st.step[side], st.every[side]
  if s and e and e > 0 then return s / e end
  return 0
end
-- winner, seconds, final(us), final(them)
function WM.raceProject(our, their, rateUs, rateThem, max)
  local tu = rateUs > 0 and (max - our) / rateUs or HUGE
  local tt = rateThem > 0 and (max - their) / rateThem or HUGE
  if tu == HUGE and tt == HUGE then return nil end
  if tu < tt then return "us", tu, max, math.min(max - 1, math.floor(their + rateThem * tu)) end
  if tt < tu then return "them", tt, math.min(max - 1, math.floor(our + rateUs * tt)), max end
  return "tie", tu, max, max
end

-- ================================================================= Warsong Gulch
-- caps to 3; returns a short status line
function WM.wsg(our, their, max)
  max = max or 3
  if our >= max then return "won" end
  if their >= max then return "lost" end
  local nextUs, nextThem = our == max - 1, their == max - 1
  if nextUs and nextThem then return "next cap wins - either side" end
  if nextUs then return "your next cap wins" end
  if nextThem then return "their next cap wins - stop it" end
  if our > their then return string.format("up %d - %d caps to go", our - their, max - our) end
  if their > our then return string.format("down %d - %d caps to go", their - our, max - our) end
  return string.format("even - %d caps to win", max - our)
end

-- parse "2/3" style widget text -> 2, 3
function WM.parseScore(text)
  if type(text) ~= "string" then return end
  local a, b = text:match("(%d+)%s*/%s*(%d+)")
  if a then return tonumber(a), tonumber(b) end
end

-- ================================================================= Alterac Valley (Forever)
-- At 20:00 each general gets buffs: one stack per bunker/tower of theirs still standing (4 max).
WM.AV = { BUFF_AT = 1200, STACKS = 4 }
-- standing = their bunkers/towers still up (0..4) -> stacks they'll get
function WM.avStacks(destroyed) return math.max(0, WM.AV.STACKS - (destroyed or 0)) end

return WM
