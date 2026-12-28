FACES = true; SC = { 1000, 640 }
local M, G, X = dofile("/home/claude/ea_work/test/au/scene.lua")
if not X then M, G, X = _G.M, _G.G, _G.X end
X.inst, X.name = 2998, "Excavation Site: Wetlands"
if not EverArrow then M.load("/home/claude/ea_work/addon", "EverArrow"); M.fire("ADDON_LOADED", "EverArrow"); M.fire("PLAYER_LOGIN"); M.fire("PLAYER_ENTERING_WORLD"); M.run(4) end
local E = EverArrow; X.inside = true; E.Data.PlayerPos = function() return nil end; M.fire("PLAYER_ENTERING_WORLD"); M.run(3)
local Mh=E.Mesh
print("has",Mh.Has(2998)); 
local pts={{-3704,-2371,"portal"},{-3815,-2115,"marsh"},{-3870,-1860,"thicket"},{-3885,-1600,"dig"},{-4015,-1880,"guardian"},{-3979,-1510,"hut s"},{-4033,-1450,"hut2"},{-3740,-2440,"dwarf camp"},{-3630,-1790,"mine E"}}
for _,p in ipairs(pts) do local o={} for _,c in ipairs(Mh.Candidates(2998,p[1],p[2],nil,4,true) or {}) do local h,i=Mh.HeightAt(c[2],c[3],p[1],p[2]); if h then o[#o+1]=("%.0f"):format(h) end end
 local a,l=Mh.Path(2998,-3704,-2371,p[1],p[2],{az=171}); print(p[3],table.concat(o," "),"walk",l and math.floor(l)) end

local from,to=tonumber(arg[1]),tonumber(arg[2]); local f=io.open("/tmp/reach_"..from..".txt","w"); local k=0
for l in io.lines("/tmp/cells98.txt") do k=k+1; if k>=from and k<to then local x,y,a=l:match("(%S+) (%S+) (%S+)"); x,y=tonumber(x),tonumber(y); local best,z
 for _,d in ipairs{{0,0},{-10,-10},{10,10},{-10,10},{10,-10}} do if not best then for _,c in ipairs(Mh.Candidates(2998,x+d[1],y+d[2],nil,1,true) or {}) do local h,i=Mh.HeightAt(c[2],c[3],x+d[1],y+d[2]); if i and h and not best then local _,len=Mh.Path(2998,x+d[1],y+d[2],-3704,-2371,{az=h,bz=171}); if len then best=len; z=h end end end end end
 f:write(("%s %s %s %s %s\n"):format(x,y,a,best and math.floor(best) or "-",z and ("%.0f"):format(z) or "-")); f:flush(); collectgarbage() end end f:close()
