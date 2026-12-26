-- EverArrow: which NPCs are really there. User 2026-12-23: "The npc should not be removed unless it has been marked
-- missing by multiple characters and if someone has already seen that npc there in game it need to be marked confirmed
-- and never be marked missing, if found in a nearby location add a spawn location option to that npc".
--   * Seen (yours: your target, under the mouse, talked to - any of your characters; everybody's: ForeverDB ihz, where
--     players stood talking to him, and npcok) = confirmed: that spot can't be marked missing, and marks it had go.
--   * A mark: the arrow leads you to somebody who always stands there (Objectives.lua O.Fixed), you were beside his spot,
--     on his floor, for 30 seconds, not in a fight, not away, and he never showed. One mark per character and spot.
--   * Only NEED different characters' marks take a spot out. Until then it stays, whatever one character found.
--   * Talked to more than 30 yards from every spot known for him: that is one more spot of his, used at once (Questicus
--     too). The old ones stay. ForeverDB gets it when he was found there twice (another character, or another day): a
--     guard on his round isn't everybody's new spot. Not aboard a ship, not event people, repair bots and the like.
-- Questicus uses it for its flight masters too (key "f<flight node>" when nobody knows who stands there).
-- EverArrowCollect (account; Share.lua hands npcmiss to ForeverDB, and SI.Hand's npcok and nspawn):
--   npcseen["c123"] = { { i, x, y, t, near = 1 when you stood by him }, ... }
--   npcmiss["c123"]["continent:x:y"] = { [character: a random code, no name] = time }
--   npcspot["c123"] = { { i, x, y, t, m, mx, my, by = { [character .. day] = 1 } }, ... }
local I = EverArrow
local D = I.Data
local SI = {}
I.Sightings = SI

SI.NEED = 3                       -- different characters
SI.WAIT = 30                      -- seconds beside the spot
local BESIDE, STILL = 6, 14       -- yards: on it, or this near and standing
local NEW = 30                    -- yards from every known spot: a new one (as Questicus' and ForeverDB's)
local HERE, AFAR = 40, 80         -- a sighting confirms spots this near: standing by him / seen from further off
local OLD = 60 * 86400            -- seconds a mark counts
-- called up by players, or there for one: they stand wherever that was
local CALLED = { [14337] = true, [254695] = true, [277849] = true, [2794] = true, [14041] = true, [15552] = true }
local MAXNEW, MAXSEEN = 3, 8      -- (somebody found in more new places than that walks about)

local function now() return time and time() or 0 end
local function clock() return GetTime and GetTime() or 0 end
local function store(k)
  EverArrowCollect = type(EverArrowCollect) == "table" and EverArrowCollect or {}
  EverArrowCollect[k] = type(EverArrowCollect[k]) == "table" and EverArrowCollect[k] or {}
  return EverArrowCollect[k]
end
local function near(e, pt, r) return e.i == pt.i and (e.x - pt.x) ^ 2 + (e.y - pt.y) ^ 2 <= r * r end
local function spotKey(pt) return ("%d:%d:%d"):format(pt.i, math.floor(pt.x / 5 + 0.5) * 5, math.floor(pt.y / 5 + 0.5) * 5) end
local function spotOf(k)
  local i, x, y = tostring(k):match("^(%-?%d+):(%-?%d+):(%-?%d+)$")
  return i and { i = tonumber(i), x = tonumber(x), y = tonumber(y) } or nil
end
-- this character, without its name (it travels to ForeverDB)
local function me()
  if type(I.char.who) ~= "string" then
    local s = {}
    for k = 1, 10 do s[k] = ("%x"):format(math.random(0, 15)) end
    I.char.who = table.concat(s)
  end
  return I.char.who
end

-- ------------------------------------------------------------------ confirmed
-- somebody has seen him: at this spot (pt), or anywhere (no pt)
function SI.Confirmed(key, pt)
  if type(key) ~= "string" then return false end
  local db = D.db
  local function look(list, r)
    for _, e in ipairs(type(list) == "table" and list or {}) do
      local i, x, y = e.i or e[1], e.x or e[2], e.y or e[3]
      if type(i) == "number" and type(x) == "number" and type(y) == "number" then
        if not pt or near({ i = i, x = x, y = y }, pt, r or (e.near and HERE or AFAR)) then return true end
      end
    end
    return false
  end
  local c = EverArrowCollect
  if type(c) == "table" then
    if look(c.npcseen and c.npcseen[key]) or look(c.hz and c.hz[key], HERE) or look(c.npcspot and c.npcspot[key], HERE) then return true end
  end
  if db then
    if look(db.ihz and db.ihz[key], HERE) then return true end
    -- (ForeverDB npcok: true = seen, no spot known; a list = where)
    local ok = db.npcok and db.npcok[key]
    if type(ok) == "table" then return look(ok, HERE) end
    if ok and not pt then return true end
  end
  return false
end

-- somebody who isn't always there: a game event's, or called up by a player
function SI.Passing(key)
  local id = tonumber(tostring(key):sub(2))
  return id ~= nil and (CALLED[id] or D.db and D.db.nevent and D.db.nevent[id] ~= nil) and true or false
end

-- ------------------------------------------------------------------ marked missing
-- how many different characters marked him missing at pt
function SI.Marks(key, pt)
  local m = type(EverArrowCollect) == "table" and EverArrowCollect.npcmiss and EverArrowCollect.npcmiss[key]
  local who, n = {}, 0
  for k, list in pairs(type(m) == "table" and m or {}) do
    local p = spotOf(k)
    if p and near(p, pt, 15) and type(list) == "table" then
      for c, t in pairs(list) do if not who[c] and now() - (tonumber(t) or 0) < OLD then who[c] = true; n = n + 1 end end
    end
  end
  return n
end
function SI.Miss(key, pt)
  if not (type(key) == "string" and pt and pt.i and pt.x and pt.y) then return false end
  if I.db and I.db.collect == false then return false end
  if SI.Confirmed(key, pt) then return false end
  -- (somebody of a game event is away most of the year)
  if key:sub(1, 1) == "c" and SI.Passing(key) then return false end
  local all = store("npcmiss")
  all[key] = type(all[key]) == "table" and all[key] or {}
  local k = spotKey(pt)
  all[key][k] = type(all[key][k]) == "table" and all[key][k] or {}
  all[key][k][me()] = now()
  I:Debug(("%s wasn't at his spot: marked by %d of %d characters"):format(key, SI.Marks(key, pt), SI.NEED))
  return true, SI.Marks(key, pt)
end
-- (somebody turned up after all: every mark of his goes)
function SI.Clear(key)
  if type(EverArrowCollect) == "table" and type(EverArrowCollect.npcmiss) == "table" and key then EverArrowCollect.npcmiss[key] = nil end
end
-- taken out: enough characters (yours, or everybody's - ForeverDB npcgone, counted there the same way) found nobody and
-- no one ever saw him there
function SI.Removed(key, pt)
  if type(key) ~= "string" or not (pt and pt.i and pt.x and pt.y) or SI.Confirmed(key, pt) then return false end
  if SI.Marks(key, pt) >= SI.NEED then return true end
  local g = D.db and D.db.npcgone and D.db.npcgone[key]
  for _, e in ipairs(type(g) == "table" and g or {}) do
    if type(e) == "table" and e[1] and e[2] and e[3] and near({ i = e[1], x = e[2], y = e[3] }, pt, 15) then return true end
  end
  return false
end

-- ------------------------------------------------------------------ where he can be
local function each(key, fn)
  local db = D.db
  for _, g in ipairs(db and db.spw and db.spw[key] or {}) do
    for j = 2, #g - 1, 2 do if fn(g[1], g[j], g[j + 1]) then return true end end
  end
  for map, pts in pairs(db and db.spm and db.spm[key] or {}) do
    for j = 1, #pts - 1, 2 do
      local i, x, y = D:WorldPos(map, pts[j] / 1000, pts[j + 1] / 1000)
      if i and fn(i, x, y) then return true end
    end
  end
  for _, e in ipairs(SI.New(key)) do if fn(e.i, e.x, e.y) then return true end end
  local qn = rawget(_G, "QuesticusCollect")
  qn = type(qn) == "table" and type(qn.nspawn) == "table" and qn.nspawn[key]
  for _, e in ipairs(type(qn) == "table" and qn or {}) do if e.i and e.x and e.y and fn(e.i, e.x, e.y) then return true end end
  return false
end
-- the spots found by you that the database hasn't got
function SI.New(key)
  local l = type(EverArrowCollect) == "table" and type(EverArrowCollect.npcspot) == "table" and EverArrowCollect.npcspot[key]
  local out = {}
  for _, e in ipairs(type(l) == "table" and l or {}) do if e.i and e.x and e.y then out[#out + 1] = e end end
  return out
end
function SI.KnownNear(key, pt) return each(key, function(i, x, y) return near({ i = i, x = x, y = y }, pt, NEW) end) end
local function visit(e)
  e.by = type(e.by) == "table" and e.by or {}
  -- (two are enough to believe it: no list of every day for ever)
  local n = 0
  for _ in pairs(e.by) do n = n + 1 end
  if n < 6 then e.by[me():sub(1, 4) .. math.floor(now() / 86400)] = 1 end
end
local function addSpot(key, here)
  if I.db and I.db.collect == false then return false end
  if not (D.db and D.db.npc and D.db.npc[tonumber(key:sub(2))]) then return false end      -- (nobody the database knows)
  if SI.Passing(key) or I.Ships and I.Ships.Aboard and I.Ships.Aboard() then return false end
  for _, e in ipairs(SI.New(key)) do if near(e, here, NEW) then visit(e) return false end end
  if I.Patrol and I.Patrol.Lanes then
    local ok, l = pcall(I.Patrol.Lanes, key)
    if ok and type(l) == "table" and next(l) ~= nil then return false end                  -- (he walks a route)
  end
  if SI.KnownNear(key, here) then return false end
  local all = store("npcspot")
  local list = type(all[key]) == "table" and all[key] or {}
  if #list >= MAXNEW then return false end
  all[key] = list
  local m, mx, my = D:MapPos({ i = here.i, x = here.x, y = here.y })
  local e = { i = here.i, x = math.floor(here.x + 0.5), y = math.floor(here.y + 0.5), t = now(), m = m,
    mx = mx and math.floor(mx * 1000 + 0.5), my = my and math.floor(my * 1000 + 0.5) }
  visit(e)
  list[#list + 1] = e
  I:Print((D.db.npc[tonumber(key:sub(2))][1] or "This NPC") .. " also stands here: added as one more spot.")
  I:Fire("IN_NPCSPOT", key, e)
  -- (Questicus reads them for its map and routes: SI.New)
  local Q = rawget(_G, "Questicus")
  if type(Q) == "table" and type(Q.Data) == "table" and type(Q.Data.SpotFound) == "function" then pcall(Q.Data.SpotFound, Q.Data, key) end
  return true
end
-- what ForeverDB gets besides the marks: who was seen where it doesn't know it yet, and the new spots found twice
function SI.Hand()
  local okl, spots = {}, {}
  for key, list in pairs(store("npcseen")) do
    local db, out = D.db and D.db.ihz and D.db.ihz[key], nil
    for _, e in ipairs(type(list) == "table" and list or {}) do
      local known = false
      for _, z in ipairs(type(db) == "table" and db or {}) do if z[1] and z[2] and z[3] and near({ i = z[1], x = z[2], y = z[3] }, e, HERE) then known = true break end end
      if not known then out = out or {}; out[#out + 1] = { e.i, e.x, e.y, e.near } end
    end
    okl[key] = out
  end
  for key, list in pairs(store("npcspot")) do
    for _, e in ipairs(type(list) == "table" and list or {}) do
      local n = 0
      for _ in pairs(e.by or {}) do n = n + 1 end
      if n >= 2 then
        spots[key] = spots[key] or {}
        table.insert(spots[key], { i = e.i, x = e.x, y = e.y, t = e.t, m = e.m, mx = e.mx, my = e.my })
      end
    end
  end
  return next(okl) and okl or nil, next(spots) and spots or nil
end
SI.AddSpot = addSpot

-- ------------------------------------------------------------------ seeing somebody
-- by: you stand by him (talking to him)
function SI.See(key, by)
  if type(key) ~= "string" or key:sub(1, 1) ~= "c" or I.OnTaxi() then return false end
  if not D:Load() then return false end
  local okI, inside = pcall(IsInInstance or function() end)
  if okI and inside then return false end
  local here = D:PlayerPos()
  if not (here and here.i and here.x) then return false end
  local all = store("npcseen")
  local list = type(all[key]) == "table" and all[key] or {}
  -- (one from further off says nothing new near another; the ones that vouch for a known spot are never let go)
  -- (the first to vouch for a known spot of his is always kept)
  local open = each(key, function(i, x, y)
    local p = { i = i, x = x, y = y }
    return near(p, here, by and HERE or AFAR) and not SI.Confirmed(key, p)
  end)
  local had
  for _, e in ipairs(list) do
    if e.i and near(e, here, by and 30 or AFAR) and (e.near or not by) then had = e break end
  end
  if had and not open then had.t = now()
  else
    local e = { i = here.i, x = math.floor(here.x + 0.5), y = math.floor(here.y + 0.5), t = now(), near = by and 1 or nil }
    e.k = each(key, function(i, x, y) return near({ i = i, x = x, y = y }, here, by and HERE or AFAR) end) and 1 or nil
    if #list >= MAXSEEN then
      local out
      for k, x in ipairs(list) do if not x.k and not x.near then out = k break end end
      for k, x in ipairs(out and {} or list) do if not x.k then out = k break end end
      if out then table.remove(list, out) elseif not e.k then e = nil end
    end
    if e then all[key] = list; list[#list + 1] = e end
  end
  -- his marks here were wrong
  local miss = type(EverArrowCollect.npcmiss) == "table" and EverArrowCollect.npcmiss[key]
  for k in pairs(type(miss) == "table" and miss or {}) do
    local p = spotOf(k)
    if p and near(p, here, by and HERE or AFAR) then miss[k] = nil end
  end
  if type(miss) == "table" and next(miss) == nil then EverArrowCollect.npcmiss[key] = nil end
  if by then addSpot(key, here) end
  return true
end
for _, ev in ipairs({ "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "MERCHANT_SHOW",
    "TRAINER_SHOW", "TAXIMAP_OPENED", "BANKFRAME_OPENED", "AUCTION_HOUSE_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" }) do
  I:On(ev, function() SI.See(I.UnitKey("npc"), true) end)
end
-- (your target, under the mouse, the one the game would let you talk to: only those who always stand somewhere)
local last = {}
-- (dead counts too: this is where he stands)
local function glance(unit)
  local key = I.UnitKey(unit)
  if not key or not (I.Objectives and D.db and I.Objectives.Fixed(key)) then return end
  if last[key] and clock() - last[key] < 20 then return end
  last[key] = clock()
  SI.See(key)
end
I:On("PLAYER_TARGET_CHANGED", function() glance("target") end)
I:On("UPDATE_MOUSEOVER_UNIT", function() glance("mouseover") end)
I:On("PLAYER_SOFT_INTERACT_CHANGED", function() glance("softinteract") end)

-- ------------------------------------------------------------------ beside his spot, and nobody there
local at = { key = nil, spot = nil, done = false }
local beside = 0                  -- seconds, this visit
local lastPos, stillT = nil, 0
-- would the game show you somebody you stand by at all: its soft targeting (EverArrow's highlights turn it on), or
-- friendly name plates
local function shown()
  local g = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not g then return false end
  for _, c in ipairs({ "SoftTargetInteract", "nameplateShowFriends", "nameplateShowFriendlyNPCs" }) do
    local ok, v = pcall(g, c)
    v = ok and tonumber(v) or 0
    if c == "SoftTargetInteract" and v >= 3 or c ~= "SoftTargetInteract" and v >= 1 then return true end
  end
  return false
end
-- can you tell from here whether somebody stands at pt: not in a fight, dead, away, on a flight, or above / below him
function SI.CanTell(here, pt)
  if I.InCombat() or I.OnTaxi() or not shown() then return false end
  if UnitIsDeadOrGhost then local ok, d = pcall(UnitIsDeadOrGhost, "player"); if ok and not I.Secret(d) and d == true then return false end end
  if UnitIsAFK then local ok, a = pcall(UnitIsAFK, "player"); if ok and not I.Secret(a) and a == true then return false end end
  return not (I.Floors and I.Floors.Elsewhere and I.Floors.Elsewhere(here, pt))
end
function SI.Tick(el)
  local t = I.ready and I.GetTarget and I:GetTarget()
  local key = t and (t.key or t.mob)
  local here = t and D:PlayerPos()
  if not (here and type(key) == "string" and t.pt and not t.patrol and here.i == t.pt.i) then at.key = nil lastPos = nil return end
  stillT = lastPos and near(lastPos, here, 1) and lastPos.i == here.i and stillT + el or 0
  lastPos = here
  local spot = spotKey(t.pt)
  if at.key ~= key or at.spot ~= spot then at.key, at.spot, at.done, beside = key, spot, false, 0 end
  if at.done or key:sub(1, 1) ~= "c" or not (I.Objectives and I.Objectives.Fixed(key)) then return end
  local r = stillT >= 2 and STILL or BESIDE
  if not near(here, t.pt, r) then beside = 0 return end
  if not SI.CanTell(here, t.pt) then return end
  if I.Objectives.Present(key) or I.Objectives.Beside(key) then SI.See(key); at.done = true return end
  beside = beside + el
  if beside >= SI.WAIT then at.done = true; SI.Miss(key, t.pt) end
end
local acc = 0
local f = CreateFrame("Frame")
f:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 0.5 then return end
  local e = acc
  acc = 0
  SI.Tick(math.min(e, 2))
end)

I:Command("npcs", "NPCs seen, marked missing and found at new spots", function()
  local seen, miss, out, new = 0, 0, 0, 0
  for _ in pairs(store("npcseen")) do seen = seen + 1 end
  for k, l in pairs(store("npcmiss")) do
    for s in pairs(l) do
      miss = miss + 1
      local p = spotOf(s)
      if p and SI.Removed(k, p) then out = out + 1 end
    end
  end
  for _, l in pairs(store("npcspot")) do new = new + #l end
  I:Print(("NPCs: %d seen by your characters, %d spots marked missing (%d of them by %d characters: taken out), %d new spots found."):format(seen, miss, out, SI.NEED, new))
end)
