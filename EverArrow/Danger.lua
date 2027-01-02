-- EverArrow: a word of warning before the other side's towns and zones far above your level (audit 2026-12-26), and the question whether to go
-- round such a town (user 2027-01-02).
-- TOWNS: { side, map, x, y, half its width, half its height, area id (its name in your language) } - from ForeverDB's town areas, the side by
-- who lives there (people of one side only, four times as many as of the other); the starting villages and cities by the people in them.
local I = EverArrow
local D, L = I.Data, I.L
local TK = I.Track
local X = {}
I.Danger = X
X.TOWNS = {
  { "A", 0, -10633, -1200, 233, 167, 42 },
  { "H", 0, -10467, -3283, 167, 117, 75 },
  { "A", 0, -10583, 1100, 150, 167, 108 },
  { "H", 0, -12400, 183, 100, 150, 117 },
  { "A", 0, -5400, -3033, 167, 133, 144 },
  { "A", 0, -3717, -800, 217, 200, 150 },
  { "H", 0, 1650, 233, 350, 300, 153 },
  { "H", 0, 517, 1600, 117, 100, 228 },
  { "A", 0, -833, -533, 200, 167, 271 },
  { "H", 0, -50, -917, 183, 183, 272 },
  { "A", 0, -1283, -2550, 150, 183, 320 },
  { "H", 0, -950, -3567, 250, 133, 321 },
  { "H", 0, -6650, -2217, 117, 117, 340 },
  { "A", 0, 300, -2083, 133, 217, 348 },
  { "H", 1, -2367, -1950, 133, 150, 378 },
  { "H", 1, -433, -2633, 133, 133, 380 },
  { "A", 1, 2700, -417, 333, 317, 415 },
  { "H", 1, 2200, -2483, 233, 150, 431 },
  { "A", 1, 6467, 500, 167, 167, 442 },
  { "H", 1, 950, 933, 183, 200, 460 },
  { "A", 1, 2500, 1583, 433, 550, 467 },
  { "H", 1, -5483, -2417, 183, 150, 484 },
  { "A", 1, -4517, -767, 83, 33, 489 },
  { "H", 1, -3100, -2833, 133, 167, 496 },
  { "A", 1, -3850, -4550, 317, 317, 513 },
  { "A", 1, -6167, -1150, 133, 150, 541 },
  { "A", 1, 150, 1250, 217, 183, 608 },
  { "A", 1, 8650, 967, 250, 133, 702 },
  { "H", 1, -4417, 200, 150, 200, 1099 },
  { "A", 1, -4417, 3233, 250, 233, 1116 },
  { "H", 1, 3683, -4400, 183, 133, 1237 },
  { "A", 0, -11000, -3333, 167, 300, 1438 },
  { "H", 1, 5117, -367, 117, 67, 1997 },
  { "A", 1, 6233, -1967, 233, 233, 1998 },
  { "H", 1, -1633, 3133, 167, 167, 2408 },
  { "A", 0, -8333, -2767, 133, 133, 2418 },
  { "H", 1, 3350, 1017, 83, 83, 2897 },
  { "A", 1, 2700, -3867, 67, 67, 3137 },
  { "A", 0, 933, -1467, 67, 100, 3197 },
  { "H", 0, -583, -4600, 117, 167, 3317 },
  { "A", 0, -9183, -4967, 217, 233, 16724 },
  { "H", 0, -7950, -4750, 83, 117, 16743 },
  { "A", 0, -9460, 30, 85, 105, 87 },
  { "A", 0, -5600, -525, 150, 110, 131 },
  { "H", 1, 310, -4720, 95, 135, 362 },
  { "H", 1, -2330, -385, 105, 150, 222 },
  { "H", 0, 2210, 315, 105, 85, 159 },
  { "A", 1, 9800, 955, 105, 80, 186 },
  { "H", 1, -805, -4920, 55, 45, 367 },
  { "A", 0, -8720, 715, 335, 400, 1519 },
  { "A", 0, -4835, -1050, 230, 245, 1537 },
  { "A", 1, 9900, 2385, 290, 230, 1657 },
  { "H", 1, 1755, -4455, 305, 345, 1637 },
  { "H", 1, -1100, 95, 375, 330, 1638 },
  { "H", 0, 1680, 245, 390, 190, 1497 },
}
local AHEAD, ROOM, OVER = 450, 40, 4               -- yards ahead on the way; round a town; levels above you
local NAMES = { A = "Alliance", H = "Horde" }
local function townName(t)
  local ok, n = pcall(C_Map and C_Map.GetAreaInfo or error, t[7])
  return ok and type(n) == "string" and n ~= "" and not I.Secret(n) and n or L["A town"]
