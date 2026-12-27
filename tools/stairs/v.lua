-- each staircase walked on the walking map: from its foot to its top and back
local M0 = dofile("/home/claude/ea_work/test/mock.lua"); M0.kalimdor = true
C_AddOns.LoadAddOn("ForeverDB")
M0.load("/home/claude/ea_work/addon", "EverArrow"); M0.fire("ADDON_LOADED", "EverArrow"); M0.fire("PLAYER_LOGIN"); M0.run(1)
local M = EverArrow.Mesh
local n = 0
for line in io.lines("/home/claude/stairs/in.txt") do
  local t = {} for v in line:gmatch("%S+") do t[#t + 1] = tonumber(v) end
  local id, i, ax, ay, az, bx, by, bz = table.unpack(t)
  local function near(x, y, z) local c = M.Candidates(i, x, y, z, 3) or {} local best for _, e in ipairs(c) do local h = M.HeightAt(e[2], e[3], x, y) or e[2].cz[e[3]]; if not best or math.abs(h - z) < math.abs(best - z) then best = h end end return best end
  local ha, hb = near(ax, ay, az), near(bx, by, bz)
  local p, len = M.Path(i, ax, ay, bx, by, { az = az, bz = bz })
  local zend = p and p[#p] and p[#p].z
  print(id, ha or "-", hb or "-", p and string.format("%.1f", len or -1) or "-", zend or "-")
end
