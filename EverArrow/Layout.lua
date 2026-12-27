-- EverArrow layout mode (settings -> "Edit layout"; /everarrow layout).
-- The real arrow and the real step card are shown under their boxes with an example on them, and follow
-- the box while you drag or resize it. Click a box: the look settings of that thing open beside it
-- (Settings.lua) and change it while you watch.
-- Everything EverArrow puts on the screen - the arrow and the step card - shows as a box you can drag about on a grid, with a grip in its bottom right corner to
-- resize it. A small panel holds the grid switches and "Done". Going in and out plays the logo:
-- it grows in the middle of the screen, then flies into the panel (as CCUnitFrames' edit mode does).
local I = EverArrow
local T = I.T
local L = {}
I.Layout = L

local movers, grid, box, intro = {}, nil, nil, nil
local active = false
local LOGO = I.MEDIA .. "logo"
local function look() return I.db.look end

-- ------------------------------------------------------------------ what can be moved
-- store() = the saved spot { point, x, y } (nil = the default), scale get / set, the size it has at
-- scale 1, and how to put the change on the real thing
local function split() return not (I.Panel and I.Panel.On()) end
local function panelBox() return I.Panel and I.Panel.On() end
local ELEMS = {
  -- the arrow, the steps and the heads up in one (Panel.lua): then the three below have no box
  { key = "panel", label = "Arrow and steps", point = "TOP", x = 0, y = -14, min = 0.6, max = 2,
    size = function() return I.Panel.Size() end,
    get = function() local c = I.Panel.Cfg(); return c.at[c.style] end, set = function(v) local c = I.Panel.Cfg(); c.at[c.style] = v end,
    scale = function() return I.Panel.Scale() end, clear = function() local c = I.Panel.Cfg(); c.scale[c.style], c.at[c.style] = nil, nil end, setScale = function(s) I.Panel.SetScale(s) end,
    hold = function() return I.Panel.Hold() end,
    clamp = function(m) I.Panel.Clamp(m, I.Panel.Style()) end,
    frame = function() return panelBox() and I.Panel.Frame() or nil end,
    gone = function() return not panelBox() end },
  { key = "arrow", label = "Arrow", w = 56, h = 56, point = "TOP", x = 0, y = -250, min = 0.6, max = 2.5,
    get = function() return I.db.arrow.at end, set = function(v) I.db.arrow.at = v end,
    scale = function() return I.db.arrow.scale or 1 end, setScale = function(s) I.db.arrow.scale = s end,
    frame = function() return _G.EverArrowArrow end, gone = function() return not split() end },
  { key = "guide", label = "Step card", w = 310, h = 84, point = "TOP", x = 0, y = -150, min = 0.6, max = 1.8,
    get = function() return I.db.guide.at end, set = function(v) I.db.guide.at = v end,
    scale = function() return I.db.guide.scale or 1 end, setScale = function(s) I.db.guide.scale = s end,
    frame = function() return _G.EverArrowGuide end, gone = function() return not split() end },
  -- what the arrow says, apart from it (HeadsUp.lua)
  { key = "headsup", label = "Heads up", point = "TOP", x = 0, y = -330, min = 0.6, max = 2,
    size = function() local f = _G.EverArrowHeadsUp; return 260, math.max(40, (f and f:GetHeight()) or 60) end,
    get = function() return I.HeadsUp.Cfg().at end, set = function(v) I.HeadsUp.Cfg().at = v end,
    scale = function() return I.HeadsUp.Cfg().scale or 1 end, setScale = function(s) I.HeadsUp.Cfg().scale = s end,
    frame = function() return I.HeadsUp.Frame() end,
    hidden = function() return not I.HeadsUp.On() end, gone = function() return not split() end },
  -- "No respawn timer for ... yet - wait and time it?" (Objectives.lua)
  { key = "popup", label = "Objective pop-up", w = 330, h = 92, point = "TOP", x = 0, y = -260, min = 0.6, max = 1.8,
    get = function() return I.Objectives.PopupCfg().at end, set = function(v) I.Objectives.PopupCfg().at = v end,
    scale = function() return I.Objectives.PopupCfg().scale or 1 end, setScale = function(s) I.Objectives.PopupCfg().scale = s end,
    frame = function() return I.Objectives.PopupFrame() end },
}
L.ELEMS = ELEMS

-- the saved spot and size onto the real frame (when it exists)
local applyTo
applyTo = function(e)
  local f = e.frame()
  if f then
    pcall(function()
      f:SetScale(e.scale())
      if e.key == "menu" then
        if e.get() then T.Place(f, e.get(), e.point, e.x, e.y) end
      elseif e.key == "arrow" then
        if I.Track.PlaceArrow then I.Track:PlaceArrow() end
      else
        T.Place(f, e.get(), e.point, e.x, e.y)
      end
    end)
  end
end

-- while the mode is on the real thing rides on its box (same size, same scale), so it moves and grows
-- with it; leaving puts it back on its own saved spot
local function attach(e)
  local f, m = e.frame(), movers[e.key]
  if not (f and m and m:IsShown()) then return end
  pcall(function()
    f:SetScale(e.scale())
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
  end)
end
local plainApply = applyTo
applyTo = function(e)
  if active and not L.leaving and L.previewing then attach(e) else plainApply(e) end
end

-- ------------------------------------------------------------------ the grid
local function drawGrid()
  if not grid then
    grid = CreateFrame("Frame", "EverArrowGrid", UIParent)
    grid:SetAllPoints(UIParent)
    grid:SetFrameStrata("BACKGROUND")
    grid.lines = {}
  end
  for _, t in ipairs(grid.lines) do t:Hide() end
  if not (active and look().grid ~= false) then grid:Hide() return end
  local g = math.max(8, look().gridSize or 32)
  local w, h = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  local n = 0
  local function line(vertical, off, strong)
    n = n + 1
    local t = grid.lines[n]
    if not t then t = grid:CreateTexture(nil, "BACKGROUND"); grid.lines[n] = t end
    t:ClearAllPoints()
    t:SetColorTexture(1, 1, 1, strong and 0.32 or 0.1)
    if vertical then
      t:SetSize(1, h)
      t:SetPoint("TOP", UIParent, "TOP", off, 0)
    else
      t:SetSize(w, 1)
      t:SetPoint("LEFT", UIParent, "LEFT", 0, off)
    end
    t:Show()
  end
  -- (from the middle of the screen outwards, the two middle lines stronger)
  for off = 0, w / 2, g do line(true, off, off == 0); if off > 0 then line(true, -off) end end
  for off = 0, h / 2, g do line(false, off, off == 0); if off > 0 then line(false, -off) end end
  grid:Show()
end

-- a point of the screen (UIParent units) onto the nearest grid line
local function snap(v, mid)
  if not look().snap then return v end
  local g = math.max(8, look().gridSize or 32)
  return mid + math.floor((v - mid) / g + 0.5) * g
end

-- ------------------------------------------------------------------ the boxes
local function sizeOf(e)
  if e.size then return e.size() end
  return e.w, e.h
end
local function paintMover(m)
  local e = m.elem
  local w, h = sizeOf(e)
  m:SetSize(w, h)
  m:SetScale(e.scale())
  if e.clamp then e.clamp(m) end
  if L.previewing then local f = e.frame(); if f then pcall(f.SetScale, f, e.scale()) end end
  m.label:SetText(e.label)
  m.pct:SetText(math.floor(e.scale() * 100 + 0.5) .. "%")
end
local function placeMover(m)
  local e = m.elem
  paintMover(m)
  local at = e.get()
  if not at and e.key == "menu" then
    -- (the list opens at the button until you give it a spot of its own: shown hanging under it)
    local b = movers.button
    m:ClearAllPoints()
    if b then
      local s = b:GetEffectiveScale() / m:GetEffectiveScale()
      m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (b:GetLeft() or 0) * s, ((b:GetBottom() or 0) - 6) * s)
    else
      m:SetPoint("CENTER", UIParent, "CENTER", e.x, e.y)
    end
    m.free:Show()
    return
  end
  if m.free then m.free:Hide() end
  T.Place(m, at, e.point, e.x, e.y)
