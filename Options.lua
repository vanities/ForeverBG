-- Forever BG: settings window (/fbg) + an entry in the game's AddOns settings that opens it.
-- Look: game portrait window, sidebar with icons on the left (gold bar = selected), a header with the page title and
-- the bonus week, and the page body made of cards (flat panels with a 1px warm border).
local _, ns = ...
ns = ns or ForeverBG
local O = {}
ns.Options = O

local function hasTemplate(name)
  return C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo(name) ~= nil
end

local function applyAll()
  if ns.Minimap then ns.Minimap.apply() end
  if ns.Bars then ns.Bars.applySettings() end
  if ns.Panel then ns.Panel.applySettings() end
end

-- ------------------------------------------------------------------ look
local COL = { gold = { 1, 0.82, 0 }, text = { 0.9, 0.88, 0.82 }, muted = { 0.62, 0.6, 0.56 },
              panel = { 0, 0, 0, 0.42 }, side = { 0, 0, 0, 0.35 }, border = { 0.29, 0.27, 0.24, 1 },
              raised = { 0.17, 0.17, 0.17, 1 }, line = { 0.29, 0.27, 0.24, 1 }, track = { 0.12, 0.12, 0.12, 1 } }
O.COL = COL
local W, H = 800, 600
local SIDE_W, HEAD_H = 168, 64
local BODY_W = W - SIDE_W - 28          -- body inner width
local CARD_W = math.floor((BODY_W - 12) / 2)
O.COL_W = CARD_W - 24                    -- what a control may use inside a card

local function bgTex(f, c, layer)
  local t = f:CreateTexture(nil, layer or "BACKGROUND"); t:SetAllPoints(); t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return t
end
local function box(parent, c)            -- flat panel with a 1px warm border
  local b = CreateFrame("Frame", nil, parent)
  bgTex(b, COL.border, "BACKGROUND")
  local inner = b:CreateTexture(nil, "BORDER"); inner:SetPoint("TOPLEFT", 1, -1); inner:SetPoint("BOTTOMRIGHT", -1, 1)
  c = c or COL.panel; inner:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return b
end
local function line(parent, y, x1, x2)
  local t = parent:CreateTexture(nil, "ARTWORK"); t:SetHeight(1)
  t:SetPoint("TOPLEFT", x1 or 12, y); t:SetPoint("TOPRIGHT", -(x2 or 12), y)
  t:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
  return t
end
local function icon(parent, path, size)
  local t = parent:CreateTexture(nil, "ARTWORK"); t:SetSize(size, size); t:SetTexture(path)
  if t.SetTexCoord then t:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  return t
end
local function muted(fs) fs:SetTextColor(COL.muted[1], COL.muted[2], COL.muted[3]); return fs end
O.kit = { box = box, line = line, icon = icon, bgTex = bgTex }

