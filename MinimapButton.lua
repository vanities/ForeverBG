-- Forever BG: a minimap button (drag it around the edge; left-click: settings, right-click: Stats) and an entry in
-- the minimap's addon menu (the "compartment", via AddonCompartmentFunc in the .toc).
local _, ns = ...
ns = ns or ForeverBG
local MB = {}
ns.Minimap = MB

local function openTab(title)
  if not ns.Options then return end
  local f = ns.Options.build()
  if f:IsShown() and not title then f:Hide(); return end
  f:Show()
  if title and f.select then
    for i, p in ipairs(f.pages or {}) do if p.title == title then f.select(i) end end
  end
end
MB.openTab = openTab

-- hover text: the bonus week and each battleground's wins to exalted
function MB.tooltip(tt)
  tt:AddLine("Forever BG")
  local RT = ns.RepTrack
  if RT then
    local b = RT.weekBG(0)
    tt:AddLine("Bonus week: |cff33ff33" .. b .. "|r", 1, 1, 1)
    for _, bg in ipairs(RT.ORDER) do
      local t = RT.short(bg)
      if t then tt:AddDoubleLine(bg, t, 0.8, 0.8, 0.8, 1, 1, 1) end
    end
  end
  tt:AddLine(" ")
  tt:AddLine("|cff9e998fLeft-click: settings   Right-click: stats|r")
  tt:AddLine("|cff9e998fDrag to move it around the minimap|r")
end

-- position on the minimap's edge from an angle (degrees)
function MB.place(btn, angle)
  local r = math.rad(angle or 200)
  local mm = Minimap
  local w = (mm and mm.GetWidth and mm:GetWidth() or 140) / 2 + 5
  local h = (mm and mm.GetHeight and mm:GetHeight() or 140) / 2 + 5
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", mm, "CENTER", math.cos(r) * w, math.sin(r) * h)
end

function MB.create()
  if MB.button or not Minimap then return MB.button end
  local b = CreateFrame("Button", "ForeverBGMinimapButton", Minimap)
  b:SetSize(31, 31); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp"); b:RegisterForDrag("LeftButton")
  if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight") end
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetSize(20, 20); bg:SetPoint("CENTER")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  local icon = b:CreateTexture(nil, "ARTWORK"); icon:SetSize(18, 18); icon:SetPoint("CENTER", 0, 1)
  icon:SetTexture("Interface\\Icons\\INV_BannerPVP_01")
  if icon.SetTexCoord then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  local border = b:CreateTexture(nil, "OVERLAY"); border:SetSize(53, 53); border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  b.icon = icon

  b:SetScript("OnClick", function(_, button) openTab(button == "RightButton" and "Stats" or nil) end)
  b:SetScript("OnEnter", function(s)
    if not GameTooltip then return end
    GameTooltip:SetOwner(s, "ANCHOR_LEFT"); MB.tooltip(GameTooltip); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnDragStart", function(s)
    s:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local x, y = GetCursorPosition()
      local sc = Minimap:GetEffectiveScale()
      if not (mx and x) then return end
      ns.db.minimapAngle = math.deg(math.atan2(y / sc - my, x / sc - mx)) % 360
      MB.place(s, ns.db.minimapAngle)
    end)
  end)
  b:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)
  MB.button = b
  MB.apply()
  return b
end

function MB.apply()
  local b = MB.button
  if not (b and ns.db) then return end
  MB.place(b, ns.db.minimapAngle)
  b:SetShown(ns.db.minimap ~= false)
end

ns.on("PLAYER_LOGIN", function() MB.create() end)

-- the minimap's addon menu (compartment); the names are in ForeverBG.toc
function ForeverBG_OnAddonCompartmentClick(_, button) openTab(button == "RightButton" and "Stats" or nil) end
function ForeverBG_OnAddonCompartmentEnter(_, frame)
  if not GameTooltip then return end
  GameTooltip:SetOwner(frame, "ANCHOR_LEFT"); MB.tooltip(GameTooltip); GameTooltip:Show()
end
function ForeverBG_OnAddonCompartmentLeave() if GameTooltip then GameTooltip:Hide() end end
