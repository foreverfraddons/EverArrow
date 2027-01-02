-- EverArrow: the arrow, the step card and the heads up in one (user 2026-12-26: "Lets build one and two as serious options, both replace what
-- we currently have and lets see what 4 is like or if it would even work well"; from the designs of that day).
--   "bar"     one bar: arrow, what to do, how far, the objectives, the trip along its bottom edge
--   "dial"    a round dial: the arrow in a ring that fills as you get closer (or with each kill), the words under it
--   "classic" the three windows as before (Track.lua's arrow, Guide.lua's card, HeadsUp.lua)
-- What to say comes from Track.lua (TK.st: what the arrow does now), Guide.lua (the trip) and I:TargetInfo() (the objectives).
local I = EverArrow
local T, D = I.T, I.Data
local TK, G, TR = I.Track, I.Guide, I.Travel
local P = {}
I.Panel = P

P.STYLES = { { id = "bar", label = "One bar" }, { id = "dial", label = "Dial" }, { id = "classic", label = "Separate windows" } }
local KNOWN = {}
for _, s in ipairs(P.STYLES) do KNOWN[s.id] = true end

local CFG_TABS = { "at", "scale" }
function P.Cfg()
  local c = I.db.panel
  if type(c) ~= "table" then c = {}; I.db.panel = c end
  -- (who had turned the arrow off keeps the windows as they were)
  if not KNOWN[c.style] then c.style = (I.db.arrow and I.db.arrow.shown == false) and "classic" or "bar" end
  for _, k in ipairs(CFG_TABS) do if type(c[k]) ~= "table" then c[k] = {} end end
  -- (a spot counts in the window's own size, and the bar's is another one than in r119)
  if c.barV ~= 2 then c.barV = 2; if not c.scale.bar then c.at.bar = nil end end
  c.feet = nil                     -- (the ring round your feet is gone: user 2026-12-26 "remove at feet option")
  return c
end
-- how large: the size you gave it, else 60 % (user 2026-12-26: "set 60% size default for all")
local SMALL = 0.6
function P.Scale(style)
  local c = P.Cfg()
  style = style or c.style
  if c.scale[style] then return c.scale[style] end
  return SMALL
end
local WIDE, FACE = { bar = 620, dial = 330 }, 128
local DEFAULT = { bar = { 0, -14 }, dial = { 0, -14 } }
-- how much of the window may leave the screen at the sides
function P.Clamp(f, style)
  local e = style == "dial" and (WIDE.dial - FACE) / 2 or 0
  if f.SetClampRectInsets then f:SetClampRectInsets(e, -e, 0, 0) end
end
-- the point that stays where it is while the size changes, from the top left corner in the window's own units: the dial's middle; the bar's top
-- edge, halfway (user 2026-12-26: "Dial resize needs to not move the dial, stay in place while resizing")
function P.Hold(style)
  style = style or P.Cfg().style
  return (WIDE[style] or 0) / 2, style == "dial" and FACE / 2 or 0
end
-- a saved spot counts in the window's own size: the same spot for another size -> { "TOPLEFT", x, y }
local function moved(style, at, s0, s1)
  local hx, hy = P.Hold(style)
  local w, h = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  local x, y
  if not at then x, y = w / 2 + DEFAULT[style][1] * s0, h + DEFAULT[style][2] * s0 - hy * s0
  elseif at[1] == "TOPLEFT" then x, y = ((at[2] or 0) + hx) * s0, h + ((at[3] or 0) - hy) * s0
  else return { at[1], (at[2] or 0) * s0 / s1, (at[3] or 0) * s0 / s1 } end
  return { "TOPLEFT", x / s1 - hx, (y - h) / s1 + hy }
end
function P.SetScale(v, style)
  local c = P.Cfg()
  style = style or c.style
  local s0 = P.Scale(style)
  if type(v) ~= "number" or v <= 0 or not WIDE[style] or math.abs(v - s0) < 0.0001 then return end
  c.at[style] = moved(style, c.at[style], s0, v)
  c.scale[style] = v
end
-- (once: who had put it somewhere without choosing a size keeps the spot, now that it's smaller)
local function shrink()
  local c = P.Cfg()
  if c.small then return end
  c.small = true
  local was = { dial = 1, bar = math.max(0.8, math.min(1.6, math.floor((UIParent:GetHeight() or 768) / 1080 * 20 + 0.5) / 20)) }
  for k, s0 in pairs(was) do if c.at[k] and not c.scale[k] then c.at[k] = moved(k, c.at[k], s0, SMALL) end end
end
function P.Style() return I.db and P.Cfg().style or "classic" end
function P.On() return I.db ~= nil and P.Style() ~= "classic" end
-- "Lock it in place" (ticket T-0046): whichever page it's set on, it locks what is on the screen - the bar or the dial; with the separate
-- windows the arrow and the step card, and the heads up has its own (what = "headsup")
local function lockOf(what) return P.On() and P.Cfg() or what == "headsup" and I.HeadsUp.Cfg() or I.db.arrow end
function P.Locked(what) return lockOf(what).locked == true end
function P.SetLocked(what, on) lockOf(what).locked = on == true end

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
function P.MoreQuests(t)
  return (tostring(t or ""):gsub(" %+(%d+)$", function(n) return " and " .. n .. (n == "1" and " more quest" or " more quests") end))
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
  local o = { k = st.k, st = st, info = info, last = last and true or false, aim = aim, next = nx and dropArrow(trim(nx.text)) or nil, n = steps and #steps or 1, i = idx or 1, p = 0, lines = {}, objs = {}, tips = {}, color = KIND.green }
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
    say(st.target and "Your target" or st.at and "You're here" or "In view: go for the skull")
  elseif st.k == "seen" then
    o.icon, o.color, o.title = "pn_skull", KIND.red, st.name or o.title
    say(st.target and "Your target" or "In sight")
  elseif st.k == "lift" then
    o.icon, o.color, o.title = "lift", KIND.blue, st.down and "On the lift, going down" or "On the lift, going up"
    if st.waiting then say("Waiting for it to leave") end
  elseif st.k == "stairs" then
    o.icon, o.color, o.title, o.p = "stairs", KIND.blue, st.down and "On the stairs, going down" or "On the stairs, going up", part(st, aim)
    if st.d then o.big, o.small = I.Yards(st.d), "about " .. clock(st.d * 1.25 / TR.Speed()) end
    say(aim.label)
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
    if st.k == "aboard" or not s.portal and (st.k == "here" or st.k == "go" and near(st)) then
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
        if a and a.about then o.big, o.small = nil, nil
        elseif a and a.here and a.leaves then o.big, o.small = (a.sure and "" or "~") .. clock(a.leaves / 1000), "till it leaves"
        elseif a and a.comes then o.big, o.small = (a.sure and "" or "~") .. clock(a.comes / 1000), "till it lands"; if o.icon == "pn_boat" then o.small = "till it docks" end end
        o.lines = {}
        say(a and a.about and "Due about now" or a and a.here and "It's here: get on" or not a and (G.shipText or "Wait here") or "")
        say(s.sub)
      end
    else
      if s and s.portal and st.k == "here" then o.lines = {}; say("Go through it") else say(G.shipText); if #o.lines == 0 then say(s and s.sub) end end
    end
  elseif s and s.type == "hearth" then
    o.hearth, o.icon, o.arrow, o.color = true, "pn_stone", nil, KIND.blue
    -- (a creature of the quest's in sight says nothing here: the stone is what's next)
    if st.k == "skull" or st.k == "seen" then o.k, o.title = "far", last and (aim.label or "") or dropArrow(s.text) end
    o.big, o.small, o.p, o.lines, o.skip, o.redo, o.spell = nil, nil, 0, {}, true, nil, s.spell
    say(s.spell and "Cast it with the button" or nx and ("Then: " .. trim(nx.text)) or "")
  elseif s and s.ship and st.k ~= "words" then
    say(G.shipText)
  end
  if last and info then
    local all, more = { 0, 0 }, 0
    -- (a guide that says itself how to get there and what to do for each quest - Questicus. At the spot, or with the creature before you, the
    -- way there is behind you)
    local told = {}
    if info.how then told[info.how] = true; if st.k ~= "here" and st.k ~= "skull" and st.k ~= "seen" then o.tips[1] = info.how end end
    for _, t in ipairs(info.todo or {}) do told[t] = true; o.tips[#o.tips + 1] = t end
    local fixed = #o.tips
    o.told = fixed
    for _, l in ipairs(info.objectives or {}) do
      local b, tip = P.Objective(l)
      if told[trim(plain(l))] or told[l] then b, tip = nil, nil end
      -- (the game's own objectives without a count - "Scout the tower": done or not; its colour said so, which is gone here)
      if not b and tip and tip ~= "" and info.from == "quest" then
        local fin = l:find("|cff7fdc5a", 1, true) ~= nil
        b = { name = tip, have = fin and 1 or 0, need = 1, done = fin }
      end
      if b then
        all[1], all[2] = all[1] + math.min(b.have, b.need), all[2] + b.need
        o.objs[#o.objs + 1] = b
      elseif tip and tip ~= "" and tip ~= info.text and tip ~= o.title and #o.tips < fixed + (info.todo and 1 or 2) then o.tips[#o.tips + 1] = tip end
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
    if #o.lines == 0 and info.text and not info.todo and plain(info.text) ~= o.title and st.k ~= "words" then
      -- (not the objectives once more as a sentence)
      local t, twice = plain(info.text), false
      for _, b in ipairs(o.objs) do if t:lower():find(b.name:lower(), 1, true) then twice = true end end
      if not twice then say(t); o.fromText = #o.lines > 0 end
    end
  end
  -- (for the bar: what the step says, also where the height took its place above)
  o.text = info and not info.todo and last and st.k ~= "words" and info.text and plain(info.text) ~= o.title and plain(info.text) or nil
  if #o.lines == 0 and nx and st.k ~= "words" then say("Then: " .. dropArrow(trim(nx.text))) end
  -- (the other side's town, a zone far above your level: Danger.lua)
  local care = I.Danger and I.Danger.Line()
  if care and (st.k == "go" or st.k == "wait") then
    -- (first, after what a guide says for this step: BarWords counts those)
    table.insert(o.tips, (o.told or 0) + 1, care)
    o.told = (o.told or 0) + 1
  end
  if I.db.showZ and I.Nav and I.Nav.ZTrend then
    local z, src, tr = I.Nav.ZTrend(D:PlayerPos())
    o.tips[#o.tips + 1] = z and ("height %.1f - %s, %s"):format(z, src, tr or "level") or "height not known"
  end
  o.line = o.words or table.concat(o.lines, "\n")
  -- (user 2026-12-26, "The Damned +1": "there is also no instruction of what the +1 means")
  if info and info.todo then o.title = P.MoreQuests(o.title) end
  return o
end

-- ------------------------------------------------------------------ building blocks
local SKIP_TIP = "Done already, or you'd rather do it another way: on to the next step."
local WRONG_TIP = "This way is wrong: notes where you are and the way it took, and opens a bug report."
local function text(f, size, key, just, outline)
  local fs = f:CreateFontString(nil, "OVERLAY")
  fs:SetFont(T.FONT, size, outline and "OUTLINE" or "")
  fs:SetJustifyH(just or "LEFT")
  fs:SetShadowColor(0, 0, 0, 0.9); fs:SetShadowOffset(1, -1)
  fs.key = key
  if key then fs:SetTextColor(col(key)) end
  P.tinted[#P.tinted + 1] = fs
  return I.Lang.Wear(fs)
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
  if I.Lang.On() then b:SetWidth(math.max(w, (b.label:GetStringWidth() or 0) + 18)) end      -- (longer words in another language)
  b:SetScript("OnEnter", function(s)
    if not s.tip then return end
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM"); GameTooltip:SetText(I.Tr(s.tip), 1, 1, 1, 1, true); GameTooltip:Show()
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
  c:SetSize(310, 26)
  c.skip = button(c, "Skip step", 78, 26); c.skip.tip = SKIP_TIP
  c.skip:SetScript("OnClick", function() if not P.guiding then G:Next(true) end end)
  c.redo = button(c, "New way", 78, 26); c.redo.tip = "Work the way out again from where you are now."
  c.redo:SetScript("OnClick", function() if not P.guiding then G:Replan(true) end end)
  c.stop = button(c, "Stop", 66, 26); c.stop.tip = "Stop leading here."
  c.stop:SetScript("OnClick", function() if not P.guiding then TK:Stop("you") end end)
  c.wrong = button(c, "Wrong?", 66, 26); c.wrong.tip = WRONG_TIP
  c.wrong:SetScript("OnClick", function() if not P.guiding then I.Keys.Wrong() end end)
  c.set = function(o, center)
    local list, w = {}, 0
    for _, e in ipairs({ { c.skip, o.skip and not o.hearth }, { c.redo, o.redo and not o.hearth }, { c.wrong, not o.hearth }, { c.stop, true } }) do
      e[3] = e[1]:GetWidth()
      e[1]:SetShown(e[2] and true or false)
      if e[2] then list[#list + 1] = e; w = w + e[3] + (#list > 1 and 6 or 0) end
    end
    local x = center and (310 - w) / 2 or 0
    for _, e in ipairs(list) do e[1]:ClearAllPoints(); e[1]:SetPoint("LEFT", c, "LEFT", x, 0); x = x + e[3] + 6 end
  end
  c:Hide()
  return c
end
local function saveSpot(f, style)
  f:StopMovingOrSizing()
  local left, top = f:GetLeft(), f:GetTop()
  if left and top then P.Cfg().at[style] = { "TOPLEFT", left, top - (UIParent:GetHeight() or 900) / P.Scale(style) }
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
  GameTooltip:AddLine(I.Tr(P.Locked() and "Locked in place. Right-click: settings. Shift + right-click: stop leading."
    or "Drag to move. Right-click: settings. Shift + right-click: stop leading."), 0.7, 0.7, 0.7, true)
  GameTooltip:Show()
end
local function handle(b, root, style)
  b:EnableMouse(true)
  b:RegisterForClicks("RightButtonUp")
  root:SetMovable(true)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function() if not P.Locked() then root.moving = true; root:StartMoving() end end)
  b:SetScript("OnDragStop", function() if root.moving then root.moving = nil; saveSpot(root, style) end end)
  b:SetScript("OnClick", function()
    if P.guiding then return end
    if IsShiftKeyDown and IsShiftKeyDown() then TK:Stop("you") elseif I.Menu and I.Menu.Open then I.Menu:Open() end
  end)
  b:SetScript("OnEnter", tooltip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
-- pointed at (and a moment after): its buttons show
local function hovered(f, spots)
  local now = GetTime()
  for _, s in ipairs(spots) do if s:IsShown() and s.IsMouseOver and s:IsMouseOver() then f.over = now end end
  return f.over ~= nil and now - f.over < 0.8 and (P.guiding or not P.preview) and true or false
end

-- ------------------------------------------------------------------ 1. one bar
-- (user 2026-12-26: "round it out slightly and make it match questicus's look": Questicus' own colours, font and corners while it's there - they
-- follow when its look is changed - else the same look built in)
local BW, HEAD, ROW, PAD = WIDE.bar, 76, 30, 8
local OWN = { bg = { 0.075, 0.071, 0.063, 0.95 }, bg2 = { 0.114, 0.118, 0.125, 0.97 }, line = { 0, 0, 0, 0 }, accent = { 0.878, 0.659, 0.498 }, gold = { 0.941, 0.753, 0.376 },
  text = { 1, 1, 1 }, dim = { 0.651, 0.651, 0.651 }, good = { 0.251, 1, 0.349 } }
local INK = { 0.09, 0.071, 0.051 }
local LK = {}                     -- (the colours in use)
local function questicusLook() local Q = rawget(_G, "Questicus"); local t = type(Q) == "table" and Q.T; return type(t) == "table" and type(t.c) == "table" and t or nil end
local function readLook()
  local q = questicusLook()
  for k, own in pairs(OWN) do
    local c = q and q.c[k]
    LK[k] = type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number" and c or own
  end
  LK.ink = INK
  LK.track = { LK.bg2[1] + (LK.dim[1] - LK.bg2[1]) * 0.16, LK.bg2[2] + (LK.dim[2] - LK.bg2[2]) * 0.16, LK.bg2[3] + (LK.dim[3] - LK.bg2[3]) * 0.16, 1 }
  local ok, c = pcall(function() return q and q.Corners and q.Corners() end)
  LK.corners = ok and c or "slight"
  LK.font = q and type(q.FONT) == "string" and q.FONT or nil
end
readLook()
-- letters: Questicus' font; without it Overpass (open licence: Media\Overpass-OFL.txt), or the game's own where that lacks the language's signs
local ASIAN = { koKR = true, zhCN = true, zhTW = true }
local function letters(fs)
  local ok
  if LK.font then ok = fs:SetFont(LK.font, fs.size, "")
  elseif not ASIAN[GetLocale and GetLocale() or ""] then ok = fs:SetFont(I.MEDIA .. (fs.bold and "Overpass-Bold.ttf" or "Overpass-Regular.ttf"), fs.size, "") end
  if ok == false or not (fs.GetFont and fs:GetFont()) then fs:SetFont(T.FONT, fs.size - 1, "") end
end
local worn = {}                   -- { obj, key } drawn in one of the colours
local function shade(o)
  local c = LK[o.lk]
  if o.words then o:SetTextColor(c[1], c[2], c[3]) else o:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
end
local function wear(o, key) o.lk = key; worn[#worn + 1] = o; shade(o); return o end
-- a box with rounded corners, as Questicus draws them (its Theme.lua: Media\corners has every corner from 1 to 24 pixels in its own size, drawn
-- pixel for pixel): four corners, a strip between the upper two, one between the lower two, and the middle
local Box = {}
Box.__index = Box
function Box:SetVertexColor(r, g, b, a) for _, t in pairs(self.p) do t:SetVertexColor(r, g, b, a or 1) end end
function Box:SetShown(on)
  self.on = on and true or false
  for k, t in pairs(self.p) do t:SetShown(self.on and (self.n > 0 or k == "C" or self.edge and #k == 1)) end
end
function Box:Layout()
  local f, p = self.f, self.p
  local _, high = nil, nil
  if GetPhysicalScreenSize then _, high = GetPhysicalScreenSize() end
  local scale = f:GetEffectiveScale() or 1
  if type(scale) ~= "number" or scale <= 0 then scale = 1 end
  local px = 768 / (type(high) == "number" and high > 0 and high or 768) / scale
  local r = LK.corners == "square" and 0 or LK.corners == "round" and self.r + 2 or math.min(6, self.r)
  local n = math.max(0, math.min(24, math.floor(r / px + 0.5), math.floor(math.min(f:GetWidth() or 0, f:GetHeight() or 0) / 2 / px + 0.001)))
  if n < 2 then n = 0 end
  if self.n == n and self.px == px then return end
  self.n, self.px = n, px
  r = n * px
  for _, t in pairs(p) do t:ClearAllPoints() end
  if n > 0 then
    -- (its first row is filled, the second an arc one pixel thick)
    local u0, v0 = (n * (n - 1) / 2 + 2 * (n - 1) + 1) / 512, ((self.edge and 32 or 0) + 1) / 256
    local u1, v1 = u0 + n / 512, v0 + n / 256
    for k, c in pairs({ TL = { u0, u1, v0, v1 }, TR = { u1, u0, v0, v1 }, BL = { u0, u1, v1, v0 }, BR = { u1, u0, v1, v0 } }) do
      p[k]:SetTexCoord(c[1], c[2], c[3], c[4]); p[k]:SetSize(r, r)
    end
    p.TL:SetPoint("TOPLEFT", f, "TOPLEFT"); p.TR:SetPoint("TOPRIGHT", f, "TOPRIGHT"); p.BL:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT"); p.BR:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
  end
  if self.edge then
    p.T:SetPoint("TOPLEFT", f, "TOPLEFT", r, 0); p.T:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -r, -px)
    p.B:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", r, 0); p.B:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -r, px)
    p.L:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -r); p.L:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", px, r)
    p.R:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -r); p.R:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", -px, r)
    self:SetShown(self.on)
    return
  end
  if n > 0 then
    p.T:SetPoint("TOPLEFT", f, "TOPLEFT", r, 0); p.T:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -r, -r)
    p.B:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", r, 0); p.B:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -r, r)
  end
  p.C:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -r); p.C:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, r)
  self:SetShown(self.on)
end
local boxes = {}
local kitting                     -- (the settings window is being drawn: its boxes keep their layout when only a colour changes)
local FILL, EDGE = { "C", "T", "B", "TL", "TR", "BL", "BR" }, { "T", "B", "L", "R", "TL", "TR", "BL", "BR" }
local function round(f, key, radius, layer, sub, edge)
  local b = setmetatable({ f = f, r = radius or 4, p = {}, n = -1, on = true, edge = edge }, Box)
  for _, k in ipairs(edge and EDGE or FILL) do
    local t = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -6)
    t:SetTexture(#k == 2 and I.MEDIA .. "pn_corners" or "Interface\\Buttons\\WHITE8x8")
    b.p[k] = t
  end
  b.kit = kitting
  boxes[#boxes + 1] = b
  b:Layout()
  if f.HookScript then f:HookScript("OnSizeChanged", function() b:Layout() end) end
  if key then wear(b, key) end
  return b
end
local bar
local function word(f, size, key, bold, just)
  local fs = f:CreateFontString(nil, "OVERLAY")
  fs.size, fs.bold, fs.words = size, bold, true
  letters(fs)
  fs:SetJustifyH(just or "LEFT")
  fs:SetWordWrap(false)
  if key ~= "ink" then fs:SetShadowColor(0, 0, 0, 0.8); fs:SetShadowOffset(1, -1) end
  return wear(I.Lang.Wear(fs), key)
end
-- Questicus' look again (its colours, its font, its corners)
local function dress()
  readLook()
  for _, o in ipairs(worn) do
    if o.words then letters(o) end
    shade(o)
  end
  for _, b in ipairs(boxes) do if not b.kit then b.n = -1 end; b:Layout() end
  if bar then bar.sig = nil end
end
-- ------------------------------------------------------------------ the same look for the settings window (Window.lua)
local kitUsed
P.Kit = { round = function(...) kitting = true; local b = round(...); kitting = nil; return b end, word = word, wear = wear, LK = LK, shade = shade }
function P.Kit.Use() kitUsed = true; dress() end
-- (what an older window of EverArrow's puts into the settings window: the same colours under the names it knows)
function T.FillWindow()
  readLook()
  local q = T.q
  local function set(k, c, a) q[k] = { c[1], c[2], c[3], a } end
  set("bg", LK.bg, 1); set("bg2", LK.bg2, 1); set("bgS", LK.bg, 1); set("bg2S", LK.bg2, 1); set("line", LK.track, 1)
  set("accent", LK.accent); set("gold", LK.gold); set("text", LK.text); set("dim", LK.dim); set("good", LK.good)
end
function T.WindowFont(fs, size, flags)
  if flags ~= "" then return end
  fs.size, fs.bold = size + 1, nil
  letters(fs)
end
T.FillWindow()
local function barButton(f, label, w, h, main)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(w, h)
  b.bg = round(b, main and "accent" or "bg2", 4)
  local hl = round(b, nil, 4, "HIGHLIGHT", 0); hl:SetVertexColor(1, 1, 1, main and 0.2 or 0.09)
  b.label = word(b, main and 15 or h > 40 and 14 or 13, main and "ink" or "gold", main, "CENTER")
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  if I.Lang.On() then b:SetWidth(math.max(w, (b.label:GetStringWidth() or 0) + 18)) end      -- (longer words in another language)
  b:SetScript("OnEnter", function(s)
    if s.tip then GameTooltip:SetOwner(s, "ANCHOR_BOTTOM"); GameTooltip:SetText(I.Tr(s.tip), 1, 1, 1, 1, true); GameTooltip:Show() end
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
local function buildBar()
  local f = CreateFrame("Button", "EverArrowPanelBar", UIParent)
  bar = f
  f:SetSize(BW, HEAD + 14); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
  f.bg = round(f, "bg", 6, "BACKGROUND", -8)
  round(f, "line", 6, "BORDER", 7, true)
  handle(f, f, "bar")
  f.tile = CreateFrame("Frame", nil, f); f.tile:SetSize(HEAD - 2 * PAD, HEAD - 2 * PAD); f.tile:SetPoint("TOPLEFT", PAD, -PAD)
  round(f.tile, "bg2", 4)
  f.tex = f.tile:CreateTexture(nil, "ARTWORK", nil, 2); f.tex:SetTexture(I.MEDIA .. "pn_arrow"); f.tex:SetSize(54, 54); f.tex:SetPoint("CENTER")
  f.sign = f.tile:CreateTexture(nil, "ARTWORK", nil, 2); f.sign:SetSize(40, 40); f.sign:SetPoint("CENTER")
  f.title = word(f, 19, "gold", true)
  f.line = word(f, 14, "text"); f.line:SetWordWrap(true)
  f.big = word(f, 24, "accent", true, "RIGHT")
  f.small = word(f, 13, "dim", false, "RIGHT")
  local h = CreateFrame("Frame", nil, f)
  f.hs = h
  h:SetSize(226, 44); h:SetPoint("TOPRIGHT", -14, -16)
  h.use = barButton(h, "Hearthstone", 124, 44, true); h.use:SetPoint("LEFT")
  h.use.tip = "Use your Hearthstone (after the fight, if you're in one)."
  h.no = barButton(h, "Without it", 94, 44); h.no:SetPoint("LEFT", h.use, "RIGHT", 8, 0); h.no.tip = G.NOHS_TIP
  h.no:SetScript("OnClick", function() G:Next(true) end)
  h:Hide()
  f.cells, f.tips, f.seg = {}, {}, {}
  -- shown while you point at it: what comes next, and the buttons
  local c = CreateFrame("Frame", nil, f)
  f.ctl = c
  c:SetSize(BW, 28)
  c.next = word(c, 13, "dim")
  c.skip = barButton(c, "Skip", 54, 28); c.skip.tip = SKIP_TIP
  c.skip:SetScript("OnClick", function() if not P.guiding then G:Next(true) end end)
  c.redo = barButton(c, "New way", 78, 28); c.redo.tip = "Work the way out again from where you are now."
  c.redo:SetScript("OnClick", function() if not P.guiding then G:Replan(true) end end)
  c.map = barButton(c, "Map", 54, 28); c.map.tip = "Open the world map."
  c.map:SetScript("OnClick", function() if ToggleWorldMap and not I.InCombat() then pcall(ToggleWorldMap) end end)
  c.stop = barButton(c, "Stop", 54, 28); c.stop.tip = "Stop leading here."
  c.stop:SetScript("OnClick", function() if not P.guiding then TK:Stop("you") end end)
  c.wrong = barButton(c, "Wrong way?", 92, 28); c.wrong.tip = WRONG_TIP
  c.wrong:SetScript("OnClick", function() if not P.guiding then I.Keys.Wrong() end end)
  c:Hide()
  dress()
  f:Hide()
  return f
end
local function cell(k)
  local c = bar.cells[k]
  if not c then
    c = CreateFrame("Frame", nil, bar)
    c:SetHeight(ROW)
    round(c, "bg2", 4)
    c.n = word(c, 13, "gold", true, "RIGHT"); c.n:SetPoint("RIGHT", -10, 0)
    c.name = word(c, 13, "text"); c.name:SetPoint("LEFT", 10, 0); c.name:SetPoint("RIGHT", c.n, "LEFT", -8, 0)
    bar.cells[k] = c
  end
  return c
end
local function short(name) return (name:gsub("%s+[Ss]lain$", ""):gsub("%s+destroyed$", ""):gsub("%s+killed$", "")) end
local function has(t, part) return part ~= "" and t:lower():find(part:lower(), 1, true) ~= nil end
-- the bar's words: the quest as the title, who is nearest under it, how much is done; nothing said twice
function P.BarWords(o)
  local v = { title = o.title, line = o.line, big = o.big, small = o.small, tips = {} }
  local st, info, aim = o.st or {}, o.info, o.aim
  local quest = info and type(info.quests) == "table" and type(info.quests[1]) == "string" and plain(info.quests[1]) or nil
  if quest == "" then quest = nil end
  -- (a step for more than one quest - "Scarlet Zealot - At War +1": the one the arrow is for, and how many more)
  local bare, more = v.title:match("^(.-)( %+%d+)$")
  if not bare then bare, more = v.title:match("^(.-)( and %d+ more quests?)$") end
  bare = bare or v.title
  for _, q in ipairs(more and info and type(info.quests) == "table" and info.quests or {}) do
    q = plain(q)
    if q ~= "" and (bare == q or bare:sub(-#q - 3) == " - " .. q) then quest = q break end
  end
  if o.arrow and o.k == "go" and st.d and not st.far and st.d > 0 then
    local on = IsMounted and IsMounted()
    v.small = clock(st.d * 1.25 / (on and TR.Speed() or 7)) .. (on and " riding" or " on foot")
  end
  local said = o.fromText
  if st.updown and v.line:sub(1, #st.updown) == st.updown then
    v.line = v.line:sub(#st.updown + 1):gsub("^\n", "")
    -- (the height had kept the step's own words out: "Type /sit next to the campfire", "Use [Old Letter] to start ...")
    if v.line == "" and o.text then
      local twice = false
      for _, b in ipairs(o.objs) do if has(o.text, b.name) then twice = true end end
      if not twice then v.line, said = o.text, true end
    end
    if v.line == "" and o.next and o.next ~= "" then v.line = "Then: " .. o.next end
  end
  if o.hearth then v.title = v.title:gsub("^Use your Hearthstone to ", "Hearth to ") end
  -- (only on the last stretch: before it the steps on the way there are what counts)
  if not o.last then info = nil end
  if info and info.kind == "complete" and #o.objs > 0 and o.k ~= "words" then
    -- (with a guide that says what to do: the creature it stands for, not the item it drops)
    local who = info.todo and aim and aim.npcName or quest and bare:sub(-#quest - 3) == " - " .. quest and bare:sub(1, -#quest - 4) or aim and aim.npcName or nil
    if o.k == "go" or o.k == "here" or o.k == "wait" then
      if quest and has(v.title, quest) then v.title = quest .. (more or "") end
      -- (what else it says stays, however long: "Type /sit next to the campfire ..." in another language)
      if said and quest and has(v.line, quest) then v.line = "" end
      if v.line == "" and o.k == "here" then v.line = "You're here" elseif v.line == "" and who and who ~= "" and who ~= v.title then
        -- (an invisible helper's place: the quest log's words for it, nobody to be near to)
        local tg = I:GetTarget()
        v.line = tg and tg.helper and who or "Nearest: " .. who
      elseif v.line == "" and aim and I.Objectives.TargetLine() then v.line = I.Objectives.TargetLine() end
    end
    if o.k == "go" and o.need and o.need > 1 then v.small = o.have .. " of " .. o.need .. " done" end
  elseif quest and info and (info.kind == "turnin" or info.kind == "accept") and (o.k == "go" or o.k == "here" or o.k == "wait") then
    v.title = (info.kind == "turnin" and "Hand in " or "Pick up ") .. quest
    local who = type(info.npc) == "string" and info.npc or aim and aim.npcName
    if who and who ~= "" then v.line = (said or v.line == "" or v.line:find("^Then: ")) and who or not has(v.line, who) and (who .. ", " .. v.line:sub(1, 1):lower() .. v.line:sub(2)) or v.line end
  end
  -- (how far above or below you it is: always said, with whatever else the line says)
  if o.k == "go" and o.arrow and st.updown and not has(v.line, st.updown) then v.line = v.line ~= "" and (v.line .. ", " .. st.updown) or st.updown:sub(1, 1):upper() .. st.updown:sub(2) end
  if o.k == "skull" then
    v.title = o.title .. ((st.target or st.at) and "" or " in view")
    v.line = st.target and "Your target" or st.at and "You're here" or "It has the skull over its head"
    for _, b in ipairs(o.objs) do if has(o.title, short(b.name)) or has(b.name, o.title) then v.big, v.small = b.have .. "/" .. b.need, "done" break end end
  end
  -- (a hint that only says the objectives once more is left out; the rest stays, under them)
  for k, t in ipairs(o.tips) do
    local twice = false
    for _, b in ipairs(o.objs) do local n = short(b.name); if #n > 3 and has(t, n) then twice = true end end
    -- (never the one that names the quest's item to use)
    if not twice or k <= (o.told or 0) or t:find("[", 1, true) then v.tips[#v.tips + 1] = t end
  end
  return v
end
local function drawBar(o)
  local f = bar or buildBar()
  local st, v = o.st, P.BarWords(o)
  f.tex:SetShown(o.arrow and true or false)
  f.sign:SetShown(not o.arrow and o.icon ~= nil)
  if o.arrow then
    -- (user 2026-12-26: "the arrow is not 3D and providing height information": the 3D look tips up and down with the way; the design's flat one
    -- where your height isn't known or 3D is off)
    if st.d3 then
      TK.Point(f.tex, st.rel or 0, st.pitch or 0, true)
      if f.flat ~= false then f.flat = false; f.tex:SetSize(72, 72) end
    else
      if f.flat ~= true then f.flat = true; f.tex.eaArt = nil; f.tex:SetTexture(I.MEDIA .. "pn_arrow"); f.tex:SetTexCoord(0, 1, 0, 1); f.tex:SetSize(54, 54) end
      f.tex:SetRotation(st.rel and st.rel == st.rel and math.abs(st.rel) < 1000 and st.rel or 0)
    end
    -- (the design's colour while it's before you; the arrow's warning colours when it's behind)
    local a = math.abs((((st.rel or 0) + math.pi) % (2 * math.pi)) - math.pi)
    if a > math.pi / 2 and st.r then f.tex:SetVertexColor(st.r, st.g, st.b) else f.tex:SetVertexColor(o.color[1], o.color[2], o.color[3]) end
  elseif o.icon then
    if f.art ~= o.icon then f.art = o.icon; f.sign:SetTexture(I.MEDIA .. o.icon) end
    f.sign:SetVertexColor(o.color[1], o.color[2], o.color[3])
  end
  put(f.title, v.title); put(f.line, v.line); put(f.big, v.big); put(f.small, v.small)
  f.hs:SetShown(o.hearth and true or false)
  put(f.hs.use.label, o.spell and "Cast it" or "Hearthstone")
  local right = o.hearth and 226 or math.max(v.big and f.big:GetStringWidth() or 0, v.small and f.small:GetStringWidth() or 0)
  local over = hovered(f, { f })
  -- (what decides where things go: only laid out again when it changes)
  local far = P.Cfg().side == "right"
  local sig = table.concat({ far and 1 or 0, v.title, v.line, math.ceil(right / 16), v.small and 1 or 0, #o.objs, table.concat(v.tips, "\2"), o.n, over and 1 or 0, o.skip and 1 or 0, o.redo and 1 or 0, o.hearth and 1 or 0, o.next or "",
    over and I.InCombat() and 1 or 0 }, "\1")
  if sig ~= f.sig then
    f.sig = sig
    local w = BW - HEAD - 6 - 16 - (right > 0 and math.ceil(right / 16) * 16 + 16 or 0)
    f.title:SetWidth(w); f.line:SetWidth(w)
    -- (the arrow at the left, or at the right with the distance beside it)
    local x0, x1 = far and PAD + 6 or HEAD + 6, far and HEAD - 4 or 0
    f.tile:ClearAllPoints(); f.tile:SetPoint(far and "TOPRIGHT" or "TOPLEFT", far and -PAD or PAD, -PAD)
    f.hs:ClearAllPoints(); f.hs:SetPoint("TOPRIGHT", -14 - x1, -16)
    local lh = v.line ~= "" and math.max(19, f.line:GetStringHeight() or 19) or 0
    local head = math.max(HEAD, 13 + 24 + 4 + lh + 12)
    f.title:ClearAllPoints(); f.line:ClearAllPoints()
    if v.line == "" then f.title:SetPoint("LEFT", f, "TOPLEFT", x0, -head / 2)
    else f.title:SetPoint("TOPLEFT", x0, -15); f.line:SetPoint("TOPLEFT", x0, -42) end
    f.big:ClearAllPoints(); f.small:ClearAllPoints()
    if v.small then f.big:SetPoint("TOPRIGHT", -16 - x1, -12); f.small:SetPoint("TOPRIGHT", -16 - x1, -43) else f.big:SetPoint("RIGHT", f, "TOPRIGHT", -16 - x1, -head / 2) end
    local h = head
    -- the objectives, three to a row
    for k = 1, math.max(#o.objs, #f.cells) do
      if o.objs[k] then
        local c = cell(k)
        local row, at = math.floor((k - 1) / 3), (k - 1) % 3
        local n = math.min(3, #o.objs - row * 3)
        local cw = (BW - 2 * PAD - (n - 1) * 6) / n
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", PAD + at * (cw + 6), -(h + row * (ROW + 6))); c:SetWidth(cw)
        c:Show()
      elseif f.cells[k] then f.cells[k]:Hide() end
    end
    h = h + math.ceil(#o.objs / 3) * (ROW + 6)
    for k = 1, math.max(#v.tips, #f.tips) do
      local t = f.tips[k]
      if v.tips[k] then
        if not t then
          t = CreateFrame("Frame", nil, f)
          round(t, "bg2", 4)
          t.text = word(t, 13, "dim"); t.text:SetWordWrap(true); t.text:SetPoint("TOPLEFT", 10, -7); t.text:SetWidth(BW - 2 * PAD - 20)
          f.tips[k] = t
        end
        put(t.text, v.tips[k])
        local th = (t.text:GetStringHeight() or 16) + 14
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", PAD, -h); t:SetSize(BW - 2 * PAD, th); t:Show()
        h = h + th + 6
      elseif t then t:Hide() end
    end
    -- the trip: a stretch for each step
    local n = math.max(1, math.min(8, o.n))
    f.segs = n
    for k = 1, math.max(n, #f.seg) do
      local s = f.seg[k]
      if k <= n then
        if not s then
          s = { bg = CreateFrame("Frame", nil, f) }
          s.fg = CreateFrame("Frame", nil, s.bg)
          s.fg:SetPoint("TOPLEFT"); s.fg:SetHeight(6)
          round(s.bg, "track", 3)
          s.fill = round(s.fg, nil, 3)
          f.seg[k] = s
        end
        s.w = (BW - 2 * PAD - (n - 1) * 4) / n
        s.bg:ClearAllPoints(); s.bg:SetSize(s.w, 6); s.bg:SetPoint("TOPLEFT", PAD + (k - 1) * (s.w + 4), -h); s.bg:Show()
      elseif s then s.bg:Hide(); s.fg:Hide() end
    end
    h = h + 6 + PAD
    local c = f.ctl
    c:SetShown(over)
    if over then
      local x = -PAD
      for _, e in ipairs({ { c.stop, true }, { c.map, not I.InCombat() }, { c.redo, o.redo and not o.hearth }, { c.skip, o.skip and not o.hearth }, { c.wrong, not o.hearth } }) do
        e[1]:SetShown(e[2] and true or false)
        if e[2] then e[1]:ClearAllPoints(); e[1]:SetPoint("RIGHT", c, "RIGHT", x, 0); x = x - e[1]:GetWidth() - 6 end
      end
      put(c.next, o.next and o.next ~= "" and "Then: " .. o.next or "")
      c.next:ClearAllPoints(); c.next:SetPoint("LEFT", PAD + 4, 0); c.next:SetWidth(math.max(40, BW + x - 24))
      c:ClearAllPoints(); c:SetPoint("TOPLEFT", 0, -h)
      h = h + 28 + PAD
    end
    f:SetHeight(h)
    f.hearthSig = nil
    for _, b in ipairs(boxes) do b:Layout() end
  end
  for k, b in ipairs(o.objs) do
    local c = cell(k)
    put(c.name, short(b.name)); put(c.n, b.have .. "/" .. b.need)
    local a, n = b.done and LK.dim or LK.text, b.done and LK.good or LK.gold
    c.name:SetTextColor(a[1], a[2], a[3]); c.n:SetTextColor(n[1], n[2], n[3])
  end
  -- (more steps than fit: the last stretch stands for the rest)
  local at = math.min(f.segs or 1, o.i)
  for k = 1, f.segs or 0 do
    local s = f.seg[k]
    local p = k < at and 1 or k == at and (o.done or o.p) or 0
    local c = k < at and LK.dim or o.color
    s.fg:SetShown(p > 0.004)
    s.fg:SetWidth(math.max(6, s.w * p))
    s.fill:SetVertexColor(c[1], c[2], c[3], 1)
  end
  return f
end

-- ------------------------------------------------------------------ 2. the dial
local DW, DS = WIDE.dial, FACE
local dial
-- (user 2026-12-27: "Clean the circle up ... so it looks more solid and the lines look cleaner". It was 72 small pieces side by side: hairlines
-- between them, and one big picture shrunk to a third: jagged. Now the ring is whole; what is filled is half a ring turned behind each half of
-- the dial, and the pictures come in three sizes, the one nearest above the size on the screen)
local function roundFace(b)
  b.art = {}
  local function pic(parent, layer, sub, name)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    b.art[#b.art + 1] = { t = t, name = name }
    return t
  end
  b.pic = pic
  b.rim = pic(b, "BACKGROUND", 0, "disc"); b.rim:SetAllPoints(); b.rim:SetVertexColor(0, 0, 0, 0.95)
  b.disc = pic(b, "BACKGROUND", 1, "disc"); b.disc:SetPoint("CENTER"); b.disc:SetSize(DS - 4, DS - 4)
  b.disc.key = "bg"; P.tinted[#P.tinted + 1] = b.disc
  b.track = pic(b, "ARTWORK", 1, "ring"); b.track:SetAllPoints()
  b.fill = {}
  for k, side in ipairs({ "RIGHT", "LEFT" }) do
    local c = CreateFrame("Frame", nil, b)
    c:SetSize(DS / 2, DS); c:SetPoint(side)
    c:SetFrameLevel(b:GetFrameLevel() + 1)
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    local h = pic(c, "ARTWORK", 2, "half"); h:SetSize(DS, DS); h:SetPoint("CENTER", b, "CENTER")
    local w = pic(c, "ARTWORK", 2, "ring"); w:SetSize(DS, DS); w:SetPoint("CENTER", b, "CENTER")
    b.fill[k] = { half = h, whole = w }
  end
  -- (what stands over the ring: the cuts between its pieces, the arrow, the words)
  b.over = CreateFrame("Frame", nil, b); b.over:SetAllPoints(); b.over:SetFrameLevel(b:GetFrameLevel() + 2)
  b.cuts = {}
end
-- the pictures' size for the size on the screen
local function sharpen(b)
  local sc = b.GetEffectiveScale and b:GetEffectiveScale() or 1
  if type(sc) ~= "number" or sc <= 0 then sc = 1 end
  if sc == b.sharpAt and #b.art == b.sharpN then return end
  b.sharpAt, b.sharpN = sc, #b.art
  local high = 768
  if GetPhysicalScreenSize then local _, h = GetPhysicalScreenSize(); if type(h) == "number" and h > 0 then high = h end end
  local px = DS * sc * high / 768
  local z = px <= 66 and 64 or px <= 134 and 128 or 256
  for _, a in ipairs(b.art) do
    if a.z ~= z then a.z = z; a.t:SetTexture(I.MEDIA .. "dl_" .. a.name .. z) end
  end
end
-- lit: how much of it is filled (0 to 1); n: in how many pieces (nil: one)
local function drawRing(b, lit, n, c)
  lit = math.max(0, math.min(1, lit == lit and lit or 0))
  b.track:SetVertexColor(col("track"))
  for k, f in ipairs(b.fill) do
    local from, to = (k - 1) / 2, k / 2
    f.whole:SetShown(lit >= to - 1e-6); f.half:SetShown(lit > from + 1e-6 and lit < to - 1e-6)
    f.half:SetRotation(math.pi - lit * 2 * math.pi)
    f.whole:SetVertexColor(c[1], c[2], c[3], 1); f.half:SetVertexColor(c[1], c[2], c[3], 1)
  end
  local cuts = n and n > 1 and n or 0
  for k = 1, math.max(cuts, #b.cuts) do
    local t = b.cuts[k]
    if not t then t = b.pic(b.over, "BACKGROUND", 0, "cut"); t:SetAllPoints(); t:SetVertexColor(0.02, 0.025, 0.03, 1); b.cuts[k] = t end
    t:SetShown(k <= cuts)
    if k <= cuts then t:SetRotation(-2 * math.pi * (k - 1) / cuts) end
  end
  sharpen(b)
end
local function buildDial()
  local f = CreateFrame("Frame", "EverArrowPanelDial", UIParent)
  dial = f
  f:SetSize(DW, DS); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
  -- (only the dial itself is kept on the screen, not the wide empty room for the words beside it: at the edge that room pushed it away as it grew)
  P.Clamp(f, "dial")
  local b = CreateFrame("Button", nil, f)
  f.face = b
  b:SetSize(DS, DS); b:SetPoint("TOP")
  handle(b, f, "dial")
  roundFace(b)
  if hooksecurefunc then hooksecurefunc(f, "SetScale", function() sharpen(b) end) end          -- (also while it is dragged larger)
  f.ptr = pointer(b.over, 50); f.ptr.at("CENTER", b, "CENTER", 0, 11)
  f.big = text(b.over, 16, "text", "CENTER"); f.big:SetPoint("CENTER", b, "CENTER", 0, -28)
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
  local rs = table.concat({ n or 0, math.floor(lit * 500 + 0.5), o.color[1], o.color[2] }, " ")
  if rs ~= f.ring then f.ring = rs; drawRing(f.face, lit, n, o.color) else sharpen(f.face) end
  return f
end

-- ------------------------------------------------------------------ all of them
local DRAW = { bar = drawBar, dial = drawDial }
local function frames() return { bar = bar, dial = dial } end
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
  if style == "bar" then return bar or buildBar() elseif style == "dial" then return dial or buildDial() end
end
function P:Apply()
  P.Paint()
  shrink()
  if bar or kitUsed then dress() end
  local c = P.Cfg()
  for k, f in pairs(frames()) do
    f:SetScale(P.Scale(k))
    if not P.preview then T.Place(f, c.at[k], "TOP", DEFAULT[k][1], DEFAULT[k][2]) end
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
-- (a switch, off unless you turn it on: nothing of it in a fight)
function P.InFight() return P.Cfg().fight == true and I.InCombat() end
-- after every arrow update (Track.lua)
function P:Sync()
  if P.preview then return end
  if not P.On() then return P:Hide() end
  local ok, o = pcall(P.State)
  if not ok then I:Debug(o) return end
  if not o then return P:Hide() end
  if P.InFight() then return P:Hide() end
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
  if not P.On() or P.preview or P.InFight() then return end
  local mine = {}
  P.flash = mine
  local ok, err = pcall(draw, { k = "here", st = {}, n = 1, i = 1, p = 1, lines = {}, objs = {}, tips = {}, color = KIND.green, icon = "pn_here", title = "You're there", line = name or "" })
  if not ok then I:Debug(err) end
  I.After(3, function() if P.flash == mine and not TK:Current() then P.flash = nil; P:Hide() end end)
end

-- ------------------------------------------------------------------ the layout mode and the settings
local EXAMPLE = { k = "go", st = { rel = 0.6, pitch = 0, r = 0.373, g = 0.878, b = 0.478 }, arrow = true, n = 3, i = 2, p = 0.4, lines = {}, tips = {}, color = KIND.green,
  next = "take the zeppelin", title = "Example: go to the zeppelin tower", line = "Arrives in 1:40", big = "128 yd", small = "about 0:23", skip = true, redo = true,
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
    for _, f in pairs(frames()) do local m = f.face or f; m:EnableMouse(true) end
    P:Hide()
    if P.On() then P:Apply() end
    if TK.UpdateArrow then pcall(TK.UpdateArrow) end
  end
end
-- the first walk (Intro.lua): the example as in the layout mode, but it can be pointed at and dragged; its buttons do nothing
function P:Guide(on)
  local L = I.Layout and I.Layout.Active and I.Layout:Active()
  if on then
    P.guiding = true
    if P.On() then
      P:Preview(true)
      for _, f in pairs(frames()) do local m = f.face or f; m:EnableMouse(true); f.over = nil end
    else pcall(TK.Preview, TK, true); pcall(G.Preview, G, true); pcall(I.HeadsUp.Preview, I.HeadsUp, true) end
  elseif P.guiding then
    P.guiding = nil
    -- (the layout mode was opened meanwhile: the example is its own now)
    if L then return end
    P:Preview(false)
    pcall(TK.Preview, TK, false); pcall(G.Preview, G, false); pcall(I.HeadsUp.Preview, I.HeadsUp, false)
  end
end
-- (its buttons come and go as you point at it) -> it has been pointed at
function P.GuideDraw()
  local f = P.guiding and P.preview and frames()[P.Style()]
  if not f then return false end
  pcall(draw, EXAMPLE)
  return f.over ~= nil
end
function P.Size()
  local f = P.On() and P.Frame()
  if not f then return 200, 60 end
  return f:GetWidth() or BW, f:GetHeight() or HEAD
end
-- another of the three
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
  if I.Settings and I.Settings.IsOpen() then I.Settings.Refresh() end
  return true
end
-- ------------------------------------------------------------------ the picture beside the settings: an example that changes as you do
-- host: a frame of 200 x 330. Nothing here is the real bar or dial, so it can be shown while you're being led
function P.Sample(host)
  local s = {}
  local green = KIND.green
  -- the dial
  local d = CreateFrame("Frame", nil, host); s.dial = d
  d:SetSize(DS, DS)
  roundFace(d)
  d.ptr = pointer(d.over, 50); d.ptr.at("CENTER", d, "CENTER", 0, 11)
  d.big = text(d.over, 16, "text", "CENTER"); d.big:SetPoint("CENTER", d, "CENTER", 0, -28); d.big:SetText("128 yd")
  s.title = text(host, 14, "title", "CENTER"); s.title:SetWidth(190); s.title:SetWordWrap(true)
  s.line = text(host, 12, "text", "CENTER"); s.line:SetWidth(190); s.line:SetWordWrap(true)
  s.title:SetText("Your target"); s.line:SetText("1 of 3 done")
  -- the bar, drawn small
  local b = CreateFrame("Frame", nil, host); s.bar = b
  b:SetSize(300, 90)
  P.Kit.round(b, "bg", 6, "BACKGROUND", -8)
  P.Kit.round(b, "line", 6, "BORDER", 7, true)
  b.tile = CreateFrame("Frame", nil, b); b.tile:SetSize(60, 60)
  P.Kit.round(b.tile, "bg2", 4)
  b.tex = b.tile:CreateTexture(nil, "ARTWORK", nil, 2); b.tex:SetPoint("CENTER")
  b.title = word(b, 19, "gold", true); b.title:SetText("Your target")
  b.line = word(b, 14, "text"); b.line:SetText("1 of 3 done")
  b.big = word(b, 22, "accent", true, "RIGHT"); b.big:SetText("128 yd")
  b.trip = CreateFrame("Frame", nil, b); b.trip:SetSize(284, 6); b.trip:SetPoint("BOTTOM", 0, 8)
  P.Kit.round(b.trip, "track", 3)
  b.done = CreateFrame("Frame", nil, b.trip); b.done:SetSize(120, 6); b.done:SetPoint("LEFT")
  P.Kit.round(b.done, nil, 3):SetVertexColor(green[1], green[2], green[3], 1)
  -- the separate windows
  local w = CreateFrame("Frame", nil, host); s.windows = w
  w:SetAllPoints(host)
  w.tex = w:CreateTexture(nil, "ARTWORK"); w.tex:SetVertexColor(green[1], green[2], green[3])
  w.hud = CreateFrame("Frame", nil, w); w.hud:SetSize(180, 40)
  w.hud.t = T.Text(w.hud, 13, T.c.gold, "OUTLINE"); w.hud.t:SetPoint("TOP"); w.hud.t:SetText("Your target")
  w.hud.d = T.Text(w.hud, 12, T.c.text, "OUTLINE"); w.hud.d:SetPoint("TOP", w.hud.t, "BOTTOM", 0, -3); w.hud.d:SetText("128 yd")
  w.card = CreateFrame("Frame", nil, w); w.card:SetSize(180, 74)
  T.Panel(w.card)
  w.card.t = T.Text(w.card, 12, T.c.gold); w.card.t:SetPoint("TOPLEFT", 12, -11); w.card.t:SetText("Your target")
  w.card.l = T.Text(w.card, 11, T.c.text); w.card.l:SetPoint("TOPLEFT", 12, -30); w.card.l:SetText("1 of 3 done")
  w.card.s = T.Text(w.card, 11, T.c.dim); w.card.s:SetPoint("TOPLEFT", 12, -48); w.card.s:SetText("2 / 3")
  P.Paint()
  function s.Refresh()
    local style, v = P.Style(), P.Scale()
    local d3, a = TK.Use3D(), I.db.arrow
    d:SetShown(style == "dial"); b:SetShown(style == "bar"); w:SetShown(style == "classic")
    s.title:SetShown(style == "dial"); s.line:SetShown(style == "dial")
    if style == "dial" then
      -- (its own size as far as there is room)
      local k = math.min(v, 1.4)
      d:SetScale(k); d:ClearAllPoints(); d:SetPoint("TOP", host, "TOP", 0, -(165 - DS * k / 2 - 22) / k)
      showPointer(d.ptr, { arrow = true, st = { rel = 0.5, pitch = d3 and 0.35 or 0, d3 = d3, r = green[1], g = green[2], b = green[3] } })
      drawRing(d, 0.4, nil, green)
      s.title:ClearAllPoints(); s.title:SetPoint("TOP", d, "BOTTOM", 0, -8)
      s.line:ClearAllPoints(); s.line:SetPoint("TOP", s.title, "BOTTOM", 0, -4)
    elseif style == "bar" then
      local k = 0.44 + 0.2 * math.max(0, math.min(1, (v - 0.6) / 1.4))
      b:SetScale(k); b:ClearAllPoints(); b:SetPoint("CENTER", host, "CENTER", 0, 0)
      local right = P.Cfg().side == "right"
      b.tile:ClearAllPoints(); b.tile:SetPoint(right and "TOPRIGHT" or "TOPLEFT", right and -8 or 8, -8)
      if d3 then b.tex:SetSize(66, 66); TK.Point(b.tex, 0.5, 0.35, true)
      else b.tex.eaArt = nil; b.tex:SetTexture(I.MEDIA .. "pn_arrow"); b.tex:SetTexCoord(0, 1, 0, 1); b.tex:SetSize(46, 46); b.tex:SetRotation(0.5) end
      b.tex:SetVertexColor(green[1], green[2], green[3])
      b.title:ClearAllPoints(); b.title:SetPoint("TOPLEFT", right and 12 or 78, -14)
      b.line:ClearAllPoints(); b.line:SetPoint("TOPLEFT", right and 12 or 78, -40)
      b.big:ClearAllPoints(); b.big:SetPoint("TOPRIGHT", right and -78 or -12, -14)
    else
      local z = 64 * math.max(0.5, math.min(1.6, a.scale or 1))
      w.tex:SetShown(a.shown ~= false); w.tex:SetSize(d3 and z * 1.3 or z, d3 and z * 1.3 or z)
      w.tex:ClearAllPoints(); w.tex:SetPoint("CENTER", host, "TOP", 0, -72)
      TK.Point(w.tex, 0.5, d3 and 0.35 or 0, d3)
      local hk, ck = math.min(1.1, I.HeadsUp.Cfg().scale or 1), math.min(1.05, I.db.guide.scale or 1)
      w.hud:SetShown(I.HeadsUp.Cfg().shown ~= false); w.hud:SetScale(hk); w.hud:ClearAllPoints(); w.hud:SetPoint("TOP", host, "TOP", 0, -140 / hk)
      w.card:SetShown(I.db.guide.shown ~= false); w.card:SetScale(ck); w.card:ClearAllPoints(); w.card:SetPoint("TOP", host, "TOP", 0, -205 / ck)
    end
  end
  return s
end
I:Command("look", "how the way is shown: bar, dial or windows (the three separate ones)", function(rest)
  rest = trim(rest):lower()
  if rest == "windows" or rest == "old" then rest = "classic" end
  if rest == "" then
    -- (on its own: the next one)
    local at = 1
    for k, s in ipairs(P.STYLES) do if s.id == P.Style() then at = k end end
    rest = P.STYLES[at % #P.STYLES + 1].id
  end
  if not P.SetStyle(rest) then I:Print("/everarrow look bar, dial or windows") return end
  for _, s in ipairs(P.STYLES) do if s.id == rest then I:Print("Shown as: " .. s.label .. ".") end end
end)
-- (Questicus' look was changed: its colours, corners or font)
I:On("PLAYER_LOGIN", function()
  local Q = rawget(_G, "Questicus")
  if type(Q) == "table" and type(Q.On) == "function" then pcall(Q.On, Q, "QC_LOOK", function() if bar or kitUsed then T.Apply(); pcall(P.Apply, P) end end) end
end)
