-- EverArrow: the look settings beside each thing in the layout mode.
--   * The settings window (/everarrow) is Window.lua's.
--   * Here: the small boxes of the layout mode (Layout.lua). Click the arrow's box or the step card's box and that thing's look settings open beside
--     it - M:ElementOptions(key, box) - and change the real thing under the box while you watch.
-- I.Menu keeps the names the layout mode and the Command Center host expect.
local I = EverArrow
local T, D = I.T, I.Data
local TK = I.Track
local M = {}
I.Menu = M
local function look() return I.db.look or {} end

function M:ApplyLook()
  T.Apply()
  if I.Layout and I.Layout.Active and I.Layout:Active() then
    if TK.Preview then pcall(TK.Preview, TK, true) end       -- (the example arrow in the new look)
    if I.Layout.PreviewExtras then I.Layout.PreviewExtras(true) end
    I.Layout:Refresh()
  else
    if _G.EverArrowGuide then _G.EverArrowGuide:SetScale(I.db.guide.scale or 1) end
    if TK.ApplyArrowLook then TK:ApplyArrowLook() end
    if I.HeadsUp then I.HeadsUp:Apply() end
    if I.Panel then I.Panel:Apply() end
    if I.Objectives and I.Objectives.PopupApply then I.Objectives.PopupApply() end
  end
  if TK.RefreshMap then pcall(TK.RefreshMap, TK) end
end

