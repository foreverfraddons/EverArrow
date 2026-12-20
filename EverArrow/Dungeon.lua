-- EverArrow: where you are inside a dungeon, from landmarks (user 2026-12-14: "Add position tracking for dungeon,
-- using our navmesh and questicus maps"). Inside an instance WoW Forever gives an addon neither your position nor
-- which way you face, nor the minimap compass (recorded, Inside.lua r72) - only your speed. So EverArrow knows where
-- you are at landmarks, and in between it goes by the way it gave you:
--   * entering: the spot the door puts you on (DG.ARRIVE: the world database's areatrigger_teleport targets -
--     AzerothCore's, GPL-2.0; classic instances only);
--   * a boss fight starting / ending (its spawn in ForeverDB);
--   * talking to an NPC, a quest window, looting something whose name the game tells (its spawn in ForeverDB);
--   * a quest objective counting up (a mob of that name - or an object / mob dropping that item - nearest the way);
--   * (r80, user 2026-12-19: "just update location when passing object/ doing bosses automatically, don't make the
--     user right click, I want it to read your location on its own as much as possible") the room you walk into -
--     the game names it (GetSubZoneText; Rooms.lua has each room's name and where it is); a creature whose name
--     plate comes up or that you target, an object you point at - where it stands, when that's nearer than the
--     margin you had (DG.Offer);
--   * you, on the dungeon map (DungeonMap.lua): right-click where you are - only to correct it now.
-- Between landmarks you're taken to be on the way to your target, as far along it as you've moved (your speed, added
-- up), with a margin that grows as you go. The arrow can't point (no facing): it says the way in words - "40 yd,
-- then turn left" - and the dungeon map shows it all.
local I = EverArrow
local D = I.Data
local DG = {}
I.Dungeon = DG

-- [instance map id] = { { x, y, z, facing, name, exit = true when it's a way in from the far end }, ... }
DG.ARRIVE = {
  [33] = { { -229.13, 2109.18, 76.89, 1.267, "Shadowfang Keep Entrance" } },
  [34] = { { 54.23, 0.28, -18.34, 6.260, "Stormwind Stockades Entrance" } },
  [36] = { { -16.40, -383.07, 61.78, 1.860, "DeadMines Entrance" } },
  [43] = { { -163.49, 132.90, -73.66, 5.830, "The Barrens - Wailing Caverns" } },
  [47] = { { 1943.00, 1544.63, 82.00, 1.380, "Razorfen Kraul Entrance" } },
  [48] = { { -151.89, 106.96, -39.87, 4.530, "Blackphantom Deeps Entrance" } },
  [70] = { { -226.80, 49.09, -46.03, 1.390, "Uldaman Entrance" }, { -214.02, 383.61, -38.77, 0.500, "Uldaman Exit", exit = true } },
  [90] = { { -332.22, -2.28, -150.86, 2.770, "Gnomeregan Entrance" }, { -736.51, 2.71, -249.99, 3.140, "Gnomeregan Train Depot Entrance" } },
  [109] = { { -319.24, 99.90, -131.85, 3.190, "Altar of Atal'Hakkar Entrance" } },
  [129] = { { 2592.55, 1107.50, 51.29, 4.740, "Razorfen Downs Entrance" } },
  [189] = { { 1688.99, 1053.48, 18.68, 0.001, "Scarlet Monastery - Graveyard (Entrance)" }, { 855.68, 1321.50, 18.67, 0.002, "Scarlet Monastery - Cathedral (Entrance)" }, { 1610.83, -323.43, 18.67, 6.280, "Scarlet Monastery - Armory (Entrance)" }, { 255.35, -209.09, 18.68, 6.267, "Scarlet Monastery - Library (Entrance)" } },
  [209] = { { 1213.52, 841.59, 8.93, 6.090, "Zul'Farrak Entrance" } },
  [229] = { { 78.51, -225.04, 49.84, 5.100, "Blackrock Spire - Searing Gorge Instance (Inside)" }, { 174.74, -474.77, 116.84, 3.200, "Blackrock Spire, Exit (from inside of Blackwing Lair Instance)", exit = true } },
  [230] = { { 456.93, 34.09, -68.09, 4.712, "Blackrock Depths Entrance" } },
  [249] = { { 29.16, -71.34, -8.18, 4.580, "Onyxia's Lair Entrance" } },
  [289] = { { 196.37, 127.05, 134.91, 6.090, "Scholomance Entrance" } },
  [309] = { { -11916.10, -1230.53, 92.53, 4.719, "Zul'Gurub Entrance" } },
  [329] = { { 3593.15, -3646.56, 138.50, 5.330, "Stratholme - Eastern Plaguelands Instance" }, { 3395.09, -3380.25, 142.70, 0.100, "Stratholme - Eastern Plaguelands Instance" }, { 3395.09, -3380.25, 142.70, 0.100, "Stratholme - Eastern Plaguelands Instance" } },
  [349] = { { 1019.69, -458.31, -43.43, 0.310, "Maraudon, Foulspore Cavern [Orange Wing] (Entrance)" }, { 752.91, -616.53, -33.11, 1.370, "Maraudon, The Wicked Grotto [Purple Wing] (Entrance)" } },
  [369] = { { 68.30, 2490.91, -4.30, 3.122, "Deeprun Tram - Stormwind Instance" }, { 69.25, 10.26, -4.30, 3.098, "Deeprun Tram - Ironforge Instance" } },
  [389] = { { 3.81, -14.82, -17.84, 4.390, "Ragefire Chasm - Ogrimmar Instance" } },
  [409] = { { 1091.89, -466.99, -105.08, 3.142, "The Molten Bridge" }, { 1091.89, -466.99, -105.08, 3.142, "The Molten Core Window Entrance" }, { 1091.89, -466.99, -105.08, 3.142, "The Molten Core Window(Lava) Entrance" } },
  [429] = { { 44.45, -154.82, -2.71, 0.000, "Dire Maul, East Wing [West] (Entrance)" }, { -201.11, -328.66, -2.72, 5.220, "Dire Maul, East Wing [South] (Entrance)" }, { 9.31, -837.09, -32.53, 0.000, "Dire Maul, East Wing [East] (Entrance)" }, { -62.97, 159.87, -3.46, 3.148, "Dire Maul, West Wing [South] (Entrance)" }, { 31.56, 159.45, -3.48, 0.010, "Dire Maul, West Wing [North] (Entrance)" }, { 255.25, -16.06, -2.59, 4.700, "Dire Maul, North Wing (Entrance)" } },
  [469] = { { -7673.03, -1106.08, 396.65, 0.703, "Blackwing Lair - Blackrock Mountain - Eastern Kingdoms" } },
  [509] = { { -8429.74, 1512.14, 31.91, 2.580, "Ruins Of Ahn'Qiraj (Outside)" } },
  [531] = { { -8231.33, 2010.60, 129.33, 0.930, "Ahn'Qiraj Temple (Outside)" } },
  [533] = { { 3005.68, -3447.77, 293.93, 4.650, "Naxxramas, East (Entrance)" }, { 3019.34, -3434.36, 293.99, 6.270, "Naxxramas, North (Entrance)" }, { 3005.90, -3420.58, 294.11, 1.580, "Naxxramas, West (Entrance)" }, { 2992.50, -3434.42, 293.94, 3.130, "Naxxramas, South (Entrance)" } },
}

local function now() return GetTime and GetTime() or 0 end
local function secret(v) return v ~= nil and I.Secret and I.Secret(v) or false end
local function plain(v) if v == nil or secret(v) then return nil end return v end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- the instance you're in: its map id and name (nil outside, and in the open world)
function DG.Inst()
  local okI, inside, kind = pcall(IsInInstance)
  inside, kind = plain(inside), plain(kind)
  if not (okI and inside) then return nil end
  if kind == "pvp" or kind == "arena" then return nil end
  local r = { pcall(GetInstanceInfo) }
  local id, name = r[1] and plain(r[9]) or nil, r[1] and plain(r[2]) or nil
  if not id then
    local ok, _, _, _, i = pcall(UnitPosition, "player")
    if ok then id = plain(i) end
  end
  id = tonumber(id)
  if not id or id == 0 or id == 1 then return nil end
  return id, name, kind
end

local S                                         -- { inst, name, anchor, moved, route, routeKey }
DG.State = function() return S end
-- (the quest objectives inside: see "the way to your quests' objectives" below)
local QSRC = "dungeon"
local QPRIO = 55
local qcur                                      -- { qid, key, x, y, obj }
local spotsCache = {}                           -- [qid] = entries (this instance's visit)

-- ------------------------------------------------------------------ the instance's spawns, by name
local idx
local function index(inst)
  if idx and idx.inst == inst then return idx end
  idx = { inst = inst, c = {}, o = {}, keys = {} }
  if not D:Load() then return idx end
  local db = D.db
  for key, list in pairs(db.spw or {}) do
    for _, g in ipairs(list) do
      if g[1] == inst then
        local kind, id = key:sub(1, 1), tonumber(key:sub(2))
        local rec = id and ((kind == "c" and db.npc and db.npc[id]) or (kind == "o" and db.obj and db.obj[id]))
        local name = rec and rec[1]
        if name and (kind == "c" or kind == "o") then
          local t = idx[kind][name] or {}
          idx[kind][name] = t
          local k = idx.keys[key] or {}
          idx.keys[key] = k
          for j = 2, #g - 1, 2 do
            local p = { key = key, x = g[j], y = g[j + 1] }
            t[#t + 1] = p
            k[#k + 1] = p
          end
        end
      end
    end
  end
  return idx
end
DG.Index = index

-- ------------------------------------------------------------------ saved across a /reload
local function save()
  if not I.char then return end
  if not S then I.char.dgState = nil; return end
  I.char.dgState = { inst = S.inst, anchor = S.anchor, moved = S.moved, at = time and time() or 0 }
end

local function spawnZ(x, y)
  return I.Mesh and I.Mesh.SpawnZ and I.Mesh.SpawnZ(S.inst, x, y) or nil
end
-- r: yards it may be off; why: what told it
function DG.SetAnchor(x, y, z, r, why)
  if not S then return false end
  S.anchor = { x = x, y = y, z = z or spawnZ(x, y), r = r or 10, why = why, t = now() }
  S.moved = 0
  S.route, S.routeKey = nil, nil
  save()
  I:Fire("IN_DUNGEON", S.anchor)
  return true
end

-- what put you where (the last 40; EverArrowDB.dglog, for /everarrow dungeon log)
local function note(s)
  if not I.db then return end
  I.db.dglog = type(I.db.dglog) == "table" and I.db.dglog or {}
  local l = I.db.dglog
  l[#l + 1] = (date and date("%H:%M:%S") or "") .. " " .. tostring(S and S.inst) .. " " .. s
  while #l > 40 do table.remove(l, 1) end
end
-- a landmark you passed: taken only when it tells more than what you're taken to be (a tighter margin), or when it
-- says the estimate is wrong (outside both margins); else the way you're on stays as it is
function DG.Offer(x, y, z, r, why)
  if not S then return false end
  local e = DG.Estimate()
  if e and e.r then
    local d = math.sqrt((x - e.x) ^ 2 + (y - e.y) ^ 2)
    if r >= e.r * 0.8 and d <= e.r + r then return false end
  end
  note(string.format("%s (%.0f,%.0f) within %.0f", tostring(why), x, y, r))
  return DG.SetAnchor(x, y, z, r, why)
end

-- ------------------------------------------------------------------ the way, and where along it you are
-- the target being led to, when it's in this instance
local function target()
  local t = I.GetTarget and I:GetTarget()
  if t and t.pt and S and t.pt.i == S.inst then return t end
end
DG.Target = target
-- where `moved` yards along a way puts you
local function along(route, moved)
  local left = moved
  for k = 1, #route - 1 do
    local p, q = route[k], route[k + 1]
    local d = dist(p, q)
    if left <= d then
      local f = d > 0 and left / d or 0
      return { x = p.x + (q.x - p.x) * f, y = p.y + (q.y - p.y) * f, z = (p.z and q.z) and (p.z + (q.z - p.z) * f) or (p.z or q.z), k = k }
    end
    left = left - d
  end
  local e = route[#route]
  return { x = e.x, y = e.y, z = e.z, k = #route - 1, atEnd = true }
end
function DG.Route()
  if not (S and S.anchor) then return nil end
  local t = target()
  if not t then return nil end
  local a, b = S.anchor, t.pt
  local key = string.format("%.1f:%.1f:%.1f:%.1f", a.x, a.y, b.x, b.y)
  if S.routeKey == key then return S.route end
  -- (a new target with no landmark since: the yards walked were along the old way - you're where they took you,
  -- and the new way starts there)
  if S.route and S.routeAnchor == a and (S.moved or 0) > 1 then
    local e = along(S.route, S.moved)
    DG.SetAnchor(e.x, e.y, e.z, a.r + S.moved * 0.2, "on the way")
    a = S.anchor
    key = string.format("%.1f:%.1f:%.1f:%.1f", a.x, a.y, b.x, b.y)
  end
  S.routeAnchor = a
  S.routeKey = key
  S.route = nil
  local Mh = I.Mesh
  if Mh and Mh.Has and Mh.Has(S.inst) then
    local ok, p = pcall(Mh.Path, S.inst, a.x, a.y, b.x, b.y, { az = a.z, bz = b.z or b.fz })
    if ok and type(p) == "table" and #p > 0 then
      local r = { { x = a.x, y = a.y, z = a.z } }
      for _, q in ipairs(p) do
        local last = r[#r]
        if dist(last, q) > 0.3 then r[#r + 1] = { x = q.x, y = q.y, z = q.z } end
      end
      if #r == 1 then r[2] = { x = b.x, y = b.y, z = b.z } end
      S.route = r
    end
  end
  -- (no walking map here, or no way found: straight to it)
  S.route = S.route or { { x = a.x, y = a.y, z = a.z }, { x = b.x, y = b.y, z = b.z } }
  return S.route
end
-- where you are taken to be: { x, y, z, r (yards it may be off), k (the leg you're on), onRoute }
function DG.Estimate()
  if not (S and S.anchor) then return nil end
  local route = DG.Route()
  local a = S.anchor
  if not route then return { x = a.x, y = a.y, z = a.z, r = a.r + S.moved } end   -- (which way you went: not known)
  local e = along(route, S.moved)
  e.r, e.onRoute = S.anchor.r + S.moved * 0.2, true
  return e
end

-- ------------------------------------------------------------------ the way in words
local function turnWord(deg)
  local s = deg > 0 and "left" or "right"
  local a = math.abs(deg)
  if a < 30 then return nil end
  if a < 60 then return "bear " .. s end
  if a < 135 then return "turn " .. s end
  return "turn back " .. s
end
local function round5(d) return math.max(5, math.floor(d / 5 + 0.5) * 5) end
-- -> list of { d = yards to it, turn = words, dz = height change after it }, total yards left
function DG.Steps()
  local e = DG.Estimate()
  local route = e and e.onRoute and DG.Route()
  if not route then return nil end
  local pts = { { x = e.x, y = e.y, z = e.z } }
  for k = (e.k or 1) + 1, #route do
    local q = route[k]
    if dist(pts[#pts], q) >= 3 or k == #route then pts[#pts + 1] = q end
  end
  local steps, total, acc = {}, 0, 0
  for j = 2, #pts do
    local p, q = pts[j - 1], pts[j]
    local d = dist(p, q)
    total = total + d
    acc = acc + d
    local r = pts[j + 1]
    if r then
      -- (world x grows north, y west: as east / north)
      local ae, an = -(q.y - p.y), q.x - p.x
      local be, bn = -(r.y - q.y), r.x - q.x
      local deg = math.deg(math.atan2(ae * bn - an * be, ae * be + an * bn))
      local w = turnWord(deg)
      if w then
        local dz = (r.z and q.z) and (r.z - q.z) or 0
        steps[#steps + 1] = { d = acc, turn = w, dz = dz }
        acc = 0
      end
    end
  end
  steps[#steps + 1] = { d = acc, arrive = true }
  return steps, total
end
local function phrase(s)
  local h = (s.dz and s.dz <= -4) and " and go down" or ((s.dz and s.dz >= 4) and " and go up" or "")
  if s.arrive then return "~" .. round5(s.d) .. " yd to it" end
  return "~" .. round5(s.d) .. " yd, then " .. s.turn .. h
end
-- what the arrow says inside a dungeon (nil: not in one)
function DG.ArrowText()
  if not S then return nil end
  local name = S.name or "this dungeon"
  if not S.anchor then
    return name .. ": where you are isn't known yet\nit's picked up as you go - a room, a boss,\nsomeone you pass or talk to"
  end
  if not target() then
    local t = I.GetTarget and I:GetTarget()
    if t and t.pt then return name .. ":\nyour target is outside - leave the dungeon" end
    return nil
  end
  local steps, total = DG.Steps()
  if not steps then return nil end
  if total < 8 then return "about here - look around" end
  local l1 = phrase(steps[1])
  local s2 = steps[2]
  local l2 = s2 and (s2.arrive and ("then ~" .. round5(s2.d) .. " yd to it")
    or ("after ~" .. round5(s2.d) .. " yd, " .. s2.turn .. ((s2.dz <= -4 and " and go down") or (s2.dz >= 4 and " and go up") or ""))) or nil
  return l1 .. (l2 and ("\n" .. l2) or "") .. "\n(" .. round5(total) .. " yd in all - not live inside)"
end

-- ------------------------------------------------------------------ landmarks
-- the spawn of one of these nearest where you're taken to be (or nearest the way)
local function nearest(list)
  if not list or #list == 0 then return nil end
  local e = DG.Estimate()
  if not e then return #list == 1 and list[1] or nil end   -- (several and nothing to go by: can't tell)
  local best, bd
  for _, p in ipairs(list) do
    local d = dist(p, e)
    if not bd or d < bd then best, bd = p, d end
  end
  return best
end
DG.Nearest = nearest
local function byName(name, kinds)
  if not (S and name) then return nil end
  local ix = index(S.inst)
  local out = {}
  for _, k in ipairs(kinds or { "c", "o" }) do
    for _, p in ipairs(ix[k][name] or {}) do out[#out + 1] = p end
  end
  return out
end
DG.ByName = byName
local function landmark(name, kinds, r, why)
  local p = nearest(byName(name, kinds))
  if p then note(why .. " " .. name); DG.SetAnchor(p.x, p.y, nil, r, why .. " " .. name) end
  return p
end

-- ------------------------------------------------------------------ the rooms (Rooms.lua: the game's own minimap)
-- DG.Rooms(inst) -> { groups = { { z0, z1, name, pics = { { f, x, y, w, h, a } }, x0, x1, y0, y1 } },
--                     byName = { [name] = { groups, x0, x1, y0, y1, r, useful } } } or nil
local rooms = {}
function DG.Rooms(inst)
  if not inst then return nil end
  if rooms[inst] ~= nil then return rooms[inst] or nil end
  local src = I.DROOMS and I.DROOMS[inst]
  if type(src) ~= "table" then rooms[inst] = false; return nil end
  local out = { groups = {}, byName = {} }
  local names = src.names or {}
  for _, g in ipairs(src) do
    local r = { z0 = g[1], z1 = g[2], name = (g[3] or 0) > 0 and names[g[3]] or nil, pics = {} }
    for j = 4, #g - 5, 6 do
      local p = { f = g[j], x = g[j + 1], y = g[j + 2], w = g[j + 3], h = g[j + 4], a = g[j + 5] }
      -- (the data's 3 decimals of a quarter turn: an exact quarter turn, so its corners sit on the picture's)
      local q = math.floor(p.a / (math.pi / 2) + 0.5) * (math.pi / 2)
      if math.abs(p.a - q) < 0.002 then p.a = q end
      -- (the turned picture's half size along north (x) and east (-y))
      local c, s = math.abs(math.cos(p.a)), math.abs(math.sin(p.a))
      local hx, hy = (p.w * s + p.h * c) / 2, (p.w * c + p.h * s) / 2
      r.pics[#r.pics + 1] = p
      r.x0 = math.min(r.x0 or 1e9, p.x - hx); r.x1 = math.max(r.x1 or -1e9, p.x + hx)
      r.y0 = math.min(r.y0 or 1e9, p.y - hy); r.y1 = math.max(r.y1 or -1e9, p.y + hy)
    end
    if #r.pics > 0 then
      out.groups[#out.groups + 1] = r
      if r.name then
        local n = out.byName[r.name] or { groups = {} }
        out.byName[r.name] = n
        n.groups[#n.groups + 1] = r
        n.x0 = math.min(n.x0 or 1e9, r.x0); n.x1 = math.max(n.x1 or -1e9, r.x1)
        n.y0 = math.min(n.y0 or 1e9, r.y0); n.y1 = math.max(n.y1 or -1e9, r.y1)
      end
    end
  end
  for name, n in pairs(out.byName) do
    -- (a name over the whole place - "The Deadmines" on 25 rooms - says nothing about where in it you are)
    local span = math.max(n.x1 - n.x0, n.y1 - n.y0)
    n.r = math.min(60, math.max(8, span / 2))
    n.useful = span <= 260
  end
  rooms[inst] = out
  return out
end
local function inBox(g, x, y, m)
  m = m or 0
  return x >= g.x0 - m and x <= g.x1 + m and y >= g.y0 - m and y <= g.y1 + m
end
-- the room at a spot (the one whose floor is at that height when z is known): group or nil
function DG.RoomAt(inst, x, y, z)
  local R = DG.Rooms(inst)
  if not (R and x and y) then return nil end
  local best, bs
  for _, g in ipairs(R.groups) do
    if inBox(g, x, y) and (not z or (z >= g.z0 - 4 and z <= g.z1 + 2)) then
      -- (inside the picture itself, not just its box)
      local hit
      for _, p in ipairs(g.pics) do
        local dx, dy = x - p.x, y - p.y
        -- (into the picture's own axes: its right is the turned east, its up the turned north)
        local ca, sa = math.cos(p.a), math.sin(p.a)
        local e, nn = -dy, dx
        local u, v = e * ca + nn * sa, -e * sa + nn * ca
        if math.abs(u) <= p.w / 2 and math.abs(v) <= p.h / 2 then hit = true; break end
      end
      if hit then
        local s = (g.x1 - g.x0) * (g.y1 - g.y0)
        if not bs or s < bs then best, bs = g, s end
      end
    end
  end
  return best
end
-- the floor's height at a spot, the one nearest `hint` (nil: unknown)
local function floorZ(x, y, hint)
  local Mh = I.Mesh
  if not (S and Mh and Mh.Candidates and Mh.HeightAt) then return nil end
  local ok, cands = pcall(Mh.Candidates, S.inst, x, y, hint, 6)
  local z
  for _, c in ipairs(ok and type(cands) == "table" and cands or {}) do
    local hz = Mh.HeightAt(c[2], c[3], x, y) or (c[2].cz and c[2].cz[c[3]])
    if hz and (not z or (hint and math.abs(hz - hint) < math.abs(z - hint))) then z = hz end
  end
  return z
end
DG.FloorZ = floorZ

-- the room you walked into, by the name the game gives it
local function roomName(why)
  if not S then return end
  local okS, sub = pcall(GetSubZoneText)
  sub = okS and plain(sub) or nil
  if type(sub) ~= "string" or sub == S.sub then return end
  -- (an unnamed corridor counts too: back into the same room after it is walking in again)
  S.sub = sub
  if sub == "" then return end
  local R = DG.Rooms(S.inst)
  local n = R and R.byName[sub]
  if not (n and n.useful) then return end
  local e = DG.Estimate()
  if e then
    for _, g in ipairs(n.groups) do
      if inBox(g, e.x, e.y, 4) and (not e.z or (e.z >= g.z0 - 6 and e.z <= g.z1 + 4)) then
        -- (where you were taken to be is in it: only the margin closes in)
        if e.r > n.r then note("in " .. sub .. " (on the way)"); DG.SetAnchor(e.x, e.y, e.z, n.r, "in " .. sub) end
        return
      end
    end
    -- (elsewhere: the edge of that room nearest where you were taken to be - you've just walked in)
    local bx, by, bg, bd
    for _, g in ipairs(n.groups) do
      local cx = math.max(g.x0, math.min(g.x1, e.x))
      local cy = math.max(g.y0, math.min(g.y1, e.y))
      local d = (cx - e.x) ^ 2 + (cy - e.y) ^ 2
      if not bd or d < bd then bx, by, bg, bd = cx, cy, g, d end
    end
    if bx then
      note("walked into " .. sub)
      DG.SetAnchor(bx, by, floorZ(bx, by, bg.z0 + 1), math.min(n.r, 20), "walked into " .. sub)
    end
    return
  end
  -- (nothing known yet - logged in inside: the room's middle)
  local g = n.groups[1]
  local mx, my = (n.x0 + n.x1) / 2, (n.y0 + n.y1) / 2
  note("in " .. sub .. " (" .. tostring(why) .. ")")
  DG.SetAnchor(mx, my, floorZ(mx, my, g.z0 + 1), n.r, "in " .. sub)
end
DG.RoomName = roomName
for _, ev in ipairs({ "ZONE_CHANGED_INDOORS", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
  I:On(ev, function() if S then pcall(roomName, ev) end end)
end

-- passing something: a creature whose name plate comes up or that you target, an object you point at
local PLATE_DEFAULT = 40
local function plateRange()
  local okC, v = pcall(GetCVar, "nameplateMaxDistance")
  v = okC and tonumber(plain(v)) or nil
  if not v or v <= 0 then v = PLATE_DEFAULT end
  return math.max(20, math.min(60, v))
end
local seenAt = {}
local function passing(list, r, why)
  if not (S and list and #list > 0) then return false end
  local p
  local e = DG.Estimate()
  if not e then
    if #list > 1 then return false end                -- (several, nothing to go by: can't tell which)
    p = list[1]
  else
    local bd
    for _, q in ipairs(list) do
      local d = dist(q, e)
      if not bd or d < bd then p, bd = q, d end
    end
    -- (nowhere near where you're taken to be: something that walks with you or wanders - an escort, a patrol -
    -- not a landmark; a boss fight or a talk says it surely)
    if bd > (e.r or 0) + r + 15 then return false end
  end
  return DG.Offer(p.x, p.y, nil, r, why)
end
DG.Passing = passing
local function sighted(unit, r, why)
  if not S or (I.InCombat and I.InCombat()) then return end
  local okE, ex = pcall(UnitExists, unit)
  if not (okE and plain(ex)) then return end
  local okP, isP = pcall(UnitIsPlayer, unit)
  if okP and plain(isP) then return end
  -- (only enemies stand where they spawned: a friendly one may be an escort walking with you, a pet, a summon)
  local okA, can = pcall(UnitCanAttack, "player", unit)
  if not okA or can == nil or secret(can) then
    -- (the game hides it in here: name plates can't be told friend from foe - said once, in the log)
    if not S.canHidden then S.canHidden = true; note("UnitCanAttack hidden: name plates not used") end
    return
  end
  if not can then return end
  local okC, ctl = pcall(UnitPlayerControlled, unit)
  if okC and plain(ctl) then return end
  local okN, name = pcall(UnitName, unit)
  name = okN and plain(name) or nil
  if type(name) ~= "string" or name == "" then return end
  local t = now()
  if seenAt[name] and t - seenAt[name] < 4 then return end
  seenAt[name] = t
  local ix = index(S.inst)
  local list
  local okG, guid = pcall(UnitGUID, unit)
  guid = okG and plain(guid) or nil
  local id = type(guid) == "string" and guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  if id then list = ix.keys["c" .. id] end
  if not list or #list == 0 then list = ix.c[name] end
  passing(list, r, why .. " " .. name)
end
DG.Sighted = sighted
I:On("NAME_PLATE_UNIT_ADDED", function(unit) if S and type(unit) == "string" then sighted(unit, plateRange(), "passed") end end)
I:On("PLAYER_TARGET_CHANGED", function() if S then sighted("target", 35, "targeted") end end)
-- an object you point at: the game's tooltip names it
local function pointedAt(tt)
  if not S or (I.InCombat and I.InCombat()) or not tt then return end
  local okO, owner = pcall(tt.GetOwner, tt)
  if not okO or owner ~= UIParent then return end
  local okU, _, unit = pcall(tt.GetUnit, tt)
  if okU and unit then return end
  local fs = _G.GameTooltipTextLeft1
  if not (fs and fs.GetText) then return end
  local okT, name = pcall(fs.GetText, fs)
  name = okT and plain(name) or nil
  if type(name) ~= "string" or name == "" then return end
  local t = now()
  if seenAt["o:" .. name] and t - seenAt["o:" .. name] < 4 then return end
  seenAt["o:" .. name] = t
  -- (you can point at an object from across a cave)
  passing(index(S.inst).o[name], 80, "pointed at " .. name)
end
DG.PointedAt = pointedAt
if GameTooltip and GameTooltip.HookScript then
  GameTooltip:HookScript("OnShow", function(tt) pcall(pointedAt, tt) end)
end

-- the way in: the door you came through
local function arrival(inst)
  local list = DG.ARRIVE[inst]
  if not list then return nil end
  local ways = {}
  for _, a in ipairs(list) do if not a.exit then ways[#ways + 1] = a end end
  if #ways == 0 then ways = list end
  if #ways == 1 then return ways[1] end
  -- (several doors - Scarlet Monastery's wings, Dire Maul, Maraudon: the one whose name has the wing Questicus
  -- set dungeon mode for, else the zone text)
  local QQ = rawget(_G, "Questicus")
  local hint = QQ and QQ.char and type(QQ.char.dwing) == "string" and QQ.char.dwing:lower() or nil
  local sub = plain(GetSubZoneText and GetSubZoneText())
  for _, a in ipairs(ways) do
    local n = a[5]:lower()
    for _, h in ipairs({ hint, type(sub) == "string" and sub ~= "" and sub:lower() or nil }) do
      if h then
        for w in h:gmatch("%a+") do
          if #w > 3 and w ~= "wing" and n:find(w, 1, true) then return a end
        end
      end
    end
  end
  return nil
end
DG.Arrival = arrival

local function enter(isLogin, isReload)
  local inst, name, kind = DG.Inst()
  if not inst then
    if S then S = nil; save() end
    idx = nil
    wipe(spotsCache); wipe(seenAt)
    if qcur then qcur = nil; I:ClearTarget(QSRC, true) end
    return
  end
  if not (S and S.inst == inst) then wipe(spotsCache); qcur = nil end
  local was = S
  S = { inst = inst, name = name, kind = kind, moved = 0 }
  local saved = I.char and I.char.dgState
  local nowT = time and time() or 0
  if (isLogin or isReload) and type(saved) == "table" and saved.inst == inst and type(saved.anchor) == "table"
    and nowT - (saved.at or 0) < 1800 then
    S.anchor, S.moved = saved.anchor, tonumber(saved.moved) or 0
  elseif not (isLogin or isReload) then
    local a = arrival(inst)
    if a then note("came in at the door"); DG.SetAnchor(a[1], a[2], a[3], 6, "came in at the door") end
  end
  save()
  -- (the room you're in by its name: where you are when nothing else says - logged in, a door not known)
  pcall(roomName, "entered")
  -- (the spawns by name, the walking map: ready out of combat)
  I.After(1, function() if S and S.inst == inst then pcall(index, inst); if DG.Scan then pcall(DG.Scan, true) end; if DG.LeadSoon then DG.LeadSoon() end end end)
end
I:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  I.After(1, function() enter(isLogin, isReload) end)
end)

-- a boss fight starting / ending (encounter events give the boss's name)
local function boss(_, name)
  if not S then return end
  name = plain(name)
  if type(name) == "string" then landmark(name, { "c" }, 25, "fighting") end
end
I:On("ENCOUNTER_START", boss)
I:On("BOSS_KILL", boss)
I:On("ENCOUNTER_END", function(id, name, _, _, ok) if plain(ok) == 1 or plain(ok) == true then boss(id, name) end end)

-- talking to someone, a quest window: the npc's (or object's) name, when the game tells it
local function talking()
  if not S then return end
  local okN, n = pcall(UnitName, "npc")
  n = okN and plain(n) or nil
  if type(n) == "string" and n ~= "" then landmark(n, nil, 6, "at") end
end
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "MERCHANT_SHOW" }) do
  I:On(e, talking)
end
-- looting: whose loot, when the game tells (in dungeons it often hides it)
I:On("LOOT_OPENED", function()
  if not S then return end
  local okS, guid = pcall(GetLootSourceInfo, 1)
  guid = okS and plain(guid) or nil
  if type(guid) ~= "string" then return end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  local key = (kind == "Creature" and "c" .. id) or (kind == "GameObject" and "o" .. id) or nil
  local ix = key and index(S.inst)
  local p = ix and nearest(ix.keys[key])
  if p then DG.SetAnchor(p.x, p.y, nil, 12, "looted " .. key) end
end)

-- a quest objective counting up: one of those mobs / that item's sources was near you
local seen = {}
local function objectives()
  local out = {}
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives) then return out end
  local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
  if not okN or type(n) ~= "number" then return out end
  for i = 1, n do
    local okI, info = pcall(C_QuestLog.GetInfo, i)
    local qid = okI and type(info) == "table" and not plain(info.isHeader) and plain(info.questID)
    if qid then
      local okO, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
      for j, o in ipairs(okO and type(objs) == "table" and objs or {}) do
        local text, kind, have = plain(o.text), plain(o.type), plain(o.numFulfilled)
        if type(text) == "string" and type(have) == "number" then out[qid .. ":" .. j] = { text = text, kind = kind, have = have } end
      end
    end
  end
  return out
end
local function objectiveName(text)
  local s = text:gsub("%s*:%s*%d+%s*/%s*%d+%s*$", ""):gsub("^%d+%s*/%s*%d+%s*", "")
  s = s:gsub("%s+[Ss]lain$", ""):gsub("%s+[Kk]illed$", "")
  return s
end
local function itemSources(name)
  local db = D.db
  if not (db and db.item) then return {} end
  local id
  for iid, rec in pairs(db.item) do if rec[1] == name then id = iid; break end end
  local out = {}
  local ix = index(S.inst)
  for _, row in ipairs(id and db.drop and db.drop[id] or {}) do
    for _, p in ipairs(ix.keys["c" .. tostring(row[1])] or {}) do out[#out + 1] = p end
  end
  for _, row in ipairs(id and db.odrop and db.odrop[id] or {}) do
    for _, p in ipairs(ix.keys["o" .. tostring(row[1])] or {}) do out[#out + 1] = p end
  end
  return out
end
local scanAt = 0
local function scan(first)
  if not S then return end
  local cur = objectives()
  if not first then
    for k, o in pairs(cur) do
      local was = seen[k]
      if was and o.have > was.have then
        local name = objectiveName(o.text)
        local list = (o.kind == "item") and itemSources(name) or byName(name)
        if #list == 0 and o.kind ~= "item" then list = itemSources(name) end
        local p = nearest(list)
        if p then DG.SetAnchor(p.x, p.y, nil, 25, "quest: " .. name) end
      end
    end
  end
  seen = cur
end
DG.Scan = scan
for _, e in ipairs({ "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED" }) do
  I:On(e, function()
    if not S then return end
    if now() - scanAt < 0.3 then return end
    scanAt = now()
    pcall(scan)
  end)
end

-- ------------------------------------------------------------------ the way to your quests' objectives inside
-- (user 2026-12-19: "route to get to quest objectives") With nothing to lead to in here - or only something outside
-- that doesn't come first (a tracked quest's hand-in, a /way of TomTom's) - EverArrow leads to the nearest open
-- objective of the quests in your log that is in this instance: ForeverDB's spawns of its creatures / objects /
-- the ones that drop its item. It stays with that one until it's done or counts up, then the next nearest.
-- A guide's step (Questicus, 60), your own pin, /way or focused quest, or a target inside this instance lead instead.
local function questIds()
  local out = {}
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return out end
  local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
  if not okN or type(n) ~= "number" then return out end
  for i = 1, n do
    local okI, info = pcall(C_QuestLog.GetInfo, i)
    if okI and type(info) == "table" and not plain(info.isHeader) then
      local qid = plain(info.questID)
      if type(qid) == "number" then out[#out + 1] = qid end
    end
  end
  return out
end
local function openLines(qid)
  if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
  local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
  if not (ok and type(list) == "table") then return nil end
  local open, any = {}, false
  for oi, o in ipairs(list) do
    if type(o) == "table" and not plain(o.finished) then open[oi] = true; any = true end
  end
  return open, any
end
local function questTitle(qid)
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, tt = pcall(C_QuestLog.GetTitleForQuestID, qid)
    tt = ok and plain(tt) or nil
    if type(tt) == "string" then return tt end
  end
  return "Quest"
end
-- every open objective spot of your quests in this instance: { qid, e }
function DG.QuestSpots()
  local out = {}
  local O = I.Objectives
  if not (S and O and O.ForeverSpots) then return out end
  for _, qid in ipairs(questIds()) do
    local open, any = openLines(qid)
    if any ~= false then
      local entries = spotsCache[qid]
      if entries == nil then
        -- (this instance's own spawns of a creature / object: ForeverDB's spawns in here)
        local ix = index(S.inst)
        local inst = S.inst
        local function points(key)
          local out = {}
          for _, p in ipairs(ix.keys[key] or {}) do out[#out + 1] = { i = inst, x = p.x, y = p.y } end
          return out
        end
        local ok, list = pcall(O.ForeverSpots, qid, points)
        entries = ok and list or false
        spotsCache[qid] = entries
      end
      for _, e in ipairs(entries or {}) do
        if e.pt and e.pt.i == S.inst and (not open or (e.obj and open[e.obj]) or (not e.obj and any)) then
          out[#out + 1] = { qid = qid, e = e }
        end
      end
    end
  end
  return out
end
local function dropQuest()
  qcur = nil
  if I.ClearTarget then I:ClearTarget(QSRC, true) end
end
local function leadQuests()
  if not S then return end
  if not (I.ready and I.db and I.db.follow) then return dropQuest() end
  -- (you stopped it yourself: it stays stopped until you resume it or leave)
  local mine = I.TargetOf and I:TargetOf(QSRC)
  if mine and mine.done and mine.doneWhy == "you" then return end
  local okD, dead = pcall(UnitIsDeadOrGhost, "player")
  if okD and plain(dead) then return dropQuest() end
  local other = I.BestTargetExcept and I:BestTargetExcept(QSRC)
  if other and ((other.pt and other.pt.i == S.inst) or I:TargetPriority(other) >= 60) then return dropQuest() end
  local spots = DG.QuestSpots()
  if #spots == 0 then return dropQuest() end
  -- (the one being led to stays while it's open)
  local pick
  if qcur then
    for _, s in ipairs(spots) do
      if s.qid == qcur.qid and s.e.key == qcur.key and math.abs(s.e.pt.x - qcur.x) < 1 and math.abs(s.e.pt.y - qcur.y) < 1 then pick = s; break end
    end
  end
  if not pick then
    local from = DG.Estimate()
    if not from then
      local a = arrival(S.inst)
      from = a and { x = a[1], y = a[2] } or nil
    end
    local bd
    for _, s in ipairs(spots) do
      local d = from and dist(from, s.e.pt) or 0
      if not bd or d < bd then pick, bd = s, d end
    end
  end
  local e = pick.e
  qcur = { qid = pick.qid, key = e.key, x = e.pt.x, y = e.pt.y, obj = e.obj }
  local title = questTitle(pick.qid) .. (e.name and (": " .. e.name) or "")
  I:SetTarget({ source = QSRC, pt = { i = e.pt.i, x = e.pt.x, y = e.pt.y }, title = title, nopin = true, stay = true,
    quiet = true, priority = QPRIO, data = pick.qid })
end
DG.LeadQuests = leadQuests
local function leadSoon() if S and I.Throttle then I.Throttle("eadgq", 0.5, function() pcall(leadQuests) end) end end
DG.LeadSoon = leadSoon
for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
  I:On(ev, leadSoon)
end
if I.RegisterCallback then
  I:RegisterCallback("TARGET_CHANGED", function(t)
    if S and not (t and t.source == QSRC) then leadSoon() end
  end)
end
-- (a target taken away with nothing after it says nothing: looked at every 2 s while nothing in here leads)
local leadAt = 0
local looker = CreateFrame("Frame")
looker:SetScript("OnUpdate", function()
  if not S then return end
  local tn = now()
  if tn - leadAt < 2 then return end
  leadAt = tn
  local t = I.GetTarget and I:GetTarget()
  if not t or not (t.pt and t.pt.i == S.inst) then leadSoon() end
end)
I:On("IN_DUNGEON", function()
  -- (an objective counted up where you are: the next nearest from here)
  if qcur and S and S.anchor and type(S.anchor.why) == "string" and S.anchor.why:find("^quest: ") then qcur = nil end
  leadSoon()
end)

-- your speed, added up: how far you've come since the last landmark
local acc, saveAt = 0, 0
local mover = CreateFrame("Frame")
mover:SetScript("OnUpdate", function(_, el)
  if not (S and S.anchor) then return end
  acc = acc + el
  if acc < 0.1 then return end
  local okS, sp = pcall(GetUnitSpeed, "player")
  sp = okS and plain(sp) or nil
  if type(sp) == "number" and sp > 0 then S.moved = S.moved + sp * acc end
  acc = 0
  if now() - saveAt > 5 then saveAt = now(); save() end
end)

I:Command("dungeon", "inside a dungeon: where EverArrow takes you to be and the way from there ('log': what put you where)", function(arg)
  if arg == "log" then
    for _, l in ipairs(I.db and I.db.dglog or {}) do I:Print(l) end
    return
  end
  if not S then I:Print("Not in a dungeon."); return end
  I:Print((S.name or "Dungeon") .. " (map " .. S.inst .. ")")
  if not S.anchor then I:Print("Where you are isn't known yet - it's picked up as you go: the room you walk into, a boss, someone you pass, talk to or target. (Right-click on the dungeon map to set it yourself.)") return end
  local a = S.anchor
  I:Print(string.format("Last known: %s, %.0f yd moved since; within about %.0f yd.", tostring(a.why), S.moved, (DG.Estimate() or a).r or 0))
  local t = DG.ArrowText()
  if t then I:Print(t:gsub("\n", " - ")) else I:Print("No target in this dungeon.") end
end)
