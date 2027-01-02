-- EverArrow targets: who tells EverArrow where to lead you, and the public API.
--   * the game's own tracking: your map pin, and the quest you are tracking (super-tracking)
--   * TomTom's job: addons that send waypoints through TomTom (Questie and others) - through the real
--     TomTom when it is installed, through EverArrow's own stand-in when it is not
--   * any addon: EverArrow:SetTarget{ source = "MyAddon", map = uiMapID, x = 0-1, y = 0-1, title = "..." }
-- Several can ask at once. Who wins: your own map pin, then the highest priority, then the newest.
local I = EverArrow
local D, TK, TR = I.Data, I.Track, I.Travel
local P = {}
I.Providers = P
I.API_VERSION = 1

local targets = {}              -- [source] = target
local current                   -- the target being led to
local GRACE = { Questicus = 2 }  -- (seconds a guide's dropped step is still led: ClearTarget)
local pendingClear = {}          -- [source] = mark of a clear waiting out GRACE
-- the last few things Questicus handed over / took back, for a look afterwards (saved: EverArrowDB.qlog)
local function qlog(what, t)
  local db = I.db
  if not db then return end
  db.qlog = type(db.qlog) == "table" and db.qlog or {}
  local l = db.qlog
  local pt = t and t.pt
  l[#l + 1] = string.format("%s %.1f %s%s", date and date("%H:%M:%S") or "", GetTime and GetTime() or 0, what,
    t and (" " .. tostring(t.title) .. (pt and string.format(" @%d:%.0f,%.0f", pt.i or -1, pt.x or 0, pt.y or 0) or "")) or "")
  while #l > 60 do table.remove(l, 1) end
end
P.QLog = qlog
local seq = 0
local PRIORITY = { pin = 100, corpse = 98, tomtom = 50, RestedXP = 45, quest = 30 }
local registered = {}           -- [source] = priority (RegisterProvider)

-- ------------------------------------------------------------------ callbacks
local callbacks = {}
-- (P.focusQid: the quest you picked yourself)
-- events: "TARGET_CHANGED" (target or nil), "ARRIVED" (target), "STOPPED" (target, why), "HEARTH" ("on" / "off" / "now")
function I:RegisterCallback(event, fn)
  if type(event) ~= "string" or type(fn) ~= "function" then return false end
  callbacks[event] = callbacks[event] or {}
  table.insert(callbacks[event], fn)
  return true
end
local function tell(event, ...)
  local list = callbacks[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then I:Debug("callback " .. event .. ": " .. tostring(err)) end
  end
end

-- ------------------------------------------------------------------ points
-- a world point from what a caller gives: { pt } | { i, wx, wy } | { map, x, y } (0-1, or 0-100)
-- (a map under the ground says "down below" - unless there is no floor down there at that spot: a door up in the ruins)
local function hintOf(map, p)
  local M = I.Mesh
  local z = map and M and M.FloorHint and M.FloorHint(map) or nil
  if z and p and M.OnlyUp(p.i, p.x, p.y) then return nil end
  return z
end
local pointOf0
local function pointOf(t)
  local p = pointOf0(t)
  -- (who stands there: Floors.lua looks for him floor by floor when his height isn't known)
  if p then p.who = type(t.key) == "string" and t.key:sub(1, 1) == "c" and t.source ~= "corpse" and not t.patrol and t.key or nil end
  return p
end
function pointOf0(t)
  if type(t) ~= "table" then return nil end
  if type(t.pt) == "table" and t.pt.i and t.pt.x and t.pt.y then
    -- (written into the caller's own point, as always: an addon that routes with it afterwards (EverArrow:Route)
    -- gets the floor too)
    local p = t.pt
    -- (fz: the height of the floor it is on, when known - a caller's z, or a map under the ground)
    -- (the height you stood at reaching this NPC / object before, recorded where you interacted with it -
    -- Heights.lua: exact, so its floor is searched for straight away, ahead of the spawn's and a map's guess)
    if p.z == nil and t.z == nil and I.Heights and t.key then p.z = I.Heights.At(t.key, p) end
    -- (else its spawn's own height - ForeverDB spwz: the trainer upstairs in Brill's inn is at 41, the bar under
    -- it at 34 - so the pin, the way and "you're there" all go by the right floor; user 2026-12-14)
    if p.z == nil and t.z == nil and t.key and I.Mesh and I.Mesh.TargetSpawnZ then p.z = I.Mesh.TargetSpawnZ(p, t.key) end
    -- (a height that can't be: under a city, or not where this one stands - Heights.lua)
    if t.key and I.Heights then
      local z, wrong = I.Heights.Right(t.key, p.i, p.x, p.y, p.z)
      if wrong then p.z = z end
      local fz, wrongF = I.Heights.Right(t.key, p.i, p.x, p.y, p.fz)
      if wrongF then p.fz = fz end
    end
    -- (written there before the map's piece was loaded: only the guess, taken back)
    if p.fz and p.z == nil and t.z == nil and I.Mesh and I.Mesh.FloorHint and p.fz == I.Mesh.FloorHint(p.m) and not hintOf(p.m, p) then p.fz = nil end
    if p.fz == nil then p.fz = tonumber(p.z or t.z) or hintOf(p.m, p) end
    return p
  end
  local function heard(pt) return I.Heights and t.key and I.Heights.At(t.key, pt) or nil end
  if t.i and t.wx and t.wy then
    local p = { i = t.i, x = t.wx, y = t.wy }
    local hz = not (t.wz or t.z) and heard(p) or nil
    if not hz and not (t.wz or t.z) and t.key and I.Mesh and I.Mesh.TargetSpawnZ then hz = I.Mesh.TargetSpawnZ(p, t.key) end
    p.z = hz
    p.fz = tonumber(t.wz or t.z) or hz
    return p
  end
  local map, x, y = t.map or t.mapID or t.m, t.x, t.y
  if type(map) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil end
  if x > 1 or y > 1 then x, y = x / 100, y / 100 end
  local inst, wx, wy = D:WorldPos(map, x, y)
  if not inst then return nil end
  local p = { i = inst, x = wx, y = wy, m = map, mx = x, my = y }
  p.z = heard(p)
  p.fz = p.z or hintOf(map, p)
  return p
end
P.PointOf = pointOf

local function samePlace(a, b)
  return a and b and a.i == b.i and math.abs(a.x - b.x) < 15 and math.abs(a.y - b.y) < 15
end

-- ------------------------------------------------------------------ choosing and leading
-- (a quest you picked yourself - clicked in the quest log, the tracker, on the map: it leads, over a guide's step
-- (Questicus 58) and your /ways (90); only your own map pin and your corpse come first)
local FOCUS, LATEST = 92, 93
local latest                                                 -- the target that has your latest word (below)
local function prio(t)
  if t == latest then return math.max(LATEST, t.priority or 0) end
  if t.source == "quest" and P.focusQid and t.data == P.focusQid then return FOCUS end
  return t.priority or registered[t.source] or PRIORITY[t.source] or 40
end
-- a dock picked on Public Transportation's timetable (source "transport") has your latest word: it leads until you pick something else, and
-- then that has it, also over an older /way or quest in focus (user 2026-12-30: "Gets stuck on public transportation route if I try to set the
-- route to something else with eyekneed"). Your map pin and your corpse still come first. Without a dock picked nothing here changes who leads
local RIDE = "transport"
local latestFocus, latestN                                   -- (the quest in focus at the time)
local rideFarm                                               -- (EyeKneed's farming run that was on when you picked the dock)
P.focusN = 0                                                 -- (how often you put a quest in focus)
local function holds() return latest and targets[latest.source] == latest and latest or nil end
local function give(t) latest, latestFocus, latestN = t, P.focusQid, P.focusN end
local function take(l) latest = nil; if l.source == RIDE then targets[RIDE] = nil end end
local function pick()
  -- (a quest put in focus since)
  local l = holds()
  if l and P.focusQid and (P.focusQid ~= latestFocus or P.focusN ~= latestN) then
    local q = targets.quest
    if q and not q.done and q.data == P.focusQid then take(l) end
  end
  local best
  for _, t in pairs(targets) do
    if not t.done then
      if not best or prio(t) > prio(best) or (prio(t) == prio(best) and t.seq > best.seq) then best = t end
    end
  end
  return best
end

local leading                   -- true while we call I:Go / TK:Stop ourselves
local leadAt                     -- (the continent the way was worked out on)
-- (the way in full - the walking map's own walk to somebody near took up to 1.2 s on the one frame: worked out in the background,
-- and led again only when it comes out otherwise than the quick look did - audit 2026-12-26)
local planN = 0
local planning                                              -- (the target a full plan is being made for)
local function sameSteps(a, b)
  if not (a and b) or #a.steps ~= #b.steps then return false end
  for k, s in ipairs(a.steps) do
    local o = b.steps[k]
    if s.type ~= o.type or s.text ~= o.text then return false end
  end
  return true
end
-- (planned anew by itself meanwhile: without the hearthstone, somewhere else)
function P.DropPlan() planN = planN + 1; planning = nil end
local lead
local function planFully(t, c, name, mode, quick)
  planN = planN + 1
  local n = planN
  planning = t
  local here = D:PlayerPos()
  local function gone() return n ~= planN or t ~= current or t.done or not TK:Current() end
  I.Nav.BackgroundDo("plan:" .. n, function()
    local route = TR:Route(here, c.pt, name, { tick = I.Nav.tick })
    if gone() then return end
    planning = nil
    local multi = route and #route.steps > 1
    -- (some steps done meanwhile: the trip goes on, it plans again by itself where it must)
    local going = I.Guide and I.Guide.Step and I.Guide.Step() or 1
    if (mode == "guide") == (multi or t.mode == "guide" or not t.mode and I.db.mode == "guide" or false) and (mode ~= "guide" or sameSteps(route, quick)) or going > 1 or not route or I.OnTaxi() and mode == "guide" then
      if c.hold and I.GoSay then c.hold = nil; I:GoSay(c, mode) end
    else lead(t, route) end
  end, { first = true, gone = gone })
end
-- full: the way as planFully found it
function lead(t, full)
  if not I.ready or not D:Load() then return false end
  P.DropPlan()                                               -- (a plan still being made is for the way before)
  local h0 = D:PlayerPos()
  leadAt = h0 and h0.i or nil
  local c = { pt = t.pt, name = t.title or "Target", key = t.key, npcName = t.npcName, nopin = t.nopin, keeppin = t.keeppin, stay = t.stay, quiet = t.quiet }
  -- (a guide's step to do objectives - kill / loot - leads to spots in a camp: its pin marks the area)
  -- (the addon that hands it over has an icon there itself: the game's pin stays close under it)
  c.tight = type(t.data) == "table" and t.data.pinned == true or nil
  c.area = t.area or (type(t.data) == "table" and t.data.type == "complete") or nil
  local mode = t.mode or I.db.mode or "smart"
  -- (a creature that walks a long route: to the nearer end of it first, then along the whole of it - Patrol.lua)
  local spot, phase = nil, nil
  if t.patrol and I.Patrol then spot, phase = I.Patrol.Lead(t) end
  if spot then
    c.pt, c.area = spot, nil
    c.stay = t.stay or "patrol"
    if phase == "walk" then mode, c.quiet = "waypoint", true end
    -- (its name plate is lit as for anyone you're led to - only a friendly one: Track.lua's friendlyAim)
    if not c.key and t.mob then
      local f = D:Faction(tonumber(t.mob:sub(2)))
      local me = I.player and I.player.faction
      if type(f) == "string" and me and f:find(me, 1, true) then c.key = t.mob end
    end
  end
  local later, quick
  -- (steps always, the setting: planned the same way, the long looking-up in the background - it was all on one frame)
  local steps = mode == "guide"
  if mode == "smart" or steps then
    if not steps then mode = "waypoint" end
    local here = D:PlayerPos()
    if here and TR and TR.Route then
      local bg = not full and I.Nav and I.Nav.bgFrame and not I.InCombat()
      local ok, route = true, full
      if not full then ok, route = pcall(TR.Route, TR, here, c.pt, c.name, bg and { quick = true } or nil) end
      if ok and route and route.steps and #route.steps > 1 then mode = "guide" end
      if ok and route and bg and TR.Guessed() then
        later, quick = true, route
        -- (so near that you'd most likely walk: straight at it till the walk is known, not off to a hearthstone for a second)
        if not steps and mode == "guide" and here.i == c.pt.i and D.Dist(here, c.pt) < 800 and not I.OnTaxi() then mode = "waypoint" end
      end
      if ok and mode == "guide" then c.route = route end
    end
  end
  c.hold = later
  leading = true
  local ok, res = pcall(I.Go, I, c, mode)
  leading = nil
  if later and ok and res then planFully(t, c, c.name, mode, quick) end
  if not ok then I:Debug(res) end
  return ok and res
end

function P:Refresh()
  local best = pick()
  if best == current then return end
  current = best
  if best then
    lead(best)
  elseif TK:Current() then
    leading = true
    TK:Stop("cleared")
    leading = nil
  end
  tell("TARGET_CHANGED", best)
end

-- (Patrol.lua: the end of the route reached - now along it)
function P.Relead()
  local t = current
  if t and not t.done then
    lead(t)
  end
end

-- (Patrol.lua: routes known now that weren't when the target was given)
function P.Repatrol()
  -- (nothing is planned in the air)
  if I.OnTaxi() then I.After(5, P.Repatrol) return end
  for _, t in pairs(targets) do
    if not t.patrol and t.source ~= "corpse" then
      if t.source == "tomtom" and not t.mob and I.Patrol then t.mob = I.Patrol.Named(t.title, t.pt) end
      t.patrol = I.Patrol and I.Patrol.For(t.mob or t.key, t.pt) or nil
      if t.patrol and t == current and not t.done then lead(t) end
    end
  end
  P:ReadGame()
end

-- (addons keep a uid in their saved data and hand a copy back after a reload: compare what is in it)
local function sameUid(a, b)
  if a == b then return true end
  return type(a) == "table" and type(b) == "table" and a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end
I:On("IN_STOPPED", function(why)
  if I.IsHandIn and I:IsHandIn() then I.handInSeen = GetTime and GetTime() or 0 end
  if leading or why == "new" then return end
  local t = current
  if not t then return end
  -- you got there, or you stopped it: this target is finished until it moves
  t.done = true
  t.doneWhy = why
  current = nil
  if why == "you" and not t.quiet then
    I:Print(("Stopped leading to %s. |cffe0b04a/everarrow resume|r (or \"Lead again\" in the settings) brings it back."):format(tostring(t.title or "it")))
  elseif why == "you" then
    I:Print("Stopped. |cffe0b04a/everarrow resume|r (or \"Lead again\" in the settings) brings it back.")
  end
  if why == "arrived" then
    -- (reached: gone from the TomTom list, as TomTom does it)
    if t.source == "tomtom" and P.ttUid and P.ttAll then
      for k = #P.ttAll, 1, -1 do if sameUid(P.ttAll[k], P.ttUid) then table.remove(P.ttAll, k) end end
      P.ttUid = nil
      P.ttNext()
    end
    tell("ARRIVED", t)
  end
  tell("STOPPED", t, why)
  I.After(0, function() P:Refresh() end)
end)

-- ------------------------------------------------------------------ public API
-- EverArrow:SetTarget{ source, map, x, y | i, wx, wy | pt, title, key = "c123"/"o123", npcName,
--                      mode = "smart"/"guide"/"waypoint", priority, nopin, icon,
--                      what = "kill"/"loot"/"use"/"talk"/"buy"/"accept"/"turnin"/"explore" (or data.what): its sign on the maps and in
--                      the world; the yellow pin is only for a place. data.pinned = true: your addon has an icon there, EverArrow draws none
--                      stay = true (being there doesn't end it: the caller clears it), quiet = true (no chat line) }
--                      -> true / false, reason
function I:SetTarget(t)
  if type(t) ~= "table" then return false, "no target" end
  if not D:Load() then return false, "ForeverDB is not installed" end
  local pt = pointOf(t)
  if not pt then return false, "no position" end
  if I.PortalPoint then pt = I.PortalPoint(pt, t.title, t.key or t.mob) or pt end
  local source = tostring(t.source or "addon")
  -- (one of the game's invisible helpers: its name isn't shown - a copy, the table is the other addon's)
  local helper = D:Helper(t.key or t.mob)
  if helper then
    local own = {}
    for k, v in pairs(t) do own[k] = v end
    own.title, own.npcName, own.helper = D:WithoutHelper(t.title, t.npcName, helper), nil, { t.npcName or helper, helper }
    t = own
  end
  local old = targets[source]
  if pendingClear[source] then pendingClear[source] = nil; if source == "Questicus" then qlog("back within the wait", t) end end
  -- (spot: which one of a set this is - the next crate can stand within a few yards of the one just used)
  if old and samePlace(old.pt, pt) and old.spot == t.spot and old.title == t.title and old.key == t.key and (old.mob == t.mob or not t.mob) then
    -- the same place again: keep leading as is (a finished one stays finished), but take what it says
    -- about it now (Questicus sends a new step / objectives with the same spot and title)
    -- (stopped by you, and the addon has moved on to another step there: lead again)
    if old.done and old.doneWhy == "you" and type(t.data) == "table" and type(old.data) == "table"
      and t.data.step ~= nil and t.data.step ~= old.data.step then
      old.done, old.doneWhy = nil, nil
      old.data = t.data
      P:Refresh()
      return true
    end
    -- (cleared by Questicus' Pause / Stop, and you ask for the same spot again)
    -- (a /way typed again is you asking again)
    if old.done and (source == "way" or source == RIDE or old.byWait and source == "tomtom") then targets[source] = nil; return I:SetTarget(t) end
    if t.data ~= nil then old.data = t.data end
    if t.icon ~= nil then old.icon = t.icon end
    if t.npcName ~= nil then old.npcName = t.npcName end
    if t.what ~= nil then old.what = t.what end
    if old == current then I:Fire("IN_TARGET_INFO", old) end
    -- (clicked again: your latest word, as below)
    if source == "way" or source == RIDE then P.OverRide(t, old); if source == RIDE then seq = seq + 1; old.seq = seq end P:Refresh() end
    return true
  end
  -- a hearth step is done where you stand, so its spot comes along with you: every 15 yards it was a new target, the whole trip was
  -- worked out again and said so (user 2026-12-25: "getting spammed"). The step stays, only its spot moves - in place, the arrow and the trip
  -- hold the same table. No pin of the game's either: it would stand at your feet
  local hearth = type(t.data) == "table" and t.data.type == "hearth"
  if hearth and old and type(old.data) == "table" and old.data.type == "hearth" and old.title == t.title and old.key == t.key then
    if old.pt ~= pt then
      for k in pairs(old.pt) do old.pt[k] = nil end
      for k, v in pairs(pt) do old.pt[k] = v end
    end
    -- (stopped by you, and it's another hearth step now: lead again, as above)
    if old.done and old.doneWhy == "you" and t.data.step ~= nil and t.data.step ~= old.data.step then old.done, old.doneWhy = nil, nil end
    old.data, old.icon, old.priority = t.data, t.icon, t.priority
    if old == current then I:Fire("IN_TARGET_INFO", old) end
    P:Refresh()
    return true
  end
  -- (its spot is moved in place later on: a table of its own, not the caller's)
  if hearth then local own = {}; for k, v in pairs(pt) do own[k] = v end; pt = own end
  local mob = t.mob or t.key
  -- (a waypoint that is only a name: Questie's, Ctrl-clicked)
  if not mob and source == "tomtom" and I.Patrol then t.mob = I.Patrol.Named(t.title, pt); mob = t.mob end
  local patrol = I.Patrol and source ~= "corpse" and I.Patrol.For(mob, pt) or nil
  if patrol then pt.who = nil end
  -- (the same patrolling creature, only its spot in the data is another one now: the walk along its route goes on)
  if patrol and old and old.patrol and old.patrol.key == patrol.key and old.patrol.lane == patrol.lane and not old.done and old == current
    and old.title == t.title then
    old.pt, old.data, old.icon = pt, t.data, t.icon
    old.key, old.mob, old.npcName, old.priority = t.key, t.mob, t.npcName, t.priority
    I:Fire("IN_TARGET_INFO", old)
    P:Refresh()
    return true
  end
  if source == "Questicus" then qlog("set", { title = t.title, pt = pt }) end
  if not t.auto then P.NewWish(source) end                    -- (auto: that addon's own doing - Questicus' trips, its #438)
  seq = seq + 1
  targets[source] = { source = source, pt = pt, title = t.title, key = t.key, npcName = t.npcName,
    mode = t.mode, priority = t.priority, nopin = t.nopin or hearth or nil, keeppin = t.keeppin, icon = t.icon, data = t.data, seq = seq,
    stay = t.stay, quiet = t.quiet, mob = t.mob, helper = t.helper, quest = t.quest, goal = t.goal, patrol = patrol, what = t.what, spot = t.spot }
  if current and current.source == source then current = nil end
  P.OverRide(t, targets[source], old)
  P:Refresh()
  return true
end
-- (a guide that drops its step only a moment while it re-plans - Questicus while following a party leader re-plans
-- on every route the leader sends: user 2026-12-14 "ever arrow keeps turning off and not tracking step properly while
-- following the leader in questicus") - the arrow keeps leading the step that long; a step sent meanwhile takes over
-- with no stop in between, the same one again just stays
function I:ClearTarget(source, now)
  source = tostring(source or "addon")
  if not targets[source] then return false end
  local was = targets[source]
  local g = not now and GRACE[source]
  -- (your corpse - priority 95 - goes at once: revived, the arrow doesn't keep pointing at the body)
  if g and current == was and not was.done and (tonumber(was.priority) or 0) < 95 then
    -- (asked again while it waits: the wait isn't started over - or a guide that keeps asking never lets go)
    if pendingClear[source] then return true end
    if source == "Questicus" then qlog("clear", was) end
    local mark = {}
    pendingClear[source] = mark
    I.After(g, function()
      if pendingClear[source] == mark then
        pendingClear[source] = nil
        if targets[source] == was then I:ClearTarget(source, true) end
      end
    end)
    return true
  end
  if source == "Questicus" then qlog(now and "clear (after the wait)" or "clear (at once)", was) end
  pendingClear[source] = nil
  if was == latest and source ~= RIDE then P.Gone(source) end
  targets[source] = nil
  -- (another target takes over straight away: no stop in between - the pin is moved, not taken off and put back)
  if current == was then
    current = nil
    if TK:Current() and not pick() then leading = true; TK:Stop("cleared"); leading = nil end
  end
  P:Refresh()
  return true
end
function I:GetTarget() return current end
-- (Dungeon.lua: what would lead if `source` had nothing - the quest objectives inside a dungeon step aside for a
-- target that is in the dungeon too, or one that comes first anyway)
function I:BestTargetExcept(source)
  local best
  for s, t in pairs(targets) do
    if s ~= source and not t.done then
      if not best or prio(t) > prio(best) or (prio(t) == prio(best) and t.seq > best.seq) then best = t end
    end
  end
  return best
end
function I:TargetPriority(t) return type(t) == "table" and prio(t) or 0 end
function I:TargetOf(source) return targets[tostring(source)] end
-- what the target being led to says about itself (Questicus hands its step: number, kind, quests,
-- objectives, why) -> { step, kind, title, text, quests = { names }, objectives = { lines }, why = { lines } }
function I:TargetInfo()
  local t = current
  if not (t and TK:Current()) then return nil end
  -- (the quest you track in the game: its own objectives, from the game - the heads up shows them, not the
  -- details of a guide's step left from before)
  if t.source == "quest" and type(t.data) == "number" then
    local objs
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
      local ok, list = pcall(C_QuestLog.GetQuestObjectives, t.data)
      if ok and type(list) == "table" then
        objs = {}
        for _, o in ipairs(list) do
          if type(o) == "table" and type(o.text) == "string" and not I.Secret(o.text) and o.text ~= "" then
            objs[#objs + 1] = (o.finished and "|cff7fdc5a" or "") .. o.text .. (o.finished and "|r" or "")
          end
        end
        if #objs == 0 then objs = nil end
      end
    end
    return { title = t.title, objectives = objs, from = "quest", icon = t.icon }
  end
  local d = type(t.data) == "table" and t.data or nil
  if not d then return nil end
  return { step = tonumber(d.step), kind = d.type, title = t.helper and D:WithoutHelper(d.title or t.title, t.helper[1], t.helper[2]) or d.title or t.title, text = d.text,
    quests = type(d.titles) == "table" and d.titles or nil, objectives = type(d.objectives) == "table" and d.objectives or nil,
    how = type(d.how) == "string" and d.how or nil, todo = type(d.todo) == "table" and #d.todo > 0 and d.todo or nil,      -- (how to get there; what to do, a line a quest)
    why = type(d.why) == "table" and d.why or nil, npc = d.npc, level = d.level, from = d.from or t.source, icon = t.icon }
end
-- is what's being led to a quest hand-in? (user 2026-12-09: "Only play sounds for waypoints that are for
-- quest handins") - a Questicus step of type "turnin", or the game's tracked quest once it is complete
function I:IsHandIn()
  local t = current
  if not t then return false end
  local d = type(t.data) == "table" and t.data or nil
  if d and d.type == "turnin" then return true end
  if t.source == "quest" and type(t.data) == "number" and C_QuestLog and C_QuestLog.IsComplete then
    local ok, done = pcall(C_QuestLog.IsComplete, t.data)
    if ok and done == true then return true end
  end
  return false
end
-- the quest-complete fanfare (arriving, getting close) plays only for those; every other sound as before
-- (also just after one ended: arriving at the person you hand in to ends the leading before its sound)
I.handInSeen = -100
function I.SoundOK()
  if not (I.db and I.db.sound ~= false) then return false end
  local now = GetTime and GetTime() or 0
  if I:IsHandIn() then I.handInSeen = now; return true end
  return now - I.handInSeen < 3
end
function I:Targets() return targets end
function I:StopLeading() if TK:Current() then TK:Stop("you") end end
-- everything you stopped by hand leads again (the arrow's right-click, the step card's x ...)
function I:Resume()
  local n = 0
  for _, t in pairs(targets) do
    if t.done and t.doneWhy ~= "arrived" then t.done, t.doneWhy = nil, nil; n = n + 1 end
  end
  -- (the quest's spots go on too, and what you had picked on a dungeon's map)
  if I.Objectives and I.Objectives.paused then I.Objectives.paused = nil; if targets.quest then P:ReadGame() end end
  if I.Dungeon and I.Dungeon.Unstop and I.Dungeon.Unstop() then n = n + 1 end
  if I.char and I.char.waitPin then I.char.waitPin = nil; if not targets.pin then n = n + 1; P:ReadGame() end end
  if n > 0 then P:Refresh() end
  return n
end
function I:Paused()
  for _, t in pairs(targets) do if t.done and t.doneWhy ~= "arrived" then return t end end
end
-- what the route is worked out from right now (for a bug report: also kept in EverArrowDB.lastRoute)
I:Command("route", "how the route to the target is worked out right now", function()
  local here = D:PlayerPos()
  local tg = I.GetTarget and I:GetTarget()
  local N = I.Nav
  if not (here and tg and tg.pt and N) then I:Print("No target being led.") return end
  -- (what the arrow is following right now, before it's worked out again)
  local live = {}
  local okL, lr = pcall(function() return N:Route(here, tg.pt) end)
  for k, q in ipairs(okL and lr or {}) do if k <= 40 then live[#live + 1] = string.format("%.1f,%.1f%s", q.x, q.y, q.lift and "L" or "") end end
  if N.ForgetRoutes then N.ForgetRoutes() end
  local p = N:Path(here, tg.pt) or {}
  local L = N.last or {}
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pts = {}
  for k, q in ipairs(p) do if k <= 40 then pts[#pts + 1] = string.format("%.1f,%.1f%s", q.x, q.y, q.lift and "L" or "") end end
  local rec = {
    at = date and date("%Y-%m-%d %H:%M:%S") or "", map = map, indoors = IsIndoors and IsIndoors() or false,
    here = { i = here.i, x = here.x, y = here.y, fz = here.fz }, to = { i = tg.pt.i, x = tg.pt.x, y = tg.pt.y, fz = tg.pt.fz, m = tg.pt.m },
    source = tg.source, title = tg.title, src = L.src or "walk map", az = L.az, bz = L.bz, aLoose = L.aLoose, bLoose = L.bLoose,
    found = L.found, len = L.len, path = table.concat(pts, " "), live = table.concat(live, " "),
    fixed = N.FixedFor and N.FixedFor(tg.pt) and true or nil,
  }
  I.db.lastRoute = rec
  I:Print(("You %.1f, %.1f (map %s%s) -> %s %.1f, %.1f"):format(here.x, here.y, tostring(map), here.fz and ", down below" or "",
    tostring(tg.title or ""), tg.pt.x, tg.pt.y))
  I:Print(("From: %s  heights %s / %s  %d points"):format(rec.src, tostring(L.az), tostring(L.bz), #p))
  I:Print("Saved for the bug report (it's written on /reload).")
end)
I:Command("resume", "lead again to what you stopped", function()
  if I:Resume() > 0 then I:Print("Leading again.") else I:Print("Nothing was stopped.") end
end)
-- EverArrow:RegisterProvider("MyAddon", priority)  (priority: 1-99; your own map pin is 100)
function I:RegisterProvider(name, priority)
  if type(name) ~= "string" then return false end
  registered[name] = math.max(1, math.min(99, tonumber(priority) or 40))
  return true
end
-- EverArrow:Route(from, to) -> { point, ... } (world points { i, x, y }) round walls, or nil.
-- from = nil: where you stand. Points are given like targets ({ map, x, y } or { i, wx, wy }).
function I:Route(from, to)
  if not D:Load() then return nil end
  local a = from and pointOf(from) or D:PlayerPos()
  local b = pointOf(to)
  if not (a and b) or a.i ~= b.i or not I.Nav then return nil end
  local ok, list = pcall(I.Nav.Route, I.Nav, a, b)
  if ok and type(list) == "table" and #list > 0 then return list end
  return { b }
end
-- EverArrow:TravelPlan(from, to) -> { steps = { { type = "walk"/"fly"/"ride"/"hearth", text, to }, ... }, t = seconds }
-- 4th argument, for a list with many of them (R-19): { quick = true } = without the walking map (a walk is a guess, unless it was worked out
-- before); { tick = fn } = the same answer as always, fn is called every ms or so: yield there, in a coroutine and with no pcall in between
function I:TravelPlan(from, to, name, opts)
  if not D:Load() then return nil end
  local a = from and pointOf(from) or D:PlayerPos()
  local b = pointOf(to)
  if not (a and b) then return nil end
  if opts and opts.tick then return TR:Route(a, b, name or "Target", { tick = opts.tick, quick = opts.quick }) end
  local ok, route = pcall(TR.Route, TR, a, b, name or "Target", opts and opts.quick and { quick = true } or nil)
  return ok and route or nil
end

-- the hearthstone (user 2026-12-25): is it left out of the ways? "off" (the switch), "now" (for 30 minutes), nil = used.
-- Set it here too: every change is told to "HEARTH" ("on" / "off" / "now")
function I:HearthOff() return TR:HearthOff() end
function I:SetHearth(on) TR:SetHearth(on) end
function I:HearthNotNow(on) TR:HearthNotNow(on) end
I:On("IN_HEARTH_USE", function(what)
  -- (a plan being made still counts with the stone as it was. With steps up Guide.lua plans again itself)
  if planning and planning == current and not (I.Guide and I.Guide:Active()) then P.Relead() end
  tell("HEARTH", what)
end)

-- ------------------------------------------------------------------ waiting for you
-- Questicus' Pause and Stop (user 2026-12-26: "if a user presses pause or stop in questicus, ever arrow should clear its task and wait for
-- instruction from the user"; ticket T-0039): what is led to goes, and nothing leads by itself - the quest the game happens to track, a
-- dungeon's quest spots - until you ask: a quest you click, a map pin, a /way, EyeKneed. Your corpse still leads, and a farming route of
-- EyeKneed's goes on: it's yours, with its own End route.
-- EverArrow:Wait(true): the button was pressed; Wait(true, true): still so (after a /reload); Wait(false): the guide goes on
local farmSeen
local function farm()
  local R = rawget(_G, "EyeKneed")
  R = type(R) == "table" and rawget(R, "Run")
  if type(R) ~= "table" or type(R.Route) ~= "function" then return nil end
  local ok, r = pcall(R.Route)
  return ok and r or nil
end
function P.Waiting()
  if P.waiting ~= nil then return P.waiting end
  -- (just logged in, and Questicus hasn't said yet)
  -- (an older Questicus never says "go on": only one that knows about waiting)
  local QQ = rawget(_G, "Questicus")
  local A = type(QQ) == "table" and rawget(QQ, "Arrow")
  return I.char ~= nil and I.char.waiting == true and type(A) == "table" and rawget(A, "Pressed") ~= nil
end
function I:Waiting() return P.Waiting() end
-- (Guides.lua: a step you stopped yourself, not the Pause)
function P.StoppedByYou(source)
  local t = targets[source]
  return t and t.done and t.doneWhy == "you" and not t.byWait or false
end
-- your latest word counts: something you asked for after picking a quest leads instead of it (each stop of a farm isn't a new wish)
local AUTO = { Guidelime = true, OpenXP = true, Dugi = true, Zygor = true, Questicus = true, quest = true, corpse = true, RestedXP = true, dungeonpick = true, dungeon = true, pin = true }
function P.NewWish(source)
  if not (P.waiting and P.focusQid) or AUTO[source] or source:find("^EverArrow") then return end
  local r = source == "EyeKneed" and farm() or nil
  if r and r == farmSeen then return end
  farmSeen = r
  P.focusQid = nil
  if I.Objectives then I.Objectives:Drop() end
  targets.quest = nil
end
-- something new to lead to: is it your word (not a guide's next step, nor the next stop of the farm that was going on already)?
local MINE = { pin = true, dungeonpick = true }
local asked, gone
local function overRide(t, new, old)
  local source, at = new.source, GetTime and GetTime() or 0
  -- (EyeKneed takes its last place away and sets the next in one go; a list goes on to its next one)
  if old and old == latest and source ~= RIDE or gone and gone.source == source and gone.at == at then gone = nil; give(new) return end
  if source == RIDE then
    give(new)
    rideFarm = farm()
    local E = rawget(_G, "EyeKneed")
    if not asked and type(E) == "table" and type(rawget(E, "On")) == "function" then
      asked = true
      pcall(E.On, E, "IN_RUN_DONE", function() rideFarm = nil end)      -- (the same one started again is a new wish)
    end
    return
  end
  local l = holds()
  if not l or l == new or t.auto or P.auto or AUTO[source] and not MINE[source] or source:find("^EverArrow") then return end
  if source == "EyeKneed" then
    local r = farm()
    if r and r == rideFarm and (t.stay or type(r.zone) == "string" and tostring(t.title):sub(1, #r.zone + 8) == r.zone .. " route (") then return end
  end
  if source == "EyeKneed" or source == "way" then
    take(l); give(new)
    if source == "way" then rideFarm = farm() end             -- (a run that's on already: its next stops come after this one too)
  -- (another addon's waypoint, your pin, a pick on a dungeon's map: where they come first anyway)
  elseif I:BestTargetExcept(l.source) == new then take(l) end
end
P.OverRide = overRide
function P.Gone(source) gone = { source = source, at = GetTime and GetTime() or 0 } end
function I:Wait(on, still)
  on = on == true
  if P.waiting == on and (not on or still) then return end      -- (pressed again while waiting: what you picked since goes too)
  local was = P.waiting
  P.waiting = on
  if I.char then I.char.waiting = on or nil end
  farmSeen = on and farm() or nil
  if on and not still then
    P.focusQid = nil
    if I.Dungeon and I.Dungeon.Picked and I.Dungeon.Picked() then pcall(I.Dungeon.Pick, nil) end
    -- (your map pin stays on the map; it leads again once you move it)
    local m, x, y
    if not (I.Waypoint.IsOurs and I.Waypoint:IsOurs()) then m, x, y = P.UserPin() end
    if I.char then I.char.waitPin = m and { m, x, y } or nil end
    local gone = {}
    for s, t in pairs(targets) do
      if s ~= "corpse" and s ~= "quest" and s ~= "Questicus" and not t.done and not (s == "EyeKneed" and farmSeen) then gone[#gone + 1] = t end
    end
    -- (a dungeon's quest spots aren't yours to resume: stopped by "you" they would stay off, also after Go on)
    for _, t in ipairs(gone) do
      if t.source == "dungeon" then targets.dungeon = nil else t.done, t.doneWhy, t.byWait = true, "you", true end
    end
    I:ClearTarget("Questicus", true)
    for _, t in ipairs(gone) do tell("STOPPED", t, "you") end
  end
  -- (going on: a quest picked through the guide is its own again)
  if not on and (P.focusBy or was and P.focusQid) then P.focusBy, P.focusQid = nil, nil; I:ClearTarget("quest", true) end
  if on and not P.focusQid then
    if I.Objectives then I.Objectives:Drop() end
    I:ClearTarget("quest", true)
  end
  P:Refresh()
  if I.Dungeon and I.Dungeon.LeadSoon then I.Dungeon.LeadSoon() end
  P:ReadGame()
end

-- ------------------------------------------------------------------ the game's own tracking
local function otherLeads()
  -- EyeKneed / Questicus (until they hand their arrows over to EverArrow) put pins of their own
  local E = rawget(_G, "EyeKneed")
  -- (an EyeKneed that hands everything to EverArrow - 1.6.33 on, EverArrow ships with it - puts no pin of its own)
  if E and E.Track and E.Track.Current and E.Track:Current() and not (E.Track.Handed and E.Track:Handed()) then return true end
  return false
end
-- (Questicus has no arrow or navigation of its own since its #271 - it hands EverArrow its steps, your corpse and
-- your /ways. With nothing handed - no route, a collection-only mode - EverArrow follows the quest you track in the
-- game. User: yes, follow the tracked quest whenever Questicus isn't giving a step. Only an old Questicus with its
-- own arrow, not handed over, would still lead by itself.)
local function questicusGuides()
  local Q = rawget(_G, "Questicus")
  local A = Q and Q.Arrow
  if not (A and Q.Nav and not Q.Nav.ea) then return false end
  if A.ceded then return false end
  if A.EverArrow then
    local ok, handed = pcall(A.EverArrow)
    if ok and handed then return false end
  end
  return true
end
local function userPin()
  local wp = C_Map and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
  if not wp or not wp.position then return end
  local x, y = wp.position.x, wp.position.y
  if wp.position.GetXY then x, y = wp.position:GetXY() end
  if I.Secret(x) or type(x) ~= "number" then return end
  return wp.uiMapID, x, y
end
P.UserPin = userPin
local function questSpot(qid)
  if C_QuestLog and C_QuestLog.GetNextWaypoint then
    local ok, map, x, y = pcall(C_QuestLog.GetNextWaypoint, qid)
    if ok and type(map) == "number" and type(x) == "number" and not I.Secret(x) then return map, x, y end
  end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local tries = 0
  while map and tries < 3 do
    tries = tries + 1
    if C_QuestLog and C_QuestLog.GetQuestsOnMap then
      local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
      if ok and type(list) == "table" then
        for _, q in ipairs(list) do
          if q.questID == qid and type(q.x) == "number" and not I.Secret(q.x) then return map, q.x, q.y end
        end
      end
    end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    map = info and info.parentMapID
    if map == 0 then map = nil end
  end
end
local function questTitle(qid)
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, t = pcall(C_QuestLog.GetTitleForQuestID, qid)
    if ok and type(t) == "string" and not I.Secret(t) then return t end
  end
  return "Tracked quest"
end

-- nothing left to do but hand it in?
local function handIn(qid)
  if not C_QuestLog then return false end
  if C_QuestLog.IsComplete then
    local ok, done = pcall(C_QuestLog.IsComplete, qid)
    if ok and done == true then return true end
  end
  if C_QuestLog.GetQuestObjectives then
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
    if ok and type(list) == "table" then
      for _, o in ipairs(list) do if type(o) == "table" and not o.finished then return false end end
      return true
    end
  end
  return false
end

-- a quest with nothing to kill, use or collect: only somebody to go to
local function noObjectives(qid)
  local q = D.db and D.db.qx and D.db.qx[qid]
  if type(q) ~= "table" then return false end
  for _, k in ipairs({ 8, 9, 10 }) do if type(q[k]) == "table" and next(q[k]) ~= nil then return false end end
  return true
end

local lastSuper                 -- (the quest the game tracked last)
function P:ReadGame()
  -- (on a flight the game's quest marker moves about under you: nothing is re-read until you land, or
  -- the way would be planned again in mid-air)
  if I.OnTaxi() then P.readOnLanding = true return end
  P.readOnLanding = nil
  if not (I.ready and I.db.follow) then
    if targets.pin then I:ClearTarget("pin") end
    if targets.quest then I:ClearTarget("quest") end
    return
  end
  -- 1. your map pin
  local m, x, y = userPin()
  -- (the pin that was there when you pressed Pause / Stop: cleared from the arrow, until you put another one)
  local wp = I.char and I.char.waitPin
  if wp then
    if m == wp[1] and math.abs(x - wp[2]) < 0.001 and math.abs(y - wp[3]) < 0.001 then m = nil else I.char.waitPin = nil end
  end
  if m and not targets.pin and I.Waypoint.Leftover and I.Waypoint:Leftover(m, x, y) then
    -- EverArrow's own pin left over from before a /reload (the game keeps it): not yours - it would
    -- otherwise become "Map pin" (priority 100) and push Questicus' step / the route out (r19)
    -- (Waypoint:Leftover took it back as EverArrow's pin: IsOurs() is true from now on)
  elseif m and I.Waypoint:IsOurs() then
    -- the pin EverArrow put down itself for what it leads to: not a new wish
  elseif m and not otherLeads() then
    I:SetTarget({ source = "pin", map = m, x = x, y = y, title = "Map pin" })
  elseif targets.pin and not (current and current.source == "pin" and TK:Current()) then
    I:ClearTarget("pin")
  elseif targets.pin and not m then
    I:ClearTarget("pin")
  end
  -- 2. the quest you are tracking - the one you picked yourself first (EverArrow's own pin takes the game's focus to
  -- the pin, so what the game says now may be 0 while your pick still stands)
  local qid = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
  if type(qid) ~= "number" or I.Secret(qid) then qid = 0 end
  if qid > 0 then lastSuper = qid end
  if P.focusQid and not P.focusBy and qid > 0 and qid ~= P.focusQid then P.focusQid = nil end   -- (another quest focused since)
  if P.focusQid then qid = P.focusQid end
  if qid > 0 and (P.focusQid or not questicusGuides() and not P.Waiting()) then
    -- its kill / collect spots, one after the other (Objectives.lua); when it has none left - or none at
    -- all - the spot the game itself gives (the hand-in)
    if I.Objectives and I.Objectives.paused == qid then
      -- (you stopped it: left alone till you track something again or resume)
    elseif not (I.Objectives and I.Objectives:Follow(qid)) then
      local qm, qx, qy = questSpot(qid)
      if qm then
        -- (handed in to someone who walks a route: along it - Patrol.lua)
        local at = I.Patrol and D:Load() and pointOf({ map = qm, x = qx, y = qy })
        I:SetTarget({ source = "quest", map = qm, x = qx, y = qy, title = questTitle(qid), nopin = true, data = qid,
          mob = at and (handIn(qid) or noObjectives(qid)) and I.Patrol.Ender(qid, at) or nil })
      elseif targets.quest and targets.quest.data ~= qid then
        I:ClearTarget("quest")                 -- (nobody knows a place for this one: not on to the last quest's)
      end
    end
  else
    if I.Objectives then I.Objectives:Drop() end
    if targets.quest then I:ClearTarget("quest") end
  end
end
local function readSoon()
  I.Throttle("eagame", 0.2, function()
    P:ReadGame()
    -- (waiting: in a dungeon only the quest you picked leads - another one picked, or none)
    if P.Waiting() and I.Dungeon and I.Dungeon.LeadSoon then I.Dungeon.LeadSoon() end
  end)
end
-- a quest focused by you, not by the game picking one for you (QuestSuperTracking_*: after accepting / finishing a
-- quest) or by an addon handing EverArrow its steps: you clicked it - it leads now, and the arrow's words are its
local function pickedByYou()
  local st = debugstack and debugstack(3, 12, 0) or ""
  if type(st) ~= "string" then return true end
  if st:find("QuestSuperTracking_", 1, true) or st:find("SuperTrackManager", 1, true) then return false end
  if st:find("AddOns/EverArrow", 1, true) or st:find("AddOns\\EverArrow", 1, true) then return false end
  if st:find("AddOns/Questicus", 1, true) or st:find("AddOns\\Questicus", 1, true) then return false end
  return true
end
if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID and hooksecurefunc then
  hooksecurefunc(C_SuperTrack, "SetSuperTrackedQuestID", function(qid)
    if type(qid) ~= "number" or (I.Secret and I.Secret(qid)) then return end
    if not pickedByYou() then return end
    if qid > 0 then
      P.focusQid, P.focusBy, P.focusN = qid, nil, P.focusN + 1
      -- (the step card / words under the arrow follow at once)
      if targets.quest and targets.quest.data ~= qid then I:ClearTarget("quest") end
      if I.Objectives then I.Objectives:Drop() end
      if holds() then P:Refresh() end
    elseif P.focusQid then
      P.focusQid = nil                                    -- (you took the focus off it)
    end
    readSoon()
  end)
end
-- waiting, and you click the button of the quest the game tracks already: the game takes its focus off (POIButtonMixin:OnClick calls
-- ClearAllSuperTracked) - your first click has to lead there all the same
I:On("SUPER_TRACKING_CHANGED", function()
  local ok, q = pcall(C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID or function() end)
  if ok and type(q) == "number" and not I.Secret(q) and q > 0 then lastSuper = q end
end)
if C_SuperTrack and C_SuperTrack.ClearAllSuperTracked and hooksecurefunc then
  hooksecurefunc(C_SuperTrack, "ClearAllSuperTracked", function()
    local st = debugstack and debugstack(2, 12, 0) or ""
    if not (P.Waiting() and type(st) == "string" and st:find("POIButton", 1, true)) then return end
    if P.focusQid then I:LeadQuest(nil) elseif lastSuper then I:LeadQuest(lastSuper) end
  end)
end
I:On("QUEST_REMOVED", function(qid)
  -- (the focused quest handed in / dropped: the focus goes, and who leads is decided again at once)
  if P.focusQid and qid == P.focusQid then
    P.focusQid = nil
    if targets.quest and targets.quest.data == qid then I:ClearTarget("quest") else P:Refresh() end
  end
end)

-- a quest you focused through another addon - clicking its pin on the minimap or the map (Questicus; user: "make
-- it so I can get set focus on a quest by clicking it on the minimap ... and map"): the same as picking it in the
-- quest log - it leads, over a guide's step (FOCUS 92), with its own name and objectives. The same quest again:
-- the focus comes off. Only quests in your log (-> true); for one you can pick up, lead to its giver instead.
function I:FocusQuest(qid)
  qid = tonumber(qid)
  if not qid or qid <= 0 then return false end
  -- (a dock, or what you picked after it, has the lead meanwhile: clicked again, it's the quest you want)
  if P.focusQid == qid and not (holds() and not latest.done and targets.quest and targets.quest.data == qid) then
    P.focusQid = nil
    -- (the game's own focus comes off too, or the tracked-quest reader leads to it again)
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, 0) end
    if targets.quest and targets.quest.data == qid then I:ClearTarget("quest") end
    readSoon()
    return true
  end
  local inLog = true
  if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
    local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
    inLog = ok and idx ~= nil and idx ~= 0
  end
  if not inLog then return false end
  P.focusQid, P.focusBy, P.focusN = qid, nil, P.focusN + 1
  -- (the game's own focus too: its quest tracker and map show it - EverArrow's own call isn't taken as a new pick)
  if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, qid) end
  if targets.quest and targets.quest.data ~= qid then I:ClearTarget("quest") end
  if I.Objectives then I.Objectives:Drop() end
  if holds() then P:Refresh() end                            -- (its spot is known already: nothing new comes to look who leads)
  readSoon()
  return true
end
-- the same for an addon you picked it in, the game's own tracking left alone (Questicus while it's paused); nil: no quest any more. In your
-- log -> true. It ends with the wait
function I:LeadQuest(qid)
  qid = tonumber(qid)
  if qid and C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
    local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
    if not (ok and idx ~= nil and idx ~= 0) then return false end
  end
  P.focusQid, P.focusBy, P.focusN = qid, qid and true or nil, P.focusN + 1
  if targets.quest and targets.quest.data ~= qid then I:ClearTarget("quest", true) end
  if I.Objectives then I.Objectives:Drop(); if I.Objectives.paused == qid then I.Objectives.paused = nil end end
  if holds() then P:Refresh() end
  readSoon()
  return qid ~= nil
end
function I:FocusedQuest() return P.focusQid end
I:On("USER_WAYPOINT_UPDATED", readSoon)
I:On("SUPER_TRACKING_CHANGED", readSoon)
I:On("QUEST_POI_UPDATE", function() if targets.quest then I.Throttle("eaquest", 1.5, function() P:ReadGame() end) end end)
I:On("QUEST_REMOVED", readSoon)
I:On("PLAYER_CONTROL_GAINED", function() if P.readOnLanding then I.After(1.5, function() P:ReadGame() end) end end)
I:On("PLAYER_ENTERING_WORLD", function() I.After(3, function()
  P:ReadGame()
  -- (on another continent now, a hearth, a portal, a summoning: a plain walk planned over there is no way any more. A trip in steps
  -- looks after itself - Guide.lua)
  local h = D:PlayerPos()
  if current and leadAt and h and h.i and h.i ~= leadAt and not I.OnTaxi() and not (I.Guide and I.Guide.Describe and I.Guide:Describe()) then P.Relead() end
end) end)

-- ------------------------------------------------------------------ TomTom's job
-- Addons call TomTom:AddWaypoint(map, x, y, { title = ... }) (x, y 0-1) and get a "uid" back, which
-- they hand to TomTom:RemoveWaypoint(uid). With the real TomTom installed EverArrow listens in; with no
-- TomTom it provides the table itself (settings: "Do TomTom's job").
P.ttAll = {}
local function ttLead(uid, title)
  P.ttUid = uid
  I:SetTarget({ source = "tomtom", map = uid[1], x = uid[2], y = uid[3], title = title or uid.title, spot = ("%s:%.4f:%.4f"):format(tostring(uid[1]), uid[2], uid[3]) })
end
local function ttAdd(map, x, y, opts)
  opts = type(opts) == "table" and opts or {}
  local uid = { map, x, y, title = opts.title or "Waypoint", from = opts.from }
  if I.db and I.db.tomtom ~= false and type(map) == "number" and type(x) == "number" and type(y) == "number" then
    P.ttUid = uid
    -- (all of them are remembered: an addon asks about the ones it set before)
    P.ttAll[#P.ttAll + 1] = uid
    if #P.ttAll > 500 then table.remove(P.ttAll, 1) end
    ttLead(uid)
  end
  return uid
end
local function ttKnown(uid)
  for _, u in ipairs(P.ttAll) do if sameUid(uid, u) then return u end end
end
local function ttNearest()
  local here, best, bd = D:PlayerPos(), nil, nil
  for _, u in ipairs(here and P.ttAll or {}) do
    local pt = pointOf({ map = u[1], x = u[2], y = u[3] })
    local d = pt and pt.i == here.i and D.Dist(here, pt)
    if d and (not bd or d < bd) then best, bd = u, d end
  end
  return best
end
local function ttRemove(uid)
  if uid == nil then P.ttAll = {} else for k = #P.ttAll, 1, -1 do if sameUid(uid, P.ttAll[k]) then table.remove(P.ttAll, k) end end end
  if uid == nil or sameUid(uid, P.ttUid) then
    P.ttUid = nil
    -- (you had stopped it: nothing starts by itself)
    local t = targets.tomtom
    local stopped = t and t.done and t.doneWhy == "you"
    I:ClearTarget("tomtom")
    if not stopped then P.ttNext() end
  end
end
-- one reached or taken away: on to the nearest that's left, as TomTom does (a moment later: most addons take one away to set another)
function P.ttNext()
  if #P.ttAll == 0 then return end
  I.After(0.3, function()
    if P.ttUid or not P.standIn or I.db.tomtom == false then return end
    local u = ttNearest()
    if u then P.auto = true; pcall(ttLead, u); P.auto = nil end
  end)
end
local function args(self, ...)        -- TomTom:Fn(...) and TomTom.Fn(...) both work
  if self == rawget(_G, "TomTom") then return ... end
  return self, ...
end
function P:StandIn()
  if rawget(_G, "TomTom") ~= nil or P.standIn then return end
  local t = { EverArrow = true, version = "EverArrow " .. I.version, waypoints = {} }
  t.profile = { arrow = { enable = true, arrival = 10 }, general = {}, persistence = { cleardistance = 10 }, block = {}, mapcoords = {}, poi = {} }
  t.db = { profile = t.profile, RegisterCallback = function() end }
  function t.AddWaypoint(...) local m, x, y, o = args(...); return ttAdd(m, x, y, o) end
  function t.AddMFWaypoint(...) local m, _, x, y, o = args(...); return ttAdd(m, x, y, o) end
  function t.AddZWaypoint(...) local _, _, x, y, title = args(...)
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    return ttAdd(m, (x or 0) / 100, (y or 0) / 100, { title = title })
  end
  function t.RemoveWaypoint(...) local uid = args(...); ttRemove(uid) end
  function t.ClearWaypoint(...) local uid = args(...); ttRemove(uid) end
  function t.ClearAllWaypoints() ttRemove(nil) end
  function t.SetCrazyArrow(...) local uid, _, title = args(...)
    if type(uid) == "table" and uid ~= P.ttUid and type(uid[2]) == "number" and type(uid[3]) == "number" then ttLead(uid, title) end
  end
  function t.IsValidWaypoint(...) local uid = args(...); return uid ~= nil and ttKnown(uid) ~= nil end
  function t.WaypointExists(...) local m, x, y = args(...)
    for _, u in ipairs(P.ttAll) do
      if u[1] == m and type(x) == "number" and type(y) == "number" and math.abs(u[2] - x) < 0.0005 and math.abs(u[3] - y) < 0.0005 then return true end
    end
    return false
  end
  function t.IsCrazyArrowEmpty() return P.ttUid == nil end
  function t.GetDistanceToWaypoint(...) local uid = args(...)
    local here = D:PlayerPos()
    local pt = type(uid) == "table" and pointOf({ map = uid[1], x = uid[2], y = uid[3] })
    if here and pt and here.i == pt.i then return D.Dist(here, pt) end
  end
  function t.GetCurrentPlayerPosition()
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = m and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(m, "player")
    if pos then local x, y = pos:GetXY(); return m, x, y end
  end
  function t.GetClosestWaypoint() return ttNearest() or P.ttUid end
  function t.SetClosestWaypoint() local u = ttNearest(); if u then t.SetCrazyArrow(u) end; return P.ttUid end
  function t.DefaultCallbacks() return {} end
  function t.RegisterCallback() end
  function t.Printf() end
  function t.ReloadOptions() end
  function t.ReloadWaypoints() end
  function t.ShowHideCrazyArrow() end
  function t.ShowHideWorldCoords() end
  function t.ShowHideCoordBlock() end
  function t.GetKeyArgs(...) local m, x, y, title = args(...); return ("%s:%s:%s:%s"):format(tostring(m), tostring(x), tostring(y), tostring(title)) end
  _G.TomTom = t
  P.standIn = t
end
function P:HookTomTom()
  local t = rawget(_G, "TomTom")
  if type(t) ~= "table" or t.EverArrow or P.hooked or not hooksecurefunc then return end
  P.hooked = true
  if type(t.SetCrazyArrow) == "function" then
    hooksecurefunc(t, "SetCrazyArrow", function(_, uid, _, title)
      if I.db.tomtom == false or type(uid) ~= "table" or uid.corpse then return end
      P.ttUid = uid
      I:SetTarget({ source = "tomtom", map = uid[1], x = uid[2], y = uid[3], title = title or uid.title or "Waypoint" })
    end)
  end
  if type(t.RemoveWaypoint) == "function" then
    hooksecurefunc(t, "RemoveWaypoint", function(_, uid)
      -- (TomTom takes a waypoint off as you pass it: along a creature's route that's no end - Patrol.lua)
      local c = targets.tomtom
      if c and c == current and c.patrol and I.Patrol and I.Patrol.Walking() then return end
      if sameUid(uid, P.ttUid) then ttRemove(uid) end
    end)
  end
end
-- (before PLAYER_LOGIN, so addons that look for TomTom when they start find it)
I:On("IN_LOADED", function() if I.db.tomtom ~= false then P:StandIn() end end)
I:On("IN_READY", function()
  P:HookTomTom()
  I.After(2, function() P:ReadGame() end)
end)

-- ------------------------------------------------------------------ commands
I:Command("stop", "stop leading", function() I:StopLeading() end)
-- (/everarrow way: Points.lua)
I:Command("targets", "who is asking EverArrow to lead, and who wins", function()
  local n = 0
  for s, t in pairs(targets) do
    n = n + 1
    I:Print(("%s%s: %s (priority %d)%s"):format(t == current and "|cff7fdc5a> |r" or "", s, tostring(t.title), prio(t), t.done and " - done" or ""))
  end
  if n == 0 then I:Print("Nobody is asking. Put a pin on the map, track a quest, or /everarrow way 50 50.") end
  I:Print("TomTom: " .. (P.standIn and "EverArrow does its job" or (P.hooked and "installed - EverArrow listens in" or "not used")))
end)


-- ------------------------------------------------------------------ your corpse
-- While you're a ghost EverArrow leads you back to your body itself - before any guide's step, and walking only
-- (a ghost can't take a flight, a boat or the hearth). Ticket T-0030: "arrow doesn't lead to corpse when dead it
-- sends you to the next quest objective" - it only came from Questicus' hand-over, and through the trip planner.
local deathAt, deathInst                 -- where you died; the instance it was in (map id), if one
local deathInside                        -- where in it you were last placed ({ x, y, why }), for the door back
-- (kept across a /reload or a crash while you're a ghost)
local function keepDeath()
  if I.char then I.char.death = deathInst and { inst = deathInst, x = deathInside and deathInside.x, y = deathInside and deathInside.y, why = deathInside and deathInside.why, at = time and time() or 0 } or nil end
end
local function backDeath()
  local k = I.char and I.char.death
  if deathInst or type(k) ~= "table" then return end
  if (time and time() or 0) - (k.at or 0) > 21600 then I.char.death = nil return end
  deathInst, deathInside = k.inst, k.x and { x = k.x, y = k.y, why = k.why } or nil
end
local function UnitIsDeadOrGhost_safe()
  local ok, d = pcall(UnitIsDeadOrGhost, "player")
  return ok and d == true
end
local function ghost()
  local ok, g = pcall(UnitIsGhost, "player")
  return ok and g == true
end
function P.CorpseSpot()
  if not ghost() then return nil end
  backDeath()
  -- (died inside an instance, released outside: its entrance - a ghost reaching it comes back to life inside.
  -- User 2026-12-19: "Workout dungeon entrances for death runs")
  if deathInst then
    local okH, here = pcall(D.PlayerPos, D)
    here = okH and here or nil
    if not (here and here.i == deathInst) then
      -- (r85: a dungeon with more doors - the one for the part you died in: user 2026-12-22)
      local e = I.Entrance and I.Entrance(deathInst, here, deathInside)
      if e then return { i = e.i, x = e.x, y = e.y, z = e.z, title = "Your corpse - " .. e.name .. (I.DOORS and I.DOORS[deathInst] and "" or " entrance") } end
    end
  end
  if C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_Map and C_Map.GetBestMapForUnit then
    local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
    map = okM and map or nil
    -- (the map you're on, then its parents: from a graveyard in the next zone the body is on the continent's map)
    for _ = 1, 5 do
      if not map or I.Secret(map) then break end
      local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
      if ok and pos then
        local mx, my
        if pos.GetXY then mx, my = pos:GetXY() else mx, my = pos.x, pos.y end
        if type(mx) == "number" and type(my) == "number" and not I.Secret(mx) and not I.Secret(my) and (mx > 0 or my > 0) then
          local i, x, y = D:WorldPos(map, mx, my)
          if i then return { i = i, x = x, y = y } end
        end
      end
      local okI, info = false, nil
      if C_Map.GetMapInfo then okI, info = pcall(C_Map.GetMapInfo, map) end
      map = okI and type(info) == "table" and info.parentMapID or nil
      if map == 0 then map = nil end
    end
  end
  -- (where you died - unless that was inside an instance and you're out at the graveyard now: no lead to a spot
  -- on another map)
  if deathAt then
    local okH, here = pcall(D.PlayerPos, D)
    if okH and here and here.i ~= deathAt.i then return nil end
  end
  return deathAt
end
local function corpse()
  -- (in a battleground or an arena you wait at the spirit healer: no running back)
  local okI, inside, kind = pcall(IsInInstance)
  local pvp = okI and inside and (kind == "pvp" or kind == "arena")
  if ghost() and not pvp then
    local p = P.CorpseSpot()
    if p then
      I:SetTarget({ source = "corpse", i = p.i, wx = p.x, wy = p.y, wz = p.z, title = p.title or "Your corpse", mode = "waypoint",
        stay = true, quiet = true, nopin = true })
    end
  else
    if targets.corpse then I:ClearTarget("corpse", true) end
    if not ghost() and not UnitIsDeadOrGhost_safe() then
      if deathInst or (I.char and I.char.death) then deathInst, deathInside = nil, nil; keepDeath() end
      deathAt = nil
    end
  end
end
P.Corpse = corpse
I:On("PLAYER_DEAD", function()
  local okP, here = pcall(D.PlayerPos, D)
  deathAt = okP and here or nil
  -- (inside an instance the game gives no position, but which instance it is: Dungeon.lua)
  local okI, inst = false, nil
  if I.Dungeon and I.Dungeon.Inst then okI, inst = pcall(I.Dungeon.Inst) end
  deathInst = okI and inst or nil
  -- (where EverArrow last placed you inside it - Dungeon.lua's landmarks)
  deathInside = nil
  if deathInst and I.Dungeon and I.Dungeon.State then
    local okS, st = pcall(I.Dungeon.State)
    local a = okS and type(st) == "table" and st.inst == deathInst and st.anchor or nil
    -- (walked far since that spot: it says little - the door you came in by then, when that's known)
    -- (followed by a minimap ping: where you really died - Ping.lua)
    local p = okS and type(st) == "table" and st.inst == deathInst and I.Ping and I.Ping.At() or nil
    if p then a = { x = p.x, y = p.y, why = "followed" } end
    local far = not p and okS and type(st) == "table" and (tonumber(st.moved) or 0) >= 200 and I.CameInBy and I.CameInBy(deathInst)
    if type(a) == "table" and a.x and a.y and not far then deathInside = { x = a.x, y = a.y, why = a.why } end
  end
  keepDeath()
end)
for _, ev in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
  I:On(ev, function() I.After(0.5, corpse) end)
end
-- (the game's corpse marker can come a moment after releasing; looked at again every 2 s while a ghost)
local cacc = 0
local cframe = CreateFrame("Frame")
cframe:SetScript("OnUpdate", function(_, el)
  cacc = cacc + el
  if cacc < 2 then return end
  cacc = 0
  if targets.corpse or ghost() then corpse() end
end)
