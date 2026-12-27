-- each flight that is to ship: is there a floor of the walking map under its own line, from the foot to the top? -> the share of it
local M0 = dofile("/home/claude/ea_work/test/mock.lua"); M0.kalimdor = true
C_AddOns.LoadAddOn("ForeverDB"); M0.load("/home/claude/ea_work/addon", "EverArrow"); M0.fire("ADDON_LOADED", "EverArrow"); M0.fire("PLAYER_LOGIN"); M0.run(1)
local Mh = EverArrow.Mesh
for l in io.lines("/home/claude/stairs/line_in.txt") do local v = {}; for x in l:gmatch("%S+") do v[#v + 1] = tonumber(x) end
  local n, hit = 0, 0
  for k = 6, #v, 3 do for t = 0, 4 do local f = t / 4; local x, y, z = v[k - 3] + (v[k] - v[k - 3]) * f, v[k - 2] + (v[k + 1] - v[k - 2]) * f, v[k - 1] + (v[k + 2] - v[k - 1]) * f; n = n + 1
    for _, h in ipairs(Mh.FloorsAt(v[2], x, y) or {}) do if math.abs(h - z) <= 2 then hit = hit + 1 break end end end end
  print(v[1], hit / n) end