local function labelOf(list, cur)
  for _, e in ipairs(list) do if e.id == cur then return e.label end end
  return list[#list].label
end
-- one list of choices for every drop-down of the settings (solid, like the window)
local dropList
local function openDrop(owner, items, current, pick)
  if dropList and dropList:IsShown() and dropList.owner == owner then dropList:Hide() return end
  if not dropList then
    dropList = CreateFrame("Frame", "EverArrowDropList", UIParent)
    dropList:SetFrameStrata("FULLSCREEN_DIALOG")
    dropList:EnableMouse(true)
    T.Panel(dropList, true)
    dropList.rows = {}
    if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowDropList") end
  end
  dropList.owner = owner
  for i = 1, math.max(#items, #dropList.rows) do
    local r = dropList.rows[i]
    if not r then
      r = CreateFrame("Button", nil, dropList)
      r:SetHeight(20)
      r.text = T.Text(r, 11, T.c.text)
      r.text:SetPoint("LEFT", 22, 0)
      r.check = r:CreateTexture(nil, "OVERLAY")
      r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
      r.check:SetSize(16, 16)
      r.check:SetPoint("LEFT", 3, 0)
      r.hl = r:CreateTexture(nil, "HIGHLIGHT")
      r.hl:SetAllPoints()
      r.hl:SetColorTexture(1, 1, 1, 0.1)
      r:SetScript("OnClick", function(s) dropList:Hide(); if s.fn then s.fn(s.id) end end)
      dropList.rows[i] = r
    end
    local it = items[i]
    if it then
      r.id, r.fn = it.id, pick
      r.text:SetText(it.label)
      r.check:SetShown(it.id == current)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 21)
      r:SetPoint("RIGHT", dropList, "RIGHT", -5, 0)
      r:Show()
    else
      r:Hide()
    end
  end
  dropList:SetSize(owner:GetWidth(), #items * 21 + 10)
  dropList:ClearAllPoints()
  dropList:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
  dropList:Show()
end

-- ------------------------------------------------------------------ building blocks
-- a form on frame f: rows are added from the top; form.y is where the next one goes
local ONOFF = { { id = true, label = "On" }, { id = false, label = "Off" } }
local function newForm(f, width)
  local form = { f = f, y = -40, updaters = {}, w = width }
  f.updaters = form.updaters
  local function refreshAll() for _, u in ipairs(form.updaters) do u() end end
  form.refresh = refreshAll
  function form.head(text)
    local h = T.Text(f, 11, T.c.dim)
    h:SetPoint("TOPLEFT", 14, form.y)
    h:SetText(text)
    form.y = form.y - 17
  end
  function form.dropdown(name, items, get, set)
    local n = T.Text(f, 11, T.c.text)
    n:SetPoint("TOPLEFT", 14, form.y - 5)
    n:SetText(name)
    if I.Lang.On() then n:SetWidth((f:GetWidth() or 370) - 170); n:SetWordWrap(false) end
    local b = T.Button(f, "", 136, 22, true)
    b:SetPoint("TOPRIGHT", -14, form.y)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 10, 0)
    if I.Lang.On() then b.label:SetWidth(108); b.label:SetWordWrap(false); b.label:SetJustifyH("LEFT") end
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetTexture(I.MEDIA .. "arrow4")
    b.arrow:SetSize(12, 12)
    b.arrow:SetPoint("RIGHT", -8, 0)
    b.arrow:SetRotation(math.pi)
    b.arrow:SetVertexColor(T.rgba(T.c.gold))
    b:SetScript("OnClick", function(s)
      openDrop(s, items, get(), function(id) set(id); M:ApplyLook(); refreshAll() end)
    end)
    form.updaters[#form.updaters + 1] = function() b.label:SetText(labelOf(items, get())) end
    form.y = form.y - 26
  end
  function form.slider(name, lo, hi, step, get, set, fmt)
    local n = T.Text(f, 11, T.c.text)
    n:SetPoint("TOPLEFT", 14, form.y - 2)
    n:SetText(name)
    local v = T.Text(f, 11, T.c.gold)
    v:SetPoint("TOPRIGHT", -14, form.y - 2)
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(110, 16)
    s:SetPoint("TOPRIGHT", -54, form.y)
    s:EnableMouse(true)
    s.track = s:CreateTexture(nil, "BACKGROUND")
    s.track:SetColorTexture(1, 1, 1, 0.15)
    s.track:SetHeight(4)
    s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local th = s.GetThumbTexture and s:GetThumbTexture()
    if th then th:SetSize(22, 22) end
    s:SetMinMaxValues(lo, hi)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local busy
    s:SetScript("OnValueChanged", function(_, val)
      if busy or type(val) ~= "number" then return end
      val = math.floor(val / step + 0.5) * step
      v:SetText(fmt(val))
      if math.abs((get() or 0) - val) > 0.0001 then set(val); M:ApplyLook() end
    end)
    form.updaters[#form.updaters + 1] = function() busy = true; s:SetValue(get() or lo); busy = nil; v:SetText(fmt(get() or lo)) end
    form.y = form.y - 24
  end
  function form.note(text, lines)
    local n = T.Text(f, 10, T.c.dim)
    n:SetPoint("TOPLEFT", 14, form.y)
    n:SetWidth((f:GetWidth() or width) - 28)
    n:SetWordWrap(true)
    n:SetJustifyH("LEFT")
    n:SetText(text)
    form.y = form.y - (lines or 2) * 13 - 4
  end
  return form
end
local function window(name, title, width)
  if I.Lang.On() then width = width + 70 end           -- (longer words in another language)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(width, 100)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.Panel(f, true)                 -- (solid: the transparency you set never applies to these windows)
  f.title = T.Text(f, 14, T.c.gold)
  f.title:SetPoint("TOPLEFT", 14, -12)
  f.title:SetText(title)
  local close = CreateFrame("Button", nil, f)
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -8, -8)
  close.x = T.Text(close, 15, T.c.dim)
  close.x:SetPoint("CENTER")
  close.x:SetText("x")
  close:SetScript("OnClick", function() f:Hide() end)
  return f
end
local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end

-- ------------------------------------------------------------------ look settings of one thing (layout mode)
local elemWin = {}
-- (a switch each: more clutter than anything else was what players of other arrows asked to turn off - audit 2026-12-26)
local function mapRows(form)
  local function line(key)
    return function() return I.Track.Lined(key == "lineMap" and "map" or "mini") end, function(id)
      if I.db.line == false then I.db.line, I.db.lineMap, I.db.lineMini = true, false, false end
      I.db[key] = id
      if I.Track.RefreshMap then pcall(I.Track.RefreshMap, I.Track) end
    end
  end
  form.dropdown("Line on the world map", ONOFF, line("lineMap"))
  form.dropdown("Line on the minimap", ONOFF, line("lineMini"))
  form.dropdown("Target's pin on the maps", ONOFF, function() return I.db.pins ~= false end, function(id)
    I.db.pins = id
    if I.Track.RefreshMap then pcall(I.Track.RefreshMap, I.Track) end
    if I.Waypoint.Uncover then pcall(I.Waypoint.Uncover, I.Waypoint) end
  end)
end
local elemOpen
local function buildArrowOpts()
  local f = window("EverArrowArrowOptions", "Arrow", 300)
  local form = newForm(f, 300)
  -- (a row of shape buttons: d3 = the 3D looks, else the flat ones; key = the setting it sets)
  local function shapes(names, d3, key)
    local row = {}
    for i = 1, #names do
      local b = CreateFrame("Button", nil, f)
      b:SetSize(42, 42)
      b:SetPoint("TOPLEFT", 14 + (i - 1) * 46, form.y)
      b.bg = T.RFill(b, "bg2S")
      T.Border(b, T.c.line)
      b.tex = b:CreateTexture(nil, "ARTWORK")
      TK.Point(b.tex, 0, 0, d3, i)
      b.tex:SetSize(d3 and 38 or 32, d3 and 38 or 32)
      b.tex:SetPoint("CENTER")
      b.tex:SetVertexColor(0.45, 1, 0.4)
      b:SetScript("OnClick", function() I.db.arrow[key] = i; M:ApplyLook(); form.refresh() end)
      b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(names[i], 1, 1, 1)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      row[i] = b
    end
    form.updaters[#form.updaters + 1] = function()
      for i, b in ipairs(row) do
        T.SetBorderColor(b, T.rgba(((I.db.arrow[key] or 1) == i) and T.c.accent or T.c.line))
      end
    end
    form.y = form.y - 54
    return row
  end
  form.head("3D shape")
  f.styles3d = shapes(TK.ARROWS3D, true, "style3d")
  form.dropdown("3D arrow (points up and down)", ONOFF, function() return I.db.arrow.use3d ~= false end, function(id) I.db.arrow.use3d = id; M:ApplyLook() end)
  form.y = form.y - 4
  form.head("Flat shape (no height known)")
  f.styles = shapes(TK.ARROWS, false, "style")
  form.slider("Size", 0.6, 2.5, 0.05, function() return I.db.arrow.scale or 1 end, function(v) I.db.arrow.scale = v end, pct)
  form.dropdown("Show the arrow", ONOFF, function() return I.db.arrow.shown ~= false end, function(id) I.db.arrow.shown = id end)
  form.dropdown("Lock it in place", ONOFF, function() return I.Panel.Locked() end, function(id) I.Panel.SetLocked(nil, id) end)
  form.y = form.y - 4
  form.head("With it")
  mapRows(form)
  form.dropdown("Light the target up", ONOFF, function() return I.db.glow ~= false end, function(id) I.db.glow = id end)
  form.dropdown("Show the NPC's name plate", ONOFF, function() return I.db.plates ~= false end, function(id) I.db.plates = id; if id == false and TK.PlatesOff then TK.PlatesOff() end end)
  form.dropdown("Skull on quest mobs in view", ONOFF, function() return I.db.mark ~= false end, function(id) I.db.mark = id; if id == false and I.Objectives and I.Objectives.HideMarker then I.Objectives.HideMarker() end end)
  form.y = form.y - 4
  local reset = T.Button(f, "Reset the arrow", 150, 24, true)
  reset:SetPoint("TOPLEFT", 14, form.y)
  reset:SetScript("OnClick", function()
    local a = I.db.arrow
    a.style, a.style3d, a.use3d, a.side, a.dock, a.scale, a.at, a.shown = 1, 1, true, "left", nil, 1, nil, true
    I.db.line, I.db.glow, I.db.lineMap, I.db.lineMini, I.db.pins = true, true, nil, nil, nil
    if I.Layout and I.Layout.AsReset then I.Layout:AsReset(function() M:ApplyLook() end) else M:ApplyLook() end
    form.refresh()
    if I.Layout and I.Layout.Replace then I.Layout:Replace() end
  end)
  form.y = form.y - 32
  f:SetHeight(-form.y + 6)
  return f
end
local function buildCardOpts()
  local f = window("EverArrowCardOptions", "Step card", 300)
  local form = newForm(f, 300)
  local lk = look
  form.head("Look")
  form.dropdown("Theme", T.THEMES, function() return lk().theme or "classic" end, function(id) lk().theme = id end)
  form.dropdown("Borders", T.BORDERS, function() return lk().border or "theme" end, function(id) lk().border = id end)
  form.dropdown("Corners", { { id = "round", label = "Rounded" }, { id = "square", label = "Square" } },
    function() return lk().square and "square" or "round" end, function(id) lk().square = id == "square" end)
  form.slider("Transparency", 0, 0.8, 0.05, function() return 1 - (lk().alpha or 1) end, function(v) lk().alpha = 1 - v end, pct)
  form.slider("Size", 0.6, 1.8, 0.05, function() return I.db.guide.scale or 1 end, function(v) I.db.guide.scale = v end, pct)
  form.y = form.y - 4
  form.head("With it")
  form.dropdown("Sounds", ONOFF, function() return I.db.sound ~= false end, function(id) I.db.sound = id end)
  form.y = form.y - 4
  local reset = T.Button(f, "Reset the step card", 150, 24, true)
  reset:SetPoint("TOPLEFT", 14, form.y)
  reset:SetScript("OnClick", function()
    local l2 = I.db.look
    l2.theme, l2.alpha, l2.border, l2.square = "classic", 1, "theme", false
    I.db.guide.scale, I.db.guide.at, I.db.sound = 1, nil, true
    if I.Layout and I.Layout.AsReset then I.Layout:AsReset(function() M:ApplyLook() end) else M:ApplyLook() end
    form.refresh()
    if I.Layout and I.Layout.Replace then I.Layout:Replace() end
  end)
  form.y = form.y - 32
  f:SetHeight(-form.y + 6)
  return f
end
-- the heads up's settings (the same as Questicus' heads up): in the layout mode's box window and in the
-- settings window (form = any newForm)
local function hudForm(form, redo)
  local h = I.HeadsUp.Cfg
  redo = redo or function() I.HeadsUp:Refresh(); if I.Layout and I.Layout.Refresh then I.Layout:Refresh() end end
  form.dropdown("Show the heads up", ONOFF, function() return h().shown ~= false end, function(id) h().shown = id; redo() end)
  form.head("What it shows")
  for _, it in ipairs(I.HeadsUp.PARTS) do
    form.dropdown(it[2], ONOFF, function() return h()[it[1]] ~= false end, function(id) h()[it[1]] = id; redo() end)
  end
  form.head("Size")
  form.slider("Size", 0.6, 2, 0.05, function() return h().scale or 1 end, function(v) h().scale = v; redo() end, pct)
  form.dropdown("Lock it in place", ONOFF, function() return I.Panel.Locked("headsup") end, function(id) I.Panel.SetLocked("headsup", id) end)
end
M.HudForm = hudForm
local function hudReset(form)
  local h = I.HeadsUp.Cfg()
  h.scale, h.at = 1, nil
  I.HeadsUp:Refresh()
  if form then form.refresh() end
  if I.Layout and I.Layout.Replace then I.Layout:Replace() end
end
local function buildHudOpts()
  local f = window("EverArrowHeadsUpOptions", "Heads up", 300)
  local form = newForm(f, 300)
  form.note("What the arrow says, in a window of its own: move it and choose what it shows. While it is on, the arrow shows only the arrow.", 3)
  hudForm(form)
  form.dropdown("Show the step card", ONOFF, function() return I.db.guide.shown ~= false end,
    function(id) I.db.guide.shown = id; if I.Guide and I.Guide.ApplyShown then I.Guide:ApplyShown() end end)
  form.y = form.y - 4
  local reset = T.Button(f, "Reset the heads up", 150, 24, true)
  reset:SetPoint("TOPLEFT", 14, form.y)
  reset:SetScript("OnClick", function() hudReset(form) end)
  form.y = form.y - 32
  f:SetHeight(-form.y + 6)
  return f
end
local function buildPopupOpts()
  local f = window("EverArrowPopupOptions", "Objective pop-up", 300)
  local form = newForm(f, 300)
  local pc = function() return I.Objectives.PopupCfg() end
  form.note("Asks to wait and time a respawn nobody has timed yet.", 2)
  form.dropdown("Offer to time respawns", ONOFF, function() return I.db.calib ~= false end, function(id) I.db.calib = id end)
  form.slider("Size", 0.6, 1.8, 0.05, function() return pc().scale or 1 end, function(v)
    pc().scale = v; I.Objectives.PopupApply()
    if I.Layout and I.Layout.Refresh then I.Layout:Refresh() end
  end, pct)
  form.y = form.y - 4
  local reset = T.Button(f, "Reset the pop-up", 150, 24, true)
  reset:SetPoint("TOPLEFT", 14, form.y)
  reset:SetScript("OnClick", function()
    I.db.popup = nil
    I.Objectives.PopupCfg(); I.Objectives.PopupApply(); form.refresh()
    if I.Layout and I.Layout.Replace then I.Layout:Replace() end
  end)
  form.y = form.y - 32
  f:SetHeight(-form.y + 6)
  return f
end
-- the bar / the dial (Panel.lua)
local panelForm
local function styleRow(form) form.dropdown("Arrow and steps", I.Panel.STYLES, function() return I.Panel.Style() end, function(id) I.Panel.SetStyle(id) end) end
local function buildPanelOpts()
  local f = window("EverArrowPanelOptions", "Arrow and steps", 300)
  local form = newForm(f, 300)
  local c, lk = I.Panel.Cfg, look
  styleRow(form)
  form.note("One bar, a dial, or the three separate windows from before.", 2)
  form.slider("Size (bar, dial)", 0.6, 2, 0.05, function() return I.Panel.Scale() end, function(v) I.Panel.SetScale(v) end, pct)
  form.dropdown("Lock it in place", ONOFF, function() return I.Panel.Locked() end, function(id) I.Panel.SetLocked(nil, id) end)
  form.dropdown("Arrow on the bar", { { id = "left", label = "Left" }, { id = "right", label = "Right" } }, function() return c().side == "right" and "right" or "left" end,
    function(id) c().side = id end)
  form.dropdown("3D arrow (bar, dial)", ONOFF, function() return I.db.arrow.use3d ~= false end, function(id) I.db.arrow.use3d = id end)
  form.dropdown("Theme (dial)", T.THEMES, function() return lk().theme or "classic" end, function(id) lk().theme = id end)
  form.slider("Transparency (dial)", 0, 0.8, 0.05, function() return 1 - (lk().alpha or 1) end, function(v) lk().alpha = 1 - v end, pct)
  form.y = form.y - 4
  local reset = T.Button(f, "Reset", 150, 24, true)
  reset:SetPoint("TOPLEFT", 14, form.y)
  reset:SetScript("OnClick", function()
    local p = c()
    p.at, p.scale, p.locked, p.side = {}, {}, nil, nil
    if I.Layout and I.Layout.AsReset then I.Layout:AsReset(function() M:ApplyLook() end) else M:ApplyLook() end
    form.refresh()
    if I.Layout and I.Layout.Replace then I.Layout:Replace() end
  end)
  form.y = form.y - 32
  f:SetHeight(-form.y + 6)
  panelForm = f
  return f
end
local BUILD = { panel = buildPanelOpts, arrow = buildArrowOpts, guide = buildCardOpts, headsup = buildHudOpts, popup = buildPopupOpts }
function M:ElementOpen() return elemOpen end
function M:CloseElementOptions()
  for _, w in pairs(elemWin) do w:Hide() end
  if dropList then dropList:Hide() end
  elemOpen = nil
end
-- open (or close, when it is open already) the look settings of the arrow / the step card beside its box
function M:ElementOptions(key, anchor)
  if not BUILD[key] then return end
  if elemOpen == key then M:CloseElementOptions() return end
  M:CloseElementOptions()
  local f = elemWin[key]
  if not f then
    f = BUILD[key]()
    elemWin[key] = f
    f:SetScript("OnHide", function()
      if dropList then dropList:Hide() end
      if elemOpen == key then elemOpen = nil; if I.Layout and I.Layout.Select then I.Layout:Select(nil) end end
    end)
  end
  for _, u in ipairs(f.updaters) do u() end
  f:ClearAllPoints()
  -- under its box; above it when there is no room below; kept on the screen
  local s = anchor and anchor.GetEffectiveScale and (anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()) or 1
  local bottom = anchor and anchor:GetBottom() and anchor:GetBottom() * s or nil
  local cx = anchor and anchor:GetCenter()
  if bottom and cx then
    local x = cx * s
    if bottom - 46 > f:GetHeight() then
      f:SetPoint("TOP", UIParent, "BOTTOMLEFT", x, bottom - 40)      -- (below the example's distance / name lines)
    else
      f:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, (anchor:GetTop() or 0) * s + 22)
    end
  else
    f:SetPoint("CENTER")
  end
  elemOpen = key
  f:Show()
end

I:On("IN_READY", function() M:ApplyLook() end)
I:Command("reset", "put the arrow and the step card back where they started", function()
  if I.Layout and I.Layout.Reset then I.Layout:Reset() end
  I:Print("Arrow and step card are back where they started.")
end)
