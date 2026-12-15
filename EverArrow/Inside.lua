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
