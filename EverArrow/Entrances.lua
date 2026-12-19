-- EverArrow: where each instance's entrance is in the open world - the spot a ghost returns through (user
-- 2026-12-19: "Workout dungeon entrances for death runs"). Died inside a dungeon and released: the arrow leads you
-- back to its door (Providers.lua, your corpse); a ghost reaching it comes back to life inside.
-- From OpenMap's Places data (Questicus Maps: WorldMap/Data/Forever/Places.lua, generated from the game's tables,
-- build 1.60.1.70245) - MIT, Copyright (c) 2026 OpenMap contributors: LICENSE-OpenMap.txt. Entrances close together
-- share one spot (Blackrock Mountain, Scarlet Monastery's wings, Dire Maul's).
--   [instance map id] = { name = ..., { continent, x, y } | { map = uiMapID, mx = 0-1, my = 0-1 }, ... }
local I = EverArrow
I.ENTRANCES = {
  [33] = { name = "Shadowfang Keep", { 0, -231.0, 1571.6 } },
  [34] = { name = "Stormwind Stockade", { 0, -8762.4, 848.0 } },
  [36] = { name = "Deadmines", { 0, -11207.8, 1681.2 } },
  [43] = { name = "Wailing Caverns", { 1, -751.1, -2209.2 } },
  [47] = { name = "Razorfen Kraul", { 1, -4459.4, -1660.2 } },
  [48] = { name = "Blackfathom Deeps", { 1, 4249.1, 748.4 } },
  [70] = { name = "Uldaman", { 0, -6060.2, -2955.0 } },
  [90] = { name = "Gnomeregan", { 0, -5162.7, 931.6 } },
  [109] = { name = "Sunken Temple", { 0, -10170.1, -3996.0 } },
  [129] = { name = "Razorfen Downs", { 1, -4662.9, -2535.9 } },
  [189] = { name = "Scarlet Monastery", { 0, 2892.2, -811.3 } },
  [209] = { name = "Zul'Farrak", { 1, -6790.6, -2891.3 } },
  [229] = { name = "Blackrock Spire", { 0, -7522.5, -1233.0 } },
  [230] = { name = "Blackrock Depths", { 0, -7178.1, -928.6 } },
  [249] = { name = "Onyxia's Lair", { 1, -4753.3, -3752.4 } },
  [289] = { name = "Scholomance", { 0, 1274.8, -2552.6 } },
  [309] = { name = "Zul'Gurub", { 0, -11916.1, -1224.6 } },
  [329] = { name = "Stratholme", { 0, 3392.3, -3378.5 } },
  [349] = { name = "Maraudon", { 1, -1432.7, 2925.0 } },
  [389] = { name = "Ragefire Chasm", { 1, 1816.8, -4423.4 } },
  [409] = { name = "Molten Core", { 0, -7522.5, -1233.0 } },
  [429] = { name = "Dire Maul", { 1, -3908.0, 1130.0 } },
  [469] = { name = "Blackwing Lair", { 0, -7522.5, -1233.0 } },
  [509] = { name = "Ruins of Ahn'Qiraj", { 1, -8114.5, 1526.4 } },
  [531] = { name = "Ahn'Qiraj Temple", { 1, -8114.5, 1526.4 } },
  [2959] = { name = "City of Dalaran", { map = 1416, mx = 0.085, my = 0.593 } },
  [2970] = { name = "The Drowned City", { map = 1434, mx = 0.213, my = 0.278 } },
  [2974] = { name = "Blackmaw Hold", { map = 1447, mx = 0.386, my = 0.332 } },
  [2981] = { name = "Hyjal Summit", { map = 2482, mx = 0.898, my = 0.327 } },
  [2994] = { name = "Alcaz Prison", { map = 1445, mx = 0.753, my = 0.141 } },
  [2998] = { name = "Excavation Site: Wetlands", { map = 1437, mx = 0.478, my = 0.562 } },
  [2999] = { name = "Ruins of Lordaeron", { map = 1458, mx = 0.725, my = 0.114 } },
  [3001] = { name = "Shaper's Terrace", { map = 1449, mx = 0.481, my = 0.061 } },
  [3039] = { name = "Krol'dok Stronghold", { map = 2548, mx = 0.375, my = 0.373 } },
  [3052] = { name = "The Barrow Deeps", { map = 2482, mx = 0.689, my = 0.625 }, { map = 1452, mx = 0.498, my = 0.472 } },
  [3065] = { name = "The Hall of Thanes", { map = 1455, mx = 0.277, my = 0.479 } },
  [369] = { name = "Deeprun Tram", { 0, -8349.2, 517.3 } },
}

-- the entrance of an instance nearest you (world: { i, x, y, name }), nil when not known
function I.Entrance(inst, here)
  local e = I.ENTRANCES[tonumber(inst) or -1]
  if not e then return nil end
  local best, bd
  for _, s in ipairs(e) do
    local p
    if s.map then
      local i, x, y = I.Data:WorldPos(s.map, s.mx, s.my)
      if i then p = { i = i, x = x, y = y } end
    else
      p = { i = s[1], x = s[2], y = s[3] }
    end
    if p then
      local d = (here and here.i == p.i) and ((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2) or math.huge
      if not best or d < bd then best, bd = p, d end
    end
  end
  if best then best.name = e.name end
  return best
end
