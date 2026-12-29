-- EverArrow: when the boat or zeppelin is at the dock (r92). User 2026-12-23: "Workout way to add a time till arrival for
-- zepplins and boats when pathing to them".
-- Every ship runs a fixed round (ForeverDB spf.Routes: its length, when in it the ship reaches and leaves each stop,
-- and a line of marks with the moment it passes each). What the game doesn't say is where in its round a ship is now.
-- One look tells it, and from then on it's known without riding again. EverArrow finds out by itself from:
--   1. a ride: standing on deck you move without walking; the moment you pass a mark, the round's start is known
--   2. a zeppelin master's or dockmaster's call that the ship has arrived, heard at the dock
--   3. a guild or group member with EverArrow, who found out one of those ways (asked for only when you need it)
-- Kept per realm: EverArrowDB.ships[realm][route] = { s = a round's start (server ms), w = give or take (ms),
--   P = the round's length (ms), uP = how sure that is, src, at (when seen), held = still right after a weekly restart }.
-- An older look says less (a small error in P adds up round by round): first "2:10", then "about 2 min", then nothing.
-- Without a look (user 2026-12-29: "detect when on boats and zepplins and provide timers for arrivals/departures ... tram included"): every round
-- starts anew when the server's clock, in ms, reaches a multiple of 2^32 (each 49.7 days), and goes on from there. Found in the author's own combat
-- logs: two crossings on Orgrimmar - Grom'gol, 14.5 h apart, 10,356 and 10,528 rounds after 2026-11-21, 0.06 s and -0.05 s off; his five timed lift
-- rides fit it too. What stays unsure is a round's length to the ms, times the rounds since. Such a time is never "sure": "~2:10".
local I = EverArrow
local D, TR, N = I.Data, I.Travel, I.Nav
local SH = {}
I.Ships = SH

local SURE, ROUGH = 8000, 40000                -- (ms) up to here a clock is shown / "about ... min"
local WEEK = 7 * 86400
-- the skycutters to Zephras Isle: timed in the game by NauticusClassicResurrected (MIT licence), 347 and 353 s a round -
-- ForeverDB's worked out ones are 5 s too long (on the way back over the sea, where the round starts anew)
local TIMED = { [11457] = 347000, [11398] = 353000 }
-- the rounds as timed over many days by the same addon, to a fraction of a ms: the table's are 2 to 7 ms short, 40 s after 10,000 rounds
-- ({ length, give or take }; Forever's ships, whose table is all there is: as much longer as the others are on average)
local MEASURED = { [302] = { 356288.36, 0.5 }, [285] = { 303467.135, 0.2 }, [241] = { 350823.33, 0.5 }, [295] = { 295581.06, 0.5 }, [292] = { 329316.3, 0.5 },
  [293] = { 316254.2, 0.5 }, [303] = { 317045.2, 0.5 }, [176080] = { 143333.3, 0.3 }, [176082] = { 143333.3, 0.3 } }
local LONGER, LONGER_BY = 4.2, 2.5
local WRAP = 2 ^ 32
SH.CLOCK = true                                -- (false: only what was seen, for the tests)
-- who calls out an arrival: npc = { route, the stop's dock } (the names in English, as ForeverDB has them)
local CALLERS = {
  { 9564, 302, 13 }, { 9566, 302, 14 }, { 12136, 285, 4 }, { 3149, 285, 3 }, { 3150, 301, 12 }, { 12137, 301, 11 },
  { 275270, 11457, 23 }, { 275269, 11398, 21 }, { 256306, 11398, 20 },
}

local function wall() return time and time() or 0 end
local function clock(ms) local s = math.max(0, math.floor(ms / 1000 + 0.5)); return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
SH.Clock = clock

-- ------------------------------------------------------------------ the routes
local routes
local function load()
  if routes then return routes end
  local list = TR.ShipRoutes and TR.ShipRoutes()
  if not list or not next(list) then return {} end
  routes = {}
  for id, rt in pairs(list) do
    if (rt.kind == "boat" or rt.kind == "zeppelin" or rt.kind == "tram") and (rt.period or 0) > 0 then
      local m = MEASURED[id]
      local r = { id = id, kind = rt.kind, faction = rt.faction, P = TIMED[id] or m and m[1] or rt.period + LONGER, uP = TIMED[id] and 500 or m and m[2] or LONGER_BY,
        stops = {}, nodes = {}, line = {} }
      for k, st in ipairs(rt.stops) do r.stops[k] = { dock = st.dock, a = st.arrive or 0, d = st.depart or 0, pt = TR.StopPoint(rt, st) } end
      local fr = rt.frames or {}
      for k, f in ipairs(fr) do
        r.line[k] = f
        -- (a mark it passes: not a stop, nor either side of the jump to the other continent - the loading screen is there.
        -- With a round timed shorter than its marks say, none near where it starts anew)
        local jump = f[6] or (fr[k - 1] and fr[k - 1][6]) or k == 1 or k == #fr
        local near0 = TIMED[id] and (f[1] < 20000 or f[1] > rt.period - 25000)
        if f[1] == f[2] and not jump and not near0 then 
          local u, v = fr[k - 1], fr[k + 1]
          r.nodes[#r.nodes + 1] = { t = f[1], i = f[3], x = f[4], y = f[5], k = k, dx = v[4] - u[4], dy = v[5] - u[5] }
        end
      end
      routes[id] = r
    end
  end
  return routes
end
SH.Routes = load

-- ------------------------------------------------------------------ what's known
local function realm()
  local r = GetNormalizedRealmName and GetNormalizedRealmName() or (GetRealmName and GetRealmName())
  if type(r) == "string" and not I.Secret(r) and r ~= "" then return (r:gsub("[%s;]", "")) end
  -- (WoW Forever's realms have no name: "" - nothing was ever kept or passed on, r92 to r142. The number in your character's id says which)
  local g = UnitGUID and UnitGUID("player")
  local n = type(g) == "string" and not I.Secret(g) and g:match("^Player%-(%d+)%-")
  return n and "id" .. n or nil
end
local function store()
  local r = realm()
  if not (I.db and r) then return nil end
  I.db.ships = type(I.db.ships) == "table" and I.db.ships or {}
  I.db.ships[r] = type(I.db.ships[r]) == "table" and I.db.ships[r] or {}
  return I.db.ships[r]
end
-- the realm's last weekly restart (wall clock; nil: the game doesn't say)
local function lastRestart()
  local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
  local ok, s = pcall(f or function() end)
  if ok and type(s) == "number" and not I.Secret(s) and s > 0 and s <= WEEK then return wall() + s - WEEK end
end
-- how far off it may be now (ms)
local function err(e, now)
  local er = e.w + math.abs(now - e.s) / e.P * e.uP
  if e.lone then er = er + SURE end              -- (one player's word, nobody else's yet: about)
  -- (whether a ship keeps its time through a restart isn't known until one has: rough till then, a week later nothing)
  local lr = not e.held and lastRestart()
  if lr and e.at < lr then er = er + (e.at < lr - WEEK and 1e9 or SURE) end
  return er
end
local function fits(id, e)
  local r = load()[id]
  return r and type(e) == "table" and type(e.s) == "number" and type(e.P) == "number" and type(e.w) == "number" and type(e.uP) == "number"
    and type(e.at) == "number" and math.abs(e.P - r.P) <= math.max(200, r.uP * 4) and r or nil
end
-- worked out from the server's clock alone
local function byClock(id, now)
  local r = SH.CLOCK and load()[id]
  if not r then return nil end
  local base = math.floor(now / WRAP) * WRAP
  local er = 2500 + (now - base) / r.P * r.uP
  if er > ROUGH then return nil end
  return { s = base, P = r.P, uP = r.uP, w = 2500, src = "clock", at = wall(), est = true }, false, er
end
function SH.Known(id)
  local st = store()
  local e = st and st[id]
  local now = N.ServerMs()
  if not now then return nil end
  -- (seen before the clock's last new start: that round isn't the one running now)
  if e and fits(id, e) and (not SH.CLOCK or math.floor(e.at * 1000 / WRAP) == math.floor(now / WRAP)) then
    local er = err(e, now)
    if er <= SURE then return e, true, er end
    -- (an old or a single look can be rougher than the clock)
    local c, _, cer = byClock(id, now)
    if c and cer < er then return c, false, cer end
    if er <= ROUGH then return e, false, er end
  end
  return byClock(id, now)
end

-- seen: round `id` started at server time s (ms), give or take w. src: "ride" / "call" / "told". -> true when taken
function SH.Seen(id, s, w, src, at, P, uP, who)
  local r, st = load()[id], store()
  if not (r and st and s) then return false end
  at = at or wall()
  local e = st[id]
  local new = { s = s, w = w, P = P or r.P, uP = uP or r.uP, src = src, at = at, lone = src == "told" and (who or "?") or nil }
  if fits(id, e) then
    local n = math.floor((s - e.s) / e.P + 0.5)
    local d = s - (e.s + n * e.P)
    local tol = w + e.w + math.abs(n) * e.uP + 1500
    if tol < e.P / 4 and math.abs(d) <= tol then
      -- the same round still: better known now (the longer between two looks, the better its length)
      local a, b = e.at < at and e or new, e.at < at and new or e
      local lr = lastRestart()
      new.held = e.held or (lr and a.at < lr and b.at >= lr) or nil
      new.P, new.uP = e.P, e.uP
      -- (a ride of yours stays one when others agree; two who agree are enough)
      if e.src == "ride" then new.src = "ride" end
      if not (e.lone and src == "told" and (who or "?") == e.lone) then new.lone = nil end
      if math.abs(n) >= 3 then
        local u = (w + e.w) / math.abs(n) + 0.5
        if u < e.uP then new.P = e.P + math.max(-e.uP, math.min(e.uP, d / n)); new.uP = u end
      end
      if n == 0 and e.w <= w then new.s, new.w, new.src = e.s, e.w, e.src end
      -- (an older look than the one kept: only its length counts)
      if at < e.at then new.s, new.w, new.src, new.at = e.s, e.w, e.src, e.at end
      if src == "ride" or e.src == "ride" then new.src = "ride" end
      st[id] = new
      return true
    elseif tol < e.P / 4 then
      -- it says something else. Your own ride is believed; a call or what someone tells only over a ride of yours that
      -- it is newer than, and only the second time it's said (a call may mean something else than "it's here")
      if src ~= "ride" and e.src == "ride" then
        if at <= e.at then return false end
        local o = e.other
        if not (o and src == o.src and math.abs(((s - o.s + e.P / 2) % e.P) - e.P / 2) < 4000 and math.abs(s - o.s) > e.P / 2) then
          e.other = { s = s, src = src }
          return false
        end
      elseif src == "told" and at <= e.at then return false end
    elseif at < e.at then return false end
  end
  st[id] = new
  return true
end

-- the ship at its stop k: -> { here, leaves (ms), comes (ms), stay (ms), sure, er (give or take, ms), about } counted from `now`
-- (about: not sure, and it comes or leaves within that give or take - whether it stands there now can't be said)
function SH.At(id, k)
  local e, sure, er = SH.Known(id)
  local r = load()[id]
  local sp = r and r.stops[k]
  local now = N.ServerMs()
  if not (e and sp and now) then return nil end
  local stay = (sp.d - sp.a) % r.P
  local since = (now - e.s - sp.a) % e.P
  local here = since < stay
  return { here = here, leaves = here and stay - since or nil, comes = e.P - since, stay = stay, sure = sure, P = e.P, er = er,
    about = not sure and (here and (since < er or stay - since < er) or not here and (e.P - since < er or since - stay < er)) or nil }
end
-- where it is now: -> { i, x, y }, ms into its round, sure (nil: not known)
function SH.Where(id)
  local e, sure = SH.Known(id)
  local r = load()[id]
  local now = N.ServerMs()
  if not (e and r and now and r.line[1]) then return nil end
  local t = (now - e.s) % e.P
  local a = r.line[1]
  for k = 2, #r.line do
    local b = r.line[k]
    if t < b[1] then
      if t <= a[2] or a[6] or a[3] ~= b[3] then return { i = a[3], x = a[4], y = a[5] }, t, sure end
      local f = (t - a[2]) / math.max(1, b[1] - a[2])
      return { i = a[3], x = a[4] + (b[4] - a[4]) * f, y = a[5] + (b[5] - a[5]) * f }, t, sure
    end
    a = b
  end
  return { i = a[3], x = a[4], y = a[5] }, t, sure
end

-- ------------------------------------------------------------------ standing on one
local carry = { }                              -- { x, y, i, ms, t, since, id }
local hits = {}                                -- [route] = { { k, s }, ... } marks passed on this ride
local near = {}                                -- [route:mark] = { d, ms } closest so far
local function nearLine(r, i, x, y)
  for k = 2, #r.line do
    local a, b = r.line[k - 1], r.line[k]
    if a[3] == i and b[3] == i and not a[6] then      -- (a[6]: a jump from there, on one continent too - Grom'gol to Tirisfal)
      local dx, dy = b[4] - a[4], b[5] - a[5]
      local L = dx * dx + dy * dy
      local t = L > 0 and math.max(0, math.min(1, ((x - a[4]) * dx + (y - a[5]) * dy) / L)) or 0
      local ex, ey = a[4] + dx * t - x, a[5] + dy * t - y
      if ex * ex + ey * ey < 80 * 80 then return true end
    end
  end
  return false
end
local shareLater
-- the marks passed agree on when the round started: that's it
local function weigh()
  local best, tie
  for id, h in pairs(hits) do
    local r = load()[id]
    local last = h[#h]
    local n, sum, lo, hi = 0, 0, 0, 0
    for _, q in ipairs(h) do
      local d = (q.s - last.s + r.P / 2) % r.P - r.P / 2
      if math.abs(d) <= 2500 then n = n + 1; sum = sum + d; lo = math.min(lo, d); hi = math.max(hi, d) end
    end
    if n >= 2 then
      local c = { id = id, n = n, s = last.s + sum / n, w = math.max(1200, (hi - lo) / 2 + 600) }
      if not best or n > best.n then best, tie = c, false elseif n == best.n then tie = true end
    end
  end
  if best and not tie then
    carry.id = best.id
    if SH.Seen(best.id, best.s, best.w, "ride") then
      carry.got = best
      shareLater(best.id)
    end
  end
end
local function endRide()
  if carry.got then
    -- (each ride's look is passed on to ForeverDB: enough of them show whether ships keep the same time on every realm
    -- and through restarts - then nobody has to ride first)
    local c = EverArrowCollect
    if type(c) == "table" then
      c.ship = type(c.ship) == "table" and c.ship or {}
      local key, r = tostring(carry.got.id), load()[carry.got.id]
      local l = type(c.ship[key]) == "table" and c.ship[key] or {}
      c.ship[key] = l
      l[#l + 1] = { s = math.floor(carry.got.s + 0.5), w = math.floor(carry.got.w + 0.5), m = carry.got.n, realm = realm(), at = wall(),
        -- (how far that is from what the server's clock says: enough of these show that it always holds)
        c = r and math.floor((carry.got.s - math.floor(carry.got.s / WRAP) * WRAP + r.P / 2) % r.P - r.P / 2 + 0.5) or nil }
      while #l > 20 do table.remove(l, 1) end
    end
  end
  wipe(carry); wipe(hits); wipe(near)
end
local STEP = 0.25
local function watch()
  local here = D:PlayerPos()
  local ms, t = N.ServerMs(), GetTime()
  if I.OnTaxi() then if carry.x then endRide() end return end
  if not (here and ms) then return end          -- (a loading screen)
  local ok, sp = pcall(GetUnitSpeed, "player")
  if not ok or type(sp) ~= "number" or I.Secret(sp) or I.Secret(here.x) then return end
  local p = carry
  if not p.x or p.i ~= here.i or t - p.t > 2 then
    -- (over to the other continent on board: the ride goes on, only the last spot is of no use)
    if p.x and p.since and (p.i ~= here.i or t - p.t < 60) then wipe(near); p.jump = t else if p.x then endRide() end end
    p.x, p.y, p.i, p.ms, p.t = here.x, here.y, here.i, ms, t
    return
  end
  if t - p.t < STEP * 0.8 then return end
  local dx, dy = here.x - p.x, here.y - p.y
  local moved = math.sqrt(dx * dx + dy * dy)
  local v = moved / (t - p.t)
  if moved > 300 and p.since then                -- (the jump on one continent)
    wipe(near); p.jump = t
    p.x, p.y, p.ms, p.t = here.x, here.y, ms, t
    return
  end
  -- (moved faster than you walk: something carries you. Up to 45 yd a second: more is a teleport)
  -- (the tram does 42)
  local carried = v > sp + 2.5 and v < (here.i == 369 and 70 or 45)
  if carried then
    p.moving = t
    p.from = p.from or t
    if not p.since and t - p.from >= 1.5 then
      for _, r in pairs(load()) do if nearLine(r, here.i, here.x, here.y) then p.since = p.from break end end
    end
  elseif not p.since then p.from = nil
  elseif t - (p.moving or 0) > 3 and not (p.jump and t - p.jump < 20) then
    -- (it stands at a dock with you on it, or you got off)
    p.stood = p.stood or t
    if t - p.stood > 4 then endRide(); p = carry end
  end
  if carried then p.stood, p.jump = nil, nil end
  if p.since and carried then
    for id, r in pairs(load()) do
      for _, q in ipairs(r.nodes) do
        local key = id * 100 + q.k
        -- (only going the way it goes there: the tram comes back over the same track)
        if q.i == here.i and near[key] ~= false and dx * q.dx + dy * q.dy > 0 then
          -- the moment in this step you were nearest the mark
          local L = moved * moved
          local f = L > 0 and math.max(0, math.min(1, ((q.x - p.x) * dx + (q.y - p.y) * dy) / L)) or 0
          local ex, ey = p.x + dx * f - q.x, p.y + dy * f - q.y
          local d = math.sqrt(ex * ex + ey * ey)
          local o = near[key]
          if d < 30 and (not o or d < o.d) then near[key] = { d = d, ms = p.ms + (ms - p.ms) * f }
          elseif o and d > o.d + 4 then
            near[key] = false                    -- (once a ride)
            hits[id] = hits[id] or {}
            table.insert(hits[id], { k = q.k, s = o.ms - q.t })
            weigh()
          end
        end
      end
    end
  end
  p.x, p.y, p.i, p.ms, p.t = here.x, here.y, here.i, ms, t
end
-- on one, under way (not at a dock): -> its route (nil: which one isn't clear yet), kind, ms to its next stop, sure
function SH.Aboard()
  if not (carry.since and carry.moving and GetTime() - carry.moving < 3) then return false end
  local r = carry.id and load()[carry.id]
  -- (no mark passed yet: the one that should be right here now, when no other is anywhere near)
  if not r then
    local here = D:PlayerPos()
    local one, other
    for id, q in pairs(load()) do
      local p = here and SH.Where(id)
      local d = p and D.Dist(here, p)
      -- (it does 20 yd a second, the tram 42: as far off as its time may be)
      if d and d < 45 * 15 and nearLine(q, here.i, here.x, here.y) then
        if not one or d < one[1] then one, other = { d, q }, one else other = other and other[1] < d and other or { d, q } end
      end
    end
    if one and (not other or other[1] > one[1] * 2 + 100) then r = one[2] end
  end
  if not r then return true end
  local best, sure
  for k = 1, #r.stops do
    local a = SH.At(r.id, k)
    if a and (not best or a.comes < best) then best, sure = a.comes, a.sure end
  end
  return true, r, best, sure
end

-- ------------------------------------------------------------------ an arrival called out
local names
local function called(msg, who)
  if type(who) ~= "string" or I.Secret(who) or I.Secret(msg) then return end
  if not names then
    if not D:Load() or not next(load()) then return end
    names = {}
    for _, c in ipairs(CALLERS) do local n = D:NPC(c[1]); if n and n[1] then names[n[1]] = c end end
  end
  local c = names[who]
  local r = c and load()[c[2]]
  local ms = N.ServerMs()
  if not (r and ms) then return end
  -- (the dockmasters say more than that one line)
  if c[1] > 200000 and not (type(msg) == "string" and (msg:find("arrived", 1, true) or msg:find("Skycutter", 1, true))) then return end
  if SH.Aboard() then return end
  local here = D:PlayerPos()
  for _, st in ipairs(r.stops) do
    if st.dock == c[3] and here and st.pt and here.i == st.pt.i and D.Dist(here, st.pt) < 300 then
      if SH.Seen(r.id, ms - st.a, 2000, "call") then shareLater(r.id) end
      return
    end
  end
end
I:On("CHAT_MSG_MONSTER_YELL", function(...) pcall(called, ...) end)
I:On("CHAT_MSG_MONSTER_SAY", function(...) pcall(called, ...) end)

-- ------------------------------------------------------------------ guild and group
-- "1;S;realm;route;start;give or take;length x 1000;its give or take x 1000;seen at" and "1;Q;realm;route" (who knows?)
local PREFIX = "EverArrowShip"
local sent, asked, answer = {}, {}, {}
local function shares() return I.db and I.db.shipShare ~= false end
local function send(text)
  local C = C_ChatInfo
  if not (C and C.SendAddonMessage) or not shares() or (IsInInstance and IsInInstance()) then return end
  if IsInGuild and IsInGuild() then pcall(C.SendAddonMessage, PREFIX, text, "GUILD") end
  if IsInRaid and IsInRaid() then pcall(C.SendAddonMessage, PREFIX, text, "RAID")
  elseif IsInGroup and IsInGroup() then pcall(C.SendAddonMessage, PREFIX, text, "PARTY") end
end
local function tell(id)
  local e, sure = SH.Known(id)
  local r = realm()
  if not (e and sure and r) then return end
  sent[id] = GetTime()
  send(("1;S;%s;%d;%.0f;%.0f;%.0f;%.0f;%d"):format(r, id, e.s, e.w, e.P * 1000, e.uP * 1000, e.at))
end
-- (once a ride, not at every mark)
local waiting = {}
shareLater = function(id)
  if waiting[id] or (sent[id] and GetTime() - sent[id] < 600) then return end
  waiting[id] = true
  I.After(30, function() waiting[id] = nil; tell(id) end)
end
local function ask(id)
  if asked[id] and GetTime() - asked[id] < 600 then return end
  local r = realm()
  if not r then return end
  asked[id] = GetTime()
  send(("1;Q;%s;%d"):format(r, id))
end
SH.Ask = ask
local function heard(prefix, text, _, sender)
  if prefix ~= PREFIX or type(text) ~= "string" or I.Secret(text) or not shares() then return end
  if type(sender) == "string" and not I.Secret(sender) and UnitName and sender:match("^[^-]+") == UnitName("player") then return end
  local what, r, rest = text:match("^1;(%u);([^;]*);(.+)$")
  if not what or r ~= realm() then return end
  if what == "Q" then
    local id = tonumber(rest)
    if not (id and load()[id]) or answer[id] or (sent[id] and GetTime() - sent[id] < 60) then return end
    local _, sure = SH.Known(id)
    if not sure then return end
    -- (whoever answers first; the others keep quiet)
    answer[id] = true
    I.After(1 + math.random() * 6, function() if answer[id] then answer[id] = nil; tell(id) end end)
  elseif what == "S" then
    local id, s, w, P, uP, at = rest:match("^(%d+);(%d+);(%d+);(%d+);(%d+);(%d+)$")
    id, s, w, P, uP, at = tonumber(id), tonumber(s), tonumber(w), tonumber(P), tonumber(uP), tonumber(at)
    local q = id and load()[id]
    local now = N.ServerMs()
    if not (q and uP and at and now) then return end
    P, uP = P / 1000, uP / 1000
    answer[id] = nil
    if math.abs(P - q.P) > math.max(200, q.uP * 4) or s > now + P or now - s > 2 * WEEK * 1000 or at > wall() + 120 or w > 10000 then return end
    SH.Seen(id, s, math.max(1200, w) + 300, "told", at, P, math.max(0.5, uP), type(sender) == "string" and not I.Secret(sender) and sender or nil)
  end
end
I:On("CHAT_MSG_ADDON", function(...) pcall(heard, ...) end)

-- ------------------------------------------------------------------ in words
-- ship = { id, from (stop), to (stop) } of a step; walk = seconds till you're at the dock (nil: you are).
-- -> the line, a colour (1 it's here, 2 it's coming, 3 not known), short
function SH.Line(ship, walk)
  local r = ship and load()[ship.id]
  if not r then return nil end
  local on, ar, left, sure = SH.Aboard()
  if on and ar and ar.id ~= r.id then
    return "On board another ship" .. (left and " - it docks in " .. (sure and clock(left) or ("about " .. I.Time(left / 1000))) or ""), 3, "another ship"
  end
  if on then
    -- (to the stop you get off at, not the next one)
    local z = ar and SH.At(r.id, ship.to)
    if z then left, sure = z.comes, z.sure end
    if ar and left then return sure and ("On board - docks in " .. clock(left)) or ("On board - docks in about " .. I.Time(left / 1000)), 2,
      "docks in " .. (sure and clock(left) or ("about " .. I.Time(left / 1000))) end
    return "On board", 2, "on board"
  end
  local a = SH.At(ship.id, ship.from)
  if not a or not a.sure then ask(ship.id) end
  if not a then
    return "Comes about every " .. I.Time(r.P / 1000) .. " - I'll time it when you ride it", 3, nil
  end
  local say = function(ms) return a.sure and clock(ms) or ("about " .. I.Time(ms / 1000)) end
  -- at a stop between: stay on
  local here = #r.stops > 2 and not walk and D:PlayerPos()
  for k, st in ipairs(r.stops) do
    if here and k ~= ship.from and k ~= ship.to and st.pt and here.i == st.pt.i and D.Dist(here, st.pt) < 200 then
      local b = SH.At(ship.id, k)
      if b and b.here then return "Not here: stay on board - leaves in " .. say(b.leaves), 1, "stay on board, leaves in " .. say(b.leaves) end
    end
  end
  local w = (walk or 0) * 1000 + 3000                -- (a few seconds to step on)
  if a.about then
    -- (the latest it can still leave; only what surely leaves before you're there is missed)
    local last = (a.here and a.leaves or a.comes < a.er and a.comes + a.stay or a.stay - (a.P - a.comes)) + a.er
    if last > w then return "Due about now", 2, "due about now" end
  end
  local slack = a.sure and 0 or a.er             -- (missed: only what surely is)
  if a.here and a.leaves + slack > w then return "At the dock now - leaves in " .. say(a.leaves), 1, "here, leaves in " .. say(a.leaves) end
  -- the first one you can still catch
  local comes, missed = a.comes, a.here
  while comes + a.stay + slack < w do comes = comes + a.P; missed = true end
  if missed and walk then return "You'll miss this one - the next comes in " .. say(comes), 2, "next in " .. say(comes) end
  if missed then return "Leaving now - the next comes in " .. say(comes), 2, "next in " .. say(comes) end
  return "Arrives in " .. say(comes), 2, "arrives in " .. say(comes)
end

-- ------------------------------------------------------------------ the alarm
-- (audit 2026-12-26: people tab out at the docks. A sound and the game's icon flashing in the taskbar 20 s before the ship you're going to take
-- docks, 15 s before it leaves, and 20 s before the one you're on gets there. Only when its time is known for sure)
local DOCKS, LEAVES = 20000, 15000
local rung = {}
local function ring(key, text)
  local t = GetTime()
  if rung[key] and t - rung[key] < 60 then return end
  rung[key] = t
  local id = SOUNDKIT and (SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK) or 8959
  if I.db.sound ~= false and PlaySound then pcall(PlaySound, id, "Master") end
  if FlashClientIcon then pcall(FlashClientIcon) end
  I:Print(text)
end
function SH.Alarm()
  if not (I.ready and I.db and I.db.shipAlarm ~= false) or I.OnTaxi() then return end
  local _, route, idx = I.Guide:Describe()
  local s = route and route.steps[idx]
  if not s then return end
  local on, r = SH.Aboard()
  if on then
    -- (on board, also past the step: the ship's stop you get off at)
    local ship = s.ship or idx > 1 and route.steps[idx - 1].ship or nil
    local a = ship and r and r.id == ship.id and SH.At(ship.id, ship.to)
    if a and a.sure and not a.here and a.comes <= DOCKS then ring("off" .. ship.id, I.L("It docks in %s: get ready to get off.", clock(a.comes))) end
    return
  end
  local ship = s.ship
  if not ship or not (s.type == "ride" or s.dockStep) then return end
  local a = SH.At(ship.id, ship.from)
  if not a or not a.sure then return end
  local st = load()[ship.id] and load()[ship.id].stops[ship.from]
  local here = D:PlayerPos()
  if not (here and st and st.pt and here.i == st.pt.i) then return end
  local d = D.Dist(here, st.pt)
  if a.here then
    if a.leaves <= LEAVES and d < 80 then ring("go" .. ship.id, I.L("Leaves in %s: get on now.", clock(a.leaves))) end
  elseif a.comes <= DOCKS and d < 300 then ring("in" .. ship.id, I.L("Your ship docks in %s.", clock(a.comes))) end
end
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function() pcall(SH.Alarm) end) end
end)

I:On("IN_READY", function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(STEP, function()
    local ok, e = pcall(watch)
    if not ok then I:Debug(e) end
  end) end
end)
I:On("PLAYER_LOGOUT", function() pcall(endRide) end)

I:Command("ships", "when the boats and zeppelins you can take are at their docks (share on / off: with guild and group)", function(rest)
  rest = (rest or ""):lower()
  if rest == "share on" or rest == "share off" then
    I.db.shipShare = rest == "share on"
    I:Print(I.db.shipShare and "Ship times are shared with your guild and group (those with EverArrow)." or "Ship times are kept to yourself, and not asked for.")
    return
  end
  if not D:Load() or not next(load()) then I:Print("ForeverDB isn't there: no ships known.") return end
  local out, unknown = {}, 0
  for id, r in pairs(load()) do
    local e, _, er = SH.Known(id)
    if not e then unknown = unknown + 1 end
    for k, st in ipairs(r.stops) do
      local a = e and SH.At(id, k)
      if a then
        local nx = r.stops[k % #r.stops + 1]
        local say = function(ms) return a.sure and clock(ms) or ("about " .. I.Time(ms / 1000)) end
        out[#out + 1] = ("%s, %s to %s: %s (%s, give or take %d s)"):format(TR.PlaceName(st.pt) or "?", r.kind, TR.PlaceName(nx.pt) or "?",
          a.here and ("there now, leaves in " .. say(a.leaves)) or ("arrives in " .. say(a.comes)),
          e.est and "worked out from the server's clock" or e.src == "ride" and "your ride" or e.src == "call" and "called out at the dock" or "from a guild or group member", math.ceil(er / 1000))
      end
    end
  end
  table.sort(out)
  for _, l in ipairs(out) do I:Print(l) end
  if unknown > 0 then I:Print(unknown .. (unknown == 1 and " ship isn't" or " ships aren't") .. " timed yet: ride one and it is (two rides keep it for longer).") end
end)
