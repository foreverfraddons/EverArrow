-- EverArrow heads up (user 2026-12-08, from Questicus' heads up): what the arrow says, in a window of its
-- own, apart from the arrow - the target's icon (the skull while its mob is in view, a gryphon on a
-- flight), what you're led to, how far / "in view - go for the skull", the step and its objectives (what
-- the addon that set the target hands over, e.g. Questicus' step). Each part can be turned off; it is
-- moved and sized in EverArrow's layout mode and in EllesmereUI's Unlock Mode, apart from the arrow.
-- While it is on, the arrow shows only the arrow (its distance and name lines move here).
local I = EverArrow
local T = I.T
local H = {}
I.HeadsUp = H

local W = 260
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local FLIGHT = "Interface\\Icons\\Ability_Mount_Gryphon_01"
local frame

local HDEF = { shown = true, scale = 1, icon = true, title = true, dist = true, step = true, objectives = true }
function H.Cfg()
  I.db.headsup = I.db.headsup or {}
  local h = I.db.headsup
  for k, v in pairs(HDEF) do
    if h[k] == nil then h[k] = v end
  end
  return h
end
H.PARTS = { { "icon", "Icon (the skull when its mob is in view)" }, { "title", "Where the arrow points" },
  { "dist", "Distance" }, { "step", "The step" }, { "objectives", "Objectives" } }
-- after a settings change: the example in the layout mode, else the real thing
function H:Refresh()
  if H.preview then H:Preview(true) else H:Apply(); if I.Track.UpdateArrow then pcall(I.Track.UpdateArrow) end end
  if I.Track.PlaceArrow then I.Track:PlaceArrow() end
end
-- (not beside the bar, the dial or the ring: they say it - Panel.lua)
function H.On() return I.db ~= nil and H.Cfg().shown ~= false and not (I.Panel and I.Panel.On()) end

local function build()
  local h = H.Cfg()
  local f = CreateFrame("Button", "EverArrowHeadsUp", UIParent)
  frame = f
  f:SetSize(W, 40)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:RegisterForClicks("RightButtonUp")
  f:SetScale(h.scale or 1)
  T.Place(f, h.at, "TOP", 0, -330)
  f:SetScript("OnDragStart", function(s) if not I.Panel.Locked("headsup") then s.moving = true; s:StartMoving() end end)
  f:SetScript("OnDragStop", function(s)
    if not s.moving then return end          -- (locked: nothing moved, nothing to keep)
    s.moving = nil
    s:StopMovingOrSizing()
    local left, top = s:GetLeft(), s:GetTop()
    if left and top then H.Cfg().at = { "TOPLEFT", left, top - (UIParent:GetHeight() or 900) / (H.Cfg().scale or 1) } end
  end)
  f:SetScript("OnClick", function()
    if I.Layout and I.Layout.Enter and not I.Layout:Active() then I.Layout:Enter() end
  end)
  f:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("EverArrow - heads up", T.c.teal[1], T.c.teal[2], T.c.teal[3])
    GameTooltip:AddLine(I.Panel.Locked("headsup") and "Locked. Right-click: edit the layout." or "Drag to move. Right-click: edit the layout.", 1, 1, 1)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(30, 30)
  f.title = T.Text(f, 12, T.c.gold, "OUTLINE")
  f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false)
  f.dist = T.Text(f, 13, T.c.text, "OUTLINE")
  f.dist:SetJustifyH("LEFT"); f.dist:SetWordWrap(true)
  f.step = T.Text(f, 11, T.c.text, "OUTLINE")
  f.step:SetJustifyH("LEFT"); f.step:SetWordWrap(true)
  f.obj = T.Text(f, 10, T.c.text, "OUTLINE")
  f.obj:SetJustifyH("LEFT"); f.obj:SetWordWrap(true)
  f:Hide()
end
function H.Frame() if not frame then build() end; return frame end