end
-- the box's top left corner in UIParent units
local function corner(m)
  local s = m:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return (m:GetLeft() or 0) * s, (m:GetTop() or 0) * s
end
-- keep it where it is (snapped), as { "TOPLEFT", x, y } in its own scale
local function storeSpot(m)
  local e = m.elem
  local left, top = corner(m)
  local sw, sh = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  left, top = snap(left, sw / 2), snap(top, sh / 2)
  local sc = e.scale()
  e.set({ "TOPLEFT", left / sc, (top - sh) / sc })
  placeMover(m)
  applyTo(e)
  -- (the list's box hangs on the button's: follow it)
  if e.key == "button" and movers.menu and not ELEMS[2].get() then placeMover(movers.menu) end
end
local function makeMover(e)
  local m = CreateFrame("Button", "EverArrowMover_" .. e.key, UIParent)
  m.elem = e
  m:SetFrameStrata("HIGH")
  m:SetMovable(true)
  m:EnableMouse(true)
  m:SetClampedToScreen(true)
  m:RegisterForDrag("LeftButton")
  m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  m.fill = m:CreateTexture(nil, "BACKGROUND")
  m.fill:SetAllPoints()
  m.fill:SetColorTexture(0.31, 0.82, 0.77, 0.08)      -- (thin: the real thing shows through)
  -- an edge of four thin lines
  m.edges = {}
  for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
    local t = m:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.31, 0.82, 0.77, 0.95)
    t:SetPoint(p[1]); t:SetPoint(p[2])
    if p[3] then t:SetWidth(p[3]) else t:SetHeight(p[4]) end
    m.edges[i] = t
  end
  m.label = m:CreateFontString(nil, "OVERLAY")
  m.label:SetFont(T.FONT, 12, "OUTLINE")
  m.label:SetPoint("BOTTOMLEFT", m, "TOPLEFT", 1, 3)       -- (above the box, not over what is in it)
  m.label:SetTextColor(1, 1, 1)
  m.pct = m:CreateFontString(nil, "OVERLAY")
  m.pct:SetFont(T.FONT, 10, "OUTLINE")
  m.pct:SetPoint("LEFT", m.label, "RIGHT", 6, 0)
  m.pct:SetTextColor(1, 0.85, 0.3)
  m.free = m:CreateFontString(nil, "OVERLAY")
  m.free:SetFont(T.FONT, 10, "OUTLINE")
  m.free:SetPoint("BOTTOM", 0, 8)
  m.free:SetTextColor(0.8, 0.8, 0.8)
  m.free:SetText("opens at the button - drag to give it its own spot")
  m.free:Hide()
  m:SetScript("OnDragStart", function(s) if not s.sizing then s:StartMoving() end end)
  m:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); storeSpot(s) end)
  m:SetScript("OnClick", function(s)
    -- a click (not a drag): this thing's own look settings, beside its box
    if I.Menu and I.Menu.ElementOptions then I.Menu:ElementOptions(s.elem.key, s) end
    L:Select(s.elem.key)
  end)
  m:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine(s.elem.label, 1, 0.82, 0)
    GameTooltip:AddLine("Click: its look settings", 1, 1, 1)
    GameTooltip:AddLine("Drag: move it", 1, 1, 1)
    GameTooltip:AddLine("Drag the corner: resize it", 1, 1, 1)
    if s.elem.note then GameTooltip:AddLine(s.elem.note, 0.7, 0.7, 0.7) end
    GameTooltip:Show()
  end)
  m:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the grip: drag it to resize (the top left corner stays put; a thing with a `hold`, the dial and the bar: that point of it)
  local g = CreateFrame("Button", nil, m)
  m.grip = g
  g:SetSize(18, 18)
  g:SetPoint("BOTTOMRIGHT", 1, -1)
  g:SetFrameLevel((m:GetFrameLevel() or 1) + 5)
  g.tex = g:CreateTexture(nil, "OVERLAY")
  g.tex:SetAllPoints()
  g.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g.hl = g:CreateTexture(nil, "HIGHLIGHT")
  g.hl:SetAllPoints()
  g.hl:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetScript("OnMouseDown", function(s)
    m.sizing = true
    local left, top = corner(m)
    local cx, cy = GetCursorPosition()
    local us = UIParent:GetEffectiveScale()
    s.s0 = e.scale()
    if e.hold then
      local hx, hy = e.hold()
      left, top = left + hx * s.s0, top - hy * s.s0
    end
    s.left, s.top = left, top
    -- how far the cursor is from that corner now = the size it has now
    s.d0 = math.max(20, math.sqrt((cx / us - left) ^ 2 + (cy / us - top) ^ 2))
    s:SetScript("OnUpdate", function(self)
      local x, y = GetCursorPosition()
      local d = math.sqrt((x / us - self.left) ^ 2 + (y / us - self.top) ^ 2)
      local sc = math.max(e.min, math.min(e.max, self.s0 * d / self.d0))
      sc = math.floor(sc * 20 + 0.5) / 20                       -- (steps of 5%)
      if sc ~= e.scale() then
        e.setScale(sc)
        local sh = UIParent:GetHeight() or 900
        if not e.hold then e.set({ "TOPLEFT", self.left / sc, (self.top - sh) / sc }) end
        placeMover(m)
      end
    end)
  end)
  g:SetScript("OnMouseUp", function(s)
    s:SetScript("OnUpdate", nil)
    m.sizing = nil
    if e.key == "menu" and I.Menu then I.Menu:ApplyLook(true) end
    applyTo(e)
    for _, o in pairs(movers) do placeMover(o) end
  end)
  movers[e.key] = m
  return m
