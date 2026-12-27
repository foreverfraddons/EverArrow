-- EverArrow: the stairs out in the world - on the maps and in what the arrow says (user 2026-12-27: "stairs should be shown on the map and in the
-- arrow steps just like the lift does").
-- Where they are: StairsWorld.lua, read out of the game's own files and walked on the walking map; nothing is guessed. (Dungeons have their own:
-- Stairs.lua and the dungeon map.) Ramps aren't stairs: there the arrow and "12 yd up" say it, as before.
-- A flight: { g = the staircase it belongs to, u = down in the Undercity, w = how wide, p = { x, y, z, x, y, z ... } from foot to top, L = how long }
local I = EverArrow
local D, N = I.Data, I.Nav
local ST = {}
I.Stairways = ST

local CELL, UPDOWN = 64, 3.2          -- (the walking map's heights are up to three yards off on stairs; that the way climbs with them is asked as well)
local sqrt, floor, abs = math.sqrt, math.floor, math.abs
local read = {}                    -- [map] = { flights }, with .cell = { [key] = { flights } }
local function key(cx, cy) return cx * 4096 + cy end
function ST.List(i)
  local l = read[i]
  if l then return l end
  l = { cell = {} }
  read[i] = l
  for row in tostring(I.WSTAIRS and I.WSTAIRS[i] or ""):gmatch("[^\n]+") do
    local v = {}
    for n in row:gmatch("%S+") do v[#v + 1] = tonumber(n) end
    if #v >= 9 then
      local s = { i = i, g = v[1], u = v[2] == 1, w = v[3], p = {}, L = 0 }
      for k = 4, #v do s.p[k - 3] = v[k] end
      local p = s.p
      for k = 4, #p, 3 do s.L = s.L + sqrt((p[k] - p[k - 3]) ^ 2 + (p[k + 1] - p[k - 2]) ^ 2) end
      s.rise = p[#p] - p[3]
      l[#l + 1] = s
      -- (in every square its way touches)
      local seen = {}
      for k = 1, #p, 3 do
        local c = key(floor(p[k] / CELL), floor(p[k + 1] / CELL))
        if not seen[c] then seen[c] = true; l.cell[c] = l.cell[c] or {}; table.insert(l.cell[c], s) end
      end
    end
  end
  if I.WSTAIRS then I.WSTAIRS[i] = nil end                   -- (read: the long text can go)
  return l
end
local function around(i, x, y, into, seen)
  local l = ST.List(i)
  if #l == 0 then return end
  local cx, cy = floor(x / CELL), floor(y / CELL)
  for a = cx - 1, cx + 1 do for b = cy - 1, cy + 1 do
    for _, s in ipairs(l.cell[key(a, b)] or {}) do if not seen[s] then seen[s] = true; into[#into + 1] = s end end
  end end
end

-- the way's nearest point to a spot at its height: -> how far along, its height there (nil: it doesn't come by there)
local function passes(way, x, y, z, side, dz)
  local best, at, wz
  for k = 2, #way do
    local a, b = way[k - 1], way[k]
    if a.z and b.z then
      local dx, dy = b.x - a.x, b.y - a.y
      local l2 = dx * dx + dy * dy
      local t = l2 > 0 and ((x - a.x) * dx + (y - a.y) * dy) / l2 or 0
      if t < 0 then t = 0 elseif t > 1 then t = 1 end
      local d = sqrt((a.x + dx * t - x) ^ 2 + (a.y + dy * t - y) ^ 2)
      if d <= side and abs(a.z + (b.z - a.z) * t - z) <= (dz or UPDOWN) and (not best or d < best - 0.3) then best, at, wz = d, a.at + (b.at - a.at) * t, a.z + (b.z - a.z) * t end
    end
  end
  return at, wz
end
-- (a point of the way without a height - its end: the target's own, or where there is only one floor, that one's)
local function zOf(i, q)
  if q.z then return q.z end
  if q.sz == nil then
    local Mh = I.Mesh
    local ok, l = pcall(function() return Mh and Mh.FloorsAt and Mh.FloorsAt(i, q.x, q.y) end)
    q.sz = ok and type(l) == "table" and #l == 1 and l[1] or false
    if not q.sz then
      local cur = I.Track and I.Track:Current()
      local pt = cur and cur.pt
      if pt and pt.i == i and (pt.x - q.x) ^ 2 + (pt.y - q.y) ^ 2 < 9 and I.Floors and I.Floors.TargetZ then
        local okT, tz = pcall(I.Floors.TargetZ, pt)
        q.sz = okT and tz or false
      end
    end
  end
  return q.sz or nil
end
local function height(here)
  if not (N and N.Z) then return nil end
  local ok, z = pcall(N.Z, here)
  return ok and type(z) == "number" and z == z and z or nil
end
-- the stairs still before you on the way, in order: { s = flight, up = true / false, from = yards to its start, to = to its end }
local memo = {}
local coming = setmetatable({}, { __mode = "k" })     -- [flight] = { up, when }: the way has led along it
function ST.Ahead(here, path)
  local now = GetTime and GetTime() or 0
  if memo.path == path and memo.n == (path and #path) and now - (memo.t or -9) < 0.5 and memo.i == (here and here.i) then return memo.out end
  local out = {}
  memo.path, memo.n, memo.t, memo.i, memo.out = path, path and #path, now, here and here.i, out
  if not (here and path and path[1] and not path.pending) or #ST.List(here.i) == 0 then return out end
  local way = { { x = here.x, y = here.y, z = height(here) or path[1].z, at = 0 } }
  local list, seen, at, ride = {}, {}, 0, nil
  around(here.i, here.x, here.y, list, seen)
  for _, q in ipairs(path) do
    if q.i and q.i ~= here.i then break end
    local a = way[#way]
    local d = sqrt((q.x - a.x) ^ 2 + (q.y - a.y) ^ 2)
    -- (a lift's ride is no walk: the way goes on at the other level)
    if a.lift and d < 3 then a = { x = q.x, y = q.y, z = q.z, at = at }; way[#way + 1] = { x = q.x, y = q.y, at = at }; way[#way + 1] = a
    else
      for k = 1, floor(d / CELL) do local t = k * CELL / d; around(here.i, a.x + (q.x - a.x) * t, a.y + (q.y - a.y) * t, list, seen) end
      at = at + d
      way[#way + 1] = { x = q.x, y = q.y, z = zOf(here.i, q), at = at, lift = q.lift }
      if q.lift and not ride then ride = at end
    end
    around(here.i, q.x, q.y, list, seen)
    if at > 3000 then break end
  end
  for _, s in ipairs(list) do
    local p = s.p
    local n = #p
    local side = s.w / 2 + 2
    local foot, zf = passes(way, p[1], p[2], p[3], side)
    local top, zt
    if foot then top, zt = passes(way, p[n - 2], p[n - 1], p[n], side) end
    -- (from its one end to its other, climbing as it does, and not round some other way)
    if top and zt - zf >= s.rise * 0.25 and abs(top - foot) >= s.L * 0.35 and abs(top - foot) <= s.L * 1.8 + 6 then
      coming[s] = { top > foot, now }
      out[#out + 1] = { s = s, up = top > foot, from = math.min(foot, top), to = math.max(foot, top) }
    end
  end
  table.sort(out, function(a, b) return a.from < b.from end)
  out.ride = ride                                            -- (how far to a lift on the way)
  return out
end

-- where you are on a flight: -> yards from its foot, its height there (nil: not on it)
function ST.On(s, here, z)
  local p, run = s.p, 0
  local best, at, hz
  for k = 4, #p, 3 do
    local ax, ay, dx, dy = p[k - 3], p[k - 2], p[k] - p[k - 3], p[k + 1] - p[k - 2]
    local l2 = dx * dx + dy * dy
    local l = sqrt(l2)
    local t = l2 > 0 and ((here.x - ax) * dx + (here.y - ay) * dy) / l2 or 0
    local u = t < 0 and 0 or t > 1 and 1 or t
    local d = sqrt((ax + dx * u - here.x) ^ 2 + (ay + dy * u - here.y) ^ 2)
    if not best or d < best then best, at, hz = d, run + l * u, p[k - 1] + (p[k + 2] - p[k - 1]) * u; if (k == 4 and t < 0) or (k == #p - 2 and t > 1) then best = d + 0.01 end end
    run = run + l
  end
  if not best or best > s.w / 2 + 0.6 or at < 0.5 or at > s.L - 0.5 then return nil end
  if abs(hz - z) > 1.8 then return nil end
  return at, hz
end
-- the flight you're on, when the way goes along it: -> flight, true = up (your height has to be known: under or over stairs isn't on them)
local held
function ST.Now(here, path)
  local now = GetTime and GetTime() or 0
  local z = here and height(here)
  if z and path and path[1] and not path.pending then
    ST.Ahead(here, path)
    local near = {}
    around(here.i, here.x, here.y, near, {})
    local way
    for _, s in ipairs(near) do
      local at = ST.On(s, here, z)
      if at then
        if not way then
          way = { { x = here.x, y = here.y, z = z, at = 0 } }
          for k = 1, math.min(#path, 12) do
            local q, a = path[k], way[#way]
            if q.i and q.i ~= here.i then break end
            way[#way + 1] = { x = q.x, y = q.y, z = zOf(here.i, q), at = a.at + sqrt((q.x - a.x) ^ 2 + (q.y - a.y) ^ 2) }
            if q.lift then break end
          end
        end
        local p = s.p
        local n = #p
        local side = s.w / 2 + 2
        -- (the walking map's height is up to two yards off on stairs. Which way it goes is known from before you were on them; else, in the
        -- middle of them, only from a way that comes by the end closely)
        local c = coming[s]
        c = c and now - c[2] < 20 and c or nil
        local top, zt = passes(way, p[n - 2], p[n - 1], p[n], side, c and c[1] and UPDOWN or 1.4)
        local foot, zf = passes(way, p[1], p[2], p[3], side, c and not c[1] and UPDOWN or 1.4)
        -- (and it climbs, or goes down, on the way there)
        if top and zt - z < (p[n] - z) * 0.3 then top = nil end
        if foot and z - zf < (z - p[3]) * 0.3 then foot = nil end
        -- (about as far off as the rest of the flight is long)
        if top and (top > (s.L - at) * 1.8 + 5 or top < (s.L - at) * 0.5) then top = nil end
        if foot and (foot > at * 1.8 + 5 or foot < at * 0.5) then foot = nil end
        if top and foot and c then if c[1] then foot = nil else top = nil end end
        if top and foot then if top > foot then foot = nil else top = nil end end
        if top or foot then held = { s = s, up = top ~= nil, t = now, i = here.i }; return s, held.up end
      end
    end
  end
  -- (your height is lost for a moment - a jump: still on them)
  if held and not z and held.i == (here and here.i) and now - held.t < 1 then return held.s, held.up end
  if z or not held or now - held.t >= 1 then held = nil end
end
-- the same for the arrow's sign: once you've been on them for a moment, and a moment longer (your height jumps about a little: no blinking)
local sign = {}
function ST.Sign(here, path)
  local now = GetTime and GetTime() or 0
  local s, up = ST.Now(here, path)
  if s then
    if sign.up ~= up or now - (sign.last or -9) > 0.4 then sign.since = now end
    sign.s, sign.up, sign.last = s, up, now
    if now - sign.since >= 0.2 then sign.shown = true; return s, up end
    if not sign.shown then return nil end
  end
  if sign.shown and now - (sign.last or -9) <= 0.4 and path and path[1] and not path.pending then return sign.s, sign.up end
  sign.shown = nil
end
-- "Up the stairs" from 25 yards before them
function ST.Hint(here, path)
  local l = ST.Ahead(here, path)
  local a = l[1]
  if a and a.from <= 25 and not (l.ride and l.ride < a.from + 1) then return a.up and "Up the stairs" or "Down the stairs", a end
end
