-- EverArrow: where each instance's entrance is in the open world - the spot a ghost returns through (user
-- 2026-12-19: "Workout dungeon entrances for death runs"). Died inside a dungeon and released: the arrow leads you
-- back to its door (Providers.lua, your corpse); a ghost reaching it comes back to life inside.
-- From OpenMap's Places data (Questicus Maps: WorldMap/Data/Forever/Places.lua, generated from the game's tables,
-- build 1.60.1.70245) - MIT, Copyright (c) 2026 OpenMap contributors: LICENSE-OpenMap.txt. Entrances close together
-- share one spot (Blackrock Mountain, Scarlet Monastery's wings, Dire Maul's).
--   (a fourth number: the height of the walking map's floor at the portal - the floor nearest the portal's trigger in the game's AreaTrigger
--   table, 1.60.1.71619. The floor's, not the trigger's: a way's end more than 4 yd off its floor is never "there". Many portals lie under open
--   ground, and without it the way led onto the hill above. Left out where the map has one floor there anyway (Maraudon's, Dire Maul's and
--   Ahn'Qiraj's shared spots, Onyxia's Lair, Zul'Gurub) and at Ragefire Chasm)
--   [instance map id] = { name = ..., { continent, x, y, z } | { map = uiMapID, mx = 0-1, my = 0-1 }, ... }
local I = EverArrow
I.ENTRANCES = {
  [33] = { name = "Shadowfang Keep", { 0, -231.0, 1571.6, 77.0 } },
  [34] = { name = "Stormwind Stockade", { 0, -8762.4, 848.0, 86.7 } },
  [36] = { name = "Deadmines", { 0, -11207.8, 1681.2, 24.5 } },
  [43] = { name = "Wailing Caverns", { 1, -751.1, -2209.2, 17.3 } },
  [47] = { name = "Razorfen Kraul", { 1, -4459.4, -1660.2, 83.5 } },
  [48] = { name = "Blackfathom Deeps", { 1, 4249.1, 748.4, -24.3 } },
  [70] = { name = "Uldaman", { 0, -6060.2, -2955.0, 210.0 } },
  [90] = { name = "Gnomeregan", { 0, -5162.7, 931.6, 257.0 } },
  [109] = { name = "Sunken Temple", { 0, -10170.1, -3996.0, -112.9 } },
  [129] = { name = "Razorfen Downs", { 1, -4662.9, -2535.9, 82.9 } },
  [189] = { name = "Scarlet Monastery", { 0, 2892.2, -811.3, 161.0 } },
  [209] = { name = "Zul'Farrak", { 1, -6790.6, -2891.3, 9.0 } },
  [229] = { name = "Blackrock Spire", { 0, -7522.5, -1233.0, 286.0 } },
  [230] = { name = "Blackrock Depths", { 0, -7178.1, -928.6, 166.0 } },
  [249] = { name = "Onyxia's Lair", { 1, -4753.3, -3752.4 } },
  [289] = { name = "Scholomance", { 0, 1274.8, -2552.6, 90.3 } },
  [309] = { name = "Zul'Gurub", { 0, -11916.1, -1224.6 } },
  [329] = { name = "Stratholme", { 0, 3392.3, -3378.5, 143.3 } },
  [349] = { name = "Maraudon", { 1, -1432.7, 2925.0 } },
  [389] = { name = "Ragefire Chasm", { 1, 1816.8, -4423.4 } },
  [409] = { name = "Molten Core", { 0, -7522.5, -1233.0 } },
  [429] = { name = "Dire Maul", { 1, -3908.0, 1130.0 } },
  [469] = { name = "Blackwing Lair", { 0, -7522.5, -1233.0, 286.0 } },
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
  [369] = { name = "Deeprun Tram", { 0, -8349.2, 517.3, 87.5 } },
}

