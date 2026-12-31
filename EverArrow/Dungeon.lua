-- EverArrow: where you are inside a dungeon, from landmarks (user 2026-12-14: "Add position tracking for dungeon,
-- using our navmesh and questicus maps"). Inside an instance WoW Forever gives an addon neither your position nor
-- which way you face, nor the minimap compass (recorded, Inside.lua r72) - only your speed. So EverArrow knows where
-- you are at landmarks, and in between it goes by the way it gave you:
--   * entering: the spot the door puts you on (DG.ARRIVE: the world database's areatrigger_teleport targets -
--     AzerothCore's, GPL-2.0; classic instances only);
--   * a boss fight starting / ending (its spawn in ForeverDB);
--   * talking to an NPC, a quest window, looting something whose name the game tells (its spawn in ForeverDB);
--   * a quest objective counting up (a mob of that name - or an object / mob dropping that item: what its spawns
--     near where you may be say together);
--   * (r80, user 2026-12-19: "just update location when passing object/ doing bosses automatically, don't make the
--     user right click, I want it to read your location on its own as much as possible") the room you walk into -
--     the game names it (GetSubZoneText; Rooms.lua has each room's name and where it is); a creature whose name
--     plate comes up or that you target, an object you point at - where it stands, when that's nearer than the
--     margin you had (DG.Offer);
--   (no marking it by hand - r82, user: "NO way to mark where you are that defeats the purpose")
-- Between landmarks you stay where the last one put you (r81: which way you walk can't be told, so you aren't moved
-- along the way); the yards you've moved since (your speed, added up) widen the margin, so the next landmark you
-- pass takes over. The arrow can't point (no facing): it says the way in words - "40 yd,
-- then turn left" - and the dungeon map shows it all.
local I = EverArrow
local D = I.Data
local DG = {}
I.Dungeon = DG

-- [instance map id] = { { x, y, z, facing, name, exit = true when it's a way in from the far end }, ... }
DG.ARRIVE = {
  -- (the portal stands at 1804, 159, its way in from the west shut: you step out on its east side; r: how sure)
  [2999] = { { 1804, 148, 71, 4.712, "Ruins of Lordaeron Entrance", r = 20 } },
  -- (the portal's model in the game's own files: -3704, -2371, among the dwarves' tents)
  -- (the same model in the other new dungeons that have one inside: in the Sunken Hollow's cave, and by the Ruby Spring)
  [2970] = { { -13286.8, 2193.1, -48.4, 0, "The Drowned City Entrance", r = 20 } },
  [3001] = { { -5924, -970.1, 66, 0, "The Shaper's Terrace Entrance", r = 25 } },
  [2998] = { { -3704, -2371, 168, 1.571, "Excavation Site: Wetlands Entrance", r = 20 } },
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
local sawGuid                                   -- (the run's kills: "the bosses of this run" below)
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
  -- (followed by a ping: where you are now, not where it began)
  local a, p = S.anchor, I.Ping and I.Ping.At()
  if a and p then a = { x = p.x, y = p.y, z = p.z or a.z, r = p.r, why = a.why, t = a.t } end
  I.char.dgState = { inst = S.inst, anchor = a, moved = S.moved, floor = S.floor, at = time and time() or 0 }
end

local function spawnZ(x, y)
  return I.Mesh and I.Mesh.SpawnZ and I.Mesh.SpawnZ(S.inst, x, y) or nil
end
-- r: yards it may be off; why: what told it
function DG.SetAnchor(x, y, z, r, why, guess)
  if not S then return false end
  -- (followed by a minimap ping: a landmark that agrees changes nothing but its name - Ping.lua)
  if I.Ping and I.Ping.Keep(x, y, z or spawnZ(x, y), r, why) then
    if S.anchor then S.anchor.why = why end
    I:Fire("IN_DUNGEON", S.anchor)
    return true
  end
  S.anchor = { x = x, y = y, z = z or spawnZ(x, y), r = r or 10, why = why, t = now() }
  S.moved = 0
  -- (sure: the chain of what you meet starts here anew - likeliest())
  if not guess and (r or 10) <= 60 then S.base, S.baseOdo, S.hyp, S.hypOdo = { x = x, y = y, z = S.anchor.z, r = S.anchor.r }, S.odo or 0, nil, nil end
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
-- ------------------------------------------------------------------ what the game tells in here (r82)
-- (user 2026-12-19: "are you collecting information you need right now?") Every signal the tracker could use, as it
-- comes in each run: how often, whether the game hid it (secret), and a few examples - so what works inside on WoW
-- Forever is known from your play, not guessed. EverArrowDB.dgsig: the last 6 runs. /everarrow dungeon signals.
local function sigRun()
  if not (S and I.db) then return nil end
  I.db.dgsig = type(I.db.dgsig) == "table" and I.db.dgsig or {}
  local l = I.db.dgsig
  local r = l[#l]
  if not (r and r.inst == S.inst and r.run == S.run) then
    r = { inst = S.inst, name = S.name, run = S.run, at = date and date("%Y-%m-%d %H:%M") or "", version = I.version, c = {}, ex = {} }
    l[#l + 1] = r
    while #l > 6 do table.remove(l, 1) end
  end
  return r
end
local function sig(key, example)
  local r = sigRun()
  if not r then return end
  r.c[key] = (r.c[key] or 0) + 1
  if example ~= nil then
    local ex = r.ex[key] or {}
    r.ex[key] = ex
    example = tostring(example)
    if #ex < 6 then
      local have
      for _, v in ipairs(ex) do if v == example then have = true; break end end
      if not have then ex[#ex + 1] = example end
    end
  end
end
DG.Sig = sig

-- a landmark you passed: taken only when it tells more than what you're taken to be (a tighter margin), or when it
-- says the estimate is wrong (outside both margins); else the way you're on stays as it is
function DG.Offer(x, y, z, r, why)
  if not S then return false end
  local e = DG.Estimate()
  if e and e.r then
    local d = math.sqrt((x - e.x) ^ 2 + (y - e.y) ^ 2)
    if r >= e.r * 0.8 and d <= e.r + r then sig("offer: not tighter", string.format("%s r%.0f vs %.0f", tostring(why), r, e.r)); return false end
  end
  sig("offer: taken", why)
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
function DG.Route()
  if not (S and S.anchor) then return nil end
  local t = target()
  if not t then S.route, S.routeKey = nil, nil return nil end
  local a, b = S.anchor, t.pt
  local key = string.format("%.1f:%.1f:%.1f:%.1f", a.x, a.y, b.x, b.y)
  if S.routeKey == key then return S.route end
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
-- (r81, user 2026-12-19: "Can't tell if I'm moving forward or back so realistically it shouldn't move me forward on
-- the map moving in any directions, might be best to only update location when it can actually confirm where I am")
-- You stay at the last spot something confirmed; the yards you've moved since only widen the margin - any way.
function DG.Estimate()
  if not (S and S.anchor) then return nil end
  local route = DG.Route()
  local a = S.anchor
  -- (followed by a minimap ping - Ping.lua: where you really are, and the leg of the way that is on)
  local p = I.Ping and I.Ping.At()
  if p then
    local _, k = DG.OffRoute(p.x, p.y)
    return { x = p.x, y = p.y, z = p.z or a.z, r = p.r, k = k or 1, onRoute = route ~= nil, live = true }
  end
  return { x = a.x, y = a.y, z = a.z, r = a.r + (S.moved or 0), k = 1, onRoute = route ~= nil }
end
-- how far a spot is off the way, and the leg of it nearest -> yards, leg (nil: no way)
function DG.OffRoute(x, y)
  local r = S and S.route
  if not r then return nil end
  local bd, bk
  for k = 1, #r - 1 do
    local a, b = r[k], r[k + 1]
    local dx, dy = b.x - a.x, b.y - a.y
    local l2 = dx * dx + dy * dy
    local u = l2 > 0 and math.max(0, math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / l2)) or 0
    local d = math.sqrt((x - a.x - dx * u) ^ 2 + (y - a.y - dy * u) ^ 2)
    if not bd or d < bd then bd, bk = d, k end
  end
  return bd, bk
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
-- where you are, in plain words (r85, user 2026-12-22: "more user friendly and feel less like a dev tool"): the room the
-- game names; else what you last did and where -> text, and the place alone ("the entrance", "Oggleflint")
function DG.Where()
  if not S then return nil end
  local sub = S.sub
  if type(sub) == "string" and sub ~= "" and sub ~= S.name then return "You're in " .. sub, sub end
  if I.Ping and I.Ping.At() then return "The map is following you", nil end
  local why = S.anchor and S.anchor.why
  if type(why) ~= "string" then return nil end
  local far = (S.moved or 0) >= 40
  local function creature(key)
    local kind, id = key:match("^([co])(%d+)$")
    local rec = id and D.db and ((kind == "c" and D.db.npc or D.db.obj) or {})[tonumber(id)]
    return rec and rec[1] or nil
  end
  if why == "came in at the door" then return far and "You came in at the entrance" or "You're at the entrance", "the entrance" end
  if why == "swam" then return far and "Last seen by the water" or "You're by the water", "the water" end
  if why == "fell" then return far and "Last seen where you jumped down" or "You jumped down here", "where you jumped down" end
  local room = why:match("^in (.+)$") or why:match("^walked into (.+)$")
  if room then return (far and "You were in " or "You're in ") .. room, room end
  local who = why:match("^fighting (.+)$") or why:match("^at (.+)$") or why:match("^pointed at (.+)$") or why:match("^quest: (.+)$")
    or why:match("^passed (.+)$") or why:match("^targeted (.+)$") or why:match("^killed (.+)$")
  if not who then local key = why:match("^looted (.+)$"); who = key and (creature(key) or nil) end
  if who then return (far and "Last seen near " or "You're near ") .. who, who end
  return nil
end

function DG.ArrowText()
  if not S then return nil end
  local name = S.name or "this dungeon"
  if not S.anchor then
    return name .. "\nFinding where you are -\nkeep going, it picks you up as you play"
  end
  if not target() then
    local t = I.GetTarget and I:GetTarget()
    if t and t.pt then return name .. "\nWhat you're after is outside:\nleave the dungeon" end
    return nil
  end
  local steps, total = DG.Steps()
  if not steps then return nil end
  if total < 8 then return (S.moved or 0) >= 15 and "It's close to where you last were -\nlook around" or "It's right here - look around" end
  local l1 = phrase(steps[1])
  local s2 = steps[2]
  local l2 = s2 and (s2.arrive and ("then ~" .. round5(s2.d) .. " yd to it")
    or ("after ~" .. round5(s2.d) .. " yd, " .. s2.turn .. ((s2.dz <= -4 and " and go down") or (s2.dz >= 4 and " and go up") or ""))) or nil
  -- (from the last confirmed spot: said so once you've moved off it)
  local _, place = DG.Where()
  local from = (S.moved or 0) >= 15 and ("From " .. (place or "where you last were") .. ":\n") or ""
  return from .. l1 .. (l2 and ("\n" .. l2) or "") .. "\n(" .. round5(total) .. " yd in all)"
end

-- ------------------------------------------------------------------ landmarks
-- the spawns of a landmark that fit where you may be (within your margin + r): one -> it; several -> the middle of
-- them, with how far apart they lie (r81 review: the spawn nearest your last confirmed spot isn't surely the one
-- you're at once you've walked off it) -> x, y, spread (yd) or nil (can't tell)
-- (r83, user 2026-12-19: "go ahead") several spawns narrowed down by what else is known: the room the game names
-- (its bounds), and the landmark before this one - you can't be farther from one of its spots than you've walked
-- since. A loot of a common mob after another loot, or in a named room, then says where you are.
-- slack: how far the thing may be from its spawn - a mob you pulled dies (and is looted) where it chased you to
-- only those in the room the game names (or a pull away from it); none there: all of them
local function roomed(c, slack)
  if #c > 1 and S.sub and S.sub ~= "" then
    local R = DG.Rooms(S.inst)
    local n = R and R.byName[S.sub]
    if n and n.useful then
      local k = {}
      for _, p in ipairs(c) do
        local m = 15 + slack
        if p.x >= n.x0 - m and p.x <= n.x1 + m and p.y >= n.y0 - m and p.y <= n.y1 + m then k[#k + 1] = p end
      end
      if #k > 0 then c = k end
    end
  end
  return c
end
local function narrow(c, r, slack)
  if not S then return c end
  slack = slack or 0
  c = roomed(c, slack)
  local pc = S.cands
  if #c > 1 and pc then
    local walked = (S.odo or 0) - (pc.odo or 0)
    local k = {}
    for _, p in ipairs(c) do
      for _, q in ipairs(pc.pts) do
        if dist(p, q) <= walked + r + (pc.r or 0) + 5 + slack + (pc.slack or 0) then k[#k + 1] = p; break end
      end
    end
    if #k > 0 then c = k end
  end
  return c
end
DG.Narrow = narrow
local function fit(list, r, slack)
  if not list or #list == 0 then return nil end
  slack = slack or 0
  local e = DG.Estimate()
  local c = {}
  if e then
    for _, p in ipairs(list) do if dist(p, e) <= (e.r or 0) + r + 15 + slack then c[#c + 1] = p end end
  else
    c = list
  end
  if #c == 0 then return nil end
  c = narrow(c, r, slack)
  if #c == 1 then return c[1].x, c[1].y, 0, c end
  local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
  for _, p in ipairs(c) do
    x0, x1 = math.min(x0, p.x), math.max(x1, p.x)
    y0, y1 = math.min(y0, p.y), math.max(y1, p.y)
  end
  local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
  local spread = 0
  for _, p in ipairs(c) do spread = math.max(spread, math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2)) end
  if not e and spread > r then return nil, nil, nil, c end            -- (several far apart, nothing to go by)
  return cx, cy, spread, c
end
DG.Fit = fit
-- a landmark you're surely at (talking, a fight, looting, a kill): one spawn that fits - there; several - only
-- what they say together (their middle, the margin widened by their spread), when that tells more than now
-- what the collector keeps for better maps (r83, user: "the collector should also be gathering information to help
-- us better these maps"): EverArrowCollect.dg[instance] - at[room name][landmark] = times seen there (which spawns
-- are in which named room), go["A>B"] = times walked from room A into room B (how the rooms join), door[room] =
-- the room you come in at. It travels to ForeverDB with the rest of EverArrowCollect (Share.lua).
local function learnRoot()
  if not (S and EverArrowCollect) then return nil end
  EverArrowCollect.dg = type(EverArrowCollect.dg) == "table" and EverArrowCollect.dg or {}
  local d = EverArrowCollect.dg[S.inst]
  if type(d) ~= "table" then d = { at = {}, go = {}, door = {} }; EverArrowCollect.dg[S.inst] = d end
  d.at, d.go, d.door = d.at or {}, d.go or {}, d.door or {}
  return d
end
local function learn(key)
  if not (S and key and S.sub and S.sub ~= "") then return end
  local d = learnRoot()
  if not d then return end
  local r = d.at[S.sub] or {}
  d.at[S.sub] = r
  r[key] = (r[key] or 0) + 1
end
DG.Learn = learn
local function remember(c, r, slack)
  if S and c and #c > 0 then S.cands = { pts = c, odo = S.odo or 0, r = r, slack = slack or 0 } end
end
-- (PULL: a mob killed or looted may lie this far from where it stood)
local PULL = 40
DG.PULL = PULL
-- which of them it was. Every spot of that kind could be it, so the whole chain counts: from the last spot that was sure, over the ones met
-- since, each no farther from the one before than you've walked between them, near the way you're led and forward along it; none twice.
-- The chain that fits best says where you are now, and a wrong guess is put right by the next ones. The way you're led is only a hint: people
-- take shortcuts and turn round (user 2026-12-24: "just not ver yaccurately when I stopped going straight"). Weights: test/simloot.lua.
-- -> the spawn, how far apart those about as likely lie from it
local WPULL = 20                              -- yd: a mob dies this far from his spot, usually at most
local function wayFrom()
  local b, t = S.base, DG.Target()
  if not (b and t) then return nil end
  local key = string.format("%.0f:%.0f:%.0f:%.0f", b.x, b.y, t.pt.x, t.pt.y)
  if S.baseKey ~= key then
    S.baseKey, S.baseWay = key, nil
    local Mh = I.Mesh
    if Mh and Mh.Has and Mh.Has(S.inst) then
      local ok, p = pcall(Mh.Path, S.inst, b.x, b.y, t.pt.x, t.pt.y, { az = b.z, bz = t.pt.z or t.pt.fz })
      if ok and type(p) == "table" and #p > 0 then
        S.baseWay = { { x = b.x, y = b.y, z = b.z } }
        for _, q in ipairs(p) do S.baseWay[#S.baseWay + 1] = q end
      end
    end
  end
  return S.baseWay
end
-- where along the way a spot lies -> list of { yards off it, yards along it } (it may pass him twice)
local function onWay(way, p, floors)
  local out, done, last = {}, 0, nil
  for k = 1, #way - 1 do
    local u, v = way[k], way[k + 1]
    local dx, dy = v.x - u.x, v.y - u.y
    local l = math.sqrt(dx * dx + dy * dy)
    local t = l > 0 and math.max(0, math.min(1, ((p.x - u.x) * dx + (p.y - u.y) * dy) / (l * l))) or 0
    local d, al = math.sqrt((p.x - u.x - dx * t) ^ 2 + (p.y - u.y - dy * t) ^ 2), done + l * t
    -- (right over or under it is another floor)
    if floors and p.z and u.z and v.z then d = d + math.max(0, math.abs(u.z + (v.z - u.z) * t - p.z) - 4) * 1.5 end
    if d <= 60 then
      if last and al - last[2] < 40 then if d < last[1] then last[1], last[2] = d, al end
      else last = { d, al }; out[#out + 1] = last end
    end
    done = done + l
  end
  return out
end
-- fall: where a drop can have ended (DG.Fell), each with the ledge it began at (q.at): that one lies along what you walked, not the landing
local function likeliest(list, fall, breathe)
  if not (S and S.base) then return nil end
  local was = S.baseKey
  local way = wayFrom()
  -- (led somewhere else now: where they lie along this way)
  if S.hyp and S.baseKey ~= was then for _, h in ipairs(S.hyp) do local w = way and onWay(way, h.p)[1]; h.al = w and w[2] or nil end end
  local hyp = S.hyp or { { p = S.base, al = 0, cost = 0 } }
  local walked = math.max(0, (S.odo or 0) - (S.hypOdo or S.baseOdo or 0))
  local new = {}
  -- (never one farther from the sure spot than you've walked since, and a pull)
  local reach = math.max(0, (S.odo or 0) - (S.baseOdo or 0)) + (S.base.r or 10) + PULL + 10
  for _, q in ipairs(list) do if dist(S.base, q) <= reach then
    if breathe then breathe() end
    local places = way and onWay(way, q.at or q, fall) or {}
    q.z = q.z or spawnZ(q.x, q.y)
    if #places == 0 then places[1] = { fall and 60 or 45 } end
    for _, w in ipairs(places) do
      local best, from
      for _, h in ipairs(hyp) do
        local walked = h.back and math.max(0, (S.odo or 0) - h.back) or walked      -- (one kept from before a fall)
        local d = dist(h.p, q.at or q)
        local c = h.cost + math.max(0, d - walked - WPULL) * 1.5
        -- (another floor is a walk of its own: a slope takes at least twice its height)
        if not fall and q.z and h.p.z then c = c + math.max(0, math.abs(q.z - h.p.z) * 2 - walked - WPULL) end
        if w[2] and h.al then
          local fwd = w[2] - h.al
          c = c + math.max(0, walked * 0.5 - fwd) * 0.15 + math.max(0, fwd - walked - 5) * 0.6 + math.max(0, -fwd - 15) * 0.5
        else c = c + math.max(0, walked * 0.5 - d) * 0.15 end
        -- (none twice)
        local b = h
        while b do if b.p == q then c = c + 40 break end b = b.from end
        if not best or c < best then best, from = c, h end
      end
      new[#new + 1] = { p = q, al = not fall and w[2] or nil, cost = best + w[1] * (fall and 0.35 or 0.12), from = from }
    end
  end end
  if #new == 0 then return nil end
  table.sort(new, function(x, y) return x.cost < y.cost end)
  -- (none of them anywhere near where you were walking: better no word than a wrong one)
  if fall and way and new[1].cost > 18 then sig("fall: none near the way") return nil end
  -- (nobody jumps for a longer walk: of the places about as likely, the one with less of the way left. User 2026-12-24, put on the wrong side of
  -- the bridge: "put me here but I'm on the other side")
  local t = fall and DG.Target()
  if t and I.Mesh and I.Mesh.Path then
    local seen, least = {}, nil
    for _, h in ipairs(new) do
      if h.cost > new[1].cost + 12 then break end
      local sp
      for _, o in ipairs(seen) do if dist(o.p, h.p) < 15 and math.abs((o.p.z or 0) - (h.p.z or 0)) < 4 then sp = o break end end
      if not sp and #seen < 4 then
        sp = { p = h.p }
        seen[#seen + 1] = sp
        if breathe then breathe() end
        local ok, way = pcall(I.Mesh.Path, S.inst, h.p.x, h.p.y, t.pt.x, t.pt.y, { az = h.p.z, bz = t.pt.z or t.pt.fz })
        if ok and type(way) == "table" and #way > 0 then
          local n, u = 0, h.p
          for _, v in ipairs(way) do n = n + dist(u, v); u = v end
          sp.left = n
          least = math.min(least or n, n)
        end
      end
      h.spot = sp
    end
    if least then
      for _, h in ipairs(new) do h.cost = h.cost + (h.spot and h.spot.left and math.min(15, (h.spot.left - least) * 0.08) or 15); h.spot = nil end
      table.sort(new, function(x, y) return x.cost < y.cost end)
    end
  end
  local lead = new[1]
  local base = lead.cost
  while #new > 25 do new[#new] = nil end
  local apart = 0
  for _, h in ipairs(new) do
    if h.cost - base <= 10 then apart = math.max(apart, dist(h.p, lead.p)) end
    h.cost = h.cost - base
    -- (a chain no longer than the last dozen)
    local b, k = h, 0
    while b do k = k + 1; if k >= 12 then b.from = nil end; b = b.from end
  end
  -- (walked about much more than the nearest one asks for: it may as well be that one)
  local near, nd
  for _, h in ipairs(new) do local d = dist(h.p, hyp[1].p); if not nd or d < nd then near, nd = h.p, d end end
  if near and walked > 2 * nd + 60 then apart = math.max(apart, dist(near, lead.p)) end
  S.hyp, S.hypOdo = new, S.odo or 0
  return lead.p, apart
end
DG.Likeliest = likeliest

-- a drop (user 2026-12-24: "I jump off the bridge to skip some walking and it was still sending me forward instead"): the game tells when you
-- fall, and how long you did says how deep. So: which ledges within your reach have a floor that far below them? Often just one place - then
-- that's where you are, and the way starts there anew.
local GRAV, LEAP = 19.29, 7.956               -- yd/s2; how fast a jump goes up
function DG.Drop(sec, jumped) return GRAV / 2 * sec * sec - (jumped and LEAP or 0) * sec end
-- lava where somebody would land? Under a bridge the picture shows the bridge: lava close by, no deeper, is there too
local function lavaLanding(x, y, z)
  if not I.DLAVA then return false end
  -- (a floor high over the lava has its picture too: only the lowest one lies in it)
  local function lowest(u, v) for _, f in ipairs(I.Mesh.FloorsAt(S.inst, u, v)) do if f < z - 4 then return false end end return true end
  if DG.LavaAt(S.inst, x, y, z) and lowest(x, y) then return true end
  for _, r in ipairs({ 6, 12, 18 }) do for a = 0, 7 do
    local u, v = x + r * math.cos(a * math.pi / 4), y + r * math.sin(a * math.pi / 4)
    if DG.LavaAt(S.inst, u, v, z) and lowest(u, v) then
      for _, f in ipairs(I.Mesh.FloorsAt(S.inst, u, v)) do if math.abs(f - z) <= 1 then return true end end
    end
  end end
  return false
end
DG.LavaLanding = lavaLanding
-- breathe: called now and then, to spread the search over some frames (the watcher below)
function DG.Fell(sec, jumped, breathe)
  if not (S and S.base) or sec > 6 then return false end
  local h = DG.Drop(sec, jumped)
  if h < 5 then return false end
  -- (the ledges are made ready when you come in, not here: a raid's are too many)
  local E, Mh = DG.EdgesReady and DG.EdgesReady(S.inst), I.Mesh
  if not (E and Mh and Mh.FloorsAt) then sig("fall: no walking map") return false end
  local from = S.hyp or { { p = S.base, cost = 0 } }
  local walked = math.max(0, (S.odo or 0) - (S.hypOdo or S.baseOdo or 0))
  local tol = 1.2 + 0.08 * h
  local function near(x, y)
    for _, q in ipairs(from) do
      local w = q.back and math.max(0, (S.odo or 0) - q.back) or walked
      if (q.p.x - x) ^ 2 + (q.p.y - y) ^ 2 <= (w + WPULL + 10) ^ 2 then return true end
    end
  end
  local list, cell, tried = {}, {}, {}
  for _, ed in ipairs(E) do
    local mx, my, mz = (ed[1] + ed[4]) / 2, (ed[2] + ed[5]) / 2, (ed[3] + ed[6]) / 2
    -- (one ledge in 4 yd is enough: some maps have tens of thousands of short edges)
    local tk = math.floor(mx / 4) * 4000003 + math.floor(my / 4) * 2003 + math.floor(mz / 4)
    if not tried[tk] and near(mx, my) then
      tried[tk] = true
      if breathe then breathe() end
      local dx, dy = ed[4] - ed[1], ed[5] - ed[2]
      local l = math.sqrt(dx * dx + dy * dy)
      if l > 0.1 then
        -- (straight off it, either side: a step on, half a run, a run)
        for _, far in ipairs({ 2, 3.5 * sec, 6.5 * sec, 7 * sec + 3 }) do for side = -1, 1, 2 do
          local x, y = mx - dy / l * far * side, my + dx / l * far * side
          for _, z in ipairs(Mh.FloorsAt(S.inst, x, y)) do
            if math.abs(mz - z - h) <= tol then
              local k = math.floor(x / 8) .. ":" .. math.floor(y / 8) .. ":" .. math.floor(z / 8)
              if not cell[k] then cell[k] = { lava = lavaLanding(x, y, z) } end
              if not cell[k].lava and #cell[k] < 3 then cell[k][#cell[k] + 1] = true; list[#list + 1] = { x = x, y = y, z = z, at = { x = mx, y = my, z = mz } } end
            end
          end
        end end
      end
    end
  end
  sig(#list > 0 and "fall: ledges found" or "fall: no ledge that high", string.format("%.2f s, %.0f yd%s", sec, h, jumped and ", jumped" or ""))
  if #list == 0 then return false end
  local hyp0, odo0 = S.hyp, S.hypOdo
  local p, apart = likeliest(list, true, breathe)
  if not p then return false end
  -- (it could have been at several places: the dot stays, but all of them are kept in mind, and what you loot next tells which. User's run,
  -- 2026-12-24 12:58: dropped here, every trogg at the bottom was taken for one up on the bridge)
  if apart > 90 then
    for _, h in ipairs(hyp0 or { { p = S.base, al = 0, cost = 0 } }) do if #S.hyp < 40 then S.hyp[#S.hyp + 1] = { p = h.p, al = h.al, cost = h.cost + 15, from = h.from, back = h.back or odo0 or S.baseOdo or 0 } end end
    sig("fall: too many places")
    return false
  end
  if breathe then return p, apart, h end            -- (put there by the watcher, outside the search)
  return DG.Landed(p, apart, h)
end
function DG.Landed(p, apart, h)
  note(string.format("fell %.0f yd (%.0f,%.0f), others within %.0f", h, p.x, p.y, apart))
  -- (a guess like a loot: never the sure spot the rest is held to)
  return DG.SetAnchor(p.x, p.y, p.z, 10 + apart, "fell", true)
end
do
  local fell, last, jumpAt, leapt, off = nil, 0, -10, false, false
  local job_t0 = 0
  if hooksecurefunc and JumpOrAscendStart then hooksecurefunc("JumpOrAscendStart", function() jumpAt = now() end) end
  -- (one that tells nothing: floating down, in water, on a taxi or a lift, thrown about by a leap spell)
  local FLOAT = { 130, 1706, 11624, 111759 }    -- Slow Fall, Levitate
  local function floating()
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if get then for _, id in ipairs(FLOAT) do local ok, a = pcall(get, id); if ok and a ~= nil then return true end end end
    for _, f in ipairs({ "IsSwimming", "IsFlying", "UnitOnTaxi" }) do
      if _G[f] then local ok, v = pcall(_G[f], "player"); if not ok or secret(v) or v == true then return true end end
    end
    return false
  end
  -- (a few thousandths of a second a frame; whatever places you meanwhile wins)
  local job
  local function seek(sec, jumped)
    local run, at = S, S.anchor
    job = coroutine.create(function()
      return DG.Fell(sec, jumped, function()
        if debugprofilestop and debugprofilestop() - job_t0 > 4 then coroutine.yield() end
        if S ~= run or S.anchor ~= at then error("elsewhere", 0) end
      end)
    end)
  end
  I:On("PLAYER_ENTERING_WORLD", function() fell, job = nil, nil end)
  local f = CreateFrame("Frame")
  f:SetScript("OnUpdate", function()
    if not S then fell = nil return end
    if job then
      job_t0 = debugprofilestop and debugprofilestop() or 0
      local j = job
      local ok, p, apart, h = coroutine.resume(j)
      if job == j and (not ok or coroutine.status(j) == "dead") then
        job = nil
        if ok and type(p) == "table" and S then pcall(DG.Landed, p, apart, h) end
      end
    end
    local t = now()
    local gap = t - last
    last = t
    local ok, v = pcall(IsFalling)
    v = ok and plain(v) or false
    if v and not fell then fell, leapt, off = t, t - jumpAt < 0.25, gap > 0.1
    elseif fell then
      -- (a frame that took long, or a jump pressed again while falling: two falls may look like one)
      if gap > 0.2 or jumpAt > fell + 0.05 then off = true end
      if not v then
        local sec, bad = t - fell, off
        fell = nil
        -- (into a pool from above: its shores say nothing about where)
        if sec > (leapt and 1.1 or 0.95) then S.fellAt = t end
        -- (a jump on the level takes 0.83 s; one we weren't told of must not pass for a drop. A moment later it shows whether it ended in water)
        if not bad and sec > (leapt and 1.1 or 0.95) and sec < 4 and not floating() then
          local jumped, run = leapt, S
          I.After(0.15, function() if S and S == run and not floating() then seek(sec, jumped) end end)
        end
      end
    end
  end)
end
-- into the water, or out of it (user 2026-12-24: "do 2" - more signs like the fall): the game says when you swim, and Water.lua where a dungeon has
-- water. One of the shores within your reach, then - moved only when they lie close enough together to say something.
function DG.Swam(into, breathe)
  if not (S and S.base) then return false end
  local all = DG.Shores(S.inst, breathe)
  if #all == 0 then sig("swim: no water known here") return false end
  local hyp0, odo0 = S.hyp, S.hypOdo
  local from = hyp0 or { { p = S.base, cost = 0 } }
  local far = math.max(0, (S.odo or 0) - (odo0 or S.baseOdo or 0)) + WPULL + 10
  local list = {}
  for _, p in ipairs(all) do
    for _, h in ipairs(from) do if dist(h.p, p) <= far then list[#list + 1] = p break end end
  end
  sig(#list > 0 and "swim: shores found" or "swim: no shore in reach", into and "into the water" or "out of it")
  if #list == 0 then return false end
  local p, apart = likeliest(list, false, breathe)
  if not p or apart > 45 then S.hyp, S.hypOdo = hyp0, odo0; if p then sig("swim: too many places") end return false end
  if breathe then return p, apart end               -- (put there by the watcher, outside the search)
  return DG.AtShore(p, apart, into)
end
-- (a pool has shores all round: many a time only a hint, never the sure spot)
function DG.AtShore(p, apart, into)
  note(string.format("%s the water (%.0f,%.0f), others within %.0f", into and "into" or "out of", p.x, p.y, apart))
  return DG.SetAnchor(p.x, p.y, p.z, 10 + apart, "swam", true)
end
-- what the game says of being indoors, against what the rooms are taken to be: written down only (not known yet whether they agree)
function DG.Doors(indoors)
  local e = S and DG.Estimate()
  local g = e and e.r <= 30 and DG.RoomAt(S.inst, e.x, e.y, e.z)
  sig(indoors and "indoors: now in" or "indoors: now out", string.format("%s, room taken to be %s", e and string.format("%.0f,%.0f within %.0f", e.x, e.y, e.r) or "?", g and (g.out and "out" or "in") or "?"))
end
do
  local swim, since, inn, acc = nil, 0, nil, 0
  local job, t0 = nil, 0
  local function ask(f) if not f then return nil end local ok, v = pcall(f, "player"); if not ok then return nil end if secret(v) then return "hidden" end return v == true or v == 1 end
  I:On("PLAYER_ENTERING_WORLD", function() swim, inn, since, job = nil, nil, now() + 3, nil; DG.ForgetShores() end)
  CreateFrame("Frame"):SetScript("OnUpdate", function(_, el)
    -- (the search: a few thousandths of a second a frame; whatever places you meanwhile wins)
    if job then
      t0 = debugprofilestop and debugprofilestop() or 0
      local j = job
      local ok, p, apart = coroutine.resume(j.co)
      if not ok or coroutine.status(j.co) == "dead" then
        if job == j then job = nil end
        if ok and type(p) == "table" and S == j.run then pcall(DG.AtShore, p, apart, j.into) end
      end
    end
    acc = acc + el
    if acc < 0.2 then return end
    acc = 0
    if not S or now() < since then return end
    local w = ask(IsSwimming)
    if w == "hidden" then if swim ~= "hidden" then sig("swim: hidden") end swim = w
    elseif w ~= nil and w ~= swim then
      -- (a bob at the edge is no news: 3 s between two)
      local first = swim == nil
      swim = w
      if not first then since = now() + 3; sig(w and "swim: into" or "swim: out")
        local run, at = S, S.anchor
        if w and S.fellAt and now() - S.fellAt < 2.5 then sig("swim: fell in") return end
        job = { run = S, into = w, co = coroutine.create(function()
          return DG.Swam(w, function()
            if debugprofilestop and debugprofilestop() - t0 > 4 then coroutine.yield() end
            if S ~= run or S.anchor ~= at then error("elsewhere", 0) end
          end)
        end) }
      end
    end
    local d = ask(IsIndoors)
    if d == "hidden" then if inn ~= d then sig("indoors: hidden") end inn = d
    elseif d ~= nil and d ~= inn then local first = inn == nil; inn = d; if not first then pcall(DG.Doors, d) end end
  end)
end
-- one death is told up to three times (experience line, quest count, loot): only new when this way of telling is ahead of the others
local function newDeath(key, how)
  if not (S and key) then return true end
  S.told = S.told or {}
  local t = S.told[key]
  if not t or now() - t.at > 45 then t = { x = 0, q = 0, l = 0 }; S.told[key] = t end
  t.at = now()
  local most = math.max(t.x, t.q, t.l)
  t[how] = t[how] + 1
  return t[how] > most
end
local function sure(list, r, why, key, slack)
  learn(key)
  -- (you've said which half of the place you're doing: one of those there, when there are any)
  if list and #list > 1 and DG.Part and DG.Part() then
    local here = {}
    for _, q in ipairs(list) do if not DG.OtherHalf(q.x, q.y, q.key) then here[#here + 1] = q end end
    if #here > 0 and #here < #list then list = here end
  end
  -- (one of its kind in the whole place - a boss, a named NPC: you're there, wherever you were taken to be)
  if list and #list == 1 then remember(list, r, slack); note(why); return DG.SetAnchor(list[1].x, list[1].y, nil, r, why) end
  local x, y, spread, c = fit(list, r, slack)
  remember(c, r, slack)
  local mob = slack and slack > 0 and S and S.base and list and #list > 0
  if not mob then
    if not x then return false end
    if spread == 0 then note(why); return DG.SetAnchor(x, y, nil, r, why) end
    return DG.Offer(x, y, nil, r + spread, why)
  end
  -- (user 2026-12-24: "It is not moving when I loot mobs in rfc": their middle, with a margin as wide as they lie apart, hardly ever told
  -- more than the spot before. You did just meet one of them, so: the likeliest one)
  local p, apart = likeliest(roomed(list, slack))
  local e = DG.Estimate()
  if p and (not e or (S.moved or 0) >= 15 or r + apart < e.r) then
    note(string.format("%s (%.0f,%.0f), others within %.0f", why, p.x, p.y, apart))
    return DG.SetAnchor(p.x, p.y, p.z, r + apart, why, true)
  end
  return false
end
DG.Sure = sure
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
  return sure(byName(name, kinds), r, why .. " " .. name, "n:" .. name)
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
    -- (+1000: an outdoor part - Stratholme's streets)
    local ni = g[3] or 0
    local outdoor = ni >= 1000
    if outdoor then ni = ni - 1000 end
    local r = { z0 = g[1], z1 = g[2], name = ni > 0 and names[ni] or nil, out = outdoor or nil, pics = {} }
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
  -- (an open place's areas: boxes on the ground, no pictures of their own)
  for _, g in ipairs(src.areas or {}) do
    local name = names[g[1]]
    local n = { groups = {} }
    out.byName[name] = n
    for j = 2, #g - 3, 4 do
      local r = { z0 = src.z[1], z1 = src.z[2], name = name, out = true, area = true, pics = {}, x0 = g[j], x1 = g[j + 1], y0 = g[j + 2], y1 = g[j + 3] }
      out.groups[#out.groups + 1] = r
      n.groups[#n.groups + 1] = r
      n.x0 = math.min(n.x0 or 1e9, r.x0); n.x1 = math.max(n.x1 or -1e9, r.x1)
      n.y0 = math.min(n.y0 or 1e9, r.y0); n.y1 = math.max(n.y1 or -1e9, r.y1)
    end
    n.area = true
  end
  -- (a place with floors of its own names: which one each room is on, and each name; a floor's box: its named rooms)
  if src.floors then
    local F = { links = src.floors.links or {} }
    out.floors = F
    for k, f in ipairs(src.floors) do if f.sky then F.city = k end end
    local byName, rest = {}, nil
    for k, f in ipairs(src.floors) do
      F[k] = { name = f[1], z = f.z, lo = f.lo, sky = f.sky, soft = f.soft, z0 = f.z0, top = f.top }
      for _, nm in ipairs(f.names or {}) do byName[nm] = k end
      if f.rest then rest = k end
    end
    for _, g in ipairs(out.groups) do
      local k = g.name and byName[g.name]
      for j, f in ipairs(F) do if not k and f.z0 and g.z0 >= f.z0[1] and g.z0 <= f.z0[2] then k = j end end
      g.fl = k or rest
      if g.out then F[g.fl].opens = true end
      if g.name then
        local f, n = F[g.fl], out.byName[g.name]
        f.box = f.box or { 1e9, -1e9, 1e9, -1e9 }
        f.box[1], f.box[2], f.box[3], f.box[4] = math.min(f.box[1], g.x0), math.max(f.box[2], g.x1), math.min(f.box[3], g.y0), math.max(f.box[4], g.y1)
        n.fl = n.fl or {}
        n.fl[g.fl] = (n.fl[g.fl] or 0) + 1
        -- (the name's rooms on this floor alone: the Violet Hold's gate, not its cells)
        n.on = n.on or {}
        local o = n.on[g.fl] or { groups = {}, x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9 }
        n.on[g.fl] = o
        o.groups[#o.groups + 1] = g
        o.x0, o.x1, o.y0, o.y1 = math.min(o.x0, g.x0), math.max(o.x1, g.x1), math.min(o.y0, g.y0), math.max(o.y1, g.y1)
        local span = math.max(o.x1 - o.x0, o.y1 - o.y0)
        o.r, o.useful = math.max(8, span / 2), span <= 420 and #o.groups <= 3
      end
    end
  end
  for name, n in pairs(out.byName) do
    -- (a name over the whole place - "The Deadmines" on 25 rooms - says nothing about where in it you are; a big one -
    -- Stratholme's Gauntlet, 350 yd - says what it says: somewhere in it. r85: up to 420 yd, its margin its real half)
    local span = math.max(n.x1 - n.x0, n.y1 - n.y0)
    n.r = math.max(8, span / 2)
    n.useful = span <= 420 and (n.area or #n.groups <= 3 or #n.groups <= #out.groups * 0.6)
  end
  out.ground, out.open = {}, src.open == true
  -- (what "the whole map" shows, worked out with the rest: the dungeon's own land and buildings)
  if src.box then out.box = { src.box[1], src.box[2], src.box[3], src.box[4] } end
  -- (a place made of pieces of the world far from each other - Nightmare Grove's four: shown one at a time)
  if src.parts then
    out.parts = {}
    for i, p in ipairs(src.parts) do out.parts[i] = { name = p[1], p[2], p[3], p[4], p[5] } end
  end
  for j = 1, #(src.ground or {}) - 2, 3 do
    out.ground[#out.ground + 1] = { f = src.ground[j], x = src.ground[j + 1], y = src.ground[j + 2], w = 1600 / 3, h = 1600 / 3, a = 0 }
  end
  rooms[inst] = out
  return out
end
local function inBox(g, x, y, m)
  m = m or 0
  return x >= g.x0 - m and x <= g.x1 + m and y >= g.y0 - m and y <= g.y1 + m
end
-- is a spot lava (Lava.lua: the squares of the rooms' pictures)? z: the floor's height there (another floor's room doesn't count)
local HEX = { a = 10, b = 11, c = 12, d = 13, e = 14, f = 15 }
local function maskAt(L, inst, x, y, z)
  local R = DG.Rooms(inst)
  if not (R and L) then return false end
  for _, g in ipairs(R.groups) do
    if inBox(g, x, y) and (not z or (z >= g.z0 - 12 and z <= g.z1 + 4)) then
      for _, p in ipairs(g.pics) do
        local l = L[p.f]
        if l then
          local ex, ny = p.y - y, x - p.x
          local ca, sa = math.cos(p.a), math.sin(p.a)
          local u, v = (ex * ca + ny * sa) / p.w + 0.5, 0.5 - (-ex * sa + ny * ca) / p.h
          if u >= 0 and u < 1 and v >= 0 and v < 1 then
            local rows = #l[2] * 4 / l[1]
            local n = math.floor(v * rows) * l[1] + math.floor(u * l[1])
            local ch = l[2]:sub(math.floor(n / 4) + 1, math.floor(n / 4) + 1)
            local bits = tonumber(ch) or HEX[ch] or 0
            if math.floor(bits / 2 ^ (3 - n % 4)) % 2 == 1 then return true end
          end
        end
      end
    end
  end
  return false
end
function DG.LavaAt(inst, x, y, z) return maskAt(I.DLAVA, inst, x, y, z) end
function DG.WaterAt(inst, x, y, z) return maskAt(I.DWATER, inst, x, y, z) end
-- where you can walk into the water (Water.lua): ground at a pool's edge, one in 8 yd -> list of { x, y, z }, worked out once a visit
local shores = {}
function DG.ForgetShores() shores.inst, shores.list = nil, nil end
function DG.Shores(inst, breathe)
  if shores.inst == inst then return shores.list end
  local R, L, Mh = DG.Rooms(inst), I.DWATER, I.Mesh
  local out, cell = {}, {}
  if R and L and Mh and Mh.FloorsAt and Mh.Has(inst) then
    for _, g in ipairs(R.groups) do for _, p in ipairs(g.pics) do
      local l = L[p.f]
      if l then
        local cols, rows = l[1], #l[2] * 4 / l[1]
        local function wet(c, q)
          if c < 0 or q < 0 or c >= cols or q >= rows then return nil end
          local n = q * cols + c
          local ch = l[2]:sub(math.floor(n / 4) + 1, math.floor(n / 4) + 1)
          return math.floor((tonumber(ch) or HEX[ch] or 0) / 2 ^ (3 - n % 4)) % 2 == 1
        end
        local ca, sa = math.cos(p.a), math.sin(p.a)
        for q = 0, rows - 1 do
          if breathe then breathe() end
          for c = 0, cols - 1 do
            if wet(c, q) == false and (wet(c - 1, q) or wet(c + 1, q) or wet(c, q - 1) or wet(c, q + 1)) then
              -- (the square's middle, back from the picture's own axes to the world's)
              local lu, lv = ((c + 0.5) / cols - 0.5) * p.w, (0.5 - (q + 0.5) / rows) * p.h
              local ex, ny = lu * ca - lv * sa, lu * sa + lv * ca
              local x, y = p.x + ny, p.y - ex
              for _, z in ipairs(Mh.FloorsAt(inst, x, y)) do
                local k = math.floor(x / 8) .. ":" .. math.floor(y / 8) .. ":" .. math.floor(z / 8)
                if z >= g.z0 - 6 and z <= g.z1 + 4 and not cell[k] then cell[k] = true; out[#out + 1] = { x = x, y = y, z = z } end
              end
            end
          end
        end
      end
    end end
  end
  shores.inst, shores.list = inst, out
  return out
end
-- the room at a spot (the one whose floor is at that height when z is known): group or nil
function DG.RoomAt(inst, x, y, z)
  local R = DG.Rooms(inst)
  if not (R and x and y) then return nil end
  local best, bs, bd
  for _, g in ipairs(R.groups) do
    if inBox(g, x, y) and (not z or (z >= g.z0 - 4 and z <= g.z1 + 2)) then
      -- (inside the picture itself, not just its box)
      local hit = g.area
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
        -- (two of one size over each other: the one whose middle is nearer. Anub'Rekhan's room and the Construct Quarter's hall under it)
        local d = ((g.x0 + g.x1) / 2 - x) ^ 2 + ((g.y0 + g.y1) / 2 - y) ^ 2
        if not bs or s < bs - 1 or (s <= bs + 1 and d < bd) then best, bs, bd = g, s, d end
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

-- the floor you're on in a place whose floors have names of their own (Rooms.lua: floors): the game's name for where you are is true wherever that
-- room is, also a name too wide to say more ("The Underbelly", 8 rooms). A name two floors have ("Dalaran": streets, and a room by the Parlor): the
-- one of them you were on; out under the sky, only the rooms open to it count, and the other way round.
local function setFloor(k, why)
  if not (S and k) or S.floor == k then return end
  S.floor = k
  local F = DG.Rooms(S.inst).floors
  note("floor " .. k .. ", " .. F[k].name .. ": " .. tostring(why))
  -- (the last spot you were known at was on another: its height isn't yours any more)
  local a = S.anchor
  if a and not (I.Ping and I.Ping.At()) and (not a.z or DG.FloorAt(S.inst, a.x, a.y, a.z) ~= k) then
    local z = floorZ(a.x, a.y, F[k].z)
    if z and DG.FloorAt(S.inst, a.x, a.y, z) == k then a.z = z
    else
      -- (nothing of this floor there: you came another way, a portal. The floor is known, the spot isn't)
      S.anchor, S.moved, S.base, S.baseOdo, S.hyp, S.hypOdo = nil, 0, nil, nil, nil, nil
    end
    S.route, S.routeKey = nil, nil
  end
  save()
  I:Fire("IN_DUNGEON", S.anchor)
end
local function nameFloor(sub)
  local R = S and DG.Rooms(S.inst)
  if not (R and R.floors and type(sub) == "string") then return end
  local ok, ind = pcall(IsIndoors)
  if not ok or secret(ind) or type(ind) ~= "boolean" then ind = nil end
  -- (no name, but the sky over you: not on a floor that is closed all over)
  if sub == "" and ind == false and S.floor and not R.floors[S.floor].opens then setFloor(R.floors.city, "under the sky") return end
  local n = R.byName[sub]
  if not (n and n.fl) then return end
  local can, some = {}, false
  for _, g in ipairs(n.groups) do
    if ind == nil or (g.out == true) ~= ind then can[g.fl] = (can[g.fl] or 0) + 1; some = true end
  end
  if not some then can = n.fl end
  if S.floor and can[S.floor] then return end
  local best
  for k = 1, #R.floors do if can[k] and (not best or can[k] > can[best]) then best = k end end
  setFloor(best, "in " .. sub)
end
-- the floor a spot is on (z: its height); nil: no floors here, or not known
function DG.FloorAt(inst, x, y, z)
  local R = DG.Rooms(inst)
  if not (R and R.floors) then return DG.LevelAt(inst, z) end
  local F, g = R.floors, x and y and z and DG.RoomAt(inst, x, y, z)
  local k = g and g.fl or DG.LevelAt(inst, z)
  if k and x and z and F[k].top then
    -- (higher than its rooms are walked, or no room of it anywhere near: the city, or the land round it)
    local b = F[k].box
    if z >= F[k].top or not g and (x < b[1] or x > b[2] or y < b[3] or y > b[4]) then return F.city end
  end
  return k
end
-- your floor, and the height that stands for it on the map
function DG.FloorNow()
  if not S then return nil end
  local e = DG.Estimate()
  local R = DG.Rooms(S.inst)
  if not (R and R.floors) then return DG.LevelAt(S.inst, e and e.z), e and e.z end
  local k = S.floor or (e and e.z and DG.FloorAt(S.inst, e.x, e.y, e.z)) or nil
  return k, k and R.floors[k].z
end

-- the room you walked into, by the name the game gives it
local BIGROOM = 60                            -- yd: from here on a room's middle says too little
local function roomName(why)
  if not S then return end
  local okS, sub = pcall(GetSubZoneText)
  if okS and secret(sub) then sig("room name: hidden") return end
  sub = okS and plain(sub) or nil
  if type(sub) == "string" then sub = sub:gsub("%s+$", "") end   -- (the client's own names have a blank at the end here and there: "The Coven ")
  local was = S.floor
  if type(sub) == "string" then nameFloor(sub) end
  -- (another floor under the same name: walked into anew)
  if S.floor ~= was then S.sub = nil end
  if type(sub) ~= "string" or sub == S.sub then return end
  do
    local R0 = DG.Rooms(S.inst)
    local n0 = R0 and R0.byName[sub]
    sig(sub == "" and "room name: none" or (n0 and (n0.useful and "room name: known" or "room name: whole place") or "room name: not in Rooms.lua"), sub ~= "" and sub or nil)
  end
  -- (an unnamed corridor counts too: back into the same room after it is walking in again)
  local prev = S.sub
  S.sub = sub
  -- (for the collector: how the named rooms join, and the one you come in at)
  if sub ~= "" then
    local d = learnRoot()
    if d then
      if S.lastNamed and S.lastNamed ~= sub then
        local k = S.lastNamed .. ">" .. sub
        d.go[k] = (d.go[k] or 0) + 1
      end
      if not S.doorDone and not (I.Ping and I.Ping.At()) and S.anchor and S.anchor.why == "came in at the door" and (S.moved or 0) < 40 then
        S.doorDone = true
        d.door[sub] = (d.door[sub] or 0) + 1
      end
    end
    S.lastNamed = sub
  end
  if sub == "" then return end
  local R = DG.Rooms(S.inst)
  local n = R and R.byName[sub]
  if n and n.on and S.floor and n.on[S.floor] and not (n.useful and #n.groups == #n.on[S.floor].groups) then n = n.on[S.floor] end
  if not (n and n.useful) then return end
  local e = DG.Estimate()
  if e then
    for _, g in ipairs(n.groups) do
      if inBox(g, e.x, e.y, 4) and (not e.z or (e.z >= g.z0 - 6 and e.z <= g.z1 + 4)) then
        -- (your last confirmed spot is in it: anywhere in the room now - its middle, its size - when that's tighter)
        -- (a big one: its middle can be a hundred yards from you. You stay where you were, only surer. A tester in Wailing Caverns, 2026-12-24:
        -- "it would reset and show me on the other side of the dungeon")
        if e.r > n.r and n.r > BIGROOM then
          note("in " .. sub)
          DG.SetAnchor(e.x, e.y, e.z, n.r, "in " .. sub, true)
        elseif e.r > n.r then
          local mx, my = (n.x0 + n.x1) / 2, (n.y0 + n.y1) / 2
          note("in " .. sub)
          DG.SetAnchor(mx, my, floorZ(mx, my, g.z0 + 1), n.r, "in " .. sub)
        end
        return
      end
    end
    -- (elsewhere, just set: you walked in at its edge nearest that spot; walked far since: any door - its middle)
    if (S.moved or 0) >= 30 and n.r <= BIGROOM then
      local g = n.groups[1]
      local mx, my = (n.x0 + n.x1) / 2, (n.y0 + n.y1) / 2
      note("walked into " .. sub)
      DG.SetAnchor(mx, my, floorZ(mx, my, g.z0 + 1), n.r, "walked into " .. sub)
      return
    end
    local bx, by, bg, bd
    for _, g in ipairs(n.groups) do
      local cx = math.max(g.x0, math.min(g.x1, e.x))
      local cy = math.max(g.y0, math.min(g.y1, e.y))
      local d = (cx - e.x) ^ 2 + (cy - e.y) ^ 2
      if not bd or d < bd then bx, by, bg, bd = cx, cy, g, d end
    end
    if bx then
      note("walked into " .. sub)
      local far = (S.moved or 0) >= 30           -- (a big room, walked a while: likely by this edge, not sure)
      DG.SetAnchor(bx, by, floorZ(bx, by, bg.z0 + 1), far and math.min(n.r, math.max(20, e.r)) or math.min(n.r, 20), "walked into " .. sub, far)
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
  -- (nowhere near where you may be: something that walks with you or wanders - an escort, a patrol - not a
  -- landmark; several: only what they say together)
  local x, y, spread, c = fit(list, r)
  remember(c, r)
  if not x then return false end
  return DG.Offer(x, y, nil, r + spread, why)
end
DG.Passing = passing
local function sighted(unit, r, why)
  if not S then return end
  local kind = unit == "target" and "target" or "plate"
  sig(kind .. ": seen")
  if I.InCombat and I.InCombat() then sig(kind .. ": in combat (not used)"); return end
  local okE, ex = pcall(UnitExists, unit)
  if not okE then sig(kind .. ": UnitExists errors") return end
  if secret(ex) then sig(kind .. ": UnitExists hidden") return end
  if not ex then return end
  local okP, isP = pcall(UnitIsPlayer, unit)
  if okP and plain(isP) then return end
  do
    local okG, g = pcall(UnitGUID, unit)
    if not okG then sig(kind .. ": guid errors") elseif secret(g) then sig(kind .. ": guid hidden") else sig(kind .. ": guid read", g) end
    sawGuid(okG and plain(g) or nil)
  end
  -- (only enemies stand where they spawned: a friendly one may be an escort walking with you, a pet, a summon)
  local okA, can = pcall(UnitCanAttack, "player", unit)
  if not okA or can == nil or secret(can) then
    sig(kind .. ": UnitCanAttack hidden")
    -- (the game hides it in here: name plates can't be told friend from foe - said once, in the log)
    if not S.canHidden then S.canHidden = true; note("UnitCanAttack hidden: name plates not used") end
    return
  end
  if not can then sig(kind .. ": friendly (not used)") return end
  local okC, ctl = pcall(UnitPlayerControlled, unit)
  if okC and plain(ctl) then return end
  local okN, name = pcall(UnitName, unit)
  if okN and secret(name) then sig(kind .. ": name hidden") return end
  name = okN and plain(name) or nil
  if type(name) ~= "string" or name == "" then sig(kind .. ": no name") return end
  sig(kind .. ": name read", name)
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
  if not list or #list == 0 then sig(kind .. ": no spawn known", name) return end
  -- (r83: not used to place you - inside, the game hides every name plate's and target's name and GUID (recorded:
  -- Blackrock Spire 2026-12-19, 32 of 32); still recorded, in case that changes)
  sig(kind .. ": spawns known (not used)", name .. " x" .. #list)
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
  if okT and secret(name) then sig("tooltip: text hidden") return end
  name = okT and plain(name) or nil
  if type(name) ~= "string" or name == "" then return end
  local t = now()
  if seenAt["o:" .. name] and t - seenAt["o:" .. name] < 4 then return end
  seenAt["o:" .. name] = t
  sig(index(S.inst).o[name] and "tooltip: object known" or "tooltip: not an object here", name)
  -- (you can point at an object from across a cave)
  passing(index(S.inst).o[name], 80, "pointed at " .. name)
end
DG.PointedAt = pointedAt
if GameTooltip and GameTooltip.HookScript then
  GameTooltip:HookScript("OnShow", function(tt) pcall(pointedAt, tt) end)
end

-- the way in: the door you came through
-- (r85, user 2026-12-22: "when dead should point to right entrance if dungeon has more then one entrance") The spot you
-- stood at outside just before the loading screen is the door you came in by - whichever of several, and for dungeons
-- nobody has listed: you're placed at that door inside, and it's shared (EverArrowCollect.dg doors). (The death run's own
-- memory of the door is Entrances.lua's: I.CameInBy.)
-- Not when it's far from every known door of that dungeon: a summon or a teleport put you inside.
local lastOut                                   -- { i, x, y, t } outside, looked at twice a second
local outFrame, outAcc = CreateFrame("Frame"), 0
local function lookOut()
  local ok, h = pcall(D.PlayerPos, D)
  if ok and type(h) == "table" and type(h.x) == "number" and type(h.y) == "number" then
    lastOut = { i = h.i, x = h.x, y = h.y, t = now() }
  end
end
outFrame:SetScript("OnUpdate", function(_, el)
  outAcc = outAcc + el
  if outAcc < 0.5 then return end
  outAcc = 0
  if S then return end
  local okI, inside = pcall(IsInInstance)
  if okI and not plain(inside) then lookOut() end
end)
-- the door just come in by -> { i, x, y, name (nil: not one of several), inside = { x, y, z } } or nil
local function cameBy(inst)
  local o = lastOut
  if not o or now() - o.t > 180 then return nil end
  local best, bd
  local doors = I.DOORS and I.DOORS[inst] and I.Doors and I.Doors(inst) or {}
  for _, d in ipairs(doors) do
    if d.i == o.i then
      local dd = math.sqrt((d.x - o.x) ^ 2 + (d.y - o.y) ^ 2)
      if not bd or dd < bd then best, bd = d, dd end
    end
  end
  if best then
    -- (far from all of them: summoned in -> nil, true)
    if bd > 80 then return nil, true end
    return { i = best.i, x = best.x, y = best.y, name = best.name, inside = best.inx and { best.inx, best.iny, best.inz } or nil }
  end
  local e = I.Entrance and I.Entrance(inst, o)
  -- (nothing listed to compare with: can't tell a door from a summoning)
  if not e then return nil end
  if e.i ~= o.i or math.sqrt((e.x - o.x) ^ 2 + (e.y - o.y) ^ 2) > 1500 then return nil, true end
  if e.i ~= o.i or math.sqrt((e.x - o.x) ^ 2 + (e.y - o.y) ^ 2) > 200 then return nil end
  return { i = o.i, x = o.x, y = o.y }
end
DG.CameBy = cameBy
local function keepDoor(inst)
  local d, no = cameBy(inst)
  -- (a dungeon nobody has listed a door for: where you stood is kept too, marked "?" - it may have been a summoning)
  local guess = not d and lastOut and now() - lastOut.t <= 180 and I.Doors and not I.Doors(inst) and lastOut or nil
  if d or guess then
    local L = learnRoot()
    if L then
      local q = d or guess
      L.doors = type(L.doors) == "table" and L.doors or {}
      local k = (d and "" or "?") .. string.format("%d:%d:%d", q.i, math.floor(q.x / 5 + 0.5) * 5, math.floor(q.y / 5 + 0.5) * 5)
      L.doors[k] = (L.doors[k] or 0) + 1
    end
  end
  return d, no
end

-- (no: you did not come in by a door - summoned; from: the instance you came straight out of)
local function arrival(inst, by, no, from)
  if by and by.inside then return by.inside end
  local list = DG.ARRIVE[inst]
  if not list then return nil end
  if from then
    for _, a in ipairs(list) do if a.exit then return a end end
    return nil
  end
  if no then return nil end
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
    for _, h in ipairs({ hint or "", type(sub) == "string" and sub:lower() or "" }) do
      if h ~= "" then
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
  if DG.AskLocks then DG.AskLocks() end
  local inst, name, kind = DG.Inst()
  if not inst then
    -- (left: when, so a long time out - the game closing the empty copy - forgets its kills)
    if S and I.char and type(I.char.dgDead) == "table" and I.char.dgDead.inst == S.inst then
      I.char.dgDead.leftAt = time and time() or 0
    end
    if S then S = nil; save() end
    idx = nil
    wipe(spotsCache); wipe(seenAt)
    if qcur then qcur = nil; I:ClearTarget(QSRC, true) end
    I:ClearTarget("dungeonpick", true)
    -- (a raid's walking map edges are ~10 MB: not kept outside)
    if DG.ForgetEdges then DG.ForgetEdges() end
    return
  end
  if not (S and S.inst == inst) then
    wipe(spotsCache)
    -- (straight from one instance into another: what led in there doesn't lead in here)
    if S then
      if qcur then I:ClearTarget(QSRC, true) end
      if S.pick then I:Fire("IN_DUNGEON_PICK", nil) end
      I:ClearTarget("dungeonpick", true)
    end
    qcur = nil
  end
  local was = S
  S = { inst = inst, name = name, kind = kind, moved = 0, dead = {} }
  -- (a run, for the signal record: a /reload or a login inside goes on with the last one)
  local lastSig = I.db and type(I.db.dgsig) == "table" and I.db.dgsig[#I.db.dgsig]
  if (isLogin or isReload) and type(lastSig) == "table" and lastSig.inst == inst and (time and time() or 0) - (lastSig.run or 0) < 7200 then S.run = lastSig.run
  else S.run = (time and time() or 0) end
  -- (this run's kills: kept when it's the same run - DG.SameRun)
  local dd = I.char and I.char.dgDead
  if type(dd) == "table" and type(dd.names) == "table" and next(dd.names) ~= nil then
    local same, why = DG.SameRun(dd, inst, name, time and time() or 0)
    if same then
      S.dead = dd.names
      dd.leftAt = nil
      dd.at = time and time() or 0                     -- (the 2 hours count from your last time in it)
    else
      sig("kills forgotten", why)
      note("kills of the last run forgotten: " .. tostring(why))
      I.char.dgDead = nil
    end
  end
  local saved = I.char and I.char.dgState
  local nowT = time and time() or 0
  if (isLogin or isReload) and type(saved) == "table" and saved.inst == inst and nowT - (tonumber(saved.at) or 0) < 1800 then
    local F = (DG.Rooms(inst) or {}).floors
    S.floor = F and type(saved.floor) == "number" and F[saved.floor] and saved.floor or nil
  end
  if (isLogin or isReload) and type(saved) == "table" and saved.inst == inst and type(saved.anchor) == "table"
    and nowT - (saved.at or 0) < 1800 then
    S.anchor, S.moved = saved.anchor, tonumber(saved.moved) or 0
    S.base, S.odo, S.baseOdo = saved.anchor, S.moved, 0
  elseif not (isLogin or isReload) then
    local by, no = keepDoor(inst)
    local a = arrival(inst, by, no, was and was.inst ~= inst and was.inst or nil)
    if a then note("came in at the door"); DG.SetAnchor(a[1], a[2], a[3], a.r or 6, "came in at the door") end
  end
  save()
  -- (the room you're in by its name: where you are when nothing else says - logged in, a door not known)
  pcall(roomName, "entered")
  -- (the spawns by name, the walking map: ready out of combat)
  I.After(1, function() if S and S.inst == inst then pcall(index, inst); if DG.Scan then pcall(DG.Scan, true) end; if DG.LeadSoon then DG.LeadSoon() end; if kind == "party" and DG.Edges then pcall(DG.Edges, inst) end end end)
end
I:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  I.After(1, function() enter(isLogin, isReload) end)
end)

-- a boss fight starting / ending (encounter events give the boss's name)
-- (its name as Bosses.lua has it: by the encounter's id - the event's own name is in the player's language)
local function encounter(id, name)
  if DG.Bosses then DG.Bosses() end
  id = tonumber(plain(id) or nil)
  local known = id and DG.EncounterName and DG.EncounterName(id)
  if known then return known end
  name = plain(name)
  return type(name) == "string" and name or nil
end
local function boss(id, name)
  if not S then return end
  local n = encounter(id, name)
  if not n then sig("encounter: name hidden") return end
  sig("encounter", n)
  -- (where it stands: its own creature's spawn - Balnazzar is fought as Dathrohan)
  local b = DG.BossNamed and DG.BossNamed(n)
  local list = b and b.key and index(S.inst).keys[b.key]
  if b and b.floor then setFloor(b.floor, "fighting " .. n) end
  if list and #list > 0 then sure(list, 25, "fighting " .. n, "n:" .. n) elseif b and b.about then
    -- (only about right: a surer spot of yours stays; with the floor's height, or the way from here goes through the city below)
    local e, g = DG.Estimate(), DG.RoomAt(S.inst, b.x, b.y)
    if not (e and e.r < 45 and dist(e, b) < 120) then DG.Offer(b.x, b.y, floorZ(b.x, b.y, g and g.z0 + 1), b.far or 45, "fighting " .. n) end
  else landmark(n, { "c" }, 25, "fighting") end
end
I:On("ENCOUNTER_START", function(id, name) if not S then return end; boss(id, name); local n = encounter(id, name); if n and DG.Alive then DG.Alive(n) end end)
I:On("BOSS_KILL", function(id, name) if not S then return end; boss(id, name); if DG.Killed then DG.Killed(encounter(id, name), true) end end)
I:On("ENCOUNTER_END", function(id, name, _, _, ok)
  if not S then return end
  if plain(ok) == 1 or plain(ok) == true then boss(id, name); if DG.Killed then DG.Killed(encounter(id, name), true) end end
end)

-- ------------------------------------------------------------------ the bosses of this run (r81)
-- (user 2026-12-19: "Boss markers need to be clickable with primary loot shown as item icons and update when killed
-- to reflect them dead in the run") The bosses and named elites (ForeverDB: rank 3, or an elite with one spawn),
-- which of them died in this run (an encounter won, your target or mouseover dead, its body looted - the combat log
-- is forbidden to addons on this client, T-0022), their best loot.
-- A run's kills are kept through a /reload, a corpse run, leaving and coming back (2 hours) - until the game says the
-- instance was reset (its own "<name> has been reset." message), or /everarrow dungeon reset.
local bossCache, rareCache = {}, {}
local encName = {}                              -- [encounter id] = the boss's name (Bosses.lua)
-- (r85: the game's own list of each dungeon's bosses, in their order - Bosses.lua; before, a guess from elites with one
-- spawn listed quest givers and left out summoned bosses) -> { name, id, x, y (nil: where isn't known), order, approx }
function DG.Bosses()
  if not S then return {} end
  if bossCache[S.inst] then return bossCache[S.inst] end
  local out = {}
  local ix = index(S.inst)
  local db = D.db
  local src = I.DBOSSES and I.DBOSSES[S.inst]
  if src then
    for k, b in ipairs(src) do
      local r = { name = b[1], id = b[2] ~= 0 and b[2] or nil, key = b[2] ~= 0 and ("c" .. b[2]) or nil, rank = 3, order = k }
      for j = 3, #b do encName[b[j]] = b[1] end
      local list = r.key and ix.keys[r.key]
      if list and list[1] then r.x, r.y, r.spots = list[1].x, list[1].y, #list end
      -- (nobody's data has him: about where he is - Bosses.lua)
      local at = not r.x and I.DBOSSAT and I.DBOSSAT[S.inst] and I.DBOSSAT[S.inst][r.name]
      if at then r.x, r.y, r.about, r.hint, r.part, r.far = at[1], at[2], at[3], at.hint, at.part, at.far end
      local fl = I.DBOSSAT and I.DBOSSAT[S.inst] and I.DBOSSAT[S.inst][r.name]
      if fl and fl.floor then r.floor = fl.floor end
      -- (or where he stood when a fight with him began, from combat logs - ForeverDB's cseen: { map, x, y, times }. A few yards off, so still "about")
      local seen = not (list and list[1]) and r.key and db and type(db.cseen) == "table" and db.cseen[r.key]
      if type(seen) == "table" then
        local best
        for _, p in ipairs(seen) do
          if type(p) == "table" and p[1] == S.inst and type(p[2]) == "number" and type(p[3]) == "number" and (not best or (tonumber(p[4]) or 0) > (tonumber(best[4]) or 0)) then best = p end
        end
        if best then r.x, r.y, r.about, r.hint, r.far = best[2], best[3], true, nil, nil end
      end
      out[#out + 1] = r
    end
  elseif db and db.npc then
    for name, list in pairs(ix.c) do
      local p = list[1]
      local id = p and tonumber(p.key:sub(2))
      local rec = id and db.npc[id]
      if rec and rec[5] == 3 then out[#out + 1] = { name = name, id = id, key = p.key, x = p.x, y = p.y, spots = #list, rank = 3 } end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    while #out > 40 do table.remove(out) end
  end
  bossCache[S.inst] = out
  return out
end
-- a boss nobody has recorded a spot for (summoned: Ramstein, Timmy): the named room its fight was seen in (the
-- collector's own notes) - somewhere in there
function DG.BossSpot(b)
  if b.x then return b.x, b.y, type(b.about) == "string" and b.about or false end
  local d = S and EverArrowCollect and type(EverArrowCollect.dg) == "table" and EverArrowCollect.dg[S.inst]
  local R = S and DG.Rooms(S.inst)
  if not S then return nil end
  local best, bn
  for room, seen in pairs(R and type(d) == "table" and type(d.at) == "table" and d.at or {}) do
    local c = type(seen) == "table" and tonumber(seen["n:" .. b.name])
    local n = type(room) == "string" and R.byName[(room:gsub("%s+$", ""))]
    if c and n and n.useful and (not bn or c > bn or (c == bn and room < best)) then best, bn = room, c end
  end
  if not best then
    -- (r96: nobody has recorded him anywhere, but where he comes is known: DungeonQuests.lua AT)
    local at = I.DungeonQuests and I.DungeonQuests.AT[S.inst]
    local key = at and b.id and at[b.id]
    local p = key and (index(S.inst).keys[key] or {})[1]
    if not p then return nil end
    local g = DG.RoomAt(S.inst, p.x, p.y)
    return p.x, p.y, g and g.name or S.name or "here"
  end
  local n = R.byName[(best:gsub("%s+$", ""))]
  return (n.x0 + n.x1) / 2, (n.y0 + n.y1) / 2, best
end
local bossByName = function(name)
  for _, b in ipairs(DG.Bosses()) do if b.name == name then return b end end
end
DG.BossNamed = bossByName
function DG.EncounterName(id) return encName[id] end
-- the other named ones worth a look: rares, and elites with one spot that drop something rare (not quest givers)
local function candidates()
  local out, isBoss = {}, {}
  for _, b in ipairs(DG.Bosses()) do isBoss[b.name] = true; if b.id then isBoss[b.id] = true end end
  local db = D.db
  for name, list in pairs(index(S.inst).c) do
    local id = list[1] and tonumber(list[1].key:sub(2))
    local rec = id and db and db.npc and db.npc[id]
    local rk = rec and tonumber(rec[5]) or 0
    if rec and not isBoss[name] and not isBoss[id] and (rk == 2 or rk == 4 or (rk >= 1 and #list == 1)) then
      out[#out + 1] = { name = name, id = id, key = list[1].key, x = list[1].x, y = list[1].y, spots = #list, rank = rk, rare = true }
    end
  end
  return out
end
function DG.Rares()
  if not S then return {} end
  if rareCache[S.inst] then return rareCache[S.inst] end
  local out = {}
  for _, r in ipairs(candidates()) do
    local best = DG.Loot(r.id)[1]
    if r.rank == 2 or r.rank == 4 or (best and best.q >= 3) then out[#out + 1] = r end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  while #out > 25 do table.remove(out) end
  rareCache[S.inst] = out
  return out
end
-- (r84, user 2026-12-19: "Need to work on detecting reset dungeons better") What says a run is the same one, saved
-- with its kills: who you're grouped with (a copy of a dungeon belongs to a group - a group with none of the same
-- people, or alone after a group or the other way round, is another copy) and the game's own lockout id for it, when
-- it has one (raids). Coming back, the kills are forgotten when: another dungeon; 2 hours on; out of it 30 minutes
-- or more (the game closes an empty copy - the server's unload delay); another group; another lockout; and, as before,
-- the game's reset message, or a boss taken for killed fighting again.
local function groupGuids()
  local out, n = {}, 0
  local okR, raid = pcall(IsInRaid)
  local okG, grouped = pcall(IsInGroup)
  if not (okG and plain(grouped)) then return out end
  local prefix, max = "party", 4
  if okR and plain(raid) then prefix, max = "raid", 40 end
  local okP, me = pcall(UnitGUID, "player")
  me = okP and plain(me) or nil
  for k = 1, max do
    local okU, g = pcall(UnitGUID, prefix .. k)
    if okU and secret(g) then return nil end           -- (hidden: can't tell)
    if okU and type(g) == "string" and g ~= me then out[g] = true; n = n + 1 end
  end
  -- (grouped, but the list isn't all there yet - just after a loading screen: can't tell)
  local okM, members = pcall(GetNumGroupMembers)
  members = okM and plain(members) or nil
  if n == 0 or (type(members) == "number" and n < members - 1) then return nil end
  return out
end
-- who you were grouped with, read outside (inside the game may hide party GUIDs): kept for coming back in
local function groupNow()
  local g = groupGuids()
  if g then
    if not S and I.char then I.char.dgGroupOut = { set = g, at = time and time() or 0 } end
    return g
  end
  if S then sig("group guids hidden or loading") end
  local o = I.char and I.char.dgGroupOut
  if type(o) == "table" and type(o.set) == "table" and (time and time() or 0) - (o.at or 0) < 7200 then return o.set end
  return nil
end
DG.GroupGuids = groupGuids
-- (the game's saved-instance list is only right once it's been asked for and answered this session)
local lockKnown = false
I:On("UPDATE_INSTANCE_INFO", function() lockKnown = true end)
local function askLocks() if RequestRaidInfo then pcall(RequestRaidInfo) end end
local function lockoutId(name)
  if not lockKnown then return nil end
  if not (name and GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
  local okN, n = pcall(GetNumSavedInstances)
  n = okN and plain(n) or nil
  if type(n) ~= "number" then return nil end
  for k = 1, n do
    local ok, iname, id, reset, _, locked = pcall(GetSavedInstanceInfo, k)
    iname, id = ok and plain(iname) or nil, ok and plain(id) or nil
    if iname == name and id and plain(locked) ~= false then return tostring(id) end
  end
  return nil
end
DG.LockoutId = lockoutId
DG.AskLocks = askLocks
DG.GroupNow = groupNow
I:On("GROUP_ROSTER_UPDATE", function() if not S then pcall(groupNow) end end)
I:On("PLAYER_ENTERING_WORLD", function() askLocks(); I.After(3, function() if not S then pcall(groupNow) end end) end)
local function deadSave()
  if not (I.char and S) then return end
  local was = I.char.dgDead
  I.char.dgDead = { inst = S.inst, name = S.name, at = time and time() or 0, names = S.dead,
    group = groupNow() or (type(was) == "table" and was.group) or nil,
    lock = lockoutId(S.name) or (type(was) == "table" and was.lock) or nil }
end
DG.DeadSave = deadSave
-- (the group changing while you're inside doesn't make another copy: who's with you now is kept with the kills)
I:On("GROUP_ROSTER_UPDATE", function()
  if S and S.dead and next(S.dead) ~= nil then I.Throttle("eadggrp", 1, function() if S then deadSave() end end) end
end)
-- the same run? -> true, or false and why
local EMPTY_CLOSE = 1800
function DG.SameRun(dd, inst, name, nowT)
  if type(dd) ~= "table" or type(dd.names) ~= "table" then return false, "nothing kept" end
  if dd.inst ~= inst then return false, "another dungeon" end
  if nowT - (dd.at or 0) >= 7200 then return false, "2 hours on" end
  -- (alone, out 30 minutes: the game closes the empty copy - with a group, someone may have stayed in it)
  local soloBefore = type(dd.group) == "table" and next(dd.group) == nil
  if soloBefore and dd.leftAt and nowT - dd.leftAt >= EMPTY_CLOSE then return false, "out of it 30 minutes alone (the game closes an empty copy)" end
  local g = groupNow()
  if g and type(dd.group) == "table" then
    local had, have, both = next(dd.group) ~= nil, next(g) ~= nil, false
    for guid in pairs(g) do if dd.group[guid] then both = true; break end end
    if not had and have then
      -- (you invited them: your copy goes with you into the group; you joined someone else's: theirs)
      local okL, lead = pcall(UnitIsGroupLeader, "player")
      if not (okL and plain(lead)) then return false, "now in someone else's group (alone before)" end
    elseif had and not have then
      return false, "now alone (in a group before)"
    elseif had and not both then
      return false, "another group"
    end
  end
  local lock = lockoutId(name)
  if dd.lock and lock and dd.lock ~= lock then return false, "another lockout" end
  return true
end
local LIVES_ON = { ["Majordomo Executus"] = true }
function DG.Killed(name, won)
  if not (S and type(name) == "string" and name ~= "") then return end
  S.dead = S.dead or {}
  if S.dead[name] then return end
  if not bossByName(name) then
    local rare
    for _, r in ipairs(DG.Rares()) do if r.name == name then rare = true; break end end
    if not rare then return end
  end
  -- ("won": his fight was won - one who lives on after it, Majordomo Executus, is no new run)
  S.dead[name] = won and LIVES_ON[name] and "won" or true
  note("killed " .. name)
  deadSave()
  if S.pick and S.pick.kind == "boss" and S.pick.name == name and DG.Pick then DG.Pick(nil) end
  I:Fire("IN_DUNGEON", S.anchor)
end
function DG.IsDead(name) return S and S.dead and S.dead[name] or false end
-- a boss taken for killed seen alive (your target / mouseover, or its fight starting): a new run - every kill goes
function DG.Alive(name)
  if not (S and S.dead and S.dead[name]) then return end
  sig("dead boss seen alive", name)
  note(name .. " alive again: a new run - kills forgotten")
  S.dead = {}
  deadSave()
  I:Fire("IN_DUNGEON", S.anchor)
end
function DG.ResetKills() if S then S.dead = {}; deadSave(); I:Fire("IN_DUNGEON", S.anchor) end end
-- the copy of the instance a creature's GUID names (Creature-0-server-map-copy-npc-spawn): recorded only - r82: on
-- this server it changes within one run (Blackrock Spire 2026-12-19: twice in 20 minutes), so it can't tell a reset
function sawGuid(guid)
  if not (S and type(guid) == "string") then return end
  local copy = guid:match("^Creature%-%d+%-%d+%-%d+%-(%d+)%-")
  if copy then sig("guid copy part", copy) end
end
DG.SawGuid = sawGuid
-- the game's own "<instance> has been reset." (INSTANCE_RESET_SUCCESS): that run's kills are gone
local resetFmt, resetPat
I:On("CHAT_MSG_SYSTEM", function(msg)
  msg = plain(msg)
  local fmt = rawget(_G, "INSTANCE_RESET_SUCCESS")
  if type(msg) ~= "string" or type(fmt) ~= "string" then return end
  if fmt ~= resetFmt then
    resetFmt = fmt
    -- ("%1$s" in some languages: a plain %s; then everything but %s taken literally)
    local f2 = fmt:gsub("%%%d%$s", "%%s")
    resetPat = "^" .. f2:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
  end
  local okM, which = pcall(string.match, msg, resetPat)
  if not (okM and which) then return end
  sig("reset message", which)
  local dd = I.char and I.char.dgDead
  if type(dd) == "table" and (dd.name == which or not dd.name) then
    I.char.dgDead = nil
    if S then S.dead = {} end
    note("the game reset " .. which .. ": kills forgotten")
  end
end)
-- your target / mouseover is a dead boss
local function unitDead(unit)
  if not S then return end
  local okE, ex = pcall(UnitExists, unit)
  if not (okE and plain(ex)) then return end
  local okG, guid = pcall(UnitGUID, unit)
  sawGuid(okG and plain(guid) or nil)
  local okD, dead = pcall(UnitIsDead, unit)
  if okD and secret(dead) then sig("dead check: hidden") return end
  if okD and dead == false and S.dead then
    -- (a boss taken for killed this run, alive: another run - someone else reset it)
    local okN, nm = pcall(UnitName, unit)
    nm = okN and plain(nm) or nil
    if type(nm) == "string" and S.dead[nm] and S.dead[nm] ~= "won" then DG.Alive(nm) end
    return
  end
  if not (okD and plain(dead)) then return end
  sig("dead check: dead seen")
  local okN, name = pcall(UnitName, unit)
  name = okN and plain(name) or nil
  if type(name) == "string" then DG.Killed(name) end
end
I:On("PLAYER_TARGET_CHANGED", function() pcall(unitDead, "target") end)
I:On("UPDATE_MOUSEOVER_UNIT", function() pcall(unitDead, "mouseover") end)
I:On("UNIT_HEALTH", function(u) if u == "target" and S then pcall(unitDead, "target") end end)

-- a boss's best loot (ForeverDB drop: [item] = { npc, chance per 10000, ... }): its rare and better items, the
-- likeliest first, and anything it drops 1 time in 5 or more (quest items: the Head of VanCleef) -> up to 8
-- { id, name, icon, q (quality), ch (chance %) }
local lootCache = {}
-- (ForeverDB has 0 for the pictures of things it hasn't seen: a blue square - the game knows them)
local function itemIcon(id, f)
  if type(f) == "number" and f > 0 then return f end
  local get = C_Item and C_Item.GetItemIconByID or GetItemIcon
  local ok, v = pcall(get or error, id)
  return ok and plain(v) or nil
end
function DG.Loot(npcId)
  if not (S and npcId) then return {} end
  local c = lootCache[S.inst]
  if not c then
    c = {}
    local want = {}
    for _, b in ipairs(DG.Bosses()) do if b.id then want[b.id] = true; c[b.id] = {} end end
    for _, b in ipairs(candidates()) do want[b.id] = true; c[b.id] = c[b.id] or {} end
    local db = D.db
    for item, list in pairs(db and db.drop or {}) do
      for j = 1, #list - 1, 2 do
        if want[list[j]] then
          local rec = db.item and db.item[item]
          local q = rec and tonumber(rec[2]) or 0
          local ch = (tonumber(list[j + 1]) or 0) / 100
          if q >= 3 or ch >= 20 then
            local l = c[list[j]]
            l[#l + 1] = { id = item, name = rec and rec[1] or ("item " .. item), icon = itemIcon(item, rec and rec[8]), q = q, ch = ch }
          end
        end
      end
    end
    for _, l in pairs(c) do
      table.sort(l, function(a, b) if a.q ~= b.q then return a.q > b.q end return a.ch > b.ch end)
      while #l > 8 do table.remove(l) end
    end
    lootCache[S.inst] = c
  end
  return c[npcId] or {}
end

-- ------------------------------------------------------------------ floors and the ways between them (r83)
-- (user 2026-12-19: "detect floors and shift map to highlight the floor/area of the dungeon were in ... mark
-- transition points going up and down") A floor here is a height: the rooms whose height range takes it in are
-- that floor (yours: the height you were last confirmed at). DG.Levels: the heights rooms' floors sit at, 8 yd or
-- more apart - the map steps up and down through them. DG.Transitions: the stairs and ramps between floors - where
-- the walking map's edges climb steeply (6 yd or more, in 12-yd clusters) inside the meeting of two rooms whose
-- floors are 8 yd or more apart; with no room pictures, only clusters climbing 10 yd or more.
local CELL = 40
local edgeCache, transCache, levelCache = {}, {}, {}
-- the walking map's outline edges { x1, y1, z1, x2, y2, z2 }, in a 40-yd grid (nil: not yet - in a fight - or none)
function DG.Edges(inst)
  local c = edgeCache[inst]
  if c ~= nil then return c or nil end
  if I.InCombat and I.InCombat() then return nil end
  local Mh = I.Mesh
  if not (Mh and Mh.Outline and Mh.Has and Mh.Has(inst)) then edgeCache[inst] = false; return nil end
  local ok, o = pcall(Mh.Outline, inst)
  o = ok and type(o) == "table" and o or false
  if o then
    local grid, sx, sy = {}, 0, 0
    for k, ed in ipairs(o) do
      local key = math.floor((ed[1] + ed[4]) / 2 / CELL) * 100000 + math.floor((ed[2] + ed[5]) / 2 / CELL)
      local l = grid[key]
      if not l then l = {}; grid[key] = l end
      l[#l + 1] = k
      sx, sy = sx + ed[1], sy + ed[2]
    end
    o.grid = grid
    if #o > 0 then o.mid = { x = sx / #o, y = sy / #o } end
  end
  edgeCache[inst] = o
  return o or nil
end
function DG.EdgesReady(inst) return edgeCache[inst] or nil end
function DG.ForgetEdges() wipe(edgeCache); wipe(transCache); wipe(levelCache) end
-- (r85: only where rooms lie over each other - a long slope isn't floors: two rooms' pictures overlapping by a third
-- of the smaller, 10 yd or more apart in height; the floors 15 yd or more apart)
local function stackedOver(a, b)
  if a.out or b.out or math.abs(a.z0 - b.z0) < 10 then return false end
  local over, small = 0, math.huge
  for _, p in ipairs(a.pics) do
    for _, q in ipairs(b.pics) do
      local hp, hq = math.max(p.w, p.h) / 2, math.max(q.w, q.h) / 2
      local ox = math.min(p.x + hp, q.x + hq) - math.max(p.x - hp, q.x - hq)
      local oy = math.min(p.y + hp, q.y + hq) - math.max(p.y - hp, q.y - hq)
      if ox > 0 and oy > 0 then over = over + ox * oy end
    end
  end
  small = math.min((a.x1 - a.x0) * (a.y1 - a.y0), (b.x1 - b.x0) * (b.y1 - b.y0))
  return over > 0.35 * small
end
DG.StackedOver = stackedOver
function DG.Levels(inst)
  if levelCache[inst] then return levelCache[inst] end
  local R = DG.Rooms(inst)
  -- (floors with names of their own: those)
  if R and R.floors then
    local out = {}
    for k, f in ipairs(R.floors) do out[k] = f.z end
    levelCache[inst] = out
    return out
  end
  local G = R and R.groups or {}
  local zs, st = {}, {}
  for i = 1, #G do
    for j = i + 1, #G do
      if not (st[i] and st[j]) and G[i].x0 < G[j].x1 and G[i].x1 > G[j].x0 and G[i].y0 < G[j].y1 and G[i].y1 > G[j].y0
        and stackedOver(G[i], G[j]) then st[i], st[j] = true, true end
    end
  end
  local over, all = 0, 0
  for i, g in ipairs(G) do
    local a = (g.x1 - g.x0) * (g.y1 - g.y0)
    all = all + a
    if st[i] then over = over + a end
  end
  -- (a cellar or two under a whole city are no floors: Stratholme)
  if over > 0.1 * all then
    for i in pairs(st) do zs[#zs + 1] = G[i].z0 end
  end
  table.sort(zs)
  local out = {}
  for _, z in ipairs(zs) do
    if #out == 0 or z - out[#out] >= 15 then out[#out + 1] = z end
  end
  if #out < 2 then out = {} end
  levelCache[inst] = out
  return out
end
-- which of them height z is on (1 = the lowest)
function DG.LevelAt(inst, z)
  local L, k = DG.Levels(inst), nil
  if #L == 0 or not z then return nil, #L end
  k = 1
  local F = DG.Rooms(inst).floors
  if F then for i, f in ipairs(F) do if z >= f.lo then k = i end end return k, #L end
  for i, lz in ipairs(L) do if z >= lz - 4 then k = i end end
  return k, #L
end
-- the next floor up / down from height z (nil: none)
function DG.NextLevel(inst, z, dir)
  local L = DG.Levels(inst)
  if dir > 0 then
    for _, lz in ipairs(L) do if lz > z + 6 then return lz end end
  else
    for k = #L, 1, -1 do if L[k] < z - 6 then return L[k] end end
  end
  return nil
end
-- (worked out ahead for every instance with room pictures - Stairs.lua, from the same code - so nothing big is
-- worked out in the game; only a place with no data is worked out here, out of a fight, when it's small)
function DG.Transitions(inst, force)
  if transCache[inst] then return transCache[inst] end
  local pre = I.DSTAIRS and I.DSTAIRS[inst]
  if pre and not force then
    local out = {}
    for j = 1, #pre - 3, 4 do out[#out + 1] = { x = pre[j], y = pre[j + 1], lo = pre[j + 2], hi = pre[j + 3] } end
    transCache[inst] = out
    return out
  end
  if not force and I.InCombat and I.InCombat() then return {} end
  local E = DG.Edges(inst)
  if not E then return {} end
  if not force and #E > 20000 then transCache[inst] = {}; return transCache[inst] end
  -- steep edges, in clusters
  local cl = {}
  local bucket = {}
  for _, e in ipairs(E) do
    local dz = math.abs(e[6] - e[3])
    local len = math.sqrt((e[4] - e[1]) ^ 2 + (e[5] - e[2]) ^ 2)
    if dz >= 1.5 and len > 0.5 and dz / len > 0.25 then
      local mx, my = (e[1] + e[4]) / 2, (e[2] + e[5]) / 2
      local key = math.floor(mx / 12) * 100000 + math.floor(my / 12)
      local c = bucket[key]
      if not c then c = { x = 0, y = 0, n = 0, lo = 1e9, hi = -1e9 }; bucket[key] = c; cl[#cl + 1] = c end
      c.x, c.y, c.n = c.x + mx, c.y + my, c.n + 1
      c.lo = math.min(c.lo, e[3], e[6]); c.hi = math.max(c.hi, e[3], e[6])
    end
  end
  for _, c in ipairs(cl) do c.x, c.y = c.x / c.n, c.y / c.n end
  -- where rooms on different floors meet
  local R = DG.Rooms(inst)
  local meet = {}
  if R then
    local G = R.groups
    for i = 1, #G do
      for j = i + 1, #G do
        local a, b = G[i], G[j]
        if math.abs(a.z0 - b.z0) >= 8 then
          local x0, x1 = math.max(a.x0, b.x0), math.min(a.x1, b.x1)
          local y0, y1 = math.max(a.y0, b.y0), math.min(a.y1, b.y1)
          if x1 - x0 > -2 and y1 - y0 > -2 then meet[#meet + 1] = { x0 - 10, x1 + 10, y0 - 10, y1 + 10 } end
        end
      end
    end
  end
  local keep = {}
  for _, c in ipairs(cl) do
    local rise = c.hi - c.lo
    local ok
    if R then
      if rise >= 6 then
        for _, m in ipairs(meet) do
          if c.x >= m[1] and c.x <= m[2] and c.y >= m[3] and c.y <= m[4] then ok = true; break end
        end
      end
    else
      ok = rise >= 10 and c.n >= 4
    end
    if ok then keep[#keep + 1] = c end
  end
  -- (one per 20 yd: the one climbing most)
  table.sort(keep, function(a, b)
    local ra, rb = a.hi - a.lo, b.hi - b.lo
    if ra ~= rb then return ra > rb end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
  end)
  local out = {}
  for _, c in ipairs(keep) do
    local dup
    for _, o in ipairs(out) do if math.abs(o.x - c.x) < 20 and math.abs(o.y - c.y) < 20 then dup = true; break end end
    if not dup then out[#out + 1] = { x = c.x, y = c.y, lo = c.lo, hi = c.hi } end
  end
  transCache[inst] = out
  return out
end

-- ------------------------------------------------------------------ picked on the dungeon map (r81)
-- (user: "quest location should also be interactive, click to focus hover for details, right click to open in log")
-- A boss or a quest spot clicked on the map leads (priority 92, like a quest you picked yourself) until it's done:
-- the boss dead, the quest's line finished - or clicked again, or you leave.
local PICK = "dungeonpick"
function DG.Pick(p)
  if not S then return false end
  local was = S.pick
  if p and was and was.kind == p.kind and math.abs(was.x - p.x) < 1 and math.abs(was.y - p.y) < 1 then p = nil end
  S.pick, S.stopped = p, nil
  if not p then
    if was then I:ClearTarget(PICK, true); I:Fire("IN_DUNGEON_PICK", nil) end
    return true
  end
  I:SetTarget({ source = PICK, i = S.inst, wx = p.x, wy = p.y, title = p.title, priority = 92, stay = true, quiet = true,
    nopin = true, data = p.qid })
  -- (R-13, Questicus 2026-12-23: others see a pick made on the map: EverArrow:On("IN_DUNGEON_PICK", function(pick or nil) end))
  I:Fire("IN_DUNGEON_PICK", p)
  return true
end
function DG.Picked() return S and S.pick end
-- (stopped by you - the arrow's right-click: the map says so too, and "lead again" brings it back)
function DG.Unstop()
  local p = S and S.stopped
  if not p or S.pick then return false end
  return DG.Pick(p)
end
I:On("IN_READY", function()
  I:RegisterCallback("STOPPED", function(t, why)
    if why ~= "you" or not (t and t.source == PICK and S and S.pick) then return end
    local p = S.pick
    -- (the quest's next step doesn't lead on by itself either)
    if I.DungeonQuests and I.DungeonQuests.Stop then I.DungeonQuests.Stop() end
    DG.Pick(nil)
    S.stopped = p
  end)
end)
-- the stops of a run, numbered (R-5, Questicus V2 2026-12-22: "Questicus needs to work together with everarrow inside
-- dungeons"): list = { { n, x, y, title, kind = "boss" / "event" / "quest" / "turnin" / "accept" / "leave", key }, ... }
-- in their order, the first is the next one; nil = none. The dungeon map draws them (DungeonMap.lua).
local run = nil                                -- { source, inst, list }
function DG.SetStops(source, list)
  source = tostring(source or "?")
  if type(list) ~= "table" then
    if run and run.source == source then run = nil end
  else
    local out = {}
    for _, s in ipairs(list) do
      if type(s) == "table" and #out < 60 and type(plain(s.x)) == "number" and type(plain(s.y)) == "number" then
        local title = plain(s.title)
        title = type(title) == "string" and title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|[TA].-|[ta]", ""):gsub("^%s+", "") or nil
        out[#out + 1] = { n = tonumber(plain(s.n)) or (#out + 1), x = s.x, y = s.y, title = title ~= "" and title or nil,
          kind = type(s.kind) == "string" and s.kind or nil, key = type(s.key) == "string" and s.key or nil }
      end
    end
    -- (handed over during the loading screen, before the dungeon is known here: it's the one you're then in)
    run = #out > 0 and { source = source, inst = DG.Inst() or nil, list = out } or nil
  end
  -- (a stop you picked on the map: done or gone from the run, the run leads on)
  local pk = S and S.pick
  if pk and pk.kind == "stop" then
    local there = false
    for _, s in ipairs(run and run.list or {}) do if math.abs(s.x - pk.x) < 3 and math.abs(s.y - pk.y) < 3 and s.key == pk.key and s.kind == pk.stop then there = true break end end
    if not there then DG.Pick(nil) end
  end
  return true
end
function DG.Stops()
  if not (run and S) then return nil end
  run.inst = run.inst or S.inst
  return run.inst == S.inst and run.list or nil
end
-- ------------------------------------------------------------------ which half of the place (R-16, Questicus V2)
-- (user 2026-12-24: "When entering black rock spire the route planner needs to prompt the user if they are doing lower or upper as there is no
-- way to tell, based on response ever arrow also needs to be told") DG.SetPart(source, { inst = 229, key = "Lower", title, bosses = { names } })
-- or nil = not known. Kept by instance: it can come before the dungeon is known here. What's in the other half doesn't lead, stands back on the
-- map and in the list, and isn't where you're taken to be.
local part = nil
-- (on the flat map these are nearer to a boss of the other half)
local OWN = { [229] = { c10257 = "Lower", o175334 = "Lower", c10299 = "Lower", c10799 = "Lower", c15560 = "Lower" } }
function DG.SetPart(source, p)
  source = tostring(source or "?")
  if type(p) ~= "table" or type(plain(p.inst)) ~= "number" then
    if part and part.source == source then part = nil end
  else
    local set = {}
    for _, b in ipairs(type(p.bosses) == "table" and p.bosses or {}) do if type(plain(b)) == "string" then set[b] = true end end
    part = next(set) and { source = source, inst = p.inst, key = plain(p.key), title = plain(p.title), bosses = set, seen = {} } or nil
  end
  if S and DG.LeadSoon then DG.LeadSoon() end
  return true
end
function DG.Part() return S and part and part.inst == S.inst and part or nil end
-- is it asking you right now which half you're doing? (then nothing in here leads by itself)
function DG.PartAsked()
  local RG = rawget(_G, "Questicus") and Questicus.RunGuide
  if not (S and not DG.Part() and type(RG) == "table" and type(RG.Asking) == "function") then return false end
  local okO, on = true, true
  if type(RG.On) == "function" then okO, on = pcall(RG.On) end
  if not (okO and on) then return false end
  local ok, v = pcall(RG.Asking)
  return ok and v == true
end
-- a boss (name), a creature / object at a spot: in the half you aren't doing? (false while no half is known, or it isn't clear)
function DG.OtherHalf(x, y, key, name)
  local p = DG.Part()
  if not p then return false end
  if name and p.bosses[name] then return false end
  local all = DG.Bosses()
  -- (names that fit nobody in here: as if nothing had been said)
  if p.fits == nil then p.fits = false; for _, b in ipairs(all) do if p.bosses[b.name] then p.fits = true break end end end
  if not p.fits then return false end
  if name then for _, b in ipairs(all) do if b.name == name then return true end end end
  local own = OWN[p.inst] and key and OWN[p.inst][key]
  if own then return own ~= p.key end
  if type(x) ~= "number" or type(y) ~= "number" then return false end
  local id = math.floor(x) .. ":" .. math.floor(y)
  if p.seen[id] ~= nil then return p.seen[id] end
  local z = spawnZ(x, y)
  local mine, theirs = math.huge, math.huge
  for _, b in ipairs(all) do
    if b.x then
      b.z = b.z or spawnZ(b.x, b.y)
      -- (the halves lie over each other: a floor apart is a long way)
      local d = math.sqrt((b.x - x) ^ 2 + (b.y - y) ^ 2 + (z and b.z and ((b.z - z) * 3) ^ 2 or 0))
      if p.bosses[b.name] then mine = math.min(mine, d) else theirs = math.min(theirs, d) end
    end
  end
  local other = theirs + 20 < mine
  p.seen[id] = other
  return other
end
-- the quest's own page in the quest log
function DG.OpenQuest(qid)
  qid = tonumber(qid)
  if not qid then return false end
  if QuestMapFrame_OpenToQuestDetails then return pcall(QuestMapFrame_OpenToQuestDetails, qid) end
  local idx
  if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
    local ok, v = pcall(C_QuestLog.GetLogIndexForQuestID, qid); idx = ok and v or nil
  end
  if not idx and GetQuestLogIndexByID then local ok, v = pcall(GetQuestLogIndexByID, qid); idx = ok and v or nil end
  if not idx or idx == 0 then return false end
  if QuestLogFrame and ShowUIPanel then pcall(ShowUIPanel, QuestLogFrame) end
  if QuestLog_SetSelection then pcall(QuestLog_SetSelection, idx) end
  if QuestLog_Update then pcall(QuestLog_Update) end
  return true
end

-- talking to someone, a quest window: the npc's (or object's) name, when the game tells it
local function talking()
  if not S then return end
  -- (a quest somebody in your group shares: "npc" is that player - no place, and nobody's name is written down)
  local okP, pl = pcall(UnitIsPlayer or function() end, "npc")
  if okP and (secret(pl) or pl) then return end
  local g = I.UnitGUID("npc")
  if type(g) == "string" and g:find("^Player") then return end
  local okN, n = pcall(UnitName, "npc")
  if okN and secret(n) then sig("talk: name hidden") return end
  n = okN and plain(n) or nil
  if type(n) == "string" and n ~= "" then
    local known = byName(n)
    sig(known and #known > 0 and "talk: spawn known" or "talk: no spawn known", n)
    landmark(n, nil, 6, "at")
  end
end
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "MERCHANT_SHOW" }) do
  I:On(e, talking)
end
-- looting: whose loot, when the game tells (in dungeons it often hides it)
I:On("IN_LOOT_HIDDEN", function() if S then sig("loot: source hidden") end end)
I:On("IN_LOOT_NONE", function() if S then sig("loot: no source") end end)
I:On("IN_LOOT", function(guid)
  if not S then return end
  sig("loot: source read", guid)
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  local key = (kind == "Creature" and "c" .. id) or (kind == "GameObject" and "o" .. id) or nil
  local ix = key and index(S.inst)
  -- (a body opened again says nothing new)
  S.bodies = S.bodies or {}
  if ix and not S.bodies[guid] and (kind ~= "Creature" or newDeath(key, "l")) then sure(ix.keys[key], 12, "looted " .. key, key, kind == "Creature" and PULL or 0) end
  S.bodies[guid] = true
  if kind == "Creature" then S.lastLoot, S.lastLootAt = key, now() end
  -- (a boss's body looted: it's dead)
  sawGuid(guid)
  if kind == "Creature" and DG.Bosses then
    for _, b in ipairs(DG.Bosses()) do if b.key == key then DG.Killed(b.name) end end
    for _, b in ipairs(DG.Rares()) do if b.key == key then DG.Killed(b.name) end end
  end
end)
-- "Ragefire Trogg dies, you gain 90 experience.": who died, without looting him (nothing at your highest level, or for grey ones)
local xpPat
function DG.DiedIn(msg)
  if xpPat == nil then
    local f = _G.COMBATLOG_XPGAIN_FIRSTPERSON
    xpPat = false
    -- (a language that names the number first: left alone)
    local a, b = type(f) == "string" and (f:find("%%%d?%$?s")), type(f) == "string" and (f:find("%%%d?%$?d"))
    if a and b and b < a then f = nil end
    if type(f) == "string" and f:find("%%s") or type(f) == "string" and f:find("%1$s", 1, true) then
      f = f:gsub("%%1%$s", "\1"):gsub("%%s", "\1", 1):gsub("%%%d?%$?[sd]", "\2"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
      xpPat = "^" .. f:gsub("\1", "(.-)", 1):gsub("\2.*$", "")
    end
  end
  return xpPat and msg:match(xpPat) or nil
end
I:On("CHAT_MSG_COMBAT_XP_GAIN", function(msg)
  if not S then return end
  if secret(msg) then sig("xp: message hidden") return end
  local name = type(msg) == "string" and DG.DiedIn(msg)
  if not name or name == "" then sig("xp: no name", msg) return end
  local list = byName(name, { "c" })
  sig(list and #list > 0 and "xp: spawn known" or "xp: no spawn known", name)
  if not (list and #list > 0) then return end
  local key = list[1].key
  if newDeath(key, "x") then sure(list, 25, "killed " .. name, key, PULL) end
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
local itemIds                                   -- [item name] = id (once a session)
DG.ObjectiveName = objectiveName
local function itemSources(name)
  local db = D.db
  if not (db and db.item) then return {} end
  if not itemIds then
    itemIds = {}
    for iid, rec in pairs(db.item) do if type(rec) == "table" and rec[1] and not itemIds[rec[1]] then itemIds[rec[1]] = iid end end
  end
  local id = itemIds[name]
  local out = {}
  local ix = index(S.inst)
  -- (ForeverDB drop / odrop: [item] = { source, chance per 10000, source, chance, ... })
  local function add(list, prefix)
    if type(list) ~= "table" then return end
    for j = 1, #list - 1, 2 do
      for _, p in ipairs(ix.keys[prefix .. tostring(list[j])] or {}) do out[#out + 1] = p end
    end
  end
  if id then
    add(db.drop and db.drop[id], "c")
    add(db.odrop and db.odrop[id], "o")
  end
  return out
end
local scanAt = nil
local function scan(first)
  if not S then return end
  local cur = objectives()
  local was = seen
  -- (taken as seen first: a count-up that can't be placed is never played again)
  seen = cur
  if first then return end
  for k, o in pairs(cur) do
    local w = was[k]
    if w and o.have > w.have then
      pcall(function()
        local name = objectiveName(o.text)
        local list = (o.kind == "item") and itemSources(name) or byName(name)
        if #list == 0 and o.kind ~= "item" then list = itemSources(name) end
        local key = o.kind == "monster" and list[1] and list[1].key
        -- (an item counted as his body is looted: that body has told it)
        local same = false
        if not key and S.lastLoot and now() - S.lastLootAt < 5 then for _, p in ipairs(list) do if p.key == S.lastLoot then same = true break end end end
        if not same and (not key or newDeath(key, "q")) then sure(list, 25, "quest: " .. name, "q:" .. name, PULL) end
      end)
    end
  end
end
DG.Scan = scan
for _, e in ipairs({ "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED" }) do
  I:On(e, function()
    -- (0.3 s after the first of them: the counts of the last one)
    if not S or scanAt then return end
    scanAt = true
    I.After(0.3, function() scanAt = nil; pcall(scan) end)
  end)
end

-- ------------------------------------------------------------------ the way to your quests' objectives inside
-- (user 2026-12-19: "route to get to quest objectives") With nothing to lead to in here - or only something outside
-- that doesn't come first (a tracked quest's hand-in, a /way of TomTom's) - EverArrow leads to the nearest open
-- objective of the quests in your log that is in this instance: ForeverDB's spawns of its creatures / objects /
-- the ones that drop its item. It stays with that one until it's done or counts up, then the next nearest.
-- A guide's step (Questicus, 58; before its #437 60), your own pin, /way or focused quest, or a target inside this instance lead instead.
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
DG.QuestIds, DG.QuestTitle = questIds, questTitle
-- all the spots of one quest in this instance: { key, name, pt, obj } or nil
function DG.QuestEntries(qid)
  local O = I.Objectives
  if not (S and O and O.ForeverSpots) then return nil end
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
  return entries or nil
end
-- every open objective spot of your quests in this instance: { qid, e } (kept a second: the map asks 4 times a second)
local qsList, qsAt = nil, -1
function DG.QuestSpots()
  if qsList and now() - qsAt < 1 then return qsList end
  local out = {}
  qsList, qsAt = out, now()
  local O = I.Objectives
  if not (S and O and O.ForeverSpots) then return out end
  for _, qid in ipairs(questIds()) do
    local open, any = openLines(qid)
    if any ~= false then
      local entries = DG.QuestEntries(qid)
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
  -- (a quest spot picked on the map: done when its line of the quest log is)
  local pk = S.pick
  if pk and pk.kind == "quest" then
    local inLog = false
    for _, q in ipairs(questIds()) do if q == pk.qid then inLog = true; break end end
    local open, any = openLines(pk.qid)
    if not inLog or (open and pk.obj and not open[pk.obj]) or any == false then DG.Pick(nil) end
  end
  if not (I.ready and I.db and I.db.follow) then return dropQuest() end
  -- (you stopped it yourself: it stays stopped until you resume it or leave)
  local mine = I.TargetOf and I:TargetOf(QSRC)
  if mine and mine.done and mine.doneWhy == "you" then return end
  local okD, dead = pcall(UnitIsDeadOrGhost, "player")
  if okD and plain(dead) then return dropQuest() end
  local other = I.BestTargetExcept and I:BestTargetExcept(QSRC)
  if other and ((other.pt and other.pt.i == S.inst) or I:TargetPriority(other) > QPRIO) then return dropQuest() end
  -- (Questicus is asking which half you're doing: nothing leads until you've said)
  if DG.PartAsked() then return dropQuest() end
  local spots = DG.QuestSpots()
  -- (Questicus paused / stopped: only the quest you picked yourself - Providers.lua, I:Wait)
  if I.Waiting and I:Waiting() then
    local fq, own = I:FocusedQuest(), {}
    for _, s in ipairs(spots) do if fq and s.qid == fq then own[#own + 1] = s end end
    spots = own
  end
  if DG.Part() then
    local here = {}
    for _, s in ipairs(spots) do if not DG.OtherHalf(s.e.pt.x, s.e.pt.y, s.e.key) then here[#here + 1] = s end end
    spots = here
  end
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
  I:On(ev, function() qsList = nil; leadSoon() end)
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
  if type(sp) == "number" and sp > 0 then S.moved = S.moved + sp * acc; S.odo = (S.odo or 0) + sp * acc end
  acc = 0
  if now() - saveAt > 5 then saveAt = now(); save() end
end)

I:Command("dungeon", "inside a dungeon: where EverArrow takes you to be and the way from there ('log': what put you where; 'signals': what the game tells in here; 'reset': forget this run's kills)", function(arg)
  if arg == "reset" then
    if DG.ResetKills then DG.ResetKills() end
    I:Print("This run's kills forgotten.")
    return
  end
  if arg == "signals" then
    local l = I.db and I.db.dgsig or {}
    local r = l[#l]
    if not r then I:Print("Nothing recorded yet - it records by itself in each dungeon.") return end
    I:Print(string.format("%s (map %s), %s:", tostring(r.name), tostring(r.inst), tostring(r.at)))
    local keys = {}
    for k in pairs(r.c) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
      local ex = r.ex[k]
      I:Print(string.format("  %s: %d%s", k, r.c[k], ex and (" - " .. table.concat(ex, ", ")) or ""))
    end
    return
  end
  if arg == "log" then
    for _, l in ipairs(I.db and I.db.dglog or {}) do I:Print(l) end
    return
  end
  if not S then I:Print("Not in a dungeon."); return end
  I:Print((S.name or "Dungeon") .. " (map " .. S.inst .. ")")
  if not S.anchor then I:Print("Where you are isn't known yet - it's picked up as you go: an area you walk into, a boss, someone you talk to or loot.") return end
  local a = S.anchor
  I:Print(string.format("Last known: %s, %.0f yd moved since; within about %.0f yd.", tostring(a.why), S.moved, (DG.Estimate() or a).r or 0))
  local t = DG.ArrowText()
  if t then I:Print(t:gsub("\n", " - ")) else I:Print("No target in this dungeon.") end
end)
