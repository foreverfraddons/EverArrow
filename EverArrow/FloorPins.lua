-- EverArrow: the ways between floors (Floors.lua) shown to everyone - a small stairs or ladder icon on
-- the world map and on the minimap at each end of a way. Point at one and it says what it is:
-- "Stairs up to Floor 2" and the place's name. Settings: "Stairs on the maps".
-- And the stairs of the whole world (StairWays.lua): the ones on your way always, larger and in green; the others where the map shows a place
-- closely enough (a city, or zoomed in), one icon for a staircase, none over another.
local I = EverArrow
local D, T, F, TK = I.Data, I.T, I.Floors, I.Track
local FP = {}
I.FloorPins = FP

local ICON = { stairs = "stairs", ramp = "stairs", ladder = "ladder", lift = "ladder" }
local function on() return I.db and I.db.stairs ~= false end

-- what one end says: l = the way, upEnd = true at its lower end (from here it goes up)
local function describe(i, l, upEnd, lift)
  local kind = F.KIND_NAME[F.Kind(l)]
  local a = F.Areas(i)[l.a]
  if lift then
    return kind, F.FloorName(i, l.a, l.lo) .. " <-> " .. F.FloorName(i, l.a, l.hi), a and a.name
  end
  return kind .. (upEnd and " up" or " down"), "to " .. F.FloorName(i, l.a, upEnd and l.hi or l.lo), a and a.name
end
local function showTip(s)
  if s.stair then
    local a = s.stair
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:AddLine(I.Tr(a.way and (a.up and "Up the stairs" or "Down the stairs") or "Stairs"), T.c.gold[1], T.c.gold[2], T.c.gold[3])
    GameTooltip:AddLine(I.Tr(("%s yd up"):format(math.floor(a.rise + 0.5))), 1, 1, 1)
    if a.way then GameTooltip:AddLine(I.Tr("On your way"), 0.45, 1, 0.4) end
    GameTooltip:Show()
    return
  end
  if not (s.i and s.link) then return end
  local l = F.Links(s.i)[s.link]
  if not l then return end
  local head, to, place = describe(s.i, l, s.upEnd, s.lift)
  GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
  GameTooltip:AddLine(head, T.c.gold[1], T.c.gold[2], T.c.gold[3])
  GameTooltip:AddLine(to, 1, 1, 1)
  if place then GameTooltip:AddLine(place, 0.7, 0.7, 0.7) end
  GameTooltip:Show()
end
local function hideTip() GameTooltip:Hide() end
local function newPin(parent, size)
  local b = CreateFrame("Frame", nil, parent)
  b:SetSize(size, size)
  b:EnableMouse(true)
  if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end     -- (only pointing at it: clicks go through)
  b.tex = b:CreateTexture(nil, "OVERLAY", nil, 5)
  b.tex:SetAllPoints()
  -- a little arrow in its corner: up or down
  b.dir = b:CreateTexture(nil, "OVERLAY", nil, 6)
  b.dir:SetTexture(I.MEDIA .. "arrow4")
  b.dir:SetSize(size * 0.55, size * 0.55)
  b.dir:SetPoint("CENTER", b, "TOPRIGHT", -1, -1)
  b:SetScript("OnEnter", showTip)
  b:SetScript("OnLeave", hideTip)
  return b
end
local function dress(b, i, id, l, upEnd, lift)
  b.i, b.link, b.upEnd, b.lift, b.stair = i, id, upEnd, lift, nil
  b.tex:SetVertexColor(1, 1, 1)
  b.tex:SetTexture(I.MEDIA .. (ICON[F.Kind(l)] or "stairs"))
  if lift then
    b.dir:Hide()
  else
    b.dir:SetRotation(upEnd and 0 or math.pi)
    if upEnd then b.dir:SetVertexColor(0.45, 1, 0.4) else b.dir:SetVertexColor(1, 0.75, 0.3) end
    b.dir:Show()
  end
end
local function isLift(l) local n = l.n; return math.abs(n[1] - n[3]) <= 8 and math.abs(n[2] - n[4]) <= 8 end