-- Dungeons with more than one door (user 2026-12-22: "Dungeons with multiple entrances should have multiple options
-- for routes. Same goes for when you die, should lead you to the correct entrance based on where you were when you
-- died"). Each door: where it stands in the world (the game's AreaTrigger table, classic era) and where it puts you
-- inside (`inx`, `iny`: the world database's areatrigger_teleport targets - AzerothCore's, GPL-2.0, as DG.ARRIVE).
--   [instance] = { { name, continent, x, y, z, inx, iny, inz, key }, ... }   key = the item that opens it, when it's locked
-- (x, y, z = the portal itself. Give z on with it: Lariss Pavilion's lies in a tunnel 40 yards under the grass, and
-- without the height the arrow led to the hill on top - user 2026-12-24 "this is not the diremaul east entrance")
I.DOORS = {
  [189] = { { "Graveyard", 0, 2924.4, -798.4, 161.6, 1688.99, 1053.48, 18.7 }, { "Cathedral", 0, 2925.2, -820.5, 161.6, 855.68, 1321.50, 18.7, 7146 },
            { "Armory", 0, 2878.0, -839.3, 163.0, 1610.83, -323.43, 18.7, 7146 }, { "Library", 0, 2859.7, -824.9, 162.1, 255.35, -209.09, 18.7 } },
  [70]  = { { "Main entrance", 0, -6053.7, -2954.6, 213.7, -226.80, 49.09, -46.0 }, { "Back door", 0, -6606.5, -3762.2, 266.9, -214.02, 383.61, -38.8 } },
  [90]  = { { "Front door", 0, -5161.3, 939.6, 258.3, -332.22, -2.28, -150.9 }, { "Train Depot (back door)", 0, -4858.3, 785.0, 241.1, -736.51, 2.71, -250.0, 6893 } },
  [329] = { { "Main gate (Scarlet side)", 0, 3392.5, -3379.3, 143.0, 3395.09, -3380.25, 142.7 }, { "Service entrance (Undead side)", 0, 3237.5, -4060.6, 112.0, 3593.15, -3646.56, 138.5, 12382 } },
  [349] = { { "Orange (Foulspore Cavern)", 1, -1484.1, 2617.6, 75.7, 1019.69, -458.31, -43.4 }, { "Purple (The Wicked Grotto)", 1, -1182.0, 2861.9, 85.3, 752.91, -616.53, -33.1 } },
  [429] = { { "East wing - courtyard", 1, -3730.5, 934.0, 161.0, 44.45, -154.82, -2.7 }, { "East wing - Eldreth Row", 1, -3981.6, 771.2, 161.0, -201.11, -328.66, -2.7 },
            { "East wing - Lariss Pavilion (back door)", 1, -4028.2, 124.0, 26.8, 9.31, -837.09, -32.5, 18249 }, { "West wing - south door", 1, -3837.8, 1250.2, 160.2, -62.97, 159.87, -3.5, 18249 },
            { "West wing - north door", 1, -3742.0, 1249.2, 160.2, 31.56, 159.45, -3.5, 18249 }, { "North wing", 1, -3520.6, 1068.7, 161.1, 255.25, -16.06, -2.6, 18249 } },
}
-- (Molten Core's own door - "The Molten Core Window Entrance", low in Blackrock Mountain - not Blackrock Spire's)
I.ENTRANCES[409] = { name = "Molten Core", { 0, -7510.9, -1035.9, 180.9 } }

-- Where to lead when a dungeon is asked for (EyeKneed, Questicus, a map pin, TomTom, a quest):
-- 1. Blackrock Mountain's dungeons at one of the mountain's own two gates: their portal inside. ForeverDB's zone list has all of them at the
--    gates (user 2026-12-29: "there is only one entrance but the upper one doesn't go to the actual entrance it goes to the door outside
--    blackrock mountain", "Black rock depths needs the same treatment, it is guiding me to the door outside not the actual entrance").
-- 2. A portal's own spot without its height: with it. Blackrock Depths' lies 107 yards under a hill, and the way led out of the mountain and
--    up there (user's picture the same day).
-- I.PortalPoint(pt, title, key) -> the spot to lead to (a new table), or nil: as it is
local SPIRE = I.ENTRANCES[229][1]
local GATES = { { -7368.8, -1099.4 }, { -7778.9, -1127.8 } }
-- (Blackwing Lair: the game's trigger 3847 and ForeverDB's entrance, where the game's map writes its name too)
local BWL = { 0, -7663.4, -1218.4, 287.8 }
local MOUNTAIN = { { "Blackrock Spire", SPIRE }, { "Blackrock Depths", I.ENTRANCES[230][1] }, { "Molten Core", I.ENTRANCES[409][1] }, { "Blackwing Lair", BWL } }
local portals
local function portalList()
  if portals then return portals end
  portals = { BWL }
  for _, e in pairs(I.ENTRANCES) do for _, s in ipairs(e) do if s[4] then portals[#portals + 1] = s end end end
  for _, L in pairs(I.DOORS) do for _, d in ipairs(L) do portals[#portals + 1] = { d[2], d[3], d[4], d[5] } end end
  return portals
end
function I.PortalPoint(pt, title, key)
  -- (a height given: the caller knows where it is)
  if type(pt) ~= "table" or not (pt.i and pt.x and pt.y) or pt.z or pt.fz then return nil end
  -- (somebody or something standing there isn't the portal)
  if type(key) == "string" and key:find("^[co]%d") then return nil end
  local function by(x, y, r) return (pt.x - x) ^ 2 + (pt.y - y) ^ 2 <= r * r end
  local to
  if pt.i == 0 and type(title) == "string" and (by(GATES[1][1], GATES[1][2], 60) or by(GATES[2][1], GATES[2][2], 60)) then
    for _, m in ipairs(MOUNTAIN) do if title:find(m[1], 1, true) then to = m[2] break end end
  end
  if not to then
    if pt.i == SPIRE[1] and by(SPIRE[2], SPIRE[3], 15) then to = SPIRE
    else
      local bd
      for _, s in ipairs(portalList()) do
        local d = s[1] == pt.i and (pt.x - s[2]) ^ 2 + (pt.y - s[3]) ^ 2
        if d and d <= 16 and (not bd or d < bd) then to, bd = s, d end
      end
    end
  end
  if not to then return nil end
  local p = {}
  for k, v in pairs(pt) do p[k] = v end
  p.x, p.y, p.z, p.fz, p.m, p.mx, p.my = to[2], to[3], to[4], to[4], nil, nil, nil
  return p
end

-- a locked door you have no key for? (the key ring counts; a rogue can pick these)
function I.DoorLocked(d)
  if not (d and d.key) then return false end
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f or error, d.key)
  return not (ok and type(n) == "number" and n > 0)
end

-- the part of the dungeon a door belongs to: doors of one part lead to the same rooms
function I.DoorWing(inst, d)
  if inst == 189 then return d.name end                    -- Scarlet Monastery: four dungeons of their own
  return d.name:match("^(%a+ wing)") or "all"
end

-- an instance's doors: { { name, i, x, y, z, inx, iny }, ... } (one door: its single spot), nil when not known
function I.Doors(inst)
  inst = tonumber(inst) or -1
  local d = I.DOORS[inst]
  if d then
    local out = {}
    for k, v in ipairs(d) do out[k] = { name = v[1], i = v[2], x = v[3], y = v[4], z = v[5], inx = v[6], iny = v[7], inz = v[8], key = v[9], door = k } end
    return out
  end
  local e = I.ENTRANCES[inst]
  if not e then return nil end
  local out = {}
  for _, s in ipairs(e) do
    local p
    if s.map then
      local i, x, y = I.Data:WorldPos(s.map, s.mx, s.my)
      if i then p = { i = i, x = x, y = y } end
    else
      p = { i = s[1], x = s[2], y = s[3], z = s[4] }
    end
    if p then p.name = e.name; out[#out + 1] = p end
  end
  return #out > 0 and out or nil
end

-- the door you came in through, per instance: the one nearest the last spot you stood on outside (kept a day)
local lastOut
local function rememberDoor()
  local okI, inside = pcall(IsInInstance)
  if not (okI and inside) then
    local ok, p = pcall(I.Data.PlayerPos, I.Data)
    if ok and p and p.i then lastOut = { i = p.i, x = p.x, y = p.y } end
    return
  end
  if not (lastOut and I.Dungeon and I.Dungeon.Inst) then return end
  local okD, inst = pcall(I.Dungeon.Inst)
  local d = okD and inst and I.DOORS[inst]
  if d and I.char then
    local best, bd
    for k, v in ipairs(d) do
      if v[2] == lastOut.i then
        local dd = (v[3] - lastOut.x) ^ 2 + (v[4] - lastOut.y) ^ 2
        if not bd or dd < bd then best, bd = k, dd end
      end
    end
    I.char.doors = I.char.doors or {}
    -- (summoned in from far away: no door - an older one isn't kept)
    I.char.doors[inst] = (best and bd < 300 * 300) and { door = best, t = time and time() or 0 } or nil
  end
  lastOut = nil
end
I.RememberDoor = rememberDoor
local dacc = 0
local dframe = CreateFrame("Frame")
dframe:SetScript("OnUpdate", function(_, el)
  dacc = dacc + el
  if dacc < 1 then return end
  dacc = 0
  rememberDoor()
end)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do I:On(ev, rememberDoor) end
function I.CameInBy(inst)
  local c = I.char and I.char.doors and I.char.doors[tonumber(inst) or -1]
  if c and (time and time() or 0) - (c.t or 0) < 86400 then return c.door end
end

-- the entrance of an instance to go back to (world: { i, x, y, name }), nil when not known. `inside` (where you
-- were inside, instance coords): the door that puts you nearest it - the wing you were in; else the door you came
-- in through; else the one nearest you (`here`).
function I.Entrance(inst, here, inside)
  local doors = I.Doors(inst)
  if not doors then return nil end
  local e = I.ENTRANCES[tonumber(inst) or -1]
  local base = (e and e.name) or ""
  local best
  -- (still at "came in at the door": that spot is a guess of Dungeon.lua's when there are more doors - the door you
  -- did come in by knows better)
  local came = #doors > 1 and I.CameInBy(inst)
  if came and inside and inside.why == "came in at the door" then inside = nil end
  if #doors > 1 and inside and inside.x and inside.y then
    local bd
    for _, p in ipairs(doors) do
      if p.inx then
        local d = (p.inx - inside.x) ^ 2 + (p.iny - inside.y) ^ 2
        if not bd or d < bd then best, bd = p, d end
      end
    end
    -- (a locked one you can't open, and not the one you came in by: another door of the same wing, if there is one)
    if best and best.door ~= came and I.DoorLocked(best) then
      local w, alt, ad = I.DoorWing(inst, best)
      for _, p in ipairs(doors) do
        if p.inx and I.DoorWing(inst, p) == w and not I.DoorLocked(p) then
          local d = (p.inx - inside.x) ^ 2 + (p.iny - inside.y) ^ 2
          if not ad or d < ad then alt, ad = p, d end
        end
      end
      -- (every door of the wing locked: the one you did come in by, when it's this wing's)
      local cd = came and doors[came]
      best = (cd and I.DoorWing(inst, cd) == w and cd) or alt or best
    end
  end
  if not best and came then best = doors[came] end
  if not best then
    local bd
    for _, p in ipairs(doors) do
      local d = (here and here.i == p.i) and ((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2) or math.huge
      if d < math.huge and I.DoorLocked(p) then d = d + 1e8 end
      if not best or d < bd then best, bd = p, d end
    end
  end
  if not best then return nil end
  local out = { i = best.i, x = best.x, y = best.y, z = best.z }
  out.name = (#doors > 1 and base ~= "") and (base .. " - " .. best.name) or (base ~= "" and base or best.name)
  return out
end
