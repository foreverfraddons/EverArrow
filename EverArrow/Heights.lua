-- EverArrow: where you stood, and how high, each time you interacted with something. User: "Record height
-- everytime you gather a location to better navigate to that node in the future, matter fact height and floor
-- of anything interacted with should be recorded and stored in the db for fact checking and navigation".
-- Gathering, looting, opening an object, talking to an NPC or an object (quest givers, vendors, trainers, flight
-- masters, the bank, a mailbox ...): the spot you stood on to reach it, your height there from the walking map
-- (only when it is sure of it), the game's map floor, the sub-zone and indoors / outdoors.
-- Kept in EverArrowCollect.hz[key] (key "c<npc id>" / "o<object id>") and handed to ForeverDB's collector with
-- the rest of EverArrow's data (Share.lua). Leading to that NPC / object again, the height picks its floor
-- (Providers.lua: a target's fz; Gather.lua: a node's spot).
--   hz[key] = { { i, x, y, z, s = where the height came from ("floor" / "lift"), m = uiMap, sub, ind = indoors,
--     n = times, t = last time }, ... }  (one entry per spot: within 3 yd and 2 yd of height)
local I = EverArrow
local D = I.Data
local H = {}
I.Heights = H

local MAXPER = 16                       -- spots kept for one NPC / object (the oldest go)
local function store()
  EverArrowCollect = type(EverArrowCollect) == "table" and EverArrowCollect or {}
  EverArrowCollect.hz = type(EverArrowCollect.hz) == "table" and EverArrowCollect.hz or {}
  return EverArrowCollect.hz
end
H.Store = store
local function r1(v) return math.floor(v * 10 + 0.5) / 10 end
local function clock() return time and time() or 0 end

-- the NPC / object a GUID names, as a key ("c123" / "o456"); nil for players, pets and the like
function H.KeyOf(guid)
  local kind, id = I.ParseGUID(guid)
  if not id then return nil end
  if kind == "Creature" or kind == "Vehicle" then return "c" .. id end
  if kind == "GameObject" then return "o" .. id end
end

-- a height kept for `key` that can't be: on the hidden terrain under a city (NavMesh FakeHeight), or not one of the heights it stands at there
-- (ForeverDB spwz: its spawns within 10 yd, all more than 6 yd off). User 2026-12-24: the auctioneers of Orgrimmar were kept at -3, they
-- stand at 20: led out of the city's gate to get under it. -> the right height (or nil: not known), true when it was wrong
function H.Right(key, i, x, y, z)
  if type(z) ~= "number" then return z, false end
  local near, nd
  for _, s in ipairs(D.db and D.db.spwz and D.db.spwz[key] or {}) do
    if s[1] == i then
      for j = 2, #s - 2, 3 do
        if (s[j] - x) ^ 2 + (s[j + 1] - y) ^ 2 <= 100 then
          local d = math.abs(s[j + 2] - z)
          if not nd or d < nd then near, nd = s[j + 2], d end
        end
      end
    end
  end
  if nd and nd <= 6 then return z, false end
  if near then return near, true end
  local Mh = I.Mesh
  if Mh and Mh.FakeHeight and Mh.FakeHeight(i, x, y, z) then return nil, true end
  return z, false
end
-- (once with each walking map: the ones already kept)
function H.Clean()
  local n = 0
  for key, list in pairs(store()) do
    if type(list) == "table" then
      for k = #list, 1, -1 do
        local e = list[k]
        if type(e) == "table" and type(e.x) == "number" and type(e.y) == "number" and select(2, H.Right(key, e.i, e.x, e.y, e.z)) then table.remove(list, k); n = n + 1 end
      end
    end
  end
  return n
