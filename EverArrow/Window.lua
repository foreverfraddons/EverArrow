-- EverArrow's settings window: one window with its parts at the left, a search box, and an example at the right that changes as you do.
-- User 2026-12-27: "A for settings" (of the designs drawn on 2026-12-26: "the settings window ... needs cleaned up really badly"). It took the place of
-- five windows that led into each other; every setting they had is here once. In the layout mode a click on a thing still opens that thing's own small
-- box beside it (Settings.lua). It wears the bar's look: Questicus' colours, letters and corners (Panel.lua, P.Kit).
local I = EverArrow
local T, TK, P, M = I.T, I.Track, I.Panel, I.Menu
local K = P.Kit
local S = { pages = {}, order = {} }
I.Settings = S

local W, H, NAV, TOP = 950, 634, 176, 34
local win, page, results
local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end

-- ------------------------------------------------------------------ building blocks
local function tint(o, key) o.lk = key; K.shade(o) end          -- (another of the look's colours)
local function tex(f, key, layer, sub)
  local t = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
  t:SetTexture("Interface\\Buttons\\WHITE8x8")
  return K.wear(t, key)
end
local function tip(b, text)
  b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(I.Tr(text), 1, 1, 1, 1, true); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function button(f, label, w, h, plain)
  local b = CreateFrame("Button", nil, f)
  b.box = K.round(b, "track", 4)
  if plain then b.box:SetShown(false) end
  b.hl = K.round(b, nil, 4, "HIGHLIGHT", 0); b.hl:SetVertexColor(1, 1, 1, 0.1)
  b.label = K.word(b, 13, plain and "dim" or "text", false, "CENTER"); b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetSize(math.max(w, math.ceil(b.label:GetStringWidth() or 0) + 24), h or 28)
  return b
end
local function switch(f, get, set)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(42, 22)
  b.l = b:CreateTexture(nil, "ARTWORK", nil, 0); b.r = b:CreateTexture(nil, "ARTWORK", nil, 0)
  for _, e in ipairs({ { b.l, "LEFT" }, { b.r, "RIGHT" } }) do e[1]:SetTexture(I.MEDIA .. "disc"); e[1]:SetSize(22, 22); e[1]:SetPoint(e[2]); K.wear(e[1], "track") end
  b.m = tex(b, "track", "ARTWORK", 1); b.m:SetPoint("TOPLEFT", 11, 0); b.m:SetPoint("BOTTOMRIGHT", -11, 0)
  b.knob = b:CreateTexture(nil, "ARTWORK", nil, 3); b.knob:SetTexture(I.MEDIA .. "disc"); b.knob:SetSize(16, 16); K.wear(b.knob, "dim")
  function b.Refresh()
    b.on = get() and true or false
    for _, t in ipairs({ b.l, b.r, b.m }) do tint(t, b.on and "accent" or "track") end
    tint(b.knob, b.on and "ink" or "dim")
    b.knob:ClearAllPoints(); b.knob:SetPoint("CENTER", b, b.on and "RIGHT" or "LEFT", b.on and -11 or 11, 0)
  end
  b:SetScript("OnClick", function() set(not b.on); S.Changed() end)
  return b
end
-- a few choices side by side, the one that counts filled
local function choice(f, items, get, set)
  local s = CreateFrame("Frame", nil, f)
  K.round(s, "bg", 4)
  s.b = {}
  local x = 3
  for k, it in ipairs(items) do
    local b = CreateFrame("Button", nil, s)
    b.box = K.round(b, "accent", 4)
    b.label = K.word(b, 13, "dim", false, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(it.label)
    b.label:SetShadowColor(0, 0, 0, 0)
    b:SetSize(math.max(46, math.ceil(b.label:GetStringWidth() or 0) + 22), 24)
    b:SetPoint("LEFT", x, 0)
    x = x + b:GetWidth()
    b:SetScript("OnClick", function() set(it.id); S.Changed() end)
    b.id = it.id
    s.b[k] = b
  end
  s:SetSize(x + 3, 30)
  function s.Refresh()
    local cur = get()
    for _, b in ipairs(s.b) do local on = b.id == cur; b.on = on; b.box:SetShown(on); tint(b.label, on and "ink" or "dim") end
  end
  return s
end
local function slider(f, r)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(270, 20)
  local s = CreateFrame("Slider", nil, h)
  h.bar = s
  s:SetOrientation("HORIZONTAL"); s:SetSize(214, 20); s:SetPoint("LEFT"); s:EnableMouse(true)
  s.groove = tex(s, "track"); s.groove:SetHeight(4); s.groove:SetPoint("LEFT"); s.groove:SetPoint("RIGHT")
  s.full = tex(s, "accent", "BORDER"); s.full:SetHeight(4); s.full:SetPoint("LEFT")
  s:SetThumbTexture(I.MEDIA .. "disc")
  local th = s.GetThumbTexture and s:GetThumbTexture()
  if th then th:SetSize(16, 16); K.wear(th, "accent") end
  h.value = K.word(h, 14, "gold", true, "RIGHT"); h.value:SetPoint("RIGHT")
  s:SetMinMaxValues(r.lo, r.hi); s:SetValueStep(r.step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  local busy
  local function show(v)
    h.value:SetText((r.fmt or pct)(v))
    s.full:SetWidth(math.max(1, 8 + (214 - 16) * math.max(0, math.min(1, (v - r.lo) / (r.hi - r.lo)))))
  end
  s:SetScript("OnValueChanged", function(_, v)
    if busy or type(v) ~= "number" then return end
    v = math.max(r.lo, math.min(r.hi, math.floor(v / r.step + 0.5) * r.step))
    show(v)
    if math.abs((r.get() or 0) - v) > 0.0001 then r.set(v); S.Changed(true) end
  end)
  function h.Refresh() local v = r.get() or r.lo; busy = true; s:SetValue(v); busy = nil; show(v) end
  return h
end
-- a row of arrow shapes (d3 = the 3D ones); key = the setting it is
local function shapes(f, names, d3, key)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(#names * 46 - 4, 42)
  h.b = {}
  for i, name in ipairs(names) do
    local b = CreateFrame("Button", nil, h)
    b:SetSize(42, 42); b:SetPoint("LEFT", (i - 1) * 46, 0)
    K.round(b, "bg", 4); b.edge = K.round(b, "accent", 4, "BORDER", 7, true)
    b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetPoint("CENTER"); b.tex:SetSize(d3 and 38 or 30, d3 and 38 or 30)
    TK.Point(b.tex, 0, 0, d3, i); b.tex:SetVertexColor(0.373, 0.878, 0.478)
    b:SetScript("OnClick", function() I.db.arrow[key] = i; S.Changed() end)
    tip(b, name)
    h.b[i] = b
  end
  function h.Refresh() for i, b in ipairs(h.b) do b.edge:SetShown((I.db.arrow[key] or 1) == i) end end
  return h
end

-- ------------------------------------------------------------------ what there is
-- a page: { cards }; a card: { title, when, rows }; a row: { t = kind, l = its name, n = a line under it, find = more words for the search,
-- when = shown only then, why = what the search says when it isn't }
local db = function() return I.db end
local look = function() if type(I.db.look) ~= "table" then I.db.look = {} end return I.db.look end
local function flag(key, after)
  return function() return db()[key] ~= false end, function(on) db()[key] = on; if after then after(on) end end
end
local function sw(l, get, set, more) local r = { t = "switch", l = l, get = get, set = set }; for k, v in pairs(more or {}) do r[k] = v end return r end
local dial = function() return P.Style() == "dial" end
local barOn = function() return P.Style() == "bar" end
local both = function() return P.On() end
local three = function() return not P.On() end
local tinted = function() return P.Style() ~= "bar" end
local use3d = function() return TK.Use3D() end
local flat = function() return not barOn() end
local WHY3 = "With separate windows"
local function redraw() if TK.RefreshMap then pcall(TK.RefreshMap, TK) end end
local function line(key)
  return function() return TK.Lined(key == "lineMap" and "map" or "mini") end, function(on)
    if I.db.line == false then I.db.line, I.db.lineMap, I.db.lineMini = true, false, false end
    I.db[key] = on; redraw()
  end
end
local hud = function() return I.HeadsUp.Cfg() end
local function hudSet(key) return function(v) hud()[key] = v; I.HeadsUp:Refresh() end end

-- the three ways, drawn
local function styles(f)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(480, 92)
  h.b = {}
  for k, st in ipairs(P.STYLES) do
    local b = CreateFrame("Button", nil, h)
    b:SetSize(152, 92); b:SetPoint("LEFT", (k - 1) * 164, 0)
    K.round(b, "bg", 5); b.edge = K.round(b, "accent", 5, "BORDER", 7, true)
    b.label = K.word(b, 13, "text", false, "CENTER"); b.label:SetPoint("BOTTOM", 0, 9); b.label:SetText(st.label)
    local function part(w, hh, x, y, key, r) local p = CreateFrame("Frame", nil, b); p:SetSize(w, hh); p:SetPoint("CENTER", b, "TOP", x, -36 + y); p:EnableMouse(false); K.round(p, key, r or 2); return p end
    local function arrow(z, x, y) local t = CreateFrame("Frame", nil, b); t:SetSize(z, z); t:SetPoint("CENTER", b, "TOP", x, -36 + y); t:EnableMouse(false)
      t.t = t:CreateTexture(nil, "OVERLAY"); t.t:SetAllPoints(); t.t:SetTexture(I.MEDIA .. "pn_arrow"); t.t:SetVertexColor(0.373, 0.878, 0.478) end
    if st.id == "bar" then
      part(124, 32, 0, 0, "track", 4); arrow(22, -46, 0); part(46, 5, -6, 5, "gold"); part(32, 4, -13, -5, "dim"); part(18, 6, 46, 0, "text")
    elseif st.id == "dial" then
      local d = CreateFrame("Frame", nil, b); d:SetSize(50, 50); d:SetPoint("CENTER", b, "TOP", 0, -36); d:EnableMouse(false)
      local t = d:CreateTexture(nil, "ARTWORK", nil, 0); t:SetTexture(I.MEDIA .. "dl_ring64"); t:SetAllPoints(); K.wear(t, "track")
      local c = CreateFrame("Frame", nil, d); c:SetSize(25, 50); c:SetPoint("RIGHT"); c:EnableMouse(false); if c.SetClipsChildren then c:SetClipsChildren(true) end
      local g = c:CreateTexture(nil, "ARTWORK", nil, 1); g:SetTexture(I.MEDIA .. "dl_half64"); g:SetSize(50, 50); g:SetPoint("CENTER", d, "CENTER"); g:SetRotation(math.rad(45)); g:SetVertexColor(0.373, 0.878, 0.478)
      arrow(26, 0, 1)
    else
      arrow(24, -48, 0); part(78, 20, 22, 14, "track", 3); part(48, 4, 12, 14, "gold"); part(78, 20, 22, -12, "track", 3); part(36, 4, 6, -12, "dim")
    end
    b:SetScript("OnClick", function() P.SetStyle(st.id); S.Changed() end)
    b.id = st.id
    h.b[k] = b
  end
  function h.Refresh() for _, b in ipairs(h.b) do local on = b.id == P.Style(); b.on = on; b.edge:SetShown(on); tint(b.label, on and "text" or "dim") end end
  return h
end
local function colours(f)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(480, 56)
  h.b = {}
  for k, th in ipairs(T.THEMES) do
    local b = CreateFrame("Button", nil, h)
    b:SetSize(88, 56); b:SetPoint("LEFT", (k - 1) * 98, 0)
    b.a = b:CreateTexture(nil, "ARTWORK"); b.a:SetTexture("Interface\\Buttons\\WHITE8x8"); b.a:SetPoint("TOPLEFT", 3, -3); b.a:SetSize(50, 26)
    b.c = b:CreateTexture(nil, "ARTWORK"); b.c:SetTexture("Interface\\Buttons\\WHITE8x8"); b.c:SetPoint("LEFT", b.a, "RIGHT"); b.c:SetSize(32, 26)
    local ring = CreateFrame("Frame", nil, b); ring:SetPoint("TOPLEFT"); ring:SetSize(88, 32); ring:EnableMouse(false)
    b.edge = K.round(ring, "accent", 4, "BORDER", 7, true)
    b.label = K.word(b, 12, "dim", false, "CENTER"); b.label:SetPoint("BOTTOM", 0, 4)
    b:SetScript("OnClick", function() look().theme = th.id; S.Changed() end)
    b.id, b.th = th.id, th
    h.b[k] = b
  end
  function h.Refresh()
    for _, b in ipairs(h.b) do
      local on = (look().theme or "classic") == b.id
      b.on = on
      b.edge:SetShown(on); tint(b.label, on and "text" or "dim")
      -- (the first: the design's own colours on the dial, the warm ones on the separate windows)
      local bg, c = b.th.c and b.th.c.bg, b.th.c and b.th.c.gold
      if not bg then if P.On() then bg, c = K.LK.bg, K.LK.gold else bg, c = T.CLASSIC.bg, T.CLASSIC.gold end end
      b.label:SetText(b.th.c and b.th.label or P.On() and "Questicus" or "Classic")
      b.a:SetVertexColor(bg[1], bg[2], bg[3], 1); b.c:SetVertexColor(c[1], c[2], c[3], 1)
    end
  end
  return h
end
-- the see-through map's key
local function glassKey(f)
  local GL = I.DungeonGlass
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(200, 28)
  h.key = button(h, "", 130, 28); h.key:SetPoint("RIGHT", -66, 0)
  h.clear = button(h, "Clear", 60, 28); h.clear:SetPoint("RIGHT")
  h.said = K.word(h, 12, "dim", false, "RIGHT"); h.said:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT", 0, -3)
  local function show(msg)
    h.said:SetText(msg or "")
    h.key.label:SetText(h.key.catching and "..." or GL.Key() or "Not set")
    h.clear:SetShown(GL.Key() ~= nil)
  end
  h.key:SetScript("OnClick", function(b) GL.CatchKey(b, show) end)
  h.clear:SetScript("OnClick", function() if GL.ClearKey() then show() else show("Not in a fight - try again after it.") end end)
  h:SetScript("OnHide", function() if h.key.catching then h.key.catching() end end)
  I:On("PLAYER_REGEN_DISABLED", function() if h.key.catching then h.key.catching("Not in a fight - try again after it.") end end)
  function h.Refresh() if not h.key.catching then show() end end
  return h
end

local function resetLook()
  local l, p, a = look(), P.Cfg(), I.db.arrow
  if P.On() then
    local st = P.Style()
    p.at[st], p.scale[st], p.locked, p.fight = nil, nil, nil, nil
    if st == "bar" then p.side = nil else l.theme, l.alpha = "classic", 1 end
    a.use3d, a.style3d = true, 1
    if st == "dial" then a.style = 1 end
  else
    a.style, a.style3d, a.use3d, a.side, a.dock, a.scale, a.at, a.shown, a.locked = 1, 1, true, "left", nil, 1, nil, true, nil
    l.theme, l.alpha, l.border, l.square = "classic", 1, "theme", false
    I.db.guide.scale, I.db.guide.at, I.db.guide.shown = 1, nil, true
    local h = hud()
    h.scale, h.at, h.shown, h.locked = 1, nil, true, nil
    for _, it in ipairs(I.HeadsUp.PARTS) do h[it[1]] = nil end
    if I.Guide.ApplyShown then I.Guide:ApplyShown() end
    if TK.ArrowShown then TK.ArrowShown() end
  end
  -- (what is on the screen now goes back to its place at once)
  for _, e in ipairs(I.Layout and I.Layout.Apply and I.Layout.ELEMS or {}) do pcall(I.Layout.Apply, e) end
  I.db.popup, I.db.sound = nil, true
  I.Objectives.PopupCfg(); I.Objectives.PopupApply()
  I.HeadsUp:Refresh()
end

local function define()
  local GL, DM = I.DungeonGlass, I.DungeonMap
  local function add(id, label, def) def.id, def.label = id, label; S.pages[id] = def; S.order[#S.order + 1] = def end
  local parts = {}
  for _, it in ipairs(I.HeadsUp.PARTS) do parts[#parts + 1] = sw(it[2], function() return hud()[it[1]] ~= false end, hudSet(it[1]), { find = "Heads up" }) end
  local headsup = {
    sw("Show the heads up", function() return hud().shown ~= false end, hudSet("shown")),
    { t = "slider", l = "Size", find = "Heads up", lo = 0.6, hi = 2, step = 0.05, get = function() return hud().scale or 1 end, set = hudSet("scale") },
    sw("Lock it in place", function() return P.Locked("headsup") end, function(on) P.SetLocked("headsup", on) end, { find = "Heads up" }),
  }
  for _, r in ipairs(parts) do headsup[#headsup + 1] = r end
  add("look", "Look", { side = true, cards = {
    { title = "How the arrow looks", rows = { { t = "own", l = "How the arrow looks", find = "One bar, Dial, Separate windows, Arrow and steps", build = styles } } },
    { when = both, why = "With the bar or the dial", rows = {
      { t = "slider", l = "Size", lo = 0.6, hi = 2, step = 0.05, get = function() return P.Scale() end, set = function(v) P.SetScale(v) end },
      sw("Lock it in place", function() return P.Locked() end, function(on) P.SetLocked(nil, on) end),
      { t = "choice", l = "Arrow on the bar", when = barOn, why = "With the bar", items = { { id = "left", label = "Left" }, { id = "right", label = "Right" } },
        get = function() return P.Cfg().side == "right" and "right" or "left" end, set = function(id) P.Cfg().side = id end },
      sw("Hide it in a fight", function() return P.Cfg().fight == true end, function(on) P.Cfg().fight = on or nil end) } },
    { title = "Arrow", when = three, why = WHY3, rows = {
      sw("Show the arrow", function() return I.db.arrow.shown ~= false end, function(on) I.db.arrow.shown = on end),
      { t = "slider", l = "Size", find = "Arrow", lo = 0.6, hi = 2.5, step = 0.05, get = function() return I.db.arrow.scale or 1 end, set = function(v) I.db.arrow.scale = v end },
      sw("Lock it in place", function() return P.Locked() end, function(on) P.SetLocked(nil, on) end, { find = "Arrow", n = "The step card too" }) } },
    { title = "Shape", rows = {
      sw("3D arrow", function() return I.db.arrow.use3d ~= false end, function(on) I.db.arrow.use3d = on end, { n = "Tips up and down with the way" }),
      { t = "own", l = "3D shape", inline = true, when = use3d, why = "With the 3D arrow", build = function(f) return shapes(f, TK.ARROWS3D, true, "style3d") end },
      { t = "own", l = "Flat shape", n = "Where your height isn't known", inline = true, when = flat, why = "Not on the bar", build = function(f) return shapes(f, TK.ARROWS, false, "style") end } } },
    { title = "Colours", when = tinted, why = "Not on the bar", rows = {
      { t = "own", l = "Colours", find = "Theme", build = colours },
      { t = "slider", l = "Transparency", lo = 0, hi = 0.8, step = 0.05, get = function() return 1 - (look().alpha or 1) end, set = function(v) look().alpha = 1 - v end },
      { t = "choice", l = "Borders", when = three, why = WHY3, items = T.BORDERS, get = function() return look().border or "theme" end, set = function(id) look().border = id end },
      { t = "choice", l = "Corners", when = three, why = WHY3, items = { { id = false, label = "Rounded" }, { id = true, label = "Square" } }, get = function() return look().square == true end, set = function(id) look().square = id end } } },
    { title = "Step card", when = three, why = WHY3, rows = {
      sw("Show the step card", function() return I.db.guide.shown ~= false end, function(on) I.db.guide.shown = on; if I.Guide.ApplyShown then I.Guide:ApplyShown() end end),
      { t = "slider", l = "Size", find = "Step card", lo = 0.6, hi = 1.8, step = 0.05, get = function() return I.db.guide.scale or 1 end, set = function(v) I.db.guide.scale = v end } } },
    { title = "Heads up", when = three, why = WHY3, rows = headsup },
    { title = "Sounds and pop-ups", rows = {
      sw("Sounds", flag("sound")),
      { t = "slider", l = "Size of the objective pop-up", lo = 0.6, hi = 1.8, step = 0.05, get = function() return I.Objectives.PopupCfg().scale or 1 end,
        set = function(v) I.Objectives.PopupCfg().scale = v; I.Objectives.PopupApply() end } } },
  } })
  add("way", "Getting there", { cards = {
    { title = "On foot", rows = {
      { t = "choice", l = "Steps", n = "Smart shows them only when the way has more than one", find = "How", items = { { id = "smart", label = "Smart" }, { id = "guide", label = "Always" }, { id = "waypoint", label = "Arrow only" } },
        get = function() return I.db.mode or "smart" end, set = function(id) I.db.mode = id end },
      { t = "choice", l = "Stick to the roads", items = { { id = "always", label = "Always" }, { id = "ask", label = "Ask on long walks" }, { id = "never", label = "Never" } },
        get = function() return I.db.roads or "ask" end, set = function(id) I.db.roads = id; if I.Nav and I.Nav.RoadsChanged then I.Nav.RoadsChanged() end end },
      -- (user 2027-01-02: round the other side's towns)
      { t = "choice", l = "Enemy towns on the way", n = "It asks only while \"Warn before dangerous places\" is on", items = { { id = "avoid", label = "Go around" }, { id = "ask", label = "Ask" }, { id = "never", label = "Go through" } },
        get = function() return I.db.towns or "ask" end, set = function(id) I.db.towns = id; I.Nav.TownsChanged() end } } },
    { title = "Faster ways", rows = {
      -- (user 2026-12-25: "Add option to turn off hearthstone in routing")
      { t = "choice", l = "Hearthstone", items = { { id = true, label = "Use it" }, { id = "now", label = "Not for 30 min" }, { id = false, label = "Never" } },
        get = function() local o = I.Travel:HearthOff(); if o == "now" then return o end return o == nil end,
        set = function(id) if id == "now" then I.Travel:HearthNotNow() else I.Travel:SetHearth(id) end end },
      { t = "choice", l = "At the flight master", n = "Fly by itself: hold Shift to choose yourself", items = { { id = "button", label = "Show a button" }, { id = "auto", label = "Fly by itself" }, { id = "off", label = "Nothing" } },
        get = function() return I.Fly.Mode() end, set = function(id) I.db.fly = id end },
      { t = "button", l = "Portals of your party's mage", n = "Only while you're in a group with one", b = "Pick cities", fn = function() I.Portals.Toggle() end } } },
    { title = "At the target", rows = {
      sw("Skull on quest mobs in view", flag("mark", function(on) if not on and I.Objectives.HideMarker then I.Objectives.HideMarker() end end)),
      sw("Offer to time respawns", flag("calib")) } },
    { rows = { { t = "note", l = "Keys for skipping a step, another way and stopping: the game's Options, Keybindings, AddOns. A controller's buttons can be set there too.", find = "Keybindings" } } },
  } })
  add("maps", "Maps", { cards = {
    { title = "World map and minimap", rows = {
      sw("Line on the world map", line("lineMap")),
      sw("Line on the minimap", line("lineMini")),
      sw("Target's pin on the maps", flag("pins", function() redraw(); if I.Waypoint.Uncover then pcall(I.Waypoint.Uncover, I.Waypoint) end end)),
      sw("Stairs on the maps", flag("stairs", function() if I.FloorPins then I.FloorPins:Refresh() end end)) } },
    { title = "In the world", rows = {
      sw("Light the target up", flag("glow")),
      sw("Show the NPC's name plate", flag("plates", function(on) if not on and TK.PlatesOff then TK.PlatesOff() end end)) } },
  } })
  -- (user 2026-12-29: "a togglable option that puts a moveable button on the screen or minimap(user choice)")
  local PT = I.PublicTransportation
  add("transport", "Public Transportation", { cards = {
    { title = "Public Transportation", rows = {
      { t = "note", l = "A button that shows where the boats, zeppelins and the Deeprun Tram are, and when they come and leave. At a dock and on board it counts down by itself." },
      sw("Show the button", PT.On, PT.Set),
      { t = "choice", l = "Where it sits", n = "Drag it to move it", items = { { id = "screen", label = "Screen" }, { id = "minimap", label = "Minimap" } },
        get = function() return PT.Cfg().place == "minimap" and "minimap" or "screen" end, set = function(id) PT.Cfg().place = id; PT.Refresh() end },
      { t = "slider", l = "Size of the button", n = "On the screen", lo = 0.6, hi = 2, step = 0.05, get = function() return PT.Cfg().size or 1 end, set = PT.SetSize },
      { t = "slider", l = "Size of the timetable", lo = 0.6, hi = 1.5, step = 0.05, get = PT.Scale, set = function(v) PT.Cfg().board = v end },
      sw("Lock it in place", function() return PT.Cfg().locked == true end, function(on) PT.Cfg().locked = on or nil end, { find = "Public Transportation" }),
      sw("The other faction's too", function() return PT.Cfg().both ~= false end, function(on) PT.Cfg().both = on end),
      { t = "button", l = "Its place and sizes as at first", b = "Reset", fn = PT.Reset } } },
    { title = "Times", rows = {
      sw("Share times with guild and group", function() return I.db.shipShare ~= false end, function(on) I.db.shipShare = on end, { n = "Whoever rode one tells the others with EverArrow" }) } },
  } })
  add("warn", "Warnings", { cards = { { rows = {
    sw("Warn before dangerous places", flag("danger")),
    sw("Boat and zeppelin alarm", flag("shipAlarm")) } } } })
  add("glow", "Highlights", { host = function(f) return I.Glow.Page(f) end,
    find = { "Highlights on", "Effect", "Size", "Intensity", "Up / down", "Text size", "Show the name", "Show the icon", "Light up (this character)", "Hide the light", "Fade out when this close", "Fade in from", "Detection", "Range",
      "Interact key", "Ignore the object in front of me", "Pass behind my character", "Two gathering professions" } })
  add("dungeon", "Dungeons", { cards = {
    { title = "Dungeon map", rows = { sw("Dungeon map over the minimap", function() return DM.MiniOn() end, function(on) DM.SetMini(on) end) } },
    { title = "See-through map", rows = {
      sw("See-through map in dungeons", GL.On, function(on) GL.Set(on) end),
      { t = "slider", l = "Size", find = "See-through map", lo = GL.MIN, hi = GL.MAX, step = 5, fmt = function(v) return v .. "%" end, get = GL.Size, set = GL.SetSize },
      { t = "slider", l = "Transparency", find = "See-through map", lo = 0, hi = 90, step = 5, fmt = function(v) return v .. "%" end, get = GL.Clear, set = GL.SetClear },
      sw("Boss names", function() return GL.Cfg().names ~= false end, GL.SetNames, { find = "See-through map" }),
      sw("Hide it during fights", function() return GL.Cfg().fights == true end, GL.SetFights, { find = "See-through map" }),
      { t = "own", l = "Its key", find = "See-through map, Keybindings", inline = true, tall = 46, build = glassKey },
      { t = "button", l = "Its place and size on the screen", b = "Move it", fn = function() S.Close(); GL.Options(true) end },
      { t = "button", l = "Its size, place and look as at first", b = "Reset", fn = GL.Reset } } },
  } })
  add("points", "Waypoints", { host = function(f) local h = CreateFrame("Frame", nil, f); h:SetPoint("TOPLEFT"); h:SetSize(W - NAV, H - TOP); I.Points.Page(h, 21, W - NAV - 32); return h end,
    show = function(h) h.draw() end, find = { "My waypoints", "Paste a list", "Clear all" } })
  add("guides", "Guides and sharing", { cards = {
    { title = "What it follows", rows = {
      sw("Follow map pins and quests", flag("follow", function() if I.Providers then I.Providers:ReadGame() end end)),
      sw("Follow other guides", flag("guides")),
      sw("Do TomTom's job", flag("tomtom", function(on) if on and I.Providers then I.Providers:StandIn() elseif not on then I:Print("Off after the next /reload.") end end)) } },
    { title = "Sharing", rows = { sw("Share with ForeverDB", flag("share", function() if I.Share then I.Share:Hand() end end)) } },
  } })
  -- (Intro.lua: the first walk again, and the cards that explain a thing the first time it comes up)
  local IN = I.Intro
  local list = {}
  for k, d in ipairs(IN.TIPS) do
    list[k] = { t = "own", l = d.name, inline = true, find = "Guide, Tips", build = function(f)
      local h = CreateFrame("Frame", nil, f)
      h:SetSize(360, 30)
      h.show = button(h, "Show", 70, 28); h.show:SetPoint("RIGHT")
      h.show:SetScript("OnClick", function() S.Close(); IN.ShowTip(d.id, true) end)
      h.said = K.word(h, 13, "dim", false, "RIGHT"); h.said:SetPoint("RIGHT", h.show, "LEFT", -14, 0); h.said:SetWidth(270)
      function h.Refresh()
        if IN.Store().seen[d.id] then h.said:SetText(IN.Now(d.id)); tint(h.said, "text")
        else h.said:SetText("Comes up when you get there"); tint(h.said, "dim") end
      end
      return h
    end }
  end
  add("tips", "Guide and tips", { cards = {
    { rows = { { t = "button", l = "The first walk", n = "How the arrow works, and how it looks", b = "Walk it again", fn = function() IN.Start() end } } },
    { title = "The first time something comes up", rows = { sw("Explain new things as I play", IN.TipsOn, function(on) IN.SetTips(on) end) } },
    { title = "What it explains", rows = list },
  } })
  S.pages.guides.cards[1].rows[2].n = "Guidelime, OpenXP, Dugi and Zygor: the step their own arrow shows. RestedXP and Questie work as before."
end

-- ------------------------------------------------------------------ drawing a page
local function buildRow(f, r, cw)
  local h = CreateFrame("Frame", nil, f)
  r.f = h
  h:SetWidth(cw)
  h.mark = K.round(h, nil, 4, "BACKGROUND", -5); h.mark:SetVertexColor(1, 1, 1, 0.12); h.mark:SetShown(false)
  if r.t == "note" then
    h.text = K.word(h, 13, "dim"); h.text:SetWordWrap(true); h.text:SetWidth(cw); h.text:SetPoint("TOPLEFT", 0, -4); h.text:SetText(r.l)
    r.height = function() return (h.text:GetStringHeight() or 16) + 10 end
    return
  end
  local c
  if r.t == "switch" then c = switch(h, r.get, r.set)
  elseif r.t == "choice" then c = choice(h, r.items, r.get, r.set)
  elseif r.t == "slider" then c = slider(h, r)
  elseif r.t == "button" then c = button(h, r.b, 96, 28); c:SetScript("OnClick", function() r.fn(); S.Changed() end)
  else c = r.build(h) end
  r.c = c
  local ch = c:GetHeight()
  if r.t == "own" and not r.inline then c:SetPoint("TOPLEFT", 0, -4); r.height = function() return ch + 10 end return end
  h.text = K.word(h, 14, "text"); h.text:SetWordWrap(true); h.text:SetWidth(cw - c:GetWidth() - 16); h.text:SetText(r.l)
  if r.n then h.note = K.word(h, 12, "dim"); h.note:SetWordWrap(true); h.note:SetWidth(cw - c:GetWidth() - 16); h.note:SetText(r.n) end
  r.height = function()
    local th = h.text:GetStringHeight() or 16
    local nh = h.note and (h.note:GetStringHeight() or 14) + 2 or 0
    local full = math.max(r.tall or 0, ch + 8, th + nh + 14)
    local head = r.tall and ch + 8 or full
    h.text:ClearAllPoints(); h.text:SetPoint("TOPLEFT", 0, -(head - th - nh) / 2)
    if h.note then h.note:ClearAllPoints(); h.note:SetPoint("TOPLEFT", h.text, "BOTTOMLEFT", 0, -2) end
    c:ClearAllPoints(); c:SetPoint("RIGHT", h, "TOPRIGHT", 0, -head / 2)
    return full
  end
end
local function buildPage(p)
  local f = CreateFrame("Frame", nil, win.body)
  p.frame = f
  f:SetAllPoints(win.body)
  f:Hide()
  if p.host then p.inner = p.host(f) return end
  local w = W - NAV - 32 - (p.side and 216 or 0)
  p.w = w
  local sf = CreateFrame("ScrollFrame", nil, f)
  p.scroll = sf
  sf:SetPoint("TOPLEFT", 16, -4); sf:SetSize(w, H - TOP - 8)
  local list = CreateFrame("Frame", nil, sf)
  p.list = list
  list:SetSize(w, 10)
  sf:SetScrollChild(list)
  p.at, p.high = 0, 0
  -- (how far down you are: only when there is more than fits)
  p.rail = CreateFrame("Frame", nil, f); p.rail:SetWidth(4); p.rail:SetPoint("TOPLEFT", sf, "TOPRIGHT", 5, -4); p.rail:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 5, 4)
  K.round(p.rail, "bg2", 2)
  p.thumb = CreateFrame("Frame", nil, p.rail); p.thumb:SetWidth(4); K.round(p.thumb, "track", 2)
  function p.To(y)
    local seen = H - TOP - 8
    p.at = math.max(0, math.min(math.max(0, p.high - seen), y))
    sf:SetVerticalScroll(p.at)
    p.rail:SetShown(p.high > seen + 1)
    if p.high > seen + 1 then
      local rh = seen - 8
      local th = math.max(30, rh * seen / p.high)
      p.thumb:SetHeight(th); p.thumb:ClearAllPoints(); p.thumb:SetPoint("TOP", 0, -(rh - th) * p.at / (p.high - seen))
    end
  end
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, d) p.To(p.at - d * 48) end)
  for _, card in ipairs(p.cards) do
    local c = CreateFrame("Frame", nil, list)
    card.f = c
    c:SetWidth(w)
    K.round(c, "bg2", 6)
    if card.title then c.title = K.word(c, 15, "gold", true); c.title:SetPoint("TOPLEFT", 16, -12); c.title:SetText(card.title) end
    for _, r in ipairs(card.rows) do buildRow(c, r, w - 32) end
  end
  if p.side then
    local g = CreateFrame("Frame", nil, f)
    g:SetSize(200, 330); g:SetPoint("TOPRIGHT", -16, -12)
    g.bg = g:CreateTexture(nil, "BACKGROUND", nil, -8); g.bg:SetAllPoints(); g.bg:SetColorTexture(0.149, 0.188, 0.122, 1)
    if g.SetClipsChildren then g:SetClipsChildren(true) end
    p.sample = P.Sample(g)
    p.said = K.word(g, 12, "dim", false, "CENTER"); p.said:SetPoint("BOTTOM", 0, 10); p.said:SetText("Changes as you do")
    p.move = button(f, "Move things on screen", 200, 32); p.move:SetPoint("TOP", g, "BOTTOM", 0, -12)
    p.move:SetScript("OnClick", function() S.Close(); if I.Layout then I.Layout:Enter() end end)
    p.reset = button(f, "Reset this page", 200, 28, true); p.reset:SetPoint("TOP", p.move, "BOTTOM", 0, -6)
    -- (as wide as the picture over them, whatever the language)
    for _, b in ipairs({ p.move, p.reset }) do b:SetWidth(200); b.label:SetWidth(188) end
    tip(p.reset, "Its size, place and look as at first (click twice).")
    p.reset:SetScript("OnClick", function(b)
      if not b.sure then
        b.sure = true; b.label:SetText("Sure?")
        I.After(3, function() b.sure = nil; b.label:SetText("Reset this page") end)
        return
      end
      b.sure = nil; b.label:SetText("Reset this page")
      resetLook(); S.Changed()
    end)
  end
end
-- where everything goes: only what counts now is shown
local function lay(p)
  if not p.cards then return end
  local y = 8
  for _, card in ipairs(p.cards) do
    local c, on, any = card.f, not card.when or card.when() and true or false, false
    if on then
      local cy = card.title and 38 or 8
      for _, r in ipairs(card.rows) do
        local seen = not r.when or r.when() and true or false
        r.f:SetShown(seen)
        if seen then
          any = true
          local rh = r.height()
          r.f:SetHeight(rh); r.f:ClearAllPoints(); r.f:SetPoint("TOPLEFT", 16, -cy)
          r.y = y + cy
          cy = cy + rh
        end
      end
      c:SetHeight(cy + 8)
      if any then c:ClearAllPoints(); c:SetPoint("TOPLEFT", 0, -y); y = y + cy + 8 + 12 end
    end
    c:SetShown(on and any)
  end
  p.high = y
  p.list:SetHeight(y)
  p.To(p.at)
end
local function refresh()
  local p = page and S.pages[page]
  if not (p and p.frame) then return end
  for _, card in ipairs(p.cards or {}) do
    for _, r in ipairs(card.rows) do if r.c and r.c.Refresh then r.c.Refresh() end end
  end
  lay(p)
  if p.sample then p.sample.Refresh() end
end
S.Refresh = refresh
-- something was changed (drag = a slider that moves: nothing is laid out again under the mouse)
function S.Changed(drag)
  M:ApplyLook()
  if not win then return end
  if drag then local p = S.pages[page]; if p.sample then p.sample.Refresh() end else refresh() end
end

-- ------------------------------------------------------------------ the search
-- (small letters, also beyond a-z: the game's own lower() leaves them)
local function low(s)
  s = tostring(s or ""):lower()
  s = s:gsub("\208([\144-\159])", function(c) return "\208" .. string.char(c:byte() + 32) end):gsub("\208([\160-\175])", function(c) return "\209" .. string.char(c:byte() - 32) end)
  return (s:gsub("\195([\128-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end))
end
function S.Find(q)
  local words, out = {}, {}
  for w in low(q):gmatch("%S+") do words[#words + 1] = w end
  if #words == 0 then return out end
  local function hit(...)
    local t = ""
    for _, s in ipairs({ ... }) do t = t .. " " .. low(s) .. " " .. low(I.Tr(s)) end
    for _, w in ipairs(words) do if not t:find(w, 1, true) then return false end end
    return true
  end
  local seen = {}
  local function put(p, l, r, off, sub) local key = p.id .. l .. (sub or ""); if not seen[key] then seen[key] = true; out[#out + 1] = { page = p.id, l = l, r = r, off = off, sub = sub } end end
  for _, p in ipairs(S.order) do
    if hit(p.label) then put(p, p.label) end
    for _, card in ipairs(p.cards or {}) do
      for _, r in ipairs(card.rows) do
        if hit(r.l, r.find or "", r.n or "", card.title or "") then
          put(p, r.t == "note" and r.find or r.l, r, card.when and not card.when() and card.why or r.when and not r.when() and r.why or nil, card.title ~= r.l and card.title or nil)
        end
      end
    end
    for _, l in ipairs(p.find or {}) do if hit(l, p.label) then put(p, l) end end
  end
  return out
end
local MAXR = 16
local function buildResults()
  results = CreateFrame("Frame", nil, win.body)
  results:SetAllPoints(win.body)
  results.rows = {}
  for k = 1, MAXR do
    local b = CreateFrame("Button", nil, results)
    b:SetSize(W - NAV - 32, 32); b:SetPoint("TOPLEFT", 16, -12 - (k - 1) * 34)
    K.round(b, "bg2", 4)
    b.hl = K.round(b, nil, 4, "HIGHLIGHT", 0); b.hl:SetVertexColor(1, 1, 1, 0.08)
    b.name = K.word(b, 14, "text"); b.name:SetPoint("LEFT", 14, 0)
    b.where = K.word(b, 12, "dim", false, "RIGHT"); b.where:SetPoint("RIGHT", -14, 0)
    b:SetScript("OnClick", function() local e = b.e; if e then S.Go(e.page, not e.off and e.r or nil) end end)
    results.rows[k] = b
  end
  results.none = K.word(results, 14, "dim"); results.none:SetPoint("TOPLEFT", 20, -20); results.none:SetText("Nothing found.")
  results.more = K.word(results, 13, "dim"); results.more:SetPoint("TOPLEFT", 30, -18 - MAXR * 34)
  results:Hide()
end
local function search()
  local q = win.box:GetText() or ""
  win.hint:SetShown(q == "")
  if not q:find("%S") then
    if results and results:IsShown() then results:Hide(); if page then S.pages[page].frame:Show(); refresh() end end
    return
  end
  if not results then buildResults() end
  if page and S.pages[page].frame then S.pages[page].frame:Hide() end
  local list = S.Find(q)
  S.found = list
  for k, b in ipairs(results.rows) do
    local e = list[k]
    b.e = e
    b:SetShown(e ~= nil)
    if e then
      b.name:SetText(e.l)
      local w = I.Tr(S.pages[e.page].label)
      if e.sub then w = w .. ", " .. I.Tr(e.sub) end
      if e.off then w = w .. " (" .. I.Tr(e.off) .. ")" end
      b.where:SetText(w)
    end
  end
  results.none:SetShown(#list == 0)
  results.more:SetText(#list > MAXR and ("and %d more"):format(#list - MAXR) or "")
  results:Show()
end

-- ------------------------------------------------------------------ the window
local function build()
  define()
  win = CreateFrame("Frame", "EverArrowSettings", UIParent)
  win:SetSize(W, H)
  win:SetFrameStrata("DIALOG"); win:SetClampedToScreen(true); win:EnableMouse(true); win:SetMovable(true)
  K.round(win, "bg", 6, "BACKGROUND", -8)
  win.bg2 = win:CreateTexture(nil, "BACKGROUND", nil, -7); win.bg2:SetPoint("TOPLEFT", 0, -TOP); win.bg2:SetPoint("BOTTOMRIGHT", win, "BOTTOMLEFT", NAV, 6); win.bg2:SetColorTexture(1, 1, 1, 0.025)
  local bar = CreateFrame("Frame", nil, win)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(TOP)
  bar.bg = bar:CreateTexture(nil, "BACKGROUND", nil, -6); bar.bg:SetPoint("TOPLEFT", 6, 0); bar.bg:SetPoint("BOTTOMRIGHT", -6, 0); bar.bg:SetColorTexture(1, 1, 1, 0.03)
  bar:EnableMouse(true); bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() win:StartMoving() end)
  bar:SetScript("OnDragStop", function() win:StopMovingOrSizing(); I.db.setWin = T.SaveSpot(win) end)
  win.title = K.word(bar, 16, "gold", true); win.title:SetPoint("LEFT", 16, 0); win.title:SetText("EverArrow settings")
  local close = CreateFrame("Button", nil, bar)
  win.close = close
  close:SetSize(TOP, TOP); close:SetPoint("RIGHT", -2, 0)
  close.icon = close:CreateTexture(nil, "ARTWORK"); close.icon:SetSize(12, 12); close.icon:SetPoint("CENTER"); close.icon:SetTexture(I.MEDIA .. "i_close"); K.wear(close.icon, "dim")
  close:SetScript("OnEnter", function() tint(close.icon, "gold") end); close:SetScript("OnLeave", function() tint(close.icon, "dim") end)
  close:SetScript("OnClick", function() S.Close() end)
  -- the parts, at the left
  local holder = CreateFrame("Frame", nil, win); holder:SetSize(NAV - 20, 30); holder:SetPoint("TOPLEFT", 10, -TOP - 12)
  K.round(holder, "bg2", 4)
  local box = CreateFrame("EditBox", nil, holder)
  win.box = box
  box:SetPoint("TOPLEFT", 10, 0); box:SetPoint("BOTTOMRIGHT", -8, 0)
  box:SetAutoFocus(false); box:SetFont(T.FONT, 13, ""); box:SetTextColor(1, 1, 1); box:SetMaxLetters(40)
  T.WindowFont(box, 12, "")
  win.hint = K.word(holder, 13, "dim"); win.hint:SetPoint("LEFT", 10, 0); win.hint:SetText("Search settings")
  box:SetScript("OnTextChanged", search)
  box:SetScript("OnEscapePressed", function(s) if (s:GetText() or "") ~= "" then s:SetText("") end; s:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(s) s:ClearFocus(); local e = S.found and S.found[1]; if e and (s:GetText() or ""):find("%S") then S.Go(e.page, not e.off and e.r or nil) end end)
  -- (a click anywhere else: the keyboard is the game's again)
  win:RegisterEvent("GLOBAL_MOUSE_DOWN")
  win:SetScript("OnEvent", function() if box:HasFocus() and not holder:IsMouseOver() then box:ClearFocus() end end)
  win.nav = {}
  for k, p in ipairs(S.order) do
    local b = CreateFrame("Button", nil, win)
    b:SetSize(NAV - 20, 32); b:SetPoint("TOPLEFT", 10, -TOP - 52 - (k - 1) * 34)
    b.box = K.round(b, "track", 4)
    b.bar = tex(b, "accent", "ARTWORK"); b.bar:SetPoint("LEFT"); b.bar:SetSize(3, 32)
    b.hl = K.round(b, nil, 4, "HIGHLIGHT", 0); b.hl:SetVertexColor(1, 1, 1, 0.07)
    b.label = K.word(b, 14, "dim"); b.label:SetPoint("LEFT", 14, 0); b.label:SetWidth(NAV - 40); b.label:SetText(p.label)
    b:SetScript("OnClick", function() S.Go(p.id) end)
    win.nav[p.id] = b
  end
  win.stop = button(win, "Stop leading", NAV - 20, 30); win.stop:SetWidth(NAV - 20); win.stop:SetPoint("BOTTOMLEFT", 10, 12)
  win.stop:SetScript("OnClick", function() I:StopLeading() end)
  -- (what you stopped by hand - the arrow's Shift + right-click, the step card's x: lead to it again)
  win.again = button(win, "Lead again", NAV - 20, 30); win.again:SetWidth(NAV - 20); win.again:SetPoint("BOTTOM", win.stop, "TOP", 0, 6)
  win.again:SetScript("OnClick", function() if I:Resume() > 0 then I:Print("Leading again.") else I:Print("Nothing was stopped.") end end)
  win.body = CreateFrame("Frame", nil, win)
  win.body:SetPoint("TOPLEFT", NAV, -TOP); win.body:SetSize(W - NAV, H - TOP)
  win:SetScript("OnHide", function() box:ClearFocus(); if (box:GetText() or "") ~= "" then box:SetText("") end; GameTooltip:Hide() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowSettings") end
  win:Hide()
end
-- (row: that one is shown and lit up for a moment)
function S.Go(id, row)
  local p = S.pages[id]
  if not p then return end
  if page and S.pages[page].frame then S.pages[page].frame:Hide() end
  page = id
  if results then results:Hide() end
  if (win.box:GetText() or "") ~= "" then win.box:SetText("") end
  win.box:ClearFocus()
  if not p.frame then buildPage(p) end
  for k, b in pairs(win.nav) do local on = k == id; b.on = on; b.box:SetShown(on); b.bar:SetShown(on); tint(b.label, on and "text" or "dim") end
  p.frame:Show()
  refresh()
  if p.host and p.show then p.show(p.inner) elseif id == "glow" then I.Glow.Page() end
  if row and row.f and row.y then
    p.To(row.y - 60)
    row.f.mark:SetShown(true)
    I.After(1.6, function() row.f.mark:SetShown(false) end)
  end
end
function S.Page() return page end
function S.Open(id)
  if not win then build(); K.Use() end
  local uw, uh = UIParent:GetWidth() or 1365, UIParent:GetHeight() or 768
  win:SetScale(math.max(0.5, math.min(1, (uh - 20) / H, (uw - 20) / W)))
  if not win:IsShown() then T.Place(win, I.db.setWin, "CENTER", 0, 0); win:Show() end
  S.Go(S.pages[id] and id or page or "look")
end
function S.Close() if win then win:Hide() end end
function S.IsOpen() return win ~= nil and win:IsShown() end

-- the names the rest of EverArrow, Command Center and EllesmereUI know
function M:IsOpen() return S.IsOpen() end
function M:Open(id) S.Open(type(id) == "string" and id or nil) end
function M:Close() S.Close() end
function M:ToggleSettings() if S.IsOpen() then S.Close() else S.Open() end end
function M:Toggle() M:ToggleSettings() end
I:Command("settings", "open the settings", function() M:ToggleSettings() end)
