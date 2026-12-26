-- EverArrow: the arrow, the step card and the heads up in one (user 2026-12-26: "Lets build one and two as serious options, both replace what
-- we currently have and lets see what 4 is like or if it would even work well"; from the designs of that day).
--   "bar"     one bar: arrow, what to do, how far, the objectives, the trip along its bottom edge
--   "dial"    a round dial: the arrow in a ring that fills as you get closer (or with each kill), the words under it
--   "feet"    a try-out: a ring on the ground round your character with the arrow on it
--   "classic" the three windows as before (Track.lua's arrow, Guide.lua's card, HeadsUp.lua)
-- What to say comes from Track.lua (TK.st: what the arrow does now), Guide.lua (the trip) and I:TargetInfo() (the objectives).
local I = EverArrow
local T, D = I.T, I.Data
local TK, G, TR = I.Track, I.Guide, I.Travel
local P = {}
I.Panel = P

P.STYLES = { { id = "bar", label = "One bar" }, { id = "dial", label = "Dial" }, { id = "feet", label = "Around your feet" }, { id = "classic", label = "Separate windows" } }
local KNOWN = {}
for _, s in ipairs(P.STYLES) do KNOWN[s.id] = true end

function P.Cfg()
  local c = I.db.panel
  if type(c) ~= "table" then c = {}; I.db.panel = c end
  -- (who had turned the arrow off keeps the windows as they were)
  if not KNOWN[c.style] then c.style = (I.db.arrow and I.db.arrow.shown == false) and "classic" or "bar" end
  for _, k in ipairs({ "at", "scale" }) do if type(c[k]) ~= "table" then c[k] = {} end end
  if type(c.feet) ~= "table" then c.feet = {} end
  for k, v in pairs({ size = 2, up = 2, tilt = 20 }) do if type(c.feet[k]) ~= "number" then c.feet[k] = v end end
  return c
end
function P.Style() return I.db and P.Cfg().style or "classic" end
function P.On() return I.db ~= nil and P.Style() ~= "classic" end

-- ------------------------------------------------------------------ colours: the design's own, or the theme picked in the settings
local DESIGN = { bg = { 0.075, 0.071, 0.063, 0.92 }, tile = { 0.165, 0.149, 0.122, 1 }, line = { 0, 0, 0, 1 }, title = { 1, 0.925, 0.47 },
  text = { 0.94, 0.92, 0.88 }, dim = { 0.81, 0.776, 0.72 }, accent = { 0.878, 0.659, 0.498 }, track = { 0.23, 0.21, 0.185, 1 }, done = { 0.54, 0.5, 0.43, 1 } }
local KIND = { green = { 0.373, 0.878, 0.478 }, yellow = { 1, 0.925, 0.47 }, blue = { 0.56, 0.827, 1 }, red = { 1, 0.56, 0.44 } }
local function col(k)
  local look = I.db.look or {}
  local c = DESIGN[k]
  if look.theme and look.theme ~= "classic" then
    c = k == "bg" and T.c.bg or k == "tile" and T.c.bg2 or k == "title" and T.c.gold or k == "text" and T.c.text or k == "dim" and T.c.dim or k == "accent" and T.c.accent or c
  end
  if k == "bg" then return c[1], c[2], c[3], 0.92 * (tonumber(look.alpha) or 1) end
  if k == "line" then
    if look.border == "none" then return 0, 0, 0, 0 end
    if look.border == "gold" then return T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.9 end
    if look.border == "bright" then return T.c.text[1], T.c.text[2], T.c.text[3], 0.85 end
  end
  return c[1], c[2], c[3], (k == "tile" or k == "track" or k == "done" or k == "line") and (c[4] or 1) or 1
end

-- ------------------------------------------------------------------ what to say
local function clock(s) s = math.max(0, math.floor((s or 0) + 0.5)); return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t%s*", "")) end
local function trim(t) return (tostring(t or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
-- "  - Scarlet Zealot slain: 1/3" -> { name, have, need }; a line without a count is a tip
function P.Objective(line)
  local s = trim(plain(line)):gsub("^%-%s*", "")
  local a, h, n, b = s:gsub("(%d),(%d%d%d)", "%1%2"):match("^(.-):?%s*(%d+)%s*/%s*(%d+)(.*)$")
  if h then
    a, b = trim(a), trim(b)
    local name = a ~= "" and a or b
    if name == "" then name = "Done" end
    return { name = (name:gsub("%s+slain$", "")), have = tonumber(h), need = tonumber(n), done = tonumber(h) >= tonumber(n) }
  end
  return nil, s
end
local function dropArrow(t) return (tostring(t or ""):gsub(" or follow the arrow$", "")) end
local function near(st) return st.d and st.d <= 25 end
local from = { key = nil, d = nil }          -- (how far it was when this stretch began: what the bar and the ring fill by)
local function part(st, aim)
  if not (st.d and st.d == st.d) then return 0 end
  if from.key ~= aim then from.key, from.d = aim, st.d end
  if st.d > (from.d or 0) then from.d = st.d end
  if not from.d or from.d <= 0 then return 1 end
  return math.max(0, math.min(1, 1 - st.d / from.d))
end
function P.State()
  local st, aim = TK.st, TK:Current()
  if not (st and st.k and aim) then return nil end
  local info = I.TargetInfo and I:TargetInfo()
  local _, route, idx = G:Describe()
  local steps = route and route.steps
  local s = steps and steps[idx]
  local nx = steps and steps[idx + 1]
  local last = not s or s.final
  local o = { k = st.k, st = st, n = steps and #steps or 1, i = idx or 1, p = 0, lines = {}, objs = {}, tips = {}, color = KIND.green }
  local function say(t) t = trim(t); if t ~= "" and #o.lines < 2 then o.lines[#o.lines + 1] = t end end
  o.title = (last or st.k == "fly") and (aim.label or "") or dropArrow(s.text)
  if last and info and (info.kind == "turnin" or info.kind == "accept") then o.color = KIND.yellow end
  o.skip = s ~= nil and idx < #steps
  o.redo = s ~= nil
  local ship
  if st.k == "go" or st.k == "here" or st.k == "wait" then
    o.p = st.k == "here" and 1 or part(st, aim)
    if st.d and st.k ~= "here" then
      -- (a patrol: "45 yd" and what about it on the next line)
      local far, rest = tostring(st.far or ""):match("^([^\n]*)\n?(.*)$")
      o.big = st.far and far or I.Yards(st.d)
      if st.far and #far > 12 then o.big, rest = I.Yards(st.d), st.far:gsub("\n", " ") end
      if st.far then say(rest) end
      if not st.far and st.d > 0 then o.small = "about " .. clock(st.d * 1.25 / TR.Speed()) end
    end
    if st.k == "go" then o.arrow = true elseif st.k == "here" then o.icon = "pn_here" else o.icon = "pn_way"; say("Finding the way...") end
    if st.k == "here" and st.how then say(st.how) end
    if st.exit then say("Exit the lift") end
    if st.hint then say(st.hint) elseif st.updown then say(st.updown) end
    if st.fnote then say(st.fnote) end
  elseif st.k == "skull" then
    o.icon, o.color, o.title = "pn_skull", KIND.red, st.name or "Your quest's creature"
    say(st.near and "Right here" or "In view: go for the skull")
  elseif st.k == "seen" then
    o.icon, o.color, o.title = "pn_skull", KIND.red, st.name or o.title
    say("In sight")
  elseif st.k == "lift" then
    o.icon, o.color, o.title = "lift", KIND.blue, st.down and "On the lift, going down" or "On the lift, going up"
    if st.waiting then say("Waiting for it to leave") end
  elseif st.k == "words" then
    -- (in a dungeon: the way in words)
    o.icon, o.words = "pn_way", st.text
  elseif st.k == "far" then
    o.icon = "pn_way"
    if not (s and s.type == "hearth") then say(st.text) end
  end
  if st.k == "fly" or (s and s.type == "fly") then
    o.color = KIND.blue
    if st.k == "fly" then
      o.icon, o.arrow = "pn_wing", nil
      local f = G.Flight and G.Flight()
      if f and f.name then o.title = "In flight to " .. (f.name:match("^(.-),") or f.name) end
      if f and f.start then
        local el = GetTime() - f.start
        if f.secs and f.secs > 0 then
          local left = f.secs - el
          o.p = math.max(0, math.min(1, el / f.secs))
          if left > 0 then o.big, o.small = (f.exact and "" or "~") .. clock(left), "till you land" else o.big = "Landing" end
        else
          o.big, o.small = clock(el), "in the air"
        end
      else
        o.big = "In flight"
      end
    elseif st.k == "here" then
      o.icon = "pn_wing"; say(s.sub)
    end
  elseif (s and s.type == "ride") or st.k == "aboard" then
    o.color = KIND.blue
    ship = s and s.ship
    if st.k == "aboard" then ship = ship or (steps and idx > 1 and steps[idx - 1].ship) or nil end
    if st.k == "aboard" or st.k == "here" or (st.k == "go" and near(st) and not s.portal) then
      o.arrow = nil
      o.icon = tostring(s and s.text or ""):lower():find("zeppelin", 1, true) and "pn_ship" or "pn_boat"
      o.big, o.small, o.p = nil, nil, 0
      local SH = I.Ships
      if st.k == "aboard" then
        o.icon = tostring(G.shipKind or (s and s.text) or ""):lower():find("zeppelin", 1, true) and "pn_ship" or o.icon
        local ms, sure = st.left, st.sure
        local a = ship and SH and SH.At(ship.id, ship.to)
        if a then ms, sure = a.comes, a.sure end
        if ms then o.big, o.small = (sure and "" or "~") .. clock(ms / 1000), "till it docks" end
        if s and s.type ~= "ride" then o.title = "On board" end
        o.lines = {}; say("On board")
      else
        local a = ship and SH and SH.At(ship.id, ship.from)
        if a and a.here and a.leaves then o.big, o.small = (a.sure and "" or "~") .. clock(a.leaves / 1000), "till it leaves"
        elseif a and a.comes then o.big, o.small = (a.sure and "" or "~") .. clock(a.comes / 1000), "till it lands"; if o.icon == "pn_boat" then o.small = "till it docks" end end
        o.lines = {}
        say(a and a.here and "It's here: get on" or not a and (G.shipText or "Wait here") or "")
        say(s.sub)
      end
    else
      say(G.shipText); if #o.lines == 0 then say(s and s.sub) end
    end
  elseif s and s.type == "hearth" then
    o.hearth, o.icon, o.arrow, o.color = true, "pn_stone", nil, KIND.blue
    o.big, o.small, o.p, o.lines, o.skip, o.redo, o.spell = nil, nil, 0, {}, true, nil, s.spell
    say(s.spell and "Cast it with the button" or nx and ("Then: " .. trim(nx.text)) or "")
  elseif s and s.ship and st.k ~= "words" then
    say(G.shipText)
  end
  if last and info then
    local all, more = { 0, 0 }, 0
    for _, l in ipairs(info.objectives or {}) do
      local b, tip = P.Objective(l)
      -- (the game's own objectives without a count - "Scout the tower": done or not; its colour said so, which is gone here)
      if not b and tip and tip ~= "" and info.from == "quest" then
        local fin = l:find("|cff7fdc5a", 1, true) ~= nil
        b = { name = tip, have = fin and 1 or 0, need = 1, done = fin }
      end
      if b then
        all[1], all[2] = all[1] + math.min(b.have, b.need), all[2] + b.need
        o.objs[#o.objs + 1] = b
      elseif tip and tip ~= "" and tip ~= info.text and tip ~= o.title and #o.tips < 2 then o.tips[#o.tips + 1] = tip end
    end
    if #o.objs > 0 then
      local h, n = all[1], all[2]               -- (all of them, not only the six that fit)
      if #o.objs > 6 then
        -- (six fit: the ones still to do first)
        local list = {}
        for _, want in ipairs({ false, true }) do for _, b in ipairs(o.objs) do if (b.done == true) == want then list[#list + 1] = b end end end
        more = #list - 6
        o.objs = {}
        for k = 1, 6 do o.objs[k] = list[k] end
        o.tips[#o.tips + 1] = ("and %d more"):format(more)
      end
      o.have, o.need = h, n
      if n > 0 and (st.k == "skull" or st.k == "go" or st.k == "seen") then o.done = h / n end
    end
    if #o.lines == 0 and info.text and plain(info.text) ~= o.title and st.k ~= "words" then
      -- (not the objectives once more as a sentence)
      local t, twice = plain(info.text), false
      for _, b in ipairs(o.objs) do if t:lower():find(b.name:lower(), 1, true) then twice = true end end
      if not twice then say(t) end
    end
  end
  if #o.lines == 0 and nx and st.k ~= "words" then say("Then: " .. dropArrow(trim(nx.text))) end
  if I.db.showZ and I.Nav and I.Nav.ZTrend then
    local z, src, tr = I.Nav.ZTrend(D:PlayerPos())
    o.tips[#o.tips + 1] = z and ("height %.1f - %s, %s"):format(z, src, tr or "level") or "height not known"
  end
  o.line = o.words or table.concat(o.lines, "\n")
  return o
end

-- ------------------------------------------------------------------ building blocks
local SKIP_TIP = "Done already, or you'd rather do it another way: on to the next step."
local function text(f, size, key, just, outline)
  local fs = f:CreateFontString(nil, "OVERLAY")
  fs:SetFont(T.FONT, size, outline and "OUTLINE" or "")
  fs:SetJustifyH(just or "LEFT")
  fs:SetShadowColor(0, 0, 0, 0.9); fs:SetShadowOffset(1, -1)
  fs.key = key
  if key then fs:SetTextColor(col(key)) end
  P.tinted[#P.tinted + 1] = fs
  return fs
end
P.tinted = {}
local function fill(f, key, layer, sub)
  local t = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
  t:SetTexture("Interface\\Buttons\\WHITE8x8")
  t.key = key
  if key then t:SetVertexColor(col(key)) end
  P.tinted[#P.tinted + 1] = t
  return t
end
local function edges(f)
  for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = fill(f, "line", "BORDER", 7)
    t:SetPoint(p[1]); t:SetPoint(p[2])
    if p[3] then t:SetHeight(1) else t:SetWidth(1) end
  end
end
local function put(fs, v) v = v or ""; if fs.now ~= v then fs.now = v; fs:SetText(v) end end
local function button(f, label, w, h, main)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(w, h)
  b.bg = fill(b, main and "accent" or "track")
  b.bg:SetAllPoints()
  edges(b)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.14)
  b.label = text(b, main and 13 or 12, "text", "CENTER")
  if main then b.label.key = nil; b.label:SetTextColor(0.09, 0.07, 0.05); b.label:SetShadowColor(0, 0, 0, 0) end
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetScript("OnEnter", function(s)
    if not s.tip then return end
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM"); GameTooltip:SetText(s.tip, 1, 1, 1, 1, true); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
-- the arrow or a sign in its place
local function pointer(f, size)
  local w = {}
  w.tex = f:CreateTexture(nil, "ARTWORK", nil, 2); w.tex:SetSize(size, size)
  w.sign = f:CreateTexture(nil, "ARTWORK", nil, 2); w.sign:SetSize(size * 0.82, size * 0.82)
  w.size = size
  w.at = function(...) w.tex:ClearAllPoints(); w.tex:SetPoint(...); w.sign:ClearAllPoints(); w.sign:SetPoint(...) end
  return w
end
local function showPointer(w, o)
  local st = o.st
  w.tex:SetShown(o.arrow and true or false)
  w.sign:SetShown(not o.arrow and o.icon ~= nil)
  if o.arrow then
    -- (the 3D pictures leave room round the arrow for its turns)
    local z = w.size * (st.d3 and 1.4 or 0.86)
    if w.z ~= z then w.z = z; w.tex:SetSize(z, z) end
    TK.Point(w.tex, st.rel or 0, st.pitch or 0, st.d3)
    w.tex:SetVertexColor(st.r or 0.3, st.g or 1, st.b or 0.45)
  elseif o.icon then
    local art = I.MEDIA .. o.icon
    if w.art ~= art then w.art = art; w.sign:SetTexture(art) end
    w.sign:SetVertexColor(o.color[1], o.color[2], o.color[3])
  end
end
-- the hearthstone's two buttons. The first is only its picture: Guide.lua lays the game's own (secure) button over it, out of a fight
local function hearthButtons(f)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(214, 34)
  h.use = button(h, "Hearthstone", 116, 34, true)
  h.use:SetPoint("LEFT")
  h.use.tip = "Use your Hearthstone (after the fight, if you're in one)."
  h.no = button(h, "Without it", 90, 34)
  h.no:SetPoint("LEFT", h.use, "RIGHT", 8, 0)
  h.no.tip = G.NOHS_TIP
  h.no:SetScript("OnClick", function() G:Next(true) end)
  h:Hide()
  return h
end
-- shown while you point at it: skip, another way, stop
local function controls(f)
  local c = CreateFrame("Frame", nil, f)
  c:SetSize(238, 26)
  c.skip = button(c, "Skip step", 78, 26); c.skip.tip = SKIP_TIP
  c.skip:SetScript("OnClick", function() G:Next(true) end)
  c.redo = button(c, "New way", 78, 26); c.redo.tip = "Work the way out again from where you are now."
  c.redo:SetScript("OnClick", function() G:Replan(true) end)
  c.stop = button(c, "Stop", 66, 26); c.stop.tip = "Stop leading here."
  c.stop:SetScript("OnClick", function() TK:Stop("you") end)
  c.set = function(o, center)
    local list, w = {}, 0
    for _, e in ipairs({ { c.skip, o.skip and not o.hearth, 78 }, { c.redo, o.redo and not o.hearth, 78 }, { c.stop, true, 66 } }) do
      e[1]:SetShown(e[2] and true or false)
      if e[2] then list[#list + 1] = e; w = w + e[3] + (#list > 1 and 6 or 0) end
    end
    local x = center and (238 - w) / 2 or 0
    for _, e in ipairs(list) do e[1]:ClearAllPoints(); e[1]:SetPoint("LEFT", c, "LEFT", x, 0); x = x + e[3] + 6 end
  end
  c:Hide()
  return c
end
local function saveSpot(f, style)
  f:StopMovingOrSizing()
  local left, top = f:GetLeft(), f:GetTop()
  if left and top then P.Cfg().at[style] = { "TOPLEFT", left, top - (UIParent:GetHeight() or 900) / (P.Cfg().scale[style] or 1) }
    -- (the game leaves it on whatever point it finds nearest: from the bottom or the middle it would grow the other way)
    T.Place(f, P.Cfg().at[style]) end
  if G.PlaceHearth then G.PlaceHearth() end
end
local function tooltip(s)
  local aim, info = TK:Current(), I.TargetInfo and I:TargetInfo()
  GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
  GameTooltip:AddLine("EverArrow", T.c.teal[1], T.c.teal[2], T.c.teal[3])
  if aim then GameTooltip:AddLine(aim.label or "", 1, 1, 1) end
  if info then
    if info.step then GameTooltip:AddLine(("%s step %d"):format(info.from or "", info.step), T.c.gold[1], T.c.gold[2], T.c.gold[3]) end
    for _, q in ipairs(info.quests or {}) do GameTooltip:AddLine(q, 1, 0.82, 0) end
    for _, l in ipairs(info.objectives or {}) do GameTooltip:AddLine("  " .. trim(l), 0.85, 0.85, 0.85, true) end
  end
  GameTooltip:AddLine("Drag to move. Right-click: settings. Shift + right-click: stop leading.", 0.7, 0.7, 0.7, true)
  GameTooltip:Show()
end
local function handle(b, root, style)
  b:EnableMouse(true)
  b:RegisterForClicks("RightButtonUp")
  if style ~= "feet" then
    root:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if not P.Cfg().locked then root.moving = true; root:StartMoving() end end)
    b:SetScript("OnDragStop", function() if root.moving then root.moving = nil; saveSpot(root, style) end end)
  end
  b:SetScript("OnClick", function()
    if IsShiftKeyDown and IsShiftKeyDown() then TK:Stop("you") elseif I.Menu and I.Menu.Open then I.Menu:Open() end
  end)
  b:SetScript("OnEnter", tooltip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
-- pointed at (and a moment after): its buttons show
local function hovered(f, spots)
  local now = GetTime()
  for _, s in ipairs(spots) do if s:IsShown() and s.IsMouseOver and s:IsMouseOver() then f.over = now end end
  return f.over ~= nil and now - f.over < 0.8 and not P.preview
end

-- ------------------------------------------------------------------ 1. one bar
local BW, HEAD = 560, 64
local bar
local function buildBar()
  local f = CreateFrame("Button", "EverArrowPanelBar", UIParent)
  bar = f
  f:SetSize(BW, HEAD + 6); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
  f.bg = fill(f, "bg"); f.bg:SetAllPoints()
  edges(f)
  handle(f, f, "bar")
  f.tile = fill(f, "tile", "BACKGROUND", 1); f.tile:SetPoint("TOPLEFT", 1, -1); f.tile:SetWidth(HEAD)
  f.ptr = pointer(f, 52); f.ptr.at("CENTER", f.tile, "CENTER", 0, 0)
  f.title = text(f, 16, "title"); f.title:SetWordWrap(false)
  f.line = text(f, 12, "text"); f.line:SetWordWrap(true)
  f.big = text(f, 21, "text", "RIGHT"); f.big:SetPoint("TOPRIGHT", -14, -11)
  f.small = text(f, 11, "dim", "RIGHT"); f.small:SetPoint("TOPRIGHT", f.big, "BOTTOMRIGHT", 0, -3)
  f.hs = hearthButtons(f); f.hs:SetPoint("TOPRIGHT", -12, -16)
  f.ctl = controls(f)
  f.then_ = text(f, 12, "dim"); f.then_:SetWordWrap(false)
  f.cells, f.tips, f.seg = {}, {}, {}
  f.ctlLine = fill(f, "line", "BORDER", 6); f.ctlLine:SetHeight(1)
  f:Hide()
  return f
end
local function cell(k)
  local c = bar.cells[k]
  if not c then
    c = CreateFrame("Frame", nil, bar)
    c:SetHeight(26)
    c.top = fill(c, "line", "BORDER", 6); c.top:SetPoint("TOPLEFT"); c.top:SetPoint("TOPRIGHT"); c.top:SetHeight(1)
    c.left = fill(c, "line", "BORDER", 6); c.left:SetPoint("TOPLEFT"); c.left:SetPoint("BOTTOMLEFT"); c.left:SetWidth(1)
    c.n = text(c, 12, nil, "RIGHT"); c.n:SetPoint("RIGHT", -11, 0)
    c.name = text(c, 12, nil); c.name:SetPoint("LEFT", 11, 0); c.name:SetPoint("RIGHT", c.n, "LEFT", -6, 0); c.name:SetWordWrap(false)
    bar.cells[k] = c
  end
  return c
end
local function drawBar(o)
  local f = bar or buildBar()
  showPointer(f.ptr, o)
  put(f.title, o.title); put(f.line, o.line); put(f.big, o.big); put(f.small, o.small)
  f.hs:SetShown(o.hearth and true or false)
  put(f.hs.use.label, o.spell and "Cast it" or "Hearthstone")
  local right = o.hearth and 228 or math.max(o.big and f.big:GetStringWidth() or 0, o.small and f.small:GetStringWidth() or 0)
  local over = not o.hearth and hovered(f, { f })
  if o.hearth and hovered(f, { f }) then over = true end
  -- (what decides where things go: only laid out again when it changes)
  local sig = table.concat({ o.title, o.line, math.ceil(right / 12), #o.objs, table.concat(o.tips, "\2"), o.n, over and 1 or 0, o.skip and 1 or 0, o.redo and 1 or 0, o.hearth and 1 or 0 }, "\1")
  if sig ~= f.sig then
    f.sig = sig
    local w = BW - HEAD - 14 - 14 - (right > 0 and right + 14 or 0)
    f.title:SetWidth(w); f.line:SetWidth(w)
    local lh = o.line ~= "" and (f.line:GetStringHeight() or 13) or 0
    local head = math.max(HEAD, 11 + 19 + 4 + lh + 11)
    f.tile:SetHeight(head)
    local y = o.line == "" and -(head - 19) / 2 or lh < 18 and -14 or -11
    f.title:ClearAllPoints(); f.title:SetPoint("TOPLEFT", HEAD + 15, y)
    f.line:ClearAllPoints(); f.line:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    local h = head + 1
    -- the objectives, three to a row
    for k = 1, math.max(#o.objs, #f.cells) do
      local b = o.objs[k]
      if b then
        local c = cell(k)
        local row, at = math.floor((k - 1) / 3), (k - 1) % 3
        local n = math.min(3, #o.objs - row * 3)
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", 1 + at * (BW - 2) / n, -(h + row * 26)); c:SetWidth((BW - 2) / n)
        c.left:SetShown(at > 0)
        c:Show()
      elseif f.cells[k] then f.cells[k]:Hide() end
    end
    h = h + math.ceil(#o.objs / 3) * 26
    for k = 1, math.max(#o.tips, #f.tips) do
      local t = f.tips[k]
      if o.tips[k] then
        if not t then t = text(f, 12, "dim"); t:SetWordWrap(true); f.tips[k] = t end
        put(t, o.tips[k]); t:SetWidth(BW - HEAD - 30); t:ClearAllPoints(); t:SetPoint("TOPLEFT", HEAD + 15, -(h + (#o.objs > 0 and 5 or 0)))
        h = h + (t:GetStringHeight() or 13) + 6 + (#o.objs > 0 and k == 1 and 5 or 0); t:Show()
      elseif t then t:Hide() end
    end
    -- the trip: a stretch for each step
    local n = math.min(8, o.n)
    f.segs = n
    for k = 1, math.max(n, #f.seg) do
      local s = f.seg[k]
      if k <= n then
        if not s then
          s = { bg = fill(f, "track", "ARTWORK", 1), fg = f:CreateTexture(nil, "ARTWORK", nil, 2) }
          s.fg:SetTexture("Interface\\Buttons\\WHITE8x8"); s.fg:SetPoint("TOPLEFT", s.bg, "TOPLEFT"); s.fg:SetHeight(5)
          f.seg[k] = s
        end
        s.w = (BW - 8 - (n - 1) * 3) / n
        s.bg:ClearAllPoints(); s.bg:SetSize(s.w, 5); s.bg:SetPoint("TOPLEFT", 4 + (k - 1) * (s.w + 3), -(h + 2)); s.bg:Show()
      elseif s then s.bg:Hide(); s.fg:Hide() end
    end
    h = h + 10
    f.ctl:SetShown(over); f.ctlLine:SetShown(over); f.then_:SetShown(over)
    if over then
      f.ctl.set(o)
      f.ctlLine:ClearAllPoints(); f.ctlLine:SetPoint("TOPLEFT", 1, -h); f.ctlLine:SetPoint("RIGHT", f, "RIGHT", -1, 0)
      f.ctl:ClearAllPoints(); f.ctl:SetPoint("TOPLEFT", 12, -(h + 6))
      h = h + 38
    end
    f:SetHeight(h)
    f.hearthSig = nil
  end
  for k, b in ipairs(o.objs) do
    local c = cell(k)
    put(c.name, b.name); put(c.n, b.have .. "/" .. b.need)
    if b.done then c.name:SetTextColor(col("done")); c.n:SetTextColor(KIND.green[1], KIND.green[2], KIND.green[3])
    else c.name:SetTextColor(col("text")); c.n:SetTextColor(col("title")) end
  end
  -- (more steps than fit: the last stretch stands for the rest)
  local at = math.min(f.segs or 1, o.i)
  for k = 1, f.segs or 0 do
    local s = f.seg[k]
    local p = k < at and 1 or k == at and (o.done or o.p) or 0
    s.fg:SetShown(p > 0.004)
    s.fg:SetWidth(math.max(1, s.w * p))
    if k < at then s.fg:SetVertexColor(col("done")) else s.fg:SetVertexColor(o.color[1], o.color[2], o.color[3], 1) end
  end
  return f
end

-- ------------------------------------------------------------------ 2. the dial
local DW, DS, SEGS = 330, 128, 72
local dial
local function buildDial()
  local f = CreateFrame("Frame", "EverArrowPanelDial", UIParent)
  dial = f
  f:SetSize(DW, DS); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
  local b = CreateFrame("Button", nil, f)
  f.face = b
  b:SetSize(DS, DS); b:SetPoint("TOP")
  handle(b, f, "dial")
  b.rim = b:CreateTexture(nil, "BACKGROUND", nil, 0); b.rim:SetTexture(I.MEDIA .. "disc"); b.rim:SetAllPoints(); b.rim:SetVertexColor(0, 0, 0, 0.9)
  b.disc = b:CreateTexture(nil, "BACKGROUND", nil, 1); b.disc:SetTexture(I.MEDIA .. "disc"); b.disc:SetPoint("CENTER"); b.disc:SetSize(DS - 4, DS - 4)
  b.disc.key = "bg"; P.tinted[#P.tinted + 1] = b.disc
  b.seg = {}
  for k = 1, SEGS do
    local t = b:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetTexture(I.MEDIA .. "pn_seg"); t:SetAllPoints()
    t:SetRotation(-math.rad((k - 0.5) * 360 / SEGS))
    b.seg[k] = t
  end
  f.ptr = pointer(b, 50); f.ptr.at("CENTER", b, "CENTER", 0, 11)
  f.big = text(b, 16, "text", "CENTER"); f.big:SetPoint("CENTER", b, "CENTER", 0, -28)
  f.title = text(f, 16, "title", "CENTER", true); f.title:SetWidth(DW); f.title:SetWordWrap(true); f.title:SetPoint("TOP", b, "BOTTOM", 0, -7)
  f.line = text(f, 12, "text", "CENTER", true); f.line:SetWidth(DW); f.line:SetWordWrap(true)
  f.obj = text(f, 12, "text", "CENTER", true); f.obj:SetWidth(DW + 60); f.obj:SetWordWrap(true)
  f.hs = hearthButtons(f)
  f.ctl = controls(f)
  f:Hide()
  return f
end
local function hex(r, g, b) return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)) end
local function objText(o, sep)
  local t = {}
  for _, b in ipairs(o.objs) do
    t[#t + 1] = b.done and (hex(col("done")) .. b.name .. "|r " .. hex(KIND.green[1], KIND.green[2], KIND.green[3]) .. b.have .. "/" .. b.need .. "|r")
      or (b.name .. " " .. hex(col("title")) .. b.have .. "/" .. b.need .. "|r")
  end
  local s = table.concat(t, sep)
  for _, l in ipairs(o.tips) do s = s .. (s ~= "" and "\n" or "") .. l end
  return s
end
local function drawDial(o)
  local f = dial or buildDial()
  showPointer(f.ptr, o)
  put(f.big, o.hearth and "Ready" or o.big or (o.k == "here" and "Here") or "")
  put(f.title, o.title)
  local line = o.line
  if o.small and not o.words and (o.k == "fly" or o.k == "aboard" or o.small:find("^till")) then line = o.small:gsub("^%l", string.upper) .. (line ~= "" and ("\n" .. line) or "") end
  put(f.line, line)
  local objs = objText(o, "     ")
  put(f.obj, objs)
  f.hs:SetShown(o.hearth and true or false)
  put(f.hs.use.label, o.spell and "Cast it" or "Hearthstone")
  local over = hovered(f, { f.face, f.ctl })
  local sig = table.concat({ o.title, line, objs, over and 1 or 0, o.skip and 1 or 0, o.redo and 1 or 0, o.hearth and 1 or 0 }, "\1")
  if sig ~= f.sig then
    f.sig = sig
    local y = DS + 7 + (f.title:GetStringHeight() or 19) + 4
    f.line:ClearAllPoints(); f.line:SetPoint("TOP", f, "TOP", 0, -y); f.line:SetShown(line ~= "")
    if line ~= "" then y = y + (f.line:GetStringHeight() or 13) + 5 end
    f.obj:ClearAllPoints(); f.obj:SetPoint("TOP", f, "TOP", 0, -y); f.obj:SetShown(objs ~= "")
    if objs ~= "" then y = y + (f.obj:GetStringHeight() or 13) + 5 end
    if o.hearth then f.hs:ClearAllPoints(); f.hs:SetPoint("TOP", f, "TOP", 0, -(y + 3)); y = y + 42 end
    f.ctl:SetShown(over)
    if over then f.ctl.set(o, true); f.ctl:ClearAllPoints(); f.ctl:SetPoint("TOP", f, "TOP", 0, -(y + 3)); y = y + 34 end
    f:SetHeight(y)
    f.hearthSig = nil
  end
  -- the ring: by distance, or one piece for each kill / item
  local n = o.need and o.need <= 24 and o.need or nil
  local lit = n and o.have / n or o.done or o.p
  local rs = table.concat({ n or 0, math.floor(lit * SEGS + 0.5), o.color[1], o.color[2] }, " ")
  if rs ~= f.ring then
    f.ring = rs
    local tr, tg, tb = col("track")
    for k, t in ipairs(f.face.seg) do
      local on, gap
      if n and n > 1 then
        local a, b = math.floor((k - 1) * n / SEGS), math.floor((k - 2) * n / SEGS)
        gap = a ~= b
        on = a < o.have
      else on = (k - 0.5) / SEGS <= lit end
      t:SetShown(not gap)
      if on then t:SetVertexColor(o.color[1], o.color[2], o.color[3], 1) else t:SetVertexColor(tr, tg, tb, 1) end
    end
  end
  return f
end

-- ------------------------------------------------------------------ 4. around your feet (a try-out)
-- An addon isn't told where your character stands on the screen, nor how the camera is tilted: worked out from the camera's distance
-- (GetCameraZoom) and its angle of view, with your height and the tilt as sliders. Which way the camera looks is taken from the game's own
-- marker while that is on the screen (its place there against the way to it), else the camera is taken to be behind you.
local feet
local function cvar(n)
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  local ok, v = pcall(f or function() end, n)
  return ok and not I.Secret(v) and tonumber(v) or nil
end
-- the lens: how many UI units one unit sideways is, one unit away (the game's angle of view is for the diagonal)
function P.Lens()
  local w, h = UIParent:GetWidth() or 1365, UIParent:GetHeight() or 768
  local fov = cvar("cameraFov") or 90
  if fov < 30 or fov > 120 then fov = 90 end
  local v = math.rad(fov) / math.sqrt(1 + (w / h) ^ 2)
  return (h / 2) / math.tan(v / 2), w, h
end
-- -> middle of the ring under the screen's middle, half its width, half its height; nil in first person
function P.Ground()
  local c = P.Cfg().feet
  local zoom = GetCameraZoom and GetCameraZoom()
  if type(zoom) ~= "number" or I.Secret(zoom) or zoom ~= zoom then zoom = 12 end
  if zoom < 2 then return nil end
  local f, _, h = P.Lens()
  local a = math.rad(c.tilt)
  local rx = math.max(50, math.min(h * 0.42, c.size / zoom * f))
  local y = math.min(h * 0.42, c.up * math.cos(a) / zoom * f)
  return y, rx, math.max(12, rx * math.sin(a))
end
local yaw, yawAt = 0, nil
local function wrap(a) return ((a + math.pi) % (2 * math.pi)) - math.pi end
-- how far the camera is turned from the way you face (radians, left positive)
function P.CameraTurn()
  local now = GetTime()
  local want
  local st, at = TK.st, I.Waypoint and I.Waypoint.At and I.Waypoint:At()
  local here = D:PlayerPos()
  local face = GetPlayerFacing and GetPlayerFacing()
  if at and here and here.i == at.i and type(face) == "number" and not I.Secret(face) and C_Navigation and C_Navigation.GetFrame then
    local dx, dy = at.x - here.x, at.y - here.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 40 then
      local ok, x = pcall(function()
        local nav = C_Navigation.GetFrame()
        if not nav or (nav.IsForbidden and nav:IsForbidden()) or (C_Navigation.WasClampedToScreen and C_Navigation.WasClampedToScreen()) then return nil end
        local cx = nav:GetCenter()
        if type(cx) ~= "number" or I.Secret(cx) then return nil end
        return cx * nav:GetEffectiveScale() / UIParent:GetEffectiveScale()
      end)
      if ok and x then
        local f, w = P.Lens()
        local side = math.atan((x - w / 2) / f * math.cos(math.rad(P.Cfg().feet.tilt)))        -- (right of the middle: positive)
        want = wrap((math.atan2 or math.atan)(dy, dx) + side - face)
      end
    end
  end
  local dt = yawAt and math.min(0.5, now - yawAt) or 0.5
  yawAt = now
  if not want then
    -- (not on the screen: as it was, until you walk - the camera swings back behind you then)
    local ok, sp = pcall(GetUnitSpeed or function() end, "player")
    want = (ok and type(sp) == "number" and not I.Secret(sp) and sp > 0) and 0 or yaw
  end
  yaw = wrap(yaw + wrap(want - yaw) * math.min(1, dt * 8))
  return yaw
end
local function buildFeet()
  local f = CreateFrame("Frame", "EverArrowPanelFeet", UIParent)
  feet = f
  f:SetSize(10, 10); f:SetPoint("CENTER"); f:SetFrameStrata("BACKGROUND")
  f.ring = f:CreateTexture(nil, "ARTWORK", nil, 1); f.ring:SetTexture(I.MEDIA .. "pn_ground")
  f.tip = f:CreateTexture(nil, "ARTWORK", nil, 3)
  f.r = CreateFrame("Button", nil, f); f.r:SetSize(290, 34); f.r:SetFrameStrata("MEDIUM")
  -- (it stands beside your character, where you click on the world: only its buttons take the mouse)
  f.r:EnableMouse(false)
  f.icon = f.r:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(28, 28)
  f.big = text(f.r, 22, "text", "LEFT", true)
  f.small = text(f.r, 12, "dim", "LEFT", true); f.small:SetPoint("BOTTOMLEFT", f.big, "BOTTOMRIGHT", 8, 2)
  f.title = text(f.r, 15, "title", "LEFT", true); f.title:SetWidth(290); f.title:SetWordWrap(true)
  f.line = text(f.r, 12, "text", "LEFT", true); f.line:SetWidth(290); f.line:SetWordWrap(true)
  f.obj = text(f, 12, "text", "RIGHT", true); f.obj:SetWidth(260); f.obj:SetWordWrap(true)
  f.hs = hearthButtons(f.r)
  f.ctl = controls(f.r)
  f:Hide()
  return f
end
-- the arrow laid flat on the ground: its picture's corners moved to where they'd be (the game's own vertex offsets)
local function layFlat(tex, a, flat, size)
  local s, c, h = math.sin(a), math.cos(a), size / 2
  local ux, uy, rx, ry = -s * h, c * h * flat, c * h, s * h * flat
  if not tex.SetVertexOffset then return false end
  tex:SetVertexOffset(1, ux - rx + h, uy - ry - h)
  tex:SetVertexOffset(2, -ux - rx + h, -uy - ry + h)
  tex:SetVertexOffset(3, ux + rx - h, uy + ry - h)
  tex:SetVertexOffset(4, -ux + rx - h, -uy + ry + h)
  return true
end
local function drawFeet(o)
  local f = feet or buildFeet()
  local y, rx, ry = P.Ground()
  local st = o.st
  local r, g, b = o.color[1], o.color[2], o.color[3]
  if o.arrow and st.r then r, g, b = st.r, st.g, st.b end
  f.ring:SetShown(y ~= nil)
  -- (first person: no ground under you to draw on - the words stay)
  local cy = -(y or 190)
  rx, ry = rx or 150, ry or 50
  if y then
    f.ring:ClearAllPoints(); f.ring:SetPoint("CENTER", f, "CENTER", 0, cy); f.ring:SetSize(rx * 2, ry * 2)
    f.ring:SetVertexColor(r, g, b, 0.75)
  end
  local on = o.arrow and y ~= nil
  f.tip:SetShown(on and true or false)
  if on then
    local a = (st.rel or 0) - (P.preview and 0 or P.CameraTurn())
    local size = math.max(44, rx * 0.62)
    local flat = math.max(0.3, ry / rx)
    f.tip:ClearAllPoints(); f.tip:SetSize(size, size)
    f.tip:SetPoint("CENTER", f, "CENTER", -math.sin(a) * rx * 1.28, cy + math.cos(a) * ry * 1.28)
    if f.tip.SetVertexOffset then
      TK.Point(f.tip, 0, 0, false)
      layFlat(f.tip, a, flat, size)
    else TK.Point(f.tip, a, 0, false) end
    f.tip:SetVertexColor(r, g, b)
  end
  f.icon:SetShown(o.icon ~= nil and not o.arrow)
  if o.icon and not o.arrow then f.icon:SetTexture(I.MEDIA .. o.icon); f.icon:SetVertexColor(r, g, b) end
  put(f.big, o.big); put(f.small, o.small); put(f.title, o.title); put(f.line, o.line)
  local left = objText(o, "\n")
  put(f.obj, left)
  f.hs:SetShown(o.hearth and true or false)
  put(f.hs.use.label, o.spell and "Cast it" or "Hearthstone")
  local over = hovered(f, { f.r, f.ctl })
  local x, top = math.floor(rx * 1.12 + 24), math.floor(cy + 44)
  local sig = table.concat({ o.title, o.line, left, x, top, o.big and 1 or 0, f.icon:IsShown() and 1 or 0, over and 1 or 0, o.skip and 1 or 0, o.redo and 1 or 0, o.hearth and 1 or 0 }, "\1")
  if sig ~= f.sig then
    f.sig = sig
    f.r:ClearAllPoints(); f.r:SetPoint("TOPLEFT", f, "CENTER", x, top)
    f.icon:ClearAllPoints(); f.icon:SetPoint("TOPLEFT", 0, 0)
    f.big:ClearAllPoints(); f.big:SetPoint("TOPLEFT", f.icon:IsShown() and 36 or 0, -2)
    local h = (o.big or f.icon:IsShown()) and 30 or 0
    f.title:ClearAllPoints(); f.title:SetPoint("TOPLEFT", 0, -h); h = h + (f.title:GetStringHeight() or 18) + 3
    f.line:ClearAllPoints(); f.line:SetPoint("TOPLEFT", 0, -h); if o.line ~= "" then h = h + (f.line:GetStringHeight() or 13) + 5 end
    if o.hearth then f.hs:ClearAllPoints(); f.hs:SetPoint("TOPLEFT", 0, -h); h = h + 40 end
    f.ctl:SetShown(over)
    if over then f.ctl.set(o); f.ctl:ClearAllPoints(); f.ctl:SetPoint("TOPLEFT", 0, -h) end
    f.obj:ClearAllPoints(); f.obj:SetPoint("TOPRIGHT", f, "CENTER", -x, top - 4)
    f.hearthSig = nil
  end
  return f
end

-- ------------------------------------------------------------------ all of them
local DRAW = { bar = drawBar, dial = drawDial, feet = drawFeet }
local function frames() return { bar = bar, dial = dial, feet = feet } end
-- the colours again (a theme, the transparency)
function P.Paint()
  for _, e in ipairs(P.tinted) do
    if e.key then
      if e:GetObjectType() == "FontString" then e:SetTextColor(col(e.key))
      else e:SetVertexColor(col(e.key)) end
    end
  end
  if dial then dial.ring = nil end
end
function P.Frame(style)
  style = style or P.Style()
  if style == "bar" then return bar or buildBar() elseif style == "dial" then return dial or buildDial() elseif style == "feet" then return feet or buildFeet() end
end
local DEFAULT = { bar = { 0, -14 }, dial = { 0, -14 } }
function P:Apply()
  P.Paint()
  local c = P.Cfg()
  for k, f in pairs(frames()) do
    if k ~= "feet" then
      f:SetScale(c.scale[k] or 1)
      if not P.preview then T.Place(f, c.at[k], "TOP", DEFAULT[k][1], DEFAULT[k][2]) end
    end
    f.sig = nil
  end
end
local built = {}
local function draw(o)
  local style = P.Style()
  for k, f in pairs(frames()) do if k ~= style and f:IsShown() then f:Hide() end end
  if not DRAW[style] then return end
  if not built[style] then built[style] = true; P.Frame(style); P:Apply() end
  local f = DRAW[style](o)
  f:Show()
  -- the hearthstone's own button follows its picture (Guide.lua; not in a fight)
  local spot = o.hearth and P.HearthSpot()
  local hs = spot and table.concat({ math.floor((spot:GetLeft() or 0) * 2), math.floor((spot:GetTop() or 0) * 2), spot:GetEffectiveScale() or 1 }, " ") or ""
  if hs ~= f.hearthSig and not f.moving and not P.preview then
    f.hearthSig = hs
    if G.PlaceHearth then G.PlaceHearth() end
  end
end
-- after every arrow update (Track.lua)
function P:Sync()
  if P.preview then return end
  if not P.On() then return P:Hide() end
  local ok, o = pcall(P.State)
  if not ok then I:Debug(o) return end
  if not o then return P:Hide() end
  P.flash = nil
  local ok2, err = pcall(draw, o)
  if not ok2 then I:Debug(err) end
end
function P:Hide()
  if P.preview then return end
  local was
  for _, f in pairs(frames()) do if f:IsShown() then f:Hide(); was = true; f.hearthSig = nil end end
  if was and G.PlaceHearth then G.PlaceHearth() end
end
-- (Guide.lua: where the hearthstone's button goes)
function P.HearthSpot()
  local f = frames()[P.Style()]
  if f and f:IsShown() and f.hs:IsShown() then return f.hs.use end
end
-- there: said for three seconds
function P:Arrived(name)
  if not P.On() or P.preview then return end
  local mine = {}
  P.flash = mine
  local ok, err = pcall(draw, { k = "here", st = {}, n = 1, i = 1, p = 1, lines = {}, objs = {}, tips = {}, color = KIND.green, icon = "pn_here", title = "You're there", line = name or "" })
  if not ok then I:Debug(err) end
  I.After(3, function() if P.flash == mine and not TK:Current() then P.flash = nil; P:Hide() end end)
end

-- ------------------------------------------------------------------ the layout mode and the settings
local EXAMPLE = { k = "go", st = { rel = 0.6, pitch = 0, r = 0.373, g = 0.878, b = 0.478 }, arrow = true, n = 3, i = 2, p = 0.4, lines = {}, tips = {}, color = KIND.green,
  title = "Example: go to the zeppelin tower", line = "Arrives in 1:40", big = "128 yd", small = "about 0:23", skip = true, redo = true,
  objs = { { name = "First objective", have = 1, need = 3 }, { name = "Second one", have = 2, need = 2, done = true } }, have = 3, need = 5 }
function P:Preview(on)
  if on and P.On() then
    P.preview = nil
    EXAMPLE.st.d3 = TK.Use3D()
    P.Frame(); P:Apply(); draw(EXAMPLE)
    P.preview = true
    for _, f in pairs(frames()) do local m = f.face or f; m:EnableMouse(false) end
  elseif P.preview then
    P.preview = nil
    for _, f in pairs(frames()) do local m = f.face or f; m:EnableMouse(f ~= feet) end
    P:Hide()
    if P.On() then P:Apply() end
    if TK.UpdateArrow then pcall(TK.UpdateArrow) end
  end
end
function P.Size()
  local f = P.On() and P.Style() ~= "feet" and P.Frame()
  if not f then return 200, 60 end
  return f:GetWidth() or BW, f:GetHeight() or HEAD
end
-- another of the four
function P.SetStyle(id)
  if not KNOWN[id] then return false end
  local L = I.Layout
  local function set()
    P:Hide()
    P.Cfg().style = id
    P.flash = nil
  end
  if L and L.Active and L:Active() and L.Restyle then L:Restyle(set) else
    set()
    P:Apply()
    if I.Guide.ApplyShown then I.Guide:ApplyShown() end
    if I.HeadsUp then I.HeadsUp:Refresh() end
    if TK.ArrowShown then TK.ArrowShown() end
  end
  return true
end
I:Command("look", "how the way is shown: bar, dial, feet (a try-out) or windows (the three separate ones)", function(rest)
  rest = trim(rest):lower()
  if rest == "windows" or rest == "old" then rest = "classic" elseif rest == "ground" then rest = "feet" end
  if rest == "" then
    -- (on its own: the next one)
    local at = 1
    for k, s in ipairs(P.STYLES) do if s.id == P.Style() then at = k end end
    rest = P.STYLES[at % #P.STYLES + 1].id
  end
  if not P.SetStyle(rest) then I:Print("/everarrow look bar, dial, feet or windows") return end
  for _, s in ipairs(P.STYLES) do if s.id == rest then I:Print("Shown as: " .. s.label .. ".") end end
end)
