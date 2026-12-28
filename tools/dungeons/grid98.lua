FACES = true; SC = { 1000, 640 }
local M, G, X = dofile("/home/claude/ea_work/test/au/scene.lua")
if not X then M, G, X = _G.M, _G.G, _G.X end
X.inst, X.name = 2998, "Excavation Site: Wetlands"
if not EverArrow then M.load("/home/claude/ea_work/addon", "EverArrow"); M.fire("ADDON_LOADED", "EverArrow"); M.fire("PLAYER_LOGIN"); M.fire("PLAYER_ENTERING_WORLD"); M.run(4) end
local E = EverArrow; X.inside = true; E.Data.PlayerPos = function() return nil end; M.fire("PLAYER_ENTERING_WORLD"); M.run(3)
local Mh=E.Mesh
local Me=E.Mesh; local f=io.open("/tmp/grid98.txt","w")
for x=-4200,-3500,2 do for y=-2520,-1460,2 do for _,h in ipairs(Me.FloorsAt(2998,x,y) or {}) do if h>100 and h<260 then f:write(x," ",y," ",("%.1f"):format(h),"\n") end end end end f:close()
