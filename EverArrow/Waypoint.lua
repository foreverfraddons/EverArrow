-- EverArrow map pin (from Questicus' Waypoint.lua): puts the game's own waypoint on what you're being led
-- to, so it shows on the world map, the minimap and in the world (Beacon.lua).
-- Your own pins win, the way they do in Questicus: a pin you put on the map (or a map link in chat)
-- while EverArrow is leading you somewhere is left alone; when it's gone, EverArrow's pin comes back.
-- (Questicus used to keep its own pin and EverArrow handed it over; since Questicus #271 it has none: EverArrow
-- puts the pin for its steps like for anything else.)
local I = EverArrow
local D = I.Data
local W = {}
I.Waypoint = W

local setAt                 -- { m, x, y } of the waypoint EverArrow put down itself
local want                  -- { pt, label } what EverArrow wants pinned right now

local function canPin(map)
  if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
  if C_Map.CanSetUserWaypointOnMap then
    local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, map)
    return ok and can
  end
  return true
end
local function track()
  local on = C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint and C_SuperTrack.IsSuperTrackingUserWaypoint()
  -- (super tracking set again makes the game rebuild its quest log, so only when it isn't on already)
  if not on and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
    pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
  end
end
local function current()
  local wp = C_Map and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
  if not wp or not wp.position then return end
  local x, y = wp.position.x, wp.position.y
  if wp.position.GetXY then x, y = wp.position:GetXY() end
  return wp.uiMapID, x, y
end
local function same(m, x, y, m2, x2, y2)
  return m and m == m2 and math.abs(x - x2) < 0.0005 and math.abs(y - y2) < 0.0005
end

-- is the waypoint on the map the one EverArrow put there?
function W:IsOurs()
  local m, x, y = current()
  return m and setAt and same(m, x, y, setAt.m, setAt.x, setAt.y) or false
end

-- EverArrow's own pin is remembered across /reload (EverArrowChar.lastPin): the game keeps a waypoint
-- between sessions, and after a reload EverArrow must not take its own old pin for one of yours
local function remember(m, x, y)
  if I.char then I.char.lastPin = m and { m = m, x = x, y = y } or nil end
end
local function put(pt, label)
  local map, mx, my = D:MapPos(pt)
  -- (no pin possible there: the last target's goes, or its marker in the world would carry this one's name)
  if not map or not canPin(map) then if W:IsOurs() then W:Clear() end return false end
  -- leading you to a pin that is already there (yours): not EverArrow's own
  local m0, x0, y0 = current()
  local yours = m0 and same(m0, x0, y0, map, mx, my)
  setAt = { m = map, x = mx, y = my, t = GetTime and GetTime() or 0, pt = { i = pt.i, x = pt.x, y = pt.y } }
  -- (Questicus has no pin keeper of its own any more - #271: EverArrow puts the game's pin itself)
  -- (with its height when known - the game's marker in the world then stands on the right floor, not on the
  -- one under it: Floors.lua TargetZ)
  local tz = I.Floors and I.Floors.TargetZ and I.Floors.TargetZ(pt)
  local okP, point = false, nil
  if tz then okP, point = pcall(UiMapPoint.CreateFromCoordinates, map, mx, my, tz) end
  if not okP or not point then okP, point = pcall(UiMapPoint.CreateFromCoordinates, map, mx, my) end
  local done = okP and point and pcall(C_Map.SetUserWaypoint, point)
  if done then track() end
  -- the game may round the spot or put it on another map: what it shows now is EverArrow's pin
  if done then
    local m2, x2, y2 = current()
    if m2 then setAt.m, setAt.x, setAt.y = m2, x2, y2 end
    if not yours then remember(setAt.m, setAt.x, setAt.y) end
  end
  return done
end

-- the pin on the map is EverArrow's own one from before a /reload? (then it is taken back as EverArrow's)
function W:Leftover(m, x, y)
  local l = I.char and I.char.lastPin
  if not (m and l and same(m, x, y, l.m, l.x, l.y)) then return false end
  -- (already the one EverArrow just put down: kept as it is - with the spot it was put for)
  if setAt and same(m, x, y, setAt.m, setAt.x, setAt.y) then return true end
  setAt = { m = m, x = x, y = y, t = 0 }
  return true
end

-- pin a point (a world point from Data). Returns true when pinned.
-- (smoothly - user: "Way points placing way too often": a target that moves a little - the next open spot of an
-- objective, a step re-sent - leaves the pin where it is; it moves when the new spot is far enough from it for you
-- to tell (a fifth of the way to it: 5 yd close by, up to 40 yd far off), and at most once every 2 s - in between,
-- the last spot asked for goes down when the time is up)
local MINGAP, AREAGAP = 2, 6
local pending
-- (area: the spots of a kill / loot step in a camp - user: "Its mostly during kill based quests. In areas with a
-- bunch condensed it is going off alot": the pin marks the camp, moving only for a spot 25+ yd off, every 6 s at most)
-- (tight: an icon of the addon that sent you stands on the very spot: the pin stays near enough to be under it)
local function tooClose(pt, area, tight)
  if not (setAt and setAt.pt and W:IsOurs() and setAt.pt.i == pt.i) then return false end
  local here = D:PlayerPos()
  local far = here and here.i == pt.i and D.Dist(here, pt) or 200
  local room = tight and math.max(5, math.min(40, far * 0.1)) or math.max(area and 25 or 5, math.min(40, far * 0.2))
  return D.Dist(setAt.pt, pt) <= room
end
W.TooClose = tooClose
function W:Pin(pt, label, area, tight)
  if not pt then return false end
  want = { pt = pt, label = label, area = area, tight = tight }
  W.foreign = nil
  if tooClose(pt, area, tight) then return true end
  local now = GetTime and GetTime() or 0
  local gap = tight and 3 or area and AREAGAP or MINGAP
  if setAt and W:IsOurs() and now - (setAt.t or 0) < gap then
    if not pending then
      pending = true
      I.After(gap - (now - (setAt.t or 0)) + 0.05, function()
        pending = nil
        if want and not W.foreign and not tooClose(want.pt, want.area, want.tight) then put(want.pt, want.label) end
      end)
    end
    return true
  end
  return put(pt, label)
end

-- where EverArrow's pin stands right now (nil: none, or it's yours)
function W:At() return setAt and setAt.pt and W:IsOurs() and setAt.pt or nil end

-- (R-17, Questicus 2026-12-24; user: "I don't like that yellow pin you add all the time for everything, that pin should only be used for going
-- to a location") The game's marker in the world only works with its pin set, so the pin stays - but unless it marks a place its picture on the
-- world map is see-through: Track.lua draws the sign of what you're sent for there.
-- W:GivesWay() -> true while EverArrow's pin is up and isn't for a place (for other addons that draw the pin themselves).
function W:GivesWay()
  if not W:IsOurs() then return false end
  if I.db.pins == false then return true end            -- (no pin on the maps wanted: only the marker in the world needs it)
  local TK = I.Track
  local art, hide = TK.Mark()
  return (art ~= nil or hide) and not TK.OnTheWay() or false
end
local cleared = setmetatable({}, { __mode = "k" })      -- [the map's pin] = true: made see-through by us
function W:Uncover()
  local map = WorldMapFrame
  if not (map and map.EnumeratePinsByTemplate) then return end
  -- (Questicus does that itself for its own steps: two hands on one pin's alpha would leave it see-through)
  local t = I.GetTarget and I:GetTarget()
  local hide = W:GivesWay() and not (t and type(t.data) == "table" and t.data.pinned)
  -- (a pin of yours is never see-through, whoever made it so: Questicus gives a pin back the alpha it found on it, ours of a moment ago)
  local yours = not hide and current() ~= nil and (not W:IsOurs() or t and t.source == "pin")
  pcall(function()
    for p in map:EnumeratePinsByTemplate("WaypointLocationPinTemplate") do
      if hide then
        cleared[p] = true
        if (p:GetAlpha() or 1) > 0 then p:SetAlpha(0) end
      elseif cleared[p] or yours and (p:GetAlpha() or 1) < 0.05 then
        cleared[p] = nil
        p:SetAlpha(1)
      end
    end
  end)
end

-- EverArrow is done with it: its own pin goes (yours stays)
function W:Clear()
  want = nil
  W.foreign = nil
  if W:IsOurs() and C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
  setAt = nil
  remember(nil)
end

-- pins put down some other way while EverArrow is leading you: yours win; EverArrow's comes back after
I:On("USER_WAYPOINT_UPDATED", function()
  local function look() if WorldMapFrame and WorldMapFrame:IsShown() then W:Uncover() end end
  I.After(0, look)
  I.After(0.6, look)                      -- (after Questicus has looked at it: 0.3 s)
  I.After(0, function()
    if not want then return end
    local m, x, y = current()
    if m and setAt and same(m, x, y, setAt.m, setAt.x, setAt.y) then return end    -- EverArrow's own
    -- the game moved EverArrow's pin a little just after it was put down: still EverArrow's
    if m and setAt and GetTime and GetTime() - (setAt.t or 0) < 1 and not W.foreign then
      setAt.m, setAt.x, setAt.y = m, x, y
      return
    end
    if m then
      W.foreign = true                       -- a pin of yours (or the route's): left alone
      return
    end
    -- no pin any more: yours was cleared -> EverArrow's again; EverArrow's was cleared by hand -> it stays off
    -- (the arrow and the line still lead you; a new target pins again)
    if W.foreign then
      W.foreign = nil
      I.After(0.3, function() if want and not current() then put(want.pt, want.label) end end)
    end
  end)
end)