-- ------------------------------------------------------------------ what is on each page
-- { kind, key, label, ... }. "tab" = a page (title, icon, subtitle); "head" starts a card; "col" = right-hand column.
O.LAYOUT = {
  { "tab", "Bars", "Interface\\Icons\\INV_Misc_PocketWatch_01", "How the timer bars look and what clicking them does" },
  { "head", "Timer bars" },
  { "check", "bars", "Show timer bars" },
  { "check", "locked", "Lock bars (hide the drag handle)" },
  { "check", "growUp", "Stack upwards" },
  { "check", "icons", "Show icons" },
  { "check", "fill", "Fill up instead of draining" },
  { "head", "Clicking a bar" },
  { "check", "report", "Shift / Ctrl-click posts its time" },
  { "cycle", "clickShift", "Shift-click" },
  { "cycle", "clickCtrl", "Ctrl-click" },
  { "col" },
  { "head", "Size" },
  { "slider", "width", "Width", 120, 500, 10 },
  { "slider", "height", "Height", 12, 40, 1 },
  { "slider", "fontSize", "Font size", 8, 20, 1 },
  { "slider", "spacing", "Gap between bars", 0, 10, 1 },
  { "slider", "scale", "Scale", 0.5, 2, 0.05 },
  { "head", "Colors" },
  { "colors" },

  { "tab", "Timers", "Interface\\Icons\\Spell_Nature_TimeStop", "Which timers you get, from the queue to the last flag" },
  { "head", "Queue and start" },
  { "check", "queue", "Queue wait and time left to enter" },
  { "check", "queueSoundMaster", "Queue pop sound even with sound off" },
  { "check", "start", "Battle begins countdown" },
  { "head", "Objectives" },
  { "check", "caps", "Base, tower and graveyard captures" },
  { "check", "capWarn", "Recolor captures in their last 10 s" },
  { "check", "flag", "Flag respawn (WSG, Darkspear Islands)" },
  { "check", "flagDrop", "Dropped flag returns (WSG, 10 s)" },
  { "check", "avbuff", "Alterac Valley general buffs at 20:00" },
  { "check", "estimate", "Final score" },
  { "col" },
  { "head", "Resurrection" },
  { "check", "rez", "Your spirit healer wave" },
  { "check", "rezWaves", "Rez waves at each graveyard" },
  { "note", "Warsong Gulch: one bar, both sides rez together" },
  { "check", "bodyRez", "Body rez wait and res offers" },

  { "tab", "Panel", "Interface\\Icons\\INV_Misc_Note_02", "The win-math panel under the score, alerts and reputation" },
  { "head", "Win math panel" },
  { "check", "panel", "Show the panel (\"hold 3 bases to win\")" },
  { "check", "panelLocked", "Lock the panel" },
  { "check", "clock", "Match clock in the corner" },
  { "check", "repPanel", "Wins left to exalted on the panel" },
  { "slider", "panelScale", "Panel scale", 0.5, 2, 0.05 },
  { "head", "Minimap" },
  { "check", "minimap", "Minimap button" },
  { "col" },
  { "head", "Alerts" },
  { "check", "alerts", "Raid warning when the game flips" },
  { "check", "sounds", "Play a sound with it" },
  { "head", "Reputation" },
  { "check", "repReport", "After each game: rep gained, games left" },
  { "cycle", "legacyRep", "Legacy talent", { "auto", "on", "off" }, {
      auto = function()
        local _, how = ns.RepTrack.legacy()
        local pct = ns.RepTrack.legacyPct
        return how == "detected" and ("auto: +" .. pct .. "%") or how == "none" and "auto: none" or "auto: unreadable"
      end,
      on = "on (+10%)", off = "off" } },
  { "note", "+10% rep. Scales assumed numbers only; your own games already include it." },

  { "tab", "Stats", "Interface\\Icons\\Spell_Holy_ChampionsBond", "Your record and how far each reputation is from exalted" },
  { "stats" },

  { "tab", "Calculator", "Interface\\Icons\\INV_Misc_Coin_02", "Plan the grind: change any number and see the date" },
  { "calc" },
}

-- ------------------------------------------------------------------ controls
local function note(parent, text)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); fs:SetText(text)
  if fs.SetWidth then fs:SetWidth(O.COL_W - 28); fs:SetJustifyH("LEFT") end
  fs.indent = 28
  return fs, 26
end

local function check(parent, key, label)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  local fs = (type(cb.Text) == "table" and cb.Text) or (type(cb.text) == "table" and cb.text)
          or cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:ClearAllPoints(); fs:SetPoint("LEFT", cb, "RIGHT", 2, 0); fs:SetFontObject("GameFontHighlight"); fs:SetText(label)
  if fs.SetWidth then fs:SetWidth(O.COL_W - 30); fs:SetJustifyH("LEFT"); if fs.SetWordWrap then fs:SetWordWrap(false) end end
  cb:SetScript("OnClick", function(s) ns.db[key] = s:GetChecked() and true or false; applyAll() end)
  cb.refresh = function() cb:SetChecked(ns.db[key] and true or false) end
  return cb, 26
end

