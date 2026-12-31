-- EverArrow: gathering along the way. While you follow a guide's step (Questicus' "Gather herbs and ore along
-- the way", with its node filter), the way veers a little to the herb and ore spots ForeverDB knows near your
-- path; at the spot the game's soft targeting says whether a node is up (Highlights.lua): it is - you're led
-- onto it until you've gathered it; it isn't - the spot waits out a respawn and the step goes on.
-- (The herbs and ore on the minimap can't be read by an addon - the game gives none of those blips; user's
-- pick 2026-12-13: known spots, checked when you get there.)
--   EverArrow:SetGathering{ on, detour = yards (10-150, default 40), kinds = { herb = true, ore = true },
--     nodes = { [objectId] = true } (only these; nil / empty = every one you can gather), source = "Questicus" }
--   EverArrow:Gathering() -> { on, detour, kinds, nodes, source, going = { name, id, pt } or nil }
local I = EverArrow
local D = I.Data
local GA = {}
I.Gather = GA

local SRC = "EverArrow: on the way"     -- the detour's target (over the step 60, under your /way 90)
local PRIO = 70
local SPELL = { herb = 2366, ore = 2575 }  -- Herb Gathering, Mining
local cfg = { on = false, detour = 40, kinds = { herb = true, ore = true }, source = "Questicus" }
GA.cool = {}                            -- spot key -> time it may be tried again
local going                             -- the detour: { id, name, kind, pt, key, at, seen, near }

local function now() return GetTime and GetTime() or 0 end
local function spotKey(i, x, y) return i .. ":" .. math.floor(x / 4 + 0.5) .. ":" .. math.floor(y / 4 + 0.5) end

-- ------------------------------------------------------------------ what you can gather
-- your skill in Herbalism (182) / Mining (186), nil when not learned
local skill
local function skills()
  if skill then return skill end
  skill = {}
  if GetProfessions and GetProfessionInfo then
    for _, i in ipairs(I.Glow.ProfessionIds()) do      -- (no first profession: a list of the answers ended there)
      if i then
        local okP, _, _, lvl, _, _, _, line = pcall(GetProfessionInfo, i)
        if okP and line == 182 then skill.herb = tonumber(lvl) or 1 elseif okP and line == 186 then skill.ore = tonumber(lvl) or 1 end
      end
    end
  end
  if not (skill.herb or skill.ore) and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local n, _, _, rank = GetSkillLineInfo(i)
      if n == "Herbalism" then skill.herb = tonumber(rank) or 1 elseif n == "Mining" then skill.ore = tonumber(rank) or 1 end
    end
  end
  return skill
end
-- (these come often - every weapon skill point too: the spawn grid is only rebuilt when herbalism or mining changed)
for _, ev in ipairs({ "SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED", "TRADE_SKILL_UPDATE" }) do
  I:On(ev, function()
    local was = skill
    skill = nil
    local now2 = skills()
    if not was or was.herb ~= now2.herb or was.ore ~= now2.ore then GA.wanted = nil end
  end)
end
GA.Skills = skills

local KIND = { h = "herb", m = "ore" }
-- object id -> { kind, name, sk } of every node you'd gather now (kind on, skill enough, the filter lets it)
function GA.Wanted()
  if GA.wanted then return GA.wanted end
  local w = {}
  local db = D.db
  local sk = skills()
  local only = cfg.nodes and next(cfg.nodes) and cfg.nodes or nil
  for id, r in pairs(db and db.gnode or {}) do
    local kind = type(r) == "table" and KIND[r.k]
    if kind and cfg.kinds[kind] and sk[kind] and (tonumber(r.sk) or 1) <= sk[kind] and (not only or only[id]) then
      local o = db.obj and db.obj[id]
      w[id] = { kind = kind, name = type(o) == "table" and o[1] or ("object " .. id), sk = tonumber(r.sk) or 1 }
    end
  end
  GA.wanted = w
  return w
end