end
I:On("PLAYER_ENTERING_WORLD", function()
  I.After(8, function()
    -- (only with the walking map of the continents loaded already: in a dungeon it isn't, and it is big)
    local nav = _G.ForeverDBNav
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local okV, ver = pcall(function() return get("ForeverDB_Nav", "Version") end)
    ver = okV and type(ver) == "string" and ver or 1
    if I.db.heightsClean == ver or I.InCombat() or not (D.db and D.db.spwz) or not (type(nav) == "table" and nav[0] and nav[1]) then return end
    local first = I.db.heightsClean == nil
    I.db.heightsClean = ver
    pcall(H.Clean)
    if not first then return end
    -- (and what was noted about floors by the area's name: made with the hidden terrain among them; made anew as you walk)
    I.db.floorHints, I.db.floorHintsN = nil, nil
  end)
end)

local recent = {}                       -- key -> time: the same thing again within a few seconds is one record
-- record where you stand now as where `key` is reached from. -> true, or false and why not
function H.Record(key, why)
  if type(key) ~= "string" then return false, "nothing to record" end
  if I.OnTaxi() then return false, "on a flight" end
  local here = D:PlayerPos()
  if not here then return false, "no position" end
  local t = GetTime and GetTime() or 0
  if recent[key] and t - recent[key] < 5 then return false, "just recorded" end
  local N = I.Nav
  local z, src
  if N and N.HeightNow then
    local ok, a, b = pcall(N.HeightNow, here)
    if ok then z, src = a, b end
  end
  if not z then return false, "height not known here (" .. tostring(src) .. ")" end
  -- (only standing on a floor: in the air - falling, a jump - or on a moving lift car it isn't the spot's height)
  if src ~= "floor" then return false, "not on a floor (" .. tostring(src) .. ")" end
  -- (not where it stands: the floor you're followed on is the wrong one. Not kept, and you're put on the right one)
  local right, wrong = H.Right(key, here.i, here.x, here.y, z)
  if wrong then
    if right and N.PutOnFloor then N.PutOnFloor(here, right) end
    return false, "the wrong floor"
  end
  recent[key] = t
  local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local sub = GetSubZoneText and GetSubZoneText() or nil
  if sub == "" or I.Secret(sub) then sub = nil end
  local ind = IsIndoors and IsIndoors() and true or nil
  local all = store()
  local list = all[key]
  if type(list) ~= "table" then list = {}; all[key] = list end
  for _, e in ipairs(list) do
    if e.i == here.i and math.abs(e.x - here.x) < 3 and math.abs(e.y - here.y) < 3 and math.abs(e.z - z) < 2 then
      -- the same spot again: the height averaged in, counted
      local n = (e.n or 1)
      e.z = r1((e.z * n + z) / (n + 1))
      e.n, e.t = n + 1, clock()
      e.m, e.sub, e.ind, e.s = m or e.m, sub or e.sub, ind, src or e.s
      I:Fire("IN_HEIGHT", key, e, why)
      return true
    end
  end
  local e = { i = here.i, x = r1(here.x), y = r1(here.y), z = r1(z), s = src, m = m, sub = sub, ind = ind, n = 1, t = clock() }
  list[#list + 1] = e
  if #list > MAXPER then
    local old, oi
    for k, x in ipairs(list) do if not old or (x.t or 0) < old then old, oi = x.t or 0, k end end
    table.remove(list, oi)
  end
  I:Fire("IN_HEIGHT", key, e, why)
  return true
end

-- the height `key` was reached at near pt (within r yd, default 8): the spot seen most often wins. Your own
-- records first; else what ForeverDB ships from everyone's (D.db.ihz[key] = { { i, x, y, z, n }, ... } - asked
-- of the ForeverDB chat, R in requests-forever-db.md)
local function shipped(key)
  local t = D.db and D.db.ihz and D.db.ihz[key]
  if type(t) ~= "table" then return nil end
  local out = {}
  for _, e in ipairs(t) do
    if type(e) == "table" and e[1] then out[#out + 1] = { i = e[1], x = e[2], y = e[3], z = e[4], n = e[5] or 1 } end
  end
  return out
end
function H.At(key, pt, r)
  if not key or not pt then return nil end
  local z, e = H.AtIn(store()[key], pt, r)
  if not z then z, e = H.AtIn(shipped(key), pt, r) end
  if not z then return nil end
  return (H.Right(key, pt.i, pt.x, pt.y, z)), e
end
function H.AtIn(list, pt, r)
  if type(list) ~= "table" or not pt then return nil end
  r = r or 8
  local best
  for _, e in ipairs(list) do
    if e.i == pt.i and math.abs(e.x - pt.x) <= r and math.abs(e.y - pt.y) <= r then
      local d = math.sqrt((e.x - pt.x) ^ 2 + (e.y - pt.y) ^ 2)
      if d <= r and (not best or (e.n or 1) > (best.n or 1) or ((e.n or 1) == (best.n or 1) and d < best.d)) then
        best = { z = e.z, n = e.n or 1, d = d, e = e }
      end
    end
  end
  return best and best.z, best and best.e
end

-- ------------------------------------------------------------------ the moments something is interacted with
local function recordUnit(unit, why)
  local g = UnitGUID and UnitGUID(unit)
  if type(g) ~= "string" or I.Secret(g) then return end
  local key = H.KeyOf(g)
  if key then H.Record(key, why) end
end
-- talking to an NPC or an object: the game's "npc" unit is what you're talking to
for _, ev in ipairs({ "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "MERCHANT_SHOW",
    "TRAINER_SHOW", "TAXIMAP_OPENED", "BANKFRAME_OPENED", "MAIL_SHOW", "AUCTION_HOUSE_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" }) do
  I:On(ev, function() recordUnit("npc", ev) end)
end
-- looting: every object the loot came from (a herb, a vein, a chest). Not corpses - where a mob died after you
-- pulled it says nothing about where it lives, and every one would fill the saved data - and not fishing (you
-- stand 20 yd from the bobber / pool).
local BOBBER = { [35591] = true }
I:On("IN_LOOT", function(g)
  if IsFishingLoot and IsFishingLoot() then return end
  local kind, id = I.ParseGUID(g)
  if kind == "GameObject" and id and not BOBBER[id] then H.Record("o" .. id, "loot") end
end)
-- a cast that used an object (opening it, a quest object with no loot window): the object the game picked for
-- you (Highlights' soft target), else your target. Only casts that aren't your own spells (objects cast
-- "Opening" and the like; your Fireball next to a herb is not using the herb - gathering is seen by its loot),
-- and not in a fight.
I:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" or I.InCombat() then return end
  if IsPlayerSpell and type(spell) == "number" then
    local okS, mine = pcall(IsPlayerSpell, spell)
    if okS and mine == true then return end
  end
  local G = I.Glow
  local u = G and G.Find and G.Find() and G.Unit and G.Unit() or nil
  for _, tok in ipairs({ u or "softinteract", "target" }) do
    local g = UnitGUID and UnitGUID(tok)
    if type(g) == "string" and not I.Secret(g) then
      local kind = I.ParseGUID(g)
      if kind == "GameObject" then
        local okR, inR = pcall(UnitIsInInteractRange or function() return true end, tok)
        if okR and inR ~= false then H.Record(H.KeyOf(g), "used") end
        return
      end
    end
  end
end)

I:Command("heights", "the heights recorded where you interacted with NPCs and objects (/everarrow heights here: the ones around you)", function(arg)
  local all = store()
  local keys, spots = 0, 0
  for _, l in pairs(all) do keys = keys + 1; spots = spots + #l end
  I:Print(("heights recorded: %d spots for %d NPCs and objects."):format(spots, keys))
  if tostring(arg or ""):lower() == "here" then
    local here = D:PlayerPos()
    if not here then return end
    for k, l in pairs(all) do
      for _, e in ipairs(l) do
        if e.i == here.i and math.abs(e.x - here.x) < 60 and math.abs(e.y - here.y) < 60 then
          I:Print(("  %s at %.0f, %.0f - height %.1f (%s, %dx)%s"):format(k, e.x, e.y, e.z, tostring(e.s), e.n or 1, e.sub and (" " .. e.sub) or ""))
        end
      end
    end
  end
  local z, why
  if I.Nav and I.Nav.HeightNow then z, why = I.Nav.HeightNow() end
  I:Print("your height now: " .. (z and ("%.1f (%s)"):format(z, tostring(why)) or ("not known (" .. tostring(why) .. ")")))
end)
