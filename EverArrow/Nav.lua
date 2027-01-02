-- EverArrow pathing (from Questicus): a less obstructed way to the target than a straight line.
-- Addons can't read the game's terrain, so Questicus builds its own walk map: every spot where an
-- NPC, a mob or an object stands (ForeverDB spawns) is ground you can stand on, and so is every
-- place you have walked (recorded as you play). A* over that grid prefers known ground and goes
-- around the empty gaps (water, cliffs, walls) where a straight line would run into them.
-- (EverArrow's own copy of Questicus' Nav.lua, kept as it is: inside this file `Q` is EverArrow, and what it
-- learns goes to EverArrowCollect. It never calls into Questicus.)
local Q = EverArrow
local L = Q.L
local D = Q.Data
local N = {}
Q.Nav = N

local CELL = 40                 -- yards per grid cell
local UNKNOWN_COST = 2.2        -- crossing ground nobody has stood on costs this much more
local WALKED_COST = 0.7         -- ground YOU walked (EverArrowCollect.trail) costs less than ground only known
                                -- from spawns: routes follow your own roads, gates and ramps, and keep
                                -- learning as you play
local MAX_EXPAND = 7000
local MARGIN = 30               -- cells around start / goal the search may use
local OFF = 100000
local FAR = 2500                -- yards: no path search further than this
-- ForeverDB zone borders (Data.lua D:ZoneAt): ground nobody stood on is likelier a wall where it's a
-- zone's edge, and open sea / off the map where it's in no zone at all
local VOID_COST = 2.6           -- unknown ground in no zone costs this much more again
local BORDER_COST = 2.0         -- stepping over a zone border onto ground nobody stood on
local OTHER_ZONE = 1.3          -- unknown ground in a third zone (start and goal share one)

local walk = {}                 -- [instance] = { [cellKey] = true }
local built = {}                -- [instance] = true / [ "m" .. uiMap ] = true

local function cellOf(x, y) return math.floor(x / CELL), math.floor(y / CELL) end
local function keyOf(cx, cy) return (cx + OFF) * 1000000 + (cy + OFF) end

local function mark(inst, x, y)
  local w = walk[inst]
  if not w then w = {}; walk[inst] = w end
  local cx, cy = cellOf(x, y)
  for dx = -1, 1 do                 -- a spawn means the ground around it is walkable too
    for dy = -1, 1 do w[keyOf(cx + dx, cy + dy)] = true end
  end
end

-- world-coordinate spawns of a continent (ForeverDB spw), once per continent
local function buildInstance(inst)
  if built[inst] then return end
  local db = D.db
  local seen = 0
  for _, groups in pairs(db.spw or {}) do
    seen = seen + 1
    if seen % 25 == 0 then N.tick() end
    for _, g in ipairs(groups) do
      if g[1] == inst then
        for j = 2, #g - 1, 2 do mark(inst, g[j], g[j + 1]) end
      end
    end
  end
  -- places you walked before (recorded by Collect.lua)
  local tr = EverArrowCollect and EverArrowCollect.trail and EverArrowCollect.trail[inst]
  if tr then
    local w = walk[inst] or {}
    walk[inst] = w
    for k in pairs(tr) do w[k] = true end
  end
  built[inst] = true
end

