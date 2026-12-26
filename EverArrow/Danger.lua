-- EverArrow: a word of warning before the other side's towns and zones far above your level (audit 2026-12-26; only a warning, the way stays).
-- TOWNS: { side, map, x, y, half its width, half its height, area id (its name in your language) } - from ForeverDB's town areas, the side by
-- who lives there (people of one side only, four times as many as of the other); the starting villages and cities by the people in them.
local I = EverArrow
local D, L = I.Data, I.L
local TK = I.Track
local X = {}
I.Danger = X
X.TOWNS = {
  { "A", 0, -10633, -1200, 233, 167, 42 },
  { "H", 0, -10467, -3283, 167, 117, 75 },
  { "A", 0, -10583, 1100, 150, 167, 108 },
  { "H", 0, -12400, 183, 100, 150, 117 },
  { "A", 0, -5400, -3033, 167, 133, 144 },
  { "A", 0, -3717, -800, 217, 200, 150 },
  { "H", 0, 1650, 233, 350, 300, 153 },
  { "H", 0, 517, 1600, 117, 100, 228 },
  { "A", 0, -833, -533, 200, 167, 271 },
  { "H", 0, -50, -917, 183, 183, 272 },
  { "A", 0, -1283, -2550, 150, 183, 320 },
  { "H", 0, -950, -3567, 250, 133, 321 },
  { "H", 0, -6650, -2217, 117, 117, 340 },
  { "A", 0, 300, -2083, 133, 217, 348 },
  { "H", 1, -2367, -1950, 133, 150, 378 },
  { "H", 1, -433, -2633, 133, 133, 380 },
  { "A", 1, 2700, -417, 333, 317, 415 },
  { "H", 1, 2200, -2483, 233, 150, 431 },
  { "A", 1, 6467, 500, 167, 167, 442 },
  { "H", 1, 950, 933, 183, 200, 460 },
  { "A", 1, 2500, 1583, 433, 550, 467 },
  { "H", 1, -5483, -2417, 183, 150, 484 },
  { "A", 1, -4517, -767, 83, 33, 489 },
  { "H", 1, -3100, -2833, 133, 167, 496 },
  { "A", 1, -3850, -4550, 317, 317, 513 },
  { "A", 1, -6167, -1150, 133, 150, 541 },
  { "A", 1, 150, 1250, 217, 183, 608 },
  { "A", 1, 8650, 967, 250, 133, 702 },
  { "H", 1, -4417, 200, 150, 200, 1099 },
  { "A", 1, -4417, 3233, 250, 233, 1116 },
  { "H", 1, 3683, -4400, 183, 133, 1237 },
  { "A", 0, -11000, -3333, 167, 300, 1438 },
  { "H", 1, 5117, -367, 117, 67, 1997 },
  { "A", 1, 6233, -1967, 233, 233, 1998 },
  { "H", 1, -1633, 3133, 167, 167, 2408 },
  { "A", 0, -8333, -2767, 133, 133, 2418 },
  { "H", 1, 3350, 1017, 83, 83, 2897 },
  { "A", 1, 2700, -3867, 67, 67, 3137 },
  { "A", 0, 933, -1467, 67, 100, 3197 },
  { "H", 0, -583, -4600, 117, 167, 3317 },
  { "A", 0, -9183, -4967, 217, 233, 16724 },
  { "H", 0, -7950, -4750, 83, 117, 16743 },
  { "A", 0, -9460, 30, 85, 105, 87 },
  { "A", 0, -5600, -525, 150, 110, 131 },
  { "H", 1, 310, -4720, 95, 135, 362 },
  { "H", 1, -2330, -385, 105, 150, 222 },
  { "H", 0, 2210, 315, 105, 85, 159 },
  { "A", 1, 9800, 955, 105, 80, 186 },
  { "H", 1, -805, -4920, 55, 45, 367 },
  { "A", 0, -8720, 715, 335, 400, 1519 },
  { "A", 0, -4835, -1050, 230, 245, 1537 },
  { "A", 1, 9900, 2385, 290, 230, 1657 },
  { "H", 1, 1755, -4455, 305, 345, 1637 },
  { "H", 1, -1100, 95, 375, 330, 1638 },
  { "H", 0, 1680, 245, 390, 190, 1497 },
}
local AHEAD, ROOM, OVER = 450, 40, 4               -- yards ahead on the way; round a town; levels above you
local NAMES = { A = "Alliance", H = "Horde" }
local function townName(t)
  local ok, n = pcall(C_Map and C_Map.GetAreaInfo or error, t[7])
  return ok and type(n) == "string" and n ~= "" and not I.Secret(n) and n or L["A town"]