end
local function townAt(i, x, y, mine)
  for _, t in ipairs(X.TOWNS) do
    if t[1] ~= mine and t[2] == i and math.abs(x - t[3]) <= t[5] + ROOM and math.abs(y - t[4]) <= t[6] + ROOM then return t end
  end
end
X.TownAt = townAt
-- what the walking map's search asks (Nav.lua, NavMesh.lua): what a walk from a to b costs on top, for its yards in a town of the other side.
-- Dear, never shut. The ring kept clear is a little wider than the one the warning counts from: a way round isn't warned of
local RING, DEAR = ROOM + 25, 8
local boxes = {}
-- (yards of a-b inside a box)
local function within(b, ax, ay, bx, by)
  local x0, x1, y0, y1 = b[1], b[2], b[3], b[4]
  if ax < x0 and bx < x0 or ax > x1 and bx > x1 or ay < y0 and by < y0 or ay > y1 and by > y1 then return 0 end
  local dx, dy = bx - ax, by - ay
  local t0, t1 = 0, 1
  if dx ~= 0 then
    local u, v = (x0 - ax) / dx, (x1 - ax) / dx
    if u > v then u, v = v, u end
    if u > t0 then t0 = u end
    if v < t1 then t1 = v end
  end
  if dy ~= 0 then
    local u, v = (y0 - ay) / dy, (y1 - ay) / dy
    if u > v then u, v = v, u end
    if u > t0 then t0 = u end
    if v < t1 then t1 = v end
  end
  return t1 > t0 and (t1 - t0) * math.sqrt(dx * dx + dy * dy) or 0
