-- EverArrow objectives: following a quest's kill / collect spots (Questicus' Spots.lua rules, living here
-- for every addon now).
--  * A tracked quest isn't one spot: every open objective has spawn spots. Where they come from:
--      Questie's own spots when Questie is installed and knows the quest (the icons it shows),
--      else ForeverDB (the quest's creatures / objects and their spawns).
--    RestedXP: the spot its own arrow points at is followed as it moves from step to step.
--  * The arrow goes to the closest open spot and then STAYS with it until you get there (or it is used
--    up): another spot only takes over when it is right beside you while yours is still far off.
--  * A spot where you just got progress, or that you reached with its creature not in sight, goes on
--    cooldown at once (the respawn timer starts) and the arrow moves to the next one - no standing about. Reaching a spot never ends the leading - only the
--    objective being done does (then the next objective's spots, then where the game says to hand in).
--  * One of the quest's creatures in sight (its name plate up) or targeted: a green arrow bobs above
--    THAT creature (on its name plate) and the big arrow says it is right there, and no spot is called empty meanwhile (O.Sight, Track.lua).
--  * The cooldown is the respawn time: what this account measured (EverArrowCollect.resp), else what
--    everyone measured (ForeverDB's resp), else 1 minute. A spot on cooldown seen with its mob back is
--    a new measurement; EverArrowCollect.resp travels to ForeverDB with the rest (Share.lua).
local I = EverArrow
local D, TK = I.Data, I.Track
local O = {}
I.Objectives = O

local EXACT, EXACT_O = 6, 4        -- yards: standing on the marker (creature / object)
local STUCK = 14                   -- yards: can't get closer and standing still
local NEAR = 60                    -- yards: progress here counts for the spot
local ARRIVE = 25                  -- yards: close enough to see whether a cooled spot's mob is back
local SCAN_C, SCAN_O = 2.5, 1.5    -- seconds of looking before a spot counts as empty (creature with name plates off / object)
local SEE = 18                     -- yards: used when the game won't say how far name plates show
local SEE_MARGIN = 2               -- yards inside the name plate distance, so one standing on the pin has its plate up
local SCAN_SEE = 0.4               -- seconds for its name plate to show up before the spot counts as empty
local FALLBACK = 300               -- seconds: respawn nobody has measured (most of the world is about 5 minutes;
                                   -- shorter sent you back to spots that were still empty)
local SIDE, FARCUR = 25, 80        -- only a spot this close to you takes over from one still this far away
local CAL_LEAVE, CAL_MAX = 80, 1200 -- timing a respawn: walk this far off / wait this long and it is called off
local MIN_RESP, MAX_RESP = 20, 3600
local MAX_SPOTS = 400

local function now() return time and time() or 0 end
local function cds()
  if not I.char then return {} end
  I.char.spotcd = type(I.char.spotcd) == "table" and I.char.spotcd or {}
  return I.char.spotcd
end
local function keyOf(e)
  return ("%s:%d:%d:%d"):format(tostring(e.key or "?"), e.pt.i or 0, math.floor(e.pt.x / 5), math.floor(e.pt.y / 5))
end

O.SpotKey = keyOf
-- ------------------------------------------------------------------ respawn timers
function O.Respawn(src)
  local own = src and type(EverArrowCollect) == "table" and type(EverArrowCollect.resp) == "table" and EverArrowCollect.resp[src]
  local shared = src and D.db and D.db.resp and D.db.resp[src]
  if type(shared) == "table" then shared = shared.s and shared.n and shared.n > 0 and shared.s / shared.n or shared[1] end
  if type(shared) ~= "number" then shared = nil end
  if type(own) == "table" and (own.n or 0) > 0 and type(own.s) == "number" then
    local t = own.s / own.n
    if shared and own.n < 3 then t = (t * own.n + shared * 3) / (own.n + 3) end
    return t, "yours"
  end
  if shared then return shared, "ForeverDB" end
  return FALLBACK, "not timed yet"
end
-- (timers run out while you're away, and a spot nobody comes back to is never looked at again: gone at login)
function O.SweepTimers()
  local c, t = cds(), now()
  for k, e in pairs(c) do if type(e) ~= "table" or type(e.u) ~= "number" or e.u <= t then c[k] = nil end end
end
local function measured(src, secs)
  if not src or secs < MIN_RESP or secs > MAX_RESP then return end
  if not (type(EverArrowCollect) == "table" and I.db and I.db.collect ~= false) then return end
  EverArrowCollect.resp = type(EverArrowCollect.resp) == "table" and EverArrowCollect.resp or {}
  local r = EverArrowCollect.resp[src]
  if type(r) ~= "table" then r = { s = 0, n = 0 }; EverArrowCollect.resp[src] = r end
  -- (a shorter time than known so far is the real one: some other of them was killed in between)
  if r.n > 0 and secs > (r.s / r.n) * 2.5 then return end
  r.s, r.n, r.t = (r.s or 0) + secs, (r.n or 0) + 1, now()
  I:Debug(("respawn of %s measured: %d s"):format(src, secs))
end
function O.OnCooldown(e)
  local c = cds()[keyOf(e)]
  if not c then return false end
  if c.u <= now() then cds()[keyOf(e)] = nil return false end
  return true, c
end
function O.Cool(e, why, secs)
  secs = secs or O.Respawn(e.key)
  cds()[keyOf(e)] = { u = now() + secs, t = now(), w = why }
end

-- ------------------------------------------------------------------ where a quest's spots come from
local function objectives(qid)
  if C_QuestLog and C_QuestLog.GetQuestObjectives then
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
    if ok and type(list) == "table" then return list end
  end
  return nil
end
local function srcKey(kind, id, name)
  if kind == "monster" then return "c" .. id end
  if kind == "object" then return "o" .. id end
  local n = D.db and D.db.npc and D.db.npc[id]
  if n and (not name or n[1] == name) then return "c" .. id end
  local ob = D.db and D.db.obj and D.db.obj[id]
  if ob and (not name or ob[1] == name) then return "o" .. id end
  return "c" .. id
end
-- Questie's own spots for a quest. Two ways in, both Questie's data:
--   1. what it has already worked out for its icons: quest.Objectives[i].spawnList[id] = { Id, Name,
--      TooltipKey = "m_123" / "o_45", Spawns = { [areaId] = { { x, y }, ... } } } (+ SpecialObjectives)
--   2. when that list isn't filled in (Questie fills it as it draws): straight from its database, the way
--      it does itself - quest.ObjectiveData[i] = { Type = "monster" / "object" / "item", Id }, an item's
--      QuestieDB:GetItem(id).Sources = { { Type, Id }, ... }, spawns by QueryNPCSingle / QueryObjectSingle.
-- O.questieWhy says what happened the last time (shown by /everarrow spots).
local function fromQuestie(qid, out)
  local QL = rawget(_G, "QuestieLoader")
  if not (type(QL) == "table" and QL.ImportModule) then O.questieWhy = "Questie isn't installed" return 0 end
  local ok, QDB = pcall(QL.ImportModule, QL, "QuestieDB")
  local ok2, ZDB = pcall(QL.ImportModule, QL, "ZoneDB")
  if not (ok and ok2 and type(QDB) == "table" and type(ZDB) == "table" and QDB.GetQuest) then O.questieWhy = "Questie's database isn't ready" return 0 end
  local okq, quest = pcall(QDB.GetQuest, qid)
  if not (okq and type(quest) == "table") then O.questieWhy = "Questie doesn't know quest " .. tostring(qid) .. (okq and "" or (" (" .. tostring(quest) .. ")")) return 0 end
  local n, noMap, lists = 0, 0, 0
  local function addSpawns(spawns, key, name, oi, o)
    for areaId, spots in pairs(type(spawns) == "table" and spawns or {}) do
      local okm, map = pcall(ZDB.GetUiMapIdByAreaId, ZDB, areaId)
      if okm and type(map) == "number" and type(spots) == "table" then
        for _, xy in pairs(spots) do
          if n < MAX_SPOTS and type(xy) == "table" and type(xy[1]) == "number" and type(xy[2]) == "number" and xy[1] >= 0 and xy[2] >= 0 then
            local inst, wx, wy = D:WorldPos(map, xy[1] / 100, xy[2] / 100)
            if inst then
              n = n + 1
              out[#out + 1] = { obj = oi, key = key, name = name, pt = { i = inst, x = wx, y = wy, m = map, mx = xy[1] / 100, my = xy[2] / 100 }, o = o }
            else
              noMap = noMap + 1
            end
          end
        end
      else
        noMap = noMap + 1
      end
    end
  end
  local function keyFor(sd, kind, id)
    local tk = type(sd) == "table" and sd.TooltipKey
    if type(tk) == "string" then
      local p, num = tk:match("^(%a)_(%d+)$")
      if p == "m" then return "c" .. num elseif p == "o" then return "o" .. num end
    end
    return srcKey(kind, id, type(sd) == "table" and sd.Name or nil)
  end
  -- straight from Questie's database
  local function direct(kind, id, oi, o)
    if type(id) ~= "number" then return end
    if kind == "monster" and QDB.QueryNPCSingle then
      local a, name = pcall(QDB.QueryNPCSingle, id, "name")
      local b, spawns = pcall(QDB.QueryNPCSingle, id, "spawns")
      if b then addSpawns(spawns, "c" .. id, a and name or nil, oi, o) end
    elseif kind == "object" and QDB.QueryObjectSingle then
      local a, name = pcall(QDB.QueryObjectSingle, id, "name")
      local b, spawns = pcall(QDB.QueryObjectSingle, id, "spawns")
      if b then addSpawns(spawns, "o" .. id, a and name or nil, oi, o) end
    elseif kind == "item" and QDB.GetItem then
      local a, item = pcall(QDB.GetItem, QDB, id)
      if a and type(item) == "table" and type(item.Sources) == "table" then
        for _, src in pairs(item.Sources) do
          if type(src) == "table" and src.Type ~= "item" then direct(src.Type, src.Id, oi, o) end
        end
      end
    end
  end
  local function take(list, special)
    for oi, o in pairs(type(list) == "table" and list or {}) do
      if type(o) == "table" then
        local idx = (not special and type(oi) == "number") and oi or nil
        local before = n
        if type(o.spawnList) == "table" and next(o.spawnList) ~= nil then
          lists = lists + 1
          for id, sd in pairs(o.spawnList) do
            if type(sd) == "table" and type(sd.Spawns) == "table" then
              addSpawns(sd.Spawns, keyFor(sd, o.Type, sd.Id or id), sd.Name, idx, o)
            end
          end
        end
        if n == before and not special then
          local od = type(quest.ObjectiveData) == "table" and quest.ObjectiveData[o.Index or oi] or o
          if type(od) == "table" then direct(od.Type or o.Type, od.Id or o.Id, idx, o) end
        end
      end
    end
  end
  take(quest.Objectives, false)
  take(quest.SpecialObjectives, true)
  -- (a quest Questie knows but hasn't set up yet - not in its log pass: its plain objective list)
  if n == 0 and type(quest.ObjectiveData) == "table" then
    for oi, od in pairs(quest.ObjectiveData) do
      if type(od) == "table" then direct(od.Type, od.Id, type(oi) == "number" and oi or nil, nil) end
    end
  end
  O.questieWhy = ("Questie: %d spots (%d of its lists filled in, %d places it has that the map couldn't place)"):format(n, lists, noMap)
  return n
end
local function fromForeverDB(qid, out, points)
  -- (points: a creature's / object's spots by key - D:Points, the open world's; a dungeon's own from Dungeon.lua)
  points = points or function(key) return D:Points(key) end
  local qx = D.db and D.db.qx and D.db.qx[qid]
  if type(qx) ~= "table" then return 0 end
  local n, oi = 0, 0
  local function ids(list, prefix)
    for _, e in ipairs(type(list) == "table" and list or {}) do
      oi = oi + 1
      local group = type(e) == "table" and e or { e }
      -- ({ id, count } or { id, id, ... } - numbers that are ids of a known creature / object)
      for gi, id in ipairs(group) do
        local known = type(id) == "number" and D.db[prefix == "c" and "npc" or "obj"] and D.db[prefix == "c" and "npc" or "obj"][id]
        if known and (gi == 1 or type(e) ~= "table" or #group > 2) then
          local key = prefix .. id
          for _, pt in ipairs(points(key)) do
            if n < MAX_SPOTS then
              n = n + 1
              out[#out + 1] = { obj = oi, key = key, name = type(known) == "table" and known[1] or nil, pt = pt }
            end
          end
        end
      end
    end
  end
  ids(qx[8], "c")
  ids(qx[9], "o")
  -- items to collect: the creatures / objects that drop them (ForeverDB drop / odrop: { source, chance
  -- per 10000, ... }), the likeliest few. The spot belongs to the quest log line that names the ITEM.
  local function droppers(item, tbl, prefix, names)
    local list = D.db[tbl] and D.db[tbl][item]
    if type(list) ~= "table" then return end
    local src = {}
    for j = 1, #list - 1, 2 do src[#src + 1] = { id = list[j], ch = tonumber(list[j + 1]) or 0 } end
    table.sort(src, function(a, b) return a.ch > b.ch end)
    local iname = D.db.item and D.db.item[item] and D.db.item[item][1]
    for k = 1, math.min(#src, 8) do
      local s = src[k]
      -- (a drop too rare to send anyone after, when there are better ones)
      if k == 1 or s.ch == 0 or s.ch >= src[1].ch * 0.2 then
        local known = D.db[names] and D.db[names][s.id]
        local key = prefix .. s.id
        for _, pt in ipairs(points(key)) do
          if n < MAX_SPOTS then
            n = n + 1
            out[#out + 1] = { key = key, name = type(known) == "table" and known[1] or nil, match = iname, pt = pt }
          end
        end
      end
    end
  end
  for _, e in ipairs(type(qx[10]) == "table" and qx[10] or {}) do
    local item = type(e) == "table" and e[1] or e
    if type(item) == "number" then
      droppers(item, "drop", "c", "npc")
      droppers(item, "odrop", "o", "obj")
    end
  end
  -- (extra objective targets: "c123" / "o45")
  for _, key in ipairs(type(qx[23]) == "table" and qx[23] or {}) do
    if type(key) == "string" then
      for _, pt in ipairs(points(key)) do
        if n < MAX_SPOTS then n = n + 1; out[#out + 1] = { key = key, pt = pt } end
      end
    end
  end
  return n
end

-- Which line of the quest log a helper's place belongs to (user 2027-01-01, "Objectives" under "Valuable Vantages": "should it not say the vial that
-- needs placed there?"). The game doesn't tell, so only what is certain, no guess by their order:
-- 1. looked up, by a word of the line (Valuable Vantages: the spots in ForeverDB against a guide's coordinates for each vial, 2027-01-01)
local WORDS = { [98095] = { c270573 = "Western", c270574 = "Northern", c270575 = "Southern" } }
-- 2. the only line that names nobody and nothing else of this quest's
function O.HelperLine(qid, key)
  if type(qid) ~= "number" or not D:Helper(key) then return nil end
  local list = objectives(qid)
  if not list or #list == 0 then return nil end
  local function text(oi)
    local t = type(list[oi]) == "table" and list[oi].text
    return type(t) == "string" and not I.Secret(t) and t ~= "" and t or nil
  end
  local word, hit = WORDS[qid] and WORDS[qid][key], nil
  if word then
    for oi = 1, #list do
      local t = text(oi)
      if t and t:find(word, 1, true) then if hit then return nil end hit = oi end
    end
    return hit, hit and text(hit)
  end
  local qx = D.db.qx and D.db.qx[qid]
  if type(qx) ~= "table" then return nil end
  local mine, names = false, {}
  for f, kind in pairs({ [8] = "c", [9] = "o", [10] = "i" }) do
    for _, e in ipairs(type(qx[f]) == "table" and qx[f] or {}) do
      for k, id in ipairs(type(e) == "table" and e or { e }) do
        -- (a thing to bring: its number comes after it)
        if type(id) == "number" and (kind ~= "i" or k == 1) then
          local own = kind .. id
          if own == key then mine = true end
          local rec = kind == "c" and D.db.npc[id] or kind == "o" and D.db.obj and D.db.obj[id] or kind == "i" and D.db.item and D.db.item[id]
          if kind == "i" or not D:Helper(own) then names[#names + 1] = type(rec) == "table" and rec[1] or nil end
        end
      end
    end
  end
  if not mine then return nil end
  -- (others in it, and one line only: that may be theirs, in words of its own)
  if #names > 0 and #list < 2 then return nil end
  for oi = 1, #list do
    local t = text(oi)
    if not t then return nil end
    local known = false
    for _, n in ipairs(names) do if t:find(n, 1, true) then known = true break end end
    if not known then if hit then return nil end hit = oi end
  end
  return hit, hit and text(hit)
end
-- the line to show for what is being led to, without its count when it's a single thing ("Western vial placed"), or nil
local lineAt, lineOf, lineIs = -10, nil, nil
function O.TargetLine()
  local t = I.GetTarget and I:GetTarget()
  local key = t and t.helper and (t.key or t.mob)
  if not key then return nil end
  local at = GetTime and GetTime() or 0
  if lineOf == t and at - lineAt < 0.5 then return lineIs end
  lineOf, lineAt, lineIs = t, at, nil
  local d = type(t.data) == "table" and t.data or nil
  local found
  for _, q in ipairs(t.source == "quest" and { t.data } or d and type(d.quests) == "table" and d.quests or {}) do
    local _, text = O.HelperLine(tonumber(q), key)
    -- (the same helper in two of your quests: whose line?)
    if text then if found then return nil end found = text end
  end
  if found then lineIs = found:gsub("^%s*%d+/1%s+", ""):gsub("%s*:%s*%d+/1%s*$", "") end
  return lineIs
end
-- (the game's invisible helpers have no name to show: after the lines they belong to are found by it)
local function unname(qid, entries)
  for _, e in ipairs(entries) do if D:Helper(e.key) then e.helper, e.name = true, nil; e.obj = e.obj or O.HelperLine(qid, e.key) end end
end
-- which line of the quest log each ForeverDB spot belongs to: the line that names its creature / object / item
local function tie(qid, entries)
  local list = objectives(qid)
  for _, e in ipairs(entries) do
    e.obj = nil
    local word = e.match or e.name
    if list and word then
      for oi, ob in ipairs(list) do
        local text = type(ob) == "table" and ob.text
        if type(text) == "string" and not I.Secret(text) and text:find(word, 1, true) then e.obj = oi break end
      end
    end
  end
end
-- (inside a dungeon - Dungeon.lua: ForeverDB's spots, in the instance's own coordinates - points(key) gives them;
-- Questie puts a dungeon's mobs at its entrance outside) -> entries { key, name, pt, obj } or nil
function O.ForeverSpots(qid, points)
  if not D:Load() then return nil end
  local entries = {}
  if fromForeverDB(qid, entries, points) == 0 then return nil end
  tie(qid, entries)
  unname(qid, entries)
  return entries
end

local st                       -- what is being followed: { qid, entries, from, cur, title, prog = { [oi] = n }, ... }
local function build(qid)
  if not D:Load() then return nil end
  local entries = {}
  local from = "Questie"
  local n = fromQuestie(qid, entries)
  if n == 0 then
    from = "ForeverDB"
    n = fromForeverDB(qid, entries)
    -- (which line of the quest log a spot belongs to: the line that names its creature / object)
    tie(qid, entries)
  end
  if n == 0 then return nil end
  unname(qid, entries)
  -- (spots your characters found somebody at that the data hasn't got: Sightings.lua)
  local SI = I.Sightings
  local done = {}
  for k = 1, SI and #entries or 0 do
    local e = entries[k]
    local id = tostring(e.key) .. ":" .. tostring(e.obj)
    if type(e.key) == "string" and not done[id] then
      done[id] = true
      for _, p in ipairs(SI.New(e.key)) do
        local known = false
        for _, o in ipairs(entries) do
          if o.key == e.key and o.obj == e.obj and o.pt.i == p.i and (o.pt.x - p.x) ^ 2 + (o.pt.y - p.y) ^ 2 <= 900 then known = true break end
        end
        if not known then entries[#entries + 1] = { obj = e.obj, key = e.key, name = e.name, helper = e.helper, o = e.o, pt = { i = p.i, x = p.x, y = p.y } } end
      end
    end
  end
  -- (a spot several characters found nobody at is left out - never his last one)
  for k = SI and #entries or 0, 1, -1 do
    local e = entries[k]
    if O.Fixed(e.key) and not O.OnlySpot(entries, e) and SI.Removed(e.key, e.pt) then table.remove(entries, k) end
  end
  local title = "Quest"
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, t = pcall(C_QuestLog.GetTitleForQuestID, qid)
    if ok and type(t) == "string" and not I.Secret(t) then title = t end
  end
  -- (what each line of the quest log stands at now, so the next change is seen as progress)
  local prog = {}
  for oi, ob in ipairs(objectives(qid) or {}) do
    if type(ob) == "table" then prog[oi] = tonumber(ob.numFulfilled) end
  end
  return { qid = qid, entries = entries, from = from, title = title, prog = prog }
end
-- which objectives still need doing: [index] = true (nil list = can't tell: all open)
local function openObjectives(s)
  local list = objectives(s.qid)
  if not list then return nil end
  local open, any = {}, false
  for oi, o in ipairs(list) do
    if type(o) == "table" and not o.finished then open[oi] = true; any = true end
  end
  return open, any, list
end
local function entryOpen(e, open, any)
  if e.obj then
    if open then return open[e.obj] == true end
    return true
  end
  -- (Questie's special objectives: its own count when it has one)
  local o = e.o
  if type(o) == "table" and o.Needed and o.Collected then return o.Needed ~= o.Collected end
  -- a spot that couldn't be tied to one line of the quest log: open while anything is left to do
  if open then return any == true end
  return true
end

-- ------------------------------------------------------------------ choosing
local function choose(s, here)
  local open, any = openObjectives(s)
  if open and not any then
    -- the log says every objective is done; only Questie's special ones could be left
    local special
    for _, e in ipairs(s.entries) do if not e.obj and e.o and entryOpen(e, open, any) then special = true break end end
    if not special then return nil, "done" end
  end
  local best, bd, soon, su
  s.need = s.need or {}
  s.names = s.names or {}
  wipe(s.need)
  for _, e in ipairs(s.entries) do
    if entryOpen(e, open, any) then
      if type(e.key) == "string" and e.key:sub(1, 1) == "c" and not e.helper then s.need[e.key] = true; s.names[e.key] = e.name end
      local cool, c = O.OnCooldown(e)
      local d = here and D.Dist(here, e.pt) or D.FAR
      if cool then
        if not su or c.u < su then soon, su = e, c.u end
      elseif not bd or d < bd then
        best, bd = e, d
      end
    end
  end
  if not best then
    if soon then return soon, "waiting" end           -- everything is on cooldown: the one back first
    return nil, "done"
  end
  -- (no flip-flopping: you finish the walk to the one you are heading for. Another only takes over when
  -- it is right beside you while yours is still far off)
  local cur = s.cur
  if cur and cur ~= best and here and entryOpen(cur, open, any) and not O.OnCooldown(cur) then
    local dc = D.Dist(here, cur.pt)
    if not (bd <= SIDE and dc >= FARCUR) then best = cur end
  end
  return best, "open"
end

-- what the line asks for (the sign on the maps: Track.lua's TK.Mark)
local LINE = { monster = "kill", player = "kill", item = "loot", object = "use" }
local function lineWhat(qid, e)
  local ok, list = pcall(function() return C_QuestLog.GetQuestObjectives(qid) end)
  local o = ok and type(list) == "table" and list[e.obj or (#list == 1 and 1) or 0]
  local t = type(o) == "table" and o.type
  return type(t) == "string" and not I.Secret(t) and LINE[t] or nil
end
local function point(s, e, quiet)
  s.cur, s.at, s.seenAt, s.stillAt = e, nil, nil, nil
  local label = e.name and (s.title .. ": " .. e.name) or s.title
  -- (no creature key on the target: Track.lua lights and measures the name plate of a target creature,
  -- which is only allowed for friendly NPCs - quest mobs are hostile and their plates restricted)
  I:SetTarget({ source = "quest", pt = e.pt, title = label, quest = s.title, goal = e.name, nopin = true, stay = true, quiet = quiet, data = s.qid, spot = keyOf(e),
    what = lineWhat(s.qid, e), mob = type(e.key) == "string" and e.key:sub(1, 1) == "c" and e.key or nil })      -- (Patrol.lua: one that walks a route)
end

-- ------------------------------------------------------------------ is it there?
local UNITS = { "target", "mouseover" }
for k = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. k end
local function present(src)
  for k = 1, #UNITS do
    local u = UNITS[k]
    if I.UnitKey(u) == src then
      local ok, dead = pcall(UnitIsDead, u)
      if not (ok and not I.Secret(dead) and dead == true) then return true end
    end
  end
  return false
end

-- Somebody who is always there: friendly to you, or neutral with a service or a quest (user 2026-12-23: "there should
-- be a safe guard for npc that clearly will always be there"; R-12 from the Questicus chat, its rule too). He has no
-- ENEMY name plate, so seeing none from afar says nothing: his spot is only judged standing at it, and never called
-- empty when it is the only one he has.
local SCAN_F = 6                   -- seconds beside it before one of his several spots counts as empty
local givers, giversOf
function O.Fixed(key)
  local id = type(key) == "string" and key:sub(1, 1) == "c" and tonumber(key:sub(2))
  local db = D.db
  local side = id and db and db.nfac and db.nfac[id]
  if type(side) ~= "string" then return false end
  if side ~= "AH" then return side == (I.player and I.player.faction) end
  if db.nsvc and db.nsvc[id] then return true end
  if not givers or giversOf ~= db then
    givers, giversOf = {}, db
    for _, t in ipairs({ db.qg or {}, db.qe or {} }) do
      for _, l in pairs(t) do
        for _, k in ipairs(type(l) == "table" and l or { l }) do
          local c = tonumber(tostring(k):match("^c(%d+)$"))
          if c then givers[c] = true end
        end
      end
    end
  end
  return givers[id] == true
end
O.FIXED_WAIT = SCAN_F
-- is he in front of you: talking to him, or the one the game would let you talk to
local TALK = { "npc", "softinteract", "softfriend" }
function O.Beside(key)
  for _, u in ipairs(TALK) do if I.UnitKey(u) == key then return true end end
  return false
end
-- the only spot of its creature in the list, and no one else does for the same objective ("Punish 5 Deathguards":
-- twenty of them with one spot each - on to the next when one is away)
function O.OnlySpot(entries, e)
  for _, o in ipairs(entries) do
    if o ~= e and (o.key == e.key or (e.obj and o.obj == e.obj)) then return false end
  end
  return true
end
-- his only spot: there he stays, unless several characters have found nobody at it (Sightings.lua)
function O.Stays(entries, e)
  return O.OnlySpot(entries, e) and not (I.Sightings and I.Sightings.Removed(e.key, e.pt))
end
-- O.Fixed, as far as this list goes: with this many spots it's a mob ForeverDB has on the wrong side (Dreamwater Vicejaw
-- is "Horde" in its data), judged like any other
local MANY = 30
function O.FixedAt(entries, e)
  if not O.Fixed(e.key) then return false end
  local n = 0
  for _, o in ipairs(entries) do if o.key == e.key then n = n + 1 end end
  return n <= MANY
end

local function platesOn()
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not f then return false end
  local ok, v = pcall(f, "nameplateShowEnemies")
  return ok and tostring(v) == "1"
end
-- how far the game shows name plates (its own setting): being this close to a spot's pin means what
-- stands round the pin would have its plate on screen - that is the distance a spot is judged from
local rangeAt, rangeVal = -10, SEE
local function plateRange()
  local t = GetTime and GetTime() or 0
  if t - rangeAt < 5 then return rangeVal end
  rangeAt = t
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  local v
  if f then
    local ok, s = pcall(f, "nameplateMaxDistance")
    v = ok and tonumber(s) or nil
  end
  if v and v >= 10 and v <= 100 then rangeVal = v - SEE_MARGIN else rangeVal = SEE end
  return rangeVal
end
O.PlateRange = plateRange
O.PlatesOn = function() return platesOn() end
O.Present = function(src) return present(src) end
O.KeyOf = keyOf
-- picking something up / opening it: not the moment to call the spot empty
local function busy()
  if UnitCastingInfo and UnitCastingInfo("player") then return true end
  if UnitChannelInfo and UnitChannelInfo("player") then return true end
  if LootFrame and LootFrame.IsShown and LootFrame:IsShown() then return true end
  return false
end

-- ------------------------------------------------------------------ one of them in sight
-- WoW Forever gives addons no position for a creature, and its name plates are restricted: an addon may
-- not measure where a plate is (blocked, reported as taint), so no arrow on the screen can be turned
-- towards it. Questicus' rule (Arrow.lua / Spots.lua / Marks.lua): the mob in view gets a skull on its own
-- name plate (a frame hung ON the plate is allowed - only measuring it isn't), the big arrow stops pointing
-- and says "<mob> in view - go for the skull" ("- your target" when you have it targeted, Track.lua). Mobs someone else has
-- tagged don't count; your target and soft target count first.
local sight = { at = -1 }
local marks = {}                -- plate -> our marker frame on it
local function liveNeeded(u, need)
  local k = I.UnitKey(u)
  if not (k and need[k]) then return nil end
  local ok, dead = pcall(UnitIsDead, u)
  if ok and not I.Secret(dead) and dead == true then return nil end
  if UnitIsTapDenied then
    local ok2, taken = pcall(UnitIsTapDenied, u)
    if ok2 and not I.Secret(taken) and taken == true then return nil end              -- (someone else's)
  end
  return k
end
-- (how far a creature is isn't asked for: CheckInteractDistance is blocked for one you can attack and in a fight - T-0015)
local function plateOf(u)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, u)
  if ok and type(p) == "table" then return p end
end
-- (R-20, user 2026-12-26: "the raid marker isn't lining up with the one from ever arrow, these addons should talk so they match up": on a plate Toque
-- draws the skull goes where Toque puts the raid mark, beside one that's already there -> region, how far to the side, its size)
local function toqueSpot(plate)
  local TA = rawget(_G, "ToqueAPI")
  local fn = type(TA) == "table" and TA.MarkAnchor
  if type(fn) ~= "function" then return nil end
  local ok, region, dx, size = pcall(fn, plate)
  if not (ok and type(region) == "table") then return nil end
  return region, tonumber(dx) or 0, tonumber(size)
end
local BOB = { 0, 2, 4, 5, 6, 5, 4, 2, 0, -1, -1, 0 }
local function marker(plate)
  local m = marks[plate]
  if m then return m end
  m = CreateFrame("Frame", nil, plate)          -- (anchored to the plate, never measured)
  m:SetSize(26, 26)
  m:SetFrameStrata("HIGH")
  m.tex = m:CreateTexture(nil, "OVERLAY")
  m.tex:SetAllPoints()
  m.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")     -- (the skull, as in Questicus)
  m.glow = m:CreateTexture(nil, "BACKGROUND")
  m.glow:SetTexture(I.MEDIA .. "glow")
  m.glow:SetPoint("CENTER")
  m.glow:SetSize(44, 44)
  m.glow:SetVertexColor(1, 1, 1, 0.35)
  m.plate = plate
  m.t = 0
  m:SetScript("OnUpdate", function(s, el)
    s.t = (s.t + el) % 1.2
    local up = BOB[math.floor(s.t / 0.1) + 1]
    local region, dx, size = toqueSpot(s.plate)
    local w = region and size and size > 0 and size + 8 or 26
    if s.w ~= w then s.w = w; s:SetSize(w, w); s.glow:SetSize(w * 1.7, w * 1.7) end
    s:ClearAllPoints()
    if region then s:SetPoint("CENTER", region, "CENTER", dx, up) else s:SetPoint("BOTTOM", s.plate, "TOP", 0, 14 + up) end
  end)
  marks[plate] = m
  return m
end
local function showMarker(plate)
  for p, m in pairs(marks) do if p ~= plate then m:Hide() end end
  if plate then
    local ok = pcall(function() marker(plate):Show() end)
    if not ok then for _, m in pairs(marks) do m:Hide() end end
  end
end
O.HideMarker = function() showMarker(nil) end
O.Busy = function() return busy() end
-- unit, name, targeted: the needed creature you are looking at (target / soft target / mouseover first,
-- else one with its plate up)
local FIRST = { "target", "softenemy", "mouseover" }
function O.Sight()
  -- (a quest's spots, or a set of spots another addon handed over - Spots.lua, EverArrow:FollowSpots)
  local sp = I.Spots and I.Spots.State and I.Spots.State()
  if not ((st and st.need) or (sp and sp.need)) then return nil end
  local t = GetTime and GetTime() or 0
  if t - sight.at < 0.25 then
    if sight.unit then return sight.unit, sight.name, sight.unit == "target" end
    return nil
  end
  sight.at, sight.unit, sight.name = t, nil, nil
  local tg = I.GetTarget and I:GetTarget()
  local s
  if st and st.need and tg and tg.source == "quest" and tg.data == st.qid then s = st
  elseif sp and sp.need and tg and tg.source == sp.source and tg.data == sp.data then s = sp end
  if not s then showMarker(nil) return nil end
  local need = s.need
  local k, u
  for _, fu in ipairs(FIRST) do
    k = liveNeeded(fu, need)
    if k then u = fu break end
  end
  if not u then
    for n = 1, 40 do
      local nu = UNITS[n + 2]
      k = liveNeeded(nu, need)
      if k and plateOf(nu) then u = nu break end
    end
  end
  if not u then showMarker(nil) return nil end
  sight.unit, sight.name = u, s.names[k]
  -- (Questicus' own marks already put a skull / X on its quest mobs: no second one)
  local QQ = rawget(_G, "Questicus")
  local theirs = QQ and QQ.Marks and QQ.db
  showMarker(I.db and I.db.mark ~= false and not theirs and plateOf(u) or nil)
  return sight.unit, sight.name, u == "target"
end
I:On("IN_STOPPED", function() showMarker(nil) end)
I:On("NAME_PLATE_UNIT_REMOVED", function() sight.at = -1 end)
I:On("PLAYER_TARGET_CHANGED", function() sight.at = -1 end)

-- ------------------------------------------------------------------ timing a respawn on the spot
-- You just killed one whose respawn nobody has timed: EverArrow offers to wait there with you. Say yes
-- and it counts from the kill until the creature is back in sight, saves that as the real timer
-- (EverArrowCollect.resp) and hands it to ForeverDB's collector. Settings: "Offer to time respawns".
local asked = {}                -- [src] = true: offered this session
local calFrame
local function clock(s) s = math.max(0, math.floor(s + 0.5)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end
local function calBuild()
  local T = I.T
  local f = CreateFrame("Frame", "EverArrowRespawn", UIParent)
  calFrame = f
  f:SetSize(330, 92)
  -- (a movable element of its own: EverArrow's layout mode and EllesmereUI's Unlock Mode - "Objective pop-up")
  local pc = O.PopupCfg()
  f:SetScale(pc.scale or 1)
  T.Place(f, pc.at, "TOP", 0, -260)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local left, top = s:GetLeft(), s:GetTop()
    if left and top then O.PopupCfg().at = { "TOPLEFT", left, top - (UIParent:GetHeight() or 900) / (O.PopupCfg().scale or 1) } end
  end)
  T.Panel(f, true)
  f.head = T.Text(f, 12, T.c.gold)
  f.head:SetPoint("TOPLEFT", 12, -10)
  f.head:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  f.head:SetJustifyH("LEFT"); f.head:SetWordWrap(false)
  f.text = T.Text(f, 11, T.c.text)
  f.text:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -4)
  f.text:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  f.text:SetJustifyH("LEFT"); f.text:SetWordWrap(true)
  f.yes = T.Button(f, "Wait and time it", 130, 22, true)
  f.yes:SetPoint("BOTTOMLEFT", 12, 10)
  f.no = T.Button(f, "No", 70, 22, true)
  f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)
  f.never = T.Button(f, "Don't ask", 86, 22, true)
  f.never:SetPoint("LEFT", f.no, "RIGHT", 8, 0)
  f.never.tip = "No more offers (settings: Offer to time respawns)"
  f:Hide()
end
function O.PopupCfg()
  I.db.popup = I.db.popup or {}
  if I.db.popup.scale == nil then I.db.popup.scale = 1 end
  return I.db.popup
end
function O.PopupFrame() if not calFrame then calBuild() end; return calFrame end
function O.PopupApply()
  if not calFrame then return end
  calFrame:SetScale(O.PopupCfg().scale or 1)
  if not O.popupPreview then I.T.Place(calFrame, O.PopupCfg().at, "TOP", 0, -260) end
end
-- the layout mode / Unlock Mode: an example on it
function O.PopupPreview(on)
  local f = O.PopupFrame()
  O.popupPreview = on and true or nil
  if on then
    f.head:SetText("No respawn timer for Example Boar yet")
    f.text:SetText("Wait here until it is back and EverArrow times it - saved for you and sent to ForeverDB.")
    f.yes:Show(); f.no:Show(); f.never:Show()
    f:EnableMouse(false)
    f:Show()
  else
    f:EnableMouse(true)
    O.PopupApply()
    if not (O.offer or (st and st.calib)) then f:Hide() end
  end
end
local function calEnd(msg)
  if st then st.calib = nil end
  O.offer = nil
  if calFrame then calFrame:Hide() end
  if msg then I:Print(msg) end
end
local function calStart(e, t0)
  if not st then return end
  st.calib = { e = e, t0 = t0, started = GetTime and GetTime() or 0 }
  O.offer = nil
  local f = calFrame
  f.head:SetText("Timing: " .. tostring(e.name or e.key))
  f.yes:Hide(); f.never:Hide()
  f.no.label:SetText("Stop")
  f.no:ClearAllPoints(); f.no:SetPoint("BOTTOMLEFT", 12, 10)
  f.no:SetScript("OnClick", function() calEnd("Stopped timing - nothing saved.") end)
  f:Show()
end
function O.MaybeCalibrate(e, t0)
  if not (I.db and I.db.calib ~= false) or not st or st.calib or O.offer then return end
  local src = e.key
  if type(src) ~= "string" or src:sub(1, 1) ~= "c" or e.helper or asked[src] then return end
  local _, who = O.Respawn(src)
  -- (more of them about: which one is back couldn't be told)
  if who ~= "not timed yet" or not platesOn() or present(src) then return end
  asked[src] = true
  if not calFrame then calBuild() end
  local f = calFrame
  local offer = { e = e, t0 = t0, at = GetTime and GetTime() or 0 }
  O.offer = offer
  -- (no answer: no - also when the quest it belongs to is over meanwhile)
  I.After(21, function() if O.offer == offer then calEnd() end end)
  f.head:SetText("No respawn timer for " .. tostring(e.name or "this one") .. " yet")
  f.text:SetText("Wait here until it is back and EverArrow times it - saved for you and sent to ForeverDB.")
  f.yes:Show(); f.never:Show()
  f.no.label:SetText("No")
  f.no:ClearAllPoints(); f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)
  f.yes:SetScript("OnClick", function() calStart(e, t0) end)
  f.no:SetScript("OnClick", function() calEnd() end)
  f.never:SetScript("OnClick", function() I.db.calib = false; calEnd("No more offers to time respawns (settings: Offer to time respawns).") end)
  f:Show()
end
-- called from the tick; true while a timing is running (the arrow stays on that spot)
local function calTick(here)
  local o = O.offer
  if o and (GetTime and GetTime() or 0) - o.at > 20 then calEnd() end        -- (no answer: no)
  local c = st and st.calib
  if not c then return false end
  local e = c.e
  local waited = now() - c.t0
  local d = here.i == e.pt.i and D.Dist(here, e.pt) or D.FAR
  if d > CAL_LEAVE then calEnd("You walked off - the respawn of " .. tostring(e.name or e.key) .. " wasn't timed.") return false end
  if waited > CAL_MAX then calEnd("Not back after " .. I.Time(waited) .. " - timing called off.") return false end
  if waited >= MIN_RESP and present(e.key) then
    measured(e.key, waited)
    cds()[keyOf(e)] = nil
    if I.Share then pcall(I.Share.Hand, I.Share) end
    calEnd(("%s is back after %s - saved, and on its way to ForeverDB."):format(tostring(e.name or e.key), clock(waited)))
    return false
  end
  if calFrame then calFrame.text:SetText(clock(waited) .. " since it died - stay close until it is back in sight.") end
  if st.cur ~= e then point(st, e, true) end
  return true
end
function O:Timing() return st and st.calib ~= nil end

-- ------------------------------------------------------------------ following
-- Providers.lua asks this for the tracked quest; true = EverArrow is following its spots
function O:Follow(qid)
  if O.paused == qid then return false end
  if not st or st.qid ~= qid then
    if st then calEnd() end
    st = build(qid)
    if not st then return false end
  end
  local here = D:PlayerPos()
  local e, how = choose(st, here)
  if not e then calEnd(); st = nil return false end
  if st.cur ~= e then point(st, e, st.led) end
  st.led = true
  return true
end
function O:Drop() if st then calEnd() end; st = nil end
function O:Following() return st end

local function tick()
  if not st or I.OnTaxi() or not I.ready then return end
  local t = I:GetTarget()
  if not (t and t.source == "quest" and t.data == st.qid) then return end   -- (something else leads right now)
  local here = D:PlayerPos()
  if not here then return end
  if calTick(here) then return end             -- (timing a respawn: the arrow stays there)
  local cur = st.cur
  local tnow = GetTime and GetTime() or 0
  -- (along a patrol route: its spot in the data being empty says nothing - Patrol.lua)
  if cur and here.i == cur.pt.i and not t.patrol then
    local d = D.Dist(here, cur.pt)
    -- (an invisible helper never has a name plate: judged standing on the spot, as a thing is, and with time to do something there)
    local isC = type(cur.key) == "string" and cur.key:sub(1, 1) == "c" and not cur.helper
    -- a cooled spot seen with its mob back: that is how long it takes
    if isC and d <= math.max(ARRIVE, plateRange()) and present(cur.key) then
      local c = cds()[keyOf(cur)]
      if c and c.w == "progress" then
        -- (another of them stood there right after the kill: this one needn't be the one that came back)
        if not c.o then measured(cur.key, now() - c.t) end
        cds()[keyOf(cur)] = nil
      end
      st.at = nil
    else
      local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
      if I.Secret(speed) or type(speed) ~= "number" then speed = 0 end
      if speed > 0 then st.stillAt = nil else st.stillAt = st.stillAt or tnow end
      -- "there": with enemy name plates on, a creature's spot is judged from as far as the game shows
      -- name plates (measured from the pin): no plate of it = not there, move on at once. With plates off (or an object, which can't be
      -- seen by an addon) you have to stand on the marker a moment.
      local fixed = isC and O.FixedAt(st.entries, cur)
      local plates = isC and not fixed and platesOn()
      local reach = isC and (plates and plateRange() or EXACT) or EXACT_O
      local wait = isC and (fixed and SCAN_F or plates and SCAN_SEE or SCAN_C) or cur.helper and SCAN_F or SCAN_O
      local onIt = d <= reach or (isC and d <= STUCK and st.stillAt and tnow - st.stillAt >= 2)
      -- (one of the quest's creatures in sight anywhere: this isn't an empty place)
      if onIt and not (I.InCombat() and isC) and not busy() and not O.Sight()
        and not (fixed and (O.Beside(cur.key) or O.Stays(st.entries, cur))) then
        st.at = st.at or tnow
        if tnow - st.at >= wait and not O.OnCooldown(cur) then
          O.Cool(cur, "empty")                -- nothing here: on to the next one
          st.at = nil
        end
      else
        st.at = nil
      end
    end
  end
  local e, how = choose(st, here)
  if not e then
    -- every objective done: over to where the game says to go (the hand-in)
    calEnd()
    st = nil
    I:ClearTarget("quest")
    if I.Providers then I.Providers:ReadGame() end
    return
  end
  -- (another spot of the same patrolling creature is no other place to go)
  if t.patrol and st.cur and e ~= st.cur and e.key == st.cur.key then return end
  if e ~= st.cur then point(st, e, true) end
end

-- progress on an objective: the spot you are at is used up until it respawns
local function onProgress()
  if not st then return end
  local list = objectives(st.qid)
  if not list then return end
  local here = D:PlayerPos()
  for oi, o in ipairs(list) do
    local n = type(o) == "table" and tonumber(o.numFulfilled) or nil
    if n then
      local was = st.prog[oi]
      st.prog[oi] = n
      if was and n > was and here then
        local best, bd
        for _, e in ipairs(st.entries) do
          if e.obj == oi and e.pt.i == here.i and not O.OnCooldown(e) then
            local d = D.Dist(here, e.pt)
            if d <= NEAR and (not bd or d < bd) then best, bd = e, d end
          end
        end
        -- (a helper's line of the quest log isn't known by its name: the one you just did something at was this line's)
        local known = false
        for _, e in ipairs(st.entries) do if e.obj == oi then known = true break end end
        if not best and not known then
          for _, e in ipairs(st.entries) do
            if e.helper and not e.obj and e.pt.i == here.i then
              local d = D.Dist(here, e.pt)
              if d <= ARRIVE and (not bd or d < bd) then best, bd = e, d end
            end
          end
          if best then for _, e in ipairs(st.entries) do if e.key == best.key then e.obj = oi end end end
        end
        if best then
          O.Cool(best, "progress")
          local c = cds()[keyOf(best)]
          if c and type(best.key) == "string" and present(best.key) then c.o = true end
          O.MaybeCalibrate(best, now())
        end
      end
    end
  end
  pcall(tick)
end
I:On("QUEST_LOG_UPDATE", function() if st then I.Throttle("eaobj", 0.3, function() pcall(onProgress) end) end end)
I:On("QUEST_REMOVED", function(qid) if st and st.qid == qid then calEnd(); st = nil end end)
I:On("SUPER_TRACKING_CHANGED", function() O.paused = nil end)
I:On("IN_READY", function()
  O.SweepTimers()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() pcall(tick) end) end
  -- you stopped it yourself: that quest is left alone until you track something again
  I:RegisterCallback("STOPPED", function(t, why)
    if why == "you" and t and t.source == "quest" and st and t.data == st.qid then O.paused = st.qid; calEnd(); st = nil end
  end)
end)

-- ------------------------------------------------------------------ RestedXP: the spot its arrow points at
local rxpAt
local function rxp()
  if not (I.ready and I.db.follow) or I.OnTaxi() then return end
  local af = rawget(_G, "RXPG_ARROW")
  local el = type(af) == "table" and af.IsShown and af:IsShown() and af.element or nil
  if type(el) ~= "table" then
    if rxpAt then rxpAt = nil; I:ClearTarget("RestedXP") end
    return
  end
  if el == rxpAt then return end
  local t = { source = "RestedXP", title = (type(el.title) == "string" and el.title ~= "" and el.title) or "RestedXP step", stay = true, quiet = rxpAt ~= nil, priority = 45 }
  if type(el.zone) == "number" and type(el.x) == "number" and type(el.y) == "number" then
    t.map, t.x, t.y = el.zone, el.x / 100, el.y / 100
    if not (D:Load() and I.Providers.PointOf(t)) then t.map = nil end
  end
  if not t.map and type(el.wx) == "number" and type(el.wy) == "number" and type(el.instance) == "number" then
    t.i, t.wx, t.wy = el.instance, el.wy, el.wx          -- (RestedXP keeps world x / y the other way round)
  end
  if not (t.map or t.i) then return end
  if I:SetTarget(t) then rxpAt = el end
end
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function() if rawget(_G, "RXPG_ARROW") then pcall(rxp) end end) end
end)

I:Command("spots", "the tracked quest's spots EverArrow is following, and their timers", function()
  if not st then
    I:Print("Not following a quest's spots right now (track a quest; with Questicus guiding, it does this itself).")
    -- why not: what the tracked quest gives
    local qid = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if type(qid) == "number" and qid > 0 and D:Load() then
      local tmp = {}
      local nq = fromQuestie(qid, tmp)
      local nf = fromForeverDB(qid, {})
      I:Print(("Tracked quest %d - %s; ForeverDB: %d spots.%s"):format(qid, tostring(O.questieWhy), nf, O.paused == qid and " You stopped it yourself: track it again to go on." or ""))
    end
    return
  end
  local open, any = openObjectives(st)
  local n, cool, shown = 0, 0, {}
  for _, e in ipairs(st.entries) do
    if entryOpen(e, open, any) then
      n = n + 1
      if O.OnCooldown(e) then cool = cool + 1 end
      shown[e.key] = e.name or e.key
    end
  end
  I:Print(("%s: %d open spots from %s, %d waiting to respawn."):format(st.title, n, st.from, cool))
  if O.questieWhy then I:Print("  " .. O.questieWhy) end
  for key, name in pairs(shown) do
    local secs, who = O.Respawn(key)
    I:Print(("  %s - respawn %s (%s)"):format(tostring(name), I.Time(secs), who))
  end
end)
