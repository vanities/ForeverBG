-- Forever BG: settings window (/fbg) + an entry in the game's AddOns settings that opens it
local _, ns = ...
ns = ns or ForeverBG
local O = {}
ns.Options = O

local function hasTemplate(name)
  return C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo(name) ~= nil
end

local function applyAll()
  if ns.Bars then ns.Bars.applySettings() end
  if ns.Panel then ns.Panel.applySettings() end
end

-- every control: { kind, key, label, (min, max, step) }. "tab" starts a tab, "col" its right-hand column.
O.LAYOUT = {
  { "tab", "Bars" },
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
  { "colors" },

  { "tab", "Timers" },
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

  { "tab", "Panel" },
  { "head", "Win math panel" },
  { "check", "panel", "Show the panel (\"hold 3 bases to win\")" },
  { "check", "panelLocked", "Lock the panel" },
  { "check", "clock", "Match clock in the corner" },
  { "slider", "panelScale", "Panel scale", 0.5, 2, 0.05 },
  { "col" },
  { "head", "Alerts" },
  { "check", "alerts", "Raid warning when the game flips" },
  { "check", "sounds", "Play a sound with it" },
  { "head", "Reputation" },
  { "check", "repReport", "After each game: rep gained, games left" },

  { "tab", "Stats" },
  { "stats" },
}

O.COL_W = 270
local function note(parent, text)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); fs:SetText(text)
  if fs.SetWidth then fs:SetWidth(O.COL_W - 30); fs:SetJustifyH("LEFT") end
  return fs, 16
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

local function slider(parent, key, label, lo, hi, step)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(O.COL_W, 36)
  holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); holder.label:SetPoint("TOPLEFT", 4, 0)
  local s = CreateFrame("Slider", nil, holder)
  s:SetOrientation("HORIZONTAL"); s:SetSize(O.COL_W - 40, 14); s:SetPoint("TOPLEFT", 4, -16)
  local track = s:CreateTexture(nil, "BACKGROUND"); track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
  track:SetColorTexture(0.3, 0.3, 0.3, 1)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  s:SetMinMaxValues(lo, hi); s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d) self:SetValue(math.min(hi, math.max(lo, (self:GetValue() or lo) + d * step))) end)
  local function show(v)
    local txt = step < 1 and string.format("%.2f", v) or tostring(math.floor(v + 0.5))
    holder.label:SetText(label .. ":  |cffffffff" .. txt .. "|r")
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
  return holder, 40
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

-- a setting with a few values: a button that steps through them
local function cycle(parent, key, label)
  local b = CreateFrame("Button", nil, parent, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
  b:SetSize(150, 22)
  local t = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("LEFT", b, "RIGHT", 8, 0); t:SetText(label)
  b.indent = 28
  local list = ns.Bars.CHANNELS
  b.refresh = function()
    local v = ns.db[key]
    if b.SetText then b:SetText(ns.Bars.CHANNEL_NAME[v] or tostring(v)) end
  end
  b:SetScript("OnClick", function()
    local cur = 1
    for i, v in ipairs(list) do if v == ns.db[key] then cur = i end end
    ns.db[key] = list[cur % #list + 1]
    b.refresh()
  end)
  return b, 28
end

local function colors(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(O.COL_W, 90)
  local h = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); h:SetPoint("TOPLEFT", 4, 0); h:SetText("Colors (click to change)")
  local sw = {}
  local LABEL = { warn = "Last 10 s of a capture" }
  for i, id in ipairs({ "alliance", "horde", "queue", "other", "warn" }) do
    local b = CreateFrame("Button", nil, holder)
    b:SetSize(16, 16); b:SetPoint("TOPLEFT", 4 + ((i - 1) % 2) * 110, -18 - math.floor((i - 1) / 2) * 20)
    b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
    local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); t:SetPoint("LEFT", b, "RIGHT", 4, 0)
    t:SetText(LABEL[id] or (id:sub(1, 1):upper() .. id:sub(2)))
    b:SetScript("OnClick", function(s) pickColor(id, s) end)
    sw[id] = b
  end
  holder.refresh = function() for id, b in pairs(sw) do local c = ns.db.colors[id]; b.tex:SetColorTexture(c[1], c[2], c[3], 1) end end
  return holder, 84
end

-- ------------------------------------------------------------------ Stats tab
local function bar(parent, w)
  local b = CreateFrame("StatusBar", nil, parent)
  b:SetSize(w, 12)
  if b.SetStatusBarTexture then b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.5)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.text:SetPoint("CENTER", 0, 0)
  b:SetMinMaxValues(0, 1)
  return b
