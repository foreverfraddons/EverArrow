-- EverArrow: what the game tells an addon about where you are inside a dungeon (user 2026-12-14: "Add position
-- tracking for dungeon, using our navmesh and questicus maps"). Before building the tracker: a record of each API's
-- answer inside an instance - your position (world / map), facing, speed - so the tracker is built on what WoW
-- Forever really gives. Recorded by itself for the first 60 s in each instance (4 a second, kept small), and on
-- /everarrow inside. Saved: EverArrowDB.inside (the last 3 instances).
local I = EverArrow
local IN = {}
I.Inside = IN

local function now() return GetTime and GetTime() or 0 end
-- one value as text, never touching a secret one
local function show(v)
  if v == nil then return "nil" end
  if I.Secret and I.Secret(v) then return "secret" end
  if type(v) == "number" then return string.format("%.2f", v) end
  return tostring(v)
end
local function call(fn, ...)
  if type(fn) ~= "function" then return "none" end
  local r = { pcall(fn, ...) }
  if not r[1] then return "error" end
  return r
end

-- everything the game says right now, as one line
function IN.Sample()
  local out = {}
  local u = call(UnitPosition, "player")
  out[#out + 1] = "pos " .. (type(u) == "table" and (show(u[2]) .. "," .. show(u[3]) .. " i" .. show(u[5])) or u)
  local m = call(C_Map and C_Map.GetBestMapForUnit, "player")
  local map = type(m) == "table" and m[2] or nil
  if map ~= nil and I.Secret and I.Secret(map) then map = nil end
  out[#out + 1] = "map " .. (type(m) == "table" and show(m[2]) or m)
  if map then
    local p = call(C_Map.GetPlayerMapPosition, map, "player")
    local pv = type(p) == "table" and p[2] or nil
    local x, y
    if pv and not (I.Secret and I.Secret(pv)) then
      local okXY, a, b = pcall(function() return pv:GetXY() end)
      if okXY then x, y = a, b end
    end
    out[#out + 1] = "mappos " .. (type(p) == "table" and (pv == nil and "nil" or (show(x) .. "," .. show(y))) or p)
  end
  local f = call(GetPlayerFacing)
  out[#out + 1] = "facing " .. (type(f) == "table" and show(f[2]) or f)
  local s = call(GetUnitSpeed, "player")
  out[#out + 1] = "speed " .. (type(s) == "table" and show(s[2]) or s)
  -- (the minimap's compass turns with you when the minimap rotates: another way to read where you face)
  local cmp = _G.MinimapCompassTexture
  if cmp and cmp.GetRotation then
    local okR, r = pcall(cmp.GetRotation, cmp)
    out[#out + 1] = "compass " .. (okR and show(r) or "error")
  end
  local fl = call(IsFalling)
  out[#out + 1] = "falling " .. (type(fl) == "table" and show(fl[2]) or fl)
  local ind = call(IsIndoors)
  out[#out + 1] = "indoors " .. (type(ind) == "table" and show(ind[2]) or ind)
  -- (r80: the room you're in by its name - the dungeon tracker anchors on it, Dungeon.lua)
  local sz = call(GetSubZoneText)
  out[#out + 1] = "sub " .. (type(sz) == "table" and show(sz[2]) or sz)
  local mz = call(GetMinimapZoneText)
  out[#out + 1] = "mmzone " .. (type(mz) == "table" and show(mz[2]) or mz)
  return table.concat(out, " | ")
end

-- the instance you're in: name, kind, map id (nil outside)
local function where()
  local okI, inside, kind = pcall(IsInInstance)
  if not (okI and inside) then return nil end
  local r = { pcall(GetInstanceInfo) }
  local name, mapId = r[2], r[9]
  return { name = show(name), kind = show(kind), id = show(mapId) }
end

local rec
local function save()
  if not (rec and I.db) then return end
  I.db.inside = type(I.db.inside) == "table" and I.db.inside or {}
  local l = I.db.inside
  -- (the same run again: replaced, not added)
  if l[#l] ~= rec then l[#l + 1] = rec end
  while #l > 3 do table.remove(l, 1) end
end
function IN.Start(secs, why)
  local w = where() or { name = "outside", kind = "none", id = "-" }
  rec = { at = date and date("%Y-%m-%d %H:%M:%S") or "", why = why, inst = w.name .. " (" .. w.kind .. ", map " .. w.id .. ")",
    version = I.version, first = IN.Sample(), s = {} }
  rec.till = now() + (secs or 60)
  save()
  return rec
end

local acc = 0
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, el)
  if not rec or not rec.till then return end
  acc = acc + el
  if acc < 0.25 then return end
  acc = 0
  if now() > rec.till then rec.till = nil; save(); return end
  local ok, line = pcall(IN.Sample)
  local s = rec.s
  s[#s + 1] = string.format("%.2f ", now()) .. (ok and line or ("error " .. tostring(line)))
  if #s > 300 then table.remove(s, 1) end
end)

-- by itself in each instance: the first 60 s
I:On("PLAYER_ENTERING_WORLD", function()
  I.After(2, function()
    if where() then IN.Start(60, "entered") end
  end)
end)

I:Command("inside", "what the game tells EverArrow about where you are (for dungeon tracking): prints it and records 30 s - walk and turn, then /reload", function()
  local r = IN.Start(30, "asked")
  I:Print("in: " .. r.inst)
  I:Print(r.first)
  I:Print("recording 30 s - walk around and turn, then /reload so it's saved")
end)

-- ------------------------------------------------------------------ turning: what an addon can see of it
-- (user 2026-12-14: "build our own way to collect directional feedback like we did for our height system ... read
-- the direction of travel against the navmesh". Inside, the game gives no facing; your turning could be followed
-- from your keys (turn / strafe / back) and the mouse while it turns you (right button held). Recorded every frame
-- for 30 s on /everarrow turns - outside too, where the game's facing says how far each turned you.)
local keys = {}
local function hook(name, key, on)
  if type(_G[name]) == "function" and hooksecurefunc then
    pcall(hooksecurefunc, name, function() keys[key] = on end)
  end
end
for _, k in ipairs({ { "TurnLeft", "tl" }, { "TurnRight", "tr" }, { "MoveForward", "f" }, { "MoveBackward", "b" },
  { "StrafeLeft", "sl" }, { "StrafeRight", "sr" }, { "TurnOrAction", "rmb" }, { "CameraOrSelectOrMove", "lmb" },
  { "MoveAndSteer", "ms" } }) do
  hook(k[1] .. "Start", k[2], true)
  hook(k[1] .. "Stop", k[2], false)
end
if type(ToggleAutoRun) == "function" and hooksecurefunc then pcall(hooksecurefunc, "ToggleAutoRun", function() keys.auto = not keys.auto end) end

local trec
local tick = CreateFrame("Frame")
tick:SetScript("OnUpdate", function(_, el)
  if not trec then return end
  if now() > trec.till then
    trec.till = nil
    trec = nil
    return
  end
  local dx, dy = "none", ""
  if GetCursorDelta then
    local ok, a, b = pcall(GetCursorDelta)
    dx, dy = ok and show(a) or "error", ok and show(b) or ""
  end
  local ml = call(IsMouselooking)
  local f = call(GetPlayerFacing)
  local s = call(GetUnitSpeed, "player")
  local on = {}
  for k, v in pairs(keys) do if v then on[#on + 1] = k end end
  table.sort(on)
  local l = trec.s
  l[#l + 1] = string.format("%.3f %s %s ml %s face %s sp %s k %s", now(), dx, dy,
    type(ml) == "table" and show(ml[2]) or ml, type(f) == "table" and show(f[2]) or f,
    type(s) == "table" and show(s[2]) or s, table.concat(on, ","))
  if #l > 2400 then table.remove(l, 1) end
end)

I:Command("turns", "records 30 s of your turning (keys, mouse) for following your facing inside dungeons - do it outside AND inside, turning with keys and with the right mouse button, then /reload", function()
  I.db.turns = type(I.db.turns) == "table" and I.db.turns or {}
  local w = where()
  trec = { at = date and date("%Y-%m-%d %H:%M:%S") or "", where = w and (w.name .. " (" .. w.kind .. ")") or "outside",
    version = I.version, has = string.format("GetCursorDelta %s, IsMouselooking %s, hooks %s", tostring(GetCursorDelta ~= nil),
    tostring(IsMouselooking ~= nil), tostring(hooksecurefunc ~= nil)), s = {}, till = now() + 30 }
  local l = I.db.turns
  l[#l + 1] = trec
  while #l > 4 do table.remove(l, 1) end
  I:Print("Recording 30 s: turn left and right with your keys, then hold the right mouse button and turn with the mouse, then run a little. Then /reload.")
end)