end
local function townAt(i, x, y, mine)
  for _, t in ipairs(X.TOWNS) do
    if t[1] ~= mine and t[2] == i and math.abs(x - t[3]) <= t[5] + ROOM and math.abs(y - t[4]) <= t[6] + ROOM then return t end
  end
end
X.TownAt = townAt
-- the zone's levels at a spot -> low, high, map id
function X.Zone(pt)
  local z = D.db and D.db.spf and D.db.spf.Zones
  if not z then return nil end
  local map = D:ZoneMap(pt)
  local e = map and z[map]
  if type(e) == "table" and type(e.low) == "number" then return e.low, e.high, map end
end
local function mapName(map)
  local ok, info = pcall(C_Map and C_Map.GetMapInfo or error, map)
  if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
  return D.db and D.db.spf and D.db.spf.ZoneNames and D.db.spf.ZoneNames[map] or "?"
end
-- what comes on the way from here: "town", town, yards | "zone", { name, low, high }, yards | nil
function X.Ahead(here, way)
  local me = I.player and I.player.faction
  if me ~= "A" and me ~= "H" then return nil end
  if townAt(here.i, here.x, here.y, me) then return nil end       -- (you're in it: you know)
  local _, _, inMap = X.Zone(here)
  local gone, px, py = 0, here.x, here.y
  local zone, zd
  for _, p in ipairs(way) do
    if p.x and p.y and (p.i or here.i) == here.i then
      local d = math.sqrt((p.x - px) ^ 2 + (p.y - py) ^ 2)
      local n = math.max(1, math.ceil(d / 25))
      for k = 1, n do
        local x, y = px + (p.x - px) * k / n, py + (p.y - py) * k / n
        local at = gone + d * k / n
        if at > AHEAD then return zone and "zone" or nil, zone, zd end
        local t = townAt(here.i, x, y, me)
        if t then return "town", t, at end
        if not zone then
          local low, high, map = X.Zone({ i = here.i, x = x, y = y })
          if low and map ~= inMap and low >= I.player.level + OVER then zone, zd = { mapName(map), low, high }, at end
        end
      end
      gone, px, py = gone + d, p.x, p.y
    end
  end
  return zone and "zone" or nil, zone, zd
end
local said, now = {}, nil
function X.Text(kind, w, d)
  if kind == "town" then return L("Careful: %s ahead, a town of the %s (%s)", townName(w), L[NAMES[w[1]]], I.Yards(d)) end
  if kind == "zone" then return L("Careful: %s ahead is level %d to %d", w[1], w[2], w[3]) end
end
-- (Panel.lua, HeadsUp.lua: the line to show now, or nil)
function X.Line() return now end
function X.Look()
  now = nil
  if not (I.ready and I.db and I.db.danger ~= false and TK:Current()) or I.OnTaxi() then return end
  local okI, inside = pcall(IsInInstance or error)
  if okI and inside then return end
  local okG, ghost = pcall(UnitIsGhost or error, "player")
  if okG and not I.Secret(ghost) and ghost then return end
  local here = D:PlayerPos()
  if not here then return end
  local way = TK:Path(here)
  if type(way) ~= "table" or way.pending then return end
  local kind, w, d = X.Ahead(here, way)
  if not kind then return end
  now = X.Text(kind, w, d)
  -- (in the chat once for each place, again after 20 minutes)
  local key = kind == "town" and w[7] or w[1]
  local t = GetTime()
  if not said[key] or t - said[key] > 1200 then said[key] = t; I:Print(now .. ".") end
end
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(2, function() pcall(X.Look) end) end
end)
