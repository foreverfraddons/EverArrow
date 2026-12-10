-- EverArrow: zone borders, border crossings and real walking distances - Questicus' own code (its Data.lua),
-- carried over as it is so EverArrow paths the same way without Questicus installed. Inside this file `Q` is
-- EverArrow. Data: ForeverDB (zbord outlines, zcross crossings, spf.Walks / WalkPlaces) plus what EverArrow
-- learns as you walk (EverArrowCollect, this account).
local I = EverArrow
local Q = I
local D = I.Data
-- (ForeverDB's tables, read when they're asked for: it loads on demand)
local DB = setmetatable({}, { __index = function(_, k) return D.db and D.db[k] end })
-- ------------------------------------------------------------------ real walking distances
-- ForeverDB's spf.Walks has the real walking distance between flight masters, docks and portals
-- (Shortest Path Forever: around cliffs, mountains and water). From that, a lower bound for the walk
-- between any two points: from the place in each point's own zone nearest it. Freewind Post to
-- Un'Goro is ~1450 yd in a straight line but ~8200 on foot (down through Tanaris).
local walkPlaces            -- [continent] = { { key, i, x, y, map }, ... }
local function places(cont)
  walkPlaces = walkPlaces or {}
  if walkPlaces[cont] ~= nil then return walkPlaces[cont] end
  local spf = DB and DB.spf
  local wp = spf and spf.WalkPlaces and spf.WalkPlaces[cont]
  local out = false
  if wp and spf.Walks and spf.Walks[cont] then
    out = {}
    for key, xy in pairs(wp) do
      local p = { i = cont, x = xy[1], y = xy[2] }
      out[#out + 1] = { key = key, p = p, map = (D:MapPos(p)) }
    end
  end
  walkPlaces[cont] = out
  return out
end
-- the walk place nearest a point in its own zone (cached on the point)
local function placeOf(pt)
  if pt._wpl ~= nil then return pt._wpl or nil, pt._wpd end
  pt._wpl = false
  local list = places(pt.i)
  if not list then return end
  local map = D:MapPos(pt)
  if not map then return end
  local best, bd
  for _, w in ipairs(list) do
    if w.map == map then
      local d = D.Dist(pt, w.p)
      if not bd or d < bd then best, bd = w, d end
    end
  end
  if best then pt._wpl, pt._wpd = best, bd end
  return best, bd
end
local walkMemo = {}
local walkDistPlaces
function D.WalkDist(a, b)
  local s = D.Dist(a, b)
  if not (a and b) or a.i ~= b.i or s < 150 then return s end
  -- through the zone crossings when the two are in different zones (mountains between zones)
  local zw = D.ZoneWalk and D.ZoneWalk(a, b)
  local w0 = walkDistPlaces(a, b, s)
  return zw and zw > w0 and zw or w0
end
function walkDistPlaces(a, b, s)
  local pa, da = placeOf(a)
  local pb, db = placeOf(b)
  if not (pa and pb) or pa == pb then return s end
  local row = walkMemo[pa.key]
  if not row then row = {}; walkMemo[pa.key] = row end
  local w = row[pb.key]
  if w == nil then
    local t = DB.spf.Walks[a.i]
    local e = t[pa.key .. " " .. pb.key] or t[pb.key .. " " .. pa.key]
    w = e and (e[1] or e[2]) or false
    row[pb.key] = w
  end
  if not w then return s end
  local lb = w - 1.25 * (da or 0) - 1.25 * (db or 0)
  return lb > s and lb or s
end

-- ------------------------------------------------------------------ zone borders (ForeverDB zbord / agrid / abord)
-- ForeverDB has every zone's (and sub-zone's) outline from the WoW Forever client's own terrain: which
-- zone each 33-yard map chunk belongs to. Zone borders are mostly mountains, walls and sea; the pathing
-- and the route's travel times use them (Nav.lua, Planner.lua). Lookups work one chunk row at a time:
-- the row's zones as y intervals, from ForeverDBFull's agrid when another addon loaded it, else worked out
-- from the zbord outlines (a scan line through the polygons). Zone 0 = no zone (open sea, off the map).
local GO, GC = 17066.67, 33.333          -- agrid origin / chunk size (the same for every continent)
local rows, rowsN = {}, 0                -- [kind .. inst] = { [row] = { ylo, yhi, zone, ... } }
local polys = {}                         -- [kind .. inst] = { { id, minx, maxx, loops }, ... }
local ROWS_MAX = 2500
local function polyList(kind, inst)
  local key = kind .. inst
  local l = polys[key]
  if l then return l end
  l = {}
  polys[key] = l
  local src = kind == "z" and DB and DB.zbord or (_G.ForeverDBFull and _G.ForeverDBFull.abord)
  -- zone outlines redrawn by hand (the author's dev tools: EverArrowCollect.zbord, sent to ForeverDB) win
  local over = kind == "z" and EverArrowCollect and type(EverArrowCollect.zbord) == "table" and EverArrowCollect.zbord
  local merged = src or {}
  if over and next(over) then
    merged = {}
    for id, e in pairs(src or {}) do merged[id] = e end
    for id, e in pairs(over) do if type(e) == "table" and e.w then merged[tonumber(id) or id] = e end end
  end
  for id, e in pairs(merged) do
    if e.c == inst and e.w then
      local minx, maxx = math.huge, -math.huge
      for _, loop in ipairs(e.w) do
        for j = 1, #loop - 1, 2 do
          local x = loop[j]
          if x < minx then minx = x end
          if x > maxx then maxx = x end
        end
      end
      l[#l + 1] = { id, minx, maxx, e.w }
    end
  end
  return l
end
D._polyList = polyList
-- zones along the line x = xr: even-odd fill of each zone's loops -> y intervals
local function scanRow(list, xr)
  local out, ys = {}, {}
  for _, z in ipairs(list) do
    if xr >= z[2] and xr <= z[3] then
      local n = 0
      for _, loop in ipairs(z[4]) do
        local m = #loop
        local px, py = loop[m - 1], loop[m]
        for j = 1, m - 1, 2 do
          local x, y = loop[j], loop[j + 1]
          if (px <= xr) ~= (x <= xr) then
            n = n + 1
            ys[n] = py + (xr - px) * (y - py) / (x - px)
          end
          px, py = x, y
        end
      end
      if n > 1 then
        for j = n + 1, #ys do ys[j] = nil end
        table.sort(ys)
        for j = 1, n - 1, 2 do
          local o = #out
          out[o + 1], out[o + 2], out[o + 3] = ys[j], ys[j + 1], z[1]
        end
      end
    end
  end
  return out
end
-- agrid row string "zone*count,..." (columns from y = o downwards) -> y intervals
local function gridRow(s, o, c)
  local out, col = {}, 0
  for z, n in s:gmatch("(%d+)%*(%d+)") do
    z, n = tonumber(z), tonumber(n)
    if z ~= 0 then
      local o2 = #out
      out[o2 + 1], out[o2 + 2], out[o2 + 3] = o - (col + n) * c, o - col * c, z
    end
    col = col + n
  end
  return out
end
-- outlines redrawn by hand on this continent: the chunk grid (agrid) doesn't know them, use the outlines
local function edited(inst)
  if DB and DB.zbordEd and DB.zbordEd[inst] then return true end
  for _, e in pairs(EverArrowCollect and type(EverArrowCollect.zbord) == "table" and EverArrowCollect.zbord or {}) do
    if type(e) == "table" and e.c == inst then return true end
  end
  return false
end
local function rowOf(kind, inst, x)
  local g = kind == "z" and _G.ForeverDBFull and _G.ForeverDBFull.agrid and _G.ForeverDBFull.agrid[inst]
  if g and edited(inst) then g = nil end
  local o, c = (g and g.o) or GO, (g and g.c) or GC
  local r = math.floor((o - x) / c)
  local key = kind .. inst
  local t = rows[key]
  if not t then t = {}; rows[key] = t end
  local row = t[r]
  if row then return row end
  if rowsN >= ROWS_MAX then wipe(rows); rowsN = 0; t = {}; rows[key] = t end
  local s = g and g.z and g.z[r]
  if s then row = gridRow(s, o, c)
  else row = scanRow(polyList(kind, inst), o - (r + 0.5) * c) end
  t[r] = row
  rowsN = rowsN + 1
  return row
end
local function lookup(kind, i, x, y)
  if not (i and x and y) then return nil end
  local row = rowOf(kind, i, x)
  for j = 1, #row - 2, 3 do
    if y >= row[j] and y < row[j + 1] then return row[j + 2] end
  end
  return 0
end
-- does ForeverDB know this continent's zones?
local hasZones = {}
function D:HasBorders(i)
  if not DB or not DB.zbord or not i then return false end
  local h = hasZones[i]
  if h == nil then h = #polyList("z", i) > 0; hasZones[i] = h end
  return h
end
-- zone (areaID) at a world point: 0 = in no zone (sea, off the map), nil = no border data here
function D:ZoneAt(i, x, y)
  if not D:HasBorders(i) then return nil end
  return lookup("z", i, x, y)
end
-- sub-zone (town, camp, ...) at a world point: needs ForeverDBFull (abord), else nil
function D:SubZoneAt(i, x, y)
  if not (i and _G.ForeverDBFull and _G.ForeverDBFull.abord) then return nil end
  local z = lookup("a", i, x, y)
  return z ~= 0 and z or nil
end
function D:ForgetBorders() wipe(rows); rowsN = 0; wipe(polys); wipe(hasZones); if D.ForgetWalk then D.ForgetWalk() end end

-- zone border crossings: where people really walked from one zone into the next (Nav.lua records yours,
-- EverArrowCollect.zcross; ForeverDB zcross has everyone's; the author's dev tools add and remove them:
-- EverArrowCollect.zcrossDel). [continent][lowZone .. "-" .. highZone] = { x, y, ... }
local function pairKey(a, b) if a > b then a, b = b, a end return a .. "-" .. b end
D.ZonePair = pairKey
local DEL_NEAR = 40
local function deleted(i, k, x, y)
  local del = EverArrowCollect and type(EverArrowCollect.zcrossDel) == "table" and EverArrowCollect.zcrossDel[i]
  local l = del and del[k]
  for j = 1, #(l or {}) - 1, 2 do
    if (l[j] - x) ^ 2 + (l[j + 1] - y) ^ 2 <= DEL_NEAR * DEL_NEAR then return true end
  end
  local dbd = DB and DB.zcrossDel and DB.zcrossDel[i] and DB.zcrossDel[i][k]
  for j = 1, #(dbd or {}) - 1, 2 do
    if (dbd[j] - x) ^ 2 + (dbd[j + 1] - y) ^ 2 <= DEL_NEAR * DEL_NEAR then return true end
  end
  return false
end
-- every crossing of a continent: { x, y, a, b, own } (yours first, then ForeverDB's not near one of
-- yours, minus deleted ones). Rebuilt when D.crossVer changes.
local crossCache = {}
D.crossVer = 0
function D:CrossList(i)
  local c = crossCache[i]
  if c and c.v == D.crossVer then return c end
  c = { v = D.crossVer }
  crossCache[i] = c
  local function add(t, own)
    for k, l in pairs(t or {}) do
      local za, zb = tostring(k):match("^(%d+)%-(%d+)$")
      za, zb = tonumber(za), tonumber(zb)
      if za and type(l) == "table" then
        for j = 1, #l - 1, 2 do
          local x, y = l[j], l[j + 1]
          if not deleted(i, k, x, y) then
            local dup
            for _, q in ipairs(c) do
              if q.a == za and q.b == zb and (q.x - x) ^ 2 + (q.y - y) ^ 2 < 900 then dup = true; break end
            end
            if not dup then c[#c + 1] = { x = x, y = y, a = za, b = zb, own = own } end
          end
        end
      end
    end
  end
  add(EverArrowCollect and EverArrowCollect.zcross and EverArrowCollect.zcross[i], true)
  add(DB and DB.zcross and DB.zcross[i], false)
  c.dist = {}                        -- [from node] = { [node] = walking yards through crossings }
  c.prev = {}                        -- [from node] = { [node] = the node before it on that walk }
  return c
end
-- the author's dev tools: add / remove a crossing, save / drop a zone's outline (all sent to ForeverDB)
function D:AddCrossing(i, za, zb, x, y)
  EverArrowCollect.zcross = EverArrowCollect.zcross or {}
  local ci = EverArrowCollect.zcross[i] or {}
  EverArrowCollect.zcross[i] = ci
  local k = pairKey(za, zb)
  local l = ci[k] or {}
  ci[k] = l
  l[#l + 1] = math.floor(x + 0.5); l[#l + 1] = math.floor(y + 0.5)
  -- (a crossing put back where one was removed: not removed any more)
  local del = type(EverArrowCollect.zcrossDel) == "table" and EverArrowCollect.zcrossDel[i] and EverArrowCollect.zcrossDel[i][k]
  if del then
    for j = #del - 1, 1, -2 do
      if (del[j] - x) ^ 2 + (del[j + 1] - y) ^ 2 <= DEL_NEAR * DEL_NEAR then table.remove(del, j + 1); table.remove(del, j) end
    end
  end
  D:CrossingsChanged()
end
function D:RemoveCrossing(i, za, zb, x, y)
  local k = pairKey(za, zb)
  local own = EverArrowCollect.zcross and EverArrowCollect.zcross[i] and EverArrowCollect.zcross[i][k]
  if own then
    for j = #own - 1, 1, -2 do
      if (own[j] - x) ^ 2 + (own[j + 1] - y) ^ 2 <= 25 then table.remove(own, j + 1); table.remove(own, j) end
    end
  end
  EverArrowCollect.zcrossDel = type(EverArrowCollect.zcrossDel) == "table" and EverArrowCollect.zcrossDel or {}
  local di = EverArrowCollect.zcrossDel[i] or {}
  EverArrowCollect.zcrossDel[i] = di
  local l = di[k] or {}
  di[k] = l
  l[#l + 1] = math.floor(x + 0.5); l[#l + 1] = math.floor(y + 0.5)
  D:CrossingsChanged()
end
function D:SetZoneOutline(zone, inst, loops)
  EverArrowCollect.zbord = type(EverArrowCollect.zbord) == "table" and EverArrowCollect.zbord or {}
  if loops then EverArrowCollect.zbord[zone] = { c = inst, w = loops, t = time and time() or 0 }
  else EverArrowCollect.zbord[zone] = nil end
  D:ForgetBorders()
  D:CrossingsChanged()
  if Q.Nav then Q.Nav:Forget() end
end
-- a zone's outline as the database has it (or yours)
function D:ZoneOutline(zone)
  local o = EverArrowCollect and type(EverArrowCollect.zbord) == "table" and EverArrowCollect.zbord[zone]
  if type(o) == "table" and o.w then return o end
  return DB and DB.zbord and DB.zbord[zone]
end
function D:CrossingsChanged()
  D.crossVer = D.crossVer + 1
  wipe(crossCache)
  D.ForgetWalk()
  if D.ForgetBorderMemo then D.ForgetBorderMemo() end
end
-- the crossings between two zones as a flat { x, y, ... } list (and nil: kept for older callers)
function D:Crossings(i, za, zb)
  local out = {}
  for _, q in ipairs(D:CrossList(i)) do
    if (q.a == za and q.b == zb) or (q.a == zb and q.b == za) then out[#out + 1] = q.x; out[#out + 1] = q.y end
  end
  return out, nil
end
local function bestCrossing(list, ax, ay, bx, by, best, bd)
  for j = 1, #(list or {}) - 1, 2 do
    local cx, cy = list[j], list[j + 1]
    local d = math.sqrt((ax - cx) ^ 2 + (ay - cy) ^ 2) + math.sqrt((bx - cx) ^ 2 + (by - cy) ^ 2)
    if not bd or d < bd then best, bd = j, d; D._cx, D._cy = cx, cy end
  end
  return best, bd
end

-- ------------------------------------------------------------------ walking between zones
-- The crossings make a network: from one crossing you can walk to any other crossing of the zones it
-- joins. A walk from a to b in another zone goes a -> crossings -> b; the shortest one (Dijkstra) is the
-- real distance when the zones only meet through mountains - not the straight line over them.
-- nil when the network doesn't reach (not enough crossings known yet).
local function inZone(q, z) return q.a == z or q.b == z end
local function fromNode(c, s)
  local d = c.dist[s]
  if d then return d, c.prev[s] end
  d = {}
  c.dist[s] = d
  local pv = {}
  c.prev = c.prev or {}
  c.prev[s] = pv
  local n = #c
  local done = {}
  d[s] = 0
  for _ = 1, n do
    local u, ud
    for k = 1, n do
      if not done[k] and d[k] and (not ud or d[k] < ud) then u, ud = k, d[k] end
    end
    if not u then break end
    done[u] = true
    local qu = c[u]
    for k = 1, n do
      if not done[k] then
        local qk = c[k]
        if inZone(qk, qu.a) or inZone(qk, qu.b) then
          local nd = ud + math.sqrt((qu.x - qk.x) ^ 2 + (qu.y - qk.y) ^ 2)
          if not d[k] or nd < d[k] then d[k] = nd; pv[k] = u end
        end
      end
    end
  end
  return d, pv
end
local walkMemo2, walkN = {}, 0
function D.ForgetWalk() wipe(walkMemo2); walkN = 0 end
-- walking yards from a to b through the crossings, and the first crossing on the way (nil: unknown)
function D.ZoneWalk(a, b)
  if not (a and b) or a.i ~= b.i or not D:HasBorders(a.i) then return nil end
  local za, zb = D:ZoneAt(a.i, a.x, a.y), D:ZoneAt(b.i, b.x, b.y)
  if not za or za == 0 or not zb or zb == 0 or za == zb then return nil end
  local f = math.floor
  local key = (((a.i * 1000 + f(a.x / 50) + 500) * 1000 + f(a.y / 50) + 500) * 1000 + f(b.x / 50) + 500) * 1000 + f(b.y / 50) + 500
  local m = walkMemo2[key]
  if m ~= nil then if m then return m[1], m[2], m[3] end return nil end
  local c = D:CrossList(a.i)
  local best, first, bs, bt
  for s = 1, #c do
    local qs = c[s]
    if inZone(qs, za) then
      local ds = math.sqrt((a.x - qs.x) ^ 2 + (a.y - qs.y) ^ 2)
      if not best or ds < best then
        local d = fromNode(c, s)
        for t = 1, #c do
          local qt = c[t]
          if d[t] and inZone(qt, zb) then
            local total = ds + d[t] + math.sqrt((b.x - qt.x) ^ 2 + (b.y - qt.y) ^ 2)
            if not best or total < best then best, first, bs, bt = total, qs, s, t end
          end
        end
      end
    end
  end
  local path
  if best then
    -- the crossings on the way, in order
    local _, pv = fromNode(c, bs)
    local rev, k = {}, bt
    while k do
      rev[#rev + 1] = { i = a.i, x = c[k].x, y = c[k].y }
      if k == bs then break end
      k = pv[k]
    end
    path = {}
    for j = #rev, 1, -1 do path[#path + 1] = rev[j] end
  end
  if walkN >= 5000 then wipe(walkMemo2); walkN = 0 end
  walkMemo2[key] = best and { best, path[1], path } or false
  walkN = walkN + 1
  if best then return best, path[1], path end
end
-- the crossings to walk through from a to b (in order), nil when they're in one zone / unknown
function D.ZoneWalkPath(a, b)
  local key
  local w, first, path = D.ZoneWalk(a, b)
  return w and path or nil
end

-- the straight line from a to b against the zone borders: how many borders it crosses, how much of it
-- runs through no zone (sea), and the extra yards a walk round them is likely to need (through the
-- crossings network where it reaches, else a typical detour per border). Remembered (points to 50 yards).
local BORDER_EXTRA = 140        -- yards: going round to a border's pass nobody recorded yet
local VOID_EXTRA = 0.7          -- a stretch over open sea / off the map costs this much more again
local memo, memoN = {}, 0
D.ForgetBorderMemo = function() wipe(memo); memoN = 0 end
function D.BorderExtra(a, b)
  if not (a and b) or a.i ~= b.i or not D:HasBorders(a.i) then return 0, 0, 0 end
  local s = D.Dist(a, b)
  if s < 60 then return 0, 0, 0 end
  local f = math.floor                -- (a number key: 50-yard cells of both ends; continents up to 9000)
  local key = (((a.i * 1000 + f(a.x / 50) + 500) * 1000 + f(a.y / 50) + 500) * 1000 + f(b.x / 50) + 500) * 1000 + f(b.y / 50) + 500
  local e = memo[key]
  if e then return e[1], e[2], e[3] end
  local n = math.min(80, math.max(2, math.floor(s / 50)))
  local dx, dy = (b.x - a.x) / n, (b.y - a.y) / n
  local prev = D:ZoneAt(a.i, a.x, a.y)
  local lastZone, lastX, lastY = prev ~= 0 and prev or nil, a.x, a.y
  local borders, void, extra = 0, 0, 0
  for k = 1, n do
    local x, y = a.x + dx * k, a.y + dy * k
    local z = D:ZoneAt(a.i, x, y)
    if z == 0 then void = void + s / n
    elseif z ~= lastZone then
      if lastZone then
        borders = borders + 1
        local own = D:Crossings(a.i, lastZone, z)
        local j, bd = bestCrossing(own, lastX, lastY, x, y)
        local straight = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2)
        extra = extra + (bd and math.min(BORDER_EXTRA * 3, bd - straight) or BORDER_EXTRA)
      end
      lastZone = z
    end
    if z ~= 0 then lastX, lastY = x, y end
  end
  extra = extra + void * VOID_EXTRA
  -- the crossings network knows the real way round (it may go through a third zone)
  local zw = borders > 0 and D.ZoneWalk(a, b)
  if zw then extra = math.max(extra, zw - s) end
  extra = math.min(s * 3, extra)
  if memoN >= 5000 then wipe(memo); memoN = 0 end
  memo[key] = { extra, borders, void }
  memoN = memoN + 1
  return extra, borders, void
end

-- a far target in another zone: the crossing to walk through first (nil: none known / not worth it)
function D:BorderVia(from, to)
  if not (from and to) or from.i ~= to.i or not D:HasBorders(from.i) then return nil end
  local zw, first = D.ZoneWalk(from, to)
  if not zw or zw > D.Dist(from, to) * 3 then return nil end
  return first
end
