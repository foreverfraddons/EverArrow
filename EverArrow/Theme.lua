-- EverArrow UI kit: rounded dark panels with gold trim, drawn like Command Center and Questicus.
-- With Command Center installed its current theme colours are used (T.ApplyCommandCenter).
local I = EverArrow
local T = {}
I.T = T

local WHITE = "Interface\\Buttons\\WHITE8x8"
T.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local function hexc(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a }
end
T.c = {
  bg = hexc("1b120d", 0.95),
  bg2 = hexc("271a12", 0.97),
  -- (the same two, never see-through: the settings and layout windows)
  bgS = hexc("1b120d", 0.97),
  bg2S = hexc("271a12", 0.98),
  line = hexc("6b4a2e", 0.9),
  accent = hexc("e0b04a"),
  gold = hexc("e0b04a"),
  teal = hexc("4fd1c5"),
  text = hexc("f3e3c3"),
  dim = hexc("b79f80"),
  good = hexc("7fdc5a"),
  bad = { 1, 0.38, 0.32 },
}
T.HEX = { gold = "e0b04a", dim = "b79f80", good = "7fdc5a", bad = "ff6152", white = "f3e3c3", teal = "4fd1c5" }

local function tohex(c)
  local function b(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
  return ("%02x%02x%02x"):format(b(c[1]), b(c[2]), b(c[3]))
end
-- every themed thing drawn so far (fills, borders, texts): recoloured when the look changes -
-- Command Center's theme arriving, a theme picked in EverArrow's settings, the transparency, the borders
local skinned = {}
local allSets = {}
-- the looks you can pick (settings); "classic" = the warm one, or Command Center's when it's installed
local BASE = {}
for k, v in pairs(T.c) do BASE[k] = { v[1], v[2], v[3], v[4] } end
local function theme(t)
  local out = {}
  for k, v in pairs(BASE) do out[k] = { v[1], v[2], v[3], v[4] } end
  for k, h in pairs(t) do local c = hexc(h); out[k] = { c[1], c[2], c[3], BASE[k] and BASE[k][4] } end
  return out
end
T.CLASSIC = BASE
T.THEMES = {
  { id = "classic", label = "Classic" },
  { id = "midnight", label = "Midnight", c = theme({ bg = "0c121d", bg2 = "141d2e", line = "2f4a6b", accent = "6cc5ff", gold = "9ed0ff", text = "e6eefc", dim = "8ea3bf" }) },
  { id = "forest", label = "Forest", c = theme({ bg = "0e1810", bg2 = "16241a", line = "3d5c3a", accent = "d9c36a", gold = "d9c36a", text = "e8f0dc", dim = "9db08f" }) },
  { id = "slate", label = "Slate", c = theme({ bg = "151619", bg2 = "1f2125", line = "4a4d55", accent = "e8c66a", gold = "e8c66a", text = "ececec", dim = "9a9da5" }) },
  { id = "ember", label = "Ember", c = theme({ bg = "1a0d0c", bg2 = "281412", line = "6e2f26", accent = "ff8a4c", gold = "ffb070", text = "f6e2d6", dim = "b9998c" }) },
}
T.BORDERS = { { id = "theme", label = "Themed" }, { id = "gold", label = "Gold" }, { id = "bright", label = "Bright" }, { id = "none", label = "None" } }
local ccColors
-- a second set of the same names, in Questicus' colours: what the settings window holds is drawn in it (Panel.lua fills it from the bar's)
T.q = {}
for k, v in pairs(T.c) do T.q[k] = { v[1], v[2], v[3], v[4] } end
local warm = T.c
-- fn draws in the settings window's colours and letters
function T.InWindow(fn, ...)
  T.c = T.q
  local ok, err = pcall(fn, ...)
  T.c = warm
  if not ok then error(err, 0) end
end
local function keyOf(color)
  if type(color) == "string" then return color end
  for k, v in pairs(T.c) do if v == color then return k end end
