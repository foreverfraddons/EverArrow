-- EverArrow: keys for what the bar's buttons do (audit 2026-12-26). None is set; the game's Options > Keybindings > AddOns has them, a
-- controller's buttons work there too - with one the bar's own buttons, shown while the mouse is on it, are hard to reach.
-- And "Wrong way?": what the way was made of, kept and put into a bug report.
local I = EverArrow
local L, D = I.L, I.Data
local TK, G = I.Track, I.Guide
local K = {}
I.Keys = K

local DO = {
  skip = function()
    local _, route, idx = G:Describe()
    if route and (idx < #route.steps) then G:Next(true) else I:Print(L["No step to skip."]) end
  end,
  redo = function()
    if G:Active() then G:Replan(true)
    elseif TK:Current() then I.Nav:Forget(); I.Providers.Relead()
    else I:Print(L["Nothing is being led to."]) end
  end,
  stop = function()
    if TK:Current() then I:StopLeading()
    elseif I:Resume() > 0 then I:Print(L["Leading again."])
    else I:Print(L["Nothing was stopped."]) end
  end,
  next = function() if not I.Points.Next() then I:Print(L["No other waypoint in the list."]) end end,
  points = function() I.Points.Toggle() end,
}
local function press(what)
  if not (I.ready and DO[what]) then return end
  local ok, err = pcall(DO[what])
  if not ok then I:Debug(err) end
end
_G.EverArrow_Key = press
function K.Names()
  for cmd, text in pairs({ SKIP = "Skip this step", REDO = "Work the way out again", STOP = "Stop leading / lead again", NEXT = "Next of my waypoints", POINTS = "My waypoints" }) do
    _G["BINDING_NAME_EVERARROW_" .. cmd] = L[text]
  end
end
K.Names()

-- ------------------------------------------------------------------ "Wrong way?"
local function spot(p) return p and ("%d:%.0f,%.0f%s"):format(p.i or -1, p.x or 0, p.y or 0, p.z and (",%.0f"):format(p.z) or "") or "?" end
function K.Wrong()
  local aim, here = TK:Current(), D:PlayerPos()
  if not (aim and here) then I:Print(L["Nothing is being led to."]) return end
  local t = I:GetTarget() or {}
  local _, route, idx = G:Describe()
  local r = { at = time and time() or 0, v = I.version, rev = I.REV, from = spot(here), to = spot(t.pt), aim = spot(aim.pt), title = tostring(t.title or aim.label or "?"), source = t.source, key = t.key,
    zone = D:ZoneName(here), steps = {}, way = {} }
  for k, s in ipairs(route and route.steps or {}) do r.steps[k] = (k == idx and "> " or "") .. tostring(s.type) .. " " .. spot(s.to) end
  local ok, way = pcall(TK.Path, TK, here)
  for k, p in ipairs(ok and type(way) == "table" and way or {}) do if k > 40 then break end; r.way[k] = ("%.0f,%.0f"):format(p.x or 0, p.y or 0) end
  r.pending = ok and type(way) == "table" and way.pending or nil
  I.db.wrong = type(I.db.wrong) == "table" and I.db.wrong or {}
  local l = I.db.wrong
  l[#l + 1] = r
  while #l > 20 do table.remove(l, 1) end
  -- (the title holds what's needed to look at it; the same with every step goes along as the text where the reporter takes one)
  local title = ("Wrong way: %s > %s, %s"):format(r.from, r.to, r.title):sub(1, 118)
  local text = ("%s\nfrom %s to %s (%s)\nsteps: %s\nway: %s"):format(r.title, r.from, r.to, tostring(r.zone), #r.steps > 0 and table.concat(r.steps, " | ") or "straight there", table.concat(r.way, " "))
  local B = rawget(_G, "ForeverDBBugReport")
  if type(B) == "table" and type(B.Open) == "function" and pcall(B.Open, B, "EverArrow", title, text) then
    I:Print(L["Say what's wrong with this way in the report: where it should go."])
  else
    I:Print(L["Noted. Reporting it needs ForeverDB's collector, which isn't loaded."])
  end
  return r
end
I:Command("wrong", "this way is wrong: note it and open a bug report", function() K.Wrong() end)