end

-- ------------------------------------------------------------------ the panel
local function check(parent, text, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(150, 20)
  b.box = b:CreateTexture(nil, "ARTWORK")
  b.box:SetSize(16, 16)
  b.box:SetPoint("LEFT", 0, 0)
  b.box:SetColorTexture(0, 0, 0, 0.6)
  b.mark = b:CreateTexture(nil, "OVERLAY")
  b.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.mark:SetSize(20, 20)
  b.mark:SetPoint("CENTER", b.box, "CENTER")
  b.text = T.Text(b, 11, T.c.text)
  b.text:SetPoint("LEFT", b.box, "RIGHT", 6, 0)
  b.text:SetText(text)
  b.update = function() b.mark:SetShown(get() and true or false) end
  b:SetScript("OnClick", function() set(not get()); b.update(); drawGrid() end)
  b.update()
  return b
end
local function buildBox()
  box = CreateFrame("Frame", "EverArrowEditBox", UIParent)
  box:SetSize(380, 232)
  box:SetPoint("TOP", 0, -90)
  box:SetFrameStrata("DIALOG")
  box:SetMovable(true)
  box:EnableMouse(true)
  box:SetClampedToScreen(true)
  box:RegisterForDrag("LeftButton")
  box:SetScript("OnDragStart", function(s) s:StartMoving() end)
  box:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.Panel(box, true)
  T.SetBorderColor(box, T.rgba(T.c.gold))
  box.logo = box:CreateTexture(nil, "ARTWORK")
  box.logo:SetTexture(LOGO)
  box.logo:SetSize(256, 64)
  box.logo:SetPoint("TOP", 0, -8)
  box.hint = T.Text(box, 11, T.c.text)
  box.hint:SetPoint("TOP", box.logo, "BOTTOM", 0, -2)
  box.hint:SetWidth(350)
  box.hint:SetJustifyH("CENTER")
  box.hint:SetWordWrap(true)
  box.hint:SetText("Click a box for its look settings. Drag it to move it, drag the grip in its corner to resize it.")
  box.showGrid = check(box, "Show grid", function() return look().grid ~= false end, function(v) look().grid = v end)
  box.showGrid:SetPoint("TOPLEFT", 16, -104)
  box.snap = check(box, "Snap to grid", function() return look().snap end, function(v) look().snap = v end)
  box.snap:SetPoint("TOPLEFT", 190, -104)
  box.gl = T.Text(box, 11, T.c.text)
  box.gl:SetPoint("TOPLEFT", 16, -134)
  box.gl:SetText("Grid size")
  box.gv = T.Text(box, 11, T.c.gold)
  box.gv:SetPoint("TOPRIGHT", -16, -134)
  local s = CreateFrame("Slider", nil, box)
  box.slider = s
  s:SetOrientation("HORIZONTAL")
  s:SetSize(240, 16)
  s:SetPoint("TOPLEFT", 84, -132)
  s:EnableMouse(true)
  s.track = s:CreateTexture(nil, "BACKGROUND")
  s.track:SetColorTexture(1, 1, 1, 0.15)
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local th = s.GetThumbTexture and s:GetThumbTexture()
  if th then th:SetSize(22, 22) end
  s:SetMinMaxValues(8, 64)
  s:SetValueStep(4)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:SetScript("OnValueChanged", function(_, v)
    if type(v) ~= "number" then return end
    v = math.floor(v / 4 + 0.5) * 4
    box.gv:SetText(v .. " px")
    if look().gridSize ~= v then look().gridSize = v; drawGrid() end
  end)
  box.reset = T.Button(box, "Reset positions and sizes", 176, 24, true)
  box.reset:SetPoint("BOTTOMLEFT", 14, 14)
  box.reset:SetScript("OnClick", function() L:Reset() end)
  box.done = T.Button(box, "Done", 150, 24, true)
  box.done:SetPoint("BOTTOMRIGHT", -14, 14)
  box.done:SetScript("OnClick", function() L:Leave() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowEditBox") end
  box:Hide()
  -- (closed with Escape: that is leaving too - set after the first Hide, which is only tidying up)
  box:SetScript("OnHide", function() if active and not L.leaving then L:Leave() end end)
end

-- ------------------------------------------------------------------ the logo going in and out
-- in: 0-0.45 s it fades in and grows at the middle of the screen, holds to 1.25 s, then to 1.8 s flies
-- and shrinks into the panel's logo while the panel fades in. out: it grows, rises and fades (0.5 s).
local BIG_W, BIG_H = 640, 160
local function playIntro(done)
  if not intro then
    intro = CreateFrame("Frame", "EverArrowEditIntro", UIParent)
    intro:SetFrameStrata("FULLSCREEN_DIALOG")
    intro:SetSize(BIG_W, BIG_H)
    intro.tex = intro:CreateTexture(nil, "ARTWORK")
    intro.tex:SetTexture(LOGO)
    intro.tex:SetAllPoints()
  end
  local sw, sh = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  local sx, sy = sw / 2, sh / 2 + 40
  local t = 0
  box:SetAlpha(0)
  box.logo:SetAlpha(0)
  box:Show()
  intro:SetAlpha(0)
  intro:Show()
  intro:SetScript("OnUpdate", function(s, el)
    t = t + math.min(el, 0.05)
    local scale, x, y, a = 1, sx, sy, 1
    if t < 0.45 then
      local k = t / 0.45
      k = 1 - (1 - k) * (1 - k)
      a = k
      scale = 0.55 + 0.5 * k
    elseif t < 1.25 then
      scale = 1.05 - 0.05 * math.min(1, (t - 0.45) / 0.2)
    elseif t < 1.8 then
      local k = (t - 1.25) / 0.55
      k = k * k * (3 - 2 * k)
      -- to where the panel's own logo is
      local lx, ly = box.logo:GetCenter()
      local bs = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
      lx, ly = (lx or sx) * bs, (ly or sy) * bs
      x, y = sx + (lx - sx) * k, sy + (ly - sy) * k
      scale = 1 + (256 / BIG_W * bs - 1) * k
      box:SetAlpha(k)
      if k > 0.65 then
        local c = (k - 0.65) / 0.35
        a = 1 - c
        box.logo:SetAlpha(c)
      end
    else
      s:SetScript("OnUpdate", nil)
      s:Hide()
      box:SetAlpha(1)
      box.logo:SetAlpha(1)
      if done then done() end
      return
    end
    s:SetAlpha(a)
    s:SetSize(BIG_W * scale, BIG_H * scale)
    s:ClearAllPoints()
    s:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  end)
end
local function playOutro(done)
  if not intro then if done then done() end return end
  local lx, ly = box.logo:GetCenter()
  local bs = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
  lx, ly = (lx or 800) * bs, (ly or 600) * bs
  local t = 0
  intro:SetAlpha(1)
  intro:Show()
  intro:SetScript("OnUpdate", function(s, el)
    t = t + math.min(el, 0.05)
    local k = math.min(1, t / 0.5)
    local scale = (256 / BIG_W) * (1 + 0.6 * k)
    s:SetSize(BIG_W * scale, BIG_H * scale)
    s:ClearAllPoints()
    s:SetPoint("CENTER", UIParent, "BOTTOMLEFT", lx, ly + 60 * k)
    s:SetAlpha(1 - k)
    if k >= 1 then
      s:SetScript("OnUpdate", nil)
      s:Hide()
      if done then done() end
    end
  end)
end

-- the heads up and the objective pop-up with an example on them (also EllesmereUI's Unlock Mode)
function L.PreviewExtras(on)
  if I.Panel then pcall(I.Panel.Preview, I.Panel, on) end
  if I.HeadsUp and I.HeadsUp.Preview then pcall(I.HeadsUp.Preview, I.HeadsUp, on) end
  if I.Objectives and I.Objectives.PopupPreview then pcall(I.Objectives.PopupPreview, on) end
end
-- for EllesmereUI's Unlock Mode (Ellesmere.lua)
function L.Apply(e) plainApply(e) end

-- ------------------------------------------------------------------ in and out
function L:Active() return active end
function L:Enter()
  if active then return end
  if InCombatLockdown and InCombatLockdown() then I:Print("Not in combat - try the layout again after the fight.") return end
  active = true
  L.leaving, L.reopen = nil, nil
  if I.Menu then I.Menu:Close() end
  if _G.EverArrowSettings then _G.EverArrowSettings:Hide() end
  if _G.EverArrowTeach then _G.EverArrowTeach:Hide() end
  if not box then buildBox() end
  -- (not over the bar or the dial at the top)
  box:ClearAllPoints(); box:SetPoint("TOP", 0, panelBox() and -370 or -90)
  box.showGrid.update(); box.snap.update()
  box.slider:SetValue(look().gridSize or 32)
  box.gv:SetText((look().gridSize or 32) .. " px")
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key] or makeMover(e)
    m:SetAlpha(0)
    m:SetShown(not (e.gone and e.gone()))
  end
  for _, e in ipairs(ELEMS) do placeMover(movers[e.key]) end
  drawGrid()
  playIntro(function()
    if not active or L.leaving then return end
    for _, m in pairs(movers) do m:SetAlpha(1) end
    -- the real arrow and step card, with an example on them, under their boxes
    L.previewing = true
    if I.Track.Preview then pcall(I.Track.Preview, I.Track, true) end
    if I.Guide and I.Guide.Preview then pcall(I.Guide.Preview, I.Guide, true) end
    L.PreviewExtras(true)
    -- (the bar's / the dial's example is another size than what was up before)
    if movers.panel and movers.panel:IsShown() then placeMover(movers.panel) end
    for _, e in ipairs(ELEMS) do attach(e) end
  end)
end
-- another way to show it was picked while the mode is on: other boxes, the example again
function L:Restyle(set)
  local on = L.previewing
  local function example(v)
    if I.Track.Preview then pcall(I.Track.Preview, I.Track, v) end
    if I.Guide and I.Guide.Preview then pcall(I.Guide.Preview, I.Guide, v) end
    L.PreviewExtras(v)
  end
  if on then example(false) end
  set()
  if not on then return end
  example(true)
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key]
    if m then m:SetShown(not (e.gone and e.gone())); if m:IsShown() then placeMover(m); attach(e) end end
  end
end
-- the box whose settings are open gets a gold edge
function L:Select(key)
  for k, m in pairs(movers) do
    local on = k == key and I.Menu and I.Menu.ElementOpen and I.Menu:ElementOpen() == key
    for _, t in ipairs(m.edges) do t:SetColorTexture(on and 0.88 or 0.31, on and 0.69 or 0.82, on and 0.29 or 0.77, 0.95) end
  end
end
-- (the look settings call this after a change, so the boxes keep their place and size)
function L:Refresh()
  if not active then return end
  local sh = UIParent:GetHeight() or 900
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key]
    if m then
      local sc = e.scale()
      if math.abs((m:GetScale() or 1) - sc) > 0.001 then
        -- a new size (the Size slider): the top left corner stays where it is
        -- (a reset: to where it belongs, not where it was)
        -- (the dial and the bar have kept their own point already: Panel.lua SetScale)
        if not L.resetting and not e.hold then
          local left, top = corner(m)
          e.set({ "TOPLEFT", left / sc, (top - sh) / sc })
        end
        placeMover(m)
      else
        paintMover(m)
      end
      attach(e)
    end
  end
