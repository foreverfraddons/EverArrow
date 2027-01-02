-- EverArrow data: the shared ForeverDB addon (loaded on demand) and positions.
-- A point: { i = instance (continent) id, x, y = world coords (yards), m = uiMap, mx, my = 0-1 }.
-- World coords follow the server databases (x grows to the north, y to the west), which is also what
-- UnitPosition returns.
local I = EverArrow
local D = {}
I.Data = D

local DB
local function loadAddon(name)
  if C_AddOns and C_AddOns.LoadAddOn then return pcall(C_AddOns.LoadAddOn, name) end
  if LoadAddOn then return pcall(LoadAddOn, name) end
end
function D:Load()
  if DB then return true end
  if not _G.ForeverDB then loadAddon("ForeverDB") end
  local db = _G.ForeverDB
  if type(db) ~= "table" or type(db.npc) ~= "table" then return false end
  DB = db
  D.db = db
  return true
end
function D:Ready() return DB ~= nil end
function D:NPC(id) return DB.npc[id] end          -- { name, sub, minLv, maxLv, rank }
-- The game's own invisible helpers: nobody you can see or talk to, only there so that something you do at a place counts for a quest ("Credit",
-- "Kill Credit", "Mulgore Trigger", "Moonwell Spell Focus (DND)"). Their names mean nothing to a player (user 2027-01-01, a marker that said
-- "Credit - Valuable Vantages": "Why is it showing Credit."). key: "c123" / "o123" -> its name when it is one
local HELPERS = { "^Credit$", "^Credit:", "[Kk]ill ?[Cc]redit", "Credit Marker$", " Trigger$", " Bunny$", "^%[DNT%]" }
local HELPERS_O = { " Trigger$", "[Ss]pell [Ff]ocus", "%(DND%)", "^%[DND%]" }
local function helperName(name, list)
  if type(name) ~= "string" then return nil end
  for _, p in ipairs(list) do if name:find(p) then return name end end
end
function D:Helper(key)
  if type(key) ~= "string" or not DB then return nil end
  local k, id = key:sub(1, 1), tonumber(key:sub(2))
  local rec = id and (k == "c" and DB.npc or k == "o" and DB.obj or nil)
  rec = rec and rec[id]
  return type(rec) == "table" and helperName(rec[1], k == "c" and HELPERS or HELPERS_O) or nil