end

local function stats(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(O.COL_W * 2 + 20, 430)
  local FW = O.COL_W * 2 + 30
  local head = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); head:SetPoint("TOPLEFT", 4, 0)
  local rows = {}
  local ROW = 100
  for i, bg in ipairs(ns.RepTrack and ns.RepTrack.ORDER or {}) do
    local r = {}
    local y = -24 - (i - 1) * ROW
    r.title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal"); r.title:SetPoint("TOPLEFT", 4, y)
    r.week = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.week:SetPoint("TOPLEFT", FW - 260 + 4, y - 1)
    if r.week.SetWidth then r.week:SetWidth(260); r.week:SetJustifyH("RIGHT") end
    r.bar = bar(holder, FW); r.bar:SetPoint("TOPLEFT", 4, y - 18)
    r.lines = {}
    for k = 1, 4 do
      local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); fs:SetPoint("TOPLEFT", 4, y - 34 - (k - 1) * 15)
      if fs.SetWidth then fs:SetWidth(FW); fs:SetJustifyH("LEFT"); if fs.SetWordWrap then fs:SetWordWrap(false) end end
      r.lines[k] = fs
    end
    rows[bg] = r
  end
  holder.refresh = function()
    local RT = ns.RepTrack
    if not RT then return end
    local b = RT.weekBG(0)
    local nb, nws = RT.weekBG(1)
    head:SetText(string.format("Bonus week: |cff33ff33%s|r     Next (%s): %s", b, date and date("%a %b %d", nws) or "", nb))
    for bg, r in pairs(rows) do
      local d = RT.summary(bg)
      r.title:SetText(d.name and (d.name .. "  |cff9e998f" .. bg .. "|r") or bg)
      r.week:SetText(d.week or "")
      local c = d.exalted and { 0.2, 0.8, 1 } or { 0.2, 0.75, 0.3 }
      if r.bar.SetStatusBarColor then r.bar:SetStatusBarColor(c[1], c[2], c[3]) end
      r.bar:SetValue(d.progress or 0)
      r.bar.text:SetText(d.barText or "")
      r.lines[1]:SetText(d.record); r.lines[2]:SetText(d.rates); r.lines[3]:SetText(d.left); r.lines[4]:SetText(d.marks)
    end
  end
  return holder, 440
end

