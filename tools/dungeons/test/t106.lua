-- t106 (2026-12-28 "fix the maps, and check all other dungeon maps to be sure we don't run into this again"): every map there is
FACES = true; SC = { 1000, 640 }
local M, G, X = dofile("/home/claude/ea_work/test/au/scene.lua")
if not X then M, G, X = _G.M, _G.G, _G.X end
X.inst, X.name = 389, "Ragefire Chasm"
local n, bad = 0, 0
local function ok(c, w) n = n + 1; if not c then bad = bad + 1 end if not c or n < 40 then print((c and "  ok   " or "  FAIL ") .. w) end end
SUB = ""; function GetSubZoneText() return SUB end
if not EverArrow then M.load(os.getenv("EA") or "/home/claude/ea_work/addon", "EverArrow"); M.fire("ADDON_LOADED", "EverArrow"); M.fire("PLAYER_LOGIN"); M.fire("PLAYER_ENTERING_WORLD"); M.run(4) end
local E = EverArrow; local DG, DM = E.Dungeon, E.DungeonMap; E.Data.PlayerPos = function() return nil end; X.inside = true
local ids = {}; for i in pairs(E.DROOMS) do ids[#ids + 1] = i end; table.sort(ids)
ok(#ids == 52, #ids .. " maps")
for _, i in ipairs({ 2970, 2974, 2981, 2994, 3001, 3039, 3049, 3052 }) do ok(E.DROOMS[i] and E.DBOSSES[i] and #E.DBOSSES[i] > 0, "the new dungeon " .. i .. " has a map and its bosses") end
-- names of places that are not in there: they came along with a copy of the open world, or of the picture tool's wrong name set
local WRONG = { ["Arathi Basin"] = 1, ["Durotar"] = 1, ["Bandit Hideout"] = 1, ["Shriekling Den"] = 1, ["Kel'Thuzad Chamber"] = 1 }
-- (a map with a gap known and left: Undercity's ruins end in a corner the game has no picture of)
local GAP = { [2999] = true }
local unpack = unpack or table.unpack
local file = (os.getenv("TESTDIR") or "/home/claude/ea_work/test") .. "/DungeonMapsSeen.lua"; local NOW, okS, SEEN = {}, pcall(dofile, file); if not okS then SEEN = {} end
for _, i in ipairs(ids) do
  local D, R = E.DROOMS[i], DG.Rooms(i); local w = "map " .. i .. ": "
  ok(R and (#R.groups > 0 or #R.ground > 0), w .. "something on it")
  local used = {}; for _, r in ipairs(D) do local k = (r[3] or 0) % 1000; used[k] = true; ok(k == 0 or D.names[k], w .. "a room's name is in the list") end; for _, a in ipairs(D.areas or {}) do used[a[1]] = true end
  for k, nm in ipairs(D.names) do ok(used[k], w .. nm .. " is a room of it"); ok(nm == nm:gsub("^%s+", ""):gsub("%s+$", ""), w .. nm .. ": no blanks round it"); ok(not WRONG[nm], w .. nm .. " isn't of this place") end
  -- the land: whole rectangles, without holes (each piece of a place in pieces)
  local boxes = R.parts or { false }
  for _, b in ipairs(boxes) do
    local a, c, d, e, k, seen, twice = 1e9, -1e9, 1e9, -1e9, 0, {}, 0
    for _, p in ipairs(R.ground) do if not b or (p.x > b[1] and p.x < b[2] and p.y > b[3] and p.y < b[4]) then
      a, c, d, e, k = math.min(a, p.x), math.max(c, p.x), math.min(d, p.y), math.max(e, p.y), k + 1; local s = ("%.0f:%.0f"):format(p.x, p.y); if seen[s] then twice = twice + 1 end; seen[s] = true end end
    if k > 0 then local full = math.floor((c - a) / 533.33 + 1.5) * math.floor((e - d) / 533.33 + 1.5); ok(twice == 0 and (k == full or GAP[i]), w .. "land without a hole (" .. k .. " of " .. full .. ")") end
  end
  -- where you come in lies on the map
  for _, a in ipairs(DG.ARRIVE[i] or {}) do local on = DG.RoomAt(i, a[1], a[2]) ~= nil; for _, p in ipairs(R.ground) do if math.abs(a[1] - p.x) <= 267 and math.abs(a[2] - p.y) <= 267 then on = true end end
    if a[5] ~= "Uldaman Exit" then ok(on, w .. a[5] .. " is on the map") end end
  -- exactly the pictures, names and places that were looked at one by one (DungeonMapsSeen.lua; SEEN=1 writes it anew: only after looking at the map!)
  do local np, sum, nn = 0, 0, table.concat(D.names, "|")
    for _, r in ipairs(D) do for j = 4, #r - 5, 6 do np = np + 1; sum = (sum + r[j] * 7 + math.floor(r[j + 1] * 3 + 0.5) + math.floor(r[j + 2] * 5 + 0.5) + (r[3] or 0) * 11 + math.floor(r[j + 3] * 17 + r[j + 4] * 19 + r[j + 5] * 1000 + 0.5) + math.floor(r[1] * 23 + 0.5) + math.floor(r[2] * 29 + 0.5)) % 1000003 end end
    if D.open then sum = sum + 31 end; for k, b in ipairs(E.DBOSSES[i] or {}) do sum = (sum + (tonumber(b[2]) or 0) * k + (tonumber(b[3]) or 0) * 37 * k) % 1000003 end
    for _, v in ipairs(D.ground or {}) do sum = (sum + math.floor(v + 0.5)) % 1000003 end; for _, b in ipairs({ D.box or {}, unpack(D.parts or {}) }) do for _, v in ipairs(b) do if type(v) == "number" then sum = (sum + math.floor(v + 0.5) * 13) % 1000003 end end end
    local no, ns = 0, 0; for _, l in ipairs(E.DOUTLINE[i] or {}) do for _, v in ipairs(l) do no = no + 1; sum = (sum + math.floor(v)) % 1000003 end end; ns = #(E.DSTAIRS[i] or {})
    for _, b in pairs((E.DBOSSAT or {})[i] or {}) do for _, v in ipairs(b) do if type(v) == "number" then sum = (sum + math.floor(v)) % 1000003 end end end
    local key = ("%d:%d:%d:%d:%s"):format(np, sum, no, ns, nn); NOW[i] = key; if not os.getenv("SEEN") then ok(SEEN[i] == key, w .. "as it was looked at") end end
  -- nothing hangs in the air beside the land
  if R.open then local off = 0; for _, g in ipairs(R.groups) do local hit = #R.ground == 0; for _, p in ipairs(R.ground) do if g.x0 < p.x + 267 and g.x1 > p.x - 267 and g.y0 < p.y + 267 and g.y1 > p.y - 267 then hit = true end end; if not hit then off = off + 1 end end; ok(off == 0, w .. off .. " rooms beside the land") end
  -- the map opens, and all of it is in view: what stands in it too
  M.errors = {}; X.inst, X.name = i, "x" .. i; M.fire("PLAYER_ENTERING_WORLD"); M.run(3)
  local S = DG.State(); ok(S and S.inst == i, w .. "you're in it")
  WorldMapFrame:Show(); M.run(1); local V = DM.Main(); local fit = V and DM.Fit(V); DM.Draw(); M.run(0.5)
  ok(fit and V.s and V.s > 0.2 and V.s < 8, w .. "fits the window (" .. tostring(V and V.s) .. " yd a dot)")
  local pics = 0; for _ in pairs(V.byPic or {}) do pics = pics + 1 end; ok(pics > 0, w .. "pictures on it")
  local seen, out = {}, {}
  for _, b in ipairs(DG.Bosses()) do
    ok(b.name ~= "" and not seen[b.name], w .. tostring(b.name) .. " once"); seen[b.name] = true
    local x, y = DG.BossSpot(b)
    if x and not R.parts then local px, py = DM.ToPx(V, x, y); if math.abs(px) > V.w / 2 or math.abs(py) > V.h / 2 then out[#out + 1] = b.name end end
    if x then local on = false
      for _, p in ipairs(R.ground) do if math.abs(x - p.x) <= 267 and math.abs(y - p.y) <= 267 then on = true end end
      for _, g in ipairs(R.groups) do if x >= g.x0 - 30 and x <= g.x1 + 30 and y >= g.y0 - 30 and y <= g.y1 + 30 then on = true end end
      ok(on, w .. b.name .. " stands on the map") end
    -- (a boss is called after the room he is in, or not at all - never after his neighbour's)
    local a = DM.AreaOf(S, b); local g = x and DM.RoomOf(i, x, y)
    ok(type(a) == "string" and (a == "" or a == b.about or a == b.part or (g and g.name and g.name:gsub("^The ", "") == a)), w .. b.name .. ": in " .. tostring(a))
    if os.getenv("SHOW") then print(i, b.name, a) end
  end
  ok(#out == 0, w .. "bosses out of view: " .. table.concat(out, ", "))
  ok(#(M.errors or {}) == 0, w .. "error: " .. tostring((M.errors or {})[1]))
  WorldMapFrame:Hide(); M.run(0.3)
end
if os.getenv("SEEN") then local f = io.open(file, "w"); f:write("return {\n"); for _, i in ipairs(ids) do f:write(("  [%d] = %q,\n"):format(i, NOW[i])) end; f:write("}\n"); f:close() end
-- the way from the door to the bosses stays on the map (where there is a walking map)
for _, i in ipairs(ids) do local a0 = (DG.ARRIVE[i] or {})[1]
  if a0 and E.Mesh.Has(i) then X.inst, X.name = i, "x" .. i; M.fire("PLAYER_ENTERING_WORLD"); M.run(2); local R, off, all, c = DG.Rooms(i), 0, 0, 0
    local function on(x, y) if DG.RoomAt(i, x, y) then return true end for _, q in ipairs(R.ground) do if math.abs(x - q.x) <= 267 and math.abs(y - q.y) <= 267 then return true end end end
    for _, b in ipairs(DG.Bosses()) do local bx, by = DG.BossSpot(b)
      if bx and c < 8 then local okP, p, best = true, nil, nil; for _, a1 in ipairs(DG.ARRIVE[i]) do local o1, q, l = pcall(E.Mesh.Path, i, a1[1], a1[2], bx, by, { az = a1[3] }); if o1 and type(q) == "table" and l and (not best or l < best) then p, best = q, l end end   -- (from the nearest door)
        if okP and type(p) == "table" then c = c + 1; for k = 2, #p do local a, d = p[k - 1], p[k]; local ax, ay, ex, ey = a.x or a[1], a.y or a[2], d.x or d[1], d.y or d[2]; local len = math.sqrt((ax - ex) ^ 2 + (ay - ey) ^ 2)
          for s = 0, 4 do local x, y = ax + (ex - ax) * (s + 0.5) / 5, ay + (ey - ay) * (s + 0.5) / 5; all = all + len / 5; if not on(x, y) then off = off + len / 5 end end end end end end
    if os.getenv("SHOW") then print(i, "ways", c, math.floor(all), "on nothing", math.floor(off)) end
    ok(off <= math.max(40, all * 0.03), ("map %d: the ways from the door are on it (%.0f of %.0f yd aren't)"):format(i, off, all)) end end
-- Naxxramas: two rooms of one size over each other
do local g = DG.RoomAt(533, 3273, -3476); ok(g and g.name == "The Arachnid Quarter", "Anub'Rekhan's room: " .. tostring(g and g.name)) end
-- Nightmare Grove: four pieces of the world far apart, one at a time
do X.inst, X.name = 2832, "Nightmare Grove"; M.fire("PLAYER_ENTERING_WORLD"); M.run(3); WorldMapFrame:Show(); M.run(3); local V = DM.Main(); local S = DG.State()
  local function part() return (V.floorText:GetText() or ""):match("^(.-) %(") end
  ok(part() == "Ashenvale" and V.ctl.up:IsShown(), "opens on one piece: " .. tostring(V.floorText:GetText()))
  local seen = {}; for _ = 1, 4 do seen[#seen + 1] = part(); V.ctl.up:GetScript("OnClick")(V.ctl.up); M.run(0.5); ok(V.s and V.s < 5, "  it fills the map (" .. tostring(V.s) .. ")") end
  ok(table.concat(seen, ", ") == "Ashenvale, Duskwood, Feralas, The Hinterlands" and part() == "Ashenvale", "Next goes round: " .. table.concat(seen, ", "))
  V.ctl.down:GetScript("OnClick")(V.ctl.down); M.run(0.5); ok(part() == "The Hinterlands", "Back"); V.ctl.whole:GetScript("OnClick")(V.ctl.whole); M.run(0.5); ok(part() == "The Hinterlands", "Whole map: the piece you look at")
  DG.SetAnchor(-3000, 2000, 80, 10, "test"); M.run(1); V.ctl.mine:GetScript("OnClick")(V.ctl.mine); M.run(1); ok((V.floorText:GetText() or "") == "Feralas (3 of 4, you)", "Find me: the piece you're in (" .. tostring(V.floorText:GetText()) .. ")")
  X.inst, X.name = 389, "Ragefire Chasm"; M.fire("PLAYER_ENTERING_WORLD"); M.run(3); M.run(1); ok(V.ctl.up.label:GetText() == "Up", "another dungeon: floors again") end
ok(DM.Short("Priestess of the Eclipse") == "Priestess" and DM.Short("Torment of the Sayaad") == "Torment", "a short name that says something")
-- the game's name of a room with a blank at its end
do X.inst, X.name = 289, "Scholomance"; M.fire("PLAYER_ENTERING_WORLD"); M.run(3); SUB = "The Coven "; M.fire("ZONE_CHANGED"); M.run(3); ok(DG.State().sub == "The Coven", "\"The Coven \" is known: " .. tostring(DG.State().sub)); SUB = "" end
for _, er in ipairs(M.errors or {}) do ok(false, "error: " .. tostring(er)) end
print(("t106: %d checks, %d failed"):format(n, bad))