end
-- a title without the helper's name before it (names: as the addon that sent it calls it, and as the data does)
function D:WithoutHelper(text, ...)
  if type(text) ~= "string" then return text end
  for k = 1, select("#", ...) do
    local n = select(k, ...)
    if type(n) == "string" and n ~= "" and text:sub(1, #n + 3) == n .. " - " and #text > #n + 3 then return text:sub(#n + 4) end
  end
  return text
end
function D:Faction(id) return DB.nfac and DB.nfac[id] end   -- "A", "H", "AH" or nil

local vec = CreateVector2D or function(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
local function getXY(v)
  if not v then return nil end
  if v.GetXY then return v:GetXY() end
  return v.x, v.y
end

-- uiMap + 0-1 position for a world point (the zone's own map when the game knows one)
function D:MapPos(pt)
  if pt.m ~= nil then return pt.m ~= false and pt.m or nil, pt.mx, pt.my end
  pt.m = false
  if not (C_Map and C_Map.GetMapPosFromWorldPos) then return end
  local ok, map, pos = pcall(C_Map.GetMapPosFromWorldPos, pt.i, vec(pt.x, pt.y))
  if not ok or not map then return end
  local mx, my = getXY(pos)
  if C_Map.GetMapInfoAtPosition and mx then
    local ok2, info = pcall(C_Map.GetMapInfoAtPosition, map, mx, my)
    if ok2 and info and info.mapID and info.mapID ~= map then
      local ok3, zm, zpos = pcall(C_Map.GetMapPosFromWorldPos, pt.i, vec(pt.x, pt.y), info.mapID)
      if ok3 and zm then map, mx, my = zm, getXY(zpos) end
    end
  end
  if mx then pt.m, pt.mx, pt.my = map, mx, my end
  return pt.m or nil, pt.mx, pt.my
end
-- 0-1 position of a world point on one particular map (nil when it isn't on it)
function D:OnMap(pt, mapID, loose)
  local m, x, y = D:MapPos(pt)
  if m == mapID then return x, y end
  if not (C_Map and C_Map.GetMapPosFromWorldPos) then return end
  local ok, m2, pos = pcall(C_Map.GetMapPosFromWorldPos, pt.i, vec(pt.x, pt.y), mapID)
  if ok and m2 == mapID and pos then
    local px, py = getXY(pos)
    local lo, hi = loose and -0.6 or 0, loose and 1.6 or 1
    if px and px >= lo and px <= hi and py >= lo and py <= hi then return px, py end
  end
end
function D:WorldPos(map, mx, my)
  if not (C_Map and C_Map.GetWorldPosFromMapPos) then return end
  local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, map, vec(mx, my))
  if not ok or not inst then return end
  local x, y = getXY(pos)
  return inst, x, y
end
-- the zone a point is in, by name ("Orgrimmar")
function D:ZoneName(pt)
  if pt.zone ~= nil then return pt.zone or nil end
  pt.zone = false
  local m = D:MapPos(pt)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  if info and info.name and info.name ~= "" then pt.zone = info.name end
  return pt.zone or nil
end

-- the zone a spot is in, by ForeverDB's own outlines (spf.ZoneCells: 66.7-yard cells, each column a run of "map count" pairs) -> map id
local cols = {}
function D:ZoneMap(pt)
  local z = DB and DB.spf and DB.spf.ZoneCells and DB.spf.ZoneCells[pt.i]
  if not (z and z.columns and z.i0 and z.j0) then return nil end
  local c, at = math.floor(pt.x * 3 / 200) - z.i0 + 1, math.floor(pt.y * 3 / 200) - z.j0
  local src = z.columns[c]
  if type(src) ~= "string" or at < 0 then return nil end
  local key = pt.i * 1000 + c
  local runs = cols[key]
  if not runs then
    runs = {}
    for m, n in src:gmatch("(%d+) (%d+)") do runs[#runs + 1] = { tonumber(m), tonumber(n) } end
    cols[key] = runs
  end
  for _, r in ipairs(runs) do
    if at < r[2] then return r[1] end
    at = at - r[2]
  end
end

function D:PlayerPos()
  local ok, x, y, _, inst = pcall(UnitPosition, "player")
  if ok and x and not I.Secret(x) then
    local pos = { i = inst, x = x, y = y }
    -- (under the ground - Undercity - the game shows its own map: that's the level you are on)
    local M = I.Mesh
    if M and M.UNDER and C_Map and C_Map.GetBestMapForUnit then
      local map = C_Map.GetBestMapForUnit("player")
      if map and M.UNDER[map] then pos.fz = M.UNDER[map] end
    end
    -- (the game's map isn't always the city's down there - in the Rogues' Quarter it showed Tirisfal Glades - so the
    -- zone's name decides too: "Undercity" = down below; any other name over the city = up on the ground)
    if not pos.fz and M and M.UnderArea then
      local umap = M.UnderArea(inst, x, y)
      if umap then
        local zt = GetRealZoneText and GetRealZoneText()
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(umap)
        if type(zt) == "string" and not I.Secret(zt) and info and info.name then
          if zt == info.name then pos.fz = M.UNDER[umap] else pos.top = true end
        end
      end
    end
    return pos
  end
  -- where UnitPosition isn't allowed (instances): the map position
  if C_Map and C_Map.GetBestMapForUnit then
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if pos then
      local mx, my = getXY(pos)
      local i, wx, wy = D:WorldPos(map, mx, my)
      if i then return { i = i, x = wx, y = wy, m = map, mx = mx, my = my } end
    end
  end
end

D.FAR = 1e9
function D.Dist(a, b)
  if not a or not b or a.i ~= b.i then return D.FAR end
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

-- the open world's instances (continents and WoW Forever's islands): spots inside dungeons aren't
-- places EverArrow sends you to
local world
function D:World()
  if world then return world end
  world = { [0] = true, [1] = true }
  local spf = DB and DB.spf or {}
  for _, l in pairs(spf.Landmasses or {}) do if l.map then world[l.map] = true end end
  for _, n in pairs(spf.TaxiNodes or {}) do if n.map then world[n.map] = true end end
  return world
end

-- every known spot of an npc ("c123") / object ("o123"): world coords first, else Forever map spots
local MAX_POINTS = 40
local pointCache = {}
function D:Points(key)
  local c = pointCache[key]
  if c then return c end
  c = {}
  local w = D:World()
  local spw = DB.spw and DB.spw[key]
  if spw then
    for _, g in ipairs(spw) do
      local inst = g[1]
      if w[inst] then
        for j = 2, #g - 1, 2 do
          if #c >= MAX_POINTS then break end
          c[#c + 1] = { i = inst, x = g[j], y = g[j + 1] }
        end
      end
    end
  end
  local spm = DB.spm and DB.spm[key]
  if spm and #c == 0 then
    for map, pts in pairs(spm) do
      for j = 1, #pts - 1, 2 do
        if #c >= MAX_POINTS then break end
        local mx, my = pts[j] / 1000, pts[j + 1] / 1000
        local inst, x, y = D:WorldPos(map, mx, my)
        if inst then c[#c + 1] = { i = inst, x = x, y = y, m = map, mx = mx, my = my } end
      end
    end
  end
  pointCache[key] = c
  return c
end
function D.Nearest(from, pts)
  local best, bd
  for _, p in ipairs(pts) do
    local d = D.Dist(from, p)
    if not bd or d < bd then best, bd = p, d end
  end
  return best, bd or D.FAR
end

-- WoW Forever's islands and Teldrassil: you can't walk on or off them (ForeverDB spf.Landmasses).
-- 0 = the mainland of that continent.
function D.Landmass(pt)
  if pt.land ~= nil then return pt.land end
  pt.land = 0
  for k, l in pairs((DB and DB.spf and DB.spf.Landmasses) or {}) do
    if l.map == pt.i and pt.x >= l.minX and pt.x <= l.maxX and pt.y >= l.minY and pt.y <= l.maxY then
      pt.land = k
      break
    end
  end
  return pt.land
end
function D.CanWalk(a, b)
  return a.i == b.i and D.Landmass(a) == D.Landmass(b)
end

-- ------------------------------------------------------------------ whose loot it is
-- (user 2026-12-24: "It is not moving when I loot mobs in rfc") Quick-loot addons (FasterLoot, EllesmereUI's Quick Loot) empty the window at
-- LOOT_READY: at LOOT_OPENED, if it comes at all, the game no longer says whose loot it was. So it's asked at the first moment there is, and
-- again as each slot is taken. I:Fire("IN_LOOT", guid) once for every body or chest in the window; "IN_LOOT_HIDDEN" when the game keeps it back.
do
  local had = {}
  local function ask(slot)
    if not GetLootSourceInfo then return end
    local g = { pcall(GetLootSourceInfo, slot) }
    if not g[1] then return end
    for k = 2, #g, 2 do                       -- (guid, how many, guid, how many ...: one slot of several bodies)
      local v = g[k]
      if I.Secret(v) then
        if not had.secret then had.secret = true; I:Fire("IN_LOOT_HIDDEN") end
      elseif type(v) == "string" and not had[v] then
        had[v] = true
        I:Fire("IN_LOOT", v)
      end
    end
  end
  local function all()
    local ok, n = pcall(GetNumLootItems or error)
    n = ok and not I.Secret(n) and tonumber(n) or 1
    for slot = 1, math.max(1, n) do ask(slot) end
  end
  I:On("LOOT_READY", all)
  I:On("LOOT_OPENED", function() all(); if next(had) == nil then I:Fire("IN_LOOT_NONE") end end)
  I:On("LOOT_CLOSED", function() wipe(had) end)
  if hooksecurefunc and LootSlot then hooksecurefunc("LootSlot", function(slot) if not I.Secret(slot) and type(slot) == "number" then ask(slot) end end) end
end
