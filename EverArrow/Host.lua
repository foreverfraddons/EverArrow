-- EverArrow on its own and inside Command Center.
-- On its own: a minimap button with EverArrow's own icon (Media\icon).
-- With Command Center: one of its tools (home tile, Tools window, dock, Button Box) wearing the theme -
-- the white glyph Media\i_everarrow, tinted with the theme's gold like every Command Center tool - and
-- Command Center's colours on EverArrow's windows.
local I = EverArrow
local T = I.T
local H = {}
I.Host = H

-- ------------------------------------------------------------------ Command Center
local registered = false
local function register()
  local CC = _G.CommandCenter
  if registered or not (CC and CC.RegisterTool) then return end
  local ok, res = pcall(CC.RegisterTool, CC, {
    label = "EverArrow",
    desc = "Pathfinding for every target: map pins, tracked quests, Questie / TomTom waypoints - arrow, map line, flights",
    icon = I.MEDIA .. "i_everarrow",
    tint = true,
    window = "EverArrowSettings",
    available = function() return true end,
    isOn = function() return I.Menu and I.Menu:IsOpen() or false end,
    set = function(on) if on then I.Menu:Open() else I.Menu:Close() end end,
  })
  registered = ok and res and true or false
  if registered and CC.ModuleRev then pcall(CC.ModuleRev, CC, "EverArrow", I.REV) end
end
T.ApplyCommandCenter()
register()
I:On("PLAYER_LOGIN", function() T.ApplyCommandCenter(); register() end)
I.WithCommandCenter = function() return registered end

-- ------------------------------------------------------------------ minimap button
local btn
local function place()
  if not btn then return end
  local deg = I.db.minimap.angle or 232
  local CC = _G.CommandCenter
  local x, y
  if CC and CC.MinimapEdge then
    x, y = CC.MinimapEdge(deg, 10)      -- Command Center's minimap: follows its shape
  else
    local a, r = math.rad(deg), (Minimap:GetWidth() / 2) + 10
    x, y = math.cos(a) * r, math.sin(a) * r
  end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end
local function dragUpdate()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  cx, cy = cx / s, cy / s
  I.db.minimap.angle = math.deg((math.atan2 or math.atan)(cy - my, cx - mx)) % 360
  place()
end
local function build()
  btn = CreateFrame("Button", "EverArrowMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local icon = btn:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture(I.MEDIA .. "icon")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 1)
  btn.icon = icon
  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  btn:SetScript("OnClick", function(_, b)
    if b == "RightButton" then
      if I.Track:Current() then I.Track:Stop("you") elseif I.Layout then I.Layout:Enter() end
    else
      I.Menu:Toggle()
    end
  end)
  btn:SetScript("OnDragStart", function(s) s:SetScript("OnUpdate", dragUpdate) end)
  btn:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:AddLine("EverArrow", 0.31, 0.82, 0.77)
    GameTooltip:AddLine("Left-click: settings", 1, 1, 1)
    GameTooltip:AddLine(I.Track:Current() and "Right-click: stop leading" or "Right-click: move the arrow and the step card", 1, 1, 1)
    GameTooltip:AddLine("Drag to move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local CC = _G.CommandCenter
  if CC and CC.OnMinimapChange then pcall(CC.OnMinimapChange, CC, place) end
  place()
end
function H:RefreshMinimap()
  if I.db.minimap.hide then
    if btn then btn:Hide() end
    return
  end
  if not btn then build() end
  place()
  btn:Show()
end
I:On("IN_READY", function() H:RefreshMinimap() end)
I:Command("minimap", "show / hide the minimap button", function()
  I.db.minimap.hide = not I.db.minimap.hide
  H:RefreshMinimap()
end)