-- map-only spawns (WoW Forever's new zones) of the map you are on
local spmIndex
local function buildMap(map)
  if not map or built["m" .. map] then return end
  built["m" .. map] = true
  if not spmIndex then
    spmIndex = {}
    for key, maps in pairs(D.db.spm or {}) do
      for m in pairs(maps) do
        local t = spmIndex[m]
        if not t then t = {}; spmIndex[m] = t end
        t[#t + 1] = key
      end
    end
  end
  for _, key in ipairs(spmIndex[map] or {}) do
    local pts = D.db.spm[key][map]
    for j = 1, #pts - 1, 2 do
      local inst, x, y = D:WorldPos(map, pts[j] / 1000, pts[j + 1] / 1000)
      if inst then mark(inst, x, y) end
    end
  end
end

function N:Prepare(pos)
  if not (pos and D:Ready()) then return end
  buildInstance(pos.i)
  local map = pos.m or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
  buildMap(map)
end

-- zone of a pathing cell (its centre), remembered per continent
local zcell, zcellN = {}, 0
local function zoneOfCell(inst, k, cx, cy)
  local t = zcell[inst]
  if not t then t = {}; zcell[inst] = t end
  local z = t[k]
  if z == nil then
    z = D:ZoneAt(inst, (cx + 0.5) * CELL, (cy + 0.5) * CELL) or false
    if zcellN >= 80000 then wipe(zcell); zcellN = 0; t = {}; zcell[inst] = t end
    t[k] = z
    zcellN = zcellN + 1
  end
  return z
end
N.ZoneOfCell = zoneOfCell

-- where you walk from one zone into the next is a pass through its border: remembered for the pathing
-- and the route's travel times (EverArrowCollect.zcross, sent to ForeverDB with the recordings)
local lastZ
local CROSS_KEEP = 12
local function noteCrossing(pos)
  local z = D:ZoneAt(pos.i, pos.x, pos.y)
  if not z or z == 0 then return end
  local l = lastZ
  lastZ = { i = pos.i, x = pos.x, y = pos.y, z = z }
  if not l or l.i ~= pos.i or l.z == z or D.Dist(l, pos) > 90 then return end
  if not EverArrowCollect or Q.db.collect == false then return end
  local zc = EverArrowCollect.zcross or {}
  EverArrowCollect.zcross = zc
  local ci = zc[pos.i] or {}
  zc[pos.i] = ci
  local k = D.ZonePair(l.z, z)
  local list = ci[k] or {}
  ci[k] = list
  local mx, my = math.floor((l.x + pos.x) / 2 + 0.5), math.floor((l.y + pos.y) / 2 + 0.5)
  for j = 1, #list - 1, 2 do
    if (list[j] - mx) ^ 2 + (list[j + 1] - my) ^ 2 < 40 * 40 then return end   -- (known already)
  end
  if #list < CROSS_KEEP * 2 then
    list[#list + 1] = mx; list[#list + 1] = my
    if D.CrossingsChanged then D:CrossingsChanged() end
  end
end

-- note a place you walked (called by Collect.lua every couple of seconds)
function N:Walked(pos)
  if not pos then return end
  -- along a path set by hand: nothing recorded (it's settled)
  if N.NearFixed(pos) then return end
  pcall(noteCrossing, pos)
  local cx, cy = cellOf(pos.x, pos.y)
  local k = keyOf(cx, cy)
  local w = walk[pos.i]
  if w then w[k] = true end
  return k
end

-- ------------------------------------------------------------------ A*
local function heapPush(h, node, f)
  h[#h + 1] = { node, f }
  local i = #h
  while i > 1 do
    local p = math.floor(i / 2)
    if h[p][2] <= h[i][2] then break end
    h[p], h[i] = h[i], h[p]
    i = p
  end
end
local function heapPop(h)
  local top = h[1]
  local last = table.remove(h)
  if #h > 0 then
    h[1] = last
    local i = 1
    while true do
      local l, r, s = i * 2, i * 2 + 1, i
      if h[l] and h[l][2] < h[s][2] then s = l end
      if h[r] and h[r][2] < h[s][2] then s = r end
      if s == i then break end
      h[s], h[i] = h[i], h[s]
      i = s
    end
  end
  return top and top[1]
end

-- spots where the line failed before (Paths.lua): cost more, and a straight line through them isn't clear
local curInst
local function avoidCost(k) return (Q.Paths and curInst) and Q.Paths.Avoid(curInst, k) or 1 end
-- ------------------------------------------------------------------ walls (drawn by hand)
-- Lines nobody can walk through (a cliff edge, a fence, a canyon wall), drawn with the author's dev
-- tools: EverArrowCollect.walls[continent][id] = { n = { x, y, ... }, t } (or { del = true } once removed),
-- and ForeverDB's walls (everyone's). The path search never steps across one; a straight line that
-- crosses one goes round its nearer end.
local wallSegs, wallVer = {}, 0          -- [continent] = { buckets [bx..":"..by] = { {ax, ay, bx, by}, ... } }
local WB = 200
-- (a wall-grid cell's key: a number - a "x:y" string made on every look-up was the biggest heap of garbage on a walk)
local function wk(bx, by) return (bx + 10000) * 100000 + (by + 10000) end
function N.WallsChanged() wallVer = wallVer + 1; wipe(wallSegs); N:Forget() end
-- Floors (Floors.lua): a wall with no floor is a bottom-floor wall - it counts unless you are on an upper
-- floor of the place it stands in; wl.f = "<area>:<floor>" puts it on one floor of a place; wl.f = "*" is
-- a uniwall: never crossed, whatever floor you are on. all = true: every wall (the editors).
-- Walls drawn before the walking map (it came with December 10th) are gone: flat lines without a height, so one round the
-- Cleft of Shadow also shut the bridge over it - 599 yd round the Drag instead of 278 over the bridge (user 2026-12-23:
-- "trying to take me the long way aroun and up the spiral when I can just go straight ... across the connecting bridge";
-- "we can remove all of my manual wall I've place as we don't need them anymore"). The walking map knows the real walls,
-- doors and floors. One drawn or moved since then counts. (Share.lua takes them out of the recordings, ForeverDB with it.)
local WALKMAP = 1796860800
function N.OldWall(id, wl)
  local t = tonumber(wl.t) or 0
  if t == 0 then t = (tonumber(tostring(id):match("^w(%d+)$")) or 0) / 1000 end      -- (ForeverDB's copies: the id is when)
  return t > 0 and t < WALKMAP
end
local function wallList(i, all)
  local out = {}
  local function add(t, own)
    for id, wl in pairs(type(t) == "table" and t or {}) do
      if type(wl) == "table" and wl.n and not wl.del and #wl.n >= 4 and (all or not N.WallCounts or N.WallCounts(wl, i)) and not N.OldWall(id, wl) then
        if own or not (out[id]) then out[id] = wl end
      end
    end
  end
  add(D.db and D.db.walls and D.db.walls[i], false)
  local own = EverArrowCollect and type(EverArrowCollect.walls) == "table" and EverArrowCollect.walls[i]
  -- (yours stands for ForeverDB's copy of it: removed by you, or put on a floor where it doesn't count here, it's gone)
  for id, wl in pairs(type(own) == "table" and own or {}) do if type(wl) == "table" and (wl.del or (wl.n and #wl.n >= 4)) then out[id] = nil end end
  add(own, true)
  return out
end
N.WallList = function(i) return wallList(i) end
N.WallListAll = function(i) return wallList(i, true) end
-- the author's dev tools: save / remove a wall (sent to ForeverDB with the recordings)
function N.SetWall(i, id, pts, floor)
  EverArrowCollect.walls = type(EverArrowCollect.walls) == "table" and EverArrowCollect.walls or {}
  local ci = EverArrowCollect.walls[i] or {}
  EverArrowCollect.walls[i] = ci
  if pts and #pts >= 2 then
    local n = {}
    for _, p in ipairs(pts) do n[#n + 1] = math.floor(p[1] + 0.5); n[#n + 1] = math.floor(p[2] + 0.5) end
    -- (floor = "<area>:<n>" puts it on that floor, "*" makes it a uniwall, false = a bottom-floor wall
    -- again, nil keeps what it had)
    local f = floor
    if f == nil then
      local had = ci[id] or (D.db and D.db.walls and D.db.walls[i] and D.db.walls[i][id])
      f = type(had) == "table" and had.f or nil
    end
    ci[id] = { n = n, t = time and time() or 0, f = f or nil }
  else
    ci[id] = { del = true, t = time and time() or 0 }
  end
  if Q.Floors and Q.Floors.Changed then Q.Floors.Changed() end
  N.WallsChanged()
end
-- put a wall that exists on a floor / make it a uniwall ("*") / back to the bottom floor (false)
function N.SetWallFloor(i, id, floor)
  local wl = wallList(i, true)[id]
  if not wl then return false end
  local pts = {}
  for j = 1, #wl.n - 1, 2 do pts[#pts + 1] = { wl.n[j], wl.n[j + 1] } end
  N.SetWall(i, id, pts, floor or false)
  return true
end
local WALL_PAD = 3              -- yards past each end of a wall piece that still count as wall
local function segsOf(i)
  local s = wallSegs[i]
  if s then return s end
  s = {}
  wallSegs[i] = s
  for _, wl in pairs(wallList(i)) do
    local n = wl.n
    for j = 1, #n - 3, 2 do
      -- (each piece a little longer at both ends: a way can't slip past a wall's end or a joint by a hair)
      local ax, ay, bx2, by2 = n[j], n[j + 1], n[j + 2], n[j + 3]
      local l = math.sqrt((bx2 - ax) ^ 2 + (by2 - ay) ^ 2)
      local seg
      if l > 0 then
        local ux, uy = (bx2 - ax) / l * WALL_PAD, (by2 - ay) / l * WALL_PAD
        seg = { ax - ux, ay - uy, bx2 + ux, by2 + uy }
      else
        seg = { ax, ay, bx2, by2 }
      end
      local x0, x1 = math.floor(math.min(seg[1], seg[3]) / WB), math.floor(math.max(seg[1], seg[3]) / WB)
      local y0, y1 = math.floor(math.min(seg[2], seg[4]) / WB), math.floor(math.max(seg[2], seg[4]) / WB)
      for bx = x0, x1 do
        for by = y0, y1 do
          local k = wk(bx, by)
          s[k] = s[k] or {}
          table.insert(s[k], seg)
        end
      end
    end
  end
  return s
end
local function cross(ax, ay, bx, by, cx, cy, dx, dy)
  local function o(px, py, qx, qy, rx, ry) return (qx - px) * (ry - py) - (qy - py) * (rx - px) end
  local d1, d2 = o(cx, cy, dx, dy, ax, ay), o(cx, cy, dx, dy, bx, by)
  local d3, d4 = o(ax, ay, bx, by, cx, cy), o(ax, ay, bx, by, dx, dy)
  return ((d1 > 0) ~= (d2 > 0)) and ((d3 > 0) ~= (d4 > 0))
end
-- does the line a-b go through a wall? (returns the wall segment)
local function hitsWall(i, ax, ay, bx, by)
  local s = segsOf(i)
  if not next(s) then return nil end
  local x0, x1 = math.floor(math.min(ax, bx) / WB), math.floor(math.max(ax, bx) / WB)
  local y0, y1 = math.floor(math.min(ay, by) / WB), math.floor(math.max(ay, by) / WB)
  if (x1 - x0 + 1) * (y1 - y0 + 1) > 400 then
    for _, list in pairs(s) do
      for _, g in ipairs(list) do if cross(ax, ay, bx, by, g[1], g[2], g[3], g[4]) then return g end end
    end
    return nil
  end
  for bxx = x0, x1 do
    for byy = y0, y1 do
      local cell = s[wk(bxx, byy)]
      if cell then
        for _, g in ipairs(cell) do
          if cross(ax, ay, bx, by, g[1], g[2], g[3], g[4]) then return g end
        end
      end
    end
  end
end
N.HitsWall = hitsWall
-- a way between hand-drawn walls that keeps to the middle of the passages: a fine grid (5 yards) round
-- you and the target, the walls drawn into it, every square's distance to the nearest wall worked out,
-- and a search that pays extra for squares close to a wall - so in a corridor the way runs down the
-- middle instead of bouncing from one wall's corner to the other's.
local FG_MAX = 420              -- squares a side at most (the square size grows past that)
local FG_NEAR = 5               -- squares: closer than this to a wall costs extra
-- pcall that a background search can still pause inside (the game's Lua can't pause across a pcall,
-- so in the background it's a plain call - the background job itself catches errors)
local function softcall(f, ...)
  local co, isMain = coroutine.running()
  if co and not isMain then return true, f(...) end
  return pcall(f, ...)
end
N.softcall = softcall
-- in the background: pause once this frame's few ms are used up
local sliceT0
local function tick()
  local co, isMain = coroutine.running()
  if not co or isMain or not debugprofilestop then return end
  local now = debugprofilestop()
  if not sliceT0 then sliceT0 = now; return end
  if now - sliceT0 > (N.sliceMs or 3) then coroutine.yield(); sliceT0 = debugprofilestop() end
end
N.tick = tick
function N.SliceStart() sliceT0 = debugprofilestop and debugprofilestop() end
-- any hand-drawn wall within the box?
function N.WallsNear(i, x0, x1, y0, y1)
  local segs = segsOf(i)
  if not next(segs) then return false end
  for bxx = math.floor(x0 / WB), math.floor(x1 / WB) do
    for byy = math.floor(y0 / WB), math.floor(y1 / WB) do
      if segs[wk(bxx, byy)] then return true end
    end
  end
  return false
end
function N.WallGrid(from, to)
  local i = from.i
  local margin = 160
  local x0, x1 = math.min(from.x, to.x) - margin, math.max(from.x, to.x) + margin
  local y0, y1 = math.min(from.y, to.y) - margin, math.max(from.y, to.y) + margin
  -- (no wall anywhere near: nothing to do)
  local segs, any = segsOf(i), false
  for bxx = math.floor(x0 / WB), math.floor(x1 / WB) do
    for byy = math.floor(y0 / WB), math.floor(y1 / WB) do
      if segs[wk(bxx, byy)] then any = true; break end
    end
    if any then break end
  end
  if not any then return nil end
  local co, isMain = coroutine.running()
  local sliced = co and not isMain
  local function pause() if sliced then coroutine.yield() end end
  local c = math.max(5, math.max(x1 - x0, y1 - y0) / FG_MAX)
  local W, H = math.floor((x1 - x0) / c) + 1, math.floor((y1 - y0) / c) + 1
  local function idx(cx, cy) return cy * W + cx end
  local block = {}
  -- the walls into the grid (each piece walked in half-square steps)
  for _, wl in pairs(wallList(i)) do
    local n = wl.n
    for j = 1, #n - 3, 2 do
      local ax, ay, bx, by = n[j], n[j + 1], n[j + 2], n[j + 3]
      if not ((ax < x0 and bx < x0) or (ax > x1 and bx > x1) or (ay < y0 and by < y0) or (ay > y1 and by > y1)) then
        local l = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        local steps = math.max(1, math.ceil(l / (c * 0.5)))
        tick()
        for k = 0, steps do
          local px, py = ax + (bx - ax) * k / steps, ay + (by - ay) * k / steps
          local cx, cy = math.floor((px - x0) / c), math.floor((py - y0) / c)
          if cx >= 0 and cx < W and cy >= 0 and cy < H then block[idx(cx, cy)] = true end
        end
      end
    end
  end
  if not next(block) then return nil end
  pause()
  -- distance (in squares) to the nearest wall square, up to FG_NEAR
  local near, q, head = {}, {}, 1
  for k in pairs(block) do near[k] = 0; q[#q + 1] = k end
  while head <= #q do
    local k = q[head]; head = head + 1
    if head % 3000 == 0 then pause() end
    local d = near[k]
    if d < FG_NEAR then
      local cx, cy = k % W, math.floor(k / W)
      for dx = -1, 1 do
        for dy = -1, 1 do
          local nx, ny = cx + dx, cy + dy
          if nx >= 0 and nx < W and ny >= 0 and ny < H then
            local nk = idx(nx, ny)
            if near[nk] == nil then near[nk] = d + 1; q[#q + 1] = nk end
          end
        end
      end
    end
  end
  local sx, sy = math.floor((from.x - x0) / c), math.floor((from.y - y0) / c)
  local gx, gy = math.floor((to.x - x0) / c), math.floor((to.y - y0) / c)
  local start, goal = idx(sx, sy), idx(gx, gy)
  block[start], block[goal] = nil, nil
  local g, came, open = { [start] = 0 }, {}, {}
  heapPush(open, start, 0)
  local found, expanded = false, 0
  pause()
  local t0 = sliced and debugprofilestop and debugprofilestop()
  while #open > 0 and expanded < (sliced and 80000 or 20000) do
    local cur = heapPop(open)
    if cur == goal then found = true; break end
    expanded = expanded + 1
    -- (worked out in the background: a few ms a frame, never a stutter)
    if sliced and expanded % 200 == 0 and (not t0 or debugprofilestop() - t0 > 3) then
      coroutine.yield()
      t0 = debugprofilestop and debugprofilestop()
    end
    local cx, cy = cur % W, math.floor(cur / W)
    local gc = g[cur]
    for dx = -1, 1 do
      for dy = -1, 1 do
        if dx ~= 0 or dy ~= 0 then
          local nx, ny = cx + dx, cy + dy
          if nx >= 0 and nx < W and ny >= 0 and ny < H then
            local nk = idx(nx, ny)
            -- (no squeezing diagonally between two wall squares)
            if not block[nk] and not (dx ~= 0 and dy ~= 0 and block[idx(cx + dx, cy)] and block[idx(cx, cy + dy)]) then
              local d = near[nk]
              local pen = d and (FG_NEAR + 1 - d) * 0.6 or 0
              local ng = gc + ((dx ~= 0 and dy ~= 0) and 1.414 or 1) * (1 + pen)
              if not g[nk] or ng < g[nk] then
                g[nk] = ng
                came[nk] = cur
                heapPush(open, nk, ng + math.sqrt((nx - gx) ^ 2 + (ny - gy) ^ 2))
              end
            end
          end
        end
      end
    end
  end
  if not found then return nil end
  local cells = {}
  local k = goal
  while k do
    table.insert(cells, 1, { i = i, x = x0 + (k % W + 0.5) * c, y = y0 + (math.floor(k / W) + 0.5) * c })
    k = came[k]
  end
  cells[1] = { i = i, x = from.x, y = from.y }
  cells[#cells] = to
  -- fewer points, same shape (within a couple of yards, never over a wall)
  local out = {}
  local function simp(a, b)
    tick()
    local A, B = cells[a], cells[b]
    local dx, dy = B.x - A.x, B.y - A.y
    local l2 = dx * dx + dy * dy
    local best, bi = 0, nil
    for m = a + 1, b - 1 do
      local P = cells[m]
      local t = l2 > 0 and math.max(0, math.min(1, ((P.x - A.x) * dx + (P.y - A.y) * dy) / l2)) or 0
      local d = (P.x - A.x - dx * t) ^ 2 + (P.y - A.y - dy * t) ^ 2
      if d > best then best, bi = d, m end
    end
    if bi and (best > (c * 0.6) ^ 2 or hitsWall(i, A.x, A.y, B.x, B.y)) then
      simp(a, bi); simp(bi, b)
    else
      out[#out + 1] = B
    end
  end
  simp(1, #cells)
  out.fine = true                 -- (already the shape to draw: the map's smoothing only rounds it)
  return out
end

-- the fine wall search: only inside a background route search (N.Background) - on the spot it's too slow
-- for a frame. (N.syncWalls: tests, all at once.)
local wgDone = {}
function N.WallGridFor(from, to)
  local co, isMain = coroutine.running()
  if (co and not isMain) or N.syncWalls then return N.WallGrid(from, to) end
  return nil
end
-- round a wall: the end of the whole wall line nearer the way (a little past it)
local function roundWall(i, from, to)
  local best, bd
  for _, wl in pairs(wallList(i)) do
    local n = wl.n
    local hit
    for j = 1, #n - 3, 2 do
      if cross(from.x, from.y, to.x, to.y, n[j], n[j + 1], n[j + 2], n[j + 3]) then hit = true; break end
    end
    if hit then
      for _, e in ipairs({ { n[1], n[2], n[3], n[4] }, { n[#n - 1], n[#n], n[#n - 3], n[#n - 2] } }) do
        local ex, ey, px, py = e[1], e[2], e[3], e[4]
        local dx, dy = ex - px, ey - py
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0 then ex, ey = ex + dx / len * 15, ey + dy / len * 15 end
        local d = math.sqrt((from.x - ex) ^ 2 + (from.y - ey) ^ 2) + math.sqrt((to.x - ex) ^ 2 + (to.y - ey) ^ 2)
        if not bd or d < bd then best, bd = { i = i, x = ex, y = ey }, d end
      end
    end
  end
  return best
end

local function lineClear(w, ax, ay, bx, by)
  if curInst and hitsWall(curInst, ax, ay, bx, by) then return false end
  local dx, dy = bx - ax, by - ay
  local steps = math.max(1, math.floor(math.sqrt(dx * dx + dy * dy) / (CELL * 0.5)))
  for s = 1, steps - 1 do
    local cx, cy = cellOf(ax + dx * s / steps, ay + dy * s / steps)
    local k = keyOf(cx, cy)
    if not w[k] or avoidCost(k) > 1 then return false end
  end
  return true
end

-- list of waypoints {i, x, y} from `from` to `to` (the last one is `to`)
-- ---------------------------------------------------------------- the navmesh (ForeverDB_Nav, NavMesh.lua)
-- Where ForeverDB_Nav has the continent, walking paths come from it: round buildings, rocks, cliffs and water,
-- up stairs and ramps, through doors - the real world, not the walk map's guess. Hand-drawn walls still win
-- (a crossing over one isn't used). Roads: Q.db.roads "always" (prefer roads), "never", or "ask" (default) -
-- a walk of ROAD_ASK yd or more where the road way is clearly more road and not much longer asks once per target.
-- (The same setting, words and rules as EyeKneed: claude/forever-db-nav-notice-2026-12-09.md.)
N.ROAD_ASK = 700
local roadChoice = {}            -- [target key] = true (roads) / false (shortest) - answers to the question
local roadAsked = {}
function N.RoadsChanged() wipe(roadChoice); wipe(roadAsked); N.ForgetRoutes() end
local function wantRoads(key)
  local set = Q.db and Q.db.roads or "ask"
  if set == "always" then return true end
  if set == "never" then return false end
  return roadChoice[key] == true
end
N.WantRoads = wantRoads
-- the other side's towns (Danger.lua): round them or not - Q.db.towns "avoid", "ask" (default: asked where one is on the way) or "never".
-- An answer counts for the place it was given for, and what lies round it: quest mobs' targets go from one to the next
-- (user 2027-01-02: "this path going through <location name> would you like to go around it?")
local townSaid = {}                                -- { i, x, y, round }
N.TOWN_SPOT = 300
function N.TownsChanged() wipe(townSaid); N.ForgetRoutes() end
function N.KeyOf(to) return (to.i or 0) * 1e8 + math.floor(to.x / 10) * 1e4 + math.floor(to.y / 10) end
function N.SetRound(to, round)
  for k = #townSaid, 1, -1 do if townSaid[k].i == to.i and D.Dist(townSaid[k], to) < N.TOWN_SPOT then table.remove(townSaid, k) end end
  table.insert(townSaid, 1, { i = to.i, x = to.x, y = to.y, round = round })
  townSaid[21] = nil
  N.ForgetRoutes()
end
function N.Round(to)
  for _, s in ipairs(townSaid) do if s.i == to.i and D.Dist(s, to) < N.TOWN_SPOT then return s.round end end
  return (Q.db and Q.db.towns) == "avoid"
end
local roundFails = {}
-- (a long search that found nothing - tens of thousands of steps - isn't tried again for the same place
-- from about the same spot for a minute: the old way is used meanwhile)
local meshFails = {}
-- round: nil = as set or answered; true / false = asked for
local meshPath
function meshPath(from, to, roads, round)
  local Mh = Q.Mesh
  if not (Mh and Mh.Has and Mh.Has(from.i)) then return nil end
  local inst = from.i
  if round == nil then round = N.Round(to) end
  local zone = round and Q.Danger and Q.Danger.Zone(inst, to) or nil
  local fk = inst .. ":" .. math.floor(to.x / 10) .. ":" .. math.floor(to.y / 10) .. ":" .. tostring(roads) .. ":" .. tostring(from.fz) .. ":" .. tostring(to.fz) .. ":" .. tostring(from.z and math.floor(from.z / 10)) .. (zone and ":r" or "")
  local now = GetTime and GetTime() or 0
  -- (no way found round a town - a search given up: the way that doesn't mind it, and for a minute not tried again)
  if zone and roundFails[fk] and now - roundFails[fk] < 60 then return meshPath(from, to, roads, false) end
  local fl = meshFails[fk]
  if fl and now - fl.t < 60 and D.Dist(from, fl.from) < (fl.here and 5 or 300) then N.last = { t = now, src = "mesh failed a moment ago" } return nil end
  -- (the ends' heights when known: a caller's z, else a map that is under the ground - Undercity - so the
  -- way goes down its lifts instead of to the ground above it)
  -- (you down below, and a place with no height over the same city - most of them: Questicus' and the
  -- like give none - is taken to be down there with you; only one outside it is up on the ground)
  local under = Mh.UnderArea and function(q) return Mh.UnderArea(inst, q.x, q.y) end or function() return nil end
  local spawnZ = function() return Mh.TargetSpawnZ and Mh.TargetSpawnZ(to) or nil end
  -- you: a height given, or "down below" (on the Undercity's map: every floor of that level counts)
  local az = from.z or from.fz
  local aLoose = from.z == nil and from.fz ~= nil
  -- the target: a height given; else its spawn's own (ForeverDB spwz: the census officer's -55); else
  -- "down below" (its map is Undercity's, or you're down there and it lies under the city: any floor there)
  local bz, bLoose = to.z, false
  if not bz then
    local sz = spawnZ()
    if sz and (to.fz or (az and under(to))) then bz = sz
    elseif to.fz then bz, bLoose = to.fz, true
    elseif az and under(to) then bz, bLoose = az, true end
    -- (only a guess: with no floor down there at that spot it is up on the ground, and a lift goes there)
    if bLoose and bz < -20 and Mh.OnlyUp and Mh.OnlyUp(inst, to.x, to.y) then bz, bLoose = nil, false end
  end
  local LOW = -20                -- (below this: the level under the ground)
  -- (your level not known over the city - neither down below nor surely up top: taken to be the target's, any floor of it;
  -- no lift, no "up on the ground" - that sent a loop through the lifts for a trainer 31 yd away)
  if not az and bz and bz < LOW and not from.top and under(from) then az, aLoose = bz, true end
  -- (what the last search was given - /everarrow route shows it)
  local aLow, bLow = az and az < LOW, bz and bz < LOW
  -- (up top over the city - off a lift, its shaft under you - the way starts on the ground up there, never on the
  -- floors below: a search from the lift's stop went back down through the city - "pointing backwards")
  local topAbove = (from.top and not from.z) and LOW or nil
  -- (standing on a lift's car up top - just off the ride: the way starts on its top landing - the floors over the
  -- shaft, a roof, are nearer than the landing and a way from there went round and on to another lift)
  local Ac
  if from.Ac and #from.Ac > 0 then
    -- (your floor followed as you walked: the way starts on exactly the polygons you are on)
    Ac, topAbove = from.Ac, nil
  elseif from.top and not from.z and Mh.Lifts and Mh.Landing then
    for _, l in ipairs(Mh.Lifts()) do
      if l.i == inst and ((l.top.x - from.x) ^ 2 + (l.top.y - from.y) ^ 2) < 16 then
        Ac = Mh.Landing(inst, l.top.x, l.top.y, l.top.z, 15, 8)
        if Ac then az, aLoose, topAbove = l.top.z, false, nil end
        break
      end
    end
  end
  -- (what the last search was given - /everarrow route shows it)
  N.last = { t = now, from = { x = from.x, y = from.y, fz = from.fz, z = from.z }, to = { x = to.x, y = to.y, fz = to.fz, z = to.z },
    az = az, bz = bz, aLoose = aLoose, bLoose = bLoose, followed = from.Ac and #from.Ac or nil, src = "mesh" }
  -- (hand-drawn walls are flat lines from before the walking map: with floors over floors one drawn for the level above
  -- shut the only ramp down to Ragefire Chasm, and the old grid then led straight through the rock - user 2026-12-20:
  -- "Still trying to take me through this wall instead of around and down inside that area". The walking map knows the
  -- real walls: a drawn one turns the way, but when it leaves no way at all, the walking map's own is taken)
  local walled = false
  local o = {
    az = az, bz = bz, aLoose = aLoose, bLoose = bLoose, Ac = Ac,
    -- (somebody whose height isn't known: not another's who has his spot on some floor there)
    noSpawn = not bz and to.who ~= nil or nil,
    -- (one end below, the other not: that one is on the ground above, not on the level below)
    aAbove = (bLow and not az) and bz + 25 or topAbove,
    bAbove = (aLow and not bz) and az + 25 or nil,
    roads = roads, zone = zone,
    wall = function(ax, ay, bx, by)
      if hitsWall(inst, ax, ay, bx, by) == nil then return false end
      walled = true
      return true
    end,
    tick = tick,
  }
  local p, len, share = Mh.Path(inst, from.x, from.y, to.x, to.y, o)
  local through = false
  if not p and walled then
    -- (a drawn wall costs 300 yd now, instead of being shut: only the one in the way is gone past, the rest still turn it)
    o.wallCost = 300
    p, len, share = Mh.Path(inst, from.x, from.y, to.x, to.y, o)
    through = p ~= nil
    if N.last then N.last.src = through and "mesh (past drawn walls)" or N.last.src end
  end
  if not p and zone then
    -- (remembered only when the plain way is found from here: else it's the spot you stand on - a rock - and a step on the round one is there again)
    local p2, len2, share2 = meshPath(from, to, roads, false)
    if p2 then roundFails[fk] = GetTime and GetTime() or 0 end
    return p2, len2, share2
  end
  if N.last then N.last.found, N.last.len = p and #p or 0, len end
  if not p then
    -- (no way because of the very spot you stood on - a rock, a roof, the edge of a cliff: only that spot is remembered. It
    -- shut the walking map for a minute and 300 yards round it: one straight line through the hill above Dire Maul's back
    -- door, B-12. A target nobody can walk to stays remembered: looking for a way there takes the longest)
    meshFails[fk] = { t = GetTime and GetTime() or 0, from = { i = from.i, x = from.x, y = from.y }, here = Mh.badStart or nil }
    return nil
  end
  local px, py = from.x, from.y
  for _, q in ipairs(p) do
    q.i = inst
    -- (also where pulling the way straight took a corner over a drawn wall: it held you at that corner)
    if hitsWall(inst, px, py, q.x, q.y) then q.pastWall = true end
    px, py = q.x, q.y
  end
  p.round = zone ~= nil or nil
  return p, len, share
end
N.MeshPath = meshPath
-- the question: a small window of its own (Roads / Shortest way)
local askFrame
local function askRoads(text, onYes, onNo)
  local T = Q.T
  if not (T and T.Button and T.Text and CreateFrame) then return end
  -- (user 2026-12-28: "when asking for shorest/safest(walking paths) make sure that menu is using the right look": it was still the old window)
  if Q.Card then
    if not askFrame then
      askFrame = Q.Card("EverArrowRoadsAsk", 400)
      askFrame:SetFrameStrata("FULLSCREEN_DIALOG")
      askFrame:SetPoint("CENTER", 0, 160)
      if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowRoadsAsk") end
      Q.Panel.Kit.Use()
    end
    local f = askFrame
    local head, rest = text:match("^(.-)%.?\n(.*)$")
    -- (user 2026-12-30: "offer a checkbox to remember my choice": ticked, the answer is the setting from now on, and nothing is asked any more)
    local function answer(set, fn)
      return function()
        local keep = f.check and f.check.on
        f:Hide()
        if keep and Q.db then
          Q.db.roads = set; N.RoadsChanged()
          if Q.Settings and Q.Settings.IsOpen() then Q.Settings.Refresh() end
        end
        fn()
      end
    end
    f.Set({ head = head or "Stick to the roads?", text = rest or text, check = "Remember my choice",
      rows = { { { "Roads", answer("always", onYes), true }, { "Shortest way", answer("never", onNo) } } }, foot = "You can change it in Settings > Getting there." })
    f.yes, f.no = f.b[1], f.b[2]
    f.key = nil
    f:Show()
    return
  end
  if not askFrame then
    local f
    if T.Window then
      f = T.Window("EverArrowRoadsAsk", 340, 132, "Stick to the roads?", nil)
    else
      f = CreateFrame("Frame", "EverArrowRoadsAsk", UIParent)
      f:SetSize(340, 120)
      if T.Panel then T.Panel(f) end
    end
    f:ClearAllPoints()
    f:SetPoint("CENTER", 0, 160)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowRoadsAsk") end
    f.text = T.Text(f, 12, T.c and T.c.text)
    f.text:SetPoint("TOPLEFT", 16, T.Window and -36 or -14)
    f.text:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    if f.text.SetWordWrap then f.text:SetWordWrap(true) end
    f.text:SetJustifyH("CENTER")
    f.no = T.Button(f, "Shortest way", 120, 22)
    f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 12)
    f.no:SetScript("OnClick", function() f:Hide(); if f.noFn then f.noFn() end end)
    f.yes = T.Button(f, "Roads", 120, 22)
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 12)
    f.yes:SetScript("OnClick", function() f:Hide(); if f.yesFn then f.yesFn() end end)
    askFrame = f
  end
  askFrame.text:SetText(text)
  askFrame.yesFn, askFrame.noFn = onYes, onNo
  askFrame.key = nil
  askFrame:Show()
end
-- taking a flight path with the question open: it goes away unanswered (asked again once you're down, if still far)
local function flightTaken()
  if askFrame and askFrame:IsShown() then
    askFrame:Hide()
    if askFrame.key then roadAsked[askFrame.key] = nil; N.ForgetRoutes() end
  end
end
for _, ev in ipairs({ "PLAYER_CONTROL_LOST", "TAXIMAP_CLOSED" }) do
  Q:On(ev, function() if Q.OnTaxi and Q.OnTaxi() then flightTaken() else Q.After(1, function() if Q.OnTaxi and Q.OnTaxi() then flightTaken() end end) end end)
end
N.AskRoadsWindow = function() return askFrame end
-- the question for a long walk (once per target): the road way vs the shortest
-- (never on a flight path or while flying: there's no walk to choose - asked once you're down, if still far)
local function upInTheAir()
  if Q.OnTaxi and Q.OnTaxi() then return true end
  if IsFlying then local ok, f = pcall(IsFlying); if ok and f == true then return true end end
  return false
end
N.UpInTheAir = upInTheAir
function N.AskRoads(key, from, to)
  if (Q.db and Q.db.roads or "ask") ~= "ask" or roadAsked[key] then return end
  if upInTheAir() then return end
  roadAsked[key] = true
  local d = D.Dist(from, to)
  if not d or d < N.ROAD_ASK then return end
  local p1, l1, s1 = meshPath(from, to, false)
  local p2, l2, s2 = meshPath(from, to, true)
  if not (p1 and p2) then return end
  -- (only when it's a real choice: the road way is clearly more road, and not more than 60% longer)
  if s2 < s1 + 0.25 or l2 > l1 * 1.6 then return end
  local extra = l2 - l1
  local secs = extra / 7
  local txt = ("A long walk: about %s.\nStick to the roads? That way is %s longer (about %s), %d%% of it on roads."):format(
    Q.Yards and Q.Yards(l1) or math.floor(l1) .. " yd", Q.Yards and Q.Yards(math.max(0, extra)) or math.floor(extra) .. " yd",
    Q.Time and Q.Time(math.max(0, secs)) or math.floor(secs) .. " s", math.floor(s2 * 100 + 0.5))
  local function ask()
    askRoads(txt, function() roadChoice[key] = true; N.ForgetRoutes() end, function() roadChoice[key] = false end)
    if askFrame then askFrame.key = key end
  end
  -- (the first time: what the question is about, and whether to be asked at all - Intro.lua)
  -- closed without an answer (a fight, a flight): this walk is asked about again, once nothing is in the way
  local function again()
    if Q.InCombat() or upInTheAir() or Q.Intro.Active() or Q.Intro.Tip() then Q.After(2, again) return end
    roadAsked[key] = nil; N.ForgetRoutes()
  end
  if not (Q.Intro and Q.Intro.RoadsTip(ask, function() Q.After(1, again) end)) then ask() end
end

function N:Path(from, to, oneLeg)
  if not from or not to then return nil end
  if from.i ~= to.i then return { to } end
  -- the navmesh first (the whole way: it knows the zones' borders by their ground)
  do
    local key = (to.i or 0) * 1e8 + math.floor(to.x / 10) * 1e4 + math.floor(to.y / 10)
    local ok, p = softcall(meshPath, from, to, wantRoads(key))
    if ok and p then return p end
  end
  N:Prepare(from)
  curInst = from.i
  local w = walk[from.i]
  local dist = D.Dist(from, to)
  -- (further than this a search covers thousands of cells - 50 ms and more - for a way that will be
  -- worked out again long before you get there: a straight line until you're closer)
  -- into another zone: only through the crossings between zones (no straight line over a zone line)
  -- (each leg between crossings is worked out on its own, so it still goes round walls and the like)
  if D.ZoneWalkPath and not oneLeg then
    local cp = D.ZoneWalkPath(from, to)
    if cp then
      local out, at = {}, from
      local stops = {}
      for _, q in ipairs(cp) do
        if D.Dist(from, q) > 12 or #stops > 0 then stops[#stops + 1] = q end
      end
      stops[#stops + 1] = to
      for _, q in ipairs(stops) do
        local ok, leg = softcall(N.Path, N, at, q, true)
        if ok and leg and #leg > 0 then
          for j = 1, #leg - 1 do out[#out + 1] = leg[j] end
        end
        out[#out + 1] = q
        at = q
      end
      return out
    end
  end
  local walled = hitsWall(from.i, from.x, from.y, to.x, to.y)
  local hasWalls = next(segsOf(from.i)) ~= nil
  if dist > FAR then
    -- far, into another zone: through the border's pass people walked (the path is worked out from there)
    local via = D.BorderVia and D:BorderVia(from, to)
    if via and D.Dist(from, via) > 60 then return { via, to } end
    -- a wall in the way: round its nearer end
    local r = walled and roundWall(from.i, from, to)
    if r then return { r, to } end
    return { to }
  end
  if not walled and (not w or dist < CELL * 2 or lineClear(w, from.x, from.y, to.x, to.y)) then return { to } end
  local function grid()
    w = w or {}
    local zones = D:HasBorders(from.i)
    local zgoal = zones and D:ZoneAt(from.i, to.x, to.y)
    local zstart = zones and D:ZoneAt(from.i, from.x, from.y)
    local oneZone = zgoal and zgoal ~= 0 and zgoal == zstart
    local sx, sy = cellOf(from.x, from.y)
    local gx, gy = cellOf(to.x, to.y)
    local minx, maxx = math.min(sx, gx) - MARGIN, math.max(sx, gx) + MARGIN
    local miny, maxy = math.min(sy, gy) - MARGIN, math.max(sy, gy) + MARGIN
    local start, goal = keyOf(sx, sy), keyOf(gx, gy)
    local tr = EverArrowCollect and EverArrowCollect.trail and EverArrowCollect.trail[from.i]
    local g, came, open = { [start] = 0 }, {}, {}
    local cxOf, cyOf = { [start] = sx }, { [start] = sy }
    heapPush(open, start, 0)
    local expanded, found = 0, false
    local co, isMain = coroutine.running()
    local sliced = co and not isMain
    local t0 = sliced and debugprofilestop and debugprofilestop()
    while #open > 0 and expanded < MAX_EXPAND do
      local cur = heapPop(open)
      if cur == goal then found = true; break end
      expanded = expanded + 1
      if sliced and expanded % 100 == 0 and (not t0 or debugprofilestop() - t0 > 3) then
        coroutine.yield()
        t0 = debugprofilestop and debugprofilestop()
      end
      local cx, cy = cxOf[cur], cyOf[cur]
      for dx = -1, 1 do
        for dy = -1, 1 do
          if dx ~= 0 or dy ~= 0 then
            local nx, ny = cx + dx, cy + dy
            if nx >= minx and nx <= maxx and ny >= miny and ny <= maxy then
              local nk = keyOf(nx, ny)
              local step = (dx ~= 0 and dy ~= 0) and 1.414 or 1
              -- (never through a wall drawn by hand)
              if hasWalls and hitsWall(from.i, (cx + 0.5) * CELL, (cy + 0.5) * CELL, (nx + 0.5) * CELL, (ny + 0.5) * CELL) then
                step = math.huge
              end
              if not w[nk] then
                step = step * UNKNOWN_COST
                if zones then
                  local zn = zoneOfCell(from.i, nk, nx, ny)
                  if zn == 0 then step = step * VOID_COST
                  elseif zn then
                    local zc = zoneOfCell(from.i, cur, cx, cy)
                    if zc and zc ~= 0 and zc ~= zn then step = step * BORDER_COST end
                    if oneZone and zn ~= zgoal then step = step * OTHER_ZONE end
                  end
                end
              elseif tr and tr[nk] then step = step * WALKED_COST end
              step = step * avoidCost(nk)
              local ng = g[cur] + step
              if step < math.huge and (not g[nk] or ng < g[nk]) then
                g[nk], came[nk], cxOf[nk], cyOf[nk] = ng, cur, nx, ny
                local hx, hy = gx - nx, gy - ny
                heapPush(open, nk, ng + math.sqrt(hx * hx + hy * hy))
              end
            end
          end
        end
      end
    end
    if not found then return { to } end
    -- cells back to front -> world points (cell centres)
    local cells = {}
    local k = goal
    while k do
      table.insert(cells, 1, { i = from.i, x = (cxOf[k] + 0.5) * CELL, y = (cyOf[k] + 0.5) * CELL })
      k = came[k]
    end
    cells[#cells] = { i = to.i, x = to.x, y = to.y }
    -- string pulling: keep only the corners
    local out, anchor, idx = {}, from, 1
    while idx <= #cells do
      local far = idx
      for j = #cells, idx, -1 do
        tick()
        if lineClear(w, anchor.x, anchor.y, cells[j].x, cells[j].y)
        and not (hasWalls and hitsWall(from.i, anchor.x, anchor.y, cells[j].x, cells[j].y)) then far = j; break end
      end
      out[#out + 1] = cells[far]
      anchor = cells[far]
      idx = far + 1
    end
    return out
  end
  -- hand-drawn walls about: also the shortest way round the walls themselves (through the openings
  -- between them, past their ends) - the grid's 20-yard squares can't see a narrow opening, so its way
  -- can go far round or (corners joined up) over a wall
  if hasWalls then
    -- (a visibility graph was far too slow with many walls - seconds - so only the grid; in
    -- the game it's worked out in the background and used once it's there)
    local vis = N.WallGridFor and N.WallGridFor(from, to)
    local ok, a = softcall(grid)
    a = ok and a or nil
    if vis then
      local function len(list)
        local d, px, py = 0, from.x, from.y
        for _, q in ipairs(list) do d = d + math.sqrt((q.x - px) ^ 2 + (q.y - py) ^ 2); px, py = q.x, q.y end
        return d
      end
      local function crossesWall(list)
        local px, py = from.x, from.y
        for _, q in ipairs(list) do
          if hitsWall(from.i, px, py, q.x, q.y) then return true end
          px, py = q.x, q.y
        end
        return false
      end
      if not a or (#a == 1 and a[1] == to) or crossesWall(a) or len(a) > len(vis) * 1.25 then return vis end
    end
    return a or { to }
  end
  return grid()
end

-- cached paths, one per target (the arrow and the minimap ask for different targets: with a single
-- cached path each one threw the other's away and the whole search ran again, 25 times a second -
-- most of Questicus' lag while guiding). A target is keyed to 10 yards; the path's last point is
-- always the exact target. Recomputed when the target changes, after 8 s, or when you leave the path
local cache, cacheN = {}, 0
function N:Forget() wipe(cache); cacheN = 0; wipe(zcell); zcellN = 0; wipe(meshFails); wipe(roundFails); wipe(wallSegs); wipe(wgDone) end
function N.ForgetRoutes() wipe(cache); cacheN = 0 end
-- route searches in the background, one at a time, a few ms a frame
local bgQueue, bgJob = {}, nil
local parked = {}                            -- (put aside, the last one first)
function N.Background(key, e, from, to)
  if bgJob and bgJob.key == key and bgJob.e == e then return end      -- (one for an entry thrown out meanwhile answers nobody)
  for _, j in ipairs(parked) do if j.key == key and j.e == e then return end end
  bgQueue[key] = { key = key, e = e, from = from, to = to }
end
-- any other long piece of work (the roads question's two searches): fn runs in the background too
-- opts: first = right after the arrow's own way; gone() = true once nobody waits for it any more: dropped, also halfway
function N.BackgroundDo(key, fn, opts)
  if bgJob and bgJob.key == key then return end
  bgQueue[key] = { key = key, fn = fn, first = opts and opts.first, gone = opts and opts.gone }
end
if CreateFrame then
  N.bgFrame = CreateFrame("Frame")
  -- (the arrow's own NOW: the search for the target before kept its place in front, a near one waited 8 s behind it. By its key,
  -- not its table: back to a place you had a moment ago is the search put aside then)
  local function own(j) return j.key ~= nil and j.key == N.leadKey and (not j.e or cache[j.key] == j.e) end
  local function ownWaits()
    for _, j in pairs(bgQueue) do if own(j) then return true end end
    for _, j in ipairs(parked) do if own(j) then return true end end
    return false
  end
  N.bgFrame:SetScript("OnUpdate", function()
    -- (the arrow's own way doesn't wait behind something else's long search - it stood on "Finding the way..." for 14 s: that one is
    -- put aside and goes on after - audit 2026-12-26)
    if bgJob and bgJob.gone and bgJob.gone() then bgJob = nil end
    if bgJob and not own(bgJob) then
      if ownWaits() then
        parked[#parked + 1] = bgJob
        bgJob = nil
        -- (too many half done: the oldest is given up, asked for again by whoever still needs it)
        if #parked > 3 then
          local old = table.remove(parked, 1)
          if old.e and cache[old.key] == old.e then cache[old.key] = nil; cacheN = math.max(0, cacheN - 1) end
        end
      end
    end
    if not bgJob and parked[1] then
      local at
      for k, j in ipairs(parked) do if own(j) then at = k end end
      -- (nor before the full plan of what you're led to now: it waited 8 s behind the target before)
      local plan
      for _, j in pairs(bgQueue) do if j.first and not (j.gone and j.gone()) then plan = true; break end end
      if at or not plan and not ownWaits() then
        bgJob = table.remove(parked, at)
        if bgJob.gone and bgJob.gone() then bgJob = nil end
      end
    end
    if not bgJob then
      -- (the target the arrow leads to first: with the map's and the minimap's other legs all asking, it waited
      -- behind them - a straight line to the target for many seconds - user: "it's doing the weird thing")
      local k, j = next(bgQueue)
      if not k then return end
      for k2, j2 in pairs(bgQueue) do
        if own(j2) then k, j = k2, j2; break end
        if j2.first then k, j = k2, j2 end
      end
      bgQueue[k] = nil
      if j.gone and j.gone() then return end
      j.co = coroutine.create(j.fn or function() return N:Path(j.from, j.to) end)
      bgJob = j
    end
    N.SliceStart()
    if Q.Mesh then Q.Mesh.noSync = false end    -- (a search unpacks what it needs, in its slices)
    N.sliceMs = own(bgJob) and 5 or 3          -- (the arrow's own way: more of each frame, found sooner - not so much that frames drop)
    local ok, res = coroutine.resume(bgJob.co)
    if not ok or coroutine.status(bgJob.co) == "dead" then
      local j = bgJob
      bgJob = nil
      if not ok and Q.Debug then pcall(Q.Debug, Q, res) end
      if j.e and cache[j.key] == j.e then
        local np = ok and res
        if not np then np = (j.e.path and not j.e.path.pending) and j.e.path or { j.to } end
        j.e.path = np
        j.e.from = j.from
      end
    end
  end)
end
local function airborne()
  return (Q.OnTaxi and Q.OnTaxi()) or (IsFlying and IsFlying()) or false
end

-- ------------------------------------------------------------------ fixed paths (set by hand)
-- A route step's walk drawn by hand on the map (the author's dev tools): used as it is from then on -
-- no path search, no learning or trail recording along it. [stepKey] = { i = continent, n = {x, y, ...},
-- t = time }. This account's own (EverArrowCollect.fpath, sent to ForeverDB with the recordings) win
-- over ForeverDB's (D.db.fpath, everyone's).
function N.StepKey(s)
  if not s then return nil end
  if s.type == "buy" then return "buy:" .. tostring(s.npc or s.title or "") end
  local q = s.quests and s.quests[1]
  return q and (s.type .. ":" .. q) or nil
end
function N.FixedOf(key)
  if not key then return nil end
  local own = EverArrowCollect and EverArrowCollect.fpath and EverArrowCollect.fpath[key]
  if type(own) == "table" and own.n then return own end
  local db = D.db and D.db.fpath and D.db.fpath[key]
  if type(db) == "table" and db.n then return db end
end
function N.SetFixed(key, inst, nodes)
  if not (key and inst and nodes) then return end
  EverArrowCollect = EverArrowCollect or {}
  EverArrowCollect.fpath = EverArrowCollect.fpath or {}
  local n = {}
  for _, p in ipairs(nodes) do n[#n + 1] = math.floor(p.x * 10 + 0.5) / 10; n[#n + 1] = math.floor(p.y * 10 + 0.5) / 10 end
  EverArrowCollect.fpath[key] = { i = inst, n = n, t = time and time() or 0 }
  N:Forget()
  N.fixedVer = (N.fixedVer or 0) + 1
  if Q.Track and Q.Track.RefreshMap then pcall(Q.Track.RefreshMap, Q.Track) end
end
function N.ClearFixed(key)
  if EverArrowCollect and EverArrowCollect.fpath then EverArrowCollect.fpath[key] = nil end
  N:Forget()
  N.fixedVer = (N.fixedVer or 0) + 1
  if Q.Track and Q.Track.RefreshMap then pcall(Q.Track.RefreshMap, Q.Track) end
end
-- the fixed path that leads to `to`: the focused step's own when `to` is near its end, else any path
-- ending within 60 yd of `to` on that continent
local FIX_END = 60
local function fixedFor(to)
  local function ends(f, r)
    local n = f.n
    return f.i == to.i and #n >= 2 and (n[#n - 1] - to.x) ^ 2 + (n[#n] - to.y) ^ 2 <= r * r
  end
  local key = N.focusKey
  local f = N.FixedOf(key)
  if f and ends(f, 300) then return f end
  for _, src in ipairs({ EverArrowCollect and EverArrowCollect.fpath or {}, D.db and D.db.fpath or {} }) do
    for _, g in pairs(src or {}) do
      if type(g) == "table" and g.n and ends(g, FIX_END) then return g end
    end
  end
end
N.FixedFor = fixedFor
-- the rest of a fixed path from where you are: from the node you're nearest (the one after it once
-- you're at it), then the target itself when it isn't the path's last node
local function fixedRoute(f, here, to)
  local n = f.n
  local best, bd
  for j = 1, #n - 1, 2 do
    local d = (n[j] - here.x) ^ 2 + (n[j + 1] - here.y) ^ 2
    if not bd or d < bd then best, bd = j, d end
  end
  -- (between two nodes: heading on to the next one, not back to the one behind you)
  if best and best + 2 <= #n - 1 then
    local ax, ay, bx, by = n[best], n[best + 1], n[best + 2], n[best + 3]
    local seg = (bx - ax) ^ 2 + (by - ay) ^ 2
    local t = seg > 0 and ((here.x - ax) * (bx - ax) + (here.y - ay) * (by - ay)) / seg or 0
    if t > 0 or bd < 25 * 25 then best = best + 2 end
  end
  local out = {}
  for j = best or 1, #n - 1, 2 do out[#out + 1] = { i = f.i, x = n[j], y = n[j + 1], fixed = true } end
  local last = out[#out]
  if not last or D.Dist(last, to) > 10 then out[#out + 1] = to end
  return out
end
N.FixedRoute = fixedRoute
-- within r yards of a fixed path's line?
function N.OnFixed(f, pos, r)
  local n = f.n
  if f.i ~= pos.i or not n then return false end
  if #n < 4 then return #n >= 2 and (n[1] - pos.x) ^ 2 + (n[2] - pos.y) ^ 2 <= r * r end
  for j = 1, #n - 3, 2 do
    local ax, ay, bx, by = n[j], n[j + 1], n[j + 2], n[j + 3]
    local seg = (bx - ax) ^ 2 + (by - ay) ^ 2
    local t = seg > 0 and math.max(0, math.min(1, ((pos.x - ax) * (bx - ax) + (pos.y - ay) * (by - ay)) / seg)) or 0
    local px, py = ax + (bx - ax) * t, ay + (by - ay) * t
    if (pos.x - px) ^ 2 + (pos.y - py) ^ 2 <= r * r then return true end
  end
  return false
end
-- near a fixed path (its walk isn't learned or recorded any more)?
function N.NearFixed(pos, r)
  r = r or 30
  for _, src in ipairs({ EverArrowCollect and EverArrowCollect.fpath or {}, D.db and D.db.fpath or {} }) do
    for _, f in pairs(src or {}) do
      local n = type(f) == "table" and f.n
      if n and f.i == pos.i then
        for j = 1, #n - 3, 2 do
          local ax, ay, bx, by = n[j], n[j + 1], n[j + 2], n[j + 3]
          local seg = (bx - ax) ^ 2 + (by - ay) ^ 2
          local t = seg > 0 and math.max(0, math.min(1, ((pos.x - ax) * (bx - ax) + (pos.y - ay) * (by - ay)) / seg)) or 0
          local px, py = ax + (bx - ax) * t, ay + (by - ay) * t
          if (pos.x - px) ^ 2 + (pos.y - py) ^ 2 <= r * r then return true end
        end
      end
    end
  end
  return false
end

-- the floor you are on (the walking map's height under you): the game gives no height, so it is followed as you
-- walk - each step the floor under you nearest the last one (a drop: the highest one below it); started from the
-- floor a route search put you on. Under or over a walkway you are not on it - user: "it should not think I'm there
-- when I pass under or above it, only when I'm truly there on the same level"
-- the floor you are on, followed as you walk (the game gives no height): the walking map's polygons you may be
-- standing on, carried from step to step along the polygons that join them (NavMesh M.Follow) - walking under or
-- over a walkway or a lift doesn't put you on it; only its stairs (or a ride) do. Riding a lift: at its stop both of
-- its landings are kept, and stepping off onto one says which level you came out on. Started from every floor under
-- you (up top - the game says so - only those up there); where several remain the floor isn't known (nil) till
-- walking tells them apart.
-- (in and over the Undercity - floors over floors; elsewhere the game's ground is the one floor and nothing changes)
-- (user: "it should not think I'm there when I pass under or above it, only when I'm truly there on the same level";
-- at the top of a lift the game still says "Undercity", so its map can't tell the levels apart there)
local fol
local gapHad          -- (the height you had when following stopped by a lift: a hint for finding the floor again)
-- the server's clock in ms (for the lifts' timetables: every car runs its fixed round on it). GetServerTime counts
-- whole seconds; the moment it ticks over is caught (the ticker below looks 10 times a second) for the rest.
local clk = {}
function N.ServerMs()
  local gst = GetServerTime and GetServerTime()
  if type(gst) ~= "number" then return nil end
  local t = GetTime and GetTime() or 0
  if clk.s ~= gst then
    if clk.s and gst == clk.s + 1 then clk.base, clk.baseT = gst, t end
    clk.s = gst
  end
  if clk.base and t - clk.baseT < 120 then return (clk.base + (t - clk.baseT)) * 1000 end
  return gst * 1000 + 500
end
-- where a lift's car is in its round: learned from your rides (the round is fixed - ForeverDB's timetable - so one
-- ride tells it). EverArrowDB.liftPhase[site] = { c, w, P, t, n }: the round started at server ms c (+-w) modulo P.
local function liftDB() local db = Q.db; if not db then return {} end; db.liftPhase = db.liftPhase or {}; return db.liftPhase end
local function cdist(a, b, P) local d = (a - b) % P; if d > P / 2 then d = d - P end return d end
-- seen: the round's start was about c (ms, modulo P), give or take w. Rides are put together (below); one far off (a
-- server restart) starts it again.
function N.LiftSeen(site, P, c, w)
  c = c % P
  local o = liftDB()[site]
  if o and o.P == P and (time and time() or 0) - (o.t or 0) < 6 * 3600 then
    local d = cdist(c, o.c, P)
    if math.abs(d) > 3000 and (o.n or 1) >= 2 then
      liftDB()[site].t = time and time() or 0     -- (a step off long after the car stopped: kept as it is)
      return
    end
    if math.abs(d) <= 3000 then
      -- (you never step off before the car stops, often a little after: the earliest step off is the truest - a later
      -- one only nudges it)
      local n = math.min((o.n or 1) + 1, 5)
      if d < 0 then c = (o.c + d * 0.7) % P else c = (o.c + d * 0.1) % P end
      w = math.max(300, math.min(o.w, w) * 0.8)
      liftDB()[site] = { c = c, w = w, P = P, t = time and time() or 0, n = n }
      return
    end
  end
  liftDB()[site] = { c = c, w = w, P = P, t = time and time() or 0, n = 1 }
end
-- the car now: "dep" at the stop you got on at, "move" on its way, "arr" at the other stop - nil while not known
-- (low: you got on below)
-- a lift's learned round, when it can be used: -> timetable, learned round (nil when not learned, too rough, too old)
function N.LiftTiming(site)
  local Mh = Q.Mesh
  local tt = Mh and Mh.LiftTimes and Mh.LiftTimes(site)
  local o = liftDB()[site]
  if not (tt and o) or o.P ~= tt.P or o.w > 2500 or (time and time() or 0) - (o.t or 0) > 6 * 3600 then return nil end
  return tt, o
end
function N.CarWhere(l, low)
  local tt, o = N.LiftTiming(l.key or l.site)
  local now = N.ServerMs()
  if not (tt and now) then return nil end
  local ph = (now - o.c) % tt.P
  local dep, arr = low and tt.Bottom or tt.Top, low and tt.Top or tt.Bottom
  local function within(w, m) return ((ph - w.a - m) % tt.P) <= (w.d - w.a - 2 * m) end
  if within(arr, 200) then return "arr" end
  if within(dep, 0) then return "dep" end
  return "move"
end

local function setZ(set)
  local lo, hi
  for _, c in ipairs(set) do
    local z = c[2].cz[c[3]]
    if not lo or z < lo then lo = z end
    if not hi or z > hi then hi = z end
  end
  if lo and hi - lo <= 8 then return (lo + hi) / 2 end
end
-- your height on the floors followed, at a spot: their own surface there (only the polygons the spot is on). With
-- prev - your height a moment ago - the one nearest it (within 3 yd: a step, a stair); else all of them when they
-- agree (within 3 yd), nil when they don't (a bridge over a road, floors over floors: which one isn't known yet).
-- -> z, true when on none of them (then the nearest corner's height of the one nearest prev, if prev)
local function surf(set, x, y, prev)
  local Mh = Q.Mesh
  if not (set and Mh and Mh.HeightAt) then return nil end
  local lo, hi, best, n, near, nd = nil, nil, nil, 0, nil, nil
  for _, c in ipairs(set) do
    local hz, inside = Mh.HeightAt(c[2], c[3], x, y)
    if hz then
      if inside then
        n = n + 1
        if not lo or hz < lo then lo = hz end
        if not hi or hz > hi then hi = hz end
        if prev and math.abs(hz - prev) <= 3 and (not best or math.abs(hz - prev) < math.abs(best - prev)) then best = hz end
      elseif prev and math.abs(hz - prev) <= 3 and (not nd or math.abs(hz - prev) < nd) then
        near, nd = hz, math.abs(hz - prev)
      end
    end
  end
  if best then return best end
  if n > 0 then
    if hi - lo <= 3 then return (lo + hi) / 2 end
    return nil
  end
  return near, near ~= nil
end
N.Surf = surf
-- where floors lie over floors (a road under a bridge, a cave under a cliff path, a canal under a street), which one
-- you're on isn't known from where you stand alone - after a hearth, a login, a portal it can stay unknown for a long
-- walk. What you saw there yourself tells them apart: at such a spot, with the height known, the subzone's name and
-- indoors / outdoors are kept with the height (EverArrowDB.floorHints, a 4 yd grid); found there again with the same
-- name and the same indoors, that floor is the one. Only from your own visits; a spot where one name was seen on two
-- floors tells nothing.
local function hintCtx()
  local sz = GetSubZoneText and GetSubZoneText()
  if type(sz) ~= "string" or (Q.Secret and Q.Secret(sz)) then return nil end
  local zt = GetRealZoneText and GetRealZoneText()
  if type(zt) ~= "string" or (Q.Secret and Q.Secret(zt)) then zt = "" end
  return zt .. "/" .. sz .. ((IsIndoors and IsIndoors()) and "|in" or "|out")
end
local function hintKey(i, x, y) return i .. ":" .. math.floor(x / 4) .. ":" .. math.floor(y / 4) end
local hintLast
local function hintLearn(here, z)
  local db = Q.db
  if not (db and z) then return end
  local key = hintKey(here.i, here.x, here.y)
  if key == hintLast then return end
  hintLast = key
  local Mh = Q.Mesh
  -- (only spots with more than one floor: elsewhere there's nothing to tell apart)
  local floors = 0
  for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 0) or {}) do
    local _, ins = Mh.HeightAt(c[2], c[3], here.x, here.y)
    if ins then floors = floors + 1 end
  end
  if floors < 2 then return end
  local ctx = hintCtx()
  if not ctx then return end
  db.floorHints = db.floorHints or {}
  local h = db.floorHints[key]
  if not h then
    db.floorHintsN = (db.floorHintsN or 0) + 1
    if db.floorHintsN > 40000 then return end
    h = {}; db.floorHints[key] = h
  end
  local old = h[ctx]
  if old == nil then h[ctx] = math.floor(z * 2 + 0.5) / 2
  elseif old ~= false and math.abs(old - z) > 3 then h[ctx] = false end      -- (one name, two floors: no help)
end
-- the height the hints say for here, now (nil: nothing seen here like this)
local function hintZ(here)
  local db = Q.db
  local h = db and db.floorHints and db.floorHints[hintKey(here.i, here.x, here.y)]
  if not h then return nil end
  local ctx = hintCtx()
  local z = ctx and h[ctx]
  if type(z) ~= "number" then return nil end
  -- (only where you've also seen the other floor - under another name, or indoors instead of out: then the name
  -- tells them apart. Seen on one floor only, the other floor may well have the same name: no help)
  for c2, z2 in pairs(h) do
    if c2 ~= ctx and type(z2) == "number" and math.abs(z2 - z) > 3 then return z end
  end
  return nil
end
N.HintZ = hintZ
local aheadAt, waitSince
local function followRaw(here, ticker)
  local Mh = Q.Mesh
  if not (Mh and Mh.Follow and Mh.Has and Mh.Has(here.i)) then fol = nil; return nil end
  -- (the walking map's tiles round you unpacked ahead, a little each frame; from the ticker, a tile not ready yet
  -- is waited for - a moment - rather than unpacked all at once: that was a hitch every 500 yd of new ground)
  if Mh.Ahead and not (aheadAt and aheadAt.i == here.i and (aheadAt.x - here.x) ^ 2 + (aheadAt.y - here.y) ^ 2 < 100) then
    Mh.Ahead(here.i, here.x, here.y, 80)
    aheadAt = { i = here.i, x = here.x, y = here.y }
  end
  if ticker and Mh.Ready and not Mh.Ready(here.i, here.x, here.y) then
    -- (asked again - it may have been put away since - and the wait doesn't count as a gap in following; waited
    -- over a second: unpacked now after all)
    local now1 = GetTime and GetTime() or 0
    if Mh.AheadAt then Mh.AheadAt(here.i, here.x, here.y) end
    waitSince = waitSince or now1
    if now1 - waitSince < 1 then
      if fol then fol.seen = now1 end
      return fol
    end
  end
  if waitSince and Mh.noSync then Mh.noSync = false end           -- (gave up waiting: unpacked now)
  waitSince = nil
  -- (on a taxi or a flight: off the walking map - nothing followed; the floor is found again after)
  if airborne() then fol = nil; return nil end
  if fol and fol.i ~= here.i then fol = nil end
  local moved = fol and D.Dist(fol, here) or 0
  -- (not followed for a while - nothing was asked - and moved on meanwhile: where you are now isn't known from it;
  -- found again from here)
  local now0 = GetTime and GetTime() or 0
  if fol and now0 - (fol.seen or now0) > 1.5 then
    -- (a lift's car - or near one - meanwhile: its top and bottom stand at the same spot, so not having moved says
    -- nothing; found again from here as well)
    local nearLift = fol.car ~= nil
    if not nearLift and Mh.Lifts then
      for _, l in ipairs(Mh.Lifts()) do
        if l.i == here.i and (l.bot.x - here.x) ^ 2 + (l.bot.y - here.y) ^ 2 < 60 * 60 then nearLift = true; break end
      end
    end
    if moved > 3 or nearLift then
      -- (the height you had, kept as a hint for finding the floor again near a lift: floors far from it aren't taken)
      gapHad = nearLift and moved < 40 and (fol.sz or fol.z or fol.lastZ) or nil   -- (not after a hearth / portal)
      fol = nil; moved = 0
    end
  end
  if fol then fol.seen = now0 end
  local lost = 0
  local now = GetTime and GetTime() or 0
  -- (on a lift's car: the time you stand still on it counts toward a ride - walking across it doesn't)
  local car0 = fol and fol.car
  if car0 then
    -- (the car was at your stop or on its way while you were on it: what the timetable says after that is a ride)
    if not car0.seen or not car0.atDep then
      local w0 = N.CarWhere(car0.l, car0.low)
      if w0 == "dep" or w0 == "move" then car0.seen = true end
      if w0 == "dep" then car0.atDep = true end              -- (the car was at your stop: you're on it)
    end
    local dt = now - (car0.tLast or now)
    -- (still: under 1.5 yd a second - walking is 7)
    if dt > 0 and dt < 1 and D.Dist(car0.at or here, here) < 1.5 * dt + 0.05 then car0.still = (car0.still or 0) + dt end
    car0.tLast, car0.at = now, { i = here.i, x = here.x, y = here.y }
  end
  -- falling (a jump, a step off a ledge): nothing is followed in the air; where you land is the highest floor under
  -- you that isn't above where you left the ground (a step's height more for a jump onto one)
  local falling = IsFalling and IsFalling() or false
  if fol and falling then
    if not fol.fall then
      local z0 = N.SurfaceZ(fol, fol.x, fol.y) or fol.z or fol.lastZ
      -- (a jump on a lift's car lands back on the car, wherever it has got to: nothing to work out)
      fol.fall = { z0 = z0, t0 = now, car = fol.car ~= nil }
    end
    fol.fall.x, fol.fall.y = here.x, here.y
    return fol
  end
  if fol and fol.fall then
    local f0 = fol.fall
    fol.fall = nil
    local nearLift = false
    for _, l in ipairs(Mh.Lifts and Mh.Lifts() or {}) do
      if f0.z0 and l.i == here.i and (l.top.x - here.x) ^ 2 + (l.top.y - here.y) ^ 2 < 36
        and (math.abs(f0.z0 - l.top.z) <= 8 or math.abs(f0.z0 - l.bot.z) <= 8) then nearLift = true; break end
    end
    if f0.z0 and not f0.car and not nearLift then
      local set
      if now - f0.t0 <= 0.9 then
        local f2 = Mh.Follow(here.i, fol.set, fol.x, fol.y, here.x, here.y)
        if #f2 > 0 then set = f2 end
      end
      local best, bz
      if not set then
      for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
        local hz = Mh.HeightAt(c[2], c[3], here.x, here.y)
        if hz and hz <= f0.z0 + 1.7 and (not bz or hz > bz) then best, bz = c, hz end
      end
      if best then set = { { best[1], best[2], best[3] } } end
      end
      if set then
        -- (where you landed: the floor's own height there - from where you left it a jump's height at most)
        local sz = surf(set, here.x, here.y, nil)
        local z = sz or setZ(set)
        fol = { i = here.i, x = here.x, y = here.y, set = set, z = z, sz = sz, lastZ = z or fol.lastZ, lost = 0, t = now, seen = now,
          zx = z and here.x or fol.zx, zy = z and here.y or fol.zy }
        return fol
      end
    end
  end
  if fol and moved < 0.4 then return fol end
  if fol and moved > 40 then fol = nil end                -- (a hearth, a portal, a fall far down: start again)
  -- a lift: on its car (within 6 yd of its stop, on a floor at one of its stops) the ride may take you to the other
  -- stop. The game says nothing while the car goes (at the Undercity's west and south tops its map still says
  -- "Undercity"), so: stepping off after standing still on the car at least as long as a ride takes (ForeverDB's
  -- timetable), or with the game's map changed meanwhile, you rode - you are on the other stop's landing; else on
  -- the floor you had when you got on. (On the car itself nothing is followed: the car isn't on the map.)
  local car = fol and fol.car
  local carPrev
  local gapHad0 = gapHad; gapHad = nil
  local restore, mset
  local left = fol and fol.left                         -- (the lift you just stepped off: not on it again till 6 yd away)
  local onCar
  if fol and Mh.Lifts and Mh.Landing then
    local lz = (car and car.z) or setZ(fol.set) or fol.lastZ
    for _, l in ipairs(Mh.Lifts()) do
      local d2 = (l.top.x - here.x) ^ 2 + (l.top.y - here.y) ^ 2
      if left == l and d2 >= 36 then left = nil end
      if l.i == here.i and d2 < 36 and left ~= l
        and (not lz or math.abs(lz - l.bot.z) <= 8 or math.abs(lz - l.top.z) <= 8) then onCar = l; break end
    end
  end
  -- (stepping off: moving again after standing on the car - when its timetable says it's at the other stop, or (not
  -- known yet) after standing a ride's time - you rode and are off it now, not only 6 yd on)
  local stepOff = false
  if onCar and car and car.l == onCar then
    local speed = moved / math.max(0.05, now - (fol.t or now))
    if speed > 1.5 and D.Dist(car.at0 or here, here) > 1 then
      local where = N.CarWhere(onCar, car.low)
      -- (the same test as below, at your first step off the car: you stood its ride - unless the timing learned says
      -- the car was away all the while)
      local byStill = (car.still or 0) >= (Mh.LiftRide and Mh.LiftRide(onCar.key or onCar.site) or 4)
      local o = liftDB()[onCar.key or onCar.site]
      local sure = o and (o.n or 1) >= 2 and (time and time() or 0) - (o.t or 0) < 3600
      if byStill and not (where == "arr" and not car.seen) and not (where == "dep" and sure) then stepOff = true end
    end
  end
  local set
  if onCar and not stepOff then
    if not (car and car.l == onCar) then
      local lz = setZ(fol.set) or fol.lastZ
      local carLow
      if lz ~= nil then carLow = lz < (onCar.top.z + onCar.bot.z) / 2
      else
        -- (your floor not known: the car is where you got on - its timing, when learned, says at which stop)
        if N.CarWhere(onCar, true) == "dep" then carLow = true
        elseif N.CarWhere(onCar, false) == "dep" then carLow = false
        else carLow = here.fz ~= nil end
      end
      car = { l = onCar, low = carLow, z = lz, fz = here.fz ~= nil, still = 0, tLast = now, at = { i = here.i, x = here.x, y = here.y },
        at0 = { i = here.i, x = here.x, y = here.y }, pre = fol.set, px = fol.x, py = fol.y }
      -- (got on before a /reload: as it was then)
      local cr = fol.cr
      if cr and cr.key == (onCar.key or onCar.site) then car.low, car.still = cr.low, cr.still end
      -- (on the car up top: it is there - you'd fall otherwise: the timetable's top stop is now)
      local tt = Mh.LiftTimes and Mh.LiftTimes(onCar.key or onCar.site)
      local ms = N.ServerMs()
      -- (only when nothing is known yet: the car's whole wait up there fits)
      -- (and the timing learned is checked by it: one that says the car isn't up there is wrong - a server restart -
      -- forgotten, and this put in its place)
      if not carLow and tt and ms and liftDB()[onCar.key or onCar.site] and N.CarWhere(onCar, false) ~= "dep" then liftDB()[onCar.key or onCar.site] = nil end
      local o = liftDB()[onCar.key or onCar.site]
      if not carLow and tt and ms and not o then N.LiftSeen(onCar.key or onCar.site, tt.P, ms - (tt.Top.a + tt.Top.d) / 2, (tt.Top.d - tt.Top.a) / 2) end
    end
    set = car.pre
  elseif car then
    local l = car.l
    local where = N.CarWhere(l, car.low)
    local ride = Mh.LiftRide and Mh.LiftRide(l.key or l.site) or 4
    local byStill = (car.still or 0) >= ride or ((here.fz ~= nil) ~= car.fz)
    -- (a ride takes standing on the car its whole way: that decides. The timing learned says no when the car was
    -- at the other stop all the while you stood there (you walked in while it was away), or is at the stop you got on
    -- at now (it came back, or never left); a step off while it "moves" shows the timing is wrong: forgotten, learned
    -- again)
    -- ("at the stop you got on at" is only taken from a timing seen on two rides or more within the hour: an older
    -- one may be from before a server restart - then standing a ride's time decides, and nothing is learned from it)
    local o = liftDB()[l.key or l.site]
    local sure = o and (o.n or 1) >= 2 and (time and time() or 0) - (o.t or 0) < 3600
    local rode, learn = nil, true
    if (where == "arr" and not car.seen) or (where == "dep" and sure) then
      rode = false                               -- (the car is at the stop you got on at - back again, or never left)
    else
      rode = byStill
      if rode and where == "move" then liftDB()[l.key or l.site] = nil end
      if where == "dep" then learn = false end
    end
    if rode then
      left = l
      -- (a ride's end tells the timetable: the car got to the other stop just before you stepped off - most step off
      -- about 0.8 s after it stops). Only from a ride you stood still through.
      local tt = Mh.LiftTimes and Mh.LiftTimes(l.key or l.site)
      local ms = N.ServerMs()
      if learn and tt and ms and (car.still or 0) >= ride then
        local arr = car.low and tt.Top or tt.Bottom
        N.LiftSeen(l.key or l.site, tt.P, ms - arr.a - 800, 1000)
      end
    end
    local st
    if rode then st = car.low and l.top or l.bot else st = car.low and l.bot or l.top end
    -- (a lift that stops on the way too - the Searing Gorge scaffolds: ridden, the level is the one whose floor is
    -- where you stepped off to, when only one of them has floor there)
    -- (a lift that stops on the way too - the Searing Gorge scaffolds: ridden, which stop you got off at isn't known
    -- at the first step - its decks lie round the shaft at different heights, the one at your feet may be the ground
    -- below. Every stop but the one you got on at is followed on till walking tells them apart.)
    local multi
    if rode and l.levels then
      local from, fd
      for _, lz in ipairs(l.levels) do
        local d = math.abs(lz - (car.z or (car.low and l.bot.z or l.top.z)))
        if not fd or d < fd then from, fd = lz, d end
      end
      multi = {}
      for _, lz in ipairs(l.levels) do
        if lz ~= from then
          local land = Mh.Landing(here.i, l.bot.x, l.bot.y, lz, 15, 3)
          if not (land and #land > 0) then land = Mh.Landing(here.i, l.bot.x, l.bot.y, lz, 30, 3) end
          for _, c in ipairs(land or {}) do multi[#multi + 1] = { c[1], c[2], c[3] } end
        end
      end
      if #multi == 0 then multi = nil end
    end
    carPrev = (not multi) and st.z or nil          -- (your height stepping off: the stop's - here, or where it took you)
    if not rode then
      -- (not ridden: on from the floor you had when you got on)
      local f2 = Mh.Follow(here.i, car.pre, car.px, car.py, here.x, here.y)
      if #f2 > 0 then set = f2 end
    end
    if multi then
      -- (kept whole till you're clear of the shaft: under it only the ground below is on the map)
      set, mset = multi, { set = multi, x = l.bot.x, y = l.bot.y }
    end
    if not set then
      -- (ridden - or the floor you had doesn't reach here: from that stop's landing on to where you are now)
      -- (the Great Lift's top floor is 18 yd off its car: further when nothing is near)
      local landing = Mh.Landing(here.i, st.x, st.y, st.z, 15, 8)
      if not (landing and #landing > 0) then landing = Mh.Landing(here.i, st.x, st.y, st.z, 30, 8) end
      if landing and #landing > 0 then
        local f2 = Mh.Follow(here.i, landing, st.x, st.y, here.x, here.y)
        set = (#f2 > 0) and f2 or landing
      end
    end
    car = nil
  elseif fol and fol.mset and (here.x - fol.mset.x) ^ 2 + (here.y - fol.mset.y) ^ 2 < 7 * 7 then
    set, mset = fol.mset.set, fol.mset                 -- (off a stopping-on-the-way lift, still by its shaft)
  elseif fol and fol.mset then
    -- (clear of the shaft: on from the stops' decks to where you are)
    set = Mh.Follow(here.i, fol.mset.set, fol.mset.x, fol.mset.y, here.x, here.y)
    if #set == 0 then set = nil end
  elseif fol then
    set = Mh.Follow(here.i, fol.set, fol.x, fol.y, here.x, here.y, fol.sz)
    -- (nothing joined under you: off the map a moment - a ledge, a jump - the floors you were on stay;
    -- but walking on over the map for more than a few yards with none of them joined, they were wrong: start again)
    if #set == 0 and left then
      -- (just off a lift's car, still over it: the car isn't on the map - the landing you came out on stays)
      set, lost = fol.set, fol.lost or 0
    elseif #set == 0 then
      local onMap = false
      for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 0.5) or {}) do if not c[4] then onMap = true; break end end
      lost = (fol.lost or 0) + (onMap and moved or 0)
      set = (moved < 8 and lost < 6) and fol.set or nil
    end
  end
  -- (the game's map up top - Tirisfal over the city - is sure: no floor down below)
  if set and here.top then
    local keep = {}
    for _, c in ipairs(set) do if c[2].cz[c[3]] > -20 then keep[#keep + 1] = c end end
    set = (#keep > 0) and keep or nil
  end
  if not set then
    -- (started from the floors under you of the level the game's map says - Undercity's: below; but at a lift's top
    -- it still says Undercity: the ride, below, puts you up there)
    set, lost = {}, 0
    -- (after a /reload: the floor you were on when it went, if you're still standing there)
    local saved = Q.char and Q.char.floorAt
    if Q.char then Q.char.floorAt = nil end            -- (used once)
    local now2 = time and time() or nil
    local useSaved = type(saved) == "table" and saved.i == here.i and type(saved.z) == "number"
      and type(saved.x) == "number" and type(saved.y) == "number" and type(saved.t) == "number" and now2
      and ((saved.x - here.x) ^ 2 + (saved.y - here.y) ^ 2) < 9 and now2 - saved.t < 900
    if useSaved and here.top and saved.z <= -20 then useSaved = false end
    for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
      local z = c[2].cz[c[3]]
      if useSaved then
        -- (the floor saved is your height where you stood: matched by each floor's own height there)
        local hz = Mh.HeightAt(c[2], c[3], here.x, here.y) or z
        if math.abs(hz - saved.z) <= 2 then set[#set + 1] = { c[1], c[2], c[3] } end
      elseif (not here.top or z > -20) and (not here.fz or z < -20) then
        set[#set + 1] = { c[1], c[2], c[3] }
      end
    end
    if useSaved and #set == 0 then
      for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
        local z = c[2].cz[c[3]]
        if (not here.top or z > -20) and (not here.fz or z < -20) then set[#set + 1] = { c[1], c[2], c[3] } end
      end
    end
    -- (a /reload on a lift's car: the car's spot is a hole in the map - the floor saved is the level you got on at:
    -- its landing, and the ride goes on with the time you'd stood, and the reload's)
    if useSaved and type(saved.car) == "string" and Mh.Lifts and Mh.Landing then
      for _, l in ipairs(Mh.Lifts()) do
        if (l.key or l.site) == saved.car and l.i == here.i and (l.bot.x - here.x) ^ 2 + (l.bot.y - here.y) ^ 2 < 36 then
          local st = saved.low and l.bot or l.top
          local landing = Mh.Landing(here.i, st.x, st.y, st.z, 15, 8)
          if not (landing and #landing > 0) then landing = Mh.Landing(here.i, st.x, st.y, st.z, 30, 8) end
          if landing and #landing > 0 then
            set = {}
            for _, c in ipairs(landing) do set[#set + 1] = { c[1], c[2], c[3] } end
            restore = { key = saved.car, low = saved.low and true or false,
              still = (tonumber(saved.still) or 0) + math.max(0, now2 - saved.t) }
            -- (on the car again at once: standing still on it, nothing else would notice)
            car = { l = l, low = restore.low, z = st.z, fz = here.fz ~= nil, still = restore.still, tLast = now,
              at = { i = here.i, x = here.x, y = here.y }, at0 = { i = here.i, x = here.x, y = here.y },
              pre = set, px = st.x, py = st.y, seen = true, atDep = true }
            onCar, restore = l, nil
          end
          break
        end
      end
    end
    -- (lost a moment - walking off the map's edge, a spot it lacks - not a hearth or a portal: only floors near
    -- the height you had. Out in the open a roof, a wall's top, a cliff's top can be the only polygon where you
    -- stand; rather not known than up there)
    local had = carPrev or (fol and (fol.sz or fol.z or fol.lastZ))
    -- (only a height known a few yards back: walked on far since, a valley or a hill may be under you now)
    if had and not carPrev and not (fol.zx and (fol.zx - here.x) ^ 2 + (fol.zy - here.y) ^ 2 < 15 * 15) then had = nil end
    if not had then had = gapHad0 end
    if had and not useSaved and not here.fz and not here.top and #set > 0 then
      local near = {}
      for _, c in ipairs(set) do
        local hz = Mh.HeightAt(c[2], c[3], here.x, here.y) or c[2].cz[c[3]]
        if math.abs(hz - had) <= 10 then near[#near + 1] = c end
      end
      set = near
    end
    -- (floors over floors here and nothing else to go by: what you saw at this spot before)
    if not useSaved and not here.fz and not here.top and #set > 1 and not had then
      local hz0 = hintZ(here)
      if hz0 then
        local pick = {}
        for _, c in ipairs(set) do
          local h2 = Mh.HeightAt(c[2], c[3], here.x, here.y) or c[2].cz[c[3]]
          if math.abs(h2 - hz0) <= 2 then pick[#pick + 1] = c end
        end
        if #pick > 0 then set = pick end
      end
    end

  end
  -- (your height: the floor's own surface where you stand, carried on from a moment ago; where that isn't sure, the
  -- floors' middles as before)
  local prevSz = fol and fol.sz
  if onCar or (fol and fol.car and not car) then prevSz = carPrev end    -- (on / off a lift's car: the stop's height)
  local sz = surf(set, here.x, here.y, prevSz)
  local z = sz or setZ(set)
  if onCar and not stepOff then z, sz = nil, nil end                      -- (on the car: which level isn't known till you step off)
  if sz and not onCar and ticker then pcall(hintLearn, here, sz) end
  fol = { i = here.i, x = here.x, y = here.y, set = set, z = z, sz = sz, lastZ = z or (fol and fol.lastZ), car = car, lost = lost,
    left = left, t = now, seen = now, zx = z and here.x or (fol and fol.zx), zy = z and here.y or (fol and fol.zy),
    cr = (not car) and (restore or (fol and fol.cr)) or nil, mset = mset }
  return fol
end
-- the room's name the game shows ("Trade Quarter") against the floor followed (FloorNames.lua: which floor of the Undercity has which name, from the
-- game's own files). Following can go wrong - a ride not noticed, a jump - and used to stay wrong: now a floor whose room has another name than
-- the one you're in, while another floor right here has it, is let go of after a moment, and the way is worked out again from the right one.
local ROOMWAIT = 1.5                   -- (seconds: at a doorway the game's name changes a little after you step through)
local roomOdd                          -- since when the name has said another floor
-- does the name fit a floor at height z here? true / false; nil: can't say
local function roomFits(R, n, here, z)
  if R.Is(n, here.x, here.y, z) then return true end
  -- (up on the ground in the ruins: the ground isn't part of the building, a wall or a house beside you is - it says nothing about you)
  if z > -20 and not R.Below(n) then return nil end
  if R.Known(here.x, here.y, z) then return false end          -- (a floor of the city's, of another room)
  -- (the open ground over the city isn't part of the building: none of the rooms that lie wholly below)
  if z > -20 and R.Below(n) then return false end
  return nil
end
local function roomCheck(here)
  local R, Mh = Q.FloorNames, Q.Mesh
  if not (fol and R and Mh and R.Covers(here.i, here.x, here.y)) or fol.car or fol.fall or (IsFalling and IsFalling()) then roomOdd = nil; return end
  local n = R.Now()
  if not n then roomOdd = nil; return end
  local yes, no, dunno = {}, 0, 0
  for _, c in ipairs(fol.set or {}) do
    local hz, ins = Mh.HeightAt(c[2], c[3], here.x, here.y)
    if hz and ins then
      local f = roomFits(R, n, here, hz)
      if f then yes[#yes + 1] = c elseif f == false then no = no + 1 else dunno = dunno + 1 end
    end
  end
  local function take(set, jumped)
    local sz = surf(set, here.x, here.y, nil)
    local z = sz or setZ(set)
    local now = GetTime and GetTime() or 0
    fol = { i = here.i, x = here.x, y = here.y, set = set, z = z, sz = sz, lastZ = z, lost = 0, t = now, seen = now,
      zx = z and here.x, zy = z and here.y, left = fol.left }
    roomOdd = nil
    if jumped and N.ForgetRoutes then N.ForgetRoutes() end      -- (a way from the floor you're not on: not for a moment longer)
  end
  if #yes > 0 then
    roomOdd = nil
    -- (several floors it may be, not known which: only those of this room)
    if no > 0 and not fol.sz then take(yes, true) end
    return
  end
  if no == 0 or dunno > 0 then roomOdd = nil; return end
  local set = {}
  for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
    local hz, ins = Mh.HeightAt(c[2], c[3], here.x, here.y)
    if hz and ins and not (here.top and hz <= -20) and R.Is(n, here.x, here.y, hz) then set[#set + 1] = { c[1], c[2], c[3] } end
  end
  if #set == 0 then roomOdd = nil; return end
  local now = GetTime and GetTime() or 0
  if not roomOdd or roomOdd.n ~= n or now - roomOdd.seen > 1 then roomOdd = { n = n, t = now } end
  roomOdd.seen = now
  if now - roomOdd.t >= ROOMWAIT then take(set, true) end
end
local function followFloor(here, ticker)
  followRaw(here, ticker)
  if fol and Q.FloorNames then pcall(roomCheck, here) end
  return fol
end
N.Follow = followFloor
-- the floor you're on, told by something that knows: the floor under you nearest height z (within 6 yd)
function N.PutOnFloor(here, z)
  local Mh = Q.Mesh
  if not (Mh and Mh.Candidates and Mh.Has and Mh.Has(here.i)) or airborne() then return false end
  local best, bd
  for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
    local d = math.abs((Mh.HeightAt(c[2], c[3], here.x, here.y) or c[2].cz[c[3]]) - z)
    if d <= 6 and (not bd or d < bd) then best, bd = c, d end
  end
  if not best then return false end
  local now = GetTime and GetTime() or 0
  local set = { { best[1], best[2], best[3] } }
  local sz = surf(set, here.x, here.y, nil)
  local h = sz or setZ(set)
  fol = { i = here.i, x = here.x, y = here.y, set = set, z = h, sz = sz, lastZ = h, lost = 0, t = now, seen = now, zx = here.x, zy = here.y }
  return true
end
-- your height on the walking map's surface where you stand (the polygon you're followed on, its own slope - not its
-- middle) - nil while not known
function N.SurfaceZ(f, x, y)
  f = f or fol
  if not (f and f.set) then return nil end
  return (surf(f.set, x or f.x, y or f.y, f.sz))
end
-- your height (z), as far as it can be known - the game gives none (UnitPosition's height is always 0 for addons):
--   "floor"   the walking map's surface under you, on the floor followed as you walk (+- half a yard)
--   "lift"    on a lift's car: the car's height on its timetable, its round learned from your rides
--   "falling" in the air: from where you left the ground, falling (lands on the floor under you)
-- -> z, source - nil, reason when not known
function N.Z(here)
  here = here or (D.PlayerPos and D:PlayerPos())
  if not here then return nil, "no position" end
  local f = fol
  if airborne() then return nil, "on a flight" end
  if not (f and f.i == here.i) then return nil, "no walking map here" end
  if IsSwimming and IsSwimming() then return nil, "swimming" end
  if f.fall and not f.fall.car then
    local t = math.max(0, (GetTime and GetTime() or 0) - f.fall.t0)
    if not f.fall.z0 then return nil, "falling" end
    local z = f.fall.z0 - 0.5 * 19.29 * t * t
    -- (never below the highest floor under you - a slow fall stops showing at the floor it will land on)
    local Mh, floor = Q.Mesh, nil
    for _, c in ipairs(Mh and Mh.Candidates and Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
      local hz = Mh.HeightAt(c[2], c[3], here.x, here.y)
      if hz and hz <= f.fall.z0 + 1.7 and (not floor or hz > floor) then floor = hz end
    end
    if floor and z < floor then z = floor end
    return z, "falling"
  end
  if D.Dist(f, here) > 5 then return nil, "not followed right now" end
  if f.car then
    local l = f.car.l
    -- (in the shaft while the car is at the other stop: you're on the floor you walked in on, not on the car)
    -- (or it's on its way and hasn't been at your stop since you got there: you're in the shaft, not on it)
    local cw = N.CarWhere(l, f.car.low)
    if (not f.car.seen and cw == "arr") or (cw == "move" and not f.car.atDep) then
      local zp = type(f.car.pre) == "table" and N.SurfaceZ({ set = f.car.pre, x = here.x, y = here.y }, here.x, here.y)
      return zp or (f.car.low and l.bot.z or l.top.z), "floor"
    end
    local tt, o = N.LiftTiming(l.key or l.site)
    local ms = N.ServerMs()
    local Mh = Q.Mesh
    if tt and ms and Mh.LiftZ then return Mh.LiftZ(l.key or l.site, ms - o.c), "lift" end
    return nil, "on a lift - its timing not learned yet (ride it once)"
  end
  local z = N.SurfaceZ(f, here.x, here.y)
  if z then return z, "floor" end
  return nil, "which floor isn't known yet (walk a few yards)"
end
-- your height right now, for a record (Heights.lua): N.Z, and when the floor isn't being followed just now
-- (no target, away from lifts), one follow on the spot first. Only a height the walking map is sure of.
-- (a floor followed a while ago is not taken as yours: walked up and down the stairs meanwhile with nothing
-- following, it would still say the other floor - so it's found again from scratch, which answers only when it's
-- sure: one floor there, or the floors told apart.)
function N.HeightNow(here)
  here = here or (D.PlayerPos and D:PlayerPos())
  if not here then return nil, "no position" end
  if Q.Mesh and Q.Mesh.Has and not Q.Mesh.Has(here.i) then return nil, "no walking map here" end
  local now = GetTime and GetTime() or 0
  if fol and (fol.i ~= here.i or now - (fol.seen or 0) > 1.5) and not fol.car then
    fol = nil
    gapHad = nil
  end
  local z, why = N.Z(here)
  if z then return z, why end
  if why == "not followed right now" or why == "no walking map here" or (type(why) == "string" and why:find("which floor", 1, true)) then
    -- (in a fight no tile is unpacked for it on this frame - a looting hitch: no height then)
    local fight = Q.InCombat and Q.InCombat()
    if Q.Mesh and fight then Q.Mesh.noSync = true end
    pcall(followFloor, here)
    if Q.Mesh then Q.Mesh.noSync = false end
    return N.Z(here)
  end
  return nil, why
end
-- which way your height is going: "up", "down" or "level" (over the last half second or so)
local zHist = {}
function N.ZTrend(here)
  local z, src = N.Z(here)
  local now = GetTime and GetTime() or 0
  if not z then wipe(zHist); return nil, src end
  zHist[#zHist + 1] = { t = now, z = z }
  while #zHist > 1 and now - zHist[1].t > 0.6 do table.remove(zHist, 1) end
  local o = zHist[1]
  local dt = now - o.t
  if dt < 0.25 then return z, src, "level" end
  local v = (z - o.z) / dt
  return z, src, (v > 1 and "up") or (v < -1 and "down") or "level"
end
Q.Z = function() return N.Z() end

Q:Command("z", "your height as EverArrow follows it (where the game gives none); /everarrow z show: under the arrow too", function(rest)
  if rest and rest:lower():find("show") then
    Q.db.showZ = not Q.db.showZ
    Q:Print("Height under the arrow: " .. (Q.db.showZ and "on" or "off") .. ".")
    return
  end
  local here = D:PlayerPos()
  if here and not airborne() then pcall(followFloor, here) end
  local z, src = N.Z(here)
  local Mh = Q.Mesh
  local fl = {}
  if here and Mh and Mh.Candidates then
    for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
      fl[#fl + 1] = string.format("%.1f", (Mh.HeightAt(c[2], c[3], here.x, here.y)))
    end
  end
  Q:Print(z and string.format("Height: %.1f (%s). Floors here: %s", z, src, table.concat(fl, ", "))
    or ("Height not known: " .. tostring(src) .. ". Floors here: " .. table.concat(fl, ", ")))
end)
-- (the walking map's data for where you are, loaded as you log in - its file is big; loaded the first time a way is
-- asked, mid-play, the game would stop for a moment then)
Q:On("PLAYER_ENTERING_WORLD", function()
  local function load()
    local here = D.PlayerPos and D:PlayerPos()
    local Mh = Q.Mesh
    if here and Mh and Mh.Has and not (InCombatLockdown and InCombatLockdown()) then
      pcall(Mh.Has, here.i)
      -- (the spawns' heights too, a few ms a frame: they were all read on the frame of the first target)
      if Mh.WarmSpawns and N.bgFrame then N.BackgroundDo("spawns", function() Mh.WarmSpawns(N.tick) end) end
    end
  end
  if C_Timer and C_Timer.After then C_Timer.After(1, load) else load() end
end)
-- (kept over a /reload: the floor you are on, where you stand)
Q:On("PLAYER_LOGOUT", function()
  local z = fol and (fol.z or fol.lastZ)
  -- (on a lift's car: its level when you got on and how long you'd stood - the ride goes on over a /reload)
  local car = fol and fol.car
  if car then z = car.z or z end
  if Q.char then
    Q.char.floorAt = (z and time) and { i = fol.i, x = fol.x, y = fol.y, z = z, t = time(),
      car = car and (car.l.key or car.l.site) or nil, low = car and car.low or nil, still = car and car.still or nil } or nil
  end
end)
-- (followed all the time, not only while a way is asked for: with no target during a ride, or between two far
-- apart asks, it started again from the game's map - which says "Undercity" at the lifts' tops)
if CreateFrame then
  local tf, acc = CreateFrame("Frame"), 0
  tf:SetScript("OnUpdate", function(_, el)
    -- (tiles asked ahead: unpacked a couple of ms a frame)
    local Mh0 = Q.Mesh
    if Mh0 and Mh0.AheadBusy and Mh0.AheadBusy() then Mh0.AheadStep(2) end
    acc = acc + (el or 0)
    if acc < 0.1 then return end
    acc = 0
    N.ServerMs()
    -- (only while it's used: a target set - the arrow, its tilt, the way - or the height shown; out and about
    -- with nothing asked, the walking map isn't loaded for it)
    local here = D.PlayerPos and D:PlayerPos()
    -- (in and over the Undercity always, as before - its lifts are ridden with nothing asked too)
    local Mh = Q.Mesh
    local under = here and Mh and Mh.UnderArea and Mh.UnderArea(here.i, here.x, here.y)
    -- (and within 60 yd of any lift - Thunder Bluff's, the Great Lift, Gnomeregan's: ridden with nothing asked as well)
    if here and not under and Mh and Mh.Lifts then
      for _, l in ipairs(Mh.Lifts()) do
        if l.i == here.i and (l.bot.x - here.x) ^ 2 + (l.bot.y - here.y) ^ 2 < 60 * 60 then under = true; break end
      end
    end
    if not (under or (Q.GetTarget and Q:GetTarget()) or (Q.db and Q.db.showZ)) then return end
    if here and not airborne() then
      if Mh0 then Mh0.noSync = true end
      pcall(followFloor, here, true)
      if Mh0 then Mh0.noSync = false end
    end
  end)
end
-- your floor's height when it is known (nil: not known, or not followed here)
N.Floor = function() return fol and fol.z end
local function folHere(here) return fol and fol.i == here.i and D.Dist(fol, here) < 40 end
-- your level for lifts: "low" / "high" (under the ground / up top) - the floor followed, else the game's map
-- (site: the lift asked about - below or above the middle of its shaft; without one, the Undercity's ground line)
function N.Low(here, site)
  if here.top then return false end                     -- (the game's map up top is sure; "Undercity" isn't)
  local z = folHere(here) and (fol.z or fol.lastZ)
  local mid = -20
  local Mh = Q.Mesh
  if site and Mh and Mh.Lifts then
    for _, l in ipairs(Mh.Lifts()) do
      if l.site == site and l.i == here.i then mid = (l.top.z + l.bot.z) / 2; break end
    end
  end
  if z then return z < mid end
  return here.fz ~= nil
end
N.ForgetFloor = function() fol = nil end
-- (the lift's car you're on, when you are: its lift entry)
N.Car = function() return fol and fol.car and fol.car.l end
N.SetFloor = function(here, z)   -- (tests: you are on the floor nearest z here)
  local Mh = Q.Mesh
  local best, bd
  for _, c in ipairs(Mh.Candidates(here.i, here.x, here.y, nil, 2, true) or {}) do
    local d = math.abs((Mh.HeightAt(c[2], c[3], here.x, here.y) or c[2].cz[c[3]]) - z)
    if not bd or d < bd then best, bd = c, d end
  end
  local hz = best and (Mh.HeightAt(best[2], best[3], here.x, here.y))
  fol = best and { i = here.i, x = here.x, y = here.y, set = { { best[1], best[2], best[3] } }, z = hz, sz = hz, lastZ = hz, seen = GetTime and GetTime() or 0 } or nil
end

function N:Route(here, to)
  if Q.Mesh then Q.Mesh.noSync = false end              -- (in case an error left it set)
  if not here or not to then return nil end
  -- in the air (flight path, flying mount) the ground's walls don't matter: straight at the target, no
  -- search (moving that fast made a new search every half second: the stutters while flying)
  if airborne() then return { to } end
  -- a path set by hand for this walk: that, as it is
  local f = here.i == to.i and fixedFor(to)
  -- (only once you're on it or close: a path drawn for another walk to the same person - from
  -- somewhere else - would otherwise be a straight line from you to its end, over every wall)
  if f and not N.OnFixed(f, here, 200) then f = nil end
  if f then
    local p = fixedRoute(f, here, to)
    local reach = N.precise and 8 or 15
    while #p > 1 and D.Dist(here, p[1]) < reach do table.remove(p, 1) end
    return p
  end
  local key = (to.i or 0) * 1e8 + math.floor(to.x / 10) * 1e4 + math.floor(to.y / 10)
  -- (the same spot on another floor is another way)
  local roadKey = key
  if to.z then key = key .. ":" .. math.floor(to.z / 6) end
  if to == N.lead then N.leadKey = key end
  local now = GetTime and GetTime() or 0
  local e = cache[key]
  local p = e and e.path
  -- (followed as the ticker does: a tile not unpacked yet is waited for, not unpacked on this frame)
  local fl
  if here.i == to.i then
    if Q.Mesh then Q.Mesh.noSync = true end
    local okF, r = pcall(followFloor, here, true)
    if Q.Mesh then Q.Mesh.noSync = false end
    fl = okF and r or nil
  end
  local myZ = fl and fl.z
  -- (the floors you may be on: a way is searched from them - all of them while which one isn't known yet)
  local myAc = myZ and fl.set or nil
  -- (on the walking map the way is checked as you go - off it, or its next corner out of a straight walk, and it's
  -- searched again at once: so only every 30 s otherwise, not every 8 - a long way's search made a heap of garbage
  -- and a hitch each time)
  local meshedR = here.i == to.i and Q.Mesh and Q.Mesh.Has and Q.Mesh.Has(here.i)
  local stale = not p or now - e.at > (meshedR and 30 or 8)
  -- (left the path: moved far from where it was worked out - the first corner itself can be 260+ yards
  -- away, which made the old check search again on every call)
  -- (indoors / down in the Undercity: much sooner - a few yards can put you on another walkway)
  local tightR = here.fz or (IsIndoors and IsIndoors())
  if not stale and e.from and D.Dist(here, e.from) > (tightR and 25 or math.max(80, D.Dist(e.from, to) * 0.15)) then stale = true end
  if stale then
    if not e then
      -- (room for every leg of the route on the map: with only 8 they pushed each other out and were
      -- all searched again on every redraw)
      if cacheN >= 48 then
        local oldK, oldAt
        for k2, e2 in pairs(cache) do if not oldAt or e2.at < oldAt then oldK, oldAt = k2, e2.at end end
        cache[oldK] = nil; cacheN = cacheN - 1
      end
      e = {}; cache[key] = e; cacheN = cacheN + 1
      -- (a new target: the roads question, when it's a long walk and the setting says ask)
      -- (two long searches: in the background, never all at once on this frame)
      if not N.quietRoads then
        local from = { i = here.i, x = here.x, y = here.y, fz = here.fz, top = here.top }
        if N.bgFrame then N.BackgroundDo("ask:" .. key, function() softcall(N.AskRoads, roadKey, from, to) end)
        else softcall(N.AskRoads, roadKey, from, to) end
      end
    end
    -- (searched from your own floor once it is followed: with only "down below" every floor under you was a
    -- start, and the shortest way began on the walkway over your head - "reroutes as if I'm at the lift")
    e.at, e.from = now, { i = here.i, x = here.x, y = here.y, fz = here.fz, top = here.top, z = myZ, Ac = myAc }
    local pad = 200
    local near = N.WallsNear and here.i == to.i and N.WallsNear(here.i, math.min(here.x, to.x) - pad, math.max(here.x, to.x) + pad,
      math.min(here.y, to.y) - pad, math.max(here.y, to.y) + pad)
    -- (on the walking map a long way can take seconds to search: also in the background - done all at once
    -- it froze the game: "script ran too long")
    local meshed = here.i == to.i and Q.Mesh and Q.Mesh.Has and Q.Mesh.Has(here.i)
    if (near or meshed) and N.bgFrame then
      -- walls about: worked out in the background (a few ms a frame); the old way, or straight, till then
      N.Background(key, e, { i = here.i, x = here.x, y = here.y, fz = here.fz, top = here.top, z = myZ, Ac = myAc }, to)
      -- (nothing found yet for this target: marked, so nothing is shown as the way till the search is done -
      -- user: "make sure everything is fully loaded and pointing where it should before showing any routes")
      e.path = e.path or { to, pending = true }
    else
      local t0 = debugprofilestop and debugprofilestop()
      local ok, res = pcall(N.Path, N, myZ and { i = here.i, x = here.x, y = here.y, fz = here.fz, top = here.top, z = myZ, Ac = myAc } or here, to)
      -- (a slow search - a long way - is kept longer before it's worked out again)
      local took = t0 and (debugprofilestop() - t0) or 0
      if took > 15 then e.at = now + math.min(30, took / 2) end
      e.path = ok and res or { to }
    end
    p = e.path
  end
  if p and #p > 0 then p[#p] = to end            -- (exactly the target, not the one 10 yards off)
  -- (from here on, checks on the way - every frame: a tile not unpacked yet isn't unpacked here, but ahead)
  local MhQ = Q.Mesh
  if MhQ then MhQ.noSync, MhQ.missed = true, false end
  -- drop waypoints you reached (walking to a person / object / place: only once you're really at the
  -- corner, so the arrow doesn't turn early; mobs wander, so those keep the looser radius)
  -- (indoors and down in the Undercity - turns, stairs and bridges close together - the same: a corner
  -- counts as reached only once you're at it)
  local tight = here.fz or (IsIndoors and IsIndoors())
  local reach = (N.precise or tight or (UnitIsGhost and UnitIsGhost("player"))) and 8 or 25
  -- (and only once the way on to the next one is clear: never cut a corner round a wall's end)
  -- (a lift on the way - Undercity's: kept till you are on its other level, so the arrow waits at it and
  -- doesn't send you on over the ground above the way down)
  local function atLift(n)
    if not n.lift then return false end
    local low = N.Low(here, n.lift)
    return (n.liftDown and not low) or (not n.liftDown and low)
  end
  -- (on the walking map the straight-walk check below decides; this is for the old walk map, and for a corner
  -- you are standing on)
  local Mh = Q.Mesh
  local meshed = Mh and Mh.Clear and here.i == to.i and Mh.Has(here.i)
  -- (landed after a hop on the way: its landing is your floor - followed on foot you'd still be up on the ledge you left)
  local h1 = p and p[1]
  if h1 and h1.hop and h1.hop.once and h1.z and myZ and math.abs(h1.z - myZ) >= 2 and D.Dist(here, h1) < 1.5 and not (IsFalling and IsFalling())
    and N.PutOnFloor(here, h1.z) and fol then myZ = fol.z or h1.z end
  local function onLevel(n) return n.lift or not (myZ and n.z) or math.abs(n.z - myZ) < 4 end   -- (a lift stop: by its level, below)
  -- off a lift at its other level: its stop (and anything before it) is behind you at once - it waited for the
  -- straight-walk check, which looked for the floor the ride began on, and the arrow pointed back at the lift
  -- (user: "took way too long to redirect the route forward after exiting the lift")
  if p and #p > 1 then
    for k = 1, math.min(#p - 1, 4) do
      local n = p[k]
      if n.lift and not atLift(n) and D.Dist(here, n) < 20 then
        for _ = 1, k do table.remove(p, 1) end
        if e then e.chk = nil end
        break
      end
    end
  end
  -- (on the walking map the way to the next corner must be a straight walk on it too: under a low overhang the
  -- corner was dropped 2 yd early and the arrow turned into it)
  local function walkable(n)
    if not meshed or n.hop then return true end      -- (a hop: off the walking map, by the points of the way itself)
    local keepZ = myZ and function(z) return math.abs(z - myZ) < 2.5 end or nil
    return Mh.Clear(here.i, here.x, here.y, n.x, n.y, keepZ, n.z)
  end
  -- (a way that goes past drawn walls - they left no other: they don't hold its corners up either)
  local function wallTo(q) return not q.pastWall and hitsWall(here.i, here.x, here.y, q.x, q.y) ~= nil end
  while p and #p > 1 and D.Dist(here, p[1]) < (meshed and 2.5 or reach) and onLevel(p[1]) and not atLift(p[1])
    and not wallTo(p[2]) and walkable(p[2]) do
    table.remove(p, 1)
  end
  -- corners already behind you (the way was worked out a little way back - in the background, or before
  -- you moved on): dropped once you're nearer the next one than they are, and the way to it is clear,
  -- so the line doesn't loop back behind you and the arrow doesn't point back at them
  while p and #p > 1 and not meshed do
    local a, b = p[1], p[2]
    if not atLift(a) and D.Dist(here, b) < D.Dist(a, b) and D.Dist(here, a) < (tight and 20 or 120)
      and not hitsWall(here.i, here.x, here.y, b.x, b.y) then
      table.remove(p, 1)
    else
      break
    end
  end
  -- on the walking map, always from where you are: the furthest corner (of the next six, within 150 yd) you can
  -- walk to in a straight line is the one aimed at - every corner before it is behind you; and when even the
  -- first one is out of a straight walk (you went another way) the route is worked out again from here
  -- (user: "a lot of hang time in the route lines, I shouldn't be able to pass the line, it should always be
  -- directing me from where I am")
  -- (checked again only once you've moved half a yard: the arrow asks 20 times a second)
  local moved = not (e and e.chk and e.chkP == p and D.Dist(here, e.chk) < 0.5)
  if p and #p > 0 and meshed and moved then
    if e then e.chk, e.chkP = { i = here.i, x = here.x, y = here.y }, p end
    -- (your floor: the next corner's, give or take a flight of stairs - the route knows each corner's height;
    -- without it a straight line along the canal under the Trade Quarter counted as a straight walk up top)
    -- (your own floor when it is followed: only a walk from there counts - not one along the walkway over you)
    local keep
    local ref = p[1].z
    if myZ then keep = function(z) return math.abs(z - myZ) < 2.5 end
    elseif ref then keep = function(z) return math.abs(z - ref) < 7 end
    elseif here.fz then keep = function(z) return z < here.fz + 25 end
    elseif here.top then keep = function(z) return z > -20 end end
    local far = 0
    -- (a way round a town: no short cut through it either - one only where it has no more yards in there than the way itself)
    local zone = p.round and Q.Danger and Q.Danger.Zone(here.i, to)
    local along = zone and zone(here.x, here.y, p[1].x, p[1].y)
    for k = 2, math.min(#p, 7) do
      if atLift(p[k - 1]) or D.Dist(here, p[k]) > 150 then break end
      local c = p[k]
      if zone then along = along + zone(p[k - 1].x, p[k - 1].y, c.x, c.y) end
      if (not zone or zone(here.x, here.y, c.x, c.y) <= along + 1) and Mh.Clear(here.i, here.x, here.y, c.x, c.y, keep, c.z) and not wallTo(c) then far = k - 1 end
    end
    for _ = 1, far do table.remove(p, 1) end
    local first = p[1]
    if e and first and D.Dist(here, first) > 6 and now - e.at > 1.5 and not atLift(first)
      -- (on a hop you're off the walking map, that's how it goes; fallen off it, lower than both its ends: again from there)
      and not (first.hop and (not myZ or myZ > math.min(first.z or 1e9, first.hop[3], first.hop[#first.hop]) - 3.5))
      and not Mh.Clear(here.i, here.x, here.y, first.x, first.y, keep, first.z) and not Mh.missed then
      e.at = -1e9                     -- (stale: searched again on the next call)
    end
  end
  if MhQ then MhQ.noSync = false end
  return p
end

-- what to do at a hop on the way (NavMesh.lua: M.OWN), from 8 yards before it; and on the way to it, where that has a name
function N.HopHint(here, p)
  if not (here and p and p[1] and not p.pending) then return nil end
  local at, a = 0, here
  for k = 1, math.min(#p, 8) do
    local q = p[k]
    if q.i and q.i ~= here.i or q.lift then return nil end
    at = at + D.Dist(a, q)
    if at > 80 then return nil end
    local L = q.hop
    if L and L.say then
      local from = at - math.sqrt((L[4] - L[1]) ^ 2 + (L[5] - L[2]) ^ 2)     -- (its near end)
      if from <= 8 then return L.say end
      return L.lead and from <= L.lead[2] and L.lead[1] or nil
    end
    a = q
  end
end

-- the point the arrow should aim at right now
function N:Next(here, to)
  local p = N:Route(here, to)
  return p and p[1] or to
end

Q:Command("zone", "the zone / sub-zone ForeverDB's borders put you in, and the border crossings known", function()
  local pos = D:PlayerPos()
  if not pos then Q:Print(L["no position here."]); return end
  local z, s = D:ZoneAt(pos.i, pos.x, pos.y), D:SubZoneAt(pos.i, pos.x, pos.y)
  if z == nil then Q:Print(L["ForeverDB has no zone borders for this continent (update ForeverDB)."]); return end
  local function nm(id)
    local n = id and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
    return (n or "?") .. " (" .. tostring(id) .. ")"
  end
  local mine, all = 0, 0
  for _, l in pairs(EverArrowCollect and EverArrowCollect.zcross and EverArrowCollect.zcross[pos.i] or {}) do mine = mine + #l / 2 end
  for _, l in pairs(D.db.zcross and D.db.zcross[pos.i] or {}) do all = all + #l / 2 end
  Q:Print(L("zone %s%s. Border crossings on this continent: %d you walked, %d from ForeverDB.", 
    z == 0 and "none (outside every zone)" or nm(z), s and (", sub-zone " .. nm(s)) or "", mine, all))
end)

-- ------------------------------------------------------------------ learning the ground (Questicus' Collect.lua)
-- where you walk becomes known ground for the pathing; kept per continent, capped
local TRAIL_MAX = 30000
local trailN = 0
-- (those of every session count)
Q:On("IN_READY", function()
  local n = 0
  for _, t in pairs(EverArrowCollect and type(EverArrowCollect.trail) == "table" and EverArrowCollect.trail or {}) do
    if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
  end
  trailN = n
end)
local walker = CreateFrame("Frame")
local wacc = 0
walker:SetScript("OnUpdate", function(_, el)
  wacc = wacc + el
  if wacc < 2 then return end
  wacc = 0
  if not (Q.db and Q.db.collect ~= false and EverArrowCollect and D:Ready()) then return end
  if (IsFlying and IsFlying()) or (UnitOnTaxi and UnitOnTaxi("player")) then return end
  local pos = D:PlayerPos()
  if not pos or not pos.i then return end
  local k = N:Walked(pos)
  if not k then return end
  local c = EverArrowCollect
  c.trail = c.trail or {}
  local t = c.trail[pos.i]
  if not t then t = {}; c.trail[pos.i] = t end
  if not t[k] and trailN < TRAIL_MAX then t[k] = 1; trailN = trailN + 1 end
end)
