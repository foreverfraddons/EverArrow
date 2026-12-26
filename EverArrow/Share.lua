-- EverArrow data: everything drawn and learned for the pathing lives in EverArrowCollect (account):
--   walls, fpath (hand-drawn ways), zbord (zone outlines redrawn), zcross / zcrossDel (zone crossings),
--   avoid, pathk, trail (learned from your walks), ftime (flight times you flew),
--   floors / links (places with several levels and the stairs between them: Floors.lua),
--   hz (where you stood and how high, interacting with an NPC / object: Heights.lua),
--   dg (inside dungeons: which landmarks show up in which named room, how the rooms join, the room at the door -
--   Dungeon.lua, r83),
--   ship (when a boat or zeppelin was where in its round, from your rides: Ships.lua),
--   npcmiss (NPCs nobody was found at, by character: Sightings.lua; with it go npcok = who was seen where, nspawn = the
--   spots found twice that the data hasn't got),
--   froute (EyeKneed's farming loops set by hand; EyeKneed reads them, EverArrow only passes them on).
-- 1. Brought over once and kept topped up from where it was drawn before: Questicus (QuesticusCollect),
--    EyeKneed (EyeKneedCollect, IneedCollect) and the seed shipped with EverArrow. Nothing is lost: the
--    newest copy of a wall wins, everything else is added.
-- 2. Handed to ForeverDB's collector (DBCollector) so it travels to the database with the recordings.
local I = EverArrow
local S = {}
I.Share = S

local KEYS = { "walls", "fpath", "zbord", "zcross", "zcrossDel", "avoid", "pathk", "trail", "ftime", "floors", "links", "resp", "hz", "dg", "froute", "ship", "npcmiss" }
S.KEYS = KEYS

local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
-- src into dst; returns how many entries were added or replaced
local function merge(dst, src)
  local n = 0
  for k, v in pairs(src) do
    local cur = dst[k]
    if cur == nil then
      dst[k] = copy(v)
      n = n + 1
    elseif type(v) == "table" and type(cur) == "table" then
      local vt, ct = tonumber(v.t or v.at), tonumber(cur.t or cur.at)
      if type(v.n) == "number" and type(v.s) == "number" and type(cur.n) == "number" and type(cur.s) == "number" then
        if v.n > cur.n then dst[k] = copy(v); n = n + 1 end                    -- a respawn timer: more measurements (they carry a time too)
      elseif vt or ct then
        if (vt or 0) > (ct or 0) then dst[k] = copy(v); n = n + 1 end          -- a wall, a way, a time: newest
      elseif type(v.n) == "number" and type(v.s) == "number" then
        if v.n > (tonumber(cur.n) or 0) then dst[k] = copy(v); n = n + 1 end   -- a respawn timer: more measurements
      elseif type(v.n) == "number" and type(v.r) == "number" then
        if v.n > (tonumber(cur.n) or 0) then dst[k] = copy(v); n = n + 1 end   -- a zone's walk factor: more walks
      elseif #v > 0 or #cur > 0 then
        if #v > #cur then dst[k] = copy(v); n = n + 1 end                      -- a list of spots: the fuller one
      else
        n = n + merge(cur, v)
      end
    elseif type(v) == "number" and type(cur) == "number" then
      if v > cur then dst[k] = v end
    end
  end
  return n
end
S.Merge = merge

local function count(t)
  local n = 0
  if type(t) ~= "table" then return 0 end
  for _, v in pairs(t) do
    if type(v) == "table" and next(v) ~= nil and v.n == nil and v.t == nil and v.s == nil and v.r == nil and v.w == nil and #v == 0 then
      for _ in pairs(v) do n = n + 1 end
    else
      n = n + 1
    end
  end
  return n
end
function S:Counts()
  local c = {}
  for _, k in ipairs(KEYS) do c[k] = count(EverArrowCollect and EverArrowCollect[k]) end
  -- (walls taken away are kept as { del = true } so the removal travels too: not counted)
  local w = 0
  for _, ws in pairs(EverArrowCollect and EverArrowCollect.walls or {}) do
    for _, e in pairs(ws) do if type(e) == "table" and not e.del then w = w + 1 end end
  end
  c.walls = w
  return c
end

local SOURCES = { "QuesticusCollect", "EyeKneedCollect", "IneedCollect" }
function S:Import(loud)
  EverArrowCollect = type(EverArrowCollect) == "table" and EverArrowCollect or {}
  local total, from = 0, {}
  local function take(name, src)
    if type(src) ~= "table" then return end
    local n = 0
    for _, k in ipairs(KEYS) do
      if type(src[k]) == "table" then
        EverArrowCollect[k] = type(EverArrowCollect[k]) == "table" and EverArrowCollect[k] or {}
        n = n + merge(EverArrowCollect[k], src[k])
      end
    end
    if n > 0 then from[#from + 1] = name .. " " .. n; total = total + n end
  end
  if type(rawget(_G, "EverArrowSeed")) == "table" then
    take("seed", EverArrowSeed)
    EverArrowSeed = nil            -- (read once a session; it stays in the addon's file)
  end
  for _, name in ipairs(SOURCES) do take(name, rawget(_G, name)) end
  -- (EyeKneed's hearth and mount speed. Not its flight masters: read off the world map, which calls all of them found)
  local ec = rawget(_G, "EyeKneedChar")
  if type(ec) == "table" and I.char then
    if I.char.hearth == nil and type(ec.hearth) == "table" then I.char.hearth = copy(ec.hearth) end
    if I.char.mountSpeed == nil then I.char.mountSpeed = ec.mountSpeed end
  end
  -- the walls drawn before the walking map: out (Nav.lua OldWall) - kept as removed, so ForeverDB's go too
  local gone = 0
  for _, ws in pairs(type(EverArrowCollect.walls) == "table" and I.Nav and I.Nav.OldWall and EverArrowCollect.walls or {}) do
    for id, wl in pairs(type(ws) == "table" and ws or {}) do
      if type(wl) == "table" and not wl.del and I.Nav.OldWall(id, wl) then ws[id] = { del = true, t = time and time() or 0 }; gone = gone + 1 end
    end
  end
  if (total > 0 or gone > 0) and I.Nav then
    -- the pathing keeps what it built from the old data: start over with the new
    if I.Nav.WallsChanged then pcall(I.Nav.WallsChanged) end
    if I.Floors and I.Floors.Changed then pcall(I.Floors.Changed) end
  end
  if loud or (total > 0 and I.db and I.db.debug) then
    local c = S:Counts()
    I:Print(("Pathing data: %d walls, %d drawn ways, %d zone outlines, %d crossings, %d spots to go round, %d walked squares, %d flight times.")
      :format(c.walls, c.fpath, c.zbord, c.zcross, c.avoid, c.trail, c.ftime))
    if total > 0 then I:Print("Brought in just now: " .. table.concat(from, ", ") .. ".") end
  end
  S.lastImport = total
  return total
end

-- ------------------------------------------------------------------ ForeverDB's collector
-- DBCollector (ForeverDB_Collector) carries game data to the database. EverArrow's pathing data rides
-- along in DBCollectorData.nav - the same tables, by reference, so it is always the current state -
-- and through DBCollector:Nav when the collector offers it. The collector's own switch is respected.
function S:CollectorState()
  local C = rawget(_G, "DBCollector")
  if type(C) ~= "table" then return "none" end
  if C.Enabled then
    local ok, on = pcall(C.Enabled, C)
    if ok and not on then return "off" end
  end
  return "on"
end
function S:Hand()
  if I.db and I.db.share == false then return false end
  if S:CollectorState() ~= "on" then
    local d = rawget(_G, "DBCollectorData")
    if type(d) == "table" and type(d.nav) == "table" and d.nav.by == "EverArrow" and S:CollectorState() == "off" then d.nav = nil end
    return false
  end
  local d = rawget(_G, "DBCollectorData")
  if type(d) ~= "table" or type(EverArrowCollect) ~= "table" then return false end
  local nav = { v = 1, by = "EverArrow", ver = I.version, at = time and time() or 0 }
  for _, k in ipairs(KEYS) do
    if type(EverArrowCollect[k]) == "table" and next(EverArrowCollect[k]) ~= nil then nav[k] = EverArrowCollect[k] end
  end
  if I.Sightings then
    local ok, seen, spots = pcall(I.Sightings.Hand)
    if ok then nav.npcok, nav.nspawn = seen, spots end
  end
  d.nav = nav
  local C = rawget(_G, "DBCollector")
  if type(C.Nav) == "function" then pcall(C.Nav, C, nav) end
  S.handed = nav.at
  return true
end

I:On("IN_READY", function()
  S:Import()
  -- (the collector loads its saved data with its own addon; give it a moment, then hand over)
  I.After(8, function() S:Import(); S:Hand() end)
end)
I:On("PLAYER_LOGOUT", function() pcall(S.Import, S); pcall(S.Hand, S) end)
-- a flight you timed (Travel.lua) is new data straight away
I:On("IN_LANDED", function() I.After(1, function() pcall(S.Hand, S) end) end)

I:Command("data", "what EverArrow knows about the ground, and whether it reaches ForeverDB", function()
  S:Import(true)
  local st = S:CollectorState()
  if st == "none" then
    I:Print("ForeverDB's collector isn't installed: the data stays on this PC.")
  elseif st == "off" then
    I:Print("ForeverDB's collector is switched off (/dbc on): the data stays on this PC.")
  elseif S:Hand() then
    I:Print("Handed to ForeverDB's collector: it goes to the database with your next sync.")
  end
end)
