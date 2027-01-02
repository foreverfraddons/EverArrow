-- EverArrow: walking paths on ForeverDB_Nav, the navmesh built from WoW Forever's own world (ground, buildings,
-- bridges, rocks and trees, every floor) with Recast. Also the reference reader for EverArrow / Questicus:
-- copy it freely.
--
-- ForeverDBNav[mapID] = { v = 1, o = 17066.67, tile = 533.333, tiles = { ["tx_ty"] = "<string>" } }
-- A tile string (base 64, 6 bits a char, low first):
--   nv (3) np (3) zbase + 2048 (3)
--   nv x [ x (2) y (2): half yards from the tile's north / east edge; z (3): half yards above zbase ]
--   (polygons' vertex indices are 2 characters, 3 when the tile has more than 4,095 vertices)
--   np x [ area + (corners - 3) * 4 (1): area 1 ground, 2 deep water (swim), 3 road; corners x vertex (2) ]
-- World X = o - ty * tile - x / 2, Y = o - tx * tile - y / 2. Polygons sharing an edge are neighbours; across
-- tile edges, edges on the same line that overlap (and are within a step's height) join.
local I = EverArrow
local M = {}
I.Mesh = M

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DEC = {}
for k = 1, 64 do DEC[B64:byte(k)] = k - 1 end
local byte, floor, sqrt, huge = string.byte, math.floor, math.sqrt, math.huge

M.COST = { [1] = 1, [2] = 3, [3] = 1, [4] = 1.3 }   -- per yard: ground, swimming, road, ground better gone round (M.SLOW)
-- ground a way takes only when there's no other about as short: { x0, x1, y0, y1, z0, z1 }. The orcs' halls up to Blackrock Spire's portal: from
-- Burning Steppes as long as the way up the chain, but full of them (user 2026-12-29: "use the chain shortcut")
M.SLOW = { [0] = { { -7640, -7500, -1300, -1248, 230, 282 } } }
M.ROAD_BIAS = 0.4                        -- with roads preferred, a road yard costs this much of a ground yard
M.MAX_NODES = 40000                      -- polygons looked at before giving up (a long way: a straight line)

local tiles = {}                         -- [inst] = { [tileKey] = tile }

-- the data: ForeverDB_Nav (load on demand), else nothing
-- (the two continents: ForeverDB_Nav; dungeons, raids and battlegrounds: ForeverDB_Nav_Instances, loaded only once
-- you are in one - each tried once, again after a fight)
local triedAddon = {}
local function data(inst)
  local d = ForeverDBNav and ForeverDBNav[inst]
  if d then return d end
  local addon = (inst == 0 or inst == 1) and "ForeverDB_Nav" or "ForeverDB_Nav_Instances"
  if triedAddon[addon] then return nil end
  if InCombatLockdown and InCombatLockdown() then return nil end
  triedAddon[addon] = true
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if load then pcall(load, addon) end
  return ForeverDBNav and ForeverDBNav[inst]
end
function M.Has(inst) return data(inst) ~= nil end
function M.Forget() wipe(tiles); wipe(triedAddon); if M._forgetUsed then M._forgetUsed() end end

local function num(s, p, n)
  local v, m = 0, 1
  for k = 0, n - 1 do v = v + DEC[byte(s, p + k)] * m; m = m * 64 end
  return v
end

local function tileKey(tx, ty) return tx * 64 + ty end

-- decode one tile -> { tx, ty, X1, Y1, vx, vy, vz, pa, ps, pn, pi, cx, cy, cz, nb, bucket }
-- (a search in the background passes its tick: unpacking a big tile takes tens of ms, so it pauses
-- inside that too)
-- (R-19: only for the search it belongs to - another one, run while this one pauses, has its own or none; it used to switch this one's off,
-- and the rest of it ran in one go)
local liveTick, liveCo
local function breathe() if liveTick and coroutine.running() == liveCo then liveTick() end end
function M.PolyKey(x, y, z) return floor(x * 2 + 0.5) .. "," .. floor(y * 2 + 0.5) .. "," .. floor(z * 2 + 0.5) end
local function decode(inst, tx, ty)
  local d = data(inst)
  local s = d and d.tiles[tx .. "_" .. ty]
  if not s then return false end
  local T = d.tile
  local X1, Y1 = d.o - ty * T, d.o - tx * T
  local nv, np, zb = num(s, 1, 3), num(s, 4, 3), num(s, 7, 3) - 2048
  local iw = nv > 4095 and 3 or 2   -- vertex index width: 3 characters in tiles with more than 4,095 vertices
  local p = 10
  local vx, vy, vz = {}, {}, {}
  for k = 1, nv do
    vx[k] = X1 - num(s, p, 2) / 2
    vy[k] = Y1 - num(s, p + 2, 2) / 2
    vz[k] = zb + num(s, p + 4, 3) / 2
    p = p + 7
    if k % 300 == 0 then breathe() end
  end
  local pa, ps, pn, pi = {}, {}, {}, {}
  local slow = M.SLOW[inst]
  local cx, cy, cz, pr = {}, {}, {}, {}
  local edge = {}
  local ne = {}                  -- [ps[k] + j - 1] = the polygon across corner j's edge (0 = none): flat, no tables
  local bucket = {}
  local BS = T / 16
  for k = 1, np do
    if k % 100 == 0 then breathe() end
    local h = DEC[byte(s, p)]; p = p + 1
    local area, n = h % 4, floor(h / 4) + 3
    pa[k], ps[k], pn[k] = area, #pi + 1, n
    local sx, sy, sz = 0, 0, 0
    local x0, x1, y0, y1 = huge, -huge, huge, -huge
    for j = 1, n do
      local v = num(s, p, iw) + 1; p = p + iw
      pi[#pi + 1] = v
      sx, sy, sz = sx + vx[v], sy + vy[v], sz + vz[v]
      if vx[v] < x0 then x0 = vx[v] end; if vx[v] > x1 then x1 = vx[v] end
      if vy[v] < y0 then y0 = vy[v] end; if vy[v] > y1 then y1 = vy[v] end
    end
    cx[k], cy[k], cz[k] = sx / n, sy / n, sz / n
    -- (how far its corners reach from its middle: a cheap "too far" before measuring to its edges)
    local rr2 = 0
    for j = ps[k], ps[k] + n - 1 do
      local v = pi[j]
      local d2 = (vx[v] - cx[k]) ^ 2 + (vy[v] - cy[k]) ^ 2
      if d2 > rr2 then rr2 = d2 end
    end
    pr[k] = sqrt(rr2)
    if slow and pa[k] == 1 then
      for _, b in ipairs(slow) do if cx[k] > b[1] and cx[k] < b[2] and cy[k] > b[3] and cy[k] < b[4] and cz[k] > b[5] and cz[k] < b[6] then pa[k] = 4 end end
    end
    -- neighbours inside the tile: the same edge (two vertices)
    for j = 1, n do
      local slot = ps[k] + j - 1
      local a, b = pi[slot], pi[ps[k] + (j % n)]
      local ek = a < b and a * 65536 + b or b * 65536 + a
      local o = edge[ek]
      if o then
        ne[slot] = floor(o / 8)
        ne[ps[floor(o / 8)] + (o % 8)] = k
        edge[ek] = nil
      else
        ne[slot] = 0
        edge[ek] = k * 8 + (j - 1)
      end
    end
    -- buckets (16 x 16 a tile) for finding the polygon under a spot
    local r0, r1 = floor((X1 - x1) / BS), floor((X1 - x0) / BS)
    local q0, q1 = floor((Y1 - y1) / BS), floor((Y1 - y0) / BS)
    for r = math.max(0, r0), math.min(15, r1) do
      for q = math.max(0, q0), math.min(15, q1) do
        local bk = r * 16 + q
        local l = bucket[bk]; if not l then l = {}; bucket[bk] = l end
        l[#l + 1] = k
      end
    end
  end
  -- the bare terrain under a city (Under.lua): in the game's files, but nobody can stand there. Out of the buckets, joined to nothing
  local dead
  local hid = M.HIDDEN and M.HIDDEN[inst] and M.HIDDEN[inst][tx .. "_" .. ty]
  if hid then
    dead = {}
    for k = 1, np do
      if k % 100 == 0 then breathe() end
      if hid[M.PolyKey(cx[k], cy[k], cz[k])] then dead[k] = true end
    end
    for k = 1, np do
      if k % 300 == 0 then breathe() end
      for j = ps[k], ps[k] + pn[k] - 1 do if dead[k] or dead[ne[j]] then ne[j] = 0 end end
    end
    breathe()
    for bk, l in pairs(bucket) do
      local l2 = {}
      for _, k in ipairs(l) do if not dead[k] then l2[#l2 + 1] = k end end
      bucket[bk] = l2
    end
  end
  -- openings that are none in the game (Under.lua M.SHUT): the polygons on both sides stay, but nobody goes from one to the other
  local shut = M.SHUT and M.SHUT[inst] and M.SHUT[inst][tx .. "_" .. ty]
  if shut then
    local function at(v, x, y) return math.abs(vx[v] - x) < 0.3 and math.abs(vy[v] - y) < 0.3 end
    for k = 1, np do
      if k % 300 == 0 then breathe() end
      local n, s0 = pn[k], ps[k]
      for j = 1, n do
        if ne[s0 + j - 1] and ne[s0 + j - 1] > 0 then
          local a, b = pi[s0 + j - 1], pi[s0 + (j % n)]
          for _, e in ipairs(shut) do
            if at(a, e[1], e[2]) and at(b, e[3], e[4]) or at(b, e[1], e[2]) and at(a, e[3], e[4]) then ne[s0 + j - 1] = 0 end
          end
        end
      end
    end
  end
  return { inst = inst, tx = tx, ty = ty, X1 = X1, Y1 = Y1, T = T, dead = dead, vx = vx, vy = vy, vz = vz, pa = pa, ps = ps, pn = pn,
           pi = pi, cx = cx, cy = cy, cz = cz, pr = pr, ne = ne, bucket = bucket, np = np, cross = {} }
end

-- tiles unpacked ahead of need (M.Ahead), waiting for getTile: [inst][key] = tile
local early, nEarly, earlyOrder = {}, 0, {}
-- (at most MAX_TILES unpacked - ~0.3 MB each - the least recently used go first)
M.MAX_TILES = 40
local used, nUsed, clock = {}, 0, 0
local function getTile(inst, tx, ty)
  local t = tiles[inst]; if not t then t = {}; tiles[inst] = t end
  local k = tileKey(tx, ty)
  local v = t[k]
  if v == nil then
    -- (unpacked ahead already - M.Ahead, a little each frame - else now)
    local e = early[inst]
    if e and e[k] ~= nil then v = e[k]; e[k] = nil; nEarly = nEarly - 1
    elseif M.noSync then
      -- (asked from the arrow's every-frame work - its checks, following your floor: not unpacked here, a hitch;
      -- asked ahead instead, and taken as not there for now)
      M.missed = true
      if M.AheadTile then M.AheadTile(inst, tx, ty) end
      return nil
    else
      v = decode(inst, tx, ty)
      -- (it can pause: somebody else may have unpacked this one meanwhile, or all were put away)
      if t[k] ~= nil then v = t[k]; if v then clock = clock + 1; used[v] = clock end return v or nil end
      if tiles[inst] ~= t then return v or nil end
    end
    t[k] = v
    if v then
      nUsed = nUsed + 1
      if nUsed > M.MAX_TILES then
        local oi, ok, ot
        for i2, list in pairs(tiles) do
          for k2, u in pairs(list) do
            if u and used[u] and (not ot or used[u] < ot) then oi, ok, ot = i2, k2, used[u] end
          end
        end
        if ok then used[tiles[oi][ok]] = nil; tiles[oi][ok] = nil; nUsed = nUsed - 1 end
      end
    end
  end
  if v then clock = clock + 1; used[v] = clock end
  return v or nil
end
M.Tile = getTile
-- the walking map's edges where it ends (walls, ledges, drops) - the shape of a place to draw it with, on a map of
-- its own where the game gives none (inside dungeons: user 2026-12-14 "Add position tracking for dungeon, using our
-- navmesh and questicus maps"). -> list of { ax, ay, az, bx, by, bz } (an edge on a tile's border is left out: the
-- tile beside it may go on). Every tile of the place is unpacked: call out of combat, once per place.
function M.Outline(inst)
  local d = data(inst)
  if not d then return nil end
  local out = {}
  for key in pairs(d.tiles) do
    local tx, ty = key:match("^(%-?%d+)_(%-?%d+)$")
    local t = tx and getTile(inst, tonumber(tx), tonumber(ty))
    if t then
      local T = t.T
      for k = 1, t.np do
        local n, s0 = t.pn[k], t.ps[k]
        for j = 0, n - 1 do
          if (t.ne[s0 + j] or 0) == 0 then
            local a, b = t.pi[s0 + j], t.pi[s0 + ((j + 1) % n)]
            local ax, ay, bx, by = t.vx[a], t.vy[a], t.vx[b], t.vy[b]
            local onBorder = (math.abs(ax - t.X1) < 0.6 and math.abs(bx - t.X1) < 0.6)
              or (math.abs(ax - (t.X1 - T)) < 0.6 and math.abs(bx - (t.X1 - T)) < 0.6)
              or (math.abs(ay - t.Y1) < 0.6 and math.abs(by - t.Y1) < 0.6)
              or (math.abs(ay - (t.Y1 - T)) < 0.6 and math.abs(by - (t.Y1 - T)) < 0.6)
            if not onBorder then out[#out + 1] = { ax, ay, t.vz[a], bx, by, t.vz[b] } end
          end
        end
      end
    end
  end
  return out
end
M._forgetUsed = function() wipe(used); nUsed = 0; wipe(early); nEarly = 0; wipe(earlyOrder) end

-- ---------------------------------------------------------------- unpacking ahead, a little each frame
-- Unpacking a tile takes 10-25 ms: done when you first step onto it, a hitch every 500 yd or so of new ground. Asked
-- ahead (M.Ahead: the tile you're on and the ones within a margin of its edges), they're unpacked in the background
-- (M.AheadStep: a couple of ms a frame) and are ready when you get there.
local aheadQ, aheadJob = {}, nil
local function isReady(inst, tx, ty)
  local t = tiles[inst]
  local k = tileKey(tx, ty)
  return (t and t[k] ~= nil) or (early[inst] and early[inst][k] ~= nil)
end
-- the tile under a spot unpacked (or ready to be)?
function M.Ready(inst, x, y)
  local d = data(inst)
  if not d then return true end
  local tx, ty = floor((d.o - y) / d.tile), floor((d.o - x) / d.tile)
  if not d.tiles[tx .. "_" .. ty] then return true end            -- (no tile there: nothing to unpack)
  return isReady(inst, tx, ty)
end
function M.Ahead(inst, x, y, margin)
  local d = data(inst)
  if not d then return end
  margin = margin or 80
  local T = d.tile
  local seen = {}
  for _, o in ipairs({ { 0, 0 }, { margin, 0 }, { -margin, 0 }, { 0, margin }, { 0, -margin },
      { margin, margin }, { margin, -margin }, { -margin, margin }, { -margin, -margin } }) do
    local px, py = x + o[1], y + o[2]
    local tx, ty = floor((d.o - py) / T), floor((d.o - px) / T)
    local key = tx .. "_" .. ty
    if not seen[key] and d.tiles[key] and not isReady(inst, tx, ty) then
      seen[key] = true
      local dup = aheadJob and aheadJob.inst == inst and aheadJob.tx == tx and aheadJob.ty == ty
      for _, q in ipairs(aheadQ) do if q.inst == inst and q.tx == tx and q.ty == ty then dup = true; break end end
      if not dup then aheadQ[#aheadQ + 1] = { inst = inst, tx = tx, ty = ty, first = (o[1] == 0 and o[2] == 0) } end
    end
  end
  -- (the one under you first)
  table.sort(aheadQ, function(a, b) return (a.first and 1 or 0) > (b.first and 1 or 0) end)
end
function M.AheadBusy() return aheadJob ~= nil or #aheadQ > 0 end
-- the tile under a spot, asked first (put away since it was asked ahead, or never asked)
function M.AheadAt(inst, x, y)
  local d = data(inst)
  if not d then return end
  local tx, ty = floor((d.o - y) / d.tile), floor((d.o - x) / d.tile)
  if d.tiles[tx .. "_" .. ty] then M.AheadTile(inst, tx, ty) end
end
function M.AheadTile(inst, tx, ty)
  if isReady(inst, tx, ty) then return end
  if aheadJob and aheadJob.inst == inst and aheadJob.tx == tx and aheadJob.ty == ty then return end
  for _, q in ipairs(aheadQ) do if q.inst == inst and q.tx == tx and q.ty == ty then return end end
  table.insert(aheadQ, 1, { inst = inst, tx = tx, ty = ty, first = true })
end
-- work on the queue for about ms milliseconds
function M.AheadStep(ms)
  ms = ms or 2
  local clockF = debugprofilestop or function() return os.clock() * 1000 end
  local t0 = clockF()
  while true do
    if not aheadJob then
      local q = table.remove(aheadQ, 1)
      if not q then return end
      if not isReady(q.inst, q.tx, q.ty) then
        q.co = coroutine.create(function() return decode(q.inst, q.tx, q.ty) end)
        aheadJob = q
      end
    end
    if aheadJob then
      local saved, savedCo = liveTick, liveCo
      liveTick, liveCo = function() if clockF() - t0 > ms then coroutine.yield() end end, aheadJob.co
      local ok, res = coroutine.resume(aheadJob.co)
      liveTick, liveCo = saved, savedCo
      if not ok or coroutine.status(aheadJob.co) == "dead" then
        local j = aheadJob
        aheadJob = nil
        local t = tiles[j.inst]
        local k = tileKey(j.tx, j.ty)
        -- (kept unless meanwhile unpacked the other way; a handful at most waiting - the oldest goes)
        if ok and not (t and t[k] ~= nil) then
          early[j.inst] = early[j.inst] or {}
          if early[j.inst][k] == nil then
            early[j.inst][k] = res or false; nEarly = nEarly + 1
            earlyOrder[#earlyOrder + 1] = { j.inst, k }
            while nEarly > 8 and #earlyOrder > 0 do
              local o = table.remove(earlyOrder, 1)
              if early[o[1]] and early[o[1]][o[2]] ~= nil then early[o[1]][o[2]] = nil; nEarly = nEarly - 1 end
            end
          end
        end
      end
    end
    if clockF() - t0 > ms then return end
  end
end

local function tileOf(inst, x, y)
  local d = data(inst)
  if not d then return nil end
  return floor((d.o - y) / d.tile), floor((d.o - x) / d.tile)
end

-- inside a convex polygon (either winding)
local function inside(t, k, x, y)
  local n, s0 = t.pn[k], t.ps[k]
  local pos, neg = false, false
  for j = 0, n - 1 do
    local a, b = t.pi[s0 + j], t.pi[s0 + ((j + 1) % n)]
    local c = (t.vx[b] - t.vx[a]) * (y - t.vy[a]) - (t.vy[b] - t.vy[a]) * (x - t.vx[a])
    if c > 0.01 then pos = true elseif c < -0.01 then neg = true end
    if pos and neg then return false end
  end
  return true
end

-- is this height the bare terrain under a city (Under.lua)? Heights learned while a floor there was still followed say so. By its outlines
-- (R-18, ForeverDB chat 2026-12-25): the walking map from navmesh N-6 on hasn't got that ground any more
local CELL = 16
local under = {}                    -- [map] = { [cell] = { corners, ... } }, read the first time it's asked for
local function underAt(inst, x, y)
  local u = M.BARE and M.BARE[inst]
  if not u or x < u[1] or y < u[2] or x > u[3] or y > u[4] then return nil end
  local g = under[inst]
  if not g then
    g = {}
    under[inst] = g
    for line in u[5]:gmatch("[^;]+") do
      local p, a, b, c = {}, 0, 0, 0
      local x0, x1, y0, y1 = huge, -huge, huge, -huge
      for dx, dy, dz in line:gmatch("(-?%d+),(-?%d+),(-?%d+)") do
        a, b, c = a + dx, b + dy, c + dz
        p[#p + 1], p[#p + 2], p[#p + 3] = a / 10, b / 10, c / 10
        x0, x1, y0, y1 = math.min(x0, a / 10), math.max(x1, a / 10), math.min(y0, b / 10), math.max(y1, b / 10)
      end
      for cx = floor(x0 / CELL), floor(x1 / CELL) do
        for cy = floor(y0 / CELL), floor(y1 / CELL) do
          local id = cx * 4096 + cy
          g[id] = g[id] or {}
          table.insert(g[id], p)
        end
      end
    end
  end
  return g[floor((x - u[1]) / CELL) * 4096 + floor((y - u[2]) / CELL)], x - u[1], y - u[2]
end
-- the height of an outline (convex, corners x, y, z one after the other) at x, y; nil outside it
local function heightIn(p, x, y)
  for j = 4, #p - 5, 3 do
    local ax, ay, bx, by, cx, cy = p[1], p[2], p[j], p[j + 1], p[j + 3], p[j + 4]
    local det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if det ~= 0 then
      local u = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / det
      local v = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / det
      if u >= -0.001 and v >= -0.001 and u + v <= 1.001 then return u * p[3] + v * p[j + 2] + (1 - u - v) * p[j + 5] end
    end
  end
end
function M.FakeHeight(inst, x, y, z)
  if not z then return false end
  local list, ux, uy = underAt(inst, x, y)
  local fake = false
  for _, p in ipairs(list or {}) do
    local h = heightIn(p, ux, uy)
    if h and math.abs(h - z) < 3 then fake = true break end
  end
  if not fake then return false end
  -- (a real floor at that height as well: not fake. Without the map here nobody can tell)
  local tx, ty = tileOf(inst, x, y)
  local t = tx and getTile(inst, tx, ty)
  if not t then return false end
  local BS = t.T / 16
  for _, k in ipairs(t.bucket[floor((t.X1 - x) / BS) * 16 + floor((t.Y1 - y) / BS)] or {}) do
    if inside(t, k, x, y) and math.abs((M.HeightAt(t, k, x, y) or t.cz[k]) - z) < 3 then return false end
  end
  return true
end

-- shortest distance from a spot to a polygon's edges (0 inside)
local function edgeDist(t, k, x, y)
  if inside(t, k, x, y) then return 0 end
  local n, s0 = t.pn[k], t.ps[k]
  local best = huge
  for j = 0, n - 1 do
    local a, b = t.pi[s0 + j], t.pi[s0 + ((j + 1) % n)]
    local ax, ay, bx, by = t.vx[a], t.vy[a], t.vx[b], t.vy[b]
    local dx, dy = bx - ax, by - ay
    local l2 = dx * dx + dy * dy
    local u = l2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / l2)) or 0
    local d = sqrt((ax + u * dx - x) ^ 2 + (ay + u * dy - y) ^ 2)
    if d < best then best = d end
  end
  return best
end

-- every polygon under a spot (one per floor), or the nearest within 40 yd -> list of { id, tile, polygon }
-- (z given: only the floor closest to it)
-- (exact: only what is within `snap` - else, off the map, the nearest polygon wherever its middle is: a rock's top 30 yd off)
-- (over Blackrock Mountain's hall the map has the mountain's outer slopes too, 344 to 770 high: nobody gets up there - no way leads to any of them -
-- and inside, after a /reload, one of them was taken for your floor)
M.ROOFS = { { 0, -7690, -7440, -1300, -980, 330 } }
local function roofOver(inst, x, y)
  for _, r in ipairs(M.ROOFS) do if r[1] == inst and x > r[2] and x < r[3] and y > r[4] and y < r[5] then return r[6] end end
end
function M.Candidates(inst, x, y, z, snap, exact)
  local tx, ty = tileOf(inst, x, y)
  if not tx then return nil end
  local t = getTile(inst, tx, ty)
  if not t then return nil end
  local BS = t.T / 16
  local r, q = floor((t.X1 - x) / BS), floor((t.Y1 - y) / BS)
  local out = {}
  local best, bz
  local roof = roofOver(inst, x, y)
  for _, k in ipairs(t.bucket[r * 16 + q] or {}) do
    if inside(t, k, x, y) and not (roof and t.cz[k] > roof) then
      out[#out + 1] = { tileKey(tx, ty) * 65536 + k, t, k }
      -- (the floor nearest z at this very spot - its own height here, not its middle's: out in the open a polygon
      -- can be 30 yd across on a slope)
      if z then
        local hz = M.HeightAt(t, k, x, y) or t.cz[k]
        if not bz or math.abs(hz - z) < bz then best, bz = #out, math.abs(hz - z) end
      end
    end
  end
  -- (a floor far above / below the height asked for isn't this spot's: a vendor standing just off the walking map
  -- by a wall would otherwise get the roof over it - 2026-12-15, navmesh v4 walls; the near search below then
  -- finds the floor at its height)
  if best and bz <= 6 then return { out[best] } end
  if #out > 0 and not z then return out end
  -- not on the mesh (a vendor behind a counter, a vein in the cliff foot): every polygon within 12 yd, on every
  -- floor, nearest first (the search picks the one that connects)
  local near = {}
  for dr = -1, 1 do for dq = -1, 1 do
    local rr, qq = r + dr, q + dq
    if rr >= 0 and rr < 16 and qq >= 0 and qq < 16 then
      local lim0 = snap or 12
      for _, k in ipairs(t.bucket[rr * 16 + qq] or {}) do
        local dx, dy, lim = t.cx[k] - x, t.cy[k] - y, lim0 + t.pr[k]
        if dx * dx + dy * dy <= lim * lim and not (roof and t.cz[k] > roof) then
          local d = edgeDist(t, k, x, y)
          if d <= lim0 then near[#near + 1] = { tileKey(tx, ty) * 65536 + k, t, k, d } end
        end
      end
    end
  end end
  if #near == 0 then
    if best then return { out[best] } end
    if snap and exact then return nil end
    local id, t2, k2 = M.Locate(inst, x, y, z)
    if id then return { { id, t2, k2 } } end
    return nil
  end
  -- (with a height: the floor at that height first - a few yards across beats a roof right overhead; and only floors at it when
  -- there are any: the ground under a zeppelin's platform isn't the platform)
  if z then
    local at = {}
    for _, n in ipairs(near) do if math.abs((M.HeightAt(n[2], n[3], x, y) or n[2].cz[n[3]]) - z) <= 6 then at[#at + 1] = n end end
    if #at > 0 then near = at end
    for _, n in ipairs(near) do
      local hz = n[2].cz[n[3]]
      n[4] = n[4] + math.max(0, math.abs(hz - z) - 3) * 2
    end
  end
  table.sort(near, function(a, b) return a[4] < b[4] end)
  local res = {}
  for k = 1, math.min(8, #near) do res[k] = near[k] end
  return res
end

-- the polygon under a spot (z: closest floor to it when given, else the lowest), or the nearest within 40 yd
-- -> node id (tile key * 65536 + polygon), tile, polygon
function M.Locate(inst, x, y, z)
  local tx, ty = tileOf(inst, x, y)
  if not tx then return nil end
  local t = getTile(inst, tx, ty)
  if not t then return nil end
  local BS = t.T / 16
  local r, q = floor((t.X1 - x) / BS), floor((t.Y1 - y) / BS)
  local best, bz
  for _, k in ipairs(t.bucket[r * 16 + q] or {}) do
    if inside(t, k, x, y) then
      local hz = M.HeightAt(t, k, x, y) or t.cz[k]               -- (its own height at the spot)
      local dz = z and math.abs(hz - z) or hz
      if not best or dz < bz then best, bz = k, dz end
    end
  end
  if not best then
    local bd = 40 * 40
    for dr = -1, 1 do for dq = -1, 1 do
      for _, k in ipairs(t.bucket[(r + dr) * 16 + (q + dq)] or {}) do
        local d2 = (t.cx[k] - x) ^ 2 + (t.cy[k] - y) ^ 2
        if d2 < bd and (r + dr) >= 0 and (r + dr) < 16 and (q + dq) >= 0 and (q + dq) < 16 then best, bd = k, d2 end
      end
    end end
  end
  if not best then return nil end
  return tileKey(tx, ty) * 65536 + best, t, best
end

-- neighbours of a polygon across the tile's edges: edges lying on the tile's border line, matched with the next
-- tile's polygons whose edges lie on the same line and overlap (z within 3 yd)
-- (a tile's edges near one of its four sides, in order: found once, not again for every polygon on the other side of the line)
local function sideEdges(u, side)
  local all = u.sides
  if not all then all = {}; u.sides = all end
  local l = all[side]
  if l then return l end
  l = {}
  local flat = side == "n" or side == "s"
  local v, at = flat and u.vx or u.vy, (flat and u.X1 or u.Y1) - ((side == "s" or side == "w") and u.T or 0)
  for k = 1, u.np do
    if k % 200 == 0 then breathe() end
    if not (u.dead and u.dead[k]) then
      local n, s0 = u.pn[k], u.ps[k]
      for j = 0, n - 1 do
        local a, b = u.pi[s0 + j], u.pi[s0 + ((j + 1) % n)]
        if math.abs(v[a] - at) < 2 and math.abs(v[b] - at) < 2 then l[#l + 1] = k; l[#l + 1] = a; l[#l + 1] = b end
      end
    end
  end
  all[side] = l
  return l
end
local OTHER = { n = "s", s = "n", e = "w", w = "e" }
-- do two edges on a border meet, at `m` along it? Their heights right there, not their middles': an edge can be 350 yd long and fall 49 yd. (user
-- 2026-12-29, Deadmines: such a slope over the tunnel was joined to the portal's floor 23 yd under it; and about 3,500 places where the ground goes
-- on were walls.) 1.5: a slab in Blackrock Mountain lies 3 yd over a ramp. A long edge is straighter than the ground: up to 6 yd off when the middles agree
local function meet(v, z, a, b, v2, zz, a2, b2, m)
  local function at(p, q, zp, zq) return math.abs(q - p) < 1e-6 and (zp + zq) / 2 or zp + (zq - zp) * (m - p) / (q - p) end
  local d = math.abs(at(v[a], v[b], z[a], z[b]) - at(v2[a2], v2[b2], zz[a2], zz[b2]))
  return d < 1.5 or d < 6 and math.abs((z[a] + z[b]) / 2 - (zz[a2] + zz[b2]) / 2) < 3
end
local function borderLinks(t, k)
  local c = t.cross[k]
  if c then return c end
  c = {}
  if t.dead and t.dead[k] then t.cross[k] = c return c end
  local short
  local n, s0 = t.pn[k], t.ps[k]
  local T = t.T
  for j = 0, n - 1 do
    local a, b = t.pi[s0 + j], t.pi[s0 + ((j + 1) % n)]
    local ax, ay, bx, by = t.vx[a], t.vy[a], t.vx[b], t.vy[b]
    local side
    if math.abs(ax - t.X1) < 0.6 and math.abs(bx - t.X1) < 0.6 then side = "n"
    elseif math.abs(ax - (t.X1 - T)) < 0.6 and math.abs(bx - (t.X1 - T)) < 0.6 then side = "s"
    elseif math.abs(ay - t.Y1) < 0.6 and math.abs(by - t.Y1) < 0.6 then side = "e"
    elseif math.abs(ay - (t.Y1 - T)) < 0.6 and math.abs(by - (t.Y1 - T)) < 0.6 then side = "w" end
    if side then
      local ntx, nty = t.tx, t.ty
      if side == "n" then nty = nty - 1 elseif side == "s" then nty = nty + 1
      elseif side == "e" then ntx = ntx - 1 else ntx = ntx + 1 end
      local m0 = M.missed
      M.missed = nil
      local u = getTile(t.inst, ntx, nty)
      if M.missed then short = true end                    -- (there, just not unpacked now)
      M.missed = M.missed or m0
      if u then
        local horiz = side == "n" or side == "s"
        local lo, hi
        if horiz then lo, hi = math.min(ay, by), math.max(ay, by) else lo, hi = math.min(ax, bx), math.max(ax, bx) end
        local near = sideEdges(u, OTHER[side])
        for q = 1, #near, 3 do
          do
            local k2, a2, b2 = near[q], near[q + 1], near[q + 2]
            local on
            if horiz then on = math.abs(u.vx[a2] - ax) < 0.8 and math.abs(u.vx[b2] - ax) < 0.8
            else on = math.abs(u.vy[a2] - ay) < 0.8 and math.abs(u.vy[b2] - ay) < 0.8 end
            if on then
              local lo2, hi2
              if horiz then lo2, hi2 = math.min(u.vy[a2], u.vy[b2]), math.max(u.vy[a2], u.vy[b2])
              else lo2, hi2 = math.min(u.vx[a2], u.vx[b2]), math.max(u.vx[a2], u.vx[b2]) end
              local s, e = math.max(lo, lo2), math.min(hi, hi2)
              if e - s > 0.5 and meet(horiz and t.vy or t.vx, t.vz, a, b, horiz and u.vy or u.vx, u.vz, a2, b2, (s + e) / 2) then
                -- the portal: the overlap, on the line
                local p1x, p1y, p2x, p2y
                if horiz then p1x, p1y, p2x, p2y = ax, s, ax, e else p1x, p1y, p2x, p2y = s, ay, e, ay end
                -- (the next tile by its place, not the table: it may be dropped from the cache and unpacked again)
                c[#c + 1] = { tileKey(ntx, nty) * 65536 + k2, ntx, nty, k2, p1x, p1y, p2x, p2y }
              end
            end
          end
        end
      end
    end
  end
  if short then return c end      -- (not kept: the border would stay shut)
  t.cross[k] = c                  -- (whole: a pause above mustn't leave others a half filled one)
  return c
end

-- hand-made links (ForeverDBNav[map].links: { { x, y, z, x, y, z, ... }, ... } - a way the world's geometry has
-- but the walking map lost: narrow spiral stairs, tower stairs, bridge ends; walked through the world's own floors
-- by tools/navmesh/links) - either way along. Each end joins the polygon it stands on.
-- -> per tile: [polygon] = list of { link, reversed }
-- EverArrow's own ones, with a hop in them (user 2026-12-29: "The path to the spire needs to be fix to use the chain shortcut, up the chain, on
-- across the edge and on the balcony"). Points from the game's own model of the mountain (build 1.60.1.71619: floors up to 50 degrees, 1.7 yd of
-- head room; nothing solid in the way of a body 0.7 yd wide, 1.9 high), the way as the guides tell it. once: down a drop, not back up it. say: what the arrow says at it; lead: { text, yards } before that.
M.OWN = {
  [0] = {
    -- Blackrock Mountain: up the big chain (on the map already), off it before the stone dwarf's hand to the ground on its left, about 5 yd down;
    -- from there under the chain onto the ledge (on the map again)
    { -7483.0, -1163.6, 278.4, -7476.3, -1162.9, 273.2, once = true, say = "Jump off left, then under the chain", lead = { "Up the chain", 32 } },
    -- the ledge's end: a running jump over the edge, 3 yd down outside the wall's end, round it onto the balcony at the Spire's portal
    { -7521.8, -1209.4, 288.7, -7527.2, -1210.0, 285.4, -7531.5, -1213.2, 285.4, -7532.2, -1216.2, 285.8, once = true, say = "Jump down to the balcony",
      lead = { "Along the ledge", 75 } },
  },
  [1] = {
    -- Wailing Caverns, the outer cave (user 2026-12-29: "Fix wailing caverns and deadmines, even if you have to look it up online and handmake the
    -- paths"): round the broken ramp's hole on its north side. Collision-only faces fill the ramp's cracks, the map's builder leaves them out (N-7),
    -- so the ramp lay in two pieces. Measured with them (1.60.1.71619), clear for a body: a crack of 1.5 yd at -2122.5, a ledge of 1.3 yd at -2129
    { -576.5, -2104.5, 46.5, -572.0, -2108.0, 47.6, -569.0, -2111.0, 50.0, -567.4, -2112.6, 50.7, -566.8, -2114.2, 51.3, -567.6, -2115.4, 51.9,
      -567.6, -2119.0, 52.9, -567.3, -2121.3, 52.5, -567.3, -2123.7, 52.5, -569.2, -2125.3, 53.2, -571.2, -2127.2, 53.6, -573.4, -2129.6, 52.5,
      -574.6, -2130.4, 51.9, -576.0, -2131.0, 51.4 },
  },
}
local linkEnds = {}     -- [inst] = { [tileKey] = { { L, rev, x, y, z } } }
local function endsOf(inst)
  local e = linkEnds[inst]
  if e then return e end
  e = {}
  linkEnds[inst] = e
  local d = data(inst)
  if not d then return e end
  local all = {}
  for _, L in ipairs(d.links or {}) do all[#all + 1] = L end
  for _, L in ipairs(M.OWN[inst] or {}) do L.own = true; all[#all + 1] = L end
  for _, L in ipairs(all) do
    local n = #L
    if n >= 6 then
      for rev = 0, L.once and 0 or 1 do
        local x, y, z
        if rev == 0 then x, y, z = L[1], L[2], L[3] else x, y, z = L[n - 2], L[n - 1], L[n] end
        local tx, ty = floor((d.o - y) / d.tile), floor((d.o - x) / d.tile)
        local key = tileKey(tx, ty)
        local list = e[key]; if not list then list = {}; e[key] = list end
        list[#list + 1] = { L, rev == 1, x, y, z }
      end
    end
  end
  return e
end
M.LinkCount = function(inst) local d = data(inst); return d and d.links and #d.links or 0 end
-- the polygon of a tile a spot stands on (the floor nearest its height, within 4 yd)
local function polyAt(t, x, y, z)
  local BS = t.T / 16
  local r, q = floor((t.X1 - x) / BS), floor((t.Y1 - y) / BS)
  local best, bz
  for _, k in ipairs(t.bucket[r * 16 + q] or {}) do
    if inside(t, k, x, y) then
      local d = math.abs((M.HeightAt(t, k, x, y) or t.cz[k]) - z)      -- (its own height at the spot)
      if d < 4 and (not bz or d < bz) then best, bz = k, d end
    end
  end
  return best
end
local function linksOf(t, k)
  local lk = t.lk
  if not lk then
    lk = {}
    t.lk = lk
    for _, en in ipairs(endsOf(t.inst)[tileKey(t.tx, t.ty)] or {}) do
      local p = polyAt(t, en[3], en[4], en[5])
      if p then local l = lk[p]; if not l then l = {}; lk[p] = l end; l[#l + 1] = en end
    end
  end
  return lk[k]
end

-- every neighbour of node -> list of { id, tile, poly, p1x, p1y, p2x, p2y [, link] }
-- (a link: the crossing is its near end, a point; link = { points, reversed, length })
local function neighbours(t, k)
  local out = {}
  local base = tileKey(t.tx, t.ty) * 65536
  local n, s0 = t.pn[k], t.ps[k]
  for j = 1, n do
    local o = t.ne[s0 + j - 1]
    if o and o > 0 then
      local a, b = t.pi[s0 + j - 1], t.pi[s0 + (j % n)]
      out[#out + 1] = { base + o, t, o, t.vx[a], t.vy[a], t.vx[b], t.vy[b] }
    end
  end
  for _, e in ipairs(borderLinks(t, k)) do
    local u = getTile(t.inst, e[2], e[3])
    if u then out[#out + 1] = { e[1], u, e[4], e[5], e[6], e[7], e[8] } end
  end
  local ls = linksOf(t, k)
  if ls then
    local d = data(t.inst)
    for _, en in ipairs(ls) do
      local L, rev = en[1], en[2]
      local n = #L
      local fx, fy, fz
      if rev then fx, fy, fz = L[1], L[2], L[3] else fx, fy, fz = L[n - 2], L[n - 1], L[n] end
      local ftx, fty = floor((d.o - fy) / d.tile), floor((d.o - fx) / d.tile)
      local u = getTile(t.inst, ftx, fty)
      local k2 = u and polyAt(u, fx, fy, fz)
      if k2 then
        local len = L.len
        if not len then
          len = 0
          for j = 4, n, 3 do len = len + sqrt((L[j] - L[j - 3]) ^ 2 + (L[j + 1] - L[j - 2]) ^ 2 + (L[j + 2] - L[j - 1]) ^ 2) end
          L.len = len
        end
        out[#out + 1] = { tileKey(ftx, fty) * 65536 + k2, u, k2, en[3], en[4], en[3], en[4], { L, rev, len, fx, fy } }
      end
    end
  end
  return out
end

-- is the straight walk from A to B on the walking map - no wall, no edge, no gap on the way? (polygon to polygon
-- along the line; keep(z) picks the floors A may stand on - nil = any)
local function crossAt(ax, ay, dx, dy, s, best, p1x, p1y, p2x, p2y)
  local ex, ey = p2x - p1x, p2y - p1y
  local den = dx * ey - dy * ex
  if den > 1e-9 or den < -1e-9 then
    local qx, qy = p1x - ax, p1y - ay
    local u = (qx * ey - qy * ex) / den
    if u > s + 1e-6 and (not best or u < best) then
      local v = (qx * dy - qy * dx) / den
      local tol = 0.33 / math.max(0.33, sqrt(ex * ex + ey * ey))
      if v >= -tol and v <= 1 + tol then return u end
    end
  end
end
function M.Clear(inst, ax, ay, bx, by, keep, bz)
  -- (from a hair along the line: a route's corner lies on the mesh's edge, and from just outside a polygon the
  -- first crossing found would be the way in)
  local L = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
  if L > 1 then ax, ay = ax + (bx - ax) * 0.4 / L, ay + (by - ay) * 0.4 / L end
  local starts = M.Candidates(inst, ax, ay, nil, 2)
  if not starts then return false end
  -- (on a corner you're on an edge of your floor, a hair outside it by rounding: in a cave only the hill overhead was "right at the spot", none
  -- of it your floor, and the arrow hung on that corner - Wailing Caverns, 2026-12-29. Then the floor whose edge it is - no further: there may be a thin wall)
  if keep then
    local any
    for _, c in ipairs(starts) do if keep((M.HeightAt(c[2], c[3], ax, ay))) then any = true break end end
    if not any then
      local tx, ty = tileOf(inst, ax, ay)
      local t = tx and getTile(inst, tx, ty)
      local BS = t and t.T / 16
      for _, k in ipairs(t and t.bucket[floor((t.X1 - ax) / BS) * 16 + floor((t.Y1 - ay) / BS)] or {}) do
        if edgeDist(t, k, ax, ay) < 0.12 then starts[#starts + 1] = { 0, t, k } end
      end
    end
  end
  local dx, dy = bx - ax, by - ay
  for _, c in ipairs(starts) do
    local t, k = c[2], c[3]
    -- (the floors A may stand on, by their height at A - not their middle's, which on a slope is yards off)
    if not keep or keep((M.HeightAt(t, k, ax, ay))) then
      local s, steps = 0, 0
      while true do
        -- (B on this polygon, or within half a yard of it: corners of a route lie on the mesh's edges)
        local cdx, cdy, cr = t.cx[k] - bx, t.cy[k] - by, t.pr[k] + 0.5
        if cdx * cdx + cdy * cdy <= cr * cr and edgeDist(t, k, bx, by) < 0.5 and (not bz or math.abs(M.HeightAt(t, k, bx, by) - bz) < 4) then return true end
        steps = steps + 1
        if steps > 400 then break end
        -- the crossing the line leaves this polygon by (the furthest on, past where it came in)
        local best, bt, bk
        local n, s0, ne, pi, vx, vy = t.pn[k], t.ps[k], t.ne, t.pi, t.vx, t.vy
        for j = 0, n - 1 do
          local o = ne[s0 + j]
          if o and o > 0 then
            local a, b = pi[s0 + j], pi[s0 + ((j + 1) % n)]
            local u = crossAt(ax, ay, dx, dy, s, best, vx[a], vy[a], vx[b], vy[b])
            if u then best, bt, bk = u, t, o end
          end
        end
        for _, e in ipairs(borderLinks(t, k)) do
          local tu = getTile(t.inst, e[2], e[3])
          local u = tu and crossAt(ax, ay, dx, dy, s, best, e[5], e[6], e[7], e[8])
          if u then best, bt, bk = u, tu, e[4] end
        end
        if not best or best > 1.0001 then
          -- (B just off the mesh - a person behind a counter, a target inside a doorway: the line got to within
          -- 3 yd of it)
          if edgeDist(t, k, bx, by) < 3 and (1 - s) * math.sqrt(dx * dx + dy * dy) < 4 and (not bz or math.abs(M.HeightAt(t, k, bx, by) - bz) < 4) then return true end
          break
        end
        s, t, k = best, bt, bk
      end
    end
  end
  return false
end

-- min-heap (two arrays: node, key - no table per entry: a long search pushed hundreds of thousands)
local function push(h, n, f)
  local hn, hf = h.n, h.f
  local i = (h.size or 0) + 1
  h.size = i
  while i > 1 do
    local pp = floor(i / 2)
    if hf[pp] <= f then break end
    hn[i], hf[i] = hn[pp], hf[pp]; i = pp
  end
  hn[i], hf[i] = n, f
end
local function pop(h)
  local hn, hf = h.n, h.f
  local size = h.size or 0
  if size == 0 then return nil end
  local top = hn[1]
  local ln, lf = hn[size], hf[size]
  hn[size], hf[size] = nil, nil
  size = size - 1; h.size = size
  if size > 0 then
    local i = 1
    while true do
      local l = i * 2
      if l > size then break end
      local r = l + 1
      local m = (r <= size and hf[r] < hf[l]) and r or l
      if hf[m] >= lf then break end
      hn[i], hf[i] = hn[m], hf[m]; i = m
    end
    hn[i], hf[i] = ln, lf
  end
  return top
end

local function triarea(ax, ay, bx, by, cx, cy) return (bx - ax) * (cy - ay) - (cx - ax) * (by - ay) end

-- string pulling through the portals (simple stupid funnel)
local function funnel(sx, sy, ex, ey, portals)
  local pts = { { sx, sy } }
  local n = #portals
  local L, R = {}, {}
  for k = 1, n do L[k], R[k] = portals[k][1], portals[k][2] end
  L[n + 1], R[n + 1] = { ex, ey }, { ex, ey }
  local ax, ay = sx, sy
  local lx, ly, rx, ry = sx, sy, sx, sy
  local li, ri = 0, 0
  local i = 1
  local guard = 0
  while i <= n + 1 do
    guard = guard + 1
    if guard > 4 * (n + 2) then break end
    local nlx, nly, nrx, nry = L[i][1], L[i][2], R[i][1], R[i][2]
    local moved = false
    -- right side
    if triarea(ax, ay, rx, ry, nrx, nry) <= 0 then
      if (ax == rx and ay == ry) or triarea(ax, ay, lx, ly, nrx, nry) > 0 then
        rx, ry, ri = nrx, nry, i
      else
        pts[#pts + 1] = { lx, ly }
        ax, ay = lx, ly
        rx, ry, ri = ax, ay, li
        i = li + 1
        moved = true
      end
    end
    -- left side
    if not moved and triarea(ax, ay, lx, ly, nlx, nly) >= 0 then
      if (ax == lx and ay == ly) or triarea(ax, ay, rx, ry, nlx, nly) < 0 then
        lx, ly, li = nlx, nly, i
      else
        pts[#pts + 1] = { rx, ry }
        ax, ay = rx, ry
        lx, ly, li = ax, ay, ri
        i = ri + 1
        moved = true
      end
    end
    if not moved then i = i + 1 end
  end
  pts[#pts + 1] = { ex, ey }
  return pts
end

-- a walking path: list of { i, x, y, z } from a to b (without a), its length and the share of it on roads, or nil
-- opts: snap = yd to look for ground round a spot that isn't on the mesh (default 12), roads = true (prefer roads), wall = function(ax, ay, bx, by) -> true when a hand-drawn wall cuts it,
--       maxNodes, tick = function() (called every ms or so, also while a tile is unpacked: yield in a coroutine)
-- the height of a spawn at a spot (ForeverDB spwz, since .158: the server databases' spawns with their height,
-- for everything with 30 spawns or fewer - quest givers, vendors, trainers, quest objects), so a target upstairs
-- gets the upper floor and not the street under it; nil = no spawn within 2 yd
local spz, spc                       -- (spc: those of creatures alone)
local function readSpawns(src, tick)
  if not spz then
    -- (all of them once, ~50 ms: in bites when a search asks that can pause)
    local all, live, seen = {}, {}, 0
    for key, list in pairs(src) do
      local alive = byte(key) == 99            -- "c..."
      seen = seen + 1
      if seen % 100 == 0 then if tick then tick() else breathe() end end
      for _, s in ipairs(list) do
        local m = s[1]
        for j = 2, #s - 2, 3 do
          local at = m * 1e10 + (floor(s[j]) + 30000) * 1e5 + floor(s[j + 1]) + 30000
          all[at] = s[j + 2]
          if alive then live[at] = s[j + 2] end
        end
      end
    end
    spz, spc = spz or all, spc or live
  end
end
function M.WarmSpawns(tick)
  local src = _G.ForeverDB and _G.ForeverDB.spwz
  if src then readSpawns(src, tick) end
end
function M.SpawnZ(inst, x, y)
  local db = _G.ForeverDB
  local src = db and db.spwz
  if not src or not inst or not x then return nil end
  readSpawns(src)
  local fx, fy = floor(x), floor(y)
  local best, bd
  for dx = -2, 2 do
    for dy = -2, 2 do
      local z = spz[inst * 1e10 + (fx + dx + 30000) * 1e5 + fy + dy + 30000]
      if z and (not bd or dx * dx + dy * dy < bd) then best, bd = z, dx * dx + dy * dy end
    end
  end
  return best
end

-- the spawn's height for a target: for somebody named (who) only his own - another's within 2 yd may stand on another floor (Tanis Alderwood
-- in the Undercity got the festival's fire eater's, up in the ruins) - and none up on the ground for a place down under it (fz)
function M.TargetSpawnZ(pt, who)
  who = who or pt.who
  local src = _G.ForeverDB and _G.ForeverDB.spwz
  local z
  if who then
    local bd = 9
    for _, s in ipairs(src and src[who] or {}) do
      if s[1] == pt.i then
        for j = 2, #s - 2, 3 do
          local d = (s[j] - pt.x) ^ 2 + (s[j + 1] - pt.y) ^ 2
          if d <= bd then z, bd = s[j + 2], d end
        end
      end
    end
  else z = M.SpawnZ(pt.i, pt.x, pt.y) end
  if z and pt.fz and pt.fz < -20 and z > -20 then return nil end
  return z
end
-- the heights of the creatures within r yd of a spot (whole yards): where people really stand round there (lamps hang on arches)
function M.SpawnHeights(inst, x, y, r)
  M.SpawnZ(inst, x, y)
  local out = {}
  if not spc then return out end
  local fx, fy, r2 = floor(x), floor(y), r * r
  for dx = -r, r do
    for dy = -r, r do
      if dx * dx + dy * dy <= r2 then
        local z = spc[inst * 1e10 + (fx + dx + 30000) * 1e5 + fy + dy + 30000]
        if z then out[#out + 1] = z end
      end
    end
  end
  return out
end

local path

-- Places under the ground whose map is their own (Undercity): a target on that map is on the lower level, and so
-- are you while the game shows you that map. [uiMap] = the height to look for the floor near (the nearest wins).
M.UNDER = { [1458] = -45, [90] = -45, [998] = -45 }
function M.FloorHint(map) return map and M.UNDER[map] or nil end
-- the ground each of them lies under (world box of its map): a place there with no height known may be
-- down below as well as up top
M.UNDER_AREA = { [1458] = { i = 0, x0 = 1237.84, x1 = 1877.95, y0 = -86.18, y1 = 873.19 } }
function M.UnderArea(inst, x, y)
  for map, a in pairs(M.UNDER_AREA) do
    if a.i == inst and x >= a.x0 and x <= a.x1 and y >= a.y0 and y <= a.y1 then return map end
  end
end
-- a spot over the city that has a floor up on the ground and none down below anywhere round it: it can only be up there, whatever map
-- its pin is on. (user 2026-12-26, "its doing the sewer thing again": the Ruins of Lordaeron's door is on the Undercity's map, was taken
-- to be down below, and with both ends "below" no lift was looked at: 1,340 yd through the sewers for 432 by the lift)
local onlyUp, onlyUpN = {}, 0
function M.OnlyUp(inst, x, y)
  if not (inst and x and y and M.UnderArea(inst, x, y)) then return false end
  local key = floor(x) * 100003 + floor(y)
  local r = onlyUp[key]
  if r == nil then
    if not M.NearZ(inst, x, y, 980, 12, 1000, 1) then return false end        -- (no map there, or not loaded: nothing said)
    r = not M.NearZ(inst, x, y, -1020, 20, 1000, 1)
    -- (a piece's border close by: the floors of the next one count too)
    if r then
      local tx, ty = tileOf(inst, x, y)
      for _, o in ipairs({ { 20, 0 }, { -20, 0 }, { 0, 20 }, { 0, -20 } }) do
        local nx, ny = tileOf(inst, x + o[1], y + o[2])
        if nx and (nx ~= tx or ny ~= ty) and M.NearZ(inst, x + o[1], y + o[2], -1020, 20, 1000, 1) then r = false; break end
      end
    end
    if M.noSync then return r end                      -- (a next piece may not be there yet: asked again later)
    if onlyUpN > 300 then onlyUp, onlyUpN = {}, 0 end
    onlyUp[key], onlyUpN = r, onlyUpN + 1
  end
  return r
end

-- polygons within r yd of a spot whose height is within dz of z, nearest first (the floor round a lift's shaft:
-- the lift itself moves, so the mesh has a hole where it stands)
function M.NearZ(inst, x, y, z, r, dz, cap)
  local tx, ty = tileOf(inst, x, y)
  if not tx then return nil end
  local t = getTile(inst, tx, ty)
  if not t then return nil end
  local BS = t.T / 16
  local r0, q0 = floor((t.X1 - x) / BS), floor((t.Y1 - y) / BS)
  local near = {}
  for dr = -1, 1 do for dq = -1, 1 do
    local rr, qq = r0 + dr, q0 + dq
    if rr >= 0 and rr < 16 and qq >= 0 and qq < 16 then
      for _, k in ipairs(t.bucket[rr * 16 + qq] or {}) do
        if math.abs(t.cz[k] - z) <= dz then
          local d = edgeDist(t, k, x, y)
          if d <= r then near[#near + 1] = { tileKey(tx, ty) * 65536 + k, t, k, d } end
        end
      end
    end
  end end
  if #near == 0 then return nil end
  table.sort(near, function(a, b) return a[4] < b[4] end)
  local res = {}
  for k = 1, math.min(cap or 6, #near) do res[k] = near[k] end
  return res
end

-- following you over the walking map (the game gives no height): the polygons you may be standing on, carried along
-- as you move - from the ones you were on (prev: list of { id, tile, polygon }) to the ones under you now that join
-- them by the polygons on the way (within the distance moved + 3 yd of where you are). Under or over a walkway you
-- can't get onto it without its stairs, so you stay on your own floor. -> list (may be empty: off the map a moment)
-- (oz: your height a moment ago, when known - the polygons are then also kept within what you can climb or drop
-- over the distance moved: on a tight spiral every turn lies within R on the map, and the search went round a whole
-- turn up or down - user 2026-12-14 "Height gets lost going down spiral in middle of orgrimmar")
local function zRange(t, k)
  local n, s0 = t.pn[k], t.ps[k]
  local lo, hi
  for j = 0, n - 1 do
    local z = t.vz[t.pi[s0 + j]]
    if not lo or z < lo then lo = z end
    if not hi or z > hi then hi = z end
  end
  return lo or t.cz[k], hi or t.cz[k]
end
local function withinZ(t, k, oz, dz)
  local lo, hi = zRange(t, k)
  return oz >= lo - dz and oz <= hi + dz
end
M.FOLLOW_DZ = 3                                  -- yd: a step / a jump, besides the slope's rise over the distance
function M.Follow(inst, prev, ox, oy, x, y, oz)
  local moved = sqrt((x - ox) ^ 2 + (y - oy) ^ 2)
  local R = moved + 3
  local dz = oz and (moved * 1.2 + M.FOLLOW_DZ) or nil
  local seen, q, h = {}, {}, 1
  local inside, near = {}, {}
  for _, c in ipairs(prev) do if not seen[c[1]] then seen[c[1]] = true; q[#q + 1] = c end end
  while q[h] and #q < 400 do
    local c = q[h]; h = h + 1
    local d = edgeDist(c[2], c[3], x, y)
    -- (right under you, the floor's own height here must be within reach of where you were)
    if d == 0 and dz then
      local hz = M.HeightAt(c[2], c[3], x, y)
      if hz and math.abs(hz - oz) > dz then d = -1 end
    end
    if d == 0 then inside[#inside + 1] = c elseif d > 0 and d <= 2 then near[#near + 1] = c end
    for _, e in ipairs(neighbours(c[2], c[3])) do
      if not seen[e[1]] and edgeDist(e[2], e[3], x, y) <= R and (not dz or withinZ(e[2], e[3], oz, dz)) then
        seen[e[1]] = true; q[#q + 1] = { e[1], e[2], e[3] }
      end
    end
  end
  -- (a floor you may be on that has no polygon right here - you're just off its edge: a lift's car, a doorway the
  -- map leaves out - stays, so long as no polygon of that floor is under you)
  local out = {}
  for _, c in ipairs(inside) do out[#out + 1] = { c[1], c[2], c[3] } end
  for _, c in ipairs(near) do
    local z, other = c[2].cz[c[3]], false
    for _, o in ipairs(inside) do if math.abs(o[2].cz[o[3]] - z) <= 8 then other = true; break end end
    if not other then out[#out + 1] = { c[1], c[2], c[3] } end
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  return out
end

-- a lift's landing: the floors near its stop that join the one nearest it - not any floor within reach (a walkway
-- on the far side of the shaft's wall counted as "at the lift", and the way went straight through the wall -
-- user: "trying to get me to go through the wall infront of me rather then taking me down the path on the left")
-- (a polygon's whole piece of the walking map ends within cap polygons: a cut-off bit - the top of a lift's base, a
-- pillar - nobody stands on. Links join.)
local islandMemo = setmetatable({}, { __mode = "k" })
local function smallPiece(c, cap)
  local memo, key = islandMemo[c[2]], cap * 100000 + c[3]        -- (each limit is a question of its own)
  if memo and memo[key] ~= nil then return memo[key] end
  local seen = { [c[1]] = true }
  local q, h = { c }, 1
  local small = true
  local m0 = M.missed
  M.missed = nil
  while q[h] do
    if #q >= cap then small = false; break end
    local d = q[h]; h = h + 1
    for _, e in ipairs(neighbours(d[2], d[3])) do
      if not seen[e[1]] then seen[e[1]] = true; q[#q + 1] = { e[1], e[2], e[3] } end
    end
  end
  local whole = not M.missed                             -- (a tile next door wasn't unpacked: not for good)
  M.missed = M.missed or m0
  if not whole then return small end
  if not memo then memo = {}; islandMemo[c[2]] = memo end
  memo[key] = small
  return small
end
M.SmallPiece = smallPiece
function M.Landing(inst, x, y, z, r, dz)
  local near = M.NearZ(inst, x, y, z, r, dz, 40)
  if not near then return nil end
  -- (the landing: the floor round the stop, joined - from the nearest polygon that isn't a cut-off bit: at Thunder
  -- Bluff's lifts the nearest is the top of the base between the cars; only those bits there: the nearest, as before)
  local seed = near[1]
  for _, c in ipairs(near) do
    if not smallPiece(c, 100) then seed = c; break end
  end
  local seen = { [seed[1]] = true }
  local q, h = { seed }, 1
  while q[h] and #q < 80 do
    local c = q[h]; h = h + 1
    for _, e in ipairs(neighbours(c[2], c[3])) do
      if not e[8] and not seen[e[1]] and edgeDist(e[2], e[3], x, y) <= r and math.abs(e[2].cz[e[3]] - z) <= dz then
        seen[e[1]] = true; q[#q + 1] = { e[1], e[2], e[3] }
      end
    end
  end
  -- (only the polygons by the stop - within 8 yd, or 3 more than the nearest when it lies further off: a route's leg
  -- from the lift starts at any of them for free, and one 12 yd off began the way with a line over the canal's edge)
  local lim = math.max(8, (seed[4] or 0) + 3)
  local out = {}
  for _, c in ipairs(near) do if seen[c[1]] and (c[4] or 0) <= lim then out[#out + 1] = c end end
  return out
end

-- lifts (ForeverDB spf.Docks: a "Top" and a "Bottom" stop of one site - Undercity's three, Thunder Bluff's
-- two, Gnomeregan's, the Searing Gorge scaffolds): the navmesh can't ride them, so a way between their levels
-- is two walks joined at the lift
M.LIFT_RIDE = 25                         -- a ride, in yards of walking
local lifts
-- the lifts: one entry per car - ForeverDB's lift routes (spf.Routes, kind lift) carry each car's way, so its stops
-- are where the car really stands (Thunder Bluff's and the Great Lift's two cars each; their docks are halfway
-- between the cars). key: what its timing is kept under - the site's name when it has one car, else name#n.
-- Lifts with docks but no route: from the docks, as before.
local function liftList()
  if lifts then return lifts end
  local db = _G.ForeverDB
  local spf = db and db.spf
  local docks = spf and spf.Docks
  if not docks then return {} end
  lifts = {}
  local cars, has = {}, {}
  for rk, rt in pairs(spf.Routes or {}) do
    if type(rt) == "table" and rt.kind == "lift" and type(rt.site) == "string" and type(rt.frames) == "table" then
      -- (a route can carry two cars - the Great Lift's, Freewind Post's: their frames, one car's after the other's,
      -- each standing in its own spot)
      local groups = {}
      for _, f in ipairs(rt.frames) do
        if type(f) == "table" and f[1] and f[2] and f[4] and f[5] and f[7] then
          local g
          for _, h in ipairs(groups) do if (h.x - f[4]) ^ 2 + (h.y - f[5]) ^ 2 < 1 then g = h; break end end
          if not g then g = { x = f[4], y = f[5], map = f[3], fr = {} }; groups[#groups + 1] = g end
          g.fr[#g.fr + 1] = f
        end
      end
      for _, g in ipairs(groups) do
        local lo, hi
        for _, f in ipairs(g.fr) do
          if not lo or f[7] < lo[7] then lo = f end
          if not hi or f[7] > hi[7] then hi = f end
        end
        if lo and hi and hi[7] - lo[7] > 5 and g.map then
          local list = cars[rt.site]
          if not list then list = {}; cars[rt.site] = list end
          -- (the heights it stops at: more than two - the Searing Gorge scaffolds stop on the way)
          local lv = {}
          for _, f in ipairs(g.fr) do
            if f[2] > f[1] then
              local same = false
              for _, z in ipairs(lv) do if math.abs(z - f[7]) < 2.5 then same = true; break end end
              if not same then lv[#lv + 1] = f[7] end
            end
          end
          table.sort(lv)
          list[#list + 1] = { i = g.map, site = rt.site, rk = rk, groups = #groups, fr = g.fr, period = rt.period,
            top = { x = hi[4], y = hi[5], z = hi[7] }, bot = { x = lo[4], y = lo[5], z = lo[7] },
            levels = (#lv > 2) and lv or nil }
        end
      end
    end
  end
  for site, list in pairs(cars) do
    table.sort(list, function(u, v) if u.bot.x ~= v.bot.x then return u.bot.x < v.bot.x end return u.bot.y < v.bot.y end)
    for n, l in ipairs(list) do
      l.key = (#list == 1) and site or (site .. "#" .. n)
      lifts[#lifts + 1] = l
    end
    has[site] = true
  end
  local by = {}
  for _, d in pairs(docks) do
    if type(d) == "table" and type(d.site) == "string" and d.site:lower():find("lift", 1, true) and d.z
      and (d.name == "Top" or d.name == "Bottom") and not has[d.site] then
      local key = (d.map or -1) .. "|" .. d.site
      local l = by[key]
      if not l then l = { i = d.map, site = d.site, key = d.site }; by[key] = l; lifts[#lifts + 1] = l end
      l[d.name == "Top" and "top" or "bot"] = { x = d.x, y = d.y, z = d.z }
    end
  end
  for k = #lifts, 1, -1 do if not (lifts[k].top and lifts[k].bot) then table.remove(lifts, k) end end
  return lifts
end
M.Lifts = liftList
-- a lift's timetable (ForeverDB spf.Routes, kind lift, one car per site): its period and, for its Bottom and Top
-- stops, when in the period the car gets there (a) and leaves (d, past a) - ms. nil: not known / more than one car
local timetables
function M.LiftTimes(site)
  if not timetables then
    local db = _G.ForeverDB
    local docks = db and db.spf and db.spf.Docks
    if not (docks and db.spf.Routes) then return nil end
    timetables = {}
    for _, l in ipairs(liftList()) do
      local rt = l.rk ~= nil and db.spf.Routes[l.rk]
      local P = l.period or (rt and rt.period) or 0
      if rt and P > 0 and l.fr then
        local t = { P = P }
        if l.groups == 1 and type(rt.stops) == "table" and #rt.stops == 2 then
          -- (one car, two stops: the stops say when it's at each)
          for _, st in ipairs(rt.stops) do
            local d = docks[st.dock]
            if d and (d.name == "Top" or d.name == "Bottom") and st.arrive and st.depart then
              local dep = st.depart
              if dep < st.arrive then dep = dep + P end
              t[d.name] = { a = st.arrive, d = dep }
            end
          end
        elseif l.groups > 1 then
          -- (two cars on one route: from this car's own frames - it stands still at its top and its bottom; a stand
          -- over the round's end is one: from its start this round to its end in the next)
          local function still(z)
            local a, d, wrapA, wrapD
            for _, f in ipairs(l.fr) do
              if f[2] > f[1] and math.abs(f[7] - z) < 1 then
                if f[1] <= 0 then wrapD = f[2] elseif f[2] >= P then wrapA = f[1] else a, d = f[1], f[2] end
              end
            end
            if wrapA and wrapD then return { a = wrapA, d = P + wrapD } end
            if wrapD then return { a = 0, d = wrapD } end
            if wrapA then return { a = wrapA, d = P } end
            if a then return { a = a, d = d } end
          end
          t.Top, t.Bottom = still(l.top.z), still(l.bot.z)
        end
        -- (the car's height through its round: frames { from ms, to ms, height } - still from..to, moving between)
        t.frames = {}
        for _, f in ipairs(l.fr) do t.frames[#t.frames + 1] = { a = f[1], b = f[2], z = f[7] } end
        table.sort(t.frames, function(x, y) return x.a < y.a end)
        if t.Top and t.Bottom then timetables[l.key] = t end
      end
    end
  end
  return timetables[site]
end

-- a lift car's height at a moment of its round (ms): from its timetable's frames, straight between them
function M.LiftZ(site, ph)
  local t = M.LiftTimes(site)
  local fr = t and t.frames
  if not (fr and #fr > 0) then return nil end
  ph = ph % t.P
  for k = 1, #fr do
    local f, g = fr[k], fr[k + 1] or { a = fr[1].a + t.P, b = fr[1].b + t.P, z = fr[1].z }
    if ph >= f.a and ph <= f.b then return f.z end
    if ph > f.b and ph < g.a then return f.z + (g.z - f.z) * (ph - f.b) / (g.a - f.b) end
  end
  -- (before the first frame: on the way from the last one round to it)
  local f, g = fr[#fr], fr[1]
  local fb, ga = f.b - t.P, g.a
  if ph >= fb and ph <= ga and ga > fb then return f.z + (g.z - f.z) * (ph - fb) / (ga - fb) end
  return fr[1].z
end

-- the walking map's height at a spot of one polygon - its own surface there (the triangle of the polygon's fan the
-- spot is in), not its middle. -> height, inside (false: the nearest corner's height, the spot is off the polygon)
function M.HeightAt(t, k, x, y)
  local n, s0 = t.pn[k], t.ps[k]
  local a = t.pi[s0]
  local ax, ay, az = t.vx[a], t.vy[a], t.vz[a]
  for j = 1, n - 2 do
    local b, c = t.pi[s0 + j], t.pi[s0 + j + 1]
    local bx, by, bz, cx, cy, cz = t.vx[b], t.vy[b], t.vz[b], t.vx[c], t.vy[c], t.vz[c]
    local d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if d > 1e-9 or d < -1e-9 then
      local l1 = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / d
      local l2 = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / d
      local l3 = 1 - l1 - l2
      if l1 >= -0.02 and l2 >= -0.02 and l3 >= -0.02 then return l1 * az + l2 * bz + l3 * cz, true end
    end
  end
  local best, bd
  for j = 0, n - 1 do
    local v = t.pi[s0 + j]
    local dd = (t.vx[v] - x) ^ 2 + (t.vy[v] - y) ^ 2
    if not bd or dd < bd then best, bd = t.vz[v], dd end
  end
  return best, false
end

-- the heights of all the floors right at a spot (none: it's off the walking map) - Dungeon.lua, where a fall can have ended
function M.FloorsAt(inst, x, y)
  local tx, ty = tileOf(inst, x, y)
  local t = tx and getTile(inst, tx, ty)
  local out = {}
  if not t then return out end
  local BS = t.T / 16
  for _, k in ipairs(t.bucket[floor((t.X1 - x) / BS) * 16 + floor((t.Y1 - y) / BS)] or {}) do
    if inside(t, k, x, y) then out[#out + 1] = M.HeightAt(t, k, x, y) end
  end
  return out
end

-- how long a lift's ride takes (seconds; ForeverDB spf.Routes, kind lift: from leaving one stop to reaching the
-- other) - the shortest of its rides, 4 s when not known
local rides
function M.LiftRide(site)
  -- (a car with its own timetable: from its stops - it leaves one, gets to the other)
  local tt = M.LiftTimes(site)
  if tt then
    local up = ((tt.Top.a - tt.Bottom.d) % tt.P) / 1000
    local dn = ((tt.Bottom.a - tt.Top.d) % tt.P) / 1000
    local r = math.min(up, dn)
    if r > 0 then return r end
  end
  -- (a lift that stops on the way: its shortest hop, from its own frames - from one stand to the next)
  for _, l in ipairs(liftList()) do
    if (l.key == site or l.site == site) and l.levels and l.fr then
      local st = {}
      for _, f in ipairs(l.fr) do if f[2] > f[1] then st[#st + 1] = f end end
      table.sort(st, function(a, b) return a[1] < b[1] end)
      local best
      for k = 2, #st do
        local hop = (st[k][1] - st[k - 1][2]) / 1000
        if hop > 0.5 and math.abs(st[k][7] - st[k - 1][7]) > 3 and (not best or hop < best) then best = hop end
      end
      if best then return best * 0.9 end              -- (a little less: stood from just as it left)
    end
  end
  if type(site) == "string" then site = site:gsub("#%d+$", "") end       -- (a car of a lift: the lift's)
  if not rides then
    local db = _G.ForeverDB
    if not (db and db.spf and db.spf.Routes) then return 4 end    -- (not loaded yet: asked again later)
    rides = {}
    for _, rt in pairs(db.spf.Routes) do
      if type(rt) == "table" and rt.kind == "lift" and type(rt.site) == "string" and type(rt.stops) == "table"
        and #rt.stops == 2 and (rt.period or 0) > 0 then
        for k = 1, 2 do
          local a, b = rt.stops[k], rt.stops[3 - k]
          local t = (((b.arrive or 0) - (a.depart or 0)) % rt.period) / 1000
          if t > 0 and (not rides[rt.site] or t < rides[rt.site]) then rides[rt.site] = t end
        end
      end
    end
  end
  return rides[site] or 4
end

-- the way through a lift between the two ends' levels (az / bz: their heights, nil = not known) -> path, len, road share
-- (far: any lift of the continent - when there was no way without one)
local function viaLift(inst, ax, ay, bx, by, opts, far)
  local best
  local cands = {}
  -- (a height nobody told: the one floor there is at that spot)
  local az, bz = opts.az, opts.bz
  local function floorAt(x, y)
    local c = M.Candidates(inst, x, y, nil, 2, true)
    return c and #c == 1 and not c[1][4] and M.HeightAt(c[1][2], c[1][3], x, y) or nil
  end
  for _, l in ipairs(liftList()) do
    if l.i == inst then
      if az == nil then az = floorAt(ax, ay) or false end
      if bz == nil then bz = floorAt(bx, by) or false end
      local mid = (l.top.z + l.bot.z) / 2
      local aLow = (az and az < mid) and true or false
      local bLow = (bz and bz < mid) and true or false
      if aLow ~= bLow then
        local first, second = bLow and l.top or l.bot, bLow and l.bot or l.top
        -- (only lifts near the end that is down below: the city it serves)
        local lx, ly = bLow and bx or ax, bLow and by or ay
        local d = sqrt((first.x - lx) ^ 2 + (first.y - ly) ^ 2)
        -- (or near the end up on top: Thunder Bluff from Bloodhoof Village, a thousand yards off, had no way at all - audit 2026-12-26)
        local hx, hy = bLow and ax or bx, bLow and ay or by
        local up = sqrt((l.top.x - hx) ^ 2 + (l.top.y - hy) ^ 2)
        if d < 700 or up < 700 or far and math.min(d, up) < 6000 then
          cands[#cands + 1] = { l = l, first = first, second = second, d = math.min(d, up), down = bLow, near = d < 700 }
        end
      end
    end
  end
  table.sort(cands, function(a, b) return a.d < b.d end)
  for n = 1, math.min(3, #cands) do
    local c = cands[n]
    local f, s2 = c.first, c.second
    local o1, o2 = {}, {}
    for k, v in pairs(opts) do o1[k] = v; o2[k] = v end
    o1.Bc = M.Landing(inst, f.x, f.y, f.z, 15, 8); o1.bz = f.z
    o2.Ac = M.Landing(inst, s2.x, s2.y, s2.z, 15, 8); o2.az = s2.z
    if o1.Bc and o2.Ac then
      -- (the end first: somewhere cut off - a roof - is known at once, the walk to the lift isn't looked for in vain)
      local p2, l2, r2 = path(inst, s2.x, s2.y, bx, by, o2)
      local p1, l1, r1
      if p2 then p1, l1, r1 = path(inst, ax, ay, f.x, f.y, o1) end
      if p1 and p2 then
        local len = l1 + l2 + M.LIFT_RIDE
        if not best or len < best[2] then
          local out = {}
          for _, q in ipairs(p1) do out[#out + 1] = q end
          out[#out].lift, out[#out].liftDown = c.l.site, c.down
          out[#out].z = out[#out].z or f.z           -- (the level you get on at)
          for k, q in ipairs(p2) do if k > 1 or (q.x - out[#out].x) ^ 2 + (q.y - out[#out].y) ^ 2 > 1 then out[#out + 1] = q end end
          out.z0 = p1.z0
          best = { out, len, (r1 * l1 + r2 * l2) / math.max(1, l1 + l2), c.near }
        end
      end
    end
  end
  if best then return best[1], best[2], best[3], best[4] end
end

-- (the target's floor: opts.bz, else the spawn's height there (spwz); if that floor can't be reached, every
-- floor. Ends on different levels of a place with lifts: through the lift when that is shorter.)
local pathIn
function M.Path(inst, ax, ay, bx, by, opts)
  opts = opts or {}
  -- (no pcall round it: a coroutine can't pause inside one in the game's Lua)
  -- (while it pauses, nobody else's work runs into this one's tick, and theirs doesn't end it)
  local tick, co = opts.tick, coroutine.running()
  local function mine()
    liveTick, liveCo = nil, nil
    tick()
    liveTick, liveCo = mine, co
  end
  if tick then liveTick, liveCo = mine, co else liveTick, liveCo = nil, nil end
  local p, len, rs = pathIn(inst, ax, ay, bx, by, opts)
  liveTick, liveCo = nil, nil
  return p, len, rs
end
function pathIn(inst, ax, ay, bx, by, opts)
  local o = opts
  if opts.bz == nil and not opts.noSpawn then
    local z = M.SpawnZ(inst, bx, by)
    if z then
      o = {}
      for k, v in pairs(opts) do o[k] = v end
      o.bz = z
    end
  end
  if o.az or o.bz then
    local lp, ll, lr, near = viaLift(inst, ax, ay, bx, by, o)
    local d = o
    if lp and near then
      -- (the walk without the lift, when there is one at all - Undercity's sewers - only if it isn't far)
      d = {}
      for k, v in pairs(o) do d[k] = v end
      d.maxNodes = math.min(o.maxNodes or M.MAX_NODES, 12000)
    end
    local p, len, rs = path(inst, ax, ay, bx, by, d)
    if lp and (not p or ll < len) then return lp, ll, lr end
    if p then return p, len, rs end
    if not M.badStart then
      lp, ll, lr = viaLift(inst, ax, ay, bx, by, o, true)
      if lp then return lp, ll, lr end
    end
  end
  return path(inst, ax, ay, bx, by, opts)
end

path = function(inst, ax, ay, bx, by, opts)
  if not data(inst) then return nil end
  -- (aLoose / bLoose: that end's height is only "down below" - every floor of that level counts, not the
  -- one nearest a guessed height: Undercity's walkways, bridges and canals lie on several)
  local function below(x, y, z)
    local list = M.Candidates(inst, x, y, nil, opts.snap)
    if not list then return nil end
    local out = {}
    for _, c in ipairs(list) do if c[2].cz[c[3]] < z + 25 then out[#out + 1] = c end end
    if #out > 0 then return out end
    return M.Candidates(inst, x, y, z, opts.snap)
  end
  local A = opts.Ac or (opts.aLoose and opts.az and below(ax, ay, opts.az)) or M.Candidates(inst, ax, ay, opts.az, opts.snap)
  local Bc = opts.Bc or (opts.bLoose and opts.bz and below(bx, by, opts.bz)) or M.Candidates(inst, bx, by, opts.bz, opts.snap)
  -- (aAbove / bAbove: that end is above this height - on the ground over a place under it - when known)
  -- (none up there right at the spot - the top of a lift's shaft: the ground round it)
  local function above(list, h, x, y)
    if not (list and h) then return list end
    local out = {}
    for _, c in ipairs(list) do if c[2].cz[c[3]] >= h then out[#out + 1] = c end end
    if #out > 0 then return out end
    return M.NearZ(inst, x, y, h + 1000, opts.snap or 12, 1000) or list
  end
  if not opts.Ac then A = above(A, opts.aAbove, ax, ay) end
  if not opts.Bc then Bc = above(Bc, opts.bAbove, bx, by) end
  -- (M.badStart: no way because of where you stand - off the map, on a rock or a roof; not because of the target)
  if not A or not Bc then M.badStart = Bc ~= nil return nil end
  local goal = {}
  for _, c in ipairs(Bc) do goal[c[1]] = true end
  -- (a pocket - a ledge, a closed room - holds few polygons: flood each end a little first; one that runs out
  -- without meeting the other end can't be reached, and the full search, which would look at everything else
  -- before giving up, isn't run)
  local function pocket(list, other)
    local seen, q, h = {}, {}, 1
    for _, c in ipairs(list) do if not seen[c[1]] then seen[c[1]] = true; q[#q + 1] = c end end
    while q[h] do
      if #q > (opts.pocket or 400) then return false end
      local c = q[h]; h = h + 1
      if h % 16 == 0 then breathe() end
      if other[c[1]] then return false end
      for _, e in ipairs(neighbours(c[2], c[3])) do
        if not seen[e[1]] then seen[e[1]] = true; q[#q + 1] = { e[1], e[2], e[3] } end
      end
    end
    return true
  end
  local startSet = {}
  for _, c in ipairs(A) do startSet[c[1]] = true end
  if pocket(Bc, startSet) then
    -- (standing on a scrap of its own - a crate, a ledge, a hole in the map round a stall: the joined ground beside it at its height)
    local alt = {}
    if not opts.Bc then
      local hz = opts.bz or Bc[1][2].cz[Bc[1][3]]
      for _, c in ipairs(M.NearZ(inst, bx, by, hz, 8, 5, 12) or {}) do
        if not goal[c[1]] and not M.SmallPiece(c, 400) then alt[#alt + 1] = c; if #alt == 3 then break end end
      end
    end
    if #alt == 0 then M.badStart = false return nil end
    Bc, goal = alt, {}
    for _, c in ipairs(Bc) do goal[c[1]] = true end
  end
  if pocket(A, goal) then M.badStart = true return nil end
  local cost = {}
  for k, v in pairs(M.COST) do cost[k] = v end
  if opts.roads then cost[1] = cost[1] / M.ROAD_BIAS; cost[2] = cost[2] / M.ROAD_BIAS; cost[4] = cost[4] / M.ROAD_BIAS end
  local cmin = math.min(cost[1], cost[2], cost[3])
  local g, came, nodeT, nodeP = {}, {}, {}, {}
  local vx1, vy1, vx2, vy2, vlk = {}, {}, {}, {}, {}
  local h = { n = {}, f = {}, size = 0 }
  local ex, ey, closed = {}, {}, {}
  -- (they all get the same new key at the same step, so they'd all grow in that one step, 25-35 ms: each at a moment of its own)
  for q, tb in ipairs({ g, came, nodeT, nodeP, vx1, vy1, vx2, vy2, vlk, ex, ey }) do for j = 1, (q - 1) * 40 do tb[-j] = 0 end end
  -- (costs run from where you come into a polygon to where you cross into the next - not centre to centre:
  -- long, narrow polygons - bridges, walkways - made a centre-to-centre search pick the long way round)
  local function est(x, y) return sqrt((x - bx) ^ 2 + (y - by) ^ 2) * cmin end
  -- where on a crossing (a1-a2) you'd step over it coming from (px, py): its nearest point (a yard in from
  -- either end) - measured on Undercity / Tirisfal routes: shorter than centre-to-centre or a crossing's middle
  local function crossAt(px, py, x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    local L2 = dx * dx + dy * dy
    if L2 < 0.01 then return x1, y1 end
    local u = ((px - x1) * dx + (py - y1) * dy) / L2
    local m = math.min(0.5, 1 / math.sqrt(L2))
    if u < m then u = m elseif u > 1 - m then u = 1 - m end
    return x1 + dx * u, y1 + dy * u
  end
  local start = {}
  for _, c in ipairs(A) do
    g[c[1]], nodeT[c[1]], nodeP[c[1]], start[c[1]] = 0, c[2], c[3], true
    ex[c[1]], ey[c[1]] = ax, ay
    push(h, c[1], est(ax, ay))
  end
  local seen = 0
  local maxN = opts.maxNodes or M.MAX_NODES
  -- (one way on from the polygon being looked at - set below for each: no function made per polygon)
  local rCur, fromx, fromy, gc, ck
  local function relax(id, u, k2, x1, y1, x2, y2, lk)
    if closed[id] then return end
    local mx, my = crossAt(fromx, fromy, x1, y1, x2, y2)
    local hit = not lk and opts.wall and (opts.wall(fromx, fromy, mx, my) or opts.wall(mx, my, u.cx[k2], u.cy[k2]))
    if not hit or opts.wallCost then
      local ng = gc + sqrt((mx - fromx) ^ 2 + (my - fromy) ^ 2) * ck
      -- (a hand-drawn wall when they shut every way: passable, but dear - only the ones that must be are gone past)
      if hit then ng = ng + opts.wallCost end
      -- (the other side's towns, when they are to be gone round - Danger.lua: every yard in one is dear, never shut: the place you go to
      -- may lie in one, or there may be no other way)
      if opts.zone then ng = ng + opts.zone(fromx, fromy, mx, my) end
      -- (through a link: its length; you come out at its far end)
      if lk then ng = ng + lk[3] * cmin; mx, my = lk[4], lk[5] end
      if not g[id] or ng < g[id] then
        g[id], came[id], nodeT[id], nodeP[id] = ng, rCur, u, k2
        vx1[id], vy1[id], vx2[id], vy2[id], vlk[id] = x1, y1, x2, y2, lk or false
        ex[id], ey[id] = mx, my
        -- (the target's own polygon: the rest of the way to it, exactly)
        push(h, id, ng + (goal[id] and sqrt((mx - bx) ^ 2 + (my - by) ^ 2) * cost[u.pa[k2]] or est(mx, my)))
      end
    end
  end
  local found
  while h.size > 0 and not found do
    local cur = pop(h)
    if not closed[cur] then
      closed[cur] = true
      if goal[cur] then found = cur; break end
      seen = seen + 1
      if seen > maxN then M.badStart = false return nil end
      if seen % 8 == 0 then breathe() end      -- (its own time check: often - a slice ends on time)
      local t, k = nodeT[cur], nodeP[cur]
      -- (each way on: no table made for it - in-tile edges straight from the tile, the tile edges' and links' lists
      -- kept with the tile)
      rCur, fromx, fromy, gc, ck = cur, ex[cur], ey[cur], g[cur], cost[t.pa[k]]
      local n, s0 = t.pn[k], t.ps[k]
      local base = tileKey(t.tx, t.ty) * 65536
      local ne, pi, vx, vy = t.ne, t.pi, t.vx, t.vy
      for j = 1, n do
        local o = ne[s0 + j - 1]
        if o and o > 0 then
          local a, b = pi[s0 + j - 1], pi[s0 + (j % n)]
          relax(base + o, t, o, vx[a], vy[a], vx[b], vy[b], nil)
        end
      end
      for _, e in ipairs(borderLinks(t, k)) do
        local u = getTile(t.inst, e[2], e[3])
        if u then relax(e[1], u, e[4], e[5], e[6], e[7], e[8], nil) end
      end
      if linksOf(t, k) then
        for _, e in ipairs(neighbours(t, k)) do
          if e[8] then relax(e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8]) end
        end
      end
    end
  end
  if not found then M.badStart = false return nil end
  -- the chain of polygons -> portals, left / right as seen walking through
  local chain = {}
  local id = found
  while not start[id] do chain[#chain + 1] = id; id = came[id] end
  local portals = {}
  -- (a link on the way: the walk up to its near end is pulled straight on its own, then the link's points, then
  -- the rest from its far end)
  local segs, sx, sy = {}, ax, ay
  for k = #chain, 1, -1 do
    local cid = chain[k]
    local e = { nil, nil, nil, vx1[cid], vy1[cid], vx2[cid], vy2[cid], vlk[cid] or nil }
    if e[8] then
      segs[#segs + 1] = { sx, sy, e[4], e[5], portals, from = came[chain[k]] }
      segs[#segs + 1] = { link = e[8], to = chain[k] }
      portals = {}
      sx, sy = e[8][4], e[8][5]
    else
    local prev = came[chain[k]]
    local t0, p0 = nodeT[prev], nodeP[prev]
    local t1, p1 = nodeT[chain[k]], nodeP[chain[k]]
    local dx, dy = t1.cx[p1] - t0.cx[p0], t1.cy[p1] - t0.cy[p0]
    local p1x, p1y, p2x, p2y = e[4], e[5], e[6], e[7]
    -- (left / right as the funnel below counts them in world X / Y - checked: paths stay on the mesh 98.9% of
    -- their length this way, 83% the other)
    if dx * (p1y - t0.cy[p0]) - dy * (p1x - t0.cx[p0]) <= 0 then
      portals[#portals + 1] = { { p1x, p1y }, { p2x, p2y } }
    else
      portals[#portals + 1] = { { p2x, p2y }, { p1x, p1y } }
    end
    end
  end
  local pts
  if #segs == 0 then
    pts = funnel(ax, ay, bx, by, portals)
  else
    segs[#segs + 1] = { sx, sy, bx, by, portals }
    pts = { { ax, ay } }
    for _, sg in ipairs(segs) do
      if sg.link then
        local L, rev = sg.link[1], sg.link[2]
        local n = #L
        local a, b, st = 4, n - 2, 3
        if rev then a, b, st = n - 5, 1, -3 end
        for j = a, b, st do pts[#pts + 1] = { L[j], L[j + 1], L[j + 2], link = true, hop = L.own and L or nil } end
      else
        local fp = funnel(sg[1], sg[2], sg[3], sg[4], sg[5])
        for j = 2, #fp do pts[#pts + 1] = fp[j] end
      end
    end
  end
  local out, len = {}, 0
  local px, py = ax, ay
  -- (each corner's floor height: the polygon of the chain it lies on, in order - so a straight-walk check can
  -- tell the walkway from the canal under it)
  local polys = { id }
  for k = #chain, 1, -1 do polys[#polys + 1] = chain[k] end
  local pi = 1
  for k = 2, #pts do
    local x, y = pts[k][1], pts[k][2]
    local l = sqrt((x - px) ^ 2 + (y - py) ^ 2)
    len = len + l
    local z = pts[k][3]
    if not z then
      for j = pi, #polys do
        local nt, np = nodeT[polys[j]], nodeP[polys[j]]
        if nt and edgeDist(nt, np, x, y) < 0.6 then z = (M.HeightAt(nt, np, x, y)); pi = j; break end
      end
    end
    out[#out + 1] = { i = inst, x = x, y = y, z = z, link = pts[k].link, hop = pts[k].hop }
    px, py = x, y
  end
  -- (the floor the way starts on - only when there was one to start from: with several the search picks the
  -- one nearest the target, which needn't be yours)
  if #A == 1 then out.z0 = nodeT[id].cz[nodeP[id]] end
  -- road share: polygons on the way that are road, by their share of the chain
  local nRoad = 0
  for _, cid in ipairs(chain) do if nodeT[cid].pa[nodeP[cid]] == 3 then nRoad = nRoad + 1 end end
  return out, len, (#chain > 0) and nRoad / #chain or 0
end

M._nb = neighbours
return M
