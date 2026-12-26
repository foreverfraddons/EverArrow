-- EverArrow: other guide addons' current step, read straight from them (audit 2026-12-26). RestedXP: Objectives.lua; Questie and everything
-- that hands waypoints to TomTom: Providers.lua's stand-in. Only what each one shows on its own arrow is read, nothing of theirs is changed:
-- its own arrow stays, as with RestedXP. Written from their published names, tried on made-up tables only - each reader checks every value.
local I = EverArrow
local D = I.Data
local R = {}
I.Guides = R

local function tab(v) return type(v) == "table" and not I.Secret(v) and v or nil end
local function num(v) return type(v) == "number" and not I.Secret(v) and v == v and v or nil end
local function str(v)
  if type(v) ~= "string" or I.Secret(v) then return nil end
  v = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  return v ~= "" and v or nil
end
local function short(s) return s and #s > 90 and (s:sub(1, 87) .. "...") or s end
-- each -> { map, x, y (0-100), title } of the step its arrow shows, or nil
R.READ = {
  Guidelime = function()
    local af = tab(rawget(_G, "GuidelimeArrow"))
    if not (af and af.IsShown and af:IsShown()) then return nil end
    local e = tab(af.element)
    if not e or e.completed == true then return nil end
    local at = tab(e.attached)
    return { map = num(e.mapID), x = num(e.x), y = num(e.y), title = str(at and at.title) or str(e.title) or str(tab(e.step) and e.step.text) }
  end,
  OpenXP = function()
    local o = tab(rawget(_G, "OpenXP"))
    local api = o and tab(o.API)
    if not (api and type(api.GetStep) == "function") then return nil end
    local ok, s = pcall(api.GetStep)
    s = ok and tab(s)
    return s and { map = num(s.map), x = num(s.x), y = num(s.y), title = str(s.title) } or nil
  end,
  Dugi = function()
    local v = tab(rawget(_G, "DugisGuideViewer"))
    local a = v and tab(v.DugisArrow)
    local l = a and tab(a.waypoints)
    if type(v and v.GuideOn) == "function" then local ok, on = pcall(v.GuideOn, v); if ok and not on then return nil end end
    -- (its list starts with legs of its own way there: the step itself is the one with a place in the guide)
    for _, w in ipairs(l or {}) do
      if tab(w) and w.isCorpseWaypoint ~= true and w.isRouteWaypoint ~= true then return { map = num(w.map), x = num(w.x), y = num(w.y), title = str(w.desc) } end
    end
  end,
  Zygor = function()
    local z = tab(rawget(_G, "ZygorGuidesViewer")) or tab(rawget(_G, "ZGV"))
    local p = z and tab(z.Pointer)
    local af = p and tab(p.ArrowFrame)
    local w = af and tab(af.waypoint)
    if not w then return nil end
    local x, y = num(w.x), num(w.y)
    -- (0-1 there)
    if x and y and x <= 1 and y <= 1 then x, y = x * 100, y * 100 end
    return { map = num(w.m) or num(w.map), x = x, y = y, title = str(w.title) }
  end,
}
local ORDER = { "Guidelime", "OpenXP", "Dugi", "Zygor" }
local last = {}
local function drop(name) if last[name] then last[name] = nil; I:ClearTarget(name) end end
function R.Look()
  if not (I.ready and I.db) or I.OnTaxi() then return end
  for _, name in ipairs(ORDER) do
    local s
    -- (Questicus' Pause: nothing leads until you ask for something - Providers.lua, I:Wait)
    if I.db.follow ~= false and I.db.guides ~= false and not I:Waiting() then
      local ok, r = pcall(R.READ[name])
      s = ok and r or nil
    end
    if I:Waiting() and I.Providers.StoppedByYou(name) then
      -- (it stays stopped, also after Go on)
    elseif not (s and s.map and s.x and s.y and s.x >= 0 and s.x <= 100 and s.y >= 0 and s.y <= 100) then drop(name)
    else
      local sig = ("%d:%.2f:%.2f:%s"):format(s.map, s.x, s.y, tostring(s.title))
      if last[name] ~= sig then
        -- (the same priority as RestedXP: a guide of ours, your own pin or waypoint come first)
        if D:Load() and I:SetTarget({ source = name, map = s.map, x = s.x / 100, y = s.y / 100, title = short(s.title) or (name .. " step"), stay = true, quiet = last[name] ~= nil, priority = 45, spot = sig }) then
          last[name] = sig
        else drop(name) end
      end
    end
  end
end
-- (which are there is looked at each time: a guide may load later)
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function()
    if rawget(_G, "GuidelimeArrow") or rawget(_G, "OpenXP") or rawget(_G, "DugisGuideViewer") or rawget(_G, "ZygorGuidesViewer") or rawget(_G, "ZGV") or next(last) then R.Look() end
  end) end
end)