-- ------------------------------------------------------------------ window
local W, H, TOP = 620, 560, -66
function O.build()
  if O.frame then return O.frame end
  local f
  if hasTemplate("PortraitFrameTemplate") then
    f = CreateFrame("Frame", "ForeverBGOptions", UIParent, "PortraitFrameTemplate")
    if f.SetTitle then f:SetTitle("Forever BG " .. tostring(ns.version)) end
    if f.SetPortraitToAsset then f:SetPortraitToAsset("Interface\\Icons\\INV_BannerPVP_01") end
  else
    f = CreateFrame("Frame", "ForeverBGOptions", UIParent)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.06, 0.06, 0.96)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOP", 0, -6); t:SetText("Forever BG")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT")
  end
  f:SetSize(W, H); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.controls, f.pages, f.tabs = {}, {}, {}
  local page, x, y
  local XL, XR = 24, 24 + O.COL_W + 40
  for _, c in ipairs(O.LAYOUT) do
    local kind = c[1]
    if kind == "tab" then
      page = CreateFrame("Frame", nil, f); page:SetPoint("TOPLEFT", 0, 0); page:SetPoint("BOTTOMRIGHT", 0, 0); page:Hide()
      page.title = c[2]
      f.pages[#f.pages + 1] = page
      x, y = XL, TOP
    elseif kind == "col" then x, y = XR, TOP
    elseif kind == "head" then
      local h = page:CreateFontString(nil, "OVERLAY", "GameFontNormal"); h:SetPoint("TOPLEFT", x, y); h:SetText(c[2])
      y = y - 22
    else
      local w, dy
      if kind == "check" then w, dy = check(page, c[2], c[3])
      elseif kind == "slider" then w, dy = slider(page, c[2], c[3], c[4], c[5], c[6])
      elseif kind == "cycle" then w, dy = cycle(page, c[2], c[3])
      elseif kind == "colors" then w, dy = colors(page)
      elseif kind == "note" then w, dy = note(page, c[2])
      elseif kind == "stats" then w, dy = stats(page); f.stats = w end
      w:SetPoint("TOPLEFT", x + (w.indent or (kind == "note" and 30 or 0)), y)
      y = y - dy
      if kind == "note" then y = y - 4 end
      if w.refresh then f.controls[#f.controls + 1] = w end
      if c[2] and kind ~= "note" then f.controls[c[2]] = w end
    end
  end

  -- tabs along the top, under the title
  local useTpl = hasTemplate("PanelTabButtonTemplate") and PanelTemplates_SetTab
  function f.select(i)
    for k, p in ipairs(f.pages) do p:SetShown(k == i) end
    for k, t in ipairs(f.tabs) do
      if not useTpl and t.sel then t.sel:SetShown(k == i) end
    end
    if useTpl then pcall(PanelTemplates_SetTab, f, i) end
    f.current = i
    ns.db.optionsTab = i
    if f.pages[i].title == "Stats" and f.stats then f.stats.refresh() end
  end
  for i, p in ipairs(f.pages) do
    local t
    if useTpl then
      t = CreateFrame("Button", "ForeverBGOptionsTab" .. i, f, "PanelTabButtonTemplate")
      t:SetID(i)
      if i == 1 then t:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2) else t:SetPoint("LEFT", f.tabs[i - 1], "RIGHT", -16, 0) end
    else
      t = CreateFrame("Button", nil, f, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
      t:SetSize(110, 24)
      t:SetPoint("TOPLEFT", 70 + (i - 1) * 116, -30)
      t.sel = t:CreateTexture(nil, "OVERLAY"); t.sel:SetPoint("BOTTOMLEFT", 6, -3); t.sel:SetPoint("BOTTOMRIGHT", -6, -3)
      t.sel:SetHeight(2); t.sel:SetColorTexture(1, 0.82, 0, 1)
    end
    if t.SetText then t:SetText(p.title) end
    if useTpl and PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, t, 0) end
    t:SetScript("OnClick", function() f.select(i) end)
    f.tabs[i] = t
  end
  if useTpl and PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, f, #f.pages) end

  local function button(text, xoff, fn)
    local b = CreateFrame("Button", nil, f, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
    b:SetSize(110, 24); b:SetPoint("BOTTOMRIGHT", xoff, 14)
    if b.SetText then b:SetText(text) end
    b:SetScript("OnClick", fn)
    return b
  end
  button("Test bars", -16, function() SlashCmdList.FOREVERBG("test") end)
  button("Reset all", -132, function() SlashCmdList.FOREVERBG("reset"); O.refresh() end)
  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("BOTTOMLEFT", 24, 20)
  hint:SetText("/fbg rep  |  lock  |  unlock  |  test  |  reset")
  f:SetScript("OnShow", function()
    O.isOpen = true; O.refresh()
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