-- label on the left, value on the right in gold, a dark track with a gold fill up to the thumb
local function slider(parent, key, label, lo, hi, step)
  local holder = CreateFrame("Frame", nil, parent)
  local w = O.COL_W
  holder:SetSize(w, 40)
  holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); holder.label:SetPoint("TOPLEFT", 4, 0)
  holder.label:SetText(label)
  holder.value = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal"); holder.value:SetPoint("TOPRIGHT", -4, 0)
  local s = CreateFrame("Slider", nil, holder)
  local TW = w - 8
  s:SetOrientation("HORIZONTAL"); s:SetSize(TW, 16); s:SetPoint("TOPLEFT", 4, -18)
  local track = s:CreateTexture(nil, "BACKGROUND"); track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(6)
  track:SetColorTexture(COL.track[1], COL.track[2], COL.track[3], 1)
  local edge = s:CreateTexture(nil, "BACKGROUND", nil, -1); edge:SetPoint("TOPLEFT", track, -1, 1); edge:SetPoint("BOTTOMRIGHT", track, 1, -1)
  edge:SetColorTexture(COL.border[1], COL.border[2], COL.border[3], 1)
  local fill = s:CreateTexture(nil, "BORDER"); fill:SetPoint("LEFT", track, "LEFT"); fill:SetHeight(6)
  fill:SetColorTexture(COL.gold[1] * 0.8, COL.gold[2] * 0.7, 0, 0.9)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  s:SetMinMaxValues(lo, hi); s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d) self:SetValue(math.min(hi, math.max(lo, (self:GetValue() or lo) + d * step))) end)
  local function show(v)
    holder.value:SetText(step < 1 and string.format("%.2f", v) or tostring(math.floor(v + 0.5)))
    fill:SetWidth(math.max(1, (v - lo) / (hi - lo) * TW))
  end
  s:SetScript("OnValueChanged", function(_, v)
    if holder.loading then return end
    v = math.floor(v / step + 0.5) * step
    ns.db[key] = v; show(v); applyAll()
  end)
  holder.slider = s
  holder.refresh = function()
    holder.loading = true; s:SetValue(ns.db[key]); holder.loading = false; show(ns.db[key])
  end
  return holder, 44
end

local function pickColor(id, swatch)
  local c = ns.db.colors[id]
  local old = { c[1], c[2], c[3] }
  local function set(r, g, b) c[1], c[2], c[3] = r, g, b; swatch.tex:SetColorTexture(r, g, b, 1); applyAll() end
  local CPF = ColorPickerFrame
  if not CPF then return end
  if CPF.SetupColorPickerAndShow then
    CPF:SetupColorPickerAndShow({
      r = c[1], g = c[2], b = c[3], hasOpacity = false,
      swatchFunc = function() set(CPF:GetColorRGB()) end,
      cancelFunc = function() set(old[1], old[2], old[3]) end,
    })
  else
    CPF.func = function() set(CPF:GetColorRGB()) end
    CPF.cancelFunc = function() set(old[1], old[2], old[3]) end
    CPF.hasOpacity = false
    CPF:SetColorRGB(c[1], c[2], c[3]); CPF:Hide(); CPF:Show()
  end
end

