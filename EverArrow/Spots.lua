-- EverArrow spots: another addon hands over a set of creature / object spots and EverArrow follows them the way it
-- follows a quest's kill objective (Objectives.lua rules). EyeKneed's creature farming routes use it (user
-- 2026-12-13: "it should populate the minimap with the location of the mobs in the route and navigate the mobs
-- as if it was a quest with kill objectives").
--   EverArrow:FollowSpots{ source, id, title, entries = { { key = "c123", pt = { i, x, y }, name }, ... },
--                          priority?, pins? (default true) }   -> true / false, why
--   EverArrow:StopSpots(source)        EverArrow:SpotsFollowing(source) -> { title, n, cooling } or nil
-- * The arrow goes to the closest spot that isn't waiting for its respawn and stays with it until you're there;
--   another only takes over when it is right beside you while yours is still far off.
-- * A creature of the set killed by you near a spot (or looted there) puts that spot on its respawn timer
--   (EverArrow's measured / ForeverDB's / 5 min); a spot reached with none of them in sight is called empty the
--   same way. Every spot waiting: the one back first.
-- * One of them in sight: the skull goes over it and the big arrow says so (Objectives.lua O.Sight).
-- * Minimap: a dot on every spot in range - gold = open, grey = waiting, the one you're led to bigger.
-- * Never ends by itself: the addon that handed it over stops it (or you stop it in EverArrow).
local I = EverArrow
local D = I.Data
local SP = {}
I.Spots = SP

local SIDE, FARCUR = 25, 80
local EXACT, STUCK = 6, 14
local NEAR = 60
local SCAN_C, SCAN_SEE = 2.5, 0.4

local sp                 -- the set being followed (one at a time)
function SP.State() return sp end

local O = function() return I.Objectives end
local function cool(e) local o = O(); if o then return o.OnCooldown(e) end return false end

local function choose(here)
  local best, bd, soon, su
  for _, e in ipairs(sp.entries) do
    local c, info = cool(e)
    local d = (here and here.i == e.pt.i) and D.Dist(here, e.pt) or D.FAR
    if c then
      if not su or info.u < su then soon, su = e, info.u end
    elseif not bd or d < bd then
      best, bd = e, d
    end
  end
  if not best then return soon, "waiting" end
  local cur = sp.cur
  if cur and cur ~= best and here and not cool(cur) and here.i == cur.pt.i then
    local dc = D.Dist(here, cur.pt)
    if not (bd <= SIDE and dc >= FARCUR) then best = cur end
  end
  return best, "open"
end

local function point(e, quiet)
  sp.cur, sp.at, sp.stillAt = e, nil, nil
  local label = sp.title .. (e.name and (": " .. e.name) or "")
  I:SetTarget({ source = sp.source, pt = e.pt, title = label, nopin = true, stay = true, quiet = quiet, data = sp.data, spot = I.Objectives and I.Objectives.SpotKey and I.Objectives.SpotKey(e) or nil,
    priority = sp.priority, mode = "waypoint", mob = type(e.key) == "string" and e.key:sub(1, 1) == "c" and e.key or nil })
end

function I:FollowSpots(spec)
  if type(spec) ~= "table" or type(spec.source) ~= "string" or type(spec.entries) ~= "table" then return false, "bad spec" end
  local entries = {}
  for _, e in ipairs(spec.entries) do
    local p = e.pt
    if type(p) == "table" and type(p.i or p[1]) == "number" and type(p.x or p[2]) == "number" then
      entries[#entries + 1] = { key = e.key, name = e.name, pt = { i = p.i or p[1], x = p.x or p[2], y = p.y or p[3] } }
    end
  end
  if #entries == 0 then return false, "no spots" end
  if sp and sp.source ~= spec.source then I:ClearTarget(sp.source) end
  sp = { source = spec.source, id = spec.id, data = "spots:" .. tostring(spec.id or spec.source), title = spec.title or spec.source,
    entries = entries, need = {}, names = {}, priority = spec.priority, pins = spec.pins ~= false }
  for _, e in ipairs(entries) do
    if type(e.key) == "string" and e.key:sub(1, 1) == "c" then sp.need[e.key] = true; sp.names[e.key] = e.name end
  end
  local e = choose(D:PlayerPos())
  if e then point(e, spec.quiet) end
  return true
end
function I:StopSpots(source)
  if not sp or (source and sp.source ~= source) then return end
  local s = sp
  sp = nil
  -- (also while something else leads: it would come back once that is done)
  local t = I:TargetOf(s.source)
  if t and t.data == s.data then I:ClearTarget(s.source) end
  if O() and O().HideMarker then O().HideMarker() end
end
function I:SpotsFollowing(source)
  if not sp or (source and sp.source ~= source) then return nil end
  local n = 0
  for _, e in ipairs(sp.entries) do if cool(e) then n = n + 1 end end
  return { title = sp.title, n = #sp.entries, cooling = n, cur = sp.cur }
end

-- ------------------------------------------------------------------ every half second
local function ours(t) return sp and t and t.source == sp.source and t.data == sp.data end
local function tick()
  if not sp or I.OnTaxi() or not I.ready then return end
  local t = I:GetTarget()
  if not ours(t) then return end                -- (something else leads right now: your pin ...)
  local here = D:PlayerPos()
  if not here then return end
  local o = O()
  local cur = sp.cur
  local tnow = GetTime and GetTime() or 0
  if cur and o and here.i == cur.pt.i and not cool(cur) and not t.patrol then          -- (a patrol: Patrol.lua)
    local d = D.Dist(here, cur.pt)
    local isC = type(cur.key) == "string" and cur.key:sub(1, 1) == "c"
    local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
    if I.Secret(speed) or type(speed) ~= "number" then speed = 0 end
    if speed > 0 then sp.stillAt = nil else sp.stillAt = sp.stillAt or tnow end
    -- (a friendly one has no enemy name plate: Objectives.lua O.Fixed)
    local fixed = isC and o.FixedAt(sp.entries, cur)
    local plates = isC and not fixed and o.PlatesOn()
    local reach = plates and o.PlateRange() or EXACT
    local wait = fixed and o.FIXED_WAIT or plates and SCAN_SEE or SCAN_C
    local onIt = d <= reach or (d <= STUCK and sp.stillAt and tnow - sp.stillAt >= 2)
    if onIt and not I.InCombat() and not o.Busy() and not o.Sight() and not (isC and o.Present(cur.key))
      and not (fixed and (o.Beside(cur.key) or o.Stays(sp.entries, cur))) then
      sp.at = sp.at or tnow
      if tnow - sp.at >= wait then o.Cool(cur, "empty"); sp.at = nil end
    else
      sp.at = nil
    end
  end
  local e = choose(here)
  if t.patrol and e and cur and e.key == cur.key and not cool(cur) then return end
  if e and e ~= sp.cur then point(e, true) end
end

-- a kill / loot of one of the set near a spot: that spot waits for its respawn
local function used(key)
  if not (sp and sp.need[key]) then return end
  local here = D:PlayerPos()
  if not here then return end
  local best, bd
  for _, e in ipairs(sp.entries) do
    if e.key == key and e.pt.i == here.i and not cool(e) then
      local d = D.Dist(here, e.pt)
      if d <= NEAR and (not bd or d < bd) then best, bd = e, d end
    end
  end
  -- (killed somewhere along its patrol route: the spot you were led to is its)
  local t = I:GetTarget()
  if not best and ours(t) and t.patrol and sp.cur and sp.cur.key == key and not cool(sp.cur) then best = sp.cur end
  if best and I.Patrol then I.Patrol.Forget(key) end
  -- (no offer to time its respawn: that belongs to a tracked quest's spots, which follow another list)
  if best and O() then O().Cool(best, "progress") end
  pcall(tick)
end
SP.Used = used
-- a kill: one of the set you were on dies (your target, soft target or one with its plate up) and it was yours -
-- not tapped by someone else. (Not the combat log: on this client registering COMBAT_LOG_EVENT_UNFILTERED is
-- forbidden to addons - "EverArrow tried to call UNKNOWN()" at every load, T-0022.)
local deadSeen = {}               -- GUID -> when: a corpse counted once (for 10 minutes - a looked-at old corpse isn't a new kill)
local function deathOf(unit)
  if not sp or type(unit) ~= "string" then return end
  if not (unit == "target" or unit == "softenemy" or unit:find("^nameplate")) then return end
  local okD, dead = pcall(UnitIsDead, unit)
  if not okD or I.Secret(dead) or dead ~= true then return end
  local g = UnitGUID and UnitGUID(unit)
  local now = GetTime and GetTime() or 0
  if type(g) ~= "string" or I.Secret(g) or (deadSeen[g] and now - deadSeen[g] < 600) then return end
  if UnitIsTapDenied then
    local okT, taken = pcall(UnitIsTapDenied, unit)
    if not okT or I.Secret(taken) or taken == true then return end
  end
  -- (the list stays small: old ones go)
  for k, t in pairs(deadSeen) do if now - t >= 600 then deadSeen[k] = nil end end
  deadSeen[g] = now
  local kind, id = I.ParseGUID(g)
  if kind == "Creature" and id then used("c" .. id) end
end
SP.DeathOf = deathOf
I:On("UNIT_HEALTH", deathOf)
I:On("UNIT_FLAGS", deathOf)
I:On("IN_LOOT", function(g)
  if not sp then return end
  local kind, id = I.ParseGUID(g)
  if deadSeen[g] then return end              -- (his death was counted)
  if type(g) == "string" then deadSeen[g] = GetTime and GetTime() or 0 end        -- (the same body opened again: once)
  if (kind == "Creature" or kind == "GameObject") and id then used((kind == "Creature" and "c" or "o") .. id) end
end)
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() pcall(tick) end) end
end)

-- ------------------------------------------------------------------ the minimap
local mm = { dots = {}, n = 0 }
local function getc(n)
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not f then return end
  local ok, v = pcall(f, n)
  if ok and v ~= nil then return tostring(v) end
end
local function hideDots() for k = 1, #mm.dots do mm.dots[k]:Hide() end; mm.n = 0 end
local function dot(k)
  local d = mm.dots[k]
  if d then return d end
  d = mm.frame:CreateTexture(nil, "OVERLAY", nil, 6)
  d:SetTexture("Interface\\COMMON\\Indicator-Yellow")
  mm.dots[k] = d
  return d
end
local function updateMini()
  if not (sp and sp.pins and Minimap and I.ready) or I.OnTaxi() or not Minimap:IsVisible() then
    if mm.n > 0 then hideDots() end
    return
  end
  local here = D:PlayerPos()
  if not here then return end
  if not mm.frame then
    mm.frame = CreateFrame("Frame", nil, Minimap)
    mm.frame:SetAllPoints(Minimap)
    mm.frame:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 4)
  end
  local TK = I.Track
  local k = TK and TK.MinimapScale and TK.MinimapScale() or 0.3
  local half = (Minimap:GetWidth() or 140) / 2 - 5
  local rot = getc("rotateMinimap") == "1"
  local f = rot and GetPlayerFacing and GetPlayerFacing() or 0
  if I.Secret(f) or type(f) ~= "number" then f = 0 end
  local cs, sn = math.cos(f), math.sin(f)
  local used = 0
  for _, e in ipairs(sp.entries) do
    if e.pt.i == here.i then
      local ex, ny = -(e.pt.y - here.y) * k, (e.pt.x - here.x) * k
      if rot then ex, ny = ex * cs + ny * sn, ny * cs - ex * sn end      -- (turned by MINUS your facing: what you face is at the top)
      if ex * ex + ny * ny < half * half then
        used = used + 1
        local d = dot(used)
        local waiting = cool(e)
        d:SetTexture(waiting and "Interface\\COMMON\\Indicator-Gray" or "Interface\\COMMON\\Indicator-Yellow")
        local size = (e == sp.cur) and 14 or 9
        d:SetSize(size, size)
        d:SetAlpha(waiting and 0.6 or 1)
        d:ClearAllPoints()
        d:SetPoint("CENTER", Minimap, "CENTER", ex, ny)
        d:Show()
      end
    end
  end
  for j = used + 1, #mm.dots do mm.dots[j]:Hide() end
  mm.n = used
end
SP.UpdateMini = updateMini
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.2, function() pcall(updateMini) end) end
end)

-- you stopped it in EverArrow: the set goes (the addon that handed it over hears STOPPED with why "you")
I:On("IN_READY", function()
  I:RegisterCallback("STOPPED", function(t, why)
    if why == "you" and ours(t) then sp = nil; hideDots() end
  end)
end)

I:Command("farmspots", "the spots another addon (EyeKneed's creature route) handed EverArrow to follow", function()
  if not sp then I:Print("No spots handed over right now.") return end
  local n = 0
  for _, e in ipairs(sp.entries) do if cool(e) then n = n + 1 end end
  I:Print(("%s (%s): %d spots, %d waiting to respawn."):format(sp.title, sp.source, #sp.entries, n))
end)
