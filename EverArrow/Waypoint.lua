-- EverArrow map pin (from Questicus' Waypoint.lua): puts the game's own waypoint on what you're being led
-- to, so it shows on the world map, the minimap and in the world (Beacon.lua).
-- Your own pins win, the way they do in Questicus: a pin you put on the map (or a map link in chat)
-- while EverArrow is leading you somewhere is left alone; when it's gone, EverArrow's pin comes back.
-- With Questicus installed the pin is handed to it as "one of your own pins", so its route doesn't put
-- its step's pin over EverArrow's, and goes back to its route when EverArrow is done.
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
-- Questicus' own pin keeper, when it is running
local function theirs()
  local Q = _G.Questicus
  local QW = Q and Q.Waypoint
  return (QW and QW.PinUser and QW.Dismiss) and QW or nil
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
  if not map or not canPin(map) then return false end
  -- leading you to a pin that is already there (yours): not EverArrow's own
  local m0, x0, y0 = current()
  local yours = m0 and same(m0, x0, y0, map, mx, my)
  setAt = { m = map, x = mx, y = my, t = GetTime and GetTime() or 0 }
  local QW = theirs()
  local done
  -- (while Questicus hands its route to EverArrow, the pin is EverArrow's own - not "one of your pins"
  -- in Questicus, or Questicus' marker would call it "Map pin")
  local Qq = rawget(_G, "Questicus")
  local ceded = Qq and Qq.Arrow and Qq.Arrow.EverArrow and select(2, pcall(Qq.Arrow.EverArrow))
  if QW and not ceded then
    local ok, res = pcall(QW.PinUser, QW, map, mx, my, label, true)
    done = ok and res
  end
  if not done then
    done = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, mx, my))
    if done then track() end
  end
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
  setAt = { m = m, x = x, y = y, t = 0 }
  return true
end

-- pin a point (a world point from Data). Returns true when pinned.
function W:Pin(pt, label)
  if not pt then return false end
  want = { pt = pt, label = label }
  W.foreign = nil
  return put(pt, label)
end

-- EverArrow is done with it: its own pin goes (yours, or Questicus' route pin, stays)
function W:Clear()
  want = nil
  W.foreign = nil
  if W:IsOurs() then
    local QW = theirs()
    if QW and QW.manual then pcall(QW.Dismiss, QW)            -- back to Questicus' route
    elseif C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
  end
  setAt = nil
  remember(nil)
end

-- pins put down some other way while EverArrow is leading you: yours win; EverArrow's comes back after
I:On("USER_WAYPOINT_UPDATED", function()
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