-- a setting with a few values: label on the left, a button on the right that steps through them
local function cycle(parent, key, label, list, names)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(O.COL_W, 26)
  local t = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("LEFT", 4, 0); t:SetText(label)
  local b = CreateFrame("Button", nil, holder, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
  b:SetSize(140, 22); b:SetPoint("RIGHT", -2, 0)
  list, names = list or ns.Bars.CHANNELS, names or ns.Bars.CHANNEL_NAME
  holder.refresh = function()
    local v = ns.db[key]
    local n = names[v]
    if type(n) == "function" then n = n() end
    if b.SetText then b:SetText(n or tostring(v)) end
  end
  b:SetScript("OnClick", function()
    local cur = 1
    for i, v in ipairs(list) do if v == ns.db[key] then cur = i end end
    ns.db[key] = list[cur % #list + 1]
    holder.refresh()
    if O.frame and O.frame.stats and O.frame.stats.refresh then pcall(O.frame.stats.refresh) end
  end)
  holder.button = b
  return holder, 30
end

local function colors(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(O.COL_W, 70)
  local sw = {}
  local LABEL = { warn = "Last 10 s" }
  for i, id in ipairs({ "alliance", "horde", "queue", "other", "warn" }) do
    local b = CreateFrame("Button", nil, holder)
    b:SetSize(18, 18); b:SetPoint("TOPLEFT", 4 + ((i - 1) % 2) * 120, -2 - math.floor((i - 1) / 2) * 22)
    local edge = bgTex(b, COL.border)
    b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetPoint("TOPLEFT", 1, -1); b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("LEFT", b, "RIGHT", 6, 0)
    t:SetText(LABEL[id] or (id:sub(1, 1):upper() .. id:sub(2)))
    b:SetScript("OnClick", function(s) pickColor(id, s) end)
    sw[id] = b
  end
  holder.refresh = function() for id, b in pairs(sw) do local c = ns.db.colors[id]; b.tex:SetColorTexture(c[1], c[2], c[3], 1) end end
  return holder, 72
end

-- ------------------------------------------------------------------ Stats page
local BG_ICON = {
  ["Warsong Gulch"] = "Interface\\Icons\\INV_Misc_Rune_07",
  ["Darkspear Islands"] = "Interface\\Icons\\INV_Misc_Head_Troll_01",
  ["Arathi Basin"] = "Interface\\Icons\\INV_Jewelry_Amulet_07",
  ["Alterac Valley"] = "Interface\\Icons\\INV_Jewelry_Necklace_21",
}
local function bar(parent, w, h)
  local holder = box(parent, { COL.track[1], COL.track[2], COL.track[3], 1 })
  holder:SetSize(w, h)
  local b = CreateFrame("StatusBar", nil, holder)
  b:SetPoint("TOPLEFT", 1, -1); b:SetPoint("BOTTOMRIGHT", -1, 1)
  if b.SetStatusBarTexture then b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
  b:SetMinMaxValues(0, 1)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.text:SetPoint("CENTER", 0, 0)
  holder.bar = b
  return holder
end

local function stats(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(BODY_W, H - HEAD_H - 40)
  local rows = {}
  local ROW_H, GAP = 104, 8
  for i, bg in ipairs(ns.RepTrack and ns.RepTrack.ORDER or {}) do
    local c = box(holder, COL.panel)
    c:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + GAP)); c:SetSize(BODY_W, ROW_H)
    local r = { card = c }
    r.icon = icon(c, BG_ICON[bg], 36); r.icon:SetPoint("TOPLEFT", 12, -12)
    r.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal"); r.title:SetPoint("TOPLEFT", 58, -12)
    r.sub = muted(c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); r.sub:SetPoint("TOPLEFT", 58, -30)
    -- the big number on the right
    r.big = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge"); r.big:SetPoint("TOPRIGHT", -14, -10)
    r.bigSub = muted(c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); r.bigSub:SetPoint("TOPRIGHT", -14, -36)
    r.bar = bar(c, BODY_W - 24, 16); r.bar:SetPoint("TOPLEFT", 12, -54)
    r.lines = {}
    for k = 1, 2 do
      local fs = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("TOPLEFT", 12, -76 - (k - 1) * 14)
      if fs.SetWidth then fs:SetWidth(BODY_W - 24); fs:SetJustifyH("LEFT"); if fs.SetWordWrap then fs:SetWordWrap(false) end end
      r.lines[k] = fs
    end
    rows[bg] = r
  end
  holder.rows = rows
  holder.refresh = function()
    local RT = ns.RepTrack
    if not RT then return end
    for bg, r in pairs(rows) do
      local d = RT.summary(bg)
      r.title:SetText(d.name and (d.name .. "  |cff9e998f" .. bg .. "|r") or bg)
      r.sub:SetText(d.week or "")
      -- big number: wins left now (or Exalted)
      local s = RT.standing(RT.faction(bg))
      local big, bigSub = "", ""
      if d.exalted then big, bigSub = "|cff33ccffExalted|r", ""
      elseif s then
        local bonus = RT.weekBG(0) == bg
        local w = RT.rates(bg, bonus)
        local per = w and (w + RT.turnin(bg).perWin)
        local g = per and per > 0 and math.ceil(RT.toEarn(bg, s) / per)
        if g then big, bigSub = tostring(g), "wins to exalted" .. (bonus and " (bonus week)" or "") end
      end
      r.big:SetText(big); r.bigSub:SetText(bigSub)
      local reaction = s and select(4, RT.standing(RT.faction(bg))).reaction
      local fc = (FACTION_BAR_COLORS and reaction and FACTION_BAR_COLORS[reaction]) or { r = 0.2, g = 0.75, b = 0.3 }
      if d.exalted then fc = { r = 0.2, g = 0.8, b = 1 } end
      if r.bar.bar.SetStatusBarColor then r.bar.bar:SetStatusBarColor(fc.r, fc.g, fc.b) end
      r.bar.bar:SetValue(d.progress or 0)
      r.bar.bar.text:SetText(d.barText or (s and "" or "no reputation yet"))
      r.lines[1]:SetText(d.record .. "     " .. (d.rates or ""))
      r.lines[2]:SetText((d.left ~= "" and d.left or "") .. ((d.marks ~= "" and d.left ~= "") and "     " or "") .. (d.marks or ""))
      r.line1, r.line2 = r.lines[1]:GetText(), r.lines[2]:GetText()
    end
  end
  return holder, H
end

-- ------------------------------------------------------------------ Calculator page
local function calc(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(BODY_W, H - HEAD_H - 40)
  local RT = ns.RepTrack
  holder.bg = RT and RT.weekBG(0) or "Warsong Gulch"
  local boxes = {}
  holder.boxes = boxes
  local function num(n) n = math.floor((n or 0) + 0.5); return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
  local function setField(k, v)
    ns.db.calc = ns.db.calc or {}
    ns.db.calc[holder.bg] = ns.db.calc[holder.bg] or {}
    ns.db.calc[holder.bg][k] = v
  end

  -- left card: inputs
  local L = box(holder, COL.panel); L:SetPoint("TOPLEFT", 0, 0); L:SetSize(CARD_W, H - HEAD_H - 40)
  local pickIcon = icon(L, BG_ICON[holder.bg], 28); pickIcon:SetPoint("TOPLEFT", 12, -12)
  local pick = CreateFrame("Button", nil, L, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
  pick:SetSize(CARD_W - 64, 24); pick:SetPoint("TOPLEFT", 48, -14)
  line(L, -50)
  local y = -60
  local BX1, BX2 = CARD_W - 150, CARD_W - 76
  local cols = muted(L:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); cols:SetPoint("TOPLEFT", BX1 - 2, y)
  cols:SetText("bonus          normal")
  y = y - 16
  local function row(label, keys)
    local l = L:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); l:SetPoint("TOPLEFT", 12, y - 4); l:SetText(label)
    for n, k in ipairs(keys) do
      local e = CreateFrame("EditBox", nil, L, hasTemplate("InputBoxTemplate") and "InputBoxTemplate" or nil)
      e:SetSize(60, 20); e:SetPoint("TOPLEFT", (#keys == 2 and (n == 1 and BX1 or BX2) or BX2), y)
      if e.SetAutoFocus then e:SetAutoFocus(false) end
      if e.SetJustifyH then e:SetJustifyH("RIGHT") end
      local function commit(self)
        local v = tonumber((self:GetText() or ""):gsub(",", ""), 10)
        if v then setField(k, v) end
        if self.ClearFocus then self:ClearFocus() end
        holder.refresh()
      end
      e:SetScript("OnEnterPressed", commit)
      e:SetScript("OnEditFocusLost", commit)
      e:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end; holder.refresh() end)
      boxes[k] = e
    end
    y = y - 26
  end
  row("Rep per win", { "winB", "winN" })
  row("Rep per loss", { "lossB", "lossN" })
  line(L, y - 2); y = y - 12
  row("Rep to exalted", { "left" })
  row("Marks you hold", { "marks" })
  row("Win rate %", { "wrPct" })
  row("Games a day", { "perDay" })
  line(L, y - 2); y = y - 12
  row("Turn-in: wins", { "every" })
  row("Turn-in: rep", { "turnRep" })
  local weeklyL = L:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); weeklyL:SetPoint("TOPLEFT", 12, y - 4); weeklyL:SetText("Turn-in repeats")
  local weekly = CreateFrame("Button", nil, L, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
  weekly:SetSize(134, 22); weekly:SetPoint("TOPLEFT", BX1 - 2, y)
  weekly:SetScript("OnClick", function()
    local i = RT.calcInputs(holder.bg)
    setField("weekly", not i.weekly); holder.refresh()
  end)
  y = y - 34
  local reset = CreateFrame("Button", nil, L, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
  reset:SetSize(CARD_W - 24, 22); reset:SetPoint("TOPLEFT", 12, y)
  if reset.SetText then reset:SetText("Use my numbers") end
  reset:SetScript("OnClick", function() if ns.db.calc then ns.db.calc[holder.bg] = nil end; holder.refresh() end)
  local src = muted(L:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); src:SetPoint("TOPLEFT", 12, y - 30)
  if src.SetWidth then src:SetWidth(CARD_W - 24); src:SetJustifyH("LEFT") end

  -- right card: the answer
  local R = box(holder, COL.panel); R:SetPoint("TOPLEFT", CARD_W + 12, 0); R:SetSize(CARD_W, H - HEAD_H - 40)
  local rh = R:CreateFontString(nil, "OVERLAY", "GameFontNormal"); rh:SetPoint("TOPLEFT", 14, -14); rh:SetText("Exalted in")
  local big = R:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge"); big:SetPoint("TOPLEFT", 14, -36)
  local when = muted(R:CreateFontString(nil, "OVERLAY", "GameFontHighlight")); when:SetPoint("TOPLEFT", 14, -66)
  line(R, -88)
  local res = {}
  for k = 1, 9 do
    local fs = R:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 14, -100 - (k - 1) * 22)
    if fs.SetWidth then fs:SetWidth(CARD_W - 28); fs:SetJustifyH("LEFT") end
    res[k] = fs
  end
  holder.res, holder.big, holder.when = res, big, when

  pick:SetScript("OnClick", function()
    local order = RT.ORDER
    local cur = 1
    for i, b in ipairs(order) do if b == holder.bg then cur = i end end
    holder.bg = order[cur % #order + 1]
    holder.refresh()
  end)

  holder.refresh = function()
    if not RT then return end
    local r, i = RT.calcFor(holder.bg)
    if pick.SetText then pick:SetText(holder.bg .. "   >") end
    pickIcon:SetTexture(BG_ICON[holder.bg])
    for k, e in pairs(boxes) do
      local v = i[k]
      e:SetText(k == "left" and num(v) or tostring(math.floor(v * 10 + 0.5) / 10))
      if e.SetTextColor then if i.auto[k] then e:SetTextColor(0.75, 0.75, 0.75) else e:SetTextColor(1, 0.82, 0) end end
    end
    if weekly.SetText then weekly:SetText(i.weekly and "once a week" or "every time") end
    local how = select(5, RT.rates(holder.bg, RT.weekBG(0) == holder.bg))
    src:SetText("Grey = your numbers (" .. (how or "none yet") .. "), gold = your edits. A mark is worth +" .. (math.floor(i.perMark * 10 + 0.5) / 10) .. " rep.")
    local nextB = RT.nextBonus(holder.bg)
    for k = 1, #res do res[k]:SetText("") end
    if i.left <= 0 then big:SetText("|cff33ccffDone|r"); when:SetText("already exalted"); return end
    if i.left - i.marksRep <= 0 then big:SetText("|cff33ff33Turn in your marks|r"); when:SetText(string.format("%d marks = +%s rep: enough", i.marks, num(i.marksRep))); return end
    if r.reached then
      big:SetText(string.format("|cff33ff33%d day%s|r", r.days, r.days == 1 and "" or "s"))
      when:SetText(date and date("%A, %B %d", (time and time() or 0) + r.days * 86400) or "")
    else
      big:SetText("|cffff4444> 2 years|r"); when:SetText("at these numbers")
    end
    res[1]:SetText(string.format("|cffffd100%s|r games, about |cffffd100%s|r wins", num(r.games), num(r.wins)))
    res[2]:SetText(string.format("|cff9e998fat %d%% wins, %d games a day|r", i.wrPct, i.perDay))
    res[3]:SetText(nextB == 0 and "|cff33ff33Bonus week now|r for this one" or nextB and string.format("Bonus week in %d week%s", nextB, nextB == 1 and "" or "s") or "|cff9e998fNo bonus week for this one|r")
    res[4]:SetText("If you won every game:")
    res[5]:SetText(string.format("   |cffffd100%s|r wins in bonus weeks", r.allWinsBonus and num(r.allWinsBonus) or "?"))
    res[6]:SetText(string.format("   |cffffd100%s|r wins in normal weeks", r.allWinsNormal and num(r.allWinsNormal) or "?"))
    res[8]:SetText(string.format("Rep from |cffffd100+%s|r games, |cffffd100+%s|r turn-ins", num(r.fromGames), num(r.fromTurnins)))
    res[9]:SetText(string.format("   and |cffffd100+%s|r from the %d marks you hold", num(r.fromMarks), i.marks))
    res[7]:SetText(i.weekly and string.format("|cff9e998fTurn-in: +%d once a week after %d wins|r", i.turnRep, i.every)
                   or string.format("|cff9e998fTurn-in: +%d every %d wins (+%s a win)|r", i.turnRep, i.every, num(i.every > 0 and i.turnRep / i.every or 0)))
  end
  return holder, H
end

-- ------------------------------------------------------------------ sidebar entry
local function navButton(parent, text, iconPath)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(SIDE_W - 16, 32)
  b.hover = b:CreateTexture(nil, "BACKGROUND"); b.hover:SetAllPoints(); b.hover:SetColorTexture(1, 1, 1, 0.06); b.hover:Hide()
  b.sel = b:CreateTexture(nil, "BORDER"); b.sel:SetAllPoints(); b.sel:SetColorTexture(1, 0.82, 0, 0.10); b.sel:Hide()
  b.bar = b:CreateTexture(nil, "ARTWORK"); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(3)
  b.bar:SetColorTexture(COL.gold[1], COL.gold[2], COL.gold[3], 1); b.bar:Hide()
  b.icon = icon(b, iconPath, 22); b.icon:SetPoint("LEFT", 10, 0)
  b.fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); b.fs:SetPoint("LEFT", 40, 0); b.fs:SetText(text)
  b:SetScript("OnEnter", function(s) s.hover:Show() end)
  b:SetScript("OnLeave", function(s) s.hover:Hide() end)
  function b:SetOn(on)
    self.sel:SetShown(on); self.bar:SetShown(on)
    if self.icon.SetDesaturated then self.icon:SetDesaturated(not on) end
    if on then self.fs:SetTextColor(COL.gold[1], COL.gold[2], COL.gold[3]) else self.fs:SetTextColor(COL.text[1], COL.text[2], COL.text[3]) end
  end
  return b
end

-- ------------------------------------------------------------------ window
function O.build()
  if O.frame then return O.frame end
  local f
  if hasTemplate("PortraitFrameTemplate") then
    f = CreateFrame("Frame", "ForeverBGOptions", UIParent, "PortraitFrameTemplate")
    if f.SetTitle then f:SetTitle("Forever BG") end
    if f.SetPortraitToAsset then f:SetPortraitToAsset("Interface\\Icons\\INV_BannerPVP_01") end
  else
    f = CreateFrame("Frame", "ForeverBGOptions", UIParent)
    bgTex(f, { 0.06, 0.06, 0.06, 0.96 })
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOP", 0, -6); t:SetText("Forever BG")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT")
  end
  f:SetSize(W, H); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.controls, f.pages, f.tabs = {}, {}, {}

  -- sidebar
  local side = box(f, COL.side)
  side:SetPoint("TOPLEFT", 8, -60); side:SetPoint("BOTTOMLEFT", 8, 8); side:SetWidth(SIDE_W)
  local brand = side:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); brand:SetPoint("TOPLEFT", 12, -12); brand:SetText("Forever BG")
  local ver = muted(side:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); ver:SetPoint("TOPLEFT", 12, -32)
  ver:SetText(tostring(ns.version or ""))
  line(side, -50, 8, 8)

  -- header (title, subtitle, bonus-week badge) and body
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", SIDE_W + 20, -60); head:SetPoint("TOPRIGHT", -12, -60); head:SetHeight(HEAD_H - 16)
  f.title = head:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 0, -4)
  f.subtitle = muted(head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); f.subtitle:SetPoint("TOPLEFT", 0, -26)
  local badge = box(head, { 0.1, 0.18, 0.08, 0.9 }); badge:SetSize(210, 26); badge:SetPoint("TOPRIGHT", 0, -2)
  local dot = badge:CreateTexture(nil, "ARTWORK"); dot:SetSize(8, 8); dot:SetPoint("LEFT", 10, 0); dot:SetColorTexture(0.3, 0.9, 0.3, 1)
  f.badge = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.badge:SetPoint("LEFT", 24, 0); f.badge:SetPoint("RIGHT", -8, 0)
  f.badge:SetJustifyH("LEFT")
  line(f, -60 - HEAD_H + 6, SIDE_W + 20, 12)

  local page, card, x, y, cardTop
  local function closeCard()
    if card then card:SetHeight(cardTop - y + 6); y = y - 10 end
    card = nil
  end
  for _, c in ipairs(O.LAYOUT) do
    local kind = c[1]
    if kind == "tab" then
      closeCard()
      page = CreateFrame("Frame", nil, f)
      page:SetPoint("TOPLEFT", SIDE_W + 20, -60 - HEAD_H); page:SetPoint("BOTTOMRIGHT", -12, 12); page:Hide()
      page.title, page.icon, page.subtitle = c[2], c[3], c[4]
      f.pages[#f.pages + 1] = page
      x, y = 0, 0
    elseif kind == "col" then closeCard(); x, y = CARD_W + 12, 0
    elseif kind == "head" then
      closeCard()
      card = box(page, COL.panel); card:SetPoint("TOPLEFT", x, y); card:SetWidth(CARD_W)
      local h = card:CreateFontString(nil, "OVERLAY", "GameFontNormal"); h:SetPoint("TOPLEFT", 12, -10); h:SetText(c[2])
      line(card, -28)
      cardTop = y; y = y - 36
    else
      local parent = card or page
      local w, dy
      if kind == "check" then w, dy = check(parent, c[2], c[3])
      elseif kind == "slider" then w, dy = slider(parent, c[2], c[3], c[4], c[5], c[6])
      elseif kind == "cycle" then w, dy = cycle(parent, c[2], c[3], c[4], c[5])
      elseif kind == "colors" then w, dy = colors(parent)
      elseif kind == "note" then w, dy = note(parent, c[2])
      elseif kind == "stats" then w, dy = stats(page); f.stats = w
      elseif kind == "calc" then w, dy = calc(page); f.calc = w end
      if card then w:SetPoint("TOPLEFT", 12 + (w.indent or 0), y - cardTop) else w:SetPoint("TOPLEFT", x, y) end
      y = y - dy
      if w.refresh then f.controls[#f.controls + 1] = w end
      if c[2] and kind ~= "note" then f.controls[c[2]] = w end
    end
  end
  closeCard()

  -- sidebar entries
  function f.select(i)
    for k, p in ipairs(f.pages) do p:SetShown(k == i) end
    for k, t in ipairs(f.tabs) do t:SetOn(k == i) end
    f.current = i
    ns.db.optionsTab = i
    local p = f.pages[i]
    f.title:SetText(p.title); f.subtitle:SetText(p.subtitle or "")
    if p.title == "Stats" and f.stats then f.stats.refresh() end
    if p.title == "Calculator" and f.calc then f.calc.refresh() end
  end
  for i, p in ipairs(f.pages) do
    local t = navButton(side, p.title, p.icon)
    t:SetPoint("TOPLEFT", 8, -58 - (i - 1) * 36)
    t:SetScript("OnClick", function() f.select(i) end)
    f.tabs[i] = t
  end

  -- sidebar footer: test / reset
  local function sideButton(text, yoff, fn)
    local b = CreateFrame("Button", nil, side, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
    b:SetSize(SIDE_W - 20, 24); b:SetPoint("BOTTOMLEFT", 10, yoff)
    if b.SetText then b:SetText(text) end
    b:SetScript("OnClick", fn)
    return b
  end
  sideButton("Reset all", 10, function() SlashCmdList.FOREVERBG("reset"); O.refresh() end)
  sideButton("Test bars", 38, function() SlashCmdList.FOREVERBG("test") end)
  local hint = muted(side:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")); hint:SetPoint("BOTTOMLEFT", 12, 70)
  hint:SetText("/fbg rep · lock · unlock")

  f:SetScript("OnShow", function()
    O.isOpen = true; O.refresh()
    if ns.RepTrack then
      local b = ns.RepTrack.weekBG(0)
      f.badge:SetText("Bonus week: |cff33ff33" .. b .. "|r")
    end
    local i = f.current or ns.db.optionsTab or 1
    f.select(f.pages[i] and i or 1)
    if ns.Bars then ns.Bars.refreshAnchor() end
  end)
  f:SetScript("OnHide", function() O.isOpen = false; if ns.Bars then ns.Bars.refreshAnchor() end end)
  if UISpecialFrames then table.insert(UISpecialFrames, "ForeverBGOptions") end
  f:Hide()
  O.frame = f
  return f
end

function O.refresh()
  if not O.frame then return end
  for _, w in ipairs(O.frame.controls) do if w.refresh then w.refresh() end end
end

function O.open()
  local f = O.build()
  if f:IsShown() then f:Hide() else f:Show() end
end

-- a small page in Options > AddOns with a button that opens the full window
function O.register()
  if O.registered then return end
  O.registered = true
  local page = CreateFrame("Frame")
  page.name = "Forever BG"
  local t = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("TOPLEFT", 16, -16); t:SetText("Forever BG")
  local b = CreateFrame("Button", nil, page, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
  b:SetSize(180, 26); b:SetPoint("TOPLEFT", 16, -50)
  if b.SetText then b:SetText("Open settings (/fbg)") end
  b:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel.Hide then SettingsPanel:Hide() end
    O.build():Show()
  end)
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, page, "Forever BG")
    if ok and cat then pcall(Settings.RegisterAddOnCategory, cat) end
  elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, page)
  end
end
