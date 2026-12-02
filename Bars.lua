-- Forever BG: timer bars (movable stack, faction colors, click to report the time to your team)
local _, ns = ...
ns = ns or ForeverBG
local B = { list = {}, pool = {} }
ns.Bars = B

local TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local POI_FILE = 136441 -- Interface/Minimap/POIIcons

local anchor = CreateFrame("Frame", "ForeverBGAnchor", UIParent)
B.anchor = anchor
anchor:SetSize(240, 16)
anchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -220)
anchor:SetMovable(true); anchor:SetClampedToScreen(true)
anchor:RegisterForDrag("LeftButton")
anchor.bg = anchor:CreateTexture(nil, "BACKGROUND"); anchor.bg:SetAllPoints(); anchor.bg:SetColorTexture(0, 0, 0, 0.6)
anchor.label = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); anchor.label:SetPoint("CENTER")
anchor.label:SetText("Forever BG timers - drag me, right-click: settings")
anchor:SetScript("OnMouseUp", function(_, button) if button == "RightButton" and ns.Options then ns.Options.open() end end)
anchor:SetScript("OnDragStart", function(s) s:StartMoving() end)
anchor:SetScript("OnDragStop", function(s)
  s:StopMovingOrSizing()
  local p, _, rp, x, y = s:GetPoint()
  ns.db.pos = { p, rp, x, y }
end)

function B.color(id)
  local c = ns.db and ns.db.colors and ns.db.colors[id] or { 0.95, 0.7, 0.1 }
  return c[1], c[2], c[3]
end

-- an icon spec: a file id/path, or {file, l, r, t, b}, or "poi:<index>" for a map icon
local function setIcon(tex, icon)
  if type(icon) == "table" then
    tex:SetTexture(icon[1]); tex:SetTexCoord(icon[2] or 0, icon[3] or 1, icon[4] or 0, icon[5] or 1)
  elseif type(icon) == "string" and icon:match("^poi:") then
    local i = tonumber(icon:sub(5))
    tex:SetTexture(POI_FILE)
    if C_Minimap and C_Minimap.GetPOITextureCoords then
      local l, r, t, b = C_Minimap.GetPOITextureCoords(i)
      if l then tex:SetTexCoord(l, r, t, b) end
    end
  else
    tex:SetTexture(icon or 134400); tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  end
end

-- Shift / Ctrl-click a bar: post it, the way Capping does - "ForeverBG: 0:42 - Farm (Horde)" to /say or the
-- battleground. B.CHANNELS = what the settings can pick.
B.CHANNELS = { "SAY", "INSTANCE_CHAT", "NONE" }
B.CHANNEL_NAME = { SAY = "/say", INSTANCE_CHAT = "battleground chat", NONE = "nothing" }
function B.message(bar)
  local left = bar.paused and "" or ns.mmss(bar.expire - GetTime())
  local side = bar.colorID == "alliance" and "Alliance" or bar.colorID == "horde" and "Horde" or nil
  if left == "" then return "ForeverBG: " .. bar.label .. (side and (" (" .. side .. ")") or "") end
  return string.format("ForeverBG: %s - %s%s", left, bar.label, side and (" (" .. side .. ")") or "")