-- a staircase of the world (a = { x, y, rise, way = on your way, up })
local function dressStair(b, a)
  b.stair, b.link = a, nil
  b.tex:SetTexture(I.MEDIA .. "stairs")
  local up = not a.way or a.up
  if a.way then b.tex:SetVertexColor(0.45, 1, 0.55) else b.tex:SetVertexColor(1, 1, 1) end
  b.dir:SetRotation(up and 0 or math.pi)
  if up then b.dir:SetVertexColor(0.45, 1, 0.4) else b.dir:SetVertexColor(1, 0.75, 0.3) end
  b.dir:SetShown(a.way and true or false)
end
-- (user 2026-12-27: "Hide stairs on map smaller then 10 yards up": the whole staircase from its lowest foot to its top, as the tip says it -
-- on the world map and the minimap, on your way or not; the arrow and its steps still tell you of them)
FP.LEAST = 10
local tall = {}
function FP:Forget() tall = {} end                 -- (tests: another height)
local allCases
local function big(i, g)
  local t = tall[i]
  if not t then
    t = {}
    for _, c in ipairs(allCases(i)) do t[c.g] = math.floor(c.rise + 0.5) >= FP.LEAST and c.rise or nil end
    tall[i] = t
  end
  return t[g]                     -- (its whole height)