end
function L:Leave()
  if not active or L.leaving then return end
  L.leaving = true
  L.previewing = nil
  if I.Menu and I.Menu.CloseElementOptions then I.Menu:CloseElementOptions() end
  L:Select(nil)
  if I.Guide and I.Guide.Preview then pcall(I.Guide.Preview, I.Guide, false) end
  if I.Track.Preview then pcall(I.Track.Preview, I.Track, false) end
  L.PreviewExtras(false)
  for _, m in pairs(movers) do m:Hide() end
  if grid then grid:Hide() end
  for _, e in ipairs(ELEMS) do applyTo(e) end
  playOutro(function()
    active, L.leaving, L.reopen = false, nil, nil
  end)
  if box then box:Hide() end
end
function L:Replace()
  if not active then return end
  for _, e in ipairs(ELEMS) do if movers[e.key] then placeMover(movers[e.key]); attach(e) end end
end
function L:AsReset(fn) L.resetting = true; local ok, err = pcall(fn); L.resetting = nil; if not ok then I:Debug(err) end end
function L:Reset()
  for _, e in ipairs(ELEMS) do
    e.set(nil)
    e.setScale(1)
    if e.clear then e.clear() end
  end
  I.db.arrow.dock = nil
  if I.Menu then L:AsReset(function() I.Menu:ApplyLook(true) end) end
  for _, e in ipairs(ELEMS) do
    applyTo(e)
    if movers[e.key] then placeMover(movers[e.key]) end
  end
  -- (the list's box hangs on the button's: once more now the button's is in place)
  if movers.menu then placeMover(movers.menu) end
end
I:On("PLAYER_REGEN_DISABLED", function() if active then L:Leave() end end)
I:Command("layout", "move and resize everything on a grid", function() if active then L:Leave() else L:Enter() end end)