end
-- (the town you are going into itself: it can't be gone round, a yard in it counts only double - the near side rather than right through, but
-- no thousand yards about to come in at another end)
-- -> function(ax, ay, bx, by), or nil where there is no such town
function X.Zone(i, to)
  local me = I.player and I.player.faction
  if me ~= "A" and me ~= "H" then return nil end
  local goal
  if to then
    for n, t in ipairs(X.TOWNS) do
      if t[1] ~= me and t[2] == i and math.abs(to.x - t[3]) <= t[5] and math.abs(to.y - t[4]) <= t[6] then goal = n break end
    end
  end
  local k = me .. tostring(i) .. ":" .. tostring(goal)
  if boxes[k] == nil then
    local l = {}
    for n, t in ipairs(X.TOWNS) do
      if t[1] ~= me and t[2] == i then l[#l + 1] = { t[3] - t[5] - RING, t[3] + t[5] + RING, t[4] - t[6] - RING, t[4] + t[6] + RING, n == goal and 1 or DEAR } end
    end
    boxes[k] = #l > 0 and function(ax, ay, bx, by)
      local s = 0
      for n = 1, #l do s = s + within(l[n], ax, ay, bx, by) * l[n][5] end
      return s
    end or false
  end
  return boxes[k] or nil
end
-- the other side's towns a way goes through, the nearest first (not one you are in already): t = the town, d = yards to it, near = yards in it
-- and the ring round it, core = in the town itself
function X.Through(here, way)
  local me = I.player and I.player.faction
  if me ~= "A" and me ~= "H" then return {} end
  local out = {}
  for _, t in ipairs(X.TOWNS) do
    if t[1] ~= me and t[2] == here.i then
      local b = { t[3] - t[5] - ROOM, t[3] + t[5] + ROOM, t[4] - t[6] - ROOM, t[4] + t[6] + ROOM }
      if not (here.x >= b[1] and here.x <= b[2] and here.y >= b[3] and here.y <= b[4]) then
        local c = { t[3] - t[5], t[3] + t[5], t[4] - t[6], t[4] + t[6] }
        local px, py, gone, e = here.x, here.y, 0, nil
        for _, p in ipairs(way) do
          if p.x and p.y and (p.i or here.i) == here.i then
            local w = within(b, px, py, p.x, p.y)
            if w > 0 then
              if not e then e = { t = t, d = gone, near = 0, core = 0 }; out[#out + 1] = e end
              e.near, e.core = e.near + w, e.core + within(c, px, py, p.x, p.y)
            end
            gone = gone + math.sqrt((p.x - px) ^ 2 + (p.y - py) ^ 2)
            px, py = p.x, p.y
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  return out
end
-- the zone's levels at a spot -> low, high, map id
function X.Levels(pt)
  local z = D.db and D.db.spf and D.db.spf.Zones
  if not z then return nil end
  local map = D:ZoneMap(pt)
  local e = map and z[map]
  if type(e) == "table" and type(e.low) == "number" then return e.low, e.high, map end
end
local function mapName(map)
  local ok, info = pcall(C_Map and C_Map.GetMapInfo or error, map)
  if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
  return D.db and D.db.spf and D.db.spf.ZoneNames and D.db.spf.ZoneNames[map] or "?"
end
-- what comes on the way from here: "town", town, yards | "zone", { name, low, high }, yards | nil
function X.Ahead(here, way)
  local me = I.player and I.player.faction
  if me ~= "A" and me ~= "H" then return nil end
  if townAt(here.i, here.x, here.y, me) then return nil end       -- (you're in it: you know)
  local _, _, inMap = X.Levels(here)
  local gone, px, py = 0, here.x, here.y
  local zone, zd
  for _, p in ipairs(way) do
    if p.x and p.y and (p.i or here.i) == here.i then
      local d = math.sqrt((p.x - px) ^ 2 + (p.y - py) ^ 2)
      local n = math.max(1, math.ceil(d / 25))
      for k = 1, n do
        local x, y = px + (p.x - px) * k / n, py + (p.y - py) * k / n
        local at = gone + d * k / n
        if at > AHEAD then return zone and "zone" or nil, zone, zd end
        local t = townAt(here.i, x, y, me)
        if t then return "town", t, at end
        if not zone then
          local low, high, map = X.Levels({ i = here.i, x = x, y = y })
          if low and map ~= inMap and low >= I.player.level + OVER then zone, zd = { mapName(map), low, high }, at end
        end
      end
      gone, px, py = gone + d, p.x, p.y
    end
  end
  return zone and "zone" or nil, zone, zd
end
local said, now = {}, nil
function X.Text(kind, w, d)
  if kind == "town" then return L("Careful: %s ahead, a town of the %s (%s)", townName(w), L[NAMES[w[1]]], I.Yards(d)) end
  if kind == "zone" then return L("Careful: %s ahead is level %d to %d", w[1], w[2], w[3]) end
end
-- (Panel.lua, HeadsUp.lua: the line to show now, or nil)
function X.Line() return now end
function X.Look()
  now = nil
  if not (I.ready and I.db and I.db.danger ~= false and TK:Current()) or I.OnTaxi() then X.Put(true) return end
  local okI, inside = pcall(IsInInstance or error)
  if okI and inside then X.Put(true) return end
  local okG, ghost = pcall(UnitIsGhost or error, "player")
  if okG and not I.Secret(ghost) and ghost then X.Put(true) return end
  local here = D:PlayerPos()
  if not here then return end
  local way = TK:Path(here)
  if type(way) ~= "table" or way.pending then return end
  X.Ask(here, way)
  local kind, w, d = X.Ahead(here, way)
  if not kind then return end
  now = X.Text(kind, w, d)
  -- (in the chat once for each place, again after 20 minutes)
  local key = kind == "town" and w[7] or w[1]
  local t = GetTime()
  if not said[key] or t - said[key] > 1200 then said[key] = t
    -- (meant to go round, and the way still goes through: say so - unless the town is where you're going)
    local to = TK:Current().pt
    local no = kind == "town" and not townAt(to.i, to.x, to.y, I.player.faction) and I.Nav.Round(to) and X.Through(here, way)[1]
    I:Print(now .. "." .. (no and no.core > 0 and " " .. L["No way around it was found."] or ""))
  end
end
-- ------------------------------------------------------------------ the question: round it?
-- user 2027-01-02: "build in a popup/feature when this occurs to prompt the user, Hey this path going through <location name> would you like
-- to go around it? with a check box that says Avoid all Alliance/horde(respective to the faction they are playing) locations in future paths."
local card, open, busy                             -- open = { to, towns } while it shows; busy = a search for it runs
local puts = {}                                    -- [town's area] = how often the question was taken away unanswered
local quiet, none = {}, {}                         -- [town's area] = until when; places with no way round
local QUIET = 1200
local function otherSide() return I.player.faction == "A" and "H" or "A" end
function X.Window() return card end
local function hide() open = nil; if card then card:Hide() end end
local function answer(round)
  return function()
    local o = open
    if not o then return end
    local all = card.check and card.check.on
    hide()
    for _, w in ipairs(o.towns) do puts[w.t[7]] = nil end
    if all then
      I.db.towns = "avoid"
      I.Nav.TownsChanged()
      if I.Settings and I.Settings.IsOpen() then I.Settings.Refresh() end
    end
    -- (through: this way stays as it is, and these towns aren't asked about again for a while)
    if not round then for _, w in ipairs(o.towns) do quiet[w.t[7]] = GetTime() + QUIET end end
    if not (all and round) then I.Nav.SetRound(o.to, round) end
  end
end
local function show(to, towns, extra)
  if not card then
    card = I.Card("EverArrowTownAsk", 420)
    card:SetFrameStrata("FULLSCREEN_DIALOG")
    card:SetPoint("CENTER", 0, 160)
    if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowTownAsk") end
    -- (closed with Escape: not now)
    card:HookScript("OnHide", function()
      local o = open
      open = nil
      if o then for _, w in ipairs(o.towns) do quiet[w.t[7]] = GetTime() + QUIET end end
    end)
    I.Panel.Kit.Use()
  end
  local names = {}
  for k = 1, math.min(3, #towns) do names[k] = townName(towns[k].t) end
  local side = L[NAMES[otherSide()]]
  local txt = L("This path goes through %s. Would you like to go around it?", table.concat(names, ", "))
  if extra > 15 then
    local sp = I.Travel.Speed()
    txt = txt .. "\n" .. L("That way is %s longer (about %s).", I.Yards(extra), I.Time(extra / sp))
  end
  card.Set({ head = L("%s town on the way", side), text = txt, check = L("Avoid all %s locations in future paths", side),
    rows = { { { "Go around", answer(true), true }, { "Go through", answer(false) } } }, foot = "You can change it in Settings > Getting there." })
  card.yes, card.no = card.b[1], card.b[2]
  open = { to = { i = to.i, x = to.x, y = to.y }, towns = towns }
  card:Show()
end
-- (nothing else asks, no fight, no flight, walking the arrow's own way)
local function free()
  if (I.db.towns or "ask") ~= "ask" or I.db.danger == false or I.InCombat() or I.Nav.UpInTheAir() then return false end
  if I.Intro and (I.Intro.Active() or I.Intro.Tip() or I.Intro.waiting) then return false end
  local r = I.Nav.AskRoadsWindow()
  if r and r:IsShown() then return false end
  return not (I.Patrol and I.Patrol.Walking())
end
-- (taken away unanswered: asked again when it fits - the second time it is left alone for a while, as with Escape: it came back after every fight)
-- gone = the target is gone, or you're in an instance, dead: that isn't leaving it unanswered
function X.Put(gone)
  local o = open
  if not o then return end
  open = nil
  card:Hide()
  if gone then return end
  for _, w in ipairs(o.towns) do
    local a = w.t[7]
    puts[a] = (puts[a] or 0) + 1
    if puts[a] >= 2 then puts[a] = nil; quiet[a] = GetTime() + QUIET end
  end
end
function X.Ask(here, way)
  local a = TK:Current()
  local to = a and a.pt
  if not to or not free() then X.Put(not to) return end
  if open then
    if open.to.i ~= to.i or D.Dist(open.to, to) >= I.Nav.TOWN_SPOT or #X.Through(here, way) == 0 then X.Put() end
    return
  end
  if busy and GetTime() - busy < 60 or to.i ~= here.i or I.Nav.Round(to) then return end
  local now = GetTime()
  local towns = {}
  for _, w in ipairs(X.Through(here, way)) do if (quiet[w.t[7]] or 0) < now then towns[#towns + 1] = w end end
  if #towns == 0 then return end
  for _, s in ipairs(none) do if s.i == to.i and now < s.till and D.Dist(s, to) < 30 and D.Dist(s.from, here) < 300 then return end end
  local from = { i = here.i, x = here.x, y = here.y, fz = here.fz, top = here.top, z = I.Nav.Floor and I.Nav.Floor() or nil }
  local goal = to
  busy = now
  local key = I.Nav.KeyOf(to)
  I.Nav.BackgroundDo("town", function()
    local roads = I.Nav.WantRoads(key)
    local p1, l1 = I.Nav.MeshPath(from, goal, roads, false)
    local p2, l2
    if p1 then p2, l2 = I.Nav.MeshPath(from, goal, roads, true) end
    busy = nil
    -- (only the towns the other way really leaves out: not the one you are going to, nor where there is but the one road)
    local left = {}
    if p2 and p2.round then
      local still = {}
      for _, w in ipairs(X.Through(from, p2)) do still[w.t] = w end
      for _, w in ipairs(towns) do
        local s = still[w.t]
        if not s or s.core == 0 and s.near <= w.near / 2 then left[#left + 1] = w end
      end
    end
    if #left == 0 then
      table.insert(none, 1, { i = goal.i, x = goal.x, y = goal.y, from = from, till = GetTime() + 300 })
      none[11] = nil
      return
    end
    local c = TK:Current()
    if c and c.pt.i == goal.i and D.Dist(c.pt, goal) < I.Nav.TOWN_SPOT and free() and not open then show(goal, left, math.max(0, l2 - l1)) end
  end)
end

I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(2, function() pcall(X.Look) end) end
end)
