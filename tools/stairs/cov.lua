-- every flight: is it found on the walking map's own way along it, up and down, and only then?
local M = dofile("/home/claude/ea_work/test/mock.lua"); M.kalimdor = true
C_AddOns.LoadAddOn("ForeverDB"); EverArrowDB = {}
M.load("/home/claude/ea_work/addon", "EverArrow"); M.fire("ADDON_LOADED", "EverArrow"); M.fire("PLAYER_LOGIN"); M.run(1)
local E = EverArrow; local ST, Mh = E.Stairways, E.Mesh; local zz; E.Nav.Z = function() return zz end
local n, ok, wrong, miss, now, nowbad = 0, 0, 0, {}, 0, 0
for i = 0, 1 do for _, s in ipairs(ST.List(i)) do local p, k = s.p, #s.p
  local function ext(a, b, c, d, r) local l = math.sqrt((a - c) ^ 2 + (b - d) ^ 2); if l < .1 then l = 1 end return a + (a - c) / l * r, b + (b - d) / l * r end
  for _, up in ipairs({ true, false }) do
    local fx, fy = ext(p[1], p[2], p[4], p[5], 1.5); local tx, ty = ext(p[k - 2], p[k - 1], p[k - 5], p[k - 4], 1.5)
    local ax, ay, az, bx, by, bz = fx, fy, p[3], tx, ty, p[k]; if not up then ax, ay, az, bx, by, bz = tx, ty, p[k], fx, fy, p[3] end
    local way = Mh.Path(i, ax, ay, bx, by, { az = az, bz = bz })
    if way and #way > 0 then way[#way].z = way[#way].z or bz; n = n + 1; zz = az; M.now = M.now + 30; local hit, bad
      for _, a in ipairs(ST.Ahead({ i = i, x = ax, y = ay }, way)) do if a.s == s then if a.up == up then hit = true else bad = true end elseif a.up ~= up and a.s.g == s.g and #way < 3 then bad = true end end
      if bad then wrong = wrong + 1 end
      if hit then ok = ok + 1; local mx, my = (p[1] + p[4]) / 2, (p[2] + p[5]) / 2; zz = (p[3] + p[6]) / 2; way = Mh.Path(i, mx, my, bx, by, { az = zz, bz = bz }) or {}; local f, u = ST.Now({ i = i, x = mx, y = my }, way); if f and u == up then now = now + 1 elseif f and u ~= up and f == s then nowbad = nowbad + 1 end
      else miss[#miss + 1] = ("%d %.0f %.0f %.0f L%.1f r%.1f #%d"):format(i, p[1], p[2], p[3], s.L, s.rise, #way); local t = "" for _, q in ipairs(way) do t = t .. (" (%.1f %.1f %.1f)"):format(q.x, q.y, q.z or -999) end; miss[#miss] = miss[#miss] .. " w" .. s.w .. (" foot %.1f %.1f %.1f top %.1f %.1f %.1f start %.1f %.1f %.1f"):format(p[1], p[2], p[3], p[k-2], p[k-1], p[k], ax, ay, az) .. " way" .. t end end
  end end end
print("ways", n, "found", ok, "wrong direction", wrong, "missed", #miss, "on it said", now, "wrong", nowbad); for k = 1, #miss, math.max(1, #miss // 12) do print("  ", miss[k]) end