end
local function report(bar, channel)
  if not ns.db.report or not channel or channel == "NONE" then return end
  local msg = B.message(bar)
  -- battleground chat outside a battleground group: raid, then party, else just you (party category 2 = the
  -- battleground group; LE_PARTY_CATEGORY_INSTANCE isn't defined on every client)
  if channel == "INSTANCE_CHAT" and not (IsInGroup and IsInGroup(2)) then
    channel = (IsInRaid and IsInRaid()) and "RAID" or (IsInGroup and IsInGroup(1)) and "PARTY" or nil
    if not channel then ns.say(msg .. "  (not in a group - only you see this)"); return end
  end
  -- Addon chat is locked on this client in battlegrounds (Capping's tracker, issue #189: "Blizzard restricted this" -
  -- its Shift/Ctrl-click does nothing on Forever). While locked, a direct send is blocked; handing the line to the
  -- chat box with its slash command is the one way that got the message out in game.
  if B.chatLocked() then
    local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    if open then
      B.viaChatBox = GetTime()
      open(B.SLASH[channel] .. msg)
      return
    end
  end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if send then send(msg, channel) end
end
B.SLASH = { INSTANCE_CHAT = "/i ", RAID = "/raid ", PARTY = "/p ", SAY = "/s " }
function B.chatLocked()
  local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  if not f then return false end
  local ok, locked = pcall(f)
  return ok and locked and true or false
end

local function newBar()
  local f = CreateFrame("Frame", nil, anchor)
  f:EnableMouse(true)
  f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0, 0, 0, 0.55)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.sb = CreateFrame("StatusBar", nil, f)
  f.sb:SetStatusBarTexture(TEXTURE)
  f.sb:SetMinMaxValues(0, 1)
  f.text = f.sb:CreateFontString(nil, "OVERLAY")
  f.time = f.sb:CreateFontString(nil, "OVERLAY")
  f.text:SetJustifyH("LEFT"); f.time:SetJustifyH("RIGHT")
  f:SetScript("OnMouseUp", function(s, button)   -- a mouse-up on a plain frame, like DBM's bars
    if button == "RightButton" then if ns.Options then ns.Options.open() end
    elseif button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() then report(s, ns.db.clickShift)
    elseif button == "LeftButton" and IsControlKeyDown and IsControlKeyDown() then report(s, ns.db.clickCtrl) end
  end)
  f:SetScript("OnEnter", function(s)
    if not GameTooltip then return end
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine(s.label)
    if ns.db.report then
      for _, m in ipairs({ { "Shift", ns.db.clickShift }, { "Ctrl", ns.db.clickCtrl } }) do
        if m[2] and m[2] ~= "NONE" then GameTooltip:AddLine(m[1] .. "-click: post to " .. B.CHANNEL_NAME[m[2]], 1, 1, 1) end
      end
    end
    GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return f
end

local function style(f)
  local d = ns.db
  f:SetSize(d.width, d.height)
  local h = d.height
  f.icon:ClearAllPoints(); f.sb:ClearAllPoints()
  if d.icons then
    f.icon:Show(); f.icon:SetSize(h, h); f.icon:SetPoint("LEFT")
    f.sb:SetPoint("TOPLEFT", h + 1, 0)
  else
    f.icon:Hide(); f.sb:SetPoint("TOPLEFT")
  end
  f.sb:SetPoint("BOTTOMRIGHT")
  f.text:SetFont(FONT, d.fontSize, "OUTLINE"); f.time:SetFont(FONT, d.fontSize, "OUTLINE")
  f.text:ClearAllPoints(); f.time:ClearAllPoints()
  f.time:SetPoint("RIGHT", -4, 0)
  f.text:SetPoint("LEFT", 4, 0); f.text:SetPoint("RIGHT", f.time, "LEFT", -4, 0)
  f.text:SetWordWrap(false)
end

-- start (or restart) a bar. key: unique id. opts: { max=, paused=, zone=true (cleared on leaving), keep=true (stays at 0) }
function B.start(key, label, duration, icon, color, opts)
  if not ns.db or not ns.db.bars then return end
  opts = opts or {}
  local bar = B.list[key]
  if not bar then
    bar = table.remove(B.pool) or newBar()
    B.list[key] = bar
  end
  style(bar)
  bar.key, bar.label, bar.colorID = key, label, color or "other"
  bar.zone, bar.keep, bar.warn, bar.warned = opts.zone, opts.keep, opts.warn, nil
  bar.duration = math.max(0.1, opts.max or duration)
  bar.expire = GetTime() + duration
  bar.paused = opts.paused
  bar.text:SetText(label)
  setIcon(bar.icon, icon)
  local r, g, b = B.color(bar.colorID)
  bar.sb:SetStatusBarColor(r, g, b, 1)
  bar:Show()
  B.layout(); B.paint(bar)
  return bar
end

function B.get(key) return B.list[key] end
function B.remaining(key) local b = B.list[key]; return b and math.max(0, b.expire - GetTime()) end

function B.stop(key)
  local bar = B.list[key]
  if not bar then return end
  B.list[key] = nil
  bar:Hide()
  table.insert(B.pool, bar)
  B.layout()
end
function B.stopWhere(fn)
  for k, b in pairs(B.list) do if fn(b) then B.stop(k) end end
end
function B.stopAll() B.stopWhere(function() return true end) end

function B.paint(bar)
  local left = bar.paused and bar.duration or math.max(0, bar.expire - GetTime())
  -- last seconds of a capture: switch to the warning color (still time to retake it before it turns)
  local warned = bar.warn and ns.db.capWarn and not bar.paused and left <= bar.warn or nil
  if warned ~= bar.warned then
    bar.warned = warned
    local r, g, b = B.color(warned and "warn" or bar.colorID)
    bar.sb:SetStatusBarColor(r, g, b, 1)
  end
  local frac = left / bar.duration
  if ns.db.fill then frac = 1 - frac end
  bar.sb:SetValue(math.min(1, math.max(0, frac)))
  bar.time:SetText(bar.paused and "" or ns.mmss(left))
end

function B.layout()
  local d = ns.db
  if not d then return end
  local arr = {}
  for _, b in pairs(B.list) do arr[#arr + 1] = b end
  table.sort(arr, function(a, b)
    local ra = a.paused and math.huge or a.expire
    local rb = b.paused and math.huge or b.expire
    if ra == rb then return a.label < b.label end
    return ra < rb
  end)
  for i, b in ipairs(arr) do
    b:ClearAllPoints()
    local off = (i - 1) * (d.height + d.spacing)
    if d.growUp then b:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2 + off)
    else b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2 - off) end
  end