-- where they spawn, on one continent: a grid of 64 yd cells -> { x, y, id, ... } (built once per continent and filter)
local grid = { i = nil, cells = nil }
local CELL = 64
local function cellOf(x, y) return math.floor(x / CELL) * 100000 + math.floor(y / CELL) end
local function gridFor(i)
  if grid.i == i and grid.cells and grid.wanted == GA.Wanted() then return grid.cells end
  local cells = {}
  local spw = D.db and D.db.spw
  for id in pairs(GA.Wanted()) do
    for _, g in ipairs(spw and spw["o" .. id] or {}) do
      if g[1] == i then
        for j = 2, #g - 1, 2 do
          local x, y = g[j], g[j + 1]
          local k = cellOf(x, y)
          local c = cells[k]
          if not c then c = {}; cells[k] = c end
          c[#c + 1] = x; c[#c + 1] = y; c[#c + 1] = id
        end
      end
    end
  end
  grid.i, grid.cells, grid.wanted = i, cells, GA.Wanted()
  return cells
end
GA.GridFor = gridFor

-- ------------------------------------------------------------------ the public part
function I:SetGathering(t)
  if type(t) ~= "table" then return false end
  cfg.on = t.on and true or false
  cfg.detour = math.max(10, math.min(150, tonumber(t.detour) or cfg.detour or 40))
  if type(t.kinds) == "table" then cfg.kinds = { herb = t.kinds.herb ~= false, ore = t.kinds.ore ~= false } end
  if t.nodes ~= nil then cfg.nodes = type(t.nodes) == "table" and t.nodes or nil end
  if t.source then cfg.source = tostring(t.source) end
  GA.wanted = nil
  if not cfg.on then GA.Done("off") end
  return true
end
function I:Gathering()
  return { on = cfg.on, detour = cfg.detour, kinds = { herb = cfg.kinds.herb, ore = cfg.kinds.ore }, nodes = cfg.nodes, source = cfg.source,
    going = going and { name = going.name, id = going.id, pt = going.pt } or nil }
end
GA.Cfg = function() return cfg end
GA.Going = function() return going end

-- ------------------------------------------------------------------ choosing a spot near the way
-- the way ahead as points (you, then the path's corners), cut at `far` yards along it
local function wayAhead(here, to, far)
  local pts = { { x = here.x, y = here.y } }
  local ok, p = pcall(function() return I.Nav and I.Nav:Route(here, to) end)
  local list = ok and type(p) == "table" and p or { to }
  local len, last = 0, pts[1]
  for _, q in ipairs(list) do
    if type(q) == "table" and q.x and (q.i == nil or q.i == here.i) then
      local d = math.sqrt((q.x - last.x) ^ 2 + (q.y - last.y) ^ 2)
      if len + d >= far then
        local k = (far - len) / math.max(d, 0.001)
        pts[#pts + 1] = { x = last.x + (q.x - last.x) * k, y = last.y + (q.y - last.y) * k }
        return pts, far
      end
      len = len + d
      pts[#pts + 1] = { x = q.x, y = q.y }
      last = q
    end
  end
  return pts, len
end
-- how far a point is off the way, and how far along the way its nearest place is
local function offWay(pts, x, y)
  local best, along, run = math.huge, 0, 0
  local bx, by
  for k = 1, #pts - 1 do
    local a, b = pts[k], pts[k + 1]
    local dx, dy = b.x - a.x, b.y - a.y
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and math.max(0, math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / l2)) or 0
    local px, py = a.x + dx * t, a.y + dy * t
    local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
    local l = math.sqrt(l2)
    if d < best then best, along, bx, by = d, run + l * t, px, py end
    run = run + l
  end
  return best, along, bx, by
end
GA.OffWay = offWay

local AHEAD = 250                       -- how far along the way spots are looked for
GA.WORK = 150                           -- yards round a kill / collect step: you're working its area, no bends
function GA.Pick(here, to)
  local cells = gridFor(here.i)
  local pts = wayAhead(here, to, AHEAD)
  local det = cfg.detour
  local xs, ys = {}, {}
  for _, p in ipairs(pts) do xs[#xs + 1] = p.x; ys[#ys + 1] = p.y end
  local x0, x1 = math.min(unpack(xs)) - det, math.max(unpack(xs)) + det
  local y0, y1 = math.min(unpack(ys)) - det, math.max(unpack(ys)) + det
  local t = now()
  local best, bestScore
  local wanted = GA.Wanted()
  for cx = math.floor(x0 / CELL), math.floor(x1 / CELL) do
    for cy = math.floor(y0 / CELL), math.floor(y1 / CELL) do
      local c = cells[cx * 100000 + cy]
      if c then
        for j = 1, #c - 2, 3 do
          local x, y, id = c[j], c[j + 1], c[j + 2]
          local off, along, wx, wy = offWay(pts, x, y)
          -- (never back the way you came: a spot behind you - nearest the way at your own feet, but off it)
          local behind = along < 1 and off > 10
          -- (one the way already passes within sight of needs no bend: it's checked as you go by)
          if off <= det and off > GA.SeeRange() and not behind and (GA.cool[spotKey(here.i, x, y)] or 0) <= t then
            -- the next one coming up first; one well off the way counts as further along
            local score = along + off * 2
            if not bestScore or score < bestScore then best, bestScore = { i = here.i, x = x, y = y, id = id, off = off, along = along, wx = wx, wy = wy }, score end
          end
        end
      end
    end
  end
  if best then best.name, best.kind = wanted[best.id].name, wanted[best.id].kind end
  return best
end

-- ------------------------------------------------------------------ leading there and back
-- Two ways (user: "it is marking herbs they aren't actually there, only route ridrectly to a herb if the herb can be
-- seen otherwise just route near know location on the way to objectives"):
--   "near": a spot ForeverDB knows, nothing seen there yet - the way only bends past it, close enough for the game
--     to pick a node there (SeeRange). The arrow keeps your step's words, no pin, no herb named. Nothing there as
--     you pass: the spot waits, on with the step.
--   "seen": a node the game picked (Highlights' soft target) - straight to it, named, with its pin, until gathered.
local GATHERED, EMPTY, GAVEUP = 300, 600, 300
-- how close you need to come for the game to pick a node (Highlights' range; the client stops near 15 yd)
function GA.SeeRange()
  local r = I.Glow and I.Glow.cfg and tonumber(I.Glow.cfg().range) or 15
  return math.max(6, math.min(15, r) - 4)
end

local function seenTo(s)
  -- (its height when you gathered there before: the node's floor - Heights.lua)
  local fz = I.Heights and I.Heights.At("o" .. s.id, s, 6) or nil
  going = { mode = "seen", id = s.id, name = s.name, kind = s.kind, pt = { i = s.i, x = s.x, y = s.y, z = fz, fz = fz },
    spot = { i = s.i, x = s.x, y = s.y }, key = spotKey(s.i, s.x, s.y), at = now(), seen = now(), why = "seen" }
  I:SetTarget({ source = SRC, priority = PRIO, pt = going.pt, title = s.name, key = "o" .. s.id, mode = "waypoint", quiet = true, stay = true,
    data = { gather = true, id = s.id, kind = s.kind }, icon = s.kind == "ore" and 136248 or 136246 })
  I:Fire("IN_GATHER", "going", going)
end
local function nearTo(s, cur)
  -- the bend's point: from the way's nearest place toward the spot, stopping SeeRange short of it
  local see = GA.SeeRange()
  local dx, dy = (s.wx or s.x) - s.x, (s.wy or s.y) - s.y
  local l = math.sqrt(dx * dx + dy * dy)
  local px, py = s.x, s.y
  if l > 0.01 then px, py = s.x + dx / l * math.min(see, l), s.y + dy / l * math.min(see, l) end
  going = { mode = "near", id = s.id, name = s.name, kind = s.kind, pt = { i = s.i, x = px, y = py },
    spot = { i = s.i, x = s.x, y = s.y }, key = spotKey(s.i, s.x, s.y), at = now(), why = "near the way" }
  -- (the step's own words and details - the heads up keeps showing the step, its number and objectives)
  I:SetTarget({ source = SRC, priority = PRIO, pt = going.pt, title = cur and cur.title or "On the way", mode = "waypoint",
    quiet = true, stay = true, keeppin = true, data = cur and cur.data or nil, icon = cur and cur.icon or nil })
  I:Fire("IN_GATHER", "passing", going)
end
GA.SeenTo, GA.NearTo = seenTo, nearTo
-- the detour is over: back to the step. how long the spot waits: gathered = its respawn, empty = longer
function GA.Done(why, coolFor)
  if not going then return end
  local g = going
  going = nil
  if coolFor and g.key then GA.cool[g.key] = now() + coolFor end
  GA.rest = now() + 3                    -- (a moment on the step before the next one: no zig-zag)
  I:ClearTarget(SRC)
  I:Fire("IN_GATHER", why or "done", g)
end

-- the node in front of you, if it's one of yours: its object id (and the light's state)
local function inFront()
  local G = I.Glow
  if not (G and G.Classify) then return end
  local okC, cat, st, name = pcall(G.Classify)
  if not okC or (cat ~= "herb" and cat ~= "ore") then return end
  local u = G.Unit and G.Unit()
  local kind, id = I.ParseGUID(I.UnitGUID and I.UnitGUID(u) or (UnitGUID and UnitGUID(u)))
  if kind ~= "GameObject" or not id then return end
  if not GA.Wanted()[id] then return end
  return id, st, name, cat
end
GA.InFront = inFront

-- (whether a node is up is read from the game's soft target, which Highlights turns on: without them every
-- spot would look empty)
local function seeing() return I.Glow and I.Glow.Active and I.Glow.Active() or false end
GA.Seeing = seeing
local function canGo()
  if not cfg.on or not seeing() then return false end
  if I.InCombat() or I.OnTaxi() then return false end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
  if IsInInstance then local ok, inside = pcall(IsInInstance); if ok and inside then return false end end
  return true
end

-- the known spots of `id` (or of any wanted node when id is nil) within r yd of you: nearest first
local function spotsBy(here, r, id)
  local cells = gridFor(here.i)
  local out = {}
  local wanted = GA.Wanted()
  for cx = math.floor((here.x - r) / CELL), math.floor((here.x + r) / CELL) do
    for cy = math.floor((here.y - r) / CELL), math.floor((here.y + r) / CELL) do
      local c = cells[cx * 100000 + cy]
      for j = 1, c and #c - 2 or 0, 3 do
        if (not id or c[j + 2] == id) and wanted[c[j + 2]] then
          local dd = math.sqrt((c[j] - here.x) ^ 2 + (c[j + 1] - here.y) ^ 2)
          if dd <= r then out[#out + 1] = { i = here.i, x = c[j], y = c[j + 1], id = c[j + 2], d = dd } end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  return out
end
GA.SpotsBy = spotsBy

-- a node the game picked right by you: to it, at its known spot (nil when it isn't at one we know)
local function seenNode(here)
  local id = inFront()
  if not id then return end
  for _, sp in ipairs(spotsBy(here, 20, id)) do
    if (GA.cool[spotKey(sp.i, sp.x, sp.y)] or 0) <= now() or (going and going.key == spotKey(sp.i, sp.x, sp.y)) then
      local w = GA.Wanted()[id]
      sp.name, sp.kind = w.name, w.kind
      return sp
    end
  end
end

-- "nothing there" can only be told when the game picked NOTHING, looking all around: it picks one thing at a
-- time (a closer mailbox, chest, NPC or a node you don't want hides a herb), and with Highlights set to look
-- ahead / in front a herb beside you is never picked. Anything else: not known - the spot isn't marked empty.
local function nothingPicked()
  local G = I.Glow
  if not (G and G.Find and G.cfg) then return false end
  if (tonumber(G.cfg().arc) or 2) ~= 2 then return false end
  local okF, found = pcall(G.Find)
  return okF and not found
end
GA.NothingPicked = nothingPicked
local PASSED = 300                      -- a spot walked past with nothing there waits this long

-- spots you've come within sight of with nothing picked there: they wait (the game would have picked a node)
local passing = {}                      -- spot key -> since when you've been in sight of it
local function passBy(here)
  local see = GA.SeeRange()
  local t = now()
  local inSight = {}
  for _, sp in ipairs(spotsBy(here, see - 2)) do
    local k = spotKey(sp.i, sp.x, sp.y)
    if (GA.cool[k] or 0) <= t then
      inSight[k] = true
      if nothingPicked() then
        passing[k] = passing[k] or t
        if t - passing[k] >= 1.5 then GA.cool[k] = t + PASSED; passing[k] = nil end
      else
        passing[k] = nil
      end
    end
  end
  for k in pairs(passing) do if not inSight[k] then passing[k] = nil end end
end

local acc = 0
function GA.Tick()
  local here = D:PlayerPos()
  if not here then return end
  if going then
    -- (the step changed hands - you stopped following, paused the guide: no detour for it)
    if not cfg.on then return GA.Done("off") end
    if not seeing() then return GA.Done("highlights off") end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return GA.Done("died", GAVEUP) end
    if here.i ~= going.pt.i then return GA.Done("left", GAVEUP) end
    -- (the step is gone for good: no way left to bend. Taken away and set again, it's back at once)
    local own = I:TargetOf(cfg.source)
    if own and not own.done then going.lost = nil else going.lost = going.lost or now(); if now() - going.lost > 2 then return GA.Done("step gone") end end
    -- (you picked something else on the way there, in EyeKneed say: the bend was off the step's way. Questicus, 2026-12-30)
    local other = going.over and I:BestTargetExcept(SRC)
    if other and other.source ~= cfg.source and I:TargetPriority(other) >= going.over then return GA.Done("replaced") end
    if going.mode == "near" then
      -- a node picked on the way past: straight to it now
      local sp = seenNode(here)
      if sp then local over = going.over; GA.Done("seen"); GA.rest = nil; seenTo(sp); going.over = over return end
      -- in sight of the spot (or at the bend): nothing picked a moment -> nothing there, on with the step (at once
      -- when you're at the bend: no standing on an empty "here"); something else picked -> can't tell, on with the
      -- step without marking it
      local dS = D.Dist(here, going.spot)
      local atBend = D.Dist(here, going.pt) <= 4
      if dS <= GA.SeeRange() + 1 or atBend then
        going.near = going.near or now()
        local waited = now() - going.near
        if nothingPicked() then
          if atBend or waited >= 1.5 then return GA.Done("empty", EMPTY) end
        elseif waited >= 1.5 or atBend then
          return GA.Done("unsure", 120)
        end
      end
      if now() - going.at > 60 or dS > cfg.detour * 3 + 40 then return GA.Done("gave up", GAVEUP) end
      return
    end
    -- "seen": on it until it's gathered or gone
    local d = D.Dist(here, going.pt)
    local id = inFront()
    if id then going.seen = now() end
    if not id and d <= 8 and now() - going.seen > 1.5 then return GA.Done("gathered", GATHERED) end
    if not id and now() - going.seen > 8 then return GA.Done("lost sight", GAVEUP) end
    if now() - going.at > 90 or (d > cfg.detour * 3 + 40) then return GA.Done("gave up", GAVEUP) end
    return
  end
  if not canGo() then return end
  local cur = I:GetTarget()
  if not (cur and cur.source == cfg.source and cur.pt and cur.pt.i == here.i) then return end
  -- a node the game picks right by you: straight to it (also right by the step)
  local sp = seenNode(here)
  if sp then seenTo(sp); going.over = I:TargetPriority(cur) return end
  passBy(here)
  if GA.rest and now() < GA.rest then return end
  -- right at the step: no bend now
  local to = I.Patrol and I.Patrol.Spot(cur) or cur.pt         -- (along a patrol route: the way on)
  if D.Dist(here, to) < 20 then return end
  -- working a kill / collect step's area: no bends - the mobs are what you're there for (only a node the game
  -- picks right by you, above). User 2026-12-14: "struggling to guide me to mobs" (Eastern Plaguelands)
  if type(cur.data) == "table" and cur.data.type == "complete" and D.Dist(here, cur.pt) < GA.WORK then return end
  local s = GA.Pick(here, to)
  if s then nearTo(s, cur); going.over = I:TargetPriority(cur) end
end

-- gathered it (the spell went through) while on the detour
I:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" or not going then return end
  if spell == SPELL.herb or spell == SPELL.ore then
    local of = going
    I.After(1.5, function() if going == of then GA.Done("gathered", GATHERED) end end)
  end
end)
I:On("LOOT_CLOSED", function()
  if not going then return end
  local here = D:PlayerPos()
  if here and D.Dist(here, going.pt) <= 12 then GA.Done("gathered", GATHERED) end
end)

local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 0.5 then return end
  acc = 0
  if not (I.ready and (cfg.on or going)) then return end
  local ok, err = pcall(GA.Tick)
  if not ok and I.db and I.db.debug then I:Print("gather: " .. tostring(err)) end
end)

I:Command("gather", "gathering along the way: what it's set to and what it's doing", function()
  local w, n = GA.Wanted(), 0
  for _ in pairs(w) do n = n + 1 end
  local sk = skills()
  I:Print(("gathering along the way %s (asked by %s), detour up to %d yd, %d kinds of node (herbalism %s, mining %s)%s"):format(
    cfg.on and "on" or "off", cfg.source, cfg.detour, n, tostring(sk.herb or "-"), tostring(sk.ore or "-"),
    going and (going.mode == "seen" and (" - going to the " .. going.name .. " you can see") or " - passing a known spot") or ""))
end)
