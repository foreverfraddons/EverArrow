-- EverArrow tracking: what you are being led to right now.
--   the game's own waypoint pin (world map, minimap, in the world) on the target,
--   an arrow with the distance, a line on the world map and the minimap along the way,
--   and a light on the target itself once you're close (its name plate).
-- The arrow and the line follow EverArrow's own pathing (Nav.lua, taken from Questicus: round walls and
-- water, along ground ForeverDB and your own walking know); the pin is Waypoint.lua's, the marker in
-- the world Beacon.lua's.
-- TK:Aim{ pt, label, key, final, radius } sets what is pointed at; TK.onReach(aim) is called there.
local I = EverArrow
local T, D = I.T, I.Data
local TK = {}
I.Track = TK

local atan2 = math.atan2 or math.atan
local aim                       -- { pt, label, sub, key, final, radius }
local goal                      -- the trip's end (drawn on the map while a step points somewhere else)
TK.onReach = nil

local function getc(n)
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not f then return end
  local ok, v = pcall(f, n)
  if ok and v ~= nil then return tostring(v) end
end
local function setc(n, v)
  local f = (C_CVar and C_CVar.SetCVar) or SetCVar
  if f then pcall(f, n, tostring(v)) end
end

-- ------------------------------------------------------------------ the way (Nav.lua)
local pathAt, pathFor, pathList = 0, nil, nil
function TK:Path(here)
  if not (aim and here) or here.i ~= aim.pt.i then return nil end
  local now = GetTime and GetTime() or 0
  if pathList and pathFor == aim.pt and now - pathAt < 0.1 then return pathList end
  local list
  local function route(to)
    I.Nav.lead = to                      -- (searched before every other way: see Nav.Background)
    local ok, p = pcall(I.Nav.Route, I.Nav, here, to)
    if ok and type(p) == "table" and #p > 0 then return p elseif not ok then I:Debug(p) end
  end
  if I.Nav and not I.OnTaxi() then
    -- (along a creature's patrol route: what is left of it - Patrol.lua)
    if I.Patrol and I.Patrol.Walking() then
      local ok, p = pcall(I.Patrol.Way, here, route)
      if ok then list = p else I:Debug(p) end
    end
    list = list or route(aim.pt)
  end
  pathList, pathFor, pathAt = list or { aim.pt }, aim.pt, now
  return pathList
end

-- ------------------------------------------------------------------ the game's waypoint pin (Waypoint.lua)
local function pin(pt, label, area, tight) return I.Waypoint:Pin(pt, label, area, tight) end
local function unpin() I.Waypoint:Clear() end

-- ------------------------------------------------------------------ the arrow
local arrow
-- the arrow's looks (settings): five flat ones - Media\arrow, arrow2 ... arrow5, all pointing up, turned - and five
-- 3D ones - Media\arrow3d, arrow3d2 ... arrow3d5: atlases of an arrow seen from behind and above, turned and tilted,
-- so it points up and down as well, from the height the walking map gives. The 3D look shows while your height is
-- known; the flat one stands in where it isn't (and always, with 3D off)
TK.ARROWS = { "Classic", "Chevrons", "Needle", "Dart", "Broad" }
TK.ARROWS3D = { "Round", "Classic", "Chevrons", "Needle", "Broad" }
function TK.ArrowArt(n)
  n = n or (I.db and I.db.arrow and I.db.arrow.style) or 1
  if type(n) ~= "number" or n < 2 or n > #TK.ARROWS then return I.MEDIA .. "arrow" end
  return I.MEDIA .. "arrow" .. n
end
function TK.Art3D(n)
  n = n or (I.db and I.db.arrow and I.db.arrow.style3d) or 1
  if type(n) ~= "number" or n < 2 or n > #TK.ARROWS3D then return I.MEDIA .. "arrow3d" end
  return I.MEDIA .. "arrow3d" .. n
end
function TK.Use3D() return not (I.db and I.db.arrow and I.db.arrow.use3d == false) end
-- a 3D atlas: 1024 x 1024, 64 px frames, 16 a row; 33 turns from straight ahead to behind (target on the left - the
-- right is the same frame mirrored), 7 tilts from 30 deg down to 30 deg up in 10s
local A3 = { FR = 64, W = 1024, H = 1024, COLS = 16, NY = 33, P0 = -30, PS = 10, NP = 7 }
-- show an arrow texture in a look and point it: rel = the way to go against where you face (radians, left positive -
-- as SetRotation), pitch = up (+) or down (-) in radians, d3 = the 3D look (else the flat one, which can't tilt),
-- n = which look (default: the one set)
function TK.Point(tex, rel, pitch, d3, n)
  if not (rel and rel == rel and rel ~= math.huge and rel ~= -math.huge) then rel = 0 end
  if not (pitch and pitch == pitch and pitch ~= math.huge and pitch ~= -math.huge) then pitch = 0 end
  local art = d3 and TK.Art3D(n) or TK.ArrowArt(n)
  if tex.eaArt ~= art then tex:SetTexture(art); tex.eaArt = art end
  if d3 then
    tex:SetRotation(0)
    local a = ((rel + math.pi) % (2 * math.pi)) - math.pi
    local k = math.floor(math.abs(a) / math.pi * (A3.NY - 1) + 0.5)
    local j = math.floor((math.deg(pitch) - A3.P0) / A3.PS + 0.5)
    if j < 0 then j = 0 elseif j > A3.NP - 1 then j = A3.NP - 1 end
    local idx = j * A3.NY + k
    local c, r = idx % A3.COLS, math.floor(idx / A3.COLS)
    -- (half a pixel in from the cell's edges: nothing of the next frame filters in)
    local l, rr = (c * A3.FR + 0.5) / A3.W, ((c + 1) * A3.FR - 0.5) / A3.W
    -- (on the right: the left one mirrored - not straight ahead or behind, which would flicker as you turn)
    if a < 0 and k > 0 and k < A3.NY - 1 then l, rr = rr, l end
    tex:SetTexCoord(l, rr, (r * A3.FR + 0.5) / A3.H, ((r + 1) * A3.FR - 0.5) / A3.H)
  else
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetRotation(rel)
  end
end
-- settings changed: the art, the size, where it sits
function TK:ApplyArrowLook()
  if not arrow then return end
  TK.Point(arrow.tex, 0, 0, TK.Use3D())
  arrow:SetScale(I.db.arrow.scale or 1)
  TK:PlaceArrow()
end
local function buildArrow()
  local cfg = I.db.arrow
  -- (once: the 3D arrow - it points up and down too; the old looks stay in the settings)
  -- (r52's one-time switch put everyone on the 3D look; who has since picked a flat shape keeps the flat one)
  if cfg.got3d and cfg.use3d == nil and cfg.style ~= 6 then cfg.use3d = false end
  if not cfg.got3d then cfg.got3d = true; cfg.use3d = true end
  -- (r52 kept the 3D look as shape 6: now it's its own setting beside the flat shape)
  if cfg.style == 6 then cfg.style = 1; cfg.use3d = true end
  if cfg.style3d == nil then cfg.style3d = 1 end
  local f = CreateFrame("Button", "EverArrowArrow", UIParent)
  arrow = f
  f:SetSize(56, 56)
  f:SetScale(cfg.scale or 1)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:RegisterForClicks("RightButtonUp")
  T.Place(f, cfg.at, "TOP", 0, -250)
  f:SetScript("OnDragStart", function(s) if not I.Panel.Locked() then s.moving = true; s:StartMoving() end end)
  f:SetScript("OnDragStop", function(s) if not s.moving then return end s.moving = nil; s:StopMovingOrSizing(); cfg.at = T.SaveSpot(s) end)
  -- right-click: the settings (Shift + right-click stops leading - a plain right-click did, by accident)
  f:SetScript("OnClick", function()
    if IsShiftKeyDown and IsShiftKeyDown() then TK:Stop("you")
    elseif I.Menu and I.Menu.Open then I.Menu:Open() end
  end)
  f.glow = f:CreateTexture(nil, "BACKGROUND")
  f.glow:SetTexture(I.MEDIA .. "glow")
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(82, 82)
  f.glow:SetVertexColor(T.c.teal[1], T.c.teal[2], T.c.teal[3], 0.4)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  TK.Point(f.tex, 0, 0, TK.Use3D())
  f.tex:SetAllPoints()
  f.here = f:CreateTexture(nil, "ARTWORK")
  f.here:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  f.here:SetSize(36, 36)
  f.here:SetPoint("CENTER")
  f.here:Hide()
  -- on a lift: a lift car with chevrons running the way it goes, in place of the arrow
  f.lift = f:CreateTexture(nil, "ARTWORK")
  f.lift:SetTexture(I.MEDIA .. "lift")
  f.lift:SetSize(50, 50)
  f.lift:SetPoint("CENTER", -9, 0)
  f.lift:SetVertexColor(T.c.teal[1], T.c.teal[2], T.c.teal[3])
  f.lift:Hide()
  f.chev = {}
  for n = 1, 3 do
    local c = f:CreateTexture(nil, "OVERLAY")
    c:SetTexture(I.MEDIA .. "liftchev")
    c:SetSize(30, 30)
    c:SetPoint("CENTER", 22, 0)
    c:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3])
    c:SetAlpha(0)
    c:Hide()
    local g = c:CreateAnimationGroup()
    g:SetLooping("REPEAT")
    local fadeIn = g:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0); fadeIn:SetToAlpha(1); fadeIn:SetDuration(0.35); fadeIn:SetOrder(1)
    fadeIn:SetStartDelay((n - 1) * 0.3)
    local move = g:CreateAnimation("Translation")
    move:SetDuration(0.9); move:SetOrder(1)
    move:SetStartDelay((n - 1) * 0.3)
    local fadeOut = g:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1); fadeOut:SetToAlpha(0); fadeOut:SetDuration(0.55); fadeOut:SetOrder(1)
    fadeOut:SetStartDelay(0.35 + (n - 1) * 0.3)
    c.g, c.move = g, move
    f.chev[n] = c
  end
  f.dist = T.Text(f, 13, T.c.text, "OUTLINE")
  f.dist:SetPoint("TOP", f, "BOTTOM", 0, -2)
  f.dist:SetJustifyH("CENTER")
  f.label = T.Text(f, 11, T.c.gold, "OUTLINE")
  f.label:SetPoint("TOP", f.dist, "BOTTOM", 0, -2)
  f.label:SetJustifyH("CENTER")
  f.label:SetWidth(240)
  f.label:SetWordWrap(false)
  f:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("EverArrow", T.c.teal[1], T.c.teal[2], T.c.teal[3])
    if aim then GameTooltip:AddLine(aim.label or "", 1, 1, 1) end
    -- what the addon that set it says about it (Questicus: its step, the quests, what is left to do)
    local info = I.TargetInfo and I:TargetInfo()
    if info then
      if info.step then GameTooltip:AddLine(("%s step %d"):format(info.from or "", info.step), T.c.gold[1], T.c.gold[2], T.c.gold[3]) end
      if info.text and info.text ~= aim.label then GameTooltip:AddLine(info.text, 1, 1, 1, true) end
      for _, q in ipairs(info.quests or {}) do GameTooltip:AddLine(q, 1, 0.82, 0) end
      for _, l in ipairs(info.objectives or {}) do GameTooltip:AddLine("  " .. l, 0.85, 0.85, 0.85) end
    end
    GameTooltip:AddLine(I.Tr(I.Panel.Locked() and "Locked in place. Right-click: settings. Shift + right-click: stop leading."
      or "Drag to move. Right-click: settings. Shift + right-click: stop leading."), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  TK:PlaceArrow()
end
-- where the arrow sits: always on its own spot - the one you gave it in the layout mode (or by dragging
-- it). It no longer moves beside the step card; only its name line goes while the card is up (the card
-- says what it is).
function TK:PlaceArrow()
  if not arrow then return end
  if TK.preview then return end         -- (layout mode: it sits in its box there)
  local card = _G.EverArrowGuide
  arrow:ClearAllPoints()
  T.Place(arrow, I.db.arrow.at, "TOP", 0, -250)
  arrow.label:SetShown(not (card and card:IsShown()) and not (I.HeadsUp and I.HeadsUp.On()))
  arrow.dist:SetShown(not (I.HeadsUp and I.HeadsUp.On()))
end

-- (the bar, the dial or the ring shows it all instead - Panel.lua)
local function panelOn() return I.Panel ~= nil and I.Panel.On() end
local function hudOn() return panelOn() or I.HeadsUp and I.HeadsUp.On() end

-- how far up or down the way goes: your height (the walking map's, Nav.Z) against the height of the way a few yards
-- on (a corner right at your feet would tip the arrow about) - eased, so it tilts smoothly. -> pitch (radians, up +)
-- and a few words for under the arrow about the target's height ("" when it's about level or not known)
local TILT_ON, TILT_MAX, TILT_FLAT, WORDS_DZ = 7, math.rad(34), 1.5, 6
local tiltNow, tiltAt, zKnownAt = 0, nil, nil
local function finite(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
function TK.Tilt(here, p, wp)
  local want, words = 0, ""
  local z, zsrc
  if I.Nav and I.Nav.Z then z, zsrc = I.Nav.Z(here) end
  -- (in the air - a jump has no arc in the height - the arrow keeps its tilt)
  if zsrc == "falling" then return tiltNow, "", TK.Use3D() end
  if finite(z) then
    -- (the way from the point you're led to on: the spot TILT_ON yards along it, its height between the corners)
    local list, from = p, 1
    if p then
      for k = 1, #p do if p[k] == wp then from = k; break end end
    else list = { wp } end
    local px, py, pz = here.x, here.y, z
    local left = TILT_ON
    local tx, ty, tz
    for k = from, #list do
      local q = list[k]
      if not (q and q.z) then break end
      local seg = math.sqrt((q.x - px) ^ 2 + (q.y - py) ^ 2)
      if seg >= left and seg > 0 then
        local f = left / seg
        tx, ty, tz = px + (q.x - px) * f, py + (q.y - py) * f, pz + (q.z - pz) * f
        break
      end
      tx, ty, tz = q.x, q.y, q.z
      left = left - seg
      px, py, pz = q.x, q.y, q.z
    end
    -- (the ground's own height at that spot - a long stretch to a far corner isn't one even slope; the floor
    -- nearest the stretch's height there)
    if tz and I.Mesh and I.Mesh.Candidates and I.Mesh.HeightAt then
      local c = I.Mesh.Candidates(here.i, tx, ty, tz)
      if c and #c == 1 then
        local hz, inside = I.Mesh.HeightAt(c[1][2], c[1][3], tx, ty)
        if inside and finite(hz) and math.abs(hz - tz) < 8 then tz = hz end
      end
    end
    if tz and math.abs(tz - z) >= TILT_FLAT then
      local hd = math.max(1, math.sqrt((tx - here.x) ^ 2 + (ty - here.y) ^ 2))
      want = math.max(-TILT_MAX, math.min(TILT_MAX, atan2(tz - z, hd)))
    end
    -- (the target itself: how far above or below you it is)
    local goal = aim and aim.pt
    local gz = goal and goal.i == here.i and (goal.z or (I.Mesh and I.Mesh.TargetSpawnZ and I.Mesh.TargetSpawnZ(goal)))
    if finite(gz) then
      local dz = gz - z
      if dz >= WORDS_DZ then words = " - " .. math.floor(dz + 0.5) .. " yd up"
      elseif dz <= -WORDS_DZ then words = " - " .. math.floor(-dz + 0.5) .. " yd down" end
    end
  end
  if not finite(want) then want = 0 end
  -- (the 3D look while your height is known - and a couple of seconds on, so a moment's gap doesn't flick it to the
  -- flat one and back)
  local now0 = GetTime()
  if finite(z) then zKnownAt = now0 end
  local d3 = TK.Use3D() and zKnownAt ~= nil and now0 - zKnownAt < 2
  if not d3 then tiltNow, tiltAt = 0, nil; return 0, words, false end
  local now = GetTime()
  local dt = tiltAt and math.min(0.5, now - tiltAt) or 0.5
  tiltAt = now
  tiltNow = tiltNow + (want - tiltNow) * math.min(1, dt * 4)
  if not finite(tiltNow) then tiltNow = 0 end
  return tiltNow, words, true
end
-- the lift car in place of the arrow (down = the chevrons run down)
-- (stairs: the same with a picture of stairs)
local function showLift(down, stairs)
  arrow.tex:Hide(); arrow.here:Hide()
  local art = stairs and "stairs" or "lift"
  if arrow.liftArt ~= art then arrow.liftArt = art; arrow.lift:SetTexture(I.MEDIA .. art) end
  arrow.lift:Show()
  for n, c in ipairs(arrow.chev) do
    if c.down ~= down or not c.g:IsPlaying() then
      c.down = down
      c.g:Stop()
      c:SetRotation(down and math.pi or 0)
      -- (big gold chevrons running the way the car goes, beside it: which way is plain at a glance)
      c:ClearAllPoints(); c:SetPoint("CENTER", 26, down and 16 or -16)
      c.move:SetOffset(0, down and -32 or 32)
      c:Show()
      c.g:Play()
    end
  end
end
local function hideLift()
  if not arrow.lift:IsShown() then return end
  arrow.lift:Hide()
  for _, c in ipairs(arrow.chev) do c.g:Stop(); c:Hide() end
end
TK.ShowLift, TK.HideLift = showLift, hideLift

-- riding a lift: from stepping onto it (at its stop, on the level it leaves from) till you step off it.
-- The game gives no height: the other level is known by the map / zone the game puts you in (Undercity's
-- below, Tirisfal's up top) - that changes as the car gets there. -> nil | "on" | "off" (there: step off)
-- (user: "When stepping onto lift, use a custom lift animation in place of the arrow and have On Lift under it,
-- detect in realtime when lift reached top floor, then have it say exit lift with normal arrow pointing off the
-- lift, when off lift resume route normally")
local function liftState(here, wp)
  local L = TK.lift
  -- (your level: the floor followed as you walk (Nav.Low), else the game's map; the map also changes on the ride
  -- itself - at some lifts before the car stops, at others (the Undercity's tops are still "Undercity") not at all)
  local low
  local site = (wp and wp.lift) or (L and L.site)
  if I.Nav and I.Nav.Low then low = I.Nav.Low(here, site) else low = here.fz ~= nil end
  local mapLow = here.fz ~= nil
  if wp and wp.lift and here.i == wp.i then
    local leaving = (wp.liftDown and not low) or (not wp.liftDown and low)
    local fl = I.Nav and I.Nav.Floor and I.Nav.Floor()
    local onIt = not (fl and wp.z and math.abs(fl - wp.z) > 4)      -- (not passing under / over it)
    if leaving and onIt and D.Dist(here, wp) < 3.5 and not (L and L.site == wp.lift) then
      L = { site = wp.lift, down = wp.liftDown, i = here.i, x = wp.x, y = wp.y, low = low, mapLow = mapLow }
    end
  end
  local now = GetTime and GetTime() or 0
  if L then
    local d = here.i == L.i and D.Dist(here, L) or 1e9
    local there = (low ~= L.low) or (mapLow ~= L.mapLow)
    if there and not L.flip then L.flip = now end
    -- (the game changes the map before the car stops: "On lift" a moment longer - the time it took last time from
    -- the change to you stepping off, kept per lift (2 s to start))
    if L.flip and not L.stepped and d > 1.5 then
      L.stepped = true
      local held = now - L.flip
      if held > 0.3 and held < 6 then
        local db = I.db
        db.liftHold = db.liftHold or {}
        local old = db.liftHold[L.site]
        db.liftHold[L.site] = old and (old * 2 + held) / 3 or held             -- (one early step off doesn't settle it)
      end
    end
    if (not there and d > 5) or (there and d > 6) then L = nil end   -- stepped off (before it went / at the other end)
  end
  TK.lift = L
  if not L then return nil end
  local state = "on"
  -- (the lift's timetable, once a ride has shown it: the car is at the other stop now - "Exit lift" as it stops)
  local where
  if I.Nav and I.Nav.CarWhere and I.Mesh and I.Mesh.Lifts then
    -- (the car you're on - a lift may have two: the one followed, else the one nearest where you got on)
    local car = I.Nav.Car and I.Nav.Car()
    if not (car and car.site == L.site and car.i == L.i) then
      car = nil
      local bd
      for _, l in ipairs(I.Mesh.Lifts()) do
        if l.site == L.site and l.i == L.i then
          local d = (l.bot.x - L.x) ^ 2 + (l.bot.y - L.y) ^ 2
          if not bd or d < bd then car, bd = l, d end
        end
      end
    end
    if car then where = I.Nav.CarWhere(car, L.low) end
  end
  L.where = where
  if where == "arr" then
    state = "off"
  elseif (low ~= L.low) or (mapLow ~= L.mapLow) then
    -- (no timetable yet: the level changed - the floor followed (you stepped off) or the game's map (on the way,
    -- before the car stops: a moment more))
    local hold = (I.db.liftHold and I.db.liftHold[L.site]) or 2
    if L.stepped or now - (L.flip or now) >= hold then state = "off" end
  end
  L.state = state
  return state, L
end
TK.LiftState = liftState

-- what the arrow does now, for Panel.lua: k = go / here / wait / fly / aboard / skull / seen / lift / words / far
local st = {}
TK.st = st
-- a quest's creature in view (user 2026-12-26: "Instead of saying right here when its targeted, it should say Your Target, it should only say your
-- here if you are less then 5 yards from a marked quest objective")
local HERE = 5
local function onSpot(here, pt)
  return type(pt) == "table" and pt.x and pt.y and here.i == pt.i and math.abs(here.x - pt.x) < HERE and math.abs(here.y - pt.y) < HERE
    and D.Dist(here, pt) < HERE and not (I.Floors and I.Floors.Elsewhere(here, pt)) and true or false
end
-- (the spot led to, or any other of the step's marked ones: `marked` = Questicus' list)
local function atSpot(here, marked)
  if not here then return false end
  local t = I.GetTarget and I:GetTarget()
  if onSpot(here, t and t.pt) then return true end
  for _, e in ipairs(type(marked) == "table" and marked or {}) do if onSpot(here, e.p) then return true end end
  return false
end
-- what you have targeted, alive and not someone else's -> "c123"
local function targetKey()
  local k = I.UnitKey("target")
  if not k then return nil end
  for _, f in ipairs({ UnitIsDead or false, UnitIsTapDenied or false }) do
    if f then
      local ok, r = pcall(f, "target")
      if ok and not I.Secret(r) and r then return nil end
    end
  end
  return k
end
local function sightWords(targeted, at) return targeted and " - your target" or at and " - you're here" or "\nin view - go for the skull" end
local function updateArrowCore(here)
  for k in pairs(st) do st[k] = nil end
  if not arrow then
    if not (aim and (I.db.arrow.shown or hudOn())) then return end
    buildArrow()
  end
  if not aim or not (I.db.arrow.shown or hudOn()) then arrow:Hide(); return end
  -- (only when not riding: hidden and shown again every frame the chevrons' animation restarted each time - one
  -- faded chevron standing still)
  if not (TK.lift and TK.lift.state == "on" or TK.stairs) then hideLift() end
  TK.stairs = nil
  -- (the arrow itself can be off while the heads up shows what it says)
  arrow:SetShown(I.db.arrow.shown ~= false and not panelOn())
  local hud = hudOn() and not TK.preview
  arrow.dist:SetShown(not hud)
  if hud then arrow.label:Hide() end
  local info = I.TargetInfo and I:TargetInfo()
  arrow.label:SetText(info and info.step and ((info.step .. ". ") .. (aim.label or "")) or (aim.label or ""))
  if I.OnTaxi() then
    arrow.tex:Hide(); arrow.here:Hide()
    arrow.dist:SetText("in flight")
    st.k = "fly"
    return
  end
  -- on a boat or zeppelin under way: nothing to walk to till it docks (Ships.lua)
  local SH = I.Ships
  if SH then
    local on, r, left, sure = SH.Aboard()
    if on then
      arrow.tex:Hide(); arrow.here:Hide()
      arrow.dist:SetText("on board" .. (aim.note and aim.note ~= "on board" and ("\n" .. aim.note) or r and left and ("\ndocks in " .. (sure and SH.Clock(left) or ("about " .. I.Time(left / 1000)))) or ""))
      st.k, st.left, st.sure = "aboard", left, sure
      return
    end
  end
  -- one of the tracked quest's creatures in sight or targeted (Objectives.lua): it is marked with a green
  -- arrow above it, so this one stops pointing (an addon can't tell where it stands, only that it's there)
  local O = I.Objectives
  if O and O.Sight then
    local su, sname, targeted = O.Sight()
    if su then
      -- (Questicus' rule: no direction - the nearest spawn marker is often not the one it stands on, so an
      -- arrow would lead away from it)
      arrow.tex:Hide(); arrow.here:Show()
      arrow.here:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
      arrow.skull = true
      st.k, st.name, st.target, st.at = "skull", sname, targeted, atSpot(here)
      arrow.dist:SetText((sname or "Your quest's creature") .. sightWords(st.target, st.at))
      return
    end
    arrow.here:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  end
  -- Questicus' kill / collect step whose mob is in view (its Marks put the skull on it): Questicus' own rule
  if info and info.kind == "complete" then
    local QQ = rawget(_G, "Questicus")
    local v = QQ and QQ.Guide and QQ.Guide.inView
    if type(v) == "table" and v.src then
      -- (the one you have targeted, when it's one of this step's: it may want more than one kind)
      local src, tk = v.src, targetKey()
      if tk and tk ~= src and QQ.Spots and QQ.Spots.Source then
        for _, e in ipairs(type(QQ.Spots.entries) == "table" and QQ.Spots.entries or {}) do
          if QQ.Spots.Source(e.p) == tk then src = tk break end
        end
      end
      local okN, name = false, nil
      if QQ.Data and QQ.Data.Name then okN, name = pcall(QQ.Data.Name, QQ.Data, src) end
      name = okN and name or "Target"
      arrow.tex:Hide(); arrow.here:Show()
      arrow.here:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
      arrow.skull = true
      st.k, st.name, st.target, st.at = "skull", tostring(name), tk == src, atSpot(here, QQ.Spots and QQ.Spots.entries)
      arrow.dist:SetText(tostring(name) .. sightWords(st.target, st.at))
      return
    end
  end
  -- the patrolling creature you're looking for has come in sight (Patrol.lua): no direction - an addon can't tell where
  -- it stands, only that it's there
  local PA = I.Patrol
  local seen = PA and PA.Seen()
  if seen then
    arrow.tex:Hide(); arrow.here:Show()
    local pt = I:GetTarget()
    st.k, st.name, st.target = "seen", seen, pt and pt.patrol and targetKey() == pt.patrol.key or false
    arrow.dist:SetText(seen .. (st.target and " - your target" or "\nin sight"))
    return
  end
  local walking = PA and PA.Walking()
  if not here then
    arrow.tex:Hide(); arrow.here:Hide()
    -- (inside a dungeon the game gives no position, nor which way you face: the way in words - Dungeon.lua)
    local okD, dt = false, nil
    if I.Dungeon and I.Dungeon.ArrowText then okD, dt = pcall(I.Dungeon.ArrowText) end
    arrow.dist:SetText(okD and dt or "")
    st.k, st.text = "words", okD and dt or ""
    return
  end
  if here.i ~= aim.pt.i then
    arrow.tex:Hide(); arrow.here:Hide()
    arrow.dist:SetText(aim.far or aim.note or "somewhere else - follow the step")
    st.k, st.text = "far", aim.far or aim.note or "Somewhere else: follow the step"
    return
  end
  local d = D.Dist(here, aim.pt)
  if d < 5 and not walking and not (I.Floors and I.Floors.Elsewhere(here, aim.pt)) then
    arrow.tex:Hide(); arrow.here:Show()
    arrow.dist:SetText("here" .. (aim.note and ("\n" .. aim.note) or ""))
    st.k, st.d = "here", d
    return
  end
  arrow.here:Hide(); arrow.tex:Show()
  -- along the less obstructed way, not through walls and water (close by - within sight - straight at
  -- it: a detour along known ground would point you away from a target you can see)
  local walled = I.Nav and I.Nav.HitsWall and I.Nav.HitsWall(here.i, here.x, here.y, aim.pt.x, aim.pt.y)
  -- (with ForeverDB's navmesh for this continent loaded, the way is the real one - round walls, through doors,
  -- up stairs - so it is followed close by too; the old walk map only knew open ground, so there a target
  -- in sight was pointed at straight)
  local meshed = rawget(_G, "ForeverDBNav") and ForeverDBNav[here.i] ~= nil
  local p = (d > 80 or walled or meshed or walking) and TK:Path(here)
  -- (the way not found yet: no direction till it is - a straight line to the target would point through walls)
  if p and p.pending then
    arrow.tex:Hide(); arrow.here:Hide()
    arrow.dist:SetText("Finding the way...")
    st.k, st.d = "wait", d
    return
  end
  local wp = (p and p[1]) or aim.pt
  local ls = liftState(here, p and p[1])
  -- (at the other level: the way on from the lift - its stop is where you stand)
  if ls == "off" and wp and wp.lift and p[2] then wp = p[2] end
  if ls == "on" then
    showLift(TK.lift.down)
    local wtxt = (TK.lift.where == "dep") and " - waiting" or ""
    arrow.dist:SetText((TK.lift.down and "On lift - going DOWN" or "On lift - going UP") .. wtxt)
    st.k, st.down, st.waiting = "lift", TK.lift.down, TK.lift.where == "dep"
    return
  end
  local facing = GetPlayerFacing and GetPlayerFacing()
  -- on a flight of stairs the way goes along: its sign, as on a lift - unless you face the other way: then the arrow turns you round
  local SW = I.Stairways
  local flight, upstairs
  if SW and not walking and ls ~= "off" then
    local okS, a, b = pcall(SW.Sign, here, p)
    if okS then flight, upstairs = a, b else I:Debug(a) end
  end
  if flight then
    local off = facing and not I.Secret(facing) and math.abs(((atan2(wp.y - here.y, wp.x - here.x) - facing + math.pi) % (2 * math.pi)) - math.pi) or 0
    if off < 0.8 then
      TK.stairs = flight
      showLift(not upstairs, true)
      arrow.dist:SetText(I.Yards(d) .. "\n" .. (upstairs and "On the stairs, going up" or "On the stairs, going down"))
      st.k, st.d, st.down = "stairs", d, not upstairs
      return
    end
  end
  local pitch, updown, d3 = TK.Tilt(here, p, wp)
  local patrol = PA and PA.Text(here, aim.pt)
  local far = patrol or (I.Yards(d) .. updown)
  st.k, st.d, st.rel, st.pitch, st.d3, st.far, st.exit = "go", d, 0, pitch, d3, patrol, ls == "off"
  st.updown = updown ~= "" and updown:gsub("^ %- ", "") or nil
  if aim.note then far = far .. "\n" .. aim.note end          -- (the ship you're off to: Ships.lua)
  local fnote = I.Floors and I.Floors.Note and I.Floors.Note(here, aim.pt)
  if fnote then far = far .. "\n" .. fnote end
  st.fnote = fnote
  local stairs
  if SW and not walking and ls ~= "off" then local okS, a = pcall(SW.Hint, here, p); if okS then stairs = a else I:Debug(a) end end
  if not walking and I.Nav.HopHint then local okH, a = pcall(I.Nav.HopHint, here, p); if okH then stairs = a or stairs end end
  st.hint = not walking and I.Floors and I.Floors.Hint() or stairs or nil
  if not facing or I.Secret(facing) then
    TK.Point(arrow.tex, 0, pitch, d3)
    arrow.dist:SetText(ls == "off" and "Exit lift" or far)
    return
  end
  local rel = atan2(wp.y - here.y, wp.x - here.x) - facing
  TK.Point(arrow.tex, rel, pitch, d3)
  st.rel = rel
  -- green straight ahead, gold to the side, red behind
  local a = math.abs(((rel + math.pi) % (2 * math.pi)) - math.pi)
  local k = a / math.pi
  if k < 0.5 then st.r, st.g, st.b = 0.3 + k * 1.4, 1, 0.45 - k * 0.5
  else st.r, st.g, st.b = 1, 1 - (k - 0.5) * 1.4, 0.2 end
  arrow.tex:SetVertexColor(st.r, st.g, st.b)
  if ls == "off" then arrow.dist:SetText("Exit lift"); return end
  local hint = I.Floors and I.Floors.Hint() or stairs
  arrow.dist:SetText(hint and not walking and (I.Yards(d) .. "\n" .. hint) or far)
end

-- the heads up (HeadsUp.lua) says what the arrow says, after every update
local function updateArrow(here)
  if arrow then arrow.skull = nil end
  updateArrowCore(here)
  if arrow and st.k ~= "lift" and st.k ~= "stairs" then hideLift() end
  -- (/everarrow z show: your height under the arrow - the floor followed, a lift's car, a fall)
  if arrow then
    if I.db.showZ and I.Nav and I.Nav.ZTrend then
      if not arrow.zText then
        arrow.zText = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        arrow.zText:SetPoint("TOP", arrow.dist, "BOTTOM", 0, -2)
      end
      local z, src, tr = I.Nav.ZTrend(here)
      arrow.zText:SetText(z and string.format("height %.1f - %s, %s", z, src, tr or "level") or "height not known")
      arrow.zText:Show()
    elseif arrow.zText then arrow.zText:Hide() end
  end
  if I.HeadsUp then
    if aim and arrow then I.HeadsUp:Sync(arrow, aim) else I.HeadsUp:Hide() end
  end
  if I.Panel then I.Panel:Sync() end
end
TK.UpdateArrow = function() updateArrow(D:PlayerPos()) end
-- (EllesmereUI's Unlock Mode wants the frame even before anything was led)
function TK.Frame()
  if not arrow then buildArrow(); if (not (aim and I.db.arrow.shown) or panelOn()) and not TK.preview then arrow:Hide() end end
  return arrow
end

-- ------------------------------------------------------------------ what you're sent for: its sign
-- (user 2026-12-24: "the pin in routes should change based on what we are being routed to, kills, loot, objects, quests, etc etc and if there is
-- already an icon there just route to that icon, I don't like that yellow pin you add all the time for everything, that pin should only be used
-- for going to a location") The dungeon map's own signs.
-- TK.Mark() -> the sign's picture (nil: a place - the pin), true when another addon has its own icon there (nothing of ours is drawn)
local SIGN = { kill = "dq_kill", prep = "dq_kill", loot = "dq_bag", use = "dq_use", talk = "dq_talk", accept = "dq_take", turnin = "dq_give" }
local GAMES = { buy = "Interface\\GossipFrame\\VendorGossipIcon", fp = "Interface\\GossipFrame\\TaxiGossipIcon", fly = "Interface\\GossipFrame\\TaxiGossipIcon",
  corpse = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" }
local PLACES = { pin = true, way = true, transport = true, tomtom = true }        -- (your own pin, a pasted /way: always a place)
local function signOf(what) return SIGN[what] and (I.MEDIA .. SIGN[what]) or GAMES[what] end
local function flag(fn, qid)
  local f = C_QuestLog and C_QuestLog[fn]
  local ok, v = pcall(f, qid)
  return ok and v ~= nil and not I.Secret(v) and v == true
end
function TK.Mark()
  local t = I.GetTarget and I:GetTarget()
  if not (aim and t) then return nil end
  local d = type(t.data) == "table" and t.data or nil
  local hide = d and d.pinned == true or false
  if t.source == "corpse" or (t.source == "Questicus" and tonumber(t.priority) == 95) then return GAMES.corpse, hide end
  if PLACES[t.source] or tostring(t.source):find("/way", 1, true) then return nil, hide end
  local what = type(t.what) == "string" and t.what or d and type(d.what) == "string" and d.what or d and type(d.type) == "string" and d.type or nil
  if what and signOf(what) then return signOf(what), hide end
  -- (explore, a boat, a hearth ...: a place)
  if what and what ~= "complete" then return nil, hide end
  if t.source == "quest" and type(t.data) == "number" then
    if flag("ReadyForTurnIn", t.data) or flag("IsComplete", t.data) then return signOf("turnin"), hide end
  end
  if type(t.icon) == "number" or type(t.icon) == "string" and t.icon ~= "" then return t.icon, hide end
  local key = type(t.key) == "string" and t.key or type(t.mob) == "string" and t.mob or aim.key
  local kind = type(key) == "string" and key:match("^([co])%d+$")
  if kind == "o" then return signOf("use"), hide end
  if kind == "c" then
    local f, me = D:Faction(tonumber(key:sub(2))), I.player and I.player.faction
    if t.npcName or type(f) == "string" and f == me then return signOf("talk"), hide end
    -- ("AH" is a neutral trader as well as a neutral boar: neither the bubble nor the sword)
    return f == "AH" and (I.MEDIA .. "dq_find") or signOf("kill"), hide
  end
  if t.npcName then return signOf("talk"), hide end
  if what == "complete" then return signOf("kill"), hide end
  -- (a spot the game gives for a quest)
  if t.source == "quest" then return I.MEDIA .. "dq_find", hide end
  return nil, hide
end
-- led to a flight master, a dock ... on the way there first: that's a place
function TK.OnTheWay() return aim ~= nil and goal ~= nil and goal ~= aim.pt end
-- a sign: the picture on a dark disc with a gold rim, as large as the game's own pin
local function newMark(parent)
  local f = CreateFrame("Frame", nil, parent)
  f.rim = f:CreateTexture(nil, "ARTWORK", nil, 1); f.rim:SetTexture(I.MEDIA .. "disc"); f.rim:SetAllPoints()
  f.rim:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
  f.disc = f:CreateTexture(nil, "ARTWORK", nil, 2); f.disc:SetTexture(I.MEDIA .. "disc"); f.disc:SetVertexColor(0.09, 0.07, 0.05, 1)
  f.disc:SetPoint("CENTER")
  f.tex = f:CreateTexture(nil, "ARTWORK", nil, 3); f.tex:SetPoint("CENTER")
  if f.CreateMaskTexture and f.tex.AddMaskTexture then
    f.mask = f:CreateMaskTexture()
    f.mask:SetTexture(I.MEDIA .. "disc", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    f.mask:SetAllPoints(f.disc)
    f.tex:AddMaskTexture(f.mask)
  end
  f:Hide()
  return f
end
local function setMark(f, art, size)
  if f.size ~= size then
    f.size = size
    f:SetSize(size, size)
    f.disc:SetSize(size * 0.88, size * 0.88)
    f.art = nil
  end
  if f.art ~= art then
    f.art = art
    f.tex:SetTexture(art)
    -- (an item's or spell's picture is a square with an edge of its own: it fills the disc)
    local square = type(art) == "number" or art:lower():find("interface\\icons\\", 1, true) ~= nil
    f.tex:SetSize(size * (square and 0.88 or 0.74), size * (square and 0.88 or 0.74))
    if square then f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) else f.tex:SetTexCoord(0, 1, 0, 1) end
  end
end
TK.NewMark, TK.SetMark = newMark, setMark

-- ------------------------------------------------------------------ the world map: pin and line
local wm = { lines = {} }
local function canvasOf()
  local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
  local c = (sc and sc.Child) or (WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas())
  return c, sc
end
local mapXY
function TK.MapXY(pt, mapID, loose) return mapXY(pt, mapID, loose) end
function TK.Canvas() local sc = WorldMapFrame and WorldMapFrame.ScrollContainer; return sc and sc.Child, sc end
mapXY = function(pt, mapID, loose)
  -- Questicus Maps' stitched world map shows past its own map: placed by world position
  local OM = _G.QuesticusMapAPI or _G.OpenMapAPI
  if OM and OM.IsStitched and OM.CanvasFromWorldPos then
    local okS, st = pcall(OM.IsStitched)
    if okS and st then
      local ok, x, y = pcall(OM.CanvasFromWorldPos, pt.i, pt.x, pt.y)
      if ok and x and x > -1.5 and x < 2.5 and y > -1.5 and y < 2.5 then return x, y end
      return
    end
  end
  return D:OnMap(pt, mapID, loose)
end
local function wmLine(n, canvas, x1, y1, x2, y2, cw, ch, thick, col)
  local l = wm.lines[n]
  if not l then
    l = { bg = wm.frame:CreateLine(nil, "OVERLAY", nil, 5), fg = wm.frame:CreateLine(nil, "OVERLAY", nil, 6) }
    l.bg:SetColorTexture(0, 0, 0, 0.65)
    wm.lines[n] = l
  end
  l.bg:SetStartPoint("TOPLEFT", canvas, x1 * cw, -y1 * ch); l.bg:SetEndPoint("TOPLEFT", canvas, x2 * cw, -y2 * ch)
  l.fg:SetStartPoint("TOPLEFT", canvas, x1 * cw, -y1 * ch); l.fg:SetEndPoint("TOPLEFT", canvas, x2 * cw, -y2 * ch)
  l.fg:SetColorTexture(col[1], col[2], col[3], 0.95)
  l.fg:SetThickness(thick); l.bg:SetThickness(thick + thick * 0.6)
  l.bg:Show(); l.fg:Show()
end
-- (where the way is drawn: "map" the world map, "mini" the minimap. db.line: both at once, from before they had a switch each)
function TK.Lined(where)
  if I.db.line == false then return false end
  if where == "map" then return I.db.lineMap ~= false end
  return I.db.lineMini ~= false
end
local function wmPin(which, canvas, x, y, cw, ch, size, col)
  local p = wm[which]
  if not p then
    p = CreateFrame("Frame", nil, wm.frame)
    p.tex = p:CreateTexture(nil, "OVERLAY", nil, 7)
    p.tex:SetTexture(I.MEDIA .. "pin")
    p.tex:SetAllPoints()
    wm[which] = p
  end
  p:SetSize(size, size)
  p:ClearAllPoints()
  -- (the pin's tip is the bottom of the picture)
  p:SetPoint("BOTTOM", canvas, "TOPLEFT", x * cw, -y * ch)
  p.tex:SetVertexColor(col[1], col[2], col[3], 1)
  p:Show()
end
function TK:RefreshMap()
  if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
  local canvas, sc = canvasOf()
  if not canvas then return end
  if not wm.frame then
    wm.frame = CreateFrame("Frame", nil, canvas)
    wm.frame:SetAllPoints(canvas)
  end
  wm.frame:SetFrameLevel(math.min(9000, (canvas:GetFrameLevel() or 1) + 2600))
  for _, l in ipairs(wm.lines) do l.bg:Hide(); l.fg:Hide() end
  if wm.aim then wm.aim:Hide() end
  if wm.goal then wm.goal:Hide() end
  if wm.sign then wm.sign:Hide() end
  I.Waypoint:Uncover()
  if not aim then return end
  local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  if not mapID then return end
  local cw, ch = canvas:GetSize()
  if not cw or cw <= 0 then return end
  local scale = (sc and sc.GetCanvasScale and sc:GetCanvasScale()) or 1
  if type(scale) ~= "number" or scale <= 0 then scale = 1 end
  local size, thick = 30 / scale, 3 / scale
  -- the way from you to the target
  local here = D:PlayerPos()
  local n = 0
  if TK.Lined("map") and here and here.i == aim.pt.i and not I.OnTaxi() then
    local px, py = mapXY(here, mapID, true)
    local way = TK:Path(here)
    if way and way.pending then way = nil end          -- (no line till the way is found)
    for _, p in ipairs(way or {}) do
      local x, y = mapXY(p, mapID, true)
      if px and x then
        n = n + 1
        wmLine(n, canvas, px, py, x, y, cw, ch, thick, T.c.teal)
      end
      px, py = x, y
    end
  end
  -- (on the way to where a creature's patrol starts: the patrol itself, fainter)
  if TK.Lined("map") and I.Patrol and not I.Patrol.Walking() and here then
    local okW, _, run = pcall(I.Patrol.Way, here)
    local px, py
    for _, p in ipairs(okW and run or {}) do
      local x, y = mapXY(p, mapID, true)
      if px and x then
        n = n + 1
        wmLine(n, canvas, px, py, x, y, cw, ch, thick * 0.7, T.c.gold)
      end
      px, py = x, y
    end
  end
  if I.db.pins == false then return end
  local art, hide = TK.Mark()
  local function sign(px, py)
    wm.sign = wm.sign or newMark(wm.frame)
    setMark(wm.sign, art, 24)
    wm.sign:SetScale(1 / scale)
    wm.sign:ClearAllPoints()
    wm.sign:SetPoint("CENTER", canvas, "TOPLEFT", px * cw * scale, -py * ch * scale)
    wm.sign:Show()
  end
  local far = TK.OnTheWay()
  local x, y = mapXY(aim.pt, mapID)
  if x and (far or not (art or hide)) then wmPin("aim", canvas, x, y, cw, ch, size, T.c.gold)
  elseif x and not hide then sign(x, y) end
  if far then
    local gx, gy = mapXY(goal, mapID)
    if gx and not (art or hide) then wmPin("goal", canvas, gx, gy, cw, ch, size * 0.8, T.c.teal)
    elseif gx and not hide then sign(gx, gy) end
  end
end
local mapHooked
local function hookMap()
  if mapHooked or not WorldMapFrame then return end
  mapHooked = true
  WorldMapFrame:HookScript("OnShow", function() I.After(0, function() TK:RefreshMap() end) end)
  if hooksecurefunc and WorldMapFrame.OnMapChanged then
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function() I.Throttle("wm", 0.05, function() TK:RefreshMap() end) end)
  end
  if hooksecurefunc and WorldMapFrame.OnCanvasScaleChanged then
    hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", function() I.Throttle("wm", 0.05, function() TK:RefreshMap() end) end)
  end
end

-- ------------------------------------------------------------------ the minimap: line and dot
local mm = { lines = {} }
local OUT = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }
local IN = { [0] = 300, 240, 180, 120, 80, 50 }
local function mmScale()
  local zoom = (Minimap.GetZoom and Minimap:GetZoom()) or 0
  local indoors = IsIndoors and IsIndoors()
  local yards = (indoors and IN or OUT)[zoom] or 466.67
  return ((Minimap:GetWidth() or 140) / 2) / (yards / 2)
end
TK.MinimapScale = mmScale
-- the part of a segment inside a circle of radius r round the centre
local function clip(x1, y1, x2, y2, r)
  local dx, dy = x2 - x1, y2 - y1
  local a = dx * dx + dy * dy
  if a < 1e-6 then return end
  local b = 2 * (x1 * dx + y1 * dy)
  local c = x1 * x1 + y1 * y1 - r * r
  local disc = b * b - 4 * a * c
  if disc <= 0 then return end
  local sq = math.sqrt(disc)
  local t0, t1 = math.max(0, (-b - sq) / (2 * a)), math.min(1, (-b + sq) / (2 * a))
  if t0 >= t1 then return end
  return x1 + dx * t0, y1 + dy * t0, x1 + dx * t1, y1 + dy * t1
end
local function updateMinimap(here)
  if not Minimap then return end
  for _, l in ipairs(mm.lines) do l.bg:Hide(); l.fg:Hide() end
  if mm.dot then mm.dot:Hide() end
  if mm.sign then mm.sign:Hide() end
  if not (aim and here and here.i == aim.pt.i) or I.OnTaxi() or not Minimap:IsVisible() then return end
  if not mm.frame then
    mm.frame = CreateFrame("Frame", nil, Minimap)
    mm.frame:SetAllPoints(Minimap)
    mm.frame:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
    mm.dot = mm.frame:CreateTexture(nil, "OVERLAY", nil, 6)
    mm.dot:SetTexture(I.MEDIA .. "pin")
    mm.dot:SetSize(18, 18)
    mm.dot:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
  end
  local k = mmScale()
  local half = (Minimap:GetWidth() or 140) / 2 - 2
  local rot = getc("rotateMinimap") == "1"
  local f = rot and GetPlayerFacing and GetPlayerFacing() or 0
  if I.Secret(f) or type(f) ~= "number" then f = 0 end
  local cs, sn = math.cos(f), math.sin(f)
  -- world yards -> minimap pixels from its centre (east is minus world y)
  local function px(p)
    local ex, ny = -(p.y - here.y) * k, (p.x - here.x) * k
    if rot then ex, ny = ex * cs + ny * sn, ny * cs - ex * sn end      -- (turned by MINUS your facing: what you face is at the top)
    return ex, ny
  end
  local lx, ly = 0, 0
  local n = 0
  -- (a lift on the way: the line ends at it, with the pin there - the way on is on the other level, and drawn
  -- over this one it ran back past you and on through the walls; user: "look at the line")
  local stopAt
  local lined = TK.Lined("mini")
  local way = lined and TK:Path(here) or nil
  if way and way.pending then way = nil end            -- (no line till the way is found)
  for _, p in ipairs(way or {}) do
    local x, y = px(p)
    local a1, b1, a2, b2 = clip(lx, ly, x, y, half)
    if a1 then
      n = n + 1
      local l = mm.lines[n]
      if not l then
        l = { bg = mm.frame:CreateLine(nil, "OVERLAY", nil, 2), fg = mm.frame:CreateLine(nil, "OVERLAY", nil, 3) }
        l.bg:SetColorTexture(0, 0, 0, 0.6)
        l.fg:SetColorTexture(T.c.teal[1], T.c.teal[2], T.c.teal[3], 0.95)
        l.fg:SetThickness(2); l.bg:SetThickness(4)
        mm.lines[n] = l
      end
      l.bg:SetStartPoint("CENTER", Minimap, a1, b1); l.bg:SetEndPoint("CENTER", Minimap, a2, b2); l.bg:Show()
      l.fg:SetStartPoint("CENTER", Minimap, a1, b1); l.fg:SetEndPoint("CENTER", Minimap, a2, b2); l.fg:Show()
    end
    lx, ly = x, y
    if p.lift then stopAt = p break end
    if n >= 12 then break end
  end
  -- (its sign instead of the pin, unless it's a place - or none, when the addon that sent you has one there. The game draws its own pin on the
  -- minimap, which no addon can hide: the sign stands on it)
  local art, hide = nil, nil
  if not stopAt and not TK.OnTheWay() then art, hide = TK.Mark() end
  if hide or not (art or lined) or I.db.pins == false then return end
  local at = art and I.Waypoint:At()
  if at and not (at.i == aim.pt.i and D.Dist(at, aim.pt) <= 45) then at = nil end
  local tx, ty = px(stopAt or at or aim.pt)
  if art then
    if tx * tx + ty * ty < half * half then
      mm.sign = mm.sign or newMark(mm.frame)
      setMark(mm.sign, art, 20)
      mm.sign:ClearAllPoints()
      mm.sign:SetPoint("CENTER", Minimap, "CENTER", tx, ty)
      mm.sign:Show()
    end
    return
  end
  if tx * tx + ty * ty < half * half then
    mm.dot:ClearAllPoints()
    mm.dot:SetPoint("BOTTOM", Minimap, "CENTER", tx, ty)
    mm.dot:Show()
  end
end

-- ------------------------------------------------------------------ the light on the target
-- Friendly NPCs normally have no name plate. The game can't show just one, so while you're close to a
-- FRIENDLY NPC you're led to (a quest giver, a vendor, a flight master - never a quest mob's spot, never
-- in an instance) and friendly plates are off, EverArrow turns them on, hides every plate that only
-- showed because of that (all but the target's), and puts a pulsing light and an arrow over the target's.
-- If friendly plates are on already (your setting, or your name plate addon's - EllesmereUI's), nothing
-- is changed or hidden. Your setting is put back when you leave or arrive - only if it is still the
-- value EverArrow wrote (a name plate addon that set it since keeps its own; user: with EllesmereUI "all
-- the friendly nameplates will forcefully show randomly").
local lights = {}               -- plate -> light frame
local PLATE_CVARS = { "nameplateShowFriends", "nameplateShowFriendlyNPCs" }
local platesOn, wantPlates
local changed = {}              -- CVar -> true: turned on by us right now (what shows only because of us)
local hidden = {}               -- plate -> { [child] = alpha before }: plates hidden by us
local unhide
local function setPlates(on)
  wantPlates = on
  if I.InCombat() then return end           -- (these settings can't be changed in a fight: done after it)
  if on and not platesOn then
    local prev = {}
    for _, cv in ipairs(PLATE_CVARS) do
      local v = getc(cv)
      if v ~= nil and v ~= "1" then
        prev[cv] = v
        setc(cv, "1")
        changed[cv] = true
      end
    end
    I.db.cvarPrev = next(prev) and prev or nil
    platesOn = true
  elseif not on and (platesOn or I.db.cvarPrev) then
    for cv, v in pairs(I.db.cvarPrev or {}) do
      -- (still ours: put yours back. Changed by someone else since: theirs stands)
      if getc(cv) == "1" then setc(cv, v) end
    end
    I.db.cvarPrev = nil
    platesOn = nil
    for k in pairs(changed) do changed[k] = nil end
    unhide()
  end
end
function TK.PlatesOff() if wantPlates or platesOn then setPlates(false) end end
-- how high "Here" stands over the name plate: over somebody it clears the game's own ! or ? and the tag a quest addon puts there
-- (user 2027-01-02: "draw the here a bit higher up so it doesn't look so cluttered"); over an object there is none of that
local SIGN_LOW, SIGN_HIGH = 14, 92
local function newLight(plate)
  local f = CreateFrame("Frame", nil, plate)
  f:SetSize(110, 110)
  f:SetPoint("CENTER", plate, "CENTER", 0, -30)
  f:SetFrameStrata("BACKGROUND")
  f.glow = f:CreateTexture(nil, "BACKGROUND")
  f.glow:SetTexture(I.MEDIA .. "glow")
  f.glow:SetAllPoints()
  f.glow:SetBlendMode("ADD")
  f.glow:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.9)
  f.arrow = f:CreateTexture(nil, "OVERLAY")
  f.arrow:SetTexture(I.MEDIA .. "arrow")
  f.arrow:SetSize(34, 34)
  f.arrow:SetRotation(math.pi)          -- pointing down at it
  f.arrow:SetVertexColor(T.c.teal[1], T.c.teal[2], T.c.teal[3], 1)
  f.text = T.Text(f, 12, T.c.gold, "OUTLINE")
  f.text:SetJustifyH("CENTER")
  local t = 0
  f:SetScript("OnUpdate", function(s, el)
    t = t + el
    local w = (math.sin(t * 4) + 1) / 2
    s.glow:SetAlpha(0.45 + w * 0.5)
    local sz = 100 + w * 30
    s.glow:SetSize(sz, sz)
    s.arrow:ClearAllPoints()
    s.arrow:SetPoint("BOTTOM", plate, "TOP", 0, (s.up or SIGN_LOW) + w * 10)
    s.text:ClearAllPoints()
    s.text:SetPoint("BOTTOM", s.arrow, "TOP", 0, 0)
  end)
  return f
end
local function unitIsAim(unit)
  if not (aim and aim.key) then return false end
  -- (only friendly NPCs: a hostile unit's name plate is restricted on Forever - it may not be measured,
  -- and a quest mob is marked by the objective rules instead)
  if UnitCanAttack then
    local ok, can = pcall(UnitCanAttack, "player", unit)
    if ok and can == true then return false end
  end
  local key = I.UnitKey(unit)
  if key then return key == aim.key end
  -- (its id is hidden from addons right now: by name)
  if aim.npcName and UnitName then
    local ok, n = pcall(UnitName, unit)
    if ok and type(n) == "string" and not I.Secret(n) then return n == aim.npcName end
  end
  return false
end
local litOnce
local function plateFor(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
  local plate = C_NamePlate.GetNamePlateForUnit(unit)
  if not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
  return plate
end
-- a plate that shows only because we turned friendly plates on (and isn't the target's): hide it
local function isFriend(unit)
  if not UnitCanAttack then return false end
  local ok, can = pcall(UnitCanAttack, "player", unit)
  return ok and can == false
end
local function canAttack(unit)
  if not UnitCanAttack then return false end
  local ok, can = pcall(UnitCanAttack, "player", unit)
  return ok and can == true
end
local function onlyOurs(unit)
  if not next(changed) then return false end
  -- (an object - a herb, a vein the highlights light: its plate is the game's soft target, not ours to hide)
  if UnitIsGameObject then
    local okO, obj = pcall(UnitIsGameObject, unit)
    if okO and obj == true then return false end
  end
  if changed.nameplateShowFriends then return true end          -- (players and NPCs alike were off)
  if not changed.nameplateShowFriendlyNPCs then return false end
  local ok, pl = pcall(UnitIsPlayer, unit)
  return ok and pl == false
end
local function hidePlate(plate)
  local h = hidden[plate]
  if not h then h = {}; hidden[plate] = h end
  for _, ch in ipairs({ plate:GetChildren() }) do
    if ch ~= lights[plate] then
      if h[ch] == nil then h[ch] = ch:GetAlpha() end
      if ch:GetAlpha() ~= 0 then ch:SetAlpha(0) end
    end
  end
end
local function showPlate(plate)
  local h = hidden[plate]
  if not h then return end
  hidden[plate] = nil
  for ch, a in pairs(h) do pcall(ch.SetAlpha, ch, a) end
end
unhide = function() for plate in pairs(hidden) do showPlate(plate) end end
local function lightUnit(unit)
  local plate = plateFor(unit)
  if not plate then return end
  -- (the target turns out to be one you can attack - a neutral beast is "friendly to both" in the data:
  -- no friendly plates for it)
  if platesOn and aim and not aim.noPlates and aim.key and canAttack(unit) and I.UnitKey(unit) == aim.key then
    aim.noPlates = true
    setPlates(false)
  end
  local on = I.db.glow and unitIsAim(unit)
  if not on and platesOn and isFriend(unit) and onlyOurs(unit) then pcall(hidePlate, plate)
  else showPlate(plate) end
  if on and next(hidden) then
    -- (name plate addons pool their frames: one we hid under another plate may be on this one now)
    for _, ch in ipairs({ plate:GetChildren() }) do
      for p2, h in pairs(hidden) do
        if p2 ~= plate and h[ch] ~= nil then pcall(ch.SetAlpha, ch, h[ch]); h[ch] = nil end
      end
    end
  end
  local l = lights[plate]
  if not on then if l then l:Hide() end return end
  if not l then l = newLight(plate); lights[plate] = l end
  l.up = aim.key and aim.key:sub(1, 1) == "c" and SIGN_HIGH or SIGN_LOW
  l.text:SetText("Here")
  l:Show()
  if not litOnce then
    litOnce = true
    if I.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.MAP_PING then pcall(PlaySound, SOUNDKIT.MAP_PING) end
  end
end
local function relight()
  for plate, l in pairs(lights) do l:Hide() end
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  if not aim and not next(hidden) then return end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    if unit then lightUnit(unit) end
  end
end
-- (a name plate addon may show its frames again: kept hidden)
local function keepHidden()
  for plate in pairs(hidden) do pcall(hidePlate, plate) end
end
-- the NPC you're led to is one to light up: a creature friendly to you, outside instances
local function friendlyAim(a)
  if not (a and a.key and a.key:sub(1, 1) == "c") or a.noPlates then return false end
  if IsInInstance then
    local ok, inside = pcall(IsInInstance)
    if ok and inside then return false end             -- (friendly plates are locked away in instances)
  end
  local id = tonumber(a.key:sub(2))
  local f = id and D.Faction and D:Faction(id)
  local me = I.player and I.player.faction
  return type(f) == "string" and me ~= nil and f:find(me, 1, true) ~= nil
end
I:On("NAME_PLATE_UNIT_ADDED", function(unit)
  if not (aim or platesOn) then return end
  lightUnit(unit)
  -- (a name plate addon shows its frames in its own hook for this, maybe after ours: again next frame)
  if platesOn then I.After(0, function() if platesOn then lightUnit(unit) end end) end
end)
I:On("NAME_PLATE_UNIT_REMOVED", function(unit)
  local plate = plateFor(unit)
  if plate and lights[plate] then lights[plate]:Hide() end
  if plate then showPlate(plate) end
end)
I:On("IN_TARGET_INFO", function() if arrow and aim then pcall(updateArrow, D:PlayerPos()) end; I.Throttle("wmsign", 0.1, function() TK:RefreshMap() end) end)
I:On("PLAYER_REGEN_ENABLED", function() if wantPlates ~= nil and wantPlates ~= (platesOn or false) then setPlates(wantPlates) end end)
-- (left on by a crash or a log out while close to a target: put back)
I:On("IN_READY", function() if I.db.cvarPrev then platesOn = true; setPlates(false) end end)
I:On("PLAYER_LOGOUT", function()
  -- (in a fight the game refuses: kept, the next login puts them back)
  if I.InCombat() then return end
  for cv, v in pairs(I.db and I.db.cvarPrev or {}) do if getc(cv) == "1" then setc(cv, v) end end
  if I.db then I.db.cvarPrev = nil end
end)

-- ------------------------------------------------------------------ sparkles and a beam on the target
-- Close to what you're looking for, a column of light with sparkles stands on it: on the NPC's lit
-- name plate, else (an anvil, a mailbox, a lockbox, a moonwell - or an NPC without a plate) on the spot
-- the game's own waypoint marker shows in the world (its navigation frame). Drawn by EverArrow itself,
-- whoever draws the waypoint marker (also with Questicus installed).
local spark
local SPARK_AT, STARS = 110, 9
local function buildSpark()
  local f = CreateFrame("Frame", "EverArrowSpark", UIParent)
  spark = f
  f:SetSize(8, 8)
  f:SetFrameStrata("BACKGROUND")
  f.beam = f:CreateTexture(nil, "BACKGROUND")
  f.beam:SetTexture(I.MEDIA .. "wp_beam")
  f.beam:SetBlendMode("ADD")
  f.beam:SetSize(20, 260)
  f.beam:SetPoint("BOTTOM", f, "CENTER", 0, -8)
  f.beam:SetVertexColor(1, 0.9, 0.62, 1)
  f.core = f:CreateTexture(nil, "BACKGROUND")
  f.core:SetTexture(I.MEDIA .. "wp_beam")
  f.core:SetBlendMode("ADD")
  f.core:SetSize(6, 260)
  f.core:SetPoint("BOTTOM", f, "CENTER", 0, -8)
  f.core:SetVertexColor(1, 0.97, 0.88, 1)
  f.base = f:CreateTexture(nil, "BACKGROUND")
  f.base:SetTexture(I.MEDIA .. "glow")
  f.base:SetBlendMode("ADD")
  f.base:SetSize(70, 34)
  f.base:SetPoint("CENTER", f, "CENTER", 0, -6)
  f.base:SetVertexColor(1, 0.88, 0.55, 1)
  f.stars = {}
  for i = 1, STARS do
    local st = f:CreateTexture(nil, "ARTWORK")
    st:SetTexture("Interface\\Cooldown\\star4")
    st:SetBlendMode("ADD")
    st.life, st.dur = math.random() * 1.2, 0
    f.stars[i] = st
  end
  local t = 0
  f:SetScript("OnUpdate", function(s, el)
    t = t + el
    -- (soft and slow: a hint of light in the scene, not a UI element on top of it)
    local w = (math.sin(t * 1.8) + 1) / 2
    local a = s.fade or 1
    s.beam:SetAlpha((0.16 + w * 0.12) * a)
    s.core:SetAlpha((0.10 + w * 0.12) * a)
    s.base:SetAlpha((0.18 + w * 0.14) * a)
    for _, st in ipairs(s.stars) do
      st.life = st.life + el
      if st.life >= st.dur then
        -- a new sparkle: somewhere around the column, drifting up
        st.life, st.dur = 0, 1.0 + math.random() * 1.4
        st.x, st.y = (math.random() - 0.5) * 44, -8 + math.random() * 80
        st.vy = 6 + math.random() * 14
        st.size = 4 + math.random() * 8
        st.gold = math.random() < 0.6
        st:SetVertexColor(1, st.gold and 0.9 or 1, st.gold and 0.6 or 0.92, 1)
      end
      local k = st.life / st.dur
      local size = st.size * (0.4 + math.sin(k * math.pi) * 0.9)
      st:SetSize(size, size)
      st:SetAlpha(math.sin(k * math.pi) * 0.6 * a)
      st:ClearAllPoints()
      st:SetPoint("CENTER", s, "CENTER", st.x, st.y + st.vy * st.life)
      if st.SetRotation then st:SetRotation(t * 0.6 + st.x) end
    end
  end)
  f:Hide()
end
-- the lit name plate of the NPC you're led to, when it may be measured: the NPC itself, on its own floor (the game's
-- waypoint marker stands on the ground under the spot - in Brill's inn the bar under Marion Call upstairs; the
-- in-world card goes here too, Beacon.lua: user 2026-12-15 "Marker is in the right spot but waypoint tooltip is
-- still on the floor below")
-- (measured only while the game plainly says its unit can't be attacked: a plate handed on to a hostile
-- mob is restricted on Forever - measuring it is blocked and reported as taint, even inside pcall)
function TK.LitPlate()
  for plate, l in pairs(lights) do
    if l:IsShown() and plate.GetCenter and not (plate.IsForbidden and plate:IsForbidden()) then
      local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
      local ok, safe = false, false
      if unit and UnitCanAttack then ok, safe = pcall(function() return UnitCanAttack("player", unit) == false end) end
      if ok and safe == true then return plate end
    end
  end
end
-- the frame the light stands on, how far it is, and how far down from that frame's middle the thing is
local function sparkSpot(here)
  if not (aim and here and here.i == aim.pt.i) then return end
  local d = D.Dist(here, aim.pt)
  if d > SPARK_AT then return end
  -- the lit name plate of the NPC
  local plate = TK.LitPlate()
  if plate then return plate, d, -46 end
  -- the game's waypoint marker - when it is this target's (same distance) and really on screen
  if not (C_Navigation and C_Navigation.GetFrame) then return end
  local ok, nav = pcall(C_Navigation.GetFrame)
  if not (ok and nav and nav.GetCenter) or (nav.IsForbidden and nav:IsForbidden()) then return end
  if C_Navigation.WasClampedToScreen and C_Navigation.WasClampedToScreen() then return end
  if C_Navigation.GetDistance then
    local ok2, nd = pcall(C_Navigation.GetDistance)
    if not ok2 or type(nd) ~= "number" or I.Secret(nd) or math.abs(nd - d) > 20 then return end
  end
  return nav, d, 0
end
local function updateSpark(here)
  local on, d, dy
  if I.db.glow and not I.OnTaxi() then on, d, dy = sparkSpot(here) end
  local cx, cy
  if on then
    local ok, x, y = pcall(on.GetCenter, on)
    if ok and type(x) == "number" and not I.Secret(x) then cx, cy = x, y end
  end
  if not cx then
    if spark then spark:Hide() end
    return
  end
  if not spark then buildSpark() end
  local es, ps = on:GetEffectiveScale(), UIParent:GetEffectiveScale()
  -- bigger the nearer you are; fading in from far
  local sc = math.max(0.5, math.min(1.1, 1.2 - d / 90))
  spark:SetScale(sc)
  spark.fade = math.max(0.15, math.min(1, (SPARK_AT - d) / 50))
  spark:ClearAllPoints()
  spark:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * es / ps / sc, (cy * es / ps + dy) / sc)
  spark:Show()
end

-- ------------------------------------------------------------------ the loop
local ARRIVE = 6
local driver = CreateFrame("Frame")
local acc, slow = 0, 0
local function reached(how)
  local a = aim
  if not a then return end
  if TK.onReach then
    local ok, err = pcall(TK.onReach, a, how)
    if not ok then I:Debug(err) end
  end
end
driver:SetScript("OnUpdate", function(_, el)
  if not aim then
    if spark and spark:IsShown() then spark:Hide() end
    return
  end
  acc = acc + el
  if acc < 0.05 then return end
  slow = slow + acc
  acc = 0
  local here = D:PlayerPos()
  updateArrow(here)
  updateSpark(here)
  if next(hidden) then keepHidden() end
  if slow < 0.1 then return end
  slow = 0
  updateMinimap(here)
  if WorldMapFrame and WorldMapFrame:IsShown() then I.Throttle("wmtick", 0.75, function() TK:RefreshMap() end) end
  -- (off its map - a hearth, a portal, a dungeon: friendly plates go back off)
  if not here or here.i ~= aim.pt.i then if wantPlates then setPlates(false) end return end
  local d = D.Dist(here, aim.pt)
  -- close: friendly name plates on so the target's can be lit
  if I.db.glow and I.db.plates ~= false and friendlyAim(aim) then
    -- (along its patrol route it can be anywhere: all the way)
    local along = I.Patrol and I.Patrol.Walking() or false
    if (d < 45 or along) and not wantPlates then setPlates(true); I.After(0.5, relight)
    elseif d > 70 and not along and wantPlates then setPlates(false) end
  elseif wantPlates then setPlates(false) end

  if I.Floors and I.Floors.Look and not (I.Patrol and I.Patrol.Walking()) then pcall(I.Floors.Look, here, aim, 0.1) end
  -- (right above or below it on another floor isn't there yet: Floors.lua)
  if d <= (aim.radius or ARRIVE) and not I.OnTaxi() and not (I.Floors and I.Floors.Elsewhere(here, aim.pt)) then reached("near") end
end)
-- talking to it is being there
for _, e in ipairs({ "GOSSIP_SHOW", "MERCHANT_SHOW", "TRAINER_SHOW", "BANKFRAME_OPENED", "MAIL_SHOW",
  "PET_STABLE_SHOW", "AUCTION_HOUSE_SHOW", "QUEST_GREETING", "CONFIRM_BINDER", "TAXIMAP_OPENED" }) do
  I:On(e, function()
    if not aim then return end
    local here = D:PlayerPos()
    local key = I.UnitKey("npc") or I.UnitKey("target")
    -- (somebody else, by number and by name: standing near isn't being there)
    local other = I.UnitKey("npc")
    if aim.key and other and other ~= aim.key then
      local ok, n = pcall(UnitName, "npc")
      if not (ok and type(n) == "string" and not I.Secret(n) and n == aim.npcName) then return end
    end
    if I.Floors and here and I.Floors.Elsewhere(here, aim.pt) and not (aim.key and key == aim.key) then return end
    if (aim.key and key == aim.key) or (here and here.i == aim.pt.i and D.Dist(here, aim.pt) < 20) then reached("talk") end
  end)
end

-- ------------------------------------------------------------------ public
-- point at something: { pt, label, sub, key, npcName, final, radius, far }
function TK:Aim(a, tripEnd)
  aim = a
  if I.Nav then I.Nav.precise = a ~= nil end      -- (a person / a place, not a wandering mob: exact corners)
  goal = tripEnd or (a and a.pt)
  pathList, litOnce = nil, nil
  if a then
    hookMap()
    -- (keeppin: a short bend on the way - the pin stays on what you're being led to)
    if a.keeppin then
    elseif a.nopin then unpin() else pin(a.pt, a.label, a.area, a.tight) end
  end
  if wantPlates then setPlates(false) end
  relight()
  updateArrow(D:PlayerPos())
  TK:RefreshMap()
  I:Fire("IN_AIM", a)
end
function TK:Current() return aim end
function TK:Stop(why)
  if not aim then return end
  aim, goal = nil, nil
  if I.Nav then I.Nav.precise = nil end
  TK.onReach, TK.lift = nil, nil
  -- (a stop that only makes way for a new target leaves the pin: the new one moves it, keeps it or takes it off
  -- itself - taking it off and putting one down again on every change was the pin "going off a lot")
  if why ~= "new" then unpin() end
  setPlates(false)
  relight()
  if arrow then arrow:Hide() end
  if I.HeadsUp then I.HeadsUp:Hide() end
  if I.Panel then I.Panel:Hide() end
  updateMinimap(nil)
  TK:RefreshMap()
  I:Fire("IN_STOPPED", why)
end

-- ------------------------------------------------------------------ layout mode
-- the real arrow, shown with an example on it while you move and style it (Layout.lua)
-- (Panel.lua: another way to show it was picked)
function TK.ArrowShown()
  if arrow and not (aim and I.db.arrow.shown ~= false) or panelOn() and arrow then arrow:Hide() end
  updateArrow(D:PlayerPos())
end
function TK:Preview(on)
  if panelOn() then on = false end
  TK.preview = on and true or nil
  if on then
    if not arrow then buildArrow() end
    TK.Point(arrow.tex, 0, 0, TK.Use3D())
    arrow.here:Hide()
    arrow.tex:Show()
    if not aim then
      TK.Point(arrow.tex, 0, 0, TK.Use3D())
      arrow.tex:SetVertexColor(0.3, 1, 0.45)
      arrow.dist:SetText("128 yd")
      arrow.label:SetText("Example target")
    end
    arrow.label:Show(); arrow.dist:Show()
    arrow:EnableMouse(false)
    arrow:Show()
  elseif arrow then
    arrow:EnableMouse(true)
    arrow:SetScale(I.db.arrow.scale or 1)
    TK:PlaceArrow()
    if not (aim and I.db.arrow.shown) or panelOn() then arrow:Hide() end
  end
end
