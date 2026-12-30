-- EverArrow: your own waypoints (audit 2026-12-26, user: "1 2 3 ... 15 suggestions, build and push"). Several at a time: /way (when no other
-- addon has it, else /eway), a pasted list, a window with all of them. The one added last leads; when you get there the nearest of the others
-- does. Kept for each character.
local I = EverArrow
local T, D, L = I.T, I.Data, I.L
local TK = I.Track
local W = {}
I.Points = W

local SOURCE, MAX = "way", 200
local function list()
  local c = I.char
  if not c then return {} end
  if type(c.points) ~= "table" then c.points = {} end
  return c.points
end
W.List = list
local current                                  -- the one led to

-- ------------------------------------------------------------------ zone names
local names
local function norm(s) return (tostring(s or ""):lower():gsub("[%s%p]", "")) end
local function buildNames()
  names = {}
  local function add(id)
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if not ok or type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return end
    local k = norm(info.name)
    -- (the zone wins over a dungeon or a floor of the same name)
    if k ~= "" and (not names[k] or info.mapType == 3 and names[k].t ~= 3) then names[k] = { id = id, t = info.mapType } end
  end
  if not (C_Map and C_Map.GetMapChildrenInfo and C_Map.GetMapInfo) then return end
  for _, root in ipairs({ 946, 947, 1414, 1415 }) do
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
    for _, k in ipairs(ok and type(kids) == "table" and kids or {}) do add(k.mapID) end
    add(root)
  end