local function layout(iconTex, title, dist, step, obj)
  local h, f = H.Cfg(), frame
  local useIcon = h.icon and iconTex
  local x = useIcon and 36 or 0
  f.icon:SetShown(useIcon and true or false)
  if useIcon then f.icon:SetTexture(iconTex); f.icon:ClearAllPoints(); f.icon:SetPoint("TOPLEFT", 0, 0) end
  local y = 0
  local function put(fs, on, text, left, width)
    if not (on and text and text ~= "") then fs:Hide(); return end
    fs:Show()
    fs:SetWidth(width)
    fs:SetText(text)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", left, -y)
    y = y + (fs:GetStringHeight() or 12) + 3
  end
  put(f.title, h.title, title, x, W - x)
  put(f.dist, h.dist, dist, x, W - x)
  if useIcon and y < 32 then y = 32 end
  put(f.step, h.step, step, 0, W)
  put(f.obj, h.objectives, obj, 0, W)
  f:SetHeight(math.max(y, useIcon and 30 or 12))
end

-- the layout mode / Unlock Mode: an example on it
function H:Preview(on)
  H.preview = on and true or nil
  if not on and frame then frame:EnableMouse(true) end
  if not H.On() then if frame then frame:Hide() end return end
  if on then
    local f = H.Frame()
    f:SetScale(H.Cfg().scale or 1)
    f:EnableMouse(false)
    f:Show()
    layout(I.MEDIA .. "icon", "Example target", "128 yd", "Example step: what to do there", "Objectives of the step")
  elseif frame then
    frame:EnableMouse(true)
    H:Apply()
    H:Sync()
  end
end

-- the saved spot and size onto it
function H:Apply()
  if not frame then return end
  frame:SetScale(H.Cfg().scale or 1)
  if not H.preview then T.Place(frame, H.Cfg().at, "TOP", 0, -330) end
end

-- another addon shows its own card for now (EyeKneed's step card): EverArrow:HeadsUp:Suppress("EyeKneed", true),
-- and false when its card closes. While any owner suppresses it, the heads up stays hidden.
H.suppressed = {}
function H:Suppress(owner, on)
  H.suppressed[tostring(owner or "?")] = on and true or nil
  if next(H.suppressed) then if frame then frame:Hide() end
  elseif I.Track.UpdateArrow then pcall(I.Track.UpdateArrow) end
end
function H:Suppressed() return next(H.suppressed) ~= nil end

-- after every arrow update (Track.lua): what the arrow says, here
function H:Sync(arrow, aim)
  if H.preview then return end
  if not H.On() or next(H.suppressed) then if frame then frame:Hide() end return end
  arrow = arrow or _G.EverArrowArrow
  aim = aim or (I.Track and I.Track:Current())
  if not (arrow and aim) then if frame then frame:Hide() end return end
  local f = H.Frame()
  f:SetScale(H.Cfg().scale or 1)
  local info = I.TargetInfo and I:TargetInfo()
  local icon
  if I.OnTaxi and I.OnTaxi() then icon = FLIGHT
  elseif arrow.skull then icon = SKULL
  elseif arrow.lift and arrow.lift:IsShown() then icon = I.MEDIA .. (arrow.liftArt or "lift")   -- (riding a lift, on stairs)
  else icon = (info and info.icon) or aim.icon or I.MEDIA .. "icon" end
  local step = info and info.text
  if step == (aim.label or "") or info and info.todo then step = nil end
  local obj
  if info and info.objectives and #info.objectives > 0 then
    local out = {}
    -- (what to do comes first, then four objectives)
    for i = 1, math.min(4 + (info.todo and #info.todo + (info.how and 1 or 0) or 0), #info.objectives) do 
      -- (the creature is before you: the way there is behind you)
      if not (arrow.skull and info.how and info.objectives[i] == info.how) then out[#out + 1] = (tostring(info.objectives[i]):gsub("^%s+", "")) end
    end
    obj = table.concat(out, "\n")
  end
  f:Show()
  layout(icon, arrow.label:GetText(), arrow.dist:GetText(), step, obj)
end
function H:Hide() if frame then frame:Hide() end end