end
-- put the chosen look into T.c and recolour everything drawn so far
function T.Apply()
  local look = (I.db and I.db.look) or {}
  local src
  for _, th in ipairs(T.THEMES) do if th.id == look.theme and th.c then src = th.c end end
  if not src then
    src = {}
    for k, v in pairs(BASE) do src[k] = v end
    for k, v in pairs(ccColors or {}) do src[k] = v end
  end
  for k, v in pairs(src) do T.c[k] = { v[1], v[2], v[3], v[4] } end
  -- the solid twins (settings, layout box): the theme's colours, never the transparency
  T.c.bgS = { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.97 }
  T.c.bg2S = { T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], 0.98 }
  -- transparency: of the panels (texts and icons stay solid)
  local al = tonumber(look.alpha) or 1
  T.c.bg[4] = (BASE.bg[4] or 1) * al
  T.c.bg2[4] = (BASE.bg2[4] or 1) * al
  -- borders
  local bm = look.border
  if bm == "gold" then T.c.line = { T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.9 }
  elseif bm == "bright" then T.c.line = { T.c.text[1], T.c.text[2], T.c.text[3], 0.85 }
  elseif bm == "none" then T.c.line = { T.c.line[1], T.c.line[2], T.c.line[3], 0 } end
  T.HEX.gold, T.HEX.dim = tohex(T.c.gold), tohex(T.c.dim)
  T.HEX.good, T.HEX.white = tohex(T.c.good), tohex(T.c.text)
  if T.FillWindow then T.FillWindow() end
  for _, e in ipairs(skinned) do
    local c = (e.q and T.q or T.c)[e.key]
    if c then
      if e.text then pcall(e.obj.SetTextColor, e.obj, c[1], c[2], c[3], c[4] or 1)
      else pcall(e.obj.SetVertexColor, e.obj, c[1], c[2], c[3], c[4] or 1) end
    end
  end
  -- corners: rounded (as drawn) or nearly square
  for _, s in ipairs(allSets) do
    local want = look.square and math.min(3, s.r0) or s.r0
    if s.r ~= want then s.r = want; pcall(s.Layout, s) end
  end
end
function T.ApplyCommandCenter()
  local CC = _G.CommandCenter
  local ok, th = pcall(function() return CC and CC.UI and CC.UI.Theme and CC.UI:Theme() end)
  if not ok or type(th) ~= "table" or not th.bg then return false end
  ccColors = {}
  local function set(k, v, a) if v then ccColors[k] = { v[1], v[2], v[3], a } end end
  set("bg", th.bg, 0.95); set("bg2", th.panel, 0.97); set("line", th.edge, 0.9)
  set("accent", th.gold); set("gold", th.gold); set("text", th.text); set("dim", th.muted); set("good", th.live)
  T.fromCC = true
  T.Apply()
  return true
end

local function rgba(t) return t[1], t[2], t[3], t[4] or 1 end
T.rgba = rgba

