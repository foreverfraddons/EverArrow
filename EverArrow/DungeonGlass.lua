-- EverArrow: the see-through dungeon map - the outline of the dungeon, your way and the bosses, drawn over the game while you play.
-- User 2026-12-23: "I do like 2 we can make that an option/feature but add customization options like resize, transparentcy, set toggle keybind."
-- Off until you turn it on (the dungeon map's "See-through" button, your key, /everarrow glass). It takes no clicks: you play through it. Its
-- options (the cog under it): show it, size (or drag its corner), transparency, its key, boss names, hidden in fights; with them open you drag it.
-- The outlines come ready made (Outline.lua). A small dungeon is shown whole; in a big one the part you're in and the way to your next target.
local I = EverArrow
local T = I.T
local DG, DM = I.Dungeon, I.DungeonMap
local GL = {}
I.DungeonGlass = GL

local DISC = I.MEDIA .. "disc"
local CMD = "EVERARROW_GLASS"
local MINS, MAXS = 40, 130                      -- the size, in percent
local WHOLE = 1.7                               -- yards a pixel: a dungeon that fits at that is shown whole
_G["BINDING_NAME_" .. CMD] = "Show or hide the see-through dungeon map"

local function cfg()
  local d = DM.Cfg()
  d.glass = type(d.glass) == "table" and d.glass or {}
  return d.glass
end
GL.Cfg = cfg
local function size() return math.max(MINS, math.min(MAXS, tonumber(cfg().size) or 100)) end
local function clear() return math.max(0, math.min(90, tonumber(cfg().clear) or 25)) end
local function screen()
  local w, h = UIParent.GetWidth and UIParent:GetWidth(), UIParent.GetHeight and UIParent:GetHeight()
  if type(w) ~= "number" or w < 300 then w = 1365 end
  if type(h) ~= "number" or h < 300 then h = 768 end
  return w, h
end
local function baseSize() local _, h = screen(); return h * 0.62, h * 0.70 end

local V, opts                                  -- (V: the view, as DungeonMap.lua's)
local fighting = false
local function editing() return opts ~= nil and opts:IsShown() end

-- ------------------------------------------------------------------ drawing
local function outline(S, vz)
  local key = string.format("%d:%.1f:%.1f:%.3f:%.0f:%.0f:%s", S.inst, V.cx, V.cy, V.s, V.w, V.h, tostring(vz and math.floor(vz / 4)))
  if V.outKey == key then return end
  V.outKey = key
  local n = 0
  local src = I.DOUTLINE and I.DOUTLINE[S.inst]
  local many = #DG.Levels(S.inst) >= 2
  local F, fk = DM.FloorShown(V)
  for _, l in ipairs(src or {}) do
    local mine = not many or not vz or (F and DG.LevelAt(S.inst, l[1]) == fk) or (not F and math.abs(l[1] - vz) <= 14)
    local px, py = DM.ToPx(V, l[#l - 1], l[#l])
    for j = 2, #l - 1, 2 do
      local x, y = DM.ToPx(V, l[j], l[j + 1])
      -- (a line half outside is cut by the frame's edge)
      if math.max(px, x) >= -V.w / 2 and math.min(px, x) <= V.w / 2 and math.max(py, y) >= -V.h / 2 and math.min(py, y) <= V.h / 2 and n < 2600 then
        n = n + 1
        local t = V.outs[n]
        if not t then t = V.canvas:CreateLine(nil, "BACKGROUND"); V.outs[n] = t end
        t:SetColorTexture(0.96, 0.88, 0.74, mine and 0.95 or 0.3)
        t:SetThickness(mine and 1.6 or 1)
        t:SetStartPoint("CENTER", V.canvas, px, py)
        t:SetEndPoint("CENTER", V.canvas, x, y)
        t:Show()
      end
      px, py = x, y
    end
  end
  for k = n + 1, #V.outs do V.outs[k]:Hide() end
end
local function wayLine(n, r, g, b, a, w, x1, y1, x2, y2, sub)
  local t = V.lines[n]
  if not t then t = V.canvas:CreateLine(nil, "ARTWORK"); V.lines[n] = t end
  if t.SetDrawLayer then t:SetDrawLayer("ARTWORK", sub) end
  t:SetColorTexture(r, g, b, a); t:SetThickness(w)
  t:SetStartPoint("CENTER", V.canvas, x1, y1); t:SetEndPoint("CENTER", V.canvas, x2, y2)
  t:Show()
end
local function headOf(k)
  local h = V.heads[k]
  if h then return h end
  h = CreateFrame("Frame", nil, V.over)
  V.heads[k] = h
  h.rim = h:CreateTexture(nil, "BACKGROUND"); h.rim:SetTexture(DISC); h.rim:SetPoint("TOPLEFT", -2, 2); h.rim:SetPoint("BOTTOMRIGHT", 2, -2)
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetAllPoints(); h.icon:SetTexture(DISC)
  h.face = h:CreateTexture(nil, "ARTWORK", nil, 1); h.face:SetAllPoints()
  h.sign = h:CreateFontString(nil, "OVERLAY"); h.sign:SetPoint("CENTER")
  h.tick = h:CreateTexture(nil, "OVERLAY"); h.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); h.tick:SetPoint("BOTTOMRIGHT", 3, -3)
  h.name = h:CreateFontString(nil, "OVERLAY"); h.name:SetPoint("TOP", h, "BOTTOM", 0, -3)
  return h
end
-- what is in view: the whole dungeon where that's readable, else you and what you're led to
local function aim(S, e, t)
  V.w, V.h = V.frame:GetWidth(), V.frame:GetHeight()
  if type(V.w) ~= "number" or V.w < 50 then V.w = 400 end
  if type(V.h) ~= "number" or V.h < 50 then V.h = 460 end
  if DM.Fit(V) and V.s <= WHOLE then return end
  if not e then return end
  local tx, ty = t and t.pt.x or e.x, t and t.pt.y or e.y
  local s = math.max(math.abs(tx - e.x) / (V.h * 0.8), math.abs(ty - e.y) / (V.w * 0.8))
  if s > WHOLE then tx, ty, s = e.x, e.y, WHOLE * 0.75 end   -- (too far off: round you)
  V.s = math.max(0.6, s)
  V.cx, V.cy = (e.x + tx) / 2, (e.y + ty) / 2
end
function GL.Draw()
  if not (V and V.frame:IsShown()) then return end
  local S = DG.State()
  if not S then return end
  local e, t = DG.Estimate(), DG.Target()
  aim(S, e, t)
  V.canvas:SetAlpha(1 - clear() / 100)
  V.over:SetAlpha(math.max(0.3, 1 - clear() / 140))
  local z = math.max(0.62, math.min(1.15, size() / 100))
  outline(S, (select(2, DG.FloorNow())))
  -- your way
  local n = 0
  local route = DG.Route()
  for pass = 1, 2 do
    for k = 1, route and #route - 1 or 0 do
      local x1, y1 = DM.ToPx(V, route[k].x, route[k].y)
      local x2, y2 = DM.ToPx(V, route[k + 1].x, route[k + 1].y)
      if math.max(x1, x2) >= -V.w / 2 and math.min(x1, x2) <= V.w / 2 and math.max(y1, y2) >= -V.h / 2 and math.min(y1, y2) <= V.h / 2 then
        n = n + 1
        if pass == 1 then wayLine(n, 0.25, 1, 0.54, 0.25, 9 * z, x1, y1, x2, y2, 0) else wayLine(n, 0.25, 1, 0.54, 1, 3 * z, x1, y1, x2, y2, 1) end
      end
    end
  end
  for k = n + 1, #V.lines do V.lines[k]:Hide() end
  -- the bosses
  DM.StopsFor(V)
  local list, _, nxt = DM.RunOrder(V)
  local pk = DG.Picked()
  local k, taken = 0, {}
  for _, b in ipairs(list) do
    local x, y = DG.BossSpot(b)
    local px, py
    if x then px, py = DM.ToPx(V, x, y) end
    if x and math.abs(px) <= V.w / 2 - 6 and math.abs(py) <= V.h / 2 - 6 then
      k = k + 1
      local h = headOf(k)
      local dead = DG.IsDead(b.name)
      local on = not dead and (pk and pk.name == b.name or not pk and V.run and nxt == b)
      local d = (on and 32 or 26) * z
      h.boss = b
      h:SetSize(d, d)
      h:ClearAllPoints(); h:SetPoint("CENTER", V.canvas, "CENTER", px, py)
      if h.fsize ~= d then
        h.fsize = d
        h.sign:SetFont(T.FONT, math.max(8, math.floor(d * 0.5)), "OUTLINE"); h.name:SetFont(T.FONT, math.max(9, math.floor(12 * z + 0.5)), "OUTLINE")
      end
      local c = on and { 0.25, 1, 0.54 } or dead and { 0.4, 0.4, 0.4 } or { 0.72, 0.6, 0.42 }
      h.rim:SetVertexColor(c[1], c[2], c[3], 1)
      if dead then h.icon:SetVertexColor(0.24, 0.23, 0.22, 1) else h.icon:SetVertexColor(0.72, 0.1, 0.08, 1) end
      local faced = DM.SetFace(h, b, d, dead, dead and "" or tostring(V.run and V.run[b.name] and V.run[b.name].n or b.order or ""))
      if dead and not faced then h.tick:SetSize(d * 0.7, d * 0.7); h.tick:Show() end
      h.name:SetText(cfg().names ~= false and DM.Short(b.name) or "")
      h.name:SetTextColor(dead and 0.6 or 1, dead and 0.58 or 0.95, dead and 0.55 or 0.85, 1)
      h:Show()
      -- (no name over another: the one you're led to keeps his)
      local nw = (h.name.GetStringWidth and h.name:GetStringWidth() or 40) / 2 + 2
      local ny = py - d / 2 - 9
      if type(nw) ~= "number" then nw = 30 end
      h.nameAt = { px - nw, px + nw, ny - 7 * z, ny + 7 * z, on }
      taken[#taken + 1] = h
    end
  end
  table.sort(taken, function(a, b) if (a.nameAt[5] and 1 or 0) ~= (b.nameAt[5] and 1 or 0) then return a.nameAt[5] end return a.nameAt[3] < b.nameAt[3] end)
  for i, h in ipairs(taken) do
    local r, free = h.nameAt, true
    for j = 1, i - 1 do
      local o = taken[j]
      if o.name:IsShown() and r[1] < o.nameAt[2] and r[2] > o.nameAt[1] and r[3] < o.nameAt[4] and r[4] > o.nameAt[3] then free = false; break end
    end
    h.name:SetShown(free)
  end
  for j = k + 1, #V.heads do V.heads[j].boss = nil; V.heads[j]:Hide() end
  -- you
  if e then
    local px, py = DM.ToPx(V, e.x, e.y)
    local inside = math.abs(px) <= V.w / 2 and math.abs(py) <= V.h / 2
    V.you:ClearAllPoints(); V.you:SetPoint("CENTER", V.canvas, "CENTER", px, py)
    V.you:SetSize(11 * z, 11 * z); V.youRim:SetSize(17 * z, 17 * z)
    V.you:SetShown(inside); V.youRim:SetShown(inside)
  else
    V.you:Hide(); V.youRim:Hide()
  end
  -- in words: where you're led and how far
  local text = ""
  if t then
    local d = 0
    for j = 1, route and #route - 1 or 0 do d = d + math.sqrt((route[j + 1].x - route[j].x) ^ 2 + (route[j + 1].y - route[j].y) ^ 2) end
    local name = tostring(t.title or "")
    if #name > 40 then name = name:sub(1, 38) .. ".." end
    text = (d > 0 and (math.max(5, math.floor(d / 5 + 0.5) * 5) .. " yd to ") or "To ") .. name
  elseif not e then text = "Finding you..." end
  V.dist:SetText(text)
end

-- ------------------------------------------------------------------ its frame
local function place()
  local f = V.frame
  local c = cfg()
  local bw, bh = baseSize()
  local k = size() / 100
  f:SetSize(bw * k, bh * k)
  f:ClearAllPoints()
  -- (kept by its top left corner, so it grows to the right and down)
  local sw, sh = screen()
  local x = tonumber(c.x) or (sw - bw * k) / 2 + sw * 0.05
  local y = tonumber(c.y) or sh * 0.06
  x = math.max(0, math.min(math.max(0, sw - bw * k), x)); y = math.max(0, math.min(math.max(0, sh - bh * k), y))
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
  V.x, V.y = x, y
  V.outKey = nil
end
GL.Place = function() if V then place() end end
local function cursor()
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  return x / s, y / s
end
local function build()
  if V then return V end
  local f = CreateFrame("Frame", "EverArrowDungeonGlass", UIParent)
  f:SetFrameStrata("LOW")
  f:EnableMouse(false)
  f:Hide()
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetAllPoints(f)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  if canvas.EnableMouse then canvas:EnableMouse(false) end
  local over = CreateFrame("Frame", nil, f)
  over:SetAllPoints(f)
  if over.EnableMouse then over:EnableMouse(false) end
  if over.SetFrameLevel then over:SetFrameLevel((canvas:GetFrameLevel() or 1) + 3) end
  V = { kind = "glass", frame = f, canvas = canvas, over = over, lines = {}, outs = {}, heads = {}, s = 1, cx = 0, cy = 0, W0 = 400, H0 = 460 }
  local me = CreateFrame("Frame", nil, over)      -- (over the heads)
  me:SetAllPoints(over); if me.EnableMouse then me:EnableMouse(false) end
  if me.SetFrameLevel then me:SetFrameLevel((over:GetFrameLevel() or 1) + 4) end
  V.youRim = me:CreateTexture(nil, "ARTWORK"); V.youRim:SetTexture(DISC); V.youRim:SetVertexColor(0.02, 0.1, 0.05, 1)
  V.you = me:CreateTexture(nil, "OVERLAY"); V.you:SetTexture(DISC); V.you:SetVertexColor(0.25, 1, 0.54, 1)
  V.youRim:SetPoint("CENTER", V.you, "CENTER")
  -- (under it: how far, and the cog to its options - the one thing on it you can click)
  V.dist = T.Text(over, 13, { 0.5, 1, 0.7, 1 }, "OUTLINE"); V.dist:SetPoint("TOP", f, "BOTTOM", 0, -4); V.dist:SetJustifyH("CENTER")
  local cog = CreateFrame("Button", nil, f)
  V.cog = cog
  cog:SetSize(20, 20); cog:SetPoint("LEFT", V.dist, "RIGHT", 6, 0)
  cog.icon = cog:CreateTexture(nil, "ARTWORK"); cog.icon:SetAllPoints(); cog.icon:SetTexture(I.MEDIA .. "cog"); cog.icon:SetVertexColor(0.9, 0.75, 0.45, 0.8)
  cog:SetScript("OnEnter", function(s)
    s.icon:SetVertexColor(1, 1, 1, 1)
    GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText("See-through map: size, transparency, its key", 1, 1, 1, 1, true); GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", function(s) s.icon:SetVertexColor(0.9, 0.75, 0.45, 0.8); GameTooltip:Hide() end)
  cog:SetScript("OnClick", function() GL.Options() end)
  -- moving and sizing it, while its options are open
  local edit = CreateFrame("Frame", nil, f)
  V.edit = edit
  edit:SetAllPoints(f)
  if edit.SetFrameLevel then edit:SetFrameLevel((f:GetFrameLevel() or 1) + 8) end
  edit:EnableMouse(true)
  local bg = edit:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.88, 0.66, 0.5, 0.07)
  T.Border(edit, T.c.accent, 6)
  edit:SetScript("OnMouseDown", function(_, b)
    if b ~= "LeftButton" then return end
    local x, y = cursor()
    V.drag = { x = x, y = y, fx = V.x, fy = V.y }
  end)
  edit:SetScript("OnMouseUp", function() V.drag = nil end)
  local grip = CreateFrame("Button", nil, edit)
  V.grip = grip
  grip:SetSize(26, 26); grip:SetPoint("BOTTOMRIGHT", 6, -6)
  T.RFill(grip, "bg2S", 4); T.Border(grip, T.c.accent, 4)
  grip.icon = grip:CreateTexture(nil, "ARTWORK"); grip.icon:SetSize(14, 14); grip.icon:SetPoint("CENTER"); grip.icon:SetTexture(I.MEDIA .. "grip"); grip.icon:SetVertexColor(T.rgba(T.c.gold))
  grip:SetScript("OnMouseDown", function() local x, y = cursor(); V.drag = { x = x, y = y, size = size() } end)
  grip:SetScript("OnMouseUp", function() V.drag = nil end)
  grip:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:SetText("Drag: bigger or smaller", 1, 1, 1); GameTooltip:Show() end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
  edit:SetScript("OnUpdate", function()
    local d = V.drag
    if not d then return end
    local x, y = cursor()
    if d.size then
      local bw = baseSize()
      cfg().x, cfg().y = V.x, V.y
      cfg().size = math.floor(math.max(MINS, math.min(MAXS, d.size + ((x - d.x) + (d.y - y)) / 2 / bw * 100)) + 0.5)
      if opts and opts.size then opts.size.Refresh() end
    else
      cfg().x, cfg().y = d.fx + x - d.x, d.fy - (y - d.y)
    end
    place()
    cfg().x, cfg().y = V.x, V.y
    GL.Draw()
  end)
  edit:Hide()
  place()
  return V
end

-- ------------------------------------------------------------------ on and off
function GL.On() return I.db ~= nil and cfg().on == true end
function GL.Sync()
  local want = GL.On() and DG.State() ~= nil and not (cfg().fights == true and fighting and not editing())
  if not want then
    if V then V.frame:Hide(); V.drag = nil end
    -- (left the dungeon with them open; opened outside they stay: set it up beforehand)
    if editing() and opts.inside and not DG.State() then opts:Hide() end
    return
  end
  build()
  if not V.frame:IsShown() then place(); V.frame:Show() end
  V.edit:SetShown(editing())
  GL.Draw()
end
function GL.Set(on)
  cfg().on = on and true or nil
  if opts then opts.Refresh() end
  GL.Sync()
end
-- (the settings window has them too)
GL.Size, GL.Clear, GL.MIN, GL.MAX = size, clear, MINS, MAXS
function GL.SetSize(v)
  if V then cfg().x, cfg().y = V.x, V.y end
  cfg().size = v; if V then place(); GL.Draw() end
end
function GL.SetClear(v) cfg().clear = v; GL.Draw() end
function GL.SetNames(v) if v then cfg().names = nil else cfg().names = false end; GL.Draw() end
function GL.SetFights(v) cfg().fights = v or nil; GL.Sync() end
function GL.Reset()
  local g = cfg()
  g.size, g.clear, g.x, g.y, g.names, g.fights = nil, nil, nil, nil, nil, nil
  if V then place() end
  if opts then opts.Refresh() end
  GL.Sync()
end
function GL.Toggle()
  if not DG.State() and not GL.On() then I:Print("The see-through map shows inside dungeons.") end
  GL.Set(not GL.On())
end
function EverArrow_ToggleGlass() GL.Toggle() end

-- ------------------------------------------------------------------ its key (as Questicus' own "tuck away" key is set)
function GL.Key()
  local ok, k = pcall(function() return GetBindingKey and GetBindingKey(CMD) end)
  k = ok and k or nil
  return k and (GetBindingText and GetBindingText(k) or k) or nil
end
local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1, UNKNOWN = 1 }
local function saveKeys() if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end end
-- waits for a key on button b; say(text) tells what's going on (nil: done)
local function catchKey(b, say)
  if I.InCombat() then say("Not in a fight - try again after it.") return end
  if b.catching then b.catching() return end
  local taken
  local function stop(msg)
    b.catching = nil
    b:EnableKeyboard(false)
    b:SetScript("OnKeyDown", nil)
    say(msg)
  end
  b.catching = stop                            -- (called again, or a fight begins: the keyboard is the game's again)
  b:EnableKeyboard(true)
  if b.SetPropagateKeyboardInput then b:SetPropagateKeyboardInput(false) end
  b:SetScript("OnKeyDown", function(_, key)
    if I.InCombat() then stop("Not in a fight - try again after it.") return end
    if key == "ESCAPE" then stop() return end
    if MODS[key] then return end
    local k = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
    local has = GetBindingAction and GetBindingAction(k) or ""
    if has ~= "" and has ~= CMD and taken ~= k then
      taken = k
      say((GetBindingText and GetBindingText(k) or k) .. " is already used for \"" .. (GetBindingName and GetBindingName(has) or has) .. "\". Press it again to use it here instead.")
      return
    end
    for _, old in ipairs({ GetBindingKey(CMD) }) do SetBinding(old) end
    SetBinding(k, CMD)
    saveKeys()
    stop()
  end)
  say("Press a key (Esc: leave it)")
end
GL.CatchKey = catchKey
function GL.ClearKey()
  if I.InCombat() then return false end
  for _, old in ipairs({ GetBindingKey(CMD) }) do SetBinding(old) end
  saveKeys()
  return true
end

-- ------------------------------------------------------------------ its options
local function buildOptions()
  local c = DM.Cfg()
  c.glassWin = type(c.glassWin) == "table" and c.glassWin or {}
  local f = T.Window("EverArrowGlassOptions", 290, 330, "See-through map", c.glassWin)
  opts = f
  if not c.glassWin.at then f:ClearAllPoints(); f:SetPoint("LEFT", UIParent, "LEFT", 40, 60) end
  if f.SetFrameStrata then f:SetFrameStrata("DIALOG") end
  f.note = T.Text(f, 11, T.c.dim); f.note:SetPoint("TOPLEFT", 16, -36); f.note:SetWidth(258)
  f.show = T.Check(f, "Show it in dungeons", GL.On, function(v) GL.Set(v) end)
  f.show:SetPoint("TOPLEFT", 16, -66)
  f.size = T.Slider(f, "Size", MINS, MAXS, 5, size, GL.SetSize, "%d%%", "How big it is - or drag its corner.")
  f.size:SetPoint("TOPLEFT", 16, -96)
  f.clear = T.Slider(f, "Transparency", 0, 90, 5, clear, GL.SetClear, "%d%%", "How much of the game shows through it.")
  f.clear:SetPoint("TOPLEFT", 16, -138)
  local kl = T.Text(f, 12, T.c.text); kl:SetPoint("TOPLEFT", 16, -189); kl:SetText("Its key")
  f.key = T.Button(f, "Not set", 120, 22); f.key:SetPoint("TOPLEFT", 88, -184)
  f.unkey = T.Button(f, "Clear", 54, 22); f.unkey:SetPoint("LEFT", f.key, "RIGHT", 6, 0)
  f.said = T.Text(f, 11, T.c.dim); f.said:SetPoint("TOPLEFT", 16, -210); f.said:SetWidth(258)
  local function keyText(msg)
    f.said:SetText(msg or "")
    f.key:SetText(f.key.catching and "..." or GL.Key() or "Not set")
    f.unkey:SetShown(GL.Key() ~= nil)
  end
  f.key.tip = "Click, then press the key that shows or hides the see-through map"
  f.key:SetScript("OnClick", function(b) catchKey(b, keyText) end)
  f.unkey:SetScript("OnClick", function() if GL.ClearKey() then keyText() else keyText("Not in a fight - try again after it.") end end)
  f.names = T.Check(f, "Boss names", function() return cfg().names ~= false end, GL.SetNames)
  f.names:SetPoint("TOPLEFT", 16, -242)
  f.fights = T.Check(f, "Hide it during fights", function() return cfg().fights == true end, GL.SetFights)
  f.fights:SetPoint("TOPLEFT", 16, -266)
  local reset = T.Button(f, "Reset", 76, 22); reset:SetPoint("BOTTOMLEFT", 14, 12)
  reset.tip = "Its size, place and look as at first (its key stays)"
  reset:SetScript("OnClick", GL.Reset)
  local done = T.Button(f, "Done", 76, 22); done:SetPoint("BOTTOMRIGHT", -14, 12)
  done:SetScript("OnClick", function() f:Hide() end)
  f.reset, f.done = reset, done
  function f.Refresh()
    f.show:Refresh(); f.names:Refresh(); f.fights:Refresh(); f.size.Refresh(); f.clear.Refresh(); keyText()
    f.note:SetText(DG.State() and "Drag the map to move it, its corner to size it." or "You'll see it inside a dungeon.")
  end
  f:SetScript("OnShow", function() f.inside = DG.State() ~= nil; f.Refresh(); GL.Sync() end)
  f:SetScript("OnHide", function() if V then V.drag = nil end; if f.key.catching then f.key.catching() end; GL.Sync() end)
  f:Hide()
  return f
end
function GL.Options(on)
  if not opts then buildOptions() end
  if on == nil then on = not opts:IsShown() end
  opts:SetShown(on and true or false)
  return opts
end

-- ------------------------------------------------------------------ kept up to date
local acc = 0
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 0.25 then return end
  acc = 0
  if GL.On() and DG.State() or V and V.frame:IsShown() then pcall(GL.Sync) end
end)
I:On("PLAYER_REGEN_DISABLED", function() fighting = true; if opts and opts.key.catching then opts.key.catching("Not in a fight - try again after it.") end; if GL.On() then pcall(GL.Sync) end end)
I:On("PLAYER_REGEN_ENABLED", function() fighting = false; if GL.On() then pcall(GL.Sync) end end)
I:On("PLAYER_ENTERING_WORLD", function() fighting = I.InCombat(); if V then V.outKey = nil end end)

I:Command("glass", "the see-through dungeon map over the game: show / hide it; 'options': size, transparency, its key", function(arg)
  if arg == "options" then GL.Options(true) return end
  GL.Toggle()
  if GL.On() then I:Print("See-through map: on. The cog under it (or /everarrow glass options): size, transparency, its key.") else I:Print("See-through map: off.") end
end)
