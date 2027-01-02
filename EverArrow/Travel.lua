-- EverArrow travel: the fastest way from where you are to a target, all of it from ForeverDB:
--   flight masters and flight times (spf.TaxiNodes / TaxiPaths, the client's taxi table),
--   boats, zeppelins and the Deeprun Tram with their real timetables (spf.Routes + spf.Docks),
--   portals and passages (spf.Portals), class teleports (spf.Teleports), your hearthstone,
--   and real walking distances (zone borders and spf.Walks, Borders.lua).
-- The flight masters you know are read whenever a flight map opens (this character, EverArrow's own list).
-- TR:Route(here, target) -> { steps = { {type, text, to, ...}, ... }, t = seconds }
local I = EverArrow
local D, L = I.Data, I.L
local TR = {}
I.Travel = TR

local nodes, byId, byName, paths
local masters                    -- points of every flight master npc
local BOARD = 20                 -- talking to the flight master, taking off
local LOAD = 15                  -- a loading screen
local HS_ITEM, HS_SPELL = 6948, 8690
TR.HS_ITEM = HS_ITEM

local MASTER_SUBS = { ["wind rider master"] = true, ["gryphon master"] = true, ["hippogryph master"] = true,
  ["bat handler"] = true, ["flight master"] = true, ["wargryphon master"] = true, ["dragonhawk master"] = true, ["flight mistress"] = true }
-- (on the client's flight map, but nobody flies there: the towers of the Eastern Plaguelands; Nighthaven's fly druids alone)
local NO_NODE = { [84] = true, [85] = true, [86] = true, [87] = true }
local DRUIDS = { [62] = true, [63] = true }

local function load()
  if nodes then return nodes end
  nodes, byId, byName, paths, masters = {}, {}, {}, {}, {}
  if not D:Load() then return nodes end
  local db = D.db
  local spf = db.spf or {}
  local function add(id, name, inst, x, y, faction)
    if not (id and name and inst and x and y) or NO_NODE[id] then return end
    if DRUIDS[id] then
      local ok, _, class = pcall(UnitClass or error, "player")
      if ok and type(class) == "string" and class ~= "DRUID" then return end
    end
    local low = name:lower()
    if low:find("^zz") or low:find("test") or low:find("programmer") or low:find("%[dnt%]") or low:find("generic") then return end
    local n = byId[id]
    if not n then
      n = { id = id, name = name, i = inst, x = x, y = y, key = "taxi" .. id }
      byId[id] = n
      nodes[#nodes + 1] = n
      byName[low] = n
      local short = name:match("^(.-),")
      if short then byName[short:lower()] = byName[short:lower()] or n end
    end
    if faction and faction ~= "" and faction ~= "?" then n.faction = faction end
  end
  for id, t in pairs(spf.TaxiNodes or {}) do add(tonumber(id), t.name, t.map, t.x, t.y, t.faction) end
  -- the client's table: {name, continent, x, y, z, flags, ...}; flags 1 = on the Alliance flight map,
  -- 2 = on the Horde one (a node on neither isn't a flight master you can use)
  for id, t in pairs(db.taxi or {}) do
    local fl = t[6] or 0
    local fa, fh = fl % 2 == 1, math.floor(fl / 2) % 2 == 1
    if (fa or fh) and not (spf.TaxiNodes and spf.TaxiNodes[id]) then
      add(id, t[1], t[2], t[3], t[4], (fa and fh) and "Neutral" or (fh and "Horde" or "Alliance"))
    end
  end
  for _, p in pairs(spf.TaxiPaths or {}) do
    local a, b = tonumber(p.from), tonumber(p.to)
    if a and b and p.seconds then
      paths[a] = paths[a] or {}
      paths[a][b] = p.seconds
    end
  end
  for id, n in pairs(db.npc) do
    if n[2] and MASTER_SUBS[n[2]:lower()] then
      for _, p in ipairs(D:Points("c" .. id)) do
        masters[#masters + 1] = { i = p.i, x = p.x, y = p.y, npc = id, npcName = n[1] }
      end
    end
  end
  return nodes
end
function TR:Nodes() return load() end
function TR:Node(id) load(); return byId[id] end

local FULL = { H = "Horde", A = "Alliance" }
local function myFaction(f) return not f or f == "Neutral" or f == FULL[I.player.faction] end
function TR.Mine(n) return myFaction(n.faction) end
-- where the flight master himself stands (the node is where the bird lands, often a little way off)
function TR.MasterPoint(n)
  if n.fm == nil then
    load()
    n.fm = false
    local best, bd
    for _, p in ipairs(masters) do
      if p.i == n.i then
        local d = D.Dist(p, n)
        if d <= 120 and (not bd or d < bd) then best, bd = p, d end
      end
    end
    if best then n.fm = { i = best.i, x = best.x, y = best.y, npc = best.npc, npcName = best.npcName } end
  end
  return n.fm or n
end
-- the flight master nearest a point, whoever's (for naming places: "the zeppelin to Grom'gol")
local function placeName(pt)
  load()
  local best, bd
  for _, n in ipairs(nodes) do
    if n.i == pt.i then
      local d = D.Dist(pt, n)
      if d < 1500 and (not bd or d < bd) then best, bd = n, d end
    end
  end
  if best then return best.name:match("^(.-),") or best.name end
  return D:ZoneName(pt)
end
TR.PlaceName = placeName

-- ------------------------------------------------------------------ what you know
TR.version = 0
function TR:Known(id) return I.char ~= nil and I.char.taxi[id] == true end
function TR:KnownCount() local n = 0; for _ in pairs(I.char and I.char.taxi or {}) do n = n + 1 end return n end
-- (is this flight point one of your own? The open flight map's slots say so in the game's words; a "DISTANT" one a
-- flight only passes over isn't yours)
local function slotMine(slot)
  if not (slot and TaxiNodeGetType) then return true end
  local ok, tp = pcall(TaxiNodeGetType, slot)
  if not ok or type(tp) ~= "string" or I.Secret(tp) then return true end
  return tp == "CURRENT" or tp == "REACHABLE"
end
local function setKnown(id)
  if not id or I.char.taxi[id] then return end
  I.char.taxi[id] = true
  TR.version = TR.version + 1
end
-- a flight map is open: note every flight master you can fly to (and the one you stand at)
function TR:ReadTaxiMap()
  load()
  local seen = 0
  -- (what each flight costs from here: only the open flight map says - kept in EverArrowDB.taxiCost[from][to])
  local from, prices = nil, {}
  local function price(n, slot)
    if not (slot and TaxiNodeCost) then return end
    local ok, c = pcall(TaxiNodeCost, slot)
    if ok and type(c) == "number" and not I.Secret(c) then prices[n.id] = c end
  end
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes then
    local map = (GetTaxiMapID and GetTaxiMapID()) or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    for _, t in ipairs(ok and list or {}) do
      local n = byId[t.nodeID] or (t.name and byName[t.name:lower()])
      if n and (t.state == 0 or t.state == 1) and slotMine(t.slotIndex) then
        setKnown(n.id); seen = seen + 1
        if t.state == 0 then from = n.id else price(n, t.slotIndex) end
      end
    end
  end
  if seen == 0 and NumTaxiNodes and TaxiNodeName then
    for i = 1, NumTaxiNodes() do
      local name = TaxiNodeName(i)
      local n = name and (byName[name:lower()] or byName[(name:match("^(.-),") or name):lower()])
      local tp = TaxiNodeGetType and TaxiNodeGetType(i)
      if n and (tp == "CURRENT" or tp == "REACHABLE") then
        setKnown(n.id); seen = seen + 1
        if tp == "CURRENT" then from = n.id else price(n, i) end
      end
    end
  end
  if from or seen > 0 then TR.lastFrom = from end          -- (one we don't know: not the last one's flight)
  if from and next(prices) then
    I.db.taxiCost = I.db.taxiCost or {}
    local t = I.db.taxiCost[from] or {}
    I.db.taxiCost[from] = t
    for to, c in pairs(prices) do t[to] = c end
  end
  return seen
end

-- every flight from one flight master: { { node, secs, via = { names of the stops between }, known, cost }, ... }
-- A flight only goes through flight masters you know, so the search walks on from those alone; one
-- you don't know yet can still be an end (what you'd get by discovering it).
function TR:FlightsFrom(id)
  load()
  local start = byId[id]
  if not start then return {} end
  local best, prev, done = { [id] = 0 }, {}, {}
  while true do
    local u, ud
    for k, d in pairs(best) do if not done[k] and (not ud or d < ud) then u, ud = k, d end end
    if not u then break end
    done[u] = true
    if u == id or TR:Known(u) then
      for v, secs in pairs(paths[u] or {}) do
        local n = byId[v]
        if n and TR.Mine(n) and not done[v] and (not best[v] or ud + secs < best[v]) then best[v], prev[v] = ud + secs, u end
      end
    end
  end
  -- what it costs: seen by you (EverArrowDB.taxiCost) > ForeverDB fcost (flight maps players recorded:
  -- fcost[npc] = { at = this node's name, nodes = { [name] = { copper, x, y } } })
  local costs = I.db.taxiCost and I.db.taxiCost[id] or {}
  local rec
  for _, e in pairs(D.db.fcost or {}) do
    if type(e) == "table" and e.at == start.name and type(e.nodes) == "table" then rec = e.nodes break end
  end
  local function costOf(n)
    if costs[n.id] then return costs[n.id] end
    local r = rec and rec[n.name]
    local c = type(r) == "table" and r[1] or nil
    return (type(c) == "number" and c > 0) and c or nil
  end
  local out = {}
  for k, secs in pairs(best) do
    if k ~= id then
      local via, p = {}, prev[k]
      while p and p ~= id do table.insert(via, 1, byId[p].name); p = prev[p] end
      out[#out + 1] = { node = byId[k], secs = secs, via = via, known = TR:Known(k), cost = costOf(byId[k]) }
    end
  end
  table.sort(out, function(a, b) if a.secs ~= b.secs then return a.secs < b.secs end return a.node.name < b.node.name end)
  return out
end
I:On("TAXIMAP_OPENED", function() TR.lastFrom = nil; I.After(0.2, function()
  local v = TR.version
  pcall(TR.ReadTaxiMap, TR); I:Fire("IN_TAXIMAP")
  if TR.version ~= v then I:Fire("IN_TAXI_LEARNED") end
  pcall(TR.TakePlanned, TR)
end) end)

-- ------------------------------------------------------------------ flight times
-- exact = timed by someone: your own recorded flights (EverArrowCollect.ftime["from>to"] = { s, at }), then
-- ForeverDB's measured ftime; otherwise worked out from the legs (ForeverDB ftimeEst / TaxiPaths).
local function key(a, b) return tostring(a) .. ">" .. tostring(b) end
function TR:FlightTime(from, to)
  if not (from and to) then return nil end
  local own = EverArrowCollect and EverArrowCollect.ftime and EverArrowCollect.ftime[key(from, to)]
  if type(own) == "table" and own.s then return own.s, true end
  local m = D.db and D.db.ftime and D.db.ftime[key(from, to)]
  if type(m) == "number" and m > 0 then return m, true end
  local e = D.db and D.db.ftimeEst and D.db.ftimeEst[key(from, to)]
  if type(e) == "number" and e > 0 then return e, false end
  for _, f in ipairs(TR:FlightsFrom(from)) do if f.node.id == to then return f.secs, false end end
  return nil
end
-- the node a taxi map slot is
local function slotNode(slot)
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes then
    local map = (GetTaxiMapID and GetTaxiMapID()) or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    for _, t in ipairs(ok and list or {}) do
      if t.slotIndex == slot then return byId[t.nodeID] or (type(t.name) == "string" and byName[t.name:lower()]) end
    end
  end
  local name = TaxiNodeName and TaxiNodeName(slot)
  if type(name) == "string" and not I.Secret(name) then
    return byName[name:lower()] or byName[(name:match("^(.-),") or name):lower()]
  end
end
-- you picked a flight (on the map, or EverArrow did): TR.flight = { from, to, name, start, secs, exact }
function TR:TookOff(slot)
  load()
  local n = slotNode(slot)
  if not n then return end
  if not TR.lastFrom then pcall(TR.ReadTaxiMap, TR) end    -- (picked before the map was read)
  local secs, exact = TR:FlightTime(TR.lastFrom, n.id)
  TR.flight = { from = TR.lastFrom, to = n.id, name = n.name, start = GetTime(), secs = secs, exact = exact, node = n }
  I:Fire("IN_TAKEOFF", TR.flight)
end
if hooksecurefunc and TakeTaxiNode then hooksecurefunc("TakeTaxiNode", function(slot) pcall(TR.TookOff, TR, slot) end) end

-- landed: a flight nobody has timed yet (not in ForeverDB, not by you) is timed once and kept in
-- EverArrowCollect.ftime (the same shape as Questicus' recordings) and handed to ForeverDB's collector
local function landed()
  local f = TR.flight
  TR.flight = nil
  if not f then return end
  I:Fire("IN_LANDED", f)
  local here = D:PlayerPos()
  local took = GetTime() - f.start
  if not (f.from and here and D.Dist(here, f.node) <= 250 and took >= 5 and took <= 1800) then return end
  if f.exact or not I.db.collect then return end
  EverArrowCollect.ftime = EverArrowCollect.ftime or {}
  local k = key(f.from, f.to)
  if EverArrowCollect.ftime[k] then return end
  took = math.floor(took + 0.5)
  EverArrowCollect.ftime[k] = { s = took, at = time and time() or 0 }
  local dbc = rawget(_G, "DBCollector")
  if type(dbc) == "table" and type(dbc.Flight) == "function" then pcall(dbc.Flight, dbc, f.from, f.to, took) end
  local fromN = byId[f.from]
  I:Print("Flight " .. (fromN and (fromN.name:match("^(.-),") or fromN.name) or "?") .. " -> " .. (f.name:match("^(.-),") or f.name)
    .. " took " .. I.Time(took) .. " (recorded, so it's shown exactly next time).")
end
local onTaxi = false
local watch = CreateFrame("Frame")
watch:SetScript("OnUpdate", function(s, el)
  s.acc = (s.acc or 0) + el
  if s.acc < 0.5 then return end
  s.acc = 0
  local now = I.OnTaxi()
  if onTaxi and not now then pcall(landed) end
  if not now and TR.flight and GetTime() - TR.flight.start > 20 then TR.flight = nil; I:Fire("IN_LANDED") end  -- (never took off)
  onTaxi = now
end)

-- the world map's flight points (Kalimdor 1414, Eastern Kingdoms 1415): NOT used to know your flight paths any more.
-- WoW Forever calls every one of them found, learned or not (T-0023 "Wants me to hearth to UC and fly to EPL. I don't
-- have flightpath": each of the user's 9 characters "knew" all of them). Only the answer is noted, for /everarrow flights.
TR.mapProbe = nil
function TR:ReadWorldMap()
  if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then TR.mapProbe = "no API" return 0 end
  load()
  local got, found, hidden = 0, 0, 0
  for _, map in ipairs({ 1414, 1415 }) do
    local ok, list = pcall(C_TaxiMap.GetTaxiNodesForMap, map)
    for _, t in ipairs(ok and type(list) == "table" and list or {}) do
      got = got + 1
      if type(t) == "table" and type(t.isUndiscovered) == "boolean" and not I.Secret(t.isUndiscovered) then
        if t.isUndiscovered then hidden = hidden + 1 else found = found + 1 end
      end
    end
  end
  TR.mapProbe = got .. " points, " .. found .. " called found, " .. hidden .. " not"
  return 0
end

-- a flight master you just met ("New flight path discovered!"): his is yours now
function TR:Discovered()
  local here = D:PlayerPos()
  if not here then return end
  load()
  local best, bd
  for _, n in ipairs(nodes) do
    if n.i == here.i and TR.Mine(n) then
      local d = math.min(D.Dist(here, n), D.Dist(here, TR.MasterPoint(n)))
      if d < 60 and (not bd or d < bd) then best, bd = n, d end
    end
  end
  if not best then return end
  local v = TR.version
  setKnown(best.id)
  if TR.version ~= v then I:Fire("IN_TAXI_LEARNED") end
  return best
end
I:On("UI_INFO_MESSAGE", function(_, msg)
  if type(msg) ~= "string" or I.Secret(msg) or type(ERR_NEWTAXIPATH) ~= "string" then return end
  if msg == ERR_NEWTAXIPATH then pcall(TR.Discovered, TR) end
end)
-- what Questicus has seen on this character's own flight maps (it never went by the world map): its route planner's
-- list, and its map's (by name)
function TR:FromQuesticus()
  if not I.char then return 0 end
  load()
  local v = TR.version
  local qc = rawget(_G, "QuesticusChar")
  for id, on in pairs(type(qc) == "table" and type(qc.taxi) == "table" and qc.taxi or {}) do
    if on == true and byId[id] then setKnown(id) end
  end
  local mc = rawget(_G, "QuesticusMapCharDB")
  mc = type(mc) == "table" and type(mc.worldmap) == "table" and mc.worldmap or nil
  if mc and mc.flightsKnownV == 2 and type(mc.flightsKnown) == "table" then
    for name, on in pairs(mc.flightsKnown) do
      local n = on == true and type(name) == "string" and byName[name:lower()]
      if n then setKnown(n.id) end
    end
  end
  if TR.version ~= v then I:Fire("IN_TAXI_LEARNED") end
  return TR.version - v
end
I:On("PLAYER_ENTERING_WORLD", function() I.After(2, function() pcall(TR.FromQuesticus, TR) end) end)

-- your own side's flight master nearest a point (any you know or not)
function TR:NearestMine(pt)
  load()
  local best, bd
  for _, n in ipairs(nodes) do
    if TR.Mine(n) and n.i == pt.i then
      local d = D.Dist(pt, TR.MasterPoint(n))
      if not bd or d < bd then best, bd = n, d end
    end
  end
  return best, bd
end

I:Command("flights", "the flight paths EverArrow knows for this character", function()
  pcall(TR.ReadWorldMap, TR)
  load()
  local names = {}
  for id in pairs(I.char and I.char.taxi or {}) do names[#names + 1] = byId[id] and byId[id].name or ("#" .. tostring(id)) end
  table.sort(names)
  I:Print("Flight paths known: " .. #names .. (#names > 0 and (" - " .. table.concat(names, "; ")) or "") .. ". Open a flight master's map on each continent to fill them in.")
  I:Print("(the world map: " .. tostring(TR.mapProbe) .. " - not used, it calls paths found that you don't have)")
end)

-- ------------------------------------------------------------------ a planned flight
-- Picked in the flights window: TR.plan = { to = node id, name, at = time }. The next flight map you
-- open that offers it (you right-click the flight master) takes off for it by itself.
function TR:Plan(node, from)
  if not node then TR.plan = nil return end
  TR.plan = { to = node.id, name = node.name, from = from and from.id, at = GetTime and GetTime() or 0 }
end
function TR:Planned()
  local p = TR.plan
  if p and GetTime and GetTime() - p.at > 3600 then TR.plan = nil return nil end
  return p
end
-- on the open flight map: the slot to take for a flight master -> slot | nil, you are at him, the one you are at
function TR:SlotOf(id)
  load()
  local slot, here, at
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes then
    local map = (GetTaxiMapID and GetTaxiMapID()) or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    for _, t in ipairs(ok and list or {}) do
      local n = byId[t.nodeID] or (t.name and byName[t.name:lower()])
      if n and t.state == 0 then at = n.id end
      if n and n.id == id then
        if t.state == 1 then slot = t.slotIndex elseif t.state == 0 then here = true end
      end
    end
  end
  if not slot and not here and NumTaxiNodes and TaxiNodeName then
    for i = 1, NumTaxiNodes() do
      local name = TaxiNodeName(i)
      local n = name and (byName[name:lower()] or byName[(name:match("^(.-),") or name):lower()])
      local tp = TaxiNodeGetType and TaxiNodeGetType(i)
      if n and tp == "CURRENT" then at = n.id end
      if n and n.id == id then
        if tp == "REACHABLE" then slot = i elseif tp == "CURRENT" then here = true end
      end
    end
  end
  return slot, here, at
end
function TR:TakePlanned()
  local p = TR:Planned()
  if not p or not TakeTaxiNode then return end
  load()
  local slot, here, at = TR:SlotOf(p.to)
  if here then TR.plan = nil return end                       -- (you're standing at it)
  if not slot then
    -- (a flight master on the way to the one you planned from: nothing to say)
    if p.from and at ~= p.from then return end
    I:Print("Your planned flight to |cffe0b04a" .. p.name .. "|r isn't offered from here - pick it on the map, or plan it again.")
    return
  end
  TR.plan = nil
  I:Print("Taking off for |cffe0b04a" .. p.name .. "|r.")
  if I.Track and I.Track:Current() then I.Track:Stop("flight") end
  pcall(TakeTaxiNode, slot)
  I:Fire("IN_PLAN")
end
I:On("IN_STOPPED", function(why) if why == "you" then TR.plan = nil; I:Fire("IN_PLAN") end end)
-- With a flight planned, a flight master who first offers a list of things to say ("Show me where I
-- can fly.") is answered for you, so one right-click is all it takes.
local TAXI_ICON_ID = 132057
local function pickTaxiOption()
  if not TR:Planned() then return end
  if C_GossipInfo and C_GossipInfo.GetOptions and C_GossipInfo.SelectOption then
    local ok, opts = pcall(C_GossipInfo.GetOptions)
    for _, o in ipairs(ok and type(opts) == "table" and opts or {}) do
      local icon, name = o.icon, o.name
      local taxi = (type(icon) == "number" and not I.Secret(icon) and icon == TAXI_ICON_ID)
        or (type(icon) == "string" and not I.Secret(icon) and icon:lower():find("taxi", 1, true) ~= nil)
        or (type(name) == "string" and not I.Secret(name) and name:lower():find("where i can fly", 1, true) ~= nil)
      if taxi and o.gossipOptionID then pcall(C_GossipInfo.SelectOption, o.gossipOptionID) return end
    end
  elseif GetGossipOptions and SelectGossipOption then
    -- (the older form: text1, type1, text2, type2, ...)
    local r = { pcall(GetGossipOptions) }
    if r[1] then
      for i = 2, #r - 1, 2 do
        local text, kind = r[i], r[i + 1]
        if kind == "taxi" or (type(text) == "string" and text:lower():find("where i can fly", 1, true)) then
          pcall(SelectGossipOption, i / 2)
          return
        end
      end
    end
  end
end
I:On("GOSSIP_SHOW", function() pcall(pickTaxiOption) end)

-- ------------------------------------------------------------------ speed and walking
-- yards a second on the ground: your fastest mounted speed seen so far, else on foot
function TR.Speed()
  return math.max(7, (I.char and I.char.mountSpeed) or 0)
end
local function noteSpeed()
  if not (IsMounted and IsMounted() and GetUnitSpeed) or I.OnTaxi() then return end
  local ok, s = pcall(GetUnitSpeed, "player")
  if ok and type(s) == "number" and not I.Secret(s) and s > 7.5 and s < 25 and s > (I.char.mountSpeed or 0) then
    I.char.mountSpeed = s
  end
end
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(5, function() pcall(noteSpeed) end) end
end)
-- seconds on foot from a to b: the real walk where ForeverDB knows it (round mountains, through the
-- zone's passes), times how much longer walking in that zone has turned out to be than the line
local function walkT(a, b, speed, exact)
  local d = exact and D.WalkDist and D.WalkDist(a, b) or D.Dist(a, b)
  local f = (I.Paths and I.Paths.Factor and I.Paths.Factor(exact and D:MapPos(a) or nil)) or 1.15
  return d * f / speed
end
TR.WalkTime = function(a, b) return walkT(a, b, TR.Speed(), true) end

-- ------------------------------------------------------------------ hearthstone
local function bindName() return GetBindLocation and GetBindLocation() or nil end
-- the innkeeper in the place your hearthstone names (until EverArrow has seen where it really lands)
local function innkeeperIn(name)
  if not name or not (D.db and D.db.npc) then return end
  local here = D:PlayerPos()
  local best, bd
  local function nm(a) return a and a ~= 0 and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(a) or nil end
  for id, n in pairs(D.db.npc) do
    if n[2] == "Innkeeper" then
      for _, p in ipairs(D:Points("c" .. id)) do
        local sz = D.SubZoneAt and D:SubZoneAt(p.i, p.x, p.y)
        local z = D.ZoneAt and D:ZoneAt(p.i, p.x, p.y)
        if nm(sz) == name or nm(z) == name or (D.db.area and ((sz and D.db.area[sz] and D.db.area[sz][1] == name)
          or (z and D.db.area[z] and D.db.area[z][1] == name))) then
          local d = here and here.i == p.i and D.Dist(here, p) or 1e6
          if not bd or d < bd then best, bd = { i = p.i, x = p.x, y = p.y, name = name, guess = true }, d end
        end
      end
    end
  end
  return best
end
local hsGuess = {}
-- where it takes you ({i, x, y, name}) or nil when that isn't known
function TR:Hearth()
  local name = bindName()
  local h = I.char and I.char.hearth
  if h and (not name or h.name == name) then return h end
  if not name then return nil end
  if hsGuess[name] == nil then hsGuess[name] = innkeeperIn(name) or false end
  return hsGuess[name] or nil
end
-- seconds until it's ready (0 = now); nil if you don't carry one
function TR:HearthCooldown()
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  if count then
    local ok, n = pcall(count, HS_ITEM)
    if ok and n == 0 then return nil end
  end
  local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if not cd then return 0 end
  local ok, start, dur = pcall(cd, HS_ITEM)
  if not ok or I.Secret(start) or I.Secret(dur) or not start or start == 0 or not dur then return 0 end
  return math.max(0, start + dur - (GetTime and GetTime() or 0))
end
-- ways without the hearthstone (user 2026-12-25: "Add option to turn off hearthstone in routing", and a button on its step):
-- the switch (kept for each character; Questicus' own "Use my hearthstone in the route" counts too), or for half an hour
-- (the button; it outlives a /reload). Off by the switch: only what takes you to your inn (the stone, Astral Recall); by the button:
-- a mage's teleports as well. -> "off" / "now" / nil
TR.NOT_NOW = 1800
local function clockNow() return time and time() or 0 end
function TR:HearthOff()
  local c = I.char
  if not c then return nil end
  local t = tonumber(c.noHearth)
  if t and t > clockNow() and t <= clockNow() + TR.NOT_NOW then return "now" end
  if c.hearthOff then return "off" end
  local QQ = rawget(_G, "Questicus")
  local pr = type(QQ) == "table" and rawget(QQ, "prefs")
  if type(pr) == "table" and pr.hearth == false then return "off" end
  return nil
end
-- the switch; on again also ends the half hour. (Questicus hears of it: its route is planned again)
function TR:SetHearth(on)
  if not I.char then return end
  I.char.hearthOff = not on or nil
  I.char.noHearth = nil                       -- (also "Never" picked while it was left out for 30 minutes: that one counted on)
  -- (one switch: Questicus' own goes along, or "on" here would still be off there)
  local QQ = rawget(_G, "Questicus")
  local pr = type(QQ) == "table" and rawget(QQ, "prefs")
  if type(pr) == "table" then pr.hearth = on and true or false end
  I:Fire("IN_HEARTH_USE", on and "on" or "off")
end
function TR:HearthNotNow(on)
  if not I.char then return end
  I.char.noHearth = on ~= false and clockNow() + TR.NOT_NOW or nil
  I:Fire("IN_HEARTH_USE", on ~= false and "now" or "on")
end
local function setHearth(p)
  if p and I.char then I.char.hearth = { i = p.i, x = p.x, y = p.y, name = bindName() } end
end
I:On("HEARTHSTONE_BOUND", function() I.After(0.5, function() setHearth(D:PlayerPos()) end) end)
local hsCast
I:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit == "player" and (spell == HS_SPELL or spell == 556) then hsCast = GetTime and GetTime() or 0 end
end)
I:On("PLAYER_ENTERING_WORLD", function()
  if not hsCast then return end
  I.After(1, function()
    if hsCast and (GetTime() - hsCast) < 60 then setHearth(D:PlayerPos()); I:Fire("IN_HEARTHED") end
    hsCast = nil
  end)
end)

-- ------------------------------------------------------------------ ships, the tram, portals (ForeverDB)
-- spf.Routes: { kind = boat / zeppelin / tram / lift, faction, period (ms), stops = { { dock, arrive,
-- depart }, ... }, frames = { { t, t, map, x, y }, ... } }; spf.Docks[n] = { map, x, y, walk = { map, x, y } }.
-- the ships that still sail: Menethil - Auberdine has a stop at Southshore in WoW Forever, the old boat without one is still
-- in the tables. A route whose every dock another one of its kind calls at too, with more besides, is such an old one.
function TR.ShipRoutes()
  local all = D.db and D.db.spf and D.db.spf.Routes
  local out = {}
  for id, rt in pairs(all or {}) do
    if (rt.kind == "boat" or rt.kind == "zeppelin" or rt.kind == "tram") and type(rt.stops) == "table" then
      local old = false
      for id2, r2 in pairs(all) do
        if id2 ~= id and r2.kind == rt.kind and rt.kind ~= "tram" and type(r2.stops) == "table" and #r2.stops > #rt.stops then
          local has, every = {}, true
          for _, s in ipairs(r2.stops) do has[s.dock or 0] = true end
          for _, s in ipairs(rt.stops) do if not has[s.dock or -1] then every = false end end
          if every then old = true end
        end
      end
      if not old then out[id] = rt end
    end
  end
  return out
end
-- where you wait for it
-- (a zeppelin's dock in the data is the zeppelin itself, over the ground beside its tower: the way ended under the platform. Its
-- master stands up there - audit 2026-12-26)
local ZEP_MASTER = { [3] = 3149, [4] = 12136, [11] = 12137, [12] = 3150, [13] = 9564, [14] = 9566 }
function TR.StopPoint(rt, st)
  local who = ZEP_MASTER[st.dock or 0]
  local p = who and (D:Points("c" .. who) or {})[1]
  if p and p.i and p.x and p.y then
    return { i = p.i, x = p.x, y = p.y, z = p.z or I.Mesh and I.Mesh.SpawnZ and I.Mesh.SpawnZ(p.i, p.x, p.y) or nil }
  end
  local d = ((D.db and D.db.spf and D.db.spf.Docks) or {})[st.dock]
  if d then
    local w = d.walk or d
    return { i = w.map, x = w.x, y = w.y, z = rt.kind == "zeppelin" and d.walk and w.z or nil }
  end
  -- (no dock entry - the tram's platforms: where the vehicle is when it arrives)
  local best, bt
  for _, f in ipairs(rt.frames or {}) do
    local dt = math.abs((f[1] or 0) - (st.arrive or 0))
    if not bt or dt < bt then best, bt = f, dt end
  end
  if best then return { i = best[3], x = best[4], y = best[5] } end
end
local links                      -- { { a = pt, b = pt, t = seconds, kind, toName, name }, ... } one way each
local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and n then return n end
  end
  if GetSpellInfo then local ok, n = pcall(GetSpellInfo, id); if ok and n then return n end end
end
local function buildLinks()
  if links then return links end
  links = {}
  local spf = (D.db and D.db.spf) or {}
  local stopPoint = TR.StopPoint
  for id, rt in pairs(TR.ShipRoutes()) do
    local kind = rt.kind
    if (kind == "boat" or kind == "zeppelin" or kind == "tram") and myFaction(rt.faction) and type(rt.stops) == "table" then
      local n = #rt.stops
      local period = (rt.period or 0) / 1000
      -- (every stop from every other: with three, staying on board past the one between)
      for kk = 0, n * (n - 1) - 1 do
        local k = math.floor(kk / (n - 1)) + 1
        local kb = (k - 1 + kk % (n - 1) + 1) % n + 1
        local a, b = rt.stops[k], rt.stops[kb]
        local pa, pb = stopPoint(rt, a), stopPoint(rt, b)
        if pa and pb and a.dock ~= b.dock and period > 0 then
          local ride = (((b.arrive or 0) - (a.depart or 0)) / 1000) % period
          -- (you get there at any moment of its round: half a round's wait on average)
          local t = ride + period / 2 + ((pa.i ~= pb.i) and LOAD or 0)
          pa.place = (kind == "tram") and "the Deeprun Tram platform" or ("the " .. kind .. " to " .. (placeName(pb) or "the other side"))
          links[#links + 1] = { a = pa, b = pb, t = t, kind = kind, toName = placeName(pb), ride = ride, period = period,
            ship = kind ~= "tram" and { id = id, from = k, to = kb } or nil, past = kb ~= k % n + 1 and placeName(stopPoint(rt, rt.stops[k % n + 1])) or nil }
        end
      end
    end
  end
  local function reachable(m) return D:World()[m] or m == 369 end          -- (369: the Deeprun Tram)
  for _, p in ipairs(spf.Portals or {}) do
    if p.from and p.to and myFaction(p.faction) and reachable(p.from.map) and reachable(p.to.map) then
      links[#links + 1] = { a = { i = p.from.map, x = p.from.x, y = p.from.y, place = p.name }, b = { i = p.to.map, x = p.to.x, y = p.to.y },
        t = (p.seconds or 5) + ((p.from.map ~= p.to.map) and LOAD or 0), ride = p.seconds or 5, kind = p.kind or "portal", name = p.name }
    end
  end
  return links
end
-- spells that take you somewhere (spf.Teleports): the ones you know, with the reagent in your bags
local function teleports()
  local out = {}
  local spf = (D.db and D.db.spf) or {}
  local known = IsPlayerSpell or IsSpellKnown
  if not known then return out end
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  for _, t in ipairs(spf.Teleports or {}) do
    if t.spell and not t.item then
      local ok, k = pcall(known, t.spell)
      local can = ok and k
      for item, n in pairs(can and t.reagents or {}) do
        local okC, have = pcall(count, item)
        if not (okC and (have or 0) >= n) then can = false end
      end
      if can and C_Spell and C_Spell.GetSpellCooldown then
        local okD, cd = pcall(C_Spell.GetSpellCooldown, t.spell)
        -- (a cooldown the game keeps to itself: not counted on)
        if okD and type(cd) == "table" and (I.Secret(cd.duration) or (cd.duration or 0) > 2) then can = false end
      end
      if can then
        local to = t.to and { i = t.to.map, x = t.to.x, y = t.to.y } or (t.bind and TR:Hearth()) or nil
        if to then out[#out + 1] = { to = to, t = (t.cast or 10000) / 1000 + LOAD, spell = t.spell, name = spellName(t.spell), bind = t.bind } end
      end
    end
  end
  return out
end

-- ------------------------------------------------------------------ the search
-- Places: you, the target, your hearth, the flight masters you know, ship / tram / portal ends.
-- Ways between them: walking (same landmass), a flight, a ship, a portal, a spell. Shortest time wins.
local meshMemo, meshN = {}, 0
local guessed                    -- (the last way worked out had a walk the walking map would know better: opts.quick)
function TR.Guessed() return guessed end
local function graph(here, to, opts)
  load(); buildLinks()
  guessed = nil
  local speed = TR.Speed()
  local V = { { pt = here, kind = "start" }, { pt = to, kind = "goal" } }
  local flightAt = {}
  for _, n in ipairs(nodes) do
    if TR.Mine(n) and (TR:Known(n.id) or opts and opts.anyFlight) then
      V[#V + 1] = { pt = TR.MasterPoint(n), kind = "node", node = n }
      flightAt[n.id] = #V
    end
  end
  for _, l in ipairs(links) do
    V[#V + 1] = { pt = l.a, kind = "dock", link = l }
    V[#V + 1] = { pt = l.b, kind = "land" }
    V[#V - 1].pair = #V
  end
  local jumps = {}                 -- from where you stand: hearthstone, teleports
  local off = TR:HearthOff()
  if not (opts and opts.noHearth) and off ~= "now" then
    local cd = not off and TR:HearthCooldown()
    local h = cd and cd < 5 and TR:Hearth()
    -- (not worth a cooldown for a place you can simply walk to)
    if h and not (here.i == h.i and D.Dist(here, h) < 400) then
      V[#V + 1] = { pt = h, kind = "land" }
      jumps[#jumps + 1] = { #V, 10 + LOAD, "hearth" }
    end
    for _, t in ipairs(teleports()) do
      if not (off and t.bind) then
        V[#V + 1] = { pt = t.to, kind = "land", spell = t }
        jumps[#jumps + 1] = { #V, t.t, "spell" }
      end
    end
  end
  -- (the portals you ticked for the mage in your group - Portals.lua. A minute to ask and open it)
  for _, p in ipairs(I.Portals and I.Portals.List() or {}) do
    for _, t in ipairs((D.db.spf or {}).Teleports or {}) do
      -- (not to the city you're in or beside)
      if t.spell == p.spell and t.to and not (here.i == t.to.map and D.Dist(here, { i = t.to.map, x = t.to.x, y = t.to.y }) < 900) then
        V[#V + 1] = { pt = { i = t.to.map, x = t.to.x, y = t.to.y }, kind = "land", portal = p }
        jumps[#jumps + 1] = { #V, 60 + LOAD, "portal" }
        break
      end
    end
  end
  -- (the walk into the target from where you stand, your hearth's or a teleport's landing: the walking map's own
  -- way where it has one - the guesses go wrong underground: in Undercity, 524 yd from the ring to Varimathras was
  -- taken as 1,441, and Brill -> the Royal Quarter (1,439 down the lift and the tunnels) as the 983 yd straight line,
  -- so it said hearth to Brill: user 2026-12-14 "Trying to route me out of the city to hand this in?")
  local function meshWalk(a, b)
    local Mh = I.Mesh
    if not (Mh and Mh.Path and Mh.Has and a.i == b.i and Mh.Has(a.i)) then return nil end
    local s = D.Dist(a, b)
    local under = Mh.UnderArea and (Mh.UnderArea(a.i, a.x, a.y) or Mh.UnderArea(b.i, b.x, b.y))
    if s > (under and 1600 or 800) then return nil end
    -- (a height only where it's known: you on the floor followed, a spot's own; a hearth's landing has none - any
    -- floor there, not a guessed one)
    local az = a.z
    if az == nil and a == here and I.Nav and I.Nav.Floor then az = I.Nav.Floor() end
    az = az or a.fz
    local bz = b.z or b.fz
    -- (kept across plans - Brill -> the Royal Quarter is the same walk on every replan; a search is up to ~0.1 s, so
    -- none in a fight: the guess then)
    -- (the other side's towns gone round always: the walk is that long)
    local zone = I.db.towns == "avoid" and I.Danger and I.Danger.Zone(a.i, b) or nil
    local key = (zone and "r" or "") .. string.format("%d:%d:%d:%s>%d:%d:%s", a.i, math.floor(a.x / 10), math.floor(a.y / 10), tostring(az and math.floor(az / 4)),
      math.floor(b.x / 5), math.floor(b.y / 5), tostring(bz and math.floor(bz / 4)))
    local m = meshMemo[key]
    if m ~= nil then return m or nil end
    if I.InCombat() or opts and opts.quick then guessed = true return nil end
    -- (with a tick no pcall round it: the game's Lua can't pause inside one)
    local ok, p, len
    if opts and opts.tick then ok, p, len = true, Mh.Path(a.i, a.x, a.y, b.x, b.y, { az = az, bz = bz, zone = zone, tick = opts.tick })
    else ok, p, len = pcall(Mh.Path, a.i, a.x, a.y, b.x, b.y, { az = az, bz = bz, zone = zone }) end
    m = ok and p and type(len) == "number" and len >= s * 0.95 and len or false
    meshMemo[key] = m
    meshN = meshN + 1
    if meshN > 200 then wipe(meshMemo); meshN = 0 end
    return m or nil
  end
  local meshT = {}
  -- (to and from a flight master, a zeppelin's dock too, when the Undercity lies between: its lifts and stairs, not the long way the tables
  -- have through the sewers. User 2026-12-27, "Ignoring flight path for some reason": from the ruins' gate to the bat handler below was taken as
  -- 1,640 yd for 285, so he was sent on foot to the Sepulcher, 2,300 yd)
  local function heightOf(p)
    if p.z or p.fz or p == here then return end
    local Mh = I.Mesh
    return p.npc and Mh.TargetSpawnZ and Mh.TargetSpawnZ(p, "c" .. p.npc) or Mh.SpawnZ and Mh.SpawnZ(p.i, p.x, p.y) or nil
  end
  local function cityWalk(a, b, t)
    local Mh = I.Mesh
    if not (Mh and Mh.UnderArea and a.i == b.i) then return t end
    local under = Mh.UnderArea(a.i, a.x, a.y) or Mh.UnderArea(b.i, b.x, b.y)
    local s = D.Dist(a, b)
    -- (elsewhere only where the tables say more than twice the straight line, near by: Chillwind Camp, 803 yd taken as 1,834)
    if s > (under and 1600 or 800) or not under and t * speed < s * 2.3 + 60 then return t end
    local za, zb = heightOf(a), heightOf(b)
    local m = meshWalk(za and { i = a.i, x = a.x, y = a.y, z = za } or a, zb and { i = b.i, x = b.x, y = b.y, z = zb } or b)
    if m then return m * 1.05 / speed end
    -- (not to be looked up now - a fight, a quick answer: straight, and a lift's way more; never the sewers)
    return under and math.min(t, (s * 1.3 + 130) / speed) or t
  end
  -- edges out of vertex u: list of { v, t, how }
  local function edges(u)
    local out = {}
    local a = V[u]
    for v, b in ipairs(V) do
      if v ~= u and b.kind ~= "start" and b.kind ~= "land" then
        -- on foot: between anything but two flight masters (you walk to one to fly, not to stroll on)
        if not (a.kind == "node" and b.kind == "node") and D.CanWalk(a.pt, b.pt) then
          local t = walkT(a.pt, b.pt, speed, true)
          if b.kind == "goal" and (a.kind == "start" or a.kind == "land") then
            if meshT[u] == nil then
              local m = meshWalk(a.pt, b.pt)
              meshT[u] = m and (m * 1.05 / speed) or false
            end
            if meshT[u] then t = meshT[u] end
          elseif b.kind == "node" and (a.kind == "start" or a.kind == "land") or b.kind == "dock" and a.kind == "start" or b.kind == "goal" and a.kind == "node" then
            t = cityWalk(a.pt, b.pt, t)
          end
          if b.kind == "node" then t = t + BOARD end
          out[#out + 1] = { v, t, "walk" }
        end
      end
    end
    if a.kind == "node" then
      local from = a.node.id
      local any = paths[from] ~= nil
      for id, v in pairs(flightAt) do
        if id ~= from then
          local sec = paths[from] and paths[from][id]
          -- a flight master with no flight times at all (WoW Forever's new ones): straight line at flight speed
          if not sec and (not any or not paths[id]) and V[v].node.i == a.node.i then
            sec = D.Dist(a.node, V[v].node) / 28 + 15
          end
          if sec then out[#out + 1] = { v, sec, "fly" } end
        end
      end
    elseif a.kind == "dock" then
      out[#out + 1] = { a.pair, a.link.t, "ride" }
    elseif a.kind == "start" then
      for _, j in ipairs(jumps) do out[#out + 1] = j end
    end
    return out
  end
  return V, edges
end

local function dijkstra(V, edges, tick)
  local dist, prev, how, done = { 0 }, {}, {}, {}
  while true do
    local u, best
    for v, d in pairs(dist) do
      if not done[v] and (not best or d < best) then u, best = v, d end
    end
    if not u then return nil end
    if u == 2 then break end
    done[u] = true
    if tick then tick() end
    for _, e in ipairs(edges(u)) do
      local v, nd = e[1], best + e[2]
      if not done[v] and (not dist[v] or nd < dist[v]) then dist[v], prev[v], how[v] = nd, u, e[3] end
    end
  end
  local chain = {}
  local v = 2
  while v ~= 1 do
    table.insert(chain, 1, { v = v, how = how[v], from = prev[v] })
    v = prev[v]
    if not v then return nil end
  end
  return chain, dist[2]
end

local function shortNode(n) return n.name:match("^(.-),") or n.name end
local RIDE_TEXT = {
  boat = "Take the boat to %s", zeppelin = "Take the zeppelin to %s", tram = "Ride the Deeprun Tram to the other end",
}

-- the way as steps, one thing to do each
-- a way worked out without the hearthstone has no flight, or a poor one, only because EverArrow never saw your flight map there:
-- say so, once, naming the flight (user 2026-12-25: "the route didn't include the flightplan ... obviously faster")
function TR:TellMissingFlight(here, to, route)
  if not (here and to and route) then return nil end
  local all = TR:Route(here, to, nil, { noHearth = true, anyFlight = true })
  if not all or all.t > route.t - 60 then return nil end
  for _, s in ipairs(all.steps) do
    if s.type == "fly" and s.from and s.node and not (TR:Known(s.from.id) and TR:Known(s.node.id)) then
      local a, b = shortNode(s.from), shortNode(s.node)
      I:Print("Flying from " .. a .. " to " .. b .. " would be quicker (about " .. I.Time(all.t) .. " in all), but I haven't seen that flight path on this character. "
        .. "If you have it, open the flight map in " .. a .. " once and I'll use it.")
      return s
    end
  end
  return nil
end

function TR:Route(here, to, label, opts)
  if not (here and to) then return nil end
  local V, edges = graph(here, to, opts)
  local chain, total = dijkstra(V, edges, opts and opts.tick)
  if not chain then return nil end
  local steps = {}
  local final = "Go to " .. (label or "your target")
  local k = 1
  while k <= #chain do
    local e = chain[k]
    local b = V[e.v]
    if e.how == "walk" then
      if b.kind == "node" then
        steps[#steps + 1] = { type = "walk", to = b.pt, key = b.pt.npc and ("c" .. b.pt.npc) or nil,
          text = "Go to the flight master in " .. shortNode(b.node), sub = b.pt.npcName, node = b.node }
      elseif b.kind == "dock" then
        local l = b.link
        -- (a portal: walking up to it and going through it are one step - the "ride" below)
        if not (l.kind == "portal" or l.kind == "passage") or not (chain[k + 1] and chain[k + 1].how == "ride") then
          steps[#steps + 1] = { type = "walk", to = b.pt, text = "Go to " .. (b.pt.place or "the dock"), dockStep = true, ship = l.ship }
        end
      else
        steps[#steps + 1] = { type = "walk", to = b.pt, final = true, text = final }
      end
    elseif e.how == "fly" then
      -- several hops in a row are one flight: you pick the last flight master on the flight map
      local last = k
      while chain[last + 1] and chain[last + 1].how == "fly" do last = last + 1 end
      local dest = V[chain[last].v]
      local secs = 0
      for j = k, last do
        local f, t = V[chain[j].from].node, V[chain[j].v].node
        secs = secs + ((paths[f.id] and paths[f.id][t.id]) or (D.Dist(f, t) / 28 + 15))
      end
      steps[#steps + 1] = { type = "fly", to = dest.pt, node = dest.node, from = V[e.from].node, secs = secs,
        text = "Fly to " .. dest.node.name, sub = "Talk to the flight master and pick it on the flight map" }
      k = last
    elseif e.how == "ride" then
      local l = V[e.from].link
      if l.kind == "portal" or l.kind == "passage" then
        steps[#steps + 1] = { type = "ride", to = b.pt, from = l.a, text = "Go through the " .. (l.name or "portal"), portal = true }
      else
        steps[#steps + 1] = { type = "ride", to = b.pt, from = l.a,
          text = (RIDE_TEXT[l.kind] or "Ride to %s"):format(l.toName or "the other side"),
          sub = (l.past and ("Stay on past " .. l.past .. "; the") or l.ship and "The" or ("Leaves about every " .. I.Time(l.period or 0) .. "; the"))
            .. " crossing takes about " .. I.Time(l.ride), ship = l.ship, stayOn = l.past }
      end
    elseif e.how == "hearth" then
      steps[#steps + 1] = { type = "hearth", to = b.pt, text = "Use your Hearthstone" .. (b.pt.name and (" to " .. b.pt.name) or "") .. " or follow the arrow" }
    elseif e.how == "portal" then
      local p = b.portal
      steps[#steps + 1] = { type = "ride", to = b.pt, ask = true, portal = true,
        text = type(p.who) == "string" and L("Ask %s for a portal to %s", p.who, p.name) or L("Ask your mage for a portal to %s", p.name), sub = L["Click it when it's open"] }
    elseif e.how == "spell" then
      steps[#steps + 1] = { type = "hearth", to = b.pt, spell = b.spell.spell,
        text = "Cast " .. (b.spell.name or "your teleport") .. " or follow the arrow" }
    end
    k = k + 1
  end
  -- a walk to a flight master / dock you then don't use (the walk just passes it): not a step
  for j = #steps - 1, 1, -1 do
    local st, nx = steps[j], steps[j + 1]
    if st.type == "walk" and not st.final and nx.type == "walk" then table.remove(steps, j) end
  end
  if #steps == 0 or not steps[#steps].final then
    steps[#steps + 1] = { type = "walk", to = to, final = true, text = final }
  end
  return { steps = steps, t = total, to = to }
end

-- seconds of the fastest way (nil when there is none: an island with no flight path you know)
function TR:Estimate(here, to)
  local V, edges = graph(here, to)
  local chain, total = dijkstra(V, edges)
  return chain and total or nil
end