end
function W.MapByName(s)
  if not names then buildNames() end
  local k = norm(s)
  if k == "" then return nil end
  if names[k] then return names[k].id end
  -- (the start of a name does too: the shortest that fits)
  local best, id
  for n, e in pairs(names) do if n:sub(1, #k) == k and (not best or #n < #best or #n == #best and n < best) then best, id = n, e.id end end
  return id
end

-- "/way [zone or #map] x y [name]" -> { map, x, y, title } | nil, why
function W.Parse(line)
  -- ("45,2 61,0": the comma as many languages write it)
  line = tostring(line or ""):gsub("(%d+),(%d+)%s+(%d+),(%d+)", "%1.%2 %3.%4")
  line = line:gsub("^%s*/%a+%s+", ""):gsub("(%d),%s*(%d)", function(a, b) return a .. " " .. b end):gsub(",", " ")
  local w = {}
  for s in line:gmatch("%S+") do w[#w + 1] = s end
  local at
  for k = 1, #w - 1 do if tonumber(w[k]) and tonumber(w[k + 1]) then at = k break end end
  if not at then return nil, L["Like this: /way 45.2 61.0 Some place (a zone's name or #map number may come first)"] end
  local x, y = tonumber(w[at]), tonumber(w[at + 1])
  if x < 0 or x > 100 or y < 0 or y > 100 then return nil, L["The two numbers go from 0 to 100."] end
  local zone, name = table.concat(w, " ", 1, at - 1), table.concat(w, " ", at + 2)
  local map
  if zone:match("^#%d+$") then map = tonumber(zone:sub(2))
  elseif zone ~= "" then
    map = W.MapByName(zone)
    if not map then return nil, L("No zone called \"%s\".", zone) end
  else
    local open = WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    map = open or C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  end
  if type(map) ~= "number" or I.Secret(map) then return nil, L["No map here: name the zone first."] end
  return { map = map, x = x / 100, y = y / 100, title = name ~= "" and name or nil }
end

-- ------------------------------------------------------------------ the list
local seq = 0
local function mapName(id)
  local ok, info = pcall(function() return C_Map.GetMapInfo(id) end)
  return ok and type(info) == "table" and type(info.name) == "string" and info.name or ""
end
local function far(p)
  local here = D:PlayerPos()
  local i, x, y = D:WorldPos(p.map, p.x, p.y)
  if not (here and i and i == here.i) then return nil end
  return D.Dist(here, { i = i, x = x, y = y })
end
W.Far = far
local win
local page                       -- (the list in the settings window)
local function changed() for _, w in pairs({ win or false, page or false }) do if w and w:IsVisible() then w.draw() end end end
local function lead(p, quiet, auto)
  current = p
  p.id = p.id or (function() seq = seq + 1; return (time and time() or 0) .. "." .. seq end)()
  local ok, why = I:SetTarget({ source = SOURCE, map = p.map, x = p.x, y = p.y, title = p.title, spot = p.id, priority = 90, quiet = quiet, auto = auto })
  if I.char then I.char.pointOn = ok and p.id or nil end
  if not ok then current = nil end
  changed()
  return ok, why
end
W.Lead = lead
-- the nearest one left (on this continent; else the first of the list)
function W.Nearest(but)
  local best, bd
  for _, p in ipairs(list()) do
    if p ~= but then
      local d = far(p) or 1e8
      if not bd or d < bd then best, bd = p, d end
    end
  end
  return best
end
local function drop(p)
  local l = list()
  for k = #l, 1, -1 do if l[k] == p then table.remove(l, k) end end
end
function W.Remove(p)
  drop(p)
  if current == p then
    local t = I:TargetOf(SOURCE)
    current = nil
    if I.char then I.char.pointOn = nil end
    -- (you had stopped it: nothing starts by itself)
    local n = not (t and t.done and t.doneWhy == "you") and W.Nearest()
    if n then lead(n, true, true) else I:ClearTarget(SOURCE, true) end
  end
  changed()
end
function W.Clear()
  if I.char then I.char.points, I.char.pointOn = {}, nil end
  current = nil
  I:ClearTarget(SOURCE, true)
  changed()
end
-- the one led to is left out: on to the nearest of the others (it stays in the list)
function W.Next()
  local n = W.Nearest(current)
  if n then
    if current then drop(current); table.insert(list(), current) end
    lead(n)
  end
  return n ~= nil
end
function W.Add(p)
  local l = list()
  -- (the same spot twice: once)
  for _, q in ipairs(l) do if q.map == p.map and math.abs(q.x - p.x) < 0.0005 and math.abs(q.y - p.y) < 0.0005 then q.title = p.title or q.title; return q end end
  if #l >= MAX then return nil, L("The list is full (%d waypoints).", MAX) end
  if not D:Load() or not D:WorldPos(p.map, p.x, p.y) then return nil, L["That map has no places EverArrow can lead to."] end
  local q = { map = p.map, x = p.x, y = p.y, title = p.title or ("%s %.1f, %.1f"):format(mapName(p.map), p.x * 100, p.y * 100) }
  l[#l + 1] = q
  return q
end
function W.Way(line)
  local p, why = W.Parse(line)
  local q
  if p then q, why = W.Add(p) end
  if not q then I:Print(why) return false end
  local ok, w2 = lead(q)
  if not ok then drop(q); I:Print(L("Can't lead there: %s", tostring(w2))) end
  return ok
end
-- several lines at once: all in the list, the nearest first
function W.Many(text)
  local n, bad, first = 0, 0, nil
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    if line:match("%S") then
      local p = W.Parse(line)
      local q = p and W.Add(p)
      if q then n = n + 1; first = first or q else bad = bad + 1 end
    end
  end
  if n == 0 then I:Print(L["No waypoints in that."]) return 0 end
  I:Print(L("Waypoints added: %d, the nearest first.", n) .. (bad > 0 and " " .. L("Lines not understood: %d.", bad) or ""))
  local best = W.Nearest()
  if best then lead(best) end
  return n
end

I:On("IN_READY", function()
  I:RegisterCallback("ARRIVED", function(t)
    if t.source ~= SOURCE or not current then return end
    local was = current
    drop(was)
    current = nil
    if I.char then I.char.pointOn = nil end
    changed()
    -- (after EverArrow is done with its own stop; a new one asked for meanwhile wins)
    I.After(0, function()
      if current then return end
      local n = W.Nearest()
      if n then lead(n, nil, true) else I:ClearTarget(SOURCE, true) end
    end)
  end)
  I:RegisterCallback("STOPPED", function(t, why)
    if t.source == SOURCE and why == "you" and I.char then I.char.pointOn = nil; changed() end
  end)
  I:RegisterCallback("TARGET_CHANGED", function(t) if t and t.source == SOURCE and current and I.char then I.char.pointOn = current.id end end)
  -- (led to one when you logged out: on with it)
  for _, p in ipairs(list()) do if p.id and p.id == I.char.pointOn then lead(p, true, true) break end end
end)

-- ------------------------------------------------------------------ the window
local RH = 24
-- (win: the window of its own or the settings window's page; ROWS lines, w wide, from top down)
local function fillList(win, ROWS, w, top)
  win.at = 0
  win.rows = {}
  local C = T.c
  for k = 1, ROWS do
    local r = CreateFrame("Button", nil, win)
    r:SetSize(w, RH - 2)
    r:SetPoint("TOPLEFT", 14, -top - (k - 1) * RH)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08)
    r.name = T.Text(r, 12, T.c.text); r.name:SetPoint("LEFT", 6, 0); r.name:SetWidth(w - 114); r.name:SetWordWrap(false); r.name:SetJustifyH("LEFT")
    r.dist = T.Text(r, 11, T.c.dim); r.dist:SetPoint("RIGHT", -28, 0)
    r.x = CreateFrame("Button", nil, r); r.x:SetSize(20, 20); r.x:SetPoint("RIGHT", -2, 0)
    r.x.t = T.Text(r.x, 14, T.c.dim); r.x.t:SetPoint("CENTER"); r.x.t:SetText("x")
    r.x:SetScript("OnClick", function() if r.p then W.Remove(r.p) end end)
    r:SetScript("OnClick", function() if r.p then lead(r.p) end end)
    win.rows[k] = r
  end
  win.none = T.Text(win, 12, T.c.dim); win.none:SetPoint("TOPLEFT", 20, -top - 8); win.none:SetWidth(w - 12); win.none:SetWordWrap(true); win.none:SetJustifyH("LEFT")
  win.none:SetText(L("No waypoints yet. Type %s 45.2 61.0 Some place, or paste a list.", W.cmd or "/eway"))
  local paste = T.Button(win, L["Paste a list"], 130, 24, true)
  paste:SetPoint("BOTTOMLEFT", 14, 12)
  paste:SetScript("OnClick", function() W.Paste() end)
  local clear = T.Button(win, L["Clear all"], 110, 24, true)
  clear:SetPoint("BOTTOMRIGHT", -14, 12)
  clear:SetScript("OnClick", function() W.Clear() end)
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(_, d) win.at = math.max(0, math.min(math.max(0, #list() - ROWS), win.at - d)); win.draw() end)
  function win.draw()
    local l = list()
    win.at = math.max(0, math.min(math.max(0, #l - ROWS), win.at))
    win.none:SetShown(#l == 0)
    local t = I:GetTarget()
    for k, r in ipairs(win.rows) do
      local p = l[win.at + k]
      r.p = p
      r:SetShown(p ~= nil)
      if p then
        local on = p == current and t and t.source == SOURCE
        r.name:SetText(p.title or "?")
        r.name:SetTextColor(T.rgba(on and C.gold or C.text))
        local d = far(p)
        r.dist:SetText(d and I.Yards(d) or mapName(p.map))
      end
    end
  end
  win.acc = 0
  win:SetScript("OnUpdate", function(s, el) s.acc = s.acc + el; if s.acc > 0.5 then s.acc = 0; s.draw() end end)
end
local function build()
  win = T.Window("EverArrowPoints", 380, 60 + 10 * RH + 44, L["My waypoints"])
  fillList(win, 10, 352, 40)
  win:Hide()
end
function W.Page(host, rows, w) page = host; T.InWindow(fillList, host, rows, w, 12) end
function W.Toggle()
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show(); win.draw() end
end
local paste
function W.Paste()
  if not paste then
    paste = T.Window("EverArrowPointsPaste", 420, 300, L["Paste a list of waypoints"])
    paste:SetFrameStrata("FULLSCREEN_DIALOG")        -- (over the settings window)
    local note = T.Text(paste, 11, T.c.dim); note:SetPoint("TOPLEFT", 14, -36); note:SetWidth(390); note:SetWordWrap(true); note:SetJustifyH("LEFT")
    note:SetText(L["One on each line, as for TomTom: /way Durotar 45.2 61.0 Some place"])
    local sf = CreateFrame("ScrollFrame", nil, paste, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 14, -56); sf:SetPoint("BOTTOMRIGHT", -34, 48)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetFont(T.FONT, 12, ""); eb:SetWidth(360)
    eb:SetScript("OnEscapePressed", function() paste:Hide() end)
    sf:SetScrollChild(eb)
    -- (a click anywhere in the box writes in it, not only on its first line)
    sf:EnableMouse(true); sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
    paste.eb = eb
    local go = T.Button(paste, L["Add these"], 120, 24, true)
    go:SetPoint("BOTTOMRIGHT", -14, 12)
    go:SetScript("OnClick", function() if W.Many(eb:GetText()) > 0 then paste:Hide() end end)
  end
  paste.eb:SetText("")
  paste:Show()
  paste.eb:SetFocus()
end

-- ------------------------------------------------------------------ the commands
function W.Command(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local word = msg:lower()
  if word == "" or word == "list" then W.Toggle()
  elseif word == "paste" then W.Paste()
  elseif word == "clear" or word == "reset" or word == "reset all" then W.Clear(); I:Print(L["Your waypoints are cleared."])
  elseif word == "next" then if not W.Next() then I:Print(L["No other waypoint in the list."]) end
  elseif word == "help" then
    I:Print(L("%s 45.2 61.0 Some place - lead there. A zone's name or #map number may come first.", W.cmd))
    I:Print(L("%s list, next, paste, clear - your waypoints.", W.cmd))
  else W.Way(msg) end
end
I:Command("way", "your waypoints: /everarrow way [zone] 45.2 61.0 [name], or list, next, paste, clear", function(rest) W.Command(rest) end)
SLASH_EVERARROWWAY1 = "/eway"
SlashCmdList.EVERARROWWAY = W.Command
W.cmd = "/eway"
-- (/way too, unless another addon - TomTom, Questicus - has it. Looked at once everybody is loaded)
I:On("IN_READY", function()
  for name in pairs(SlashCmdList) do
    if type(name) == "string" and name ~= "EVERARROWWAY" then
      for k = 1, 9 do
        local s = rawget(_G, "SLASH_" .. name .. k)
        if type(s) ~= "string" then break end
        if s:lower() == "/way" then return end
      end
    end
  end
  SLASH_EVERARROWWAY2 = "/way"
  W.cmd = "/way"
end)