end
-- the ones on your way, first: { x, y, rise, way, up }, one for each staircase, at the end you come to
local function onWay(here)
  local out, by = {}, {}
  local SW = I.Stairways
  if not (SW and here and TK:Current()) or I.OnTaxi() then return out, by end
  local ok, list = pcall(SW.Ahead, here, TK:Path(here))
  for _, a in ipairs(ok and list or {}) do
    local p = a.s.p
    local k = a.up and 1 or #p - 2
    local last = out[#out]
    local whole = big(here.i, a.s.g)
    if whole then
    -- (the next flight of the same stairs, the same way: one icon)
    if last and last.g == a.s.g and last.up == a.up then last.rise = whole
    else out[#out + 1] = { x = p[k], y = p[k + 1], rise = whole, way = true, up = a.up, g = a.s.g, u = a.s.u } end
    end
    by[a.s.g] = true
  end
  return out, by
end
-- all of a continent, one for each staircase: at its lowest foot
local cases = {}
function allCases(i)
  if cases[i] then return cases[i] end
  local out, by = {}, {}
  for _, s in ipairs(I.Stairways and I.Stairways.List(i) or {}) do
    local c = by[s.g]
    if not c then c = { x = s.p[1], y = s.p[2], lo = s.p[3], hi = s.p[#s.p], g = s.g, u = s.u }; by[s.g] = c; out[#out + 1] = c end
    if s.p[3] < c.lo then c.x, c.y, c.lo = s.p[1], s.p[2], s.p[3] end
    c.hi = math.max(c.hi, s.p[#s.p])
    c.rise = c.hi - c.lo
  end
  cases[i] = out
  return out
end

-- ------------------------------------------------------------------ the world map
local wm = { pins = {}, n = 0 }
local UNDERCITY = 1458
local function overlay()
  local QQ = rawget(_G, "Questicus")
  return QQ and QQ.Pins and QQ.Pins.overlay or nil
end
function FP:RefreshMap()
  for k = 1, #wm.pins do wm.pins[k]:Hide() end
  wm.n = 0
  if not (on() and WorldMapFrame and WorldMapFrame:IsShown() and D:Ready()) then return end
  local c, sc = TK.Canvas()
  if not c then return end
  local map = WorldMapFrame:GetMapID()
  if not map then return end
  local inst = D:WorldPos(map, 0.5, 0.5)
  if not inst then return end
  local links = F.Links(inst)
  local parent = overlay() or c
  if not wm.frame then
    wm.frame = CreateFrame("Frame", nil, parent)
    wm.frame:SetAllPoints(c)
  elseif wm.frame:GetParent() ~= parent then
    wm.frame:SetParent(parent)
    wm.frame:SetAllPoints(c)
  end
  wm.frame:SetFrameStrata(WorldMapFrame:GetFrameStrata() or "HIGH")
  wm.frame:SetFrameLevel((parent:GetFrameLevel() or 1) + 12)
  local cw, ch = c:GetWidth(), c:GetHeight()
  local cs = (c.GetScale and c:GetScale()) or (sc and sc.GetCanvasScale and sc:GetCanvasScale()) or 1
  if type(cs) ~= "number" or cs <= 0 then cs = 1 end
  local function put(id, l, x, y, upEnd, lift)
    local mx, my = TK.MapXY({ i = inst, x = x, y = y }, map)
    if not mx or mx < 0 or mx > 1 or my < 0 or my > 1 then return end
    wm.n = wm.n + 1
    local b = wm.pins[wm.n]
    if not b then b = newPin(wm.frame, 18); wm.pins[wm.n] = b end
    dress(b, inst, id, l, upEnd, lift)
    b:SetSize(18, 18)
    b:SetScale(1 / cs)
    b:ClearAllPoints()
    b:SetPoint("CENTER", c, "TOPLEFT", mx * cw * cs, -my * ch * cs)
    b:Show()
  end
  for id, l in pairs(links) do
    if type(l.n) == "table" and #l.n >= 4 then
      local lift = isLift(l)
      put(id, l, l.n[1], l.n[2], true, lift)
      if not lift then put(id, l, l.n[3], l.n[4], false, false) end
    end
  end
  -- the stairs of the world
  local spots = {}
  local function stair(a, size, gap)
    if a.u ~= (map == UNDERCITY) then return end          -- (the Undercity lies under Tirisfal: each on its own map)
    local mx, my = TK.MapXY({ i = inst, x = a.x, y = a.y }, map)
    if not mx or mx < 0 or mx > 1 or my < 0 or my > 1 then return end
    local px, py = mx * cw * cs, my * ch * cs
    for _, q in ipairs(spots) do if math.abs(q[1] - px) < gap and math.abs(q[2] - py) < gap then return end end
    spots[#spots + 1] = { px, py }
    wm.n = wm.n + 1
    local b = wm.pins[wm.n]
    if not b then b = newPin(wm.frame, 18); wm.pins[wm.n] = b end
    dressStair(b, a)
    b:SetSize(size, size)
    b:SetScale(1 / cs)
    b:ClearAllPoints()
    b:SetPoint("CENTER", c, "TOPLEFT", px, -py)
    b:Show()
  end
  local here = D:PlayerPos()
  local way, by = {}, {}
  if here and here.i == inst and TK.Lined("map") then way, by = onWay(here) end
  for _, a in ipairs(way) do stair(a, 22, 10) end
  -- (how close the map is: pixels a yard, from its two corners)
  local i1, x1, y1 = D:WorldPos(map, 0, 0)
  local i2, x2, y2 = D:WorldPos(map, 1, 1)
  if i1 == inst and i2 == inst and x1 and x2 and math.abs(y1 - y2) > 1 and cw * cs / math.abs(y1 - y2) >= FP.CLOSE then
    local ax, bx, ay, by2 = math.min(x1, x2), math.max(x1, x2), math.min(y1, y2), math.max(y1, y2)
    local n = 0
    for _, a in ipairs(allCases(inst)) do
      if not by[a.g] and big(inst, a.g) and a.x >= ax and a.x <= bx and a.y >= ay and a.y <= by2 then
        stair(a, 16, 18)
        n = n + 1
        if n > 300 then break end
      end
    end
  end
end
FP.CLOSE = 0.5
local hooked
local function hook()
  if hooked or not WorldMapFrame then return end
  hooked = true
  local function soon() I.Throttle("eafpwm", 0.05, function() FP:RefreshMap() end) end
  WorldMapFrame:HookScript("OnShow", soon)
  if hooksecurefunc and WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", soon) end
  if hooksecurefunc and WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", soon) end
end

-- ------------------------------------------------------------------ the minimap
local mm = { pins = {}, n = 0 }
local function getc(n)
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not f then return end
  local ok, v = pcall(f, n)
  if ok and v ~= nil then return tostring(v) end
end
local function hideMini() for k = 1, #mm.pins do mm.pins[k]:Hide() end; mm.n = 0 end
local function updateMini()
  if not (on() and Minimap and I.ready) then if mm.n > 0 then hideMini() end return end
  if I.OnTaxi() or not Minimap:IsVisible() then if mm.n > 0 then hideMini() end return end
  local here = D:PlayerPos()
  if not here or not here.i then if mm.n > 0 then hideMini() end return end
  local links = F.Links(here.i)
  local stairs = I.Stairways and I.Stairways.List(here.i) or {}
  if next(links) == nil and #stairs == 0 then if mm.n > 0 then hideMini() end return end
  if not mm.frame then
    mm.frame = CreateFrame("Frame", nil, Minimap)
    mm.frame:SetAllPoints(Minimap)
    mm.frame:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 6)
  end
  local k = TK.MinimapScale and TK.MinimapScale() or 0.3
  local half = (Minimap:GetWidth() or 140) / 2 - 6
  local rot = getc("rotateMinimap") == "1"
  local f = rot and GetPlayerFacing and GetPlayerFacing() or 0
  if I.Secret(f) or type(f) ~= "number" then f = 0 end
  local cs, sn = math.cos(f), math.sin(f)
  local used = 0
  for id, l in pairs(links) do
    local n = l.n
    if type(n) == "table" and #n >= 4 then
      local lift = isLift(l)
      for e = 1, (lift and 1 or 2) do
        local wx, wy = n[e * 2 - 1], n[e * 2]
        local ex, ny = -(wy - here.y) * k, (wx - here.x) * k
        if rot then ex, ny = ex * cs + ny * sn, ny * cs - ex * sn end      -- (turned by MINUS your facing: what you face is at the top)
        if ex * ex + ny * ny < half * half then
          used = used + 1
          local b = mm.pins[used]
          if not b then b = newPin(mm.frame, 13); mm.pins[used] = b end
          if b.stair or b.link ~= id or b.upEnd ~= (e == 1) or b.i ~= here.i then dress(b, here.i, id, l, e == 1, lift) end
          b:ClearAllPoints()
          b:SetPoint("CENTER", Minimap, "CENTER", ex, ny)
          b:Show()
        end
      end
    end
  end
  -- the stairs of the world: the ones on your way, and what is near you
  -- (the level you're really on: the game's map says "Undercity" at the lifts' tops too)
  local N = I.Nav
  local below = here.fz ~= nil
  if below and N and N.Low then below = N.Low(here) end
  local spots = {}
  local function stair(a, size, gap)
    if a.u ~= below then return end
    local ex, ny = -(a.y - here.y) * k, (a.x - here.x) * k
    if rot then ex, ny = ex * cs + ny * sn, ny * cs - ex * sn end
    if ex * ex + ny * ny >= half * half then return end
    for _, q in ipairs(spots) do if math.abs(q[1] - ex) < gap and math.abs(q[2] - ny) < gap then return end end
    spots[#spots + 1] = { ex, ny }
    used = used + 1
    local b = mm.pins[used]
    if not b then b = newPin(mm.frame, 13); mm.pins[used] = b end
    dressStair(b, a)
    b:SetSize(size, size)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", ex, ny)
    b:Show()
  end
  local way, by = {}, {}
  if TK.Lined("mini") then way, by = onWay(here) end
  for _, a in ipairs(way) do stair(a, 16, 8) end
  for _, a in ipairs(#stairs > 0 and allCases(here.i) or {}) do
    if not by[a.g] and big(here.i, a.g) and math.abs(a.x - here.x) < 60 and math.abs(a.y - here.y) < 60 then stair(a, 12, 13) end
  end
  -- (the map is open: its icons follow the way)
  local sig = ""
  for _, a in ipairs(way) do sig = sig .. a.g .. (a.up and "u" or "d") end
  if sig ~= mm.sig then mm.sig = sig; if WorldMapFrame and WorldMapFrame:IsShown() then pcall(FP.RefreshMap, FP) end end
  for j = used + 1, #mm.pins do mm.pins[j]:Hide() end
  mm.n = used
end

function FP:Refresh()
  for k = 1, #mm.pins do mm.pins[k].link = nil end       -- (dressed again: a way may have changed kind)
  pcall(updateMini)
  pcall(FP.RefreshMap, FP)
end
I:On("IN_READY", function()
  hook()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.3, function() pcall(updateMini) end) end
end)
I:On("IN_FLOORS_CHANGED", function() FP:Refresh() end)
I:On("IN_FLOOR", function() FP:Refresh() end)
