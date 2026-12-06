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

-- every control: { kind, key, label, (min, max, step) }
O.LAYOUT = {
  { "head", "Timer bars" },
  { "check", "bars", "Show timer bars" },
  { "check", "locked", "Lock bars (hide the drag handle)" },
  { "check", "growUp", "Stack upwards" },
  { "check", "icons", "Show icons" },
  { "check", "fill", "Bars fill up instead of draining" },
  { "check", "report", "Shift / Ctrl-click a bar to post its time" },
  { "cycle", "clickShift", "Shift-click posts to" },
  { "cycle", "clickCtrl", "Ctrl-click posts to" },
  { "slider", "width", "Width", 120, 500, 10 },
  { "slider", "height", "Height", 12, 40, 1 },
  { "slider", "fontSize", "Font size", 8, 20, 1 },
  { "slider", "spacing", "Gap between bars", 0, 10, 1 },
  { "slider", "scale", "Scale", 0.5, 2, 0.05 },
  { "colors" },
  { "col" },
  { "head", "Timers" },
  { "check", "queue", "Queue: estimated wait + time left to enter" },
  { "check", "queueSoundMaster", "Queue pop sound plays even with sound off" },
  { "check", "start", "Battle begins countdown" },
  { "check", "caps", "Base / tower / graveyard captures" },
  { "check", "capWarn", "Capture bars change color in their last 10 s" },
  { "check", "rez", "Spirit healer resurrection wave" },
  { "check", "rezWaves", "Rez waves at each graveyard (ours + enemy)" },
  { "check", "bodyRez", "Body rez: wait to rez at your corpse, res offer" },
  { "check", "flag", "Flag respawn (WSG, Darkspear Islands)" },
  { "check", "avbuff", "Alterac Valley general buffs at 20:00" },
  { "check", "estimate", "Final score bar" },
  { "head", "Win math panel" },
  { "check", "panel", "Show the panel (\"hold 3 bases to win\")" },
  { "check", "panelLocked", "Lock the panel" },
  { "check", "clock", "Match clock (how long the game has run)" },
  { "check", "repReport", "After each game: rep gained and games left to exalted (/fbg rep any time)" },
  { "slider", "panelScale", "Panel scale", 0.5, 2, 0.05 },
  { "head", "Alerts" },
  { "check", "alerts", "Raid-warning text when the game flips / next cap wins" },
  { "check", "sounds", "Play a sound with it" },
}

local function check(parent, key, label)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  local fs = (type(cb.Text) == "table" and cb.Text) or (type(cb.text) == "table" and cb.text)
          or cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:ClearAllPoints(); fs:SetPoint("LEFT", cb, "RIGHT", 2, 0); fs:SetFontObject("GameFontHighlight"); fs:SetText(label)
  cb:SetScript("OnClick", function(s) ns.db[key] = s:GetChecked() and true or false; applyAll() end)
  cb.refresh = function() cb:SetChecked(ns.db[key] and true or false) end
  return cb, 26
end

local function slider(parent, key, label, lo, hi, step)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(300, 36)
  holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); holder.label:SetPoint("TOPLEFT", 4, 0)
  local s = CreateFrame("Slider", nil, holder)
  s:SetOrientation("HORIZONTAL"); s:SetSize(220, 14); s:SetPoint("TOPLEFT", 4, -16)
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
  holder:SetSize(300, 72)
  local h = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); h:SetPoint("TOPLEFT", 4, 0); h:SetText("Colors (click to change)")
  local sw = {}
  local LABEL = { warn = "Last 10 s of a capture" }
  for i, id in ipairs({ "alliance", "horde", "queue", "other", "warn" }) do
    local b = CreateFrame("Button", nil, holder)
    b:SetSize(16, 16); b:SetPoint("TOPLEFT", 4 + ((i - 1) % 4) * 74, -18 - math.floor((i - 1) / 4) * 20)
    b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
    local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); t:SetPoint("LEFT", b, "RIGHT", 4, 0)
    t:SetText(LABEL[id] or (id:sub(1, 1):upper() .. id:sub(2)))
    b:SetScript("OnClick", function(s) pickColor(id, s) end)
    sw[id] = b
  end
  holder.refresh = function() for id, b in pairs(sw) do local c = ns.db.colors[id]; b.tex:SetColorTexture(c[1], c[2], c[3], 1) end end
  return holder, 66
end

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
  f:SetSize(700, 640); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.controls = {}
  local x, y = 20, -70
  for _, c in ipairs(O.LAYOUT) do
    local kind = c[1]
    if kind == "col" then x, y = 360, -70
    elseif kind == "head" then
      local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); h:SetPoint("TOPLEFT", x, y); h:SetText(c[2])
      y = y - 22
    else
      local w, dy
      if kind == "check" then w, dy = check(f, c[2], c[3])
      elseif kind == "slider" then w, dy = slider(f, c[2], c[3], c[4], c[5], c[6])
      elseif kind == "cycle" then w, dy = cycle(f, c[2], c[3])
      elseif kind == "colors" then w, dy = colors(f) end
      w:SetPoint("TOPLEFT", x, y)
      y = y - dy
      f.controls[#f.controls + 1] = w
      if c[2] then f.controls[c[2]] = w end
    end
  end
  local function button(text, xoff, fn)
    local b = CreateFrame("Button", nil, f, hasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil)
    b:SetSize(120, 24); b:SetPoint("BOTTOMRIGHT", xoff, 14)
    if b.SetText then b:SetText(text) end
    b:SetScript("OnClick", fn)
    return b
  end
  button("Test bars", -16, function() SlashCmdList.FOREVERBG("test") end)
  button("Reset all", -142, function() SlashCmdList.FOREVERBG("reset"); O.refresh() end)
  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("BOTTOMLEFT", 20, 20)
  hint:SetText("/fbg lock | unlock | test | reset")
  f:SetScript("OnShow", function() O.isOpen = true; O.refresh(); if ns.Bars then ns.Bars.refreshAnchor() end end)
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
