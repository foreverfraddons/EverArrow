-- EverArrow floors: places with several levels on top of each other (a city with an upper ring, a cave
-- under a keep, a tower). The game gives addons no height on WoW Forever, so the levels are drawn by
-- hand with the dev tools (DevFloors.lua) and EverArrow keeps track of the one you are on:
--   EverArrowCollect.floors[continent][area] = { name, t, f = { [n] = { name, o = { x, y, ... } } } }
--        an area and its floors; o = the floor's outline (optional: tells which floor a target is on)
--   EverArrowCollect.links[continent][id]    = { a = area, lo = n, hi = n, n = { x1, y1, x2, y2 }, k, t }
--        a way up / down: x1, y1 = its end on floor lo, x2, y2 = its end on floor hi;
--        k = "stairs" (default) / "ramp" / "ladder" / "lift". Shown on the world map and the minimap
--        as a small stairs / ladder icon that says what it is when you point at it (FloorPins.lua).
--   Walls (Nav.lua):  no floor  = a bottom-floor wall (every wall drawn before floors existed): it counts
--                                 unless you are on an upper floor of the place it stands in
--                     f = "<area>:<n>" = a wall of that floor: counts only while you are on it
--                     f = "*"   = a uniwall: paths never cross it, whatever floor you are on
-- ForeverDB's copies (ForeverDB.floors / .links, everyone's) are used too; yours win.
-- Which floor you are on (EverArrowChar.floor[area], floor 1 until told otherwise): walking a way from
-- one end to the other moves you to the other floor; a lift (both ends on one spot) after standing on it
-- a few seconds; the dev panel and "/everarrow floor <n>" set it by hand.
-- Leading: when the target is known to be on another floor, the way leads to the nearest stairs first
-- ("up to Floor 2"), then on from there once you have taken them.
local I = EverArrow
local D, N = I.Data, I.Nav
local F = {}
I.Floors = F

local function now() return GetTime and GetTime() or 0 end
local function stamp() return time and time() or 0 end
local function own(kind, i, make)
  if type(EverArrowCollect) ~= "table" then if not make then return nil end; EverArrowCollect = {} end
  local t = EverArrowCollect[kind]
  if type(t) ~= "table" then if not make then return nil end; t = {}; EverArrowCollect[kind] = t end
  if type(t[i]) ~= "table" then if not make then return nil end; t[i] = {} end
  return t[i]
end

