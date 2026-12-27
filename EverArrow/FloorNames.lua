-- EverArrow: which floor you're on, told by the name of the room you're in.
-- The game gives an addon no height. It does say the part of the city you stand in ("Trade Quarter", "Canals" ...), and in the game's own files every
-- room of the Undercity has that name: where floors lie over each other with different names, the name settles which one you're on.
-- (User 2026-12-27: "Its not reading floors at all ... now its trying to route me through walls, not taking me down stairs": off the west lift, in the
-- Trade Quarter, he was taken to be up top, then down at the canals.)
local I = EverArrow
local R = {}
I.FloorNames = R

local floor, abs = math.floor, math.abs
local cells, num                    -- [square] = "zn zn ..." (as in FloorNamesUC.lua); [name] = number
local NEAR = 3                      -- (yards: a wall or a step between two rooms - the names of either side count)
local function read()
  local D = I.CITYFLOORS
  if cells or not D then return D ~= nil end
  cells, num = {}, {}
  for n, l in ipairs(D.names) do for _, w in ipairs(l) do num[w] = n - 1 end end
  for r, s in ipairs(D.rows) do
    local cy, k = 0, 1
    while k < #s do
      local run, fl = s:byte(k) - 33, s:byte(k + 1) - 33
      if fl > 0 then
        local e = s:sub(k + 2, k + 1 + fl * 2)
        for c = cy, cy + run - 1 do cells[(r - 1) * 1024 + c] = e end
      end
      cy = cy + run
      k = k + 2 + fl * 2
    end
  end
  D.rows = {}
  return true
end
-- the room's number the game says you're in now (nil: none of these, or not to be read)
function R.Now()
  if not read() then return nil end
  local s = GetSubZoneText and GetSubZoneText()
  if type(s) ~= "string" or (I.Secret and I.Secret(s)) then return nil end
  -- (a room without a name of its own: the city's)
  if s == "" then s = GetRealZoneText and GetRealZoneText() end
  if type(s) ~= "string" or (I.Secret and I.Secret(s)) then return nil end
  return num[s]
end
local function each(x, y, fn)
  local D = I.CITYFLOORS
  local e = cells[floor((x - D.x0) / D.c) * 1024 + floor((y - D.y0) / D.c)]
  if not e then return end
  for k = 1, #e, 2 do if fn((e:byte(k) - 33) * 2 - 92, e:byte(k + 1) - 48) then return true end end
end
-- is a floor at height z, here, one of that room's? -> true / false (false too where the city has no floor at that height: the ground over it)
function R.Is(n, x, y, z)
  if not read() then return true end
  local function hit(h, m) return m == n and abs(h - z) <= 3 end
  for a = -NEAR, NEAR, NEAR do for b = -NEAR, NEAR, NEAR do if each(x + a, y + b, hit) then return true end end end
  return false
end
-- has the city's building a floor at height z here at all?
function R.Known(x, y, z)
  if not read() then return false end
  local function hit(h) return abs(h - z) <= 3 end
  for a = -NEAR, NEAR, NEAR do for b = -NEAR, NEAR, NEAR do if each(x + a, y + b, hit) then return true end end end
  return false
end
-- a room that lies wholly under the ground (the open ground over the city never has its name)
local OUT = { ["Ruins of Lordaeron"] = true, Undercity = true, Sewers = true }
function R.Below(n)
  local l = I.CITYFLOORS and I.CITYFLOORS.names[n + 1]
  return l ~= nil and not OUT[l[1]]
end
function R.Covers(i, x, y)
  local D = I.CITYFLOORS
  if not (D and i == D.i and x >= D.x0 and y >= D.y0 and x < D.x0 + 644 and y < D.y0 + 964) then return false end
  return read()                     -- (unpacked the first time you're there, not for people elsewhere)
end
-- (tests, /everarrow where: the floors here, { height, name })
function R.Here(x, y)
  local out = {}
  if read() then each(x, y, function(h, m) out[#out + 1] = { h, I.CITYFLOORS.names[m + 1][1] } end) end
  return out
end