end

local acc = 0
anchor:SetScript("OnUpdate", function(_, e)
  acc = acc + e
  if acc < 0.1 then return end
  acc = 0
  local now = GetTime()
  for k, b in pairs(B.list) do
    if not b.paused and b.expire <= now and not b.keep then B.stop(k) else B.paint(b) end
  end
end)

function B.applySettings()
  local d = ns.db
  if not d then return end
  anchor:SetScale(d.scale or 1)
  local lw = anchor.label.GetStringWidth and anchor.label:GetStringWidth()
  anchor:SetWidth(math.max(d.width, (type(lw) == "number" and lw or 0) + 16))
  if d.pos then anchor:ClearAllPoints(); anchor:SetPoint(d.pos[1], UIParent, d.pos[2], d.pos[3], d.pos[4]) end
  B.refreshAnchor()
  anchor:Show()
  for _, b in pairs(B.list) do
    style(b)
    local r, g, bb = B.color(b.colorID); b.sb:SetStatusBarColor(r, g, bb, 1)
    b.warned = nil; B.paint(b)
  end
  B.layout()
end

-- the drag handle only shows when it's useful: unlocked AND (in a battleground, testing, or settings open)
function B.refreshAnchor()
  local d = ns.db
  if not d then return end
  local show = not d.locked and (ns.current ~= nil or B.testing or (ns.Options and ns.Options.isOpen))
  anchor:EnableMouse(show and true or false)
  anchor.bg:SetShown(show and true or false); anchor.label:SetShown(show and true or false)
end

function B.test()
  B.testing = true
  B.refreshAnchor()
  if C_Timer then C_Timer.After(100, function() B.testing = false; B.refreshAnchor() end) end
  B.start("test:queue", "Arathi Basin (queue)", 95, 133282, "queue")
  B.start("test:other", "Battle begins", 60, 618859, "other")
  B.start("test:alliance", "Stables", 42, "poi:37", "alliance")
  B.start("test:horde", "Lumber Mill", 25, "poi:24", "horde")
end