-- ------------------------------------------------------------------ the data (ForeverDB's + yours)
local cacheA, cacheL = {}, {}
local bounds
function F.Changed()
  wipe(cacheA); wipe(cacheL); if bounds then wipe(bounds) end; F.viaFor = nil
  I.Throttle("eafloors", 0.2, function() I:Fire("IN_FLOORS_CHANGED") end)
end
local function merged(kind, i, cache)
  local c = cache[i]
  if c then return c end
  c = {}
  local db = D.db and D.db[kind] and D.db[kind][i]
  for id, e in pairs(type(db) == "table" and db or {}) do if type(e) == "table" and not e.del then c[id] = e end end
  for id, e in pairs(own(kind, i) or {}) do
    if type(e) == "table" then if e.del then c[id] = nil else c[id] = e end end
  end
  cache[i] = c
  return c
end
function F.Areas(i) return merged("floors", i, cacheA) end
function F.Links(i) return merged("links", i, cacheL) end
function F.Key(area, n) return tostring(area) .. ":" .. tostring(n) end
function F.Parse(key)
  if type(key) ~= "string" then return nil end
  local a, n = key:match("^(.-):(%d+)$")
  return a, tonumber(n)
end
F.KINDS = { "stairs", "ramp", "ladder", "lift" }
F.KIND_NAME = { stairs = "Stairs", ramp = "Ramp", ladder = "Ladder", lift = "Lift" }
function F.Kind(l) return (type(l) == "table" and F.KIND_NAME[l.k]) and l.k or "stairs" end
function F.FloorName(i, area, n)
  local a = F.Areas(i)[area]
  local f = a and a.f and a.f[n]
  return (f and f.name) or ("Floor " .. tostring(n))
end

-- ------------------------------------------------------------------ the floor you are on
function F.Current(area)
  local c = I.char and I.char.floor
  return (c and c[area]) or 1
end
function F.SetCurrent(area, n, quiet)
  if not I.char then return end
  I.char.floor = I.char.floor or {}
  if (I.char.floor[area] or 1) == n then return end
  I.char.floor[area] = n ~= 1 and n or nil
  F.viaFor = nil
  if N.WallsChanged then N.WallsChanged() end
  I:Fire("IN_FLOOR", area, n)
  if not quiet then I:Debug("floor: " .. tostring(area) .. " -> " .. tostring(n)) end
end
-- the ground a place takes up: round its floors' outlines, its ways up / down and its own walls (+ 30 yd)
bounds = {}
local function grow(b, x, y)
  if not b.x0 then b.x0, b.x1, b.y0, b.y1 = x, x, y, y return end
  if x < b.x0 then b.x0 = x elseif x > b.x1 then b.x1 = x end
  if y < b.y0 then b.y0 = y elseif y > b.y1 then b.y1 = y end
end
function F.Bounds(i, area)
  local k = tostring(i) .. ":" .. tostring(area)
  local b = bounds[k]
  if b then return b end
  b = {}
  local a = F.Areas(i)[area]
  for _, fl in pairs(a and type(a.f) == "table" and a.f or {}) do
    if type(fl) == "table" and type(fl.o) == "table" then for j = 1, #fl.o - 1, 2 do grow(b, fl.o[j], fl.o[j + 1]) end end
  end
  for _, l in pairs(F.Links(i)) do
    if l.a == area and type(l.n) == "table" then grow(b, l.n[1], l.n[2]); grow(b, l.n[3], l.n[4]) end
  end
  local pre = tostring(area) .. ":"
  for _, src in ipairs({ D.db and D.db.walls and D.db.walls[i], EverArrowCollect and type(EverArrowCollect.walls) == "table" and EverArrowCollect.walls[i] }) do
    for _, wl in pairs(type(src) == "table" and src or {}) do
      if type(wl) == "table" and type(wl.f) == "string" and wl.f:sub(1, #pre) == pre and type(wl.n) == "table" then
        for j = 1, #wl.n - 1, 2 do grow(b, wl.n[j], wl.n[j + 1]) end
      end
    end
  end
  if b.x0 then b.x0, b.x1, b.y0, b.y1 = b.x0 - 30, b.x1 + 30, b.y0 - 30, b.y1 + 30 end
  bounds[k] = b
  return b
end
-- does this wall count right now? (Nav.lua, for every wall each time the wall list is rebuilt)
function N.WallCounts(wl, i)
  local f = wl.f
  if f == "*" then return true end                       -- a uniwall
  if f then
    local area, n = F.Parse(f)
    if not area then return true end
    return F.Current(area) == n
  end
  -- a bottom-floor wall: not while you are upstairs in the place it stands in
  local up = I.char and I.char.floor
  if not up or next(up) == nil then return true end
  -- (the wall's own box against the place's ground)
  local n = wl.n
  local x0, x1, y0, y1 = n[1], n[1], n[2], n[2]
  for j = 3, #n - 1, 2 do
    local x, y = n[j], n[j + 1]
    if x < x0 then x0 = x elseif x > x1 then x1 = x end
    if y < y0 then y0 = y elseif y > y1 then y1 = y end
  end
  for area in pairs(up) do
    local b = F.Bounds(i, area)
    if b.x0 and x1 >= b.x0 and x0 <= b.x1 and y1 >= b.y0 and y0 <= b.y1 then return false end
  end
  return true
end

-- ------------------------------------------------------------------ which floor a spot is on
local function inside(o, x, y)
  local c = false
  local n = #o
  local jx, jy = o[n - 1], o[n]
  for k = 1, n - 1, 2 do
    local ix, iy = o[k], o[k + 1]
    if ((iy > y) ~= (jy > y)) and (x < (jx - ix) * (y - iy) / (jy - iy) + ix) then c = not c end
    jx, jy = ix, iy
  end
  return c
end
-- area, floor of a point - only when it is certain: the point says so itself (pt.area / pt.floor), or
-- it lies inside the outline of exactly one floor
function F.FloorAt(pt)
  if pt.area and pt.floor then return pt.area, pt.floor end
  if pt._fl ~= nil then if pt._fl then return pt._fa, pt._fl end return nil end
  local fa, fn, many
  for id, a in pairs(F.Areas(pt.i)) do
    for n, f in pairs(type(a.f) == "table" and a.f or {}) do
      if type(f) == "table" and type(f.o) == "table" and #f.o >= 6 and inside(f.o, pt.x, pt.y) then
        if fa then many = true else fa, fn = id, n end
      end
    end
  end
  if many or not fa then pt._fl = false; return nil end
  pt._fa, pt._fl = fa, fn
  return fa, fn
end
-- is the target on a floor you are not on?
-- (any building - an inn, a tower, a house: user 2026-12-14 "walking under the NPC make the path go away ...
-- rules that should apply to all buildings in the game") the target's height - given, recorded where you talked
-- to it, or its spawn's (ForeverDB spwz) - and yours on the walking map more than FLOOR_DZ apart: another floor,
-- so not there yet - the arrow keeps leading you up / down the stairs
local FLOOR_DZ = 4
function F.TargetZ(pt)
  if not pt then return nil end
  if pt.z then return pt.z end
  local M = I.Mesh
  return M and M.SpawnZ and M.SpawnZ(pt.i, pt.x, pt.y) or nil
end
function F.OtherHeight(here, pt)
  local tz = F.TargetZ(pt)
  if not tz or not (I.Nav and I.Nav.Z) then return false end
  local ok, z, src = pcall(I.Nav.Z, here)
  if not (ok and type(z) == "number" and src == "floor" and math.abs(z - tz) > FLOOR_DZ) then return false end
  -- (only where floors are stacked at the target's spot - a building's storeys, a cellar, a bridge over a road. Out
  -- in the open there is one ground, and up or down a slope from a mob is being there: user 2026-12-14 "the routing
  -- in eastern plague lands is sloppy ... struggling to guide me to mobs")
  local Mh = I.Mesh
  local okC, c = false, nil
  if Mh and Mh.Candidates then okC, c = pcall(Mh.Candidates, pt.i, pt.x, pt.y) end
  local hs = {}
  for _, cc in ipairs(okC and type(c) == "table" and c or {}) do
    -- (only polygons right under the spot: the nearby ones offered off the map are no floors of its)
    if cc[4] == nil then hs[#hs + 1] = (Mh.HeightAt and Mh.HeightAt(cc[2], cc[3], pt.x, pt.y)) or cc[2].cz[cc[3]] end
  end
  if #hs < 2 then
    -- one floor there: a slope you can walk is no other floor - but a gap too big for one at that distance is a
    -- cliff or a ledge (a mob up on the rock above you): not there yet (walkable ground rises ~1.2 yd per yd at most)
    local dx, dy = (here.x or 0) - pt.x, (here.y or 0) - pt.y
    return math.abs(z - tz) > math.max(FLOOR_DZ, 1.2 * math.sqrt(dx * dx + dy * dy) + 2)
  end
  -- the floor nearest you and the one nearest the target, both under the target's spot
  local function nearest(v)
    local b, bd
    for _, h in ipairs(hs) do local d = math.abs(h - v); if not bd or d < bd then b, bd = h, d end end
    return b
  end
  return math.abs(nearest(z) - nearest(tz)) > FLOOR_DZ
end
function F.Elsewhere(here, pt)
  if not (here and pt) or here.i ~= pt.i then return false end
  local area, n = F.FloorAt(pt)
  if area ~= nil and F.Current(area) ~= n then return true end
  return F.OtherHeight(here, pt)
end

-- ------------------------------------------------------------------ leading to the stairs first
local function dist(ax, ay, bx, by) local dx, dy = ax - bx, ay - by; return math.sqrt(dx * dx + dy * dy) end
-- the way up / down to take from here towards the target's floor: { id, pt, up, floor, name } or nil
function F.Via(here, to)
  if not (here and to) or here.i ~= to.i then return nil end
  local t = now()
  if F.viaFor == to and F.viaAt and t - F.viaAt < 1 then return F.via end
  F.viaFor, F.viaAt, F.via = to, t, nil
  local area, tn = F.FloorAt(to)
  if not area then return nil end
  local cn = F.Current(area)
  if cn == tn then return nil end
  local up = tn > cn
  local best, bestCost
  for id, l in pairs(F.Links(here.i)) do
    if l.a == area and type(l.n) == "table" and #l.n >= 4 then
      local mx, my, ox, oy, other
      if up and l.lo == cn and l.hi > cn and l.hi <= tn then mx, my, ox, oy, other = l.n[1], l.n[2], l.n[3], l.n[4], l.hi
      elseif not up and l.hi == cn and l.lo < cn and l.lo >= tn then mx, my, ox, oy, other = l.n[3], l.n[4], l.n[1], l.n[2], l.lo end
      if mx then
        -- (a way that gets closer to the target's floor in one go is worth a longer walk)
        local cost = dist(here.x, here.y, mx, my) + dist(ox, oy, to.x, to.y) + math.abs(tn - other) * 150
        if not bestCost or cost < bestCost then
          bestCost = cost
          best = best or {}
          best.id, best.up, best.floor, best.x, best.y, best.kind = id, up, other, mx, my, F.Kind(l)
        end
      end
    end
  end
  if best then
    best.pt = { i = here.i, x = best.x, y = best.y }
    best.name = F.FloorName(here.i, area, best.floor)
    F.via = best
  end
  return F.via
end
function F.Hint()
  local v = F.via
  if not (v and F.viaFor) then return nil end
  return F.KIND_NAME[v.kind or "stairs"] .. (v.up and " up to " or " down to ") .. v.name
end
-- the path search goes to the stairs while the target is on another floor
local route = N.Route
function N:Route(here, to)
  local v = F.Via(here, to)
  if v then return route(self, here, v.pt) end
  if F.viaFor ~= to then F.via = nil end
  return route(self, here, to)
end
I:On("IN_STOPPED", function() F.via, F.viaFor = nil, nil end)

-- ------------------------------------------------------------------ noticing that you changed floor
local END_R, LIFT_R, LIFT_SECS, RECENT = 7, 5, 4, 150
local seen = {}                 -- [link id] = { e = 1 / 2 (the end you were at last), t, since, armed }
local function watch()
  if not I.ready or I.OnTaxi() then return end
  -- (your own places work without the database; ForeverDB's as soon as some addon has loaded it)
  if not D:Ready() and rawget(_G, "ForeverDB") then D:Load() end
  local here = D:PlayerPos()
  if not here or not here.i then return end
  local links = F.Links(here.i)
  if next(links) == nil then return end
  local t = now()
  local nearArea = nil
  for id, l in pairs(links) do
    local n = l.n
    if type(n) == "table" and #n >= 4 then
      local d1, d2 = dist(here.x, here.y, n[1], n[2]), dist(here.x, here.y, n[3], n[4])
      local s = seen[id]
      if not s then s = { armed = true }; seen[id] = s end
      local cur = F.Current(l.a)
      if dist(n[1], n[2], n[3], n[4]) <= 8 then
        -- a lift: stand on it a few seconds and you are on the other floor; step off to arm it again
        if d1 <= LIFT_R then
          s.since = s.since or t
          if s.armed and t - s.since >= LIFT_SECS and (cur == l.lo or cur == l.hi) then
            s.armed = false
            F.SetCurrent(l.a, cur == l.lo and l.hi or l.lo)
          end
        else
          s.since = nil
          if d1 > 15 then s.armed = true end
        end
      else
        if d1 <= END_R then
          if s.e == 2 and t - (s.t or 0) < RECENT and cur == l.hi then F.SetCurrent(l.a, l.lo) end
          s.e, s.t = 1, t
        elseif d2 <= END_R then
          if s.e == 1 and t - (s.t or 0) < RECENT and cur == l.lo then F.SetCurrent(l.a, l.hi) end
          s.e, s.t = 2, t
        end
      end
      if d1 < 500 or d2 < 500 then nearArea = nearArea or {}; nearArea[l.a] = true end
    end
  end
  -- far from every way of an area: you are back on its first floor the next time you come
  local c = I.char and I.char.floor
  if c then
    for area in pairs(c) do
      if not (nearArea and nearArea[area]) then
        local onThis
        for _, l in pairs(links) do if l.a == area then onThis = true; break end end
        if onThis then F.SetCurrent(area, 1, true) end
      end
    end
  end
end
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() pcall(watch) end) end
end)
F.Watch = watch

-- ------------------------------------------------------------------ changing the data (dev tools)
local function newId(p) return ("%s%d%03d"):format(p, stamp(), math.random(0, 999)) end
local function touch() F.Changed(); if N.WallsChanged then N.WallsChanged() end end
-- (an area of ForeverDB's is copied into your data the first time you change it)
local function mine(i, area)
  local t = own("floors", i, true)
  if type(t[area]) ~= "table" or t[area].del then
    local src = F.Areas(i)[area]
    if not src then return nil end
    local c = { name = src.name, f = {} }
    for n, f in pairs(src.f or {}) do
      local o
      if type(f.o) == "table" then o = {}; for k, v in ipairs(f.o) do o[k] = v end end
      c.f[n] = { name = f.name, o = o }
    end
    t[area] = c
  end
  t[area].t = stamp()
  return t[area]
end
function F.NewArea(i, name)
  local id = newId("a")
  own("floors", i, true)[id] = { name = name or "New place", t = stamp(), f = { [1] = { name = "Floor 1" }, [2] = { name = "Floor 2" } } }
  touch()
  return id
end
function F.RenameArea(i, area, name) local a = mine(i, area); if a then a.name = name; touch() end end
function F.DeleteArea(i, area)
  own("floors", i, true)[area] = { del = true, t = stamp() }
  for id, l in pairs(F.Links(i)) do if l.a == area then own("links", i, true)[id] = { del = true, t = stamp() } end end
  if I.char and I.char.floor then I.char.floor[area] = nil end
  touch()
end
function F.AddFloor(i, area)
  local a = mine(i, area)
  if not a then return nil end
  local n = 0
  for k in pairs(a.f) do if k > n then n = k end end
  n = n + 1
  a.f[n] = { name = "Floor " .. n }
  touch()
  return n
end
function F.RenameFloor(i, area, n, name) local a = mine(i, area); if a and a.f[n] then a.f[n].name = name; touch() end end
-- pts = { { x, y }, ... } or nil to take the outline away
function F.SetOutline(i, area, n, pts)
  local a = mine(i, area)
  if not (a and a.f[n]) then return false end
  if pts and #pts >= 3 then
    local o = {}
    for _, p in ipairs(pts) do o[#o + 1] = math.floor(p[1] + 0.5); o[#o + 1] = math.floor(p[2] + 0.5) end
    a.f[n].o = o
  else
    a.f[n].o = nil
  end
  touch()
  return true
end
function F.AddLink(i, area, lo, hi, x1, y1, x2, y2, kind)
  if lo > hi then lo, hi, x1, y1, x2, y2 = hi, lo, x2, y2, x1, y1 end
  if lo == hi then return nil end
  -- (both ends on one spot is a lift, whatever was picked)
  if math.abs(x1 - x2) <= 8 and math.abs(y1 - y2) <= 8 and (kind == nil or kind == "stairs" or kind == "ramp") then kind = "lift" end
  local id = newId("l")
  own("links", i, true)[id] = { a = area, lo = lo, hi = hi, t = stamp(), k = F.KIND_NAME[kind] and kind or "stairs",
    n = { math.floor(x1 + 0.5), math.floor(y1 + 0.5), math.floor(x2 + 0.5), math.floor(y2 + 0.5) } }
  touch()
  return id
end
function F.DeleteLink(i, id) own("links", i, true)[id] = { del = true, t = stamp() }; seen[id] = nil; touch() end

I:Command("floor", "the floor you are on in a place with several levels: /everarrow floor [number]", function(rest)
  local here = D:PlayerPos()
  if not here then return end
  -- the place whose stairs are nearest
  local best, bd
  for _, l in pairs(F.Links(here.i)) do
    local d = math.min(dist(here.x, here.y, l.n[1], l.n[2]), dist(here.x, here.y, l.n[3], l.n[4]))
    if not bd or d < bd then best, bd = l.a, d end
  end
  if not best then I:Print("No place with floors drawn on this continent yet.") return end
  local a = F.Areas(here.i)[best]
  local n = tonumber(rest)
  if n and a and a.f and a.f[n] then F.SetCurrent(best, n, true) end
  I:Print(("%s: you are on %s."):format(a and a.name or "?", F.FloorName(here.i, best, F.Current(best))))
end)
