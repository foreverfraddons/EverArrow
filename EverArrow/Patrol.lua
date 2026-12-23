-- EverArrow: creatures that walk a long route (Rexxar, from Feralas through Desolace to Stonetalon and back). User
-- 2026-12-22: "not pathing rexxar patrol route properly when guiding this or things like this it should go the the
-- nearest end point and guide them the whole path which allows for the highest success rate of finding the mob".
--   * a target that is such a creature (or a quest you hand in to one): the way goes to the nearer end of its route,
--     then along the whole of it to the other end - it walks there and back between the two, so you meet it on the way.
--     A round (no ends): from the nearest spot on it, against the way it walks, once round.
--   * at the end without meeting it: back the other way.
--   * it comes in sight (name plate, target, mouse): the arrow says so and waits; out of sight again, it goes on.
--   * the whole route still to walk is drawn on the world map and the minimap.
-- The routes: ForeverDB wpath["c123"] = { { continent, loop (0 there and back / 1 a round), x, y, z, x, y, z, ... }, ... }
-- (the server databases' own); before it the lines Questie draws, when Questie is there (user 2026-12-22: "Not routing
-- rexxar properly still look how questie is drawing it"); before both ptl (recorded in the game with /qc patrol).
-- Where you are on it is kept per creature (also over a /reload), so a detour doesn't start it over.
local I = EverArrow
local D = I.Data
local PT = {}
I.Patrol = PT

local NEAR_END = 25          -- yd: at the end of the route it starts from
local ON_WAY = 14            -- yd: on the route itself: straight along it
local JOIN = 45              -- yd: beside it: counts as having come that far
local AHEAD = 220            -- yd of route ahead looked at for where you are (a bend cut off)
local FROM_SPOT = 200        -- yd: the spot asked for has to lie on the route, give or take
local MIN_LEN = 80
local KEEP = 900             -- s: a walk along it broken off is gone on with
local LOST = 4               -- s out of sight before the arrow goes on

local function now() return GetTime and GetTime() or 0 end
local function clock() return time and time() or 0 end

-- ------------------------------------------------------------------ the routes
local loadedAt = now()
local lanes = {}             -- key -> { { i, loop, p = { { i, x, y, z } }, len } }
local function lane(i, loop, pts)
  if #pts < 2 then return nil end
  local len = 0
  for k = 2, #pts do len = len + D.Dist(pts[k - 1], pts[k]) end
  if len < MIN_LEN then return nil end
  return { i = i, loop = loop, p = pts, len = len }
end
-- Questie's lines are pieces: one or more per zone, each in any direction, some there and back in one. Made one again:
-- marks every STEP yd along all of them, one mark where several lie on each other, the marks joined to the nearest ones,
-- and the longest way through that - from one end of the route to the other (a round: once round it).
local STEP, SAME, GAP, MOST = 15, 14, 260, 500
local ARM = 40               -- yd: a side arm of the route longer than this is walked too, there and back
-- (points not needed: less than tol off the line without them)
local function thin(p, tol)
  local keep, todo = { [1] = true, [#p] = true }, { { 1, #p } }
  while #todo > 0 do
    local s = table.remove(todo)
    local a, b = p[s[1]], p[s[2]]
    local bd, bk = tol, nil
    local dx, dy = b.x - a.x, b.y - a.y
    local l2 = dx * dx + dy * dy
    for k = s[1] + 1, s[2] - 1 do
      local u = l2 > 0 and math.max(0, math.min(1, ((p[k].x - a.x) * dx + (p[k].y - a.y) * dy) / l2)) or 0
      local d = math.sqrt((p[k].x - a.x - dx * u) ^ 2 + (p[k].y - a.y - dy * u) ^ 2)
      if d > bd then bd, bk = d, k end
    end
    if bk then keep[bk] = true; todo[#todo + 1] = { s[1], bk }; todo[#todo + 1] = { bk, s[2] } end
  end
  local out = {}
  for k = 1, #p do if keep[k] then out[#out + 1] = p[k] end end
  return out
end
local function join(lines)
  local out = {}
  local byInst = {}
  for _, l in ipairs(lines) do
    local i = l[1].i
    byInst[i] = byInst[i] or {}
    table.insert(byInst[i], l)
  end
  for i, ls in pairs(byInst) do
    local total = 0
    for _, l in ipairs(ls) do for k = 2, #l do total = total + D.Dist(l[k - 1], l[k]) end end
    local step = math.max(STEP, total / MOST)
    local same = step * SAME / STEP
    local m = {}
    local function mark(x, y)
      for _, q in ipairs(m) do if (q.x - x) ^ 2 + (q.y - y) ^ 2 < same * same then return end end
      m[#m + 1] = { i = i, x = x, y = y }
    end
    for _, l in ipairs(ls) do
      mark(l[1].x, l[1].y)
      local left = step
      for k = 2, #l do
        local a, b = l[k - 1], l[k]
        local d = D.Dist(a, b)
        local at = left
        while at <= d do mark(a.x + (b.x - a.x) * at / d, a.y + (b.y - a.y) * at / d); at = at + step end
        left = at - d
      end
      mark(l[#l].x, l[#l].y)
    end
    -- the marks joined to their nearest (a tree); pieces farther apart than GAP are routes of their own
    local n = #m
    local inTree, best, from, near = {}, {}, {}, {}
    for k = 1, n do near[k] = {} end
    for s = 1, n do
      if not inTree[s] then
        local group, cur = { s }, s
        inTree[s] = true
        for k = 1, n do best[k], from[k] = nil, nil end
        while cur do
          for k = 1, n do
            if not inTree[k] then
              local d = (m[k].x - m[cur].x) ^ 2 + (m[k].y - m[cur].y) ^ 2
              if d <= GAP * GAP and (not best[k] or d < best[k]) then best[k], from[k] = d, cur end
            end
          end
          local nx
          for k = 1, n do if not inTree[k] and best[k] and (not nx or best[k] < best[nx]) then nx = k end end
          if nx then
            inTree[nx] = true
            local d = math.sqrt(best[nx])
            table.insert(near[nx], { from[nx], d }); table.insert(near[from[nx]], { nx, d })
            group[#group + 1] = nx
          end
          cur = nx
        end
        -- the two marks farthest apart along it
        local function farthest(a)
          local dist, prev, todo = { [a] = 0 }, {}, { a }
          local bk = a
          while #todo > 0 do
            local k = table.remove(todo)
            if dist[k] > dist[bk] then bk = k end
            for _, e in ipairs(near[k]) do
              if not dist[e[1]] then dist[e[1]] = dist[k] + e[2]; prev[e[1]] = k; todo[#todo + 1] = e[1] end
            end
          end
          return bk, prev
        end
        if #group >= 2 then
          local a = farthest(s)
          local b, prev = farthest(a)
          local p, on = {}, {}
          local main, k = {}, b
          while k do main[#main + 1] = k; on[k] = true; k = prev[k] end
          -- (how far an arm reaches, from mark v away from u)
          local function reach(v, u)
            local far, todo = 0, { { v, u, 0 } }
            while #todo > 0 do
              local s2 = table.remove(todo)
              far = math.max(far, s2[3])
              for _, e in ipairs(near[s2[1]]) do if e[1] ~= s2[2] then todo[#todo + 1] = { e[1], s2[1], s2[3] + e[2] } end end
            end
            return far
          end
          local function arm(v, u, deep)
            p[#p + 1] = m[v]
            for _, e in ipairs(near[v]) do
              if e[1] ~= u and deep < 150 and (e[2] + reach(e[1], v) > ARM or #near[v] == 2) then arm(e[1], v, deep + 1); p[#p + 1] = m[v] end
            end
          end
          for _, v in ipairs(main) do
            p[#p + 1] = m[v]
            for _, e in ipairs(near[v]) do
              if not on[e[1]] and e[2] + reach(e[1], v) > ARM then arm(e[1], v, 0); p[#p + 1] = m[v] end
            end
          end
          -- (its ends side by side: a round, cut open at one place)
          local loop = #p > 8 and D.Dist(p[1], p[#p]) < step * 3
          out[#out + 1] = lane(i, loop, thin(p, 4))
        end
      end
    end
  end
  return out
end
PT.Join = join
-- is Questie there, and has it loaded its data? -> its database, zones ; nil, true: there but not ready yet
local function questie()
  local Q, QL = rawget(_G, "Questie"), rawget(_G, "QuestieLoader")
  if not (type(QL) == "table" and QL.ImportModule) then return nil end
  if type(Q) == "table" and type(Q.API) == "table" and not Q.API.isReady then return nil, true end
  local ok, q = pcall(QL.ImportModule, QL, "QuestieDB")
  local ok2, z = pcall(QL.ImportModule, QL, "ZoneDB")
  if ok and ok2 and type(q) == "table" and type(z) == "table" and q.QueryNPCSingle and z.GetUiMapIdByAreaId then return q, z end
end
local function fromQuestie(id)
  local q, z = questie()
  if not q then return nil, z end
  local ok, way = pcall(q.QueryNPCSingle, id, "waypoints")
  if not ok or type(way) ~= "table" then return nil end
  local lines = {}
  for area, list in pairs(way) do
    local okM, map = pcall(z.GetUiMapIdByAreaId, z, area)
    if okM and type(map) == "number" and type(list) == "table" then
      for _, l in ipairs(list) do
        local pts = {}
        for _, c in ipairs(type(l) == "table" and l or {}) do
          local x, y = type(c) == "table" and c[1], type(c) == "table" and c[2]
          if type(x) == "number" and type(y) == "number" and x >= 0 and y >= 0 then
            local i, wx, wy = D:WorldPos(map, x / 100, y / 100)
            -- (the open world only: no battlegrounds)
            if i and D:World()[i] and (not pts[1] or pts[1].i == i) then pts[#pts + 1] = { i = i, x = wx, y = wy } end
          end
        end
        if #pts >= 2 then lines[#lines + 1] = pts end
      end
    end
  end
  return #lines > 0 and join(lines) or nil
end
-- (one of many of its kind is found at its camp - only a creature that stands in a few places is looked for this way)
local function few(key) return #D:Points(key) <= 3 end

function PT.Lanes(key)
  if type(key) ~= "string" or key:sub(1, 1) ~= "c" or not D.db then return nil end
  local c = lanes[key]
  if c ~= nil then return c or nil end
  c = {}
  local rec = D.db.ptl and D.db.ptl[key]
  for map, l in pairs(type(rec) == "table" and rec or {}) do
    local pts = {}
    for k = 1, #l - 1, 2 do
      local i, x, y = D:WorldPos(tonumber(map) or map, l[k] / 1000, l[k + 1] / 1000)
      if i and (not pts[1] or pts[1].i == i) then pts[#pts + 1] = { i = i, x = x, y = y } end
    end
    -- (followed all the way round it ends where it began)
    local n = #pts
    local loop = n > 3 and D.Dist(pts[1], pts[n]) < 60
    c[#c + 1] = n > 1 and lane(pts[1].i, loop, pts) or nil
  end
  local waiting
  if #c == 0 and few(key) then
    local q, soon = fromQuestie(tonumber(key:sub(2)))
    if q then c = q end
    waiting = soon
  end
  -- (Questie still loading: no route yet - half a minute at most - or a walk kept over a /reload would start over on
  -- another line of the same route)
  if waiting and now() - loadedAt < 30 then return nil end
  if #c == 0 then
    for _, r in ipairs(D.db.wpath and D.db.wpath[key] or {}) do
      local pts = {}
      for k = 3, #r - 2, 3 do pts[#pts + 1] = { i = r[1], x = r[k], y = r[k + 1], z = r[k + 2] } end
      c[#c + 1] = lane(r[1], r[2] == 1, pts)
    end
  end
  lanes[key] = #c > 0 and c or false
  return lanes[key] or nil
end
-- the nearest spot of a line of points to p -> distance, index of the point before it, share of the way to the next
local function nearest(pts, p, from, to)
  local bd, bk, bu
  for k = from or 1, math.min(to or #pts, #pts) - 1 do
    local a, b = pts[k], pts[k + 1]
    local dx, dy = b.x - a.x, b.y - a.y
    local l2 = dx * dx + dy * dy
    local u = l2 > 0 and math.max(0, math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2)) or 0
    local d = math.sqrt((p.x - a.x - dx * u) ^ 2 + (p.y - a.y - dy * u) ^ 2)
    if not bd or d < bd then bd, bk, bu = d, k, u end
  end
  return bd, bk, bu
end
-- the route the creature with this key walks past pt -> { key, lane } or nil
function PT.For(key, pt)
  local list = pt and PT.Lanes(key)
  if not list then return nil end
  local best, bd
  for _, l in ipairs(list) do
    if l.i == pt.i then
      local d = nearest(l.p, pt)
      if d and (not bd or d < bd) then best, bd = l, d end
    end
  end
  if not best or bd > FROM_SPOT then return nil end
  return { key = key, lane = best }
end
-- the person a quest is handed in to, when they walk a route past the spot the game gives -> key or nil
function PT.Ender(qid, pt)
  local l = D.db and D.db.qe and D.db.qe[qid]
  for _, key in ipairs(type(l) == "table" and l or {}) do
    if PT.For(key, pt) then return key end
  end
end

-- a waypoint with only a name (Questie's icons and lines, Ctrl-clicked: "Rexxar") -> the creature of that name whose
-- route passes there
local byName
function PT.Named(name, pt)
  if type(name) ~= "string" or name == "" or not (pt and D.db and D.db.npc) then return nil end
  if not byName then
    byName = {}
    for id, r in pairs(D.db.npc) do
      local n = type(r) == "table" and r[1]
      if type(n) == "string" then
        local l = byName[n]
        if l then l[#l + 1] = id else byName[n] = { id } end
      end
    end
  end
  for _, id in ipairs(byName[name] or {}) do
    if PT.For("c" .. id, pt) then return "c" .. id end
  end
end

-- ------------------------------------------------------------------ the walk along one
local walks = {}             -- key -> { key, lane, rev, from, s, phase, at, run, cum }
-- the points to walk, in order: from one end to the other, or once round against its way from the nearest spot
local function lay(w)
  local p, run = w.lane.p, {}
  if w.lane.loop then
    local n = #p
    local k0 = math.max(1, math.min(n, w.from or 1))
    for k = 0, n do run[#run + 1] = p[(k0 - 1 - k) % n + 1] end
  else
    for k = 1, #p do run[k] = p[w.rev and #p + 1 - k or k] end
  end
  w.run, w.cum = run, { 0 }
  for k = 2, #run do w.cum[k] = w.cum[k - 1] + D.Dist(run[k - 1], run[k]) end
  w.len = w.cum[#run]
end
-- which end first: the nearer one (a round: its nearest spot)
local function begin(w, here)
  w.phase, w.s, w.seen, w.join = "go", 0, nil, nil
  w.decided = here and here.i == w.lane.i or nil
  if w.lane.loop then
    local bd
    w.from = 1
    for k, q in ipairs(w.lane.p) do
      local d = w.decided and D.Dist(here, q) or k
      if not bd or d < bd then w.from, bd = k, d end
    end
  else
    local p = w.lane.p
    w.rev = (w.decided and D.Dist(here, p[#p]) < D.Dist(here, p[1])) or false
  end
  lay(w)
end
local function save(w)
  w.at = clock()
  if I.char then I.char.patrol = { key = w.key, i = w.lane.i, n = #w.lane.p, rev = w.rev, from = w.from, s = math.floor(w.s), phase = w.phase, at = w.at } end
end
-- the spot s yards along -> point, index of the route's point before it
local function along(w, s)
  local cum, run = w.cum, w.run
  s = math.max(0, math.min(w.len, s))
  local k = 1
  while k < #run - 1 and cum[k + 1] < s do k = k + 1 end
  local a, b = run[k], run[k + 1]
  local l = cum[k + 1] - cum[k]
  local u = l > 0 and (s - cum[k]) / l or 0
  return { i = a.i, x = a.x + (b.x - a.x) * u, y = a.y + (b.y - a.y) * u, z = a.z and b.z and a.z + (b.z - a.z) * u or nil }, k
end
local function walkOf(t, here)
  local w = walks[t.patrol.key]
  if w and w.lane == t.patrol.lane then
    -- (gone on with, unless it was left long ago or you're somewhere else by now)
    if clock() - (w.at or 0) <= KEEP and not (w.phase == "walk" and here and (here.i ~= w.lane.i or D.Dist(here, (along(w, w.s))) > 900)) then return w end
  end
  w = { key = t.patrol.key, lane = t.patrol.lane }
  local k = I.char and I.char.patrol
  begin(w, here)
  -- (a /reload on the way)
  if not walks[w.key] and type(k) == "table" and k.key == w.key and k.i == w.lane.i and k.n == #w.lane.p and k.phase == "walk"
    and clock() - (tonumber(k.at) or 0) <= KEEP then
    w.rev, w.from, w.phase = k.rev and true or false, k.from, "walk"
    lay(w)
    w.s = math.max(0, math.min(w.len, tonumber(k.s) or 0))
    if here and (here.i ~= w.lane.i or D.Dist(here, (along(w, w.s))) > 900) then begin(w, here) end
  end
  walks[w.key] = w
  save(w)
  return w
end

-- the walk of what is being led to right now
local function active()
  local t = I.GetTarget and I:GetTarget()
  if not (t and t.patrol and not t.done) then return nil end
  local w = walks[t.patrol.key]
  return w and w.lane == t.patrol.lane and w or nil, t
end
-- (Providers: about to lead to t) -> where to, "go" (to the end it starts from) / "walk" (along it, to the other end)
function PT.Lead(t)
  if not (t and t.patrol) then return nil end
  local w = walkOf(t, D:PlayerPos())
  return w.phase == "walk" and w.run[#w.run] or w.run[1], w.phase
end
function PT.Walking() local w = active(); return w ~= nil and w.phase == "walk" end
-- in sight right now -> its name
function PT.Seen()
  local w, t = active()
  if not (w and w.seen) then return nil end
  return w.name or t.npcName or "It"
end
-- the target's spot for whoever asks where you're headed (a gathering detour): the way on, not the spot in the data
function PT.Spot(t)
  local w = t and t.patrol and walks[t.patrol.key]
  if not w then return t and t.pt end
  if w.phase == "go" then return w.run[1] end
  return (along(w, w.s + 60))
end
-- the way (Track:Path): what is left of the route, from where you are
function PT.Way(here, route)
  local w = active()
  if not (w and here and here.i == w.lane.i) then return nil end
  if w.phase == "go" then return nil, w.run end
  local d = nearest(w.run, here)
  local list
  local ahead, k = along(w, w.s + 12)
  -- (on it: straight along it - the creature walks the same line. Off it: the way back to it first)
  local M = I.Mesh
  local clear = d <= ON_WAY and D.Dist(here, ahead) < 60
  if clear and M and M.Has and M.Clear and M.Has(here.i) then
    local ok, c = pcall(M.Clear, here.i, here.x, here.y, ahead.x, ahead.y, nil, ahead.z)
    clear = not ok or c or M.missed or false
  end
  if clear then
    list = { ahead }
  else
    -- (one spot for a stretch: a new one each step would be searched for over and over)
    local g = math.min(w.len, math.floor((w.s + 75) / 60) * 60)      -- (15 to 75 yd ahead)
    if not w.join or w.joinAt ~= g then w.join, w.joinAt = along(w, g), g end
    ahead = w.join
    k = select(2, along(w, g))
    local r = route(ahead)
    if r and r.pending then return r end
    list = {}
    for _, q in ipairs(r or { ahead }) do list[#list + 1] = q end
  end
  for n = k + 1, #w.run do
    if D.Dist(list[#list], w.run[n]) > 3 then list[#list + 1] = w.run[n] end
  end
  return list
end
-- what the arrow says under it
function PT.Text(here, aim)
  local w = active()
  if not (w and here and here.i == w.lane.i) then return nil end
  if w.phase == "walk" then return "follow its patrol\n" .. I.Yards(math.max(0, w.len - w.s)) .. " left" end
  if aim and D.Dist(aim, w.run[1]) < 5 then return I.Yards(D.Dist(here, w.run[1])) .. "\nto where its patrol " .. (w.lane.loop and "passes" or "starts") end
end

-- ------------------------------------------------------------------ is it in sight?
local UNITS = { "target", "softfriend", "softinteract", "softenemy", "mouseover" }
for k = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. k end
local function inSight(key)
  for k = 1, #UNITS do
    local u = UNITS[k]
    if I.UnitKey(u) == key then
      local ok, dead = pcall(UnitIsDead, u)
      if not (ok and not I.Secret(dead) and dead == true) then
        local okN, n = pcall(UnitName, u)
        return true, okN and type(n) == "string" and not I.Secret(n) and n or nil
      end
    end
  end
  return false
end

-- ------------------------------------------------------------------ keeping up (4 a second)
local function relead() if I.Providers and I.Providers.Relead then I.Providers.Relead() end end
local function tick()
  local w, t = active()
  if not w or not I.ready or I.OnTaxi() then return end
  local here = D:PlayerPos()
  if not here then return end
  local tnow = now()
  local sees, name = inSight(w.key)
  if sees then
    w.name = name or w.name
    if not w.seen and (not w.told or tnow - w.told > 60) then
      I:Print("|cffe0b04a" .. (w.name or t.npcName or "It") .. "|r is in sight.")
      w.told = tnow
    end
    w.seen = tnow
    save(w)
    return
  elseif w.seen then
    if tnow - w.seen < LOST then return end
    w.seen = nil
  end
  -- (far away from the walk - a hearthstone, a flight, a boat: it starts over, from the end nearer to you now)
  if w.phase == "walk" and (here.i ~= w.lane.i or D.Dist(here, (along(w, w.s))) > 900) then
    w.awayAt = w.awayAt or tnow
    if tnow - w.awayAt >= 4 then
      w.awayAt = nil
      begin(w, here); save(w); relead()
    end
    return
  end
  w.awayAt = nil
  if here.i ~= w.lane.i then return end
  if w.phase == "go" then
    -- (come to its continent since, or far nearer the other end now: that end)
    if not w.decided then begin(w, here); save(w); relead(); return end
    if D.Dist(here, w.run[1]) <= NEAR_END then
      w.phase, w.s = "walk", 0
      save(w); relead()
    elseif not w.lane.loop and D.Dist(here, w.run[#w.run]) < 0.5 * D.Dist(here, w.run[1]) then
      begin(w, here); save(w); relead()
    end
    return
  end
  -- how far along it you've come: the nearest spot from a little behind to a bend ahead
  -- (the next 60 yd first; farther on only when you're off those: a route that comes back past itself isn't cut short)
  local function onto(s0, s1)
    local bd, bs
    for k = 1, #w.run - 1 do
      local c0, c1 = w.cum[k], w.cum[k + 1]
      if c1 > c0 and c1 >= s0 and c0 <= s1 then
        local a, b = w.run[k], w.run[k + 1]
        local L = c1 - c0
        local u = ((here.x - a.x) * (b.x - a.x) + (here.y - a.y) * (b.y - a.y)) / (L * L)
        u = math.max(math.max(0, (s0 - c0) / L), math.min(math.min(1, (s1 - c0) / L), u))
        local d = math.sqrt((here.x - a.x - (b.x - a.x) * u) ^ 2 + (here.y - a.y - (b.y - a.y) * u) ^ 2)
        if not bd or d < bd - 0.01 then bd, bs = d, c0 + L * u end
      end
    end
    return bd, bs
  end
  local d, s = onto(w.s, w.s + 60)
  if not (d and d <= JOIN) then d, s = onto(w.s, w.s + AHEAD) end
  if d and d <= JOIN and s > w.s then w.s = s end
  -- (where the arrow points is where you stand: on - at the tip of a stretch walked there and back the way back lies
  -- right on the way out)
  if D.Dist(here, (along(w, w.s + 12))) < 3 then w.s = math.min(w.len, w.s + 12) end
  if w.join and w.joinAt > w.s and D.Dist(here, w.join) < 3 then w.s = w.joinAt end
  if w.len - w.s <= NEAR_END + 5 and D.Dist(here, w.run[#w.run]) <= NEAR_END then
    -- the whole route walked and not met: back the other way (a round: round again)
    if not w.lane.loop then w.rev = not w.rev end
    lay(w)
    w.s, w.join = 0, nil
    if tnow - (w.turned or -60) > 30 then I:Print("Not met yet - " .. (w.lane.loop and "once more round its patrol." or "back along its patrol the other way.")) end
    w.turned = tnow
    save(w); relead()
    return
  end
  if clock() ~= w.at then save(w) end
end
PT.Tick = tick
-- (it died / the quest is done: the next time starts afresh)
function PT.Forget(key)
  walks[key] = nil
  if I.char and I.char.patrol and I.char.patrol.key == key then I.char.patrol = nil end
end
-- talking to it is being there (its route's ends aren't: Providers gives these targets stay = "patrol")
for _, ev in ipairs({ "GOSSIP_SHOW", "MERCHANT_SHOW", "TRAINER_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
  I:On(ev, function()
    local w, t = active()
    if not w or not (I.UnitKey("npc") == w.key or I.UnitKey("target") == w.key) then return end
    w.seen = now()
    if not t.stay and I.Track:Current() then
      I.Track:Stop("arrived")
      I:Print("You're there: |cffe0b04a" .. tostring(t.title or w.name or "it") .. "|r.")
    end
  end)
end
-- (Questie has loaded its data: what is being led to may have a route now)
I:On("IN_READY", function()
  local Q = rawget(_G, "Questie")
  local api = type(Q) == "table" and type(Q.API) == "table" and Q.API or nil
  if api and api.RegisterOnReady and not api.isReady then
    pcall(api.RegisterOnReady, function()
      I.After(1, function()
        lanes = {}
        if I.Providers and I.Providers.Repatrol then pcall(I.Providers.Repatrol) end
      end)
    end)
  end
end)
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.25, function() pcall(tick) end) end
end)
I:Command("patrol", "the patrol route of what you're being led to", function()
  local w, t = active()
  if not w then I:Print("What you're being led to has no known patrol route.") return end
  I:Print(("%s: %s, %s long. %s"):format(tostring(t.title or w.key), w.lane.loop and "walks a round" or "walks there and back", I.Yards(w.lane.len),
    w.phase == "go" and "On the way to where it starts." or (I.Yards(w.s) .. " walked, " .. I.Yards(w.len - w.s) .. " left.")))
end)
