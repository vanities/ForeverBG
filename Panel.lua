-- Forever BG: the win-math panel (a few lines under the score) + "the game just flipped" alerts
local _, ns = ...
ns = ns or ForeverBG
local P = {}
ns.Panel = P

local f = CreateFrame("Frame", "ForeverBGPanel", UIParent)
P.frame = f
f:SetSize(320, 54)
f:SetPoint("TOP", UIParent, "TOP", 0, -78)
f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0, 0, 0, 0.45)
f:SetScript("OnMouseUp", function(_, button) if button == "RightButton" and ns.Options then ns.Options.open() end end)
f:SetScript("OnDragStart", function(s) s:StartMoving() end)
f:SetScript("OnDragStop", function(s)
  s:StopMovingOrSizing()
  local p, _, rp, x, y = s:GetPoint()
  ns.db.panelPos = { p, rp, x, y }
end)
f.lines = {}
for i = 1, 4 do
  local fs = f:CreateFontString(nil, "OVERLAY", i == 1 and "GameFontNormal" or "GameFontHighlightSmall")
  if i == 1 then fs:SetPoint("TOP", 0, -4) else fs:SetPoint("TOP", f.lines[i - 1], "BOTTOM", 0, -2) end
  f.lines[i] = fs
end
f.clock = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
f.clock:SetPoint("TOPRIGHT", -6, -5); f.clock:SetTextColor(0.62, 0.6, 0.56)
f:Hide()

-- how long the match has run, top right of the panel (Blizzard's own timer is hidden on this client)
-- wins left to exalted for this battleground's reputation (Rep.lua), refreshed every few seconds
function P.repText()
  if not (ns.db and ns.db.repPanel and ns.current and ns.RepTrack) then return end
  local now = GetTime()
  if P.repAt and now - P.repAt < 5 and P.repFor == ns.current then return P.repCache end
  local ok, t = pcall(ns.RepTrack.short, ns.current.name)
  P.repAt, P.repFor, P.repCache = now, ns.current, ok and t or nil
  return P.repCache
end

function P.clockText()
  local t = ns.db and ns.db.clock and ns.matchClock and ns.matchClock()
  return t and ns.mmss(t) or ""
end
local acc = 0
f:SetScript("OnUpdate", function(_, e)
  acc = acc + e
  if acc < 1 then return end
  acc = 0
  f.clock:SetText(P.clockText())
end)

function P.applySettings()
  local d = ns.db
  if not d then return end
  f:SetScale(d.panelScale or 1)
  if d.panelPos then f:ClearAllPoints(); f:SetPoint(d.panelPos[1], UIParent, d.panelPos[2], d.panelPos[3], d.panelPos[4]) end
  f:EnableMouse(not d.panelLocked)
  f.bg:SetShown(not d.panelLocked)
  if not (ns.current or P.testing) then f:Hide() end
  if not d.panel then f:Hide() end
end

-- show up to three lines (nil hides the panel)
function P.set(l1, l2, l3)
  if not ns.db.panel or not l1 or not (ns.current or P.testing) then f:Hide(); return end
  local rows = { l1 }
  for _, l in ipairs({ l2 or "", l3 or "" }) do if l ~= "" then rows[#rows + 1] = l end end
  local rep = P.repText()
  if rep then rows[#rows + 1] = rep end
  for i = 1, 4 do f.lines[i]:SetText(rows[i] or "") end
  f.clock:SetText(P.clockText())
  local n = #rows
  f:SetHeight(10 + n * 15)
  P.fit()
  f:Show()
end
-- background as wide as the longest line plus padding
P.PAD, P.MIN_W = 32, 220
function P.fit()
  local w = 0
  for i = 1, 3 do
    local sw = f.lines[i].GetStringWidth and f.lines[i]:GetStringWidth()
    if type(sw) == "number" and sw > w then w = sw end
  end
  local room = (f.clock:GetText() or "") ~= "" and 70 or 0   -- keep the centered lines clear of the corner clock
  f:SetWidth(math.max(P.MIN_W, math.ceil(w) + P.PAD + room))
end
function P.hide() f:Hide(); P.lastWinner = nil end
function P.text(i) return f.lines[i]:GetText() end

-- alert once when the projected winner changes (not on the first reading)
function P.winner(who)
  if who == "us" or who == "them" then
    if P.lastWinner and P.lastWinner ~= who then
      if who == "us" then ns.alert("You're now WINNING", 0.3, 1, 0.3) else ns.alert("You're now LOSING", 1, 0.3, 0.3) end
    end
    P.lastWinner = who
  end
end

-- the "Final: x - y" bar, coloured for the winning side
function P.estimateBar(who, secs, finalUs, finalThem)
  if not ns.db.estimate or not who or who == "tie" or not secs or secs <= 0 or secs == math.huge then
    ns.Bars.stop("estimate"); return
  end
  local mine = ns.myFaction() == "Alliance" and "alliance" or "horde"
  local theirs = mine == "alliance" and "horde" or "alliance"
  local label = string.format("Final: %d - %d", finalUs, finalThem)
  local bar = ns.Bars.get("estimate")
  local left = ns.Bars.remaining("estimate")
  if not bar or bar.label ~= label or math.abs((left or 0) - secs) > 3 then
    ns.Bars.start("estimate", label, secs, who == "us" and 132485 or 132486, who == "us" and mine or theirs, { zone = true })
  end
end

function P.test()
  P.testing = true
  P.set("|cff33ff33Hold 3 bases to win|r  (you have 3)", "|cff33ff33Winning|r in 4:10  -  2000 to 1640", "Can lose 0 bases and still win")
  if C_Timer then C_Timer.After(15, function() P.testing = false; if not ns.current then P.hide() end end) end
end