-- Rounded corners: a 9-slice of Media\rfill (fill) and Media\redge1 (border), 64px textures with a
-- 24px corner region (the same art Command Center and Questicus use).
local RC = 24 / 64
local SLICE = {
  TL = { 0, RC, 0, RC }, T = { RC, 1 - RC, 0, RC }, TR = { 1 - RC, 1, 0, RC },
  L = { 0, RC, RC, 1 - RC }, C = { RC, 1 - RC, RC, 1 - RC }, R = { 1 - RC, 1, RC, 1 - RC },
  BL = { 0, RC, 1 - RC, 1 }, B = { RC, 1 - RC, 1 - RC, 1 }, BR = { 1 - RC, 1, 1 - RC, 1 },
}
T.RADIUS = 6
local Set = {}
Set.__index = Set
function Set:SetVertexColor(r, g, b, a) for _, t in pairs(self.p) do t:SetVertexColor(r, g, b, a or 1) end end
function Set:SetShown(on) for _, t in pairs(self.p) do t:SetShown(on) end end
function Set:Show() self:SetShown(true) end
function Set:Hide() self:SetShown(false) end
function Set:Layout()
  local f, r, i, p = self.f, self.r, self.inset, self.p
  local w, h = f:GetWidth() or 0, f:GetHeight() or 0
  if w > 0 and h > 0 then r = math.max(1, math.min(r, math.floor(math.min(w, h) / 2))) end
  local function P(t, ...) if t then t:ClearAllPoints(); t:SetPoint(...) end end
  P(p.TL, "TOPLEFT", f, "TOPLEFT", i, -i); p.TL:SetSize(r, r)
  P(p.TR, "TOPRIGHT", f, "TOPRIGHT", -i, -i); p.TR:SetSize(r, r)
  P(p.BL, "BOTTOMLEFT", f, "BOTTOMLEFT", i, i); p.BL:SetSize(r, r)
  P(p.BR, "BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i); p.BR:SetSize(r, r)
  for _, k in ipairs({ "T", "B", "L", "R", "C" }) do if p[k] then p[k]:ClearAllPoints() end end
  p.T:SetPoint("TOPLEFT", p.TL, "TOPRIGHT"); p.T:SetPoint("BOTTOMRIGHT", p.TR, "BOTTOMLEFT")
  p.B:SetPoint("TOPLEFT", p.BL, "TOPRIGHT"); p.B:SetPoint("BOTTOMRIGHT", p.BR, "BOTTOMLEFT")
  p.L:SetPoint("TOPLEFT", p.TL, "BOTTOMLEFT"); p.L:SetPoint("BOTTOMRIGHT", p.BL, "TOPRIGHT")
  p.R:SetPoint("TOPLEFT", p.TR, "BOTTOMLEFT"); p.R:SetPoint("BOTTOMRIGHT", p.BR, "TOPRIGHT")
  if p.C then p.C:SetPoint("TOPLEFT", p.TL, "BOTTOMRIGHT"); p.C:SetPoint("BOTTOMRIGHT", p.BR, "TOPLEFT") end
end
local function slices(f, file, layer, sub, radius, inset, noCenter)
  local s = setmetatable({ f = f, r = radius or T.RADIUS, inset = inset or 0, p = {} }, Set)
  for k, tc in pairs(SLICE) do
    if not (noCenter and k == "C") then
      local t = f:CreateTexture(nil, layer, nil, sub)
      t:SetTexture(I.MEDIA .. file)
      t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
      s.p[k] = t
    end
  end
  s.r0 = s.r
  if I.db and I.db.look and I.db.look.square then s.r = math.min(3, s.r0) end
  allSets[#allSets + 1] = s
  s:Layout()
  if f.HookScript then f:HookScript("OnSizeChanged", function() s:Layout() end) end
  return s
end

-- rounded fill; colour = a key of T.c (follows the theme) or a colour table
function T.RFill(f, color, radius, layer, sub, inset)
  local s = slices(f, "rfill", layer or "BACKGROUND", sub or -8, radius, inset)
  local c = type(color) == "string" and T.c[color] or color
  s:SetVertexColor(rgba(c))
  if type(color) == "string" then skinned[#skinned + 1] = { obj = s, key = color, q = T.c == T.q } end
  return s
end
function T.Border(f, color, radius)
  local s = slices(f, "redge1", "BORDER", 7, radius or T.RADIUS, 0, true)
  local c = type(color) == "string" and T.c[color] or color or T.c.line
  s:SetVertexColor(rgba(c))
  f.__border = s
  local key = keyOf(color or T.c.line)
  if key then skinned[#skinned + 1] = { obj = s, key = key, q = T.c == T.q } end
  return s
end
function T.SetBorderColor(f, r, g, b, a)
  if f.__border then f.__border:SetVertexColor(r, g, b, a or 1) end
end
function T.Fill(f, color, layer)
  local tex = f:CreateTexture(nil, layer or "BACKGROUND")
  tex:SetTexture(WHITE)
  tex:SetVertexColor(rgba(color))
  tex:SetAllPoints()
  return tex
end

function T.Text(parent, size, color, flags)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(T.FONT, size or 12, flags or "")
  if T.c == T.q and T.WindowFont then T.WindowFont(fs, size or 12, flags or "") end
  fs:SetTextColor(rgba(color or T.c.text))
  local key = keyOf(color or T.c.text)
  if key then skinned[#skinned + 1] = { obj = fs, key = key, text = true, q = T.c == T.q } end
  fs:SetJustifyH("LEFT")
  fs:SetShadowColor(0, 0, 0, 0.8)
  fs:SetShadowOffset(1, -1)
  return I.Lang.Wear(fs)
end

function T.Button(parent, text, w, h, solid)
  local b = CreateFrame("Button", nil, parent)
  local C = T.c                 -- (the set it is drawn in, also later when the mouse comes)
  b:SetSize(w or 90, h or 22)
  b.bg = T.RFill(b, solid and "bg2S" or "bg2")
  T.Border(b, T.c.line)
  b.label = T.Text(b, 11, T.c.gold)
  b.label:SetPoint("CENTER")
  b.label:SetJustifyH("CENTER")
  b.label:SetText(text or "")
  b:SetScript("OnEnter", function(s)
    T.SetBorderColor(s, rgba(C.accent))
    s.label:SetTextColor(rgba(C.text))
    if s.tip then
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(I.L[s.tip], 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(s)
    T.SetBorderColor(s, rgba(C.line))
    s.label:SetTextColor(rgba(C.gold))
    GameTooltip:Hide()
  end)
  function b:SetText(t) self.label:SetText(t) end
  return b
end

-- a panel: rounded dark fill with the theme's edge
function T.Panel(f, solid)
  f.__fill = T.RFill(f, solid and "bgS" or "bg", 8)
  T.Border(f, T.c.line, 8)
  return f
end

-- a frame's saved spot: store = { point, x, y }
function T.Place(f, store, point, x, y)
  f:ClearAllPoints()
  if store and store[1] then f:SetPoint(store[1], UIParent, store[1], store[2] or 0, store[3] or 0)
  else f:SetPoint(point, UIParent, point, x, y) end
end
function T.SaveSpot(f)
  local p, _, _, x, y = f:GetPoint()
  return { p, x, y }
end

-- ------------------------------------------------------------------ from Questicus' theme (the Highlights window)
-- a movable window with a title bar and a close button; saved position in store.at = { point, x, y }
function T.Window(name, w, h, title, store)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(w, h)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  T.Panel(f, true)
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(26)
  local acc = bar:CreateTexture(nil, "OVERLAY")
  acc:SetTexture(WHITE); acc:SetVertexColor(rgba(T.c.line)); acc:SetHeight(1)
  acc:SetPoint("BOTTOMLEFT", 6, 0); acc:SetPoint("BOTTOMRIGHT", -6, 0)
  f.title = T.Text(bar, 13, T.c.gold)
  f.title:SetPoint("LEFT", 12, 0)
  f.title:SetText(I.L[title or ""])
  f.bar = bar
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() if not (store and store.locked) then f:StartMoving() end end)
  bar:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    if store then
      local p, _, _, x, y = f:GetPoint()
      store.at = { p, x, y }
    end
  end)
  local close = CreateFrame("Button", nil, bar)
  close:SetSize(20, 20)
  close.icon = close:CreateTexture(nil, "ARTWORK")
  close.icon:SetSize(12, 12); close.icon:SetPoint("CENTER")
  close.icon:SetTexture(I.MEDIA .. "i_close"); close.icon:SetVertexColor(rgba(T.c.dim))
  close:SetPoint("RIGHT", -6, 0)
  close:SetScript("OnEnter", function(c) c.icon:SetVertexColor(rgba(T.c.gold)) end)
  close:SetScript("OnLeave", function(c) c.icon:SetVertexColor(rgba(T.c.dim)) end)
  close:SetScript("OnClick", function() f:Hide() end)
  f.close = close
  if store and store.at then f:SetPoint(store.at[1], UIParent, store.at[1], store.at[2], store.at[3])
  else f:SetPoint("CENTER") end
  if name and UISpecialFrames then table.insert(UISpecialFrames, name) end
  return f
end

-- a tick box with its label; get / set read and write the setting
function T.Check(parent, text, get, set, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(260, 20)
  local box = CreateFrame("Frame", nil, b)
  box:SetSize(14, 14); box:SetPoint("LEFT", 0, 0)
  T.RFill(box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 4)
  T.Border(box, T.c.line, 4)
  local tick = T.RFill(box, T.c.accent, 3, "OVERLAY", 0, 3)
  b.label = T.Text(b, 12)
  b.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
  b.label:SetText(I.L[text])
  b.tip = tip
  function b:Refresh() tick:SetShown(get() and true or false) end
  b:SetScript("OnClick", function(c) set(not get()); c:Refresh() end)
  b:SetScript("OnEnter", function(c)
    if c.tip then
      GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
      GameTooltip:SetText(I.L[c.tip], 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Refresh()
  return b
end

-- a row of options, one of them on: opts = { { value, label, tip }, ... }
function T.Segments(parent, opts, get, set, w)
  local f = CreateFrame("Frame", nil, parent)
  local bw, C = w or 96, T.c
  f:SetSize(bw * #opts + 4 * (#opts - 1), 24)
  f.buttons = {}
  local function refresh()
    for _, b in ipairs(f.buttons) do
      local on = get() == b.value
      local a, p2 = C.accent, C.bg2
      if on then b.bg:SetVertexColor(a[1] * 0.45, a[2] * 0.45, a[3] * 0.45, 1) else b.bg:SetVertexColor(p2[1], p2[2], p2[3], 1) end
      b.label:SetTextColor(on and 1 or 0.8, on and 1 or 0.82, on and 1 or 0.86)
    end
  end
  for i, o in ipairs(opts) do
    local b = T.Button(f, I.L[o[2]], bw, 24)
    b:SetPoint("LEFT", (i - 1) * (bw + 4), 0)
    b.value, b.tip = o[1], o[3] and I.L[o[3]]
    b:SetScript("OnClick", function() set(o[1]); refresh() end)
    f.buttons[i] = b
  end
  f.Refresh = refresh
  refresh()
  return f
end

-- the saved look, once the saved settings are there
I:On("IN_LOADED", function() T.Apply() end)
