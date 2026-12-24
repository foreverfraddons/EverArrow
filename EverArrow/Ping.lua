-- EverArrow: following you inside a dungeon by a minimap ping. User 2026-12-22: "Routes in dungeons should stay in a
-- fixed location on the minimap so they don't move and can be followed with blizzard ingame dot."
-- Inside, the game tells an addon no position, so the way on the minimap could only be drawn from the last spot known and
-- slid along with you. A ping on the minimap is a spot in the world the game itself holds still: Minimap:GetPingPosition
-- says how far it is from you right now. One ping while EverArrow knows where you are (at the door, at a boss) gives the
-- ping's own place - and from then on yours, wherever you go.
--   * Alone, EverArrow pings by itself at the door, and again wherever it knows you closely after losing you (user 2026-12-23: "it
--     needs to stay ther persistantly so users can follow it"). In a group everybody would see and hear it: there you click the
--     minimap once (a line under the way says so), or choose "Always by itself" in the settings; somebody else's ping does as well.
--     A newer ping takes over from the last one without losing you.
--   * Nothing is taken on trust: what the ping says is used only once it has moved as fast as you run (GetUnitSpeed).
--     A client that hides it or holds it still inside: left alone, the map works from landmarks as before.
--   * Rotate Minimap has to be off (with it on the ping's direction depends on where you face, which isn't told inside).
--   * What it said is written down (EverArrowDB.pingrec: the last 6 pings, also outside where the real position is known).
local I = EverArrow
local DG = I.Dungeon
local PG = {}
I.Ping = PG

-- the minimap's width in yards by zoom step, where the game doesn't say its radius
local IN = { [0] = 300, 240, 180, 120, 80, 50 }
local OUT = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }
local WINDOW = 10            -- yd run between two looks at whether the ping moves as you do
local START_R = 15           -- yd: the ping's place is worked out only while you're known this closely (the error stays)
local PULL = 40              -- yd a creature may be from its spot (Dungeon.lua's own allowance)
local OFF_WAY = 15           -- yd off the way: a new one from where you are

local function now() return GetTime and GetTime() or 0 end
local function num(v) if v == nil or (I.Secret and I.Secret(v)) or type(v) ~= "number" or v ~= v then return nil end return v end
local function rotating()
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  local ok, v = pcall(f, "rotateMinimap")
  return ok and tostring(v) == "1"
end
-- yards from the minimap's middle to its edge
function PG.Radius()
  if C_Minimap and C_Minimap.GetViewRadius then
    local ok, r = pcall(C_Minimap.GetViewRadius)
    r = ok and num(r) or nil
    if r and r > 5 and r < 2000 then return r end
  end
  local okZ, z = pcall(Minimap.GetZoom, Minimap)
  local okI, indoors = pcall(IsIndoors)
  if not okI or (I.Secret and I.Secret(indoors)) then indoors = true end
  return ((indoors == false and OUT or IN)[okZ and num(z) or 0] or 300) / 2
end
-- the ping from you, in yards: north, east (nil: none, hidden, or the minimap turns)
local function offset()
  if not (Minimap and Minimap.GetPingPosition) then return nil, "no such call" end
  if rotating() then return nil, "rotating" end
  local ok, x, y = pcall(Minimap.GetPingPosition, Minimap)
  if not ok then return nil, "error" end
  if I.Secret and (I.Secret(x) or I.Secret(y)) then return nil, "secret" end
  x, y = num(x), num(y)
  if not (x and y) then return nil, "nothing" end
  local w = 2 * PG.Radius()                 -- (a share of the minimap's width: 0.5 = its edge)
  return y * w, x * w, x, y
end
PG.Offset = offset

local P                      -- { inst, wx, wy (the ping's place; nil: waiting for a landmark), r, x, y, z (you), ok (moves
                             --   as you do), ln, le (the last offset), run, went, bad, hold }
local function live(S) return P and P.ok and P.wx and S and P.inst == S.inst and P or nil end
-- you are at x, y: so the ping is that far from there
local function place(x, y, z, r)
  P.wx, P.wy, P.r = x + P.ln, y - P.le, math.max(4, r or 10)
  P.x, P.y, P.z = x, y, z or (I.Mesh and I.Mesh.SpawnZ and I.Mesh.SpawnZ(P.inst, x, y)) or nil
end
local function following()
  if P and P.ok and P.wx and not PG.told then PG.told = true; I:Print("The dungeon map follows you now.") end
end
function PG.State() return P end
local function speed()
  local ok, s = pcall(GetUnitSpeed, "player")
  return ok and num(s) or 0
end

-- ------------------------------------------------------------------ written down, to look at afterwards
local rec
local function record(from)
  if not I.db then return end
  I.db.pingrec = type(I.db.pingrec) == "table" and I.db.pingrec or {}
  local l = I.db.pingrec
  local S = DG.State()
  rec = { at = date and date("%Y-%m-%d %H:%M:%S") or "", inst = S and S.inst or nil, name = S and S.name or nil, from = from,
    version = I.version, s = {}, t0 = now(), last = -1 }
  l[#l + 1] = rec
  while #l > 6 do table.remove(l, 1) end
end
local function sample()
  if not rec then return end
  local t = now() - rec.t0
  if t > 40 then rec.t0, rec.last = nil, nil; rec = nil; return end
  if t - rec.last < 0.5 then return end
  rec.last = t
  local n, e, x, y = offset()
  local line = n and string.format("%.1f ping %.4f,%.4f = %.1fN %.1fE", t, x, y, n, e) or string.format("%.1f ping %s", t, tostring(e))
  line = line .. string.format(" radius %.0f speed %.1f", PG.Radius(), speed())
  local ok, ux, uy = pcall(UnitPosition, "player")
  ux, uy = ok and num(ux) or nil, ok and num(uy) or nil
  if ux and uy then line = line .. string.format(" pos %.1f,%.1f", ux, uy) end
  if P then line = line .. (P.ok and " used" or " not used yet") end
  rec.s[#rec.s + 1] = line
end

-- this game holds no ping still in here (kept until the game itself changes)
local function build() local ok, _, b = pcall(GetBuildInfo or error); return ok and tostring(b) or "?" end
function PG.Broken(sure)
  if not I.db or I.db.pingWorks ~= nil then return end      -- (it has worked: a wall you ran against, or a blink; and said once is enough)
  I.db.pingStrikes = sure and 3 or (tonumber(I.db.pingStrikes) or 0) + 1
  if I.db.pingStrikes >= 3 then I.db.pingWorks, I.db.pingBuild = false, build() end
end

-- ------------------------------------------------------------------ a ping
function PG.OnPing()
  local S = DG.State()
  local n, e, x, y = offset()
  local was = live(S)
  if not n or not S then
    -- (this client doesn't tell, or not in here: not asked for again)
    if S and I.db and (e == "secret" or e == "error" or e == "no such call") and not I.db.pingWorks then PG.Broken(true) end
    P = nil
    return
  end
  local px, py, pz, pr = was and was.x, was and was.y, was and was.z, was and was.r
  -- (the steps since the last look, a twentieth of a second ago or so)
  if was and was.vx then
    local late = math.min(0.5, now() - (was.lt or now()))
    px, py = px + was.vx * late, py + was.vy * late
  end
  P = { inst = S.inst, ln = n, le = e, run = 0, went = 0, ok = was and true or nil }
  -- (somebody pinged anew while you're followed: you stay where you are, the new spot is that far from there)
  if was then place(px, py, pz, pr) return end
  local at = DG.Estimate()
  if at and at.r <= START_R then
    place(at.x, at.y, at.z, at.r)
  elseif not PG.early then
    PG.early = true
    I:Print("Got your ping. The map starts following you at the next person you talk to or thing you loot (or click again right at the entrance).")
  end
end
I:On("MINIMAP_PING", function(unit)
  record(I.Secret and I.Secret(unit) and "?" or tostring(unit))
  PG.seen = (PG.seen or 0) + 1
  -- (the game's own answer is set by the end of this frame; nothing it says till then is your own moving)
  if P then P.hold = now() + 1 end
  I.After(0, function() local ok, err = pcall(PG.OnPing); if not ok then P = nil; I:Debug(err) end end)
end)

-- a landmark (Dungeon.lua SetAnchor): followed, only when it says you're somewhere else or knows it better - else you
-- stay followed -> true: nothing to do
function PG.Keep(x, y, z, r, why)
  local S = DG.State()
  if not (P and S and P.inst == S.inst) then return false end
  r = r or 10
  -- (a creature is pulled away from its spot before it's fought, looted, counted: that far off says nothing about you,
  -- and it never knows better than the ping where you are)
  local mob = type(why) == "string" and (why:find("^looted c") or why:find("^fighting ") or why:find("^killed ") or why:find("^quest: ")
    or why:find("^passed ") or why:find("^targeted ")) ~= nil
  if P.wx and mob and live(S) and math.sqrt((x - P.x) ^ 2 + (y - P.y) ^ 2) <= r + P.r + 5 + PULL then return true end
  if P.wx then
    local d = math.sqrt((x - P.x) ^ 2 + (y - P.y) ^ 2)
    if d <= r + P.r + 5 and r >= P.r * 0.6 then return live(S) ~= nil end
  end
  -- (somewhere else than thought, or known better, or not known till now: the ping's place from this spot - when it's
  -- close enough; else the ping waits for one that is)
  if r <= START_R then place(x, y, z, r); following() else P.wx = nil end
  return false
end
-- where you are, followed -> { x, y, z, r } or nil
function PG.At()
  local p = live(DG.State())
  if not p then return nil end
  return { x = p.x, y = p.y, z = p.z, r = p.r }
end

local function lostIt(why)
  if P then I:Debug("ping lost: " .. why) end
  if rec then rec.s[#rec.s + 1] = "given up: " .. why end
  if P and not P.ok and why == "no ping any more" then PG.Broken() end
  -- (what it knew last stays the last known spot)
  local S = DG.State()
  if live(S) and S.anchor then
    local q = P
    P = nil
    DG.SetAnchor(q.x, q.y, q.z, q.r + 30, S.anchor.why)
    if not PG.CanSelf() then I:Print("The dungeon map lost you - click your minimap once more and it follows you again.") end
  end
  P = nil
end

-- ------------------------------------------------------------------ following
local acc, zAt = 0, 0
local f = CreateFrame("Frame")
f:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 0.05 then return end
  local dt = acc
  acc = 0
  if rec then pcall(sample) end
  if not P then return end
  local S = DG.State()
  if not (S and S.inst == P.inst) then P = nil return end
  local n, e, px, py = offset()
  if not n then lostIt(tostring(e)) return end
  if P.hold and P.hold > now() then return end           -- (a new ping: OnPing takes it)
  P.hold = nil
  local went = math.sqrt((n - P.ln) ^ 2 + (e - P.le) ^ 2)
  -- (gone: the game answers 0, 0 - unless you really are at it)
  if px == 0 and py == 0 and math.abs(P.ln) + math.abs(P.le) > 2 then lostIt("no ping any more") return end
  -- (farther than legs go: a new ping whose event is still to come, or a blink, a leap - a moment to tell which)
  if went > 1.5 + math.max(speed(), 7) * dt * 2.5 then
    P.jumpAt = P.jumpAt or now()
    if now() - P.jumpAt < 0.3 then return end
    if went > 60 then lostIt("jumped") return end
    P.run, P.went = 0, -went                             -- (not counted as running)
  end
  P.jumpAt = nil
  P.ln, P.le = n, e
  if P.wx then
    local x, y = P.wx - n, P.wy + e
    if went < 5 then P.vx, P.vy = (x - P.x) / dt, (y - P.y) / dt else P.vx = nil end
    P.x, P.y = x, y
  end
  P.lt = now()
  P.run, P.went = P.run + speed() * dt, P.went + went
  -- does it move as you do? (a ping held still while you run, or one drifting while you stand, isn't you)
  if P.run >= WINDOW or P.went >= WINDOW * 2 then
    local q = P.went / math.max(0.1, P.run)
    P.run, P.went = 0, 0
    if q >= 0.6 and q <= 1.5 then
      P.bad = 0
      if not P.ok then
        P.ok = true
        PG.again()
        following()
        if I.db then I.db.pingWorks = true end
      end
    else
      P.bad = (P.bad or 0) + 1
      if P.bad >= 3 then
        if not P.ok and q < 0.1 and I.db then PG.Broken() end
        lostIt(string.format("moves %.2f of what you run", q))
        return
      end
    end
  end
  if not (P.ok and P.wx) then return end
  S.moved = 0
  -- the floor you're on: the walking map's, nearest the last one
  if now() - zAt > 0.4 then
    zAt = now()
    local z = DG.FloorZ and DG.FloorZ(P.x, P.y, P.z or (S.anchor and S.anchor.z)) or nil
    if z and (not P.z or math.abs(z - P.z) < 12) then P.z = z end
    -- the way is worked out anew only when you've left it
    local a = S.anchor
    local d = DG.OffRoute and DG.OffRoute(P.x, P.y)
    -- (no way being shown: the next one starts here)
    if a and (d and d > OFF_WAY or not d and math.abs(a.x - P.x) + math.abs(a.y - P.y) > 5) then
      S.anchor = { x = P.x, y = P.y, z = P.z, r = P.r, why = a.why, t = now() }
      S.route, S.routeKey = nil, nil
    end
  end
end)

-- ------------------------------------------------------------------ pinging by itself
-- "alone" (the usual), "always", "never"
function PG.Mode() local m = I.db and I.db.pingSelf; return (m == "always" or m == "never") and m or "alone" end
function PG.SetMode(m) if I.db then I.db.pingSelf = m ~= "alone" and m or nil; I.db.pingBlocked = nil end end
local function grouped() local ok, g = pcall(IsInGroup); return not ok or g == true or (I.Secret and I.Secret(g)) or false end
-- a ping from you would start it now: you're known closely, nothing followed yet
local function ready()
  local S = DG.State()
  if not S or P or not I.db or I.db.pingWorks == false or rotating() or not (Minimap and Minimap.IsVisible and Minimap:IsVisible()) then return nil end
  local at = DG.Estimate()
  return at and at.r <= START_R and S or nil
end
-- the line under the way: click the minimap (in a group, or where the game lets no addon ping)
function PG.AskClick() return ready() ~= nil and not PG.CanSelf() end
function PG.CanSelf()
  local m = PG.Mode()
  return m ~= "never" and not I.db.pingBlocked and Minimap.PingLocation ~= nil and (m == "always" or not grouped())
end
local tried, tries, trying, total = -100, 0, nil, 0
function PG.again() tries = 0 end               -- (followed: after losing you it may ping again)
function PG.Try()
  if tries >= 3 or total >= 6 or now() - tried < 12 then return end      -- (at most six in one dungeon)
  local S = ready()
  if not S or not PG.CanSelf() then return end
  -- (a spell waiting for its spot: the game keeps pings to itself then)
  if SpellIsTargeting then local ok, t = pcall(SpellIsTargeting); if not ok or t then return end end
  tried, tries, total = now(), tries + 1, total + 1
  local before = PG.seen or 0
  trying = now()
  -- (a little off the middle: right on you it would read as none)
  local w = num(Minimap:GetWidth()) or 140
  local ok = pcall(Minimap.PingLocation, Minimap, w * 0.12, w * 0.12)
  I.After(1.5, function()
    trying = nil
    if DG.State() ~= S or (PG.seen or 0) > before then return end
    -- (no answer at all, three times over: it isn't let through; a click still may be)
    if not ok or tries >= 3 then I.db.pingBlocked = true end
  end)
end
for _, ev in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do
  I:On(ev, function(who) if trying and who == "EverArrow" and I.db then I.db.pingBlocked = true end end)
end
local askAcc, enteredAt = 0, 0
CreateFrame("Frame"):SetScript("OnUpdate", function(_, el)
  askAcc = askAcc + el
  if askAcc < 0.5 then return end
  askAcc = 0
  if now() - enteredAt > 2.5 and DG.State() then pcall(PG.Try) end
end)

-- in a dungeon: said once each time you come in, while it isn't followed
I:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  P, rec, PG.told, PG.early = nil, nil, nil, nil
  tried, tries, total, enteredAt = -100, 0, 0, now()
  -- (a new version of the game: all of it tried again)
  if I.db and I.db.pingBuild ~= build() then
    if I.db.pingWorks == false then I.db.pingWorks = nil end
    I.db.pingStrikes, I.db.pingBlocked, I.db.pingBuild = nil, nil, build()
  end
  I.After(6, function()
    if not (DG.State() and I.db) or P then return end
    if type(I.db.dmap) == "table" and I.db.dmap.mini == false and I.db.dmap.world == false then return end
    if I.db.pingWorks == false or PG.CanSelf() and not rotating() then return end
    if rotating() then
      if not I.db.pingRot then
        I.db.pingRot = true
        I:Print("Turn off \"Rotate Minimap\" in the game's options and the dungeon map can follow you.")
      end
      return
    end
    -- (asked at the first three dungeons; after that only where it has worked)
    local c = I.char
    if not I.db.pingWorks and c then
      if (tonumber(c.pingAsked) or 0) >= 3 then return end
      c.pingAsked = (tonumber(c.pingAsked) or 0) + 1
    end
    local at = DG.Estimate()
    I:Print(at and at.r <= START_R and "Click your minimap once (a ping) - from then on the dungeon map and the way on the minimap can follow you."
      or "Once the dungeon map shows where you are, click your minimap once (a ping) and it can follow you.")
  end)
end)
