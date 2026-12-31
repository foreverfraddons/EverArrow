-- EverArrow: the first walk, and small cards that explain a thing the first time it comes up (user 2026-12-28, of four designs: "A & C mix is good I
-- like that"). A new account: hello, a practice walk to a spot near you, the buttons, the look (I.Intro). Later, one at a time: flights, the
-- hearthstone, boats, stairs, herbs and ore, roads, dungeons - each asks one thing and sets it. Accounts from before get neither by themselves:
-- settings > Guide and tips, or /everarrow guide.
-- It comes last of all addons (user 2026-12-28: "Make sure first time setup doesn't fight any of our other addons ... make ever arrow wait till
-- nothings else is setting up, then prompt"): IN.Others.
local I = EverArrow
local T, D, TK, P, TR = I.T, I.Data, I.Track, I.Panel, I.Travel
local K = P.Kit
local IN = {}
I.Intro = IN

-- ------------------------------------------------------------------ the card: a window in the bar's look (the roads question wears it too, Nav.lua)
-- I.Card(name, width) -> f; f.Set{ logo, head, tag, text, task, done, groups = { { items, get, set } }, check = label (-> f.check.on), rows = { { { label, fn, main } } }, foot, quit = { label, fn } }
local PADX = 18
local function tint(o, key) if o.lk ~= key then o.lk = key; K.shade(o) end end
local function button(f)
  local b = CreateFrame("Button", nil, f)
  b.box = K.round(b, "track", 5)
  b.hl = K.round(b, nil, 5, "HIGHLIGHT", 0); b.hl:SetVertexColor(1, 1, 1, 0.12)
  b.label = K.word(b, 14, "text", false, "CENTER"); b.label:SetPoint("CENTER")
  b:SetScript("OnClick", function(s) if s.fn then s.fn() end end)
  return b
end
-- side by side, sharing the width; one under the other where the words are too long for that (another language)
local function spread(list, holder, x0, y, w, h, gap)
  local need = {}
  local sum = 0
  for k, b in ipairs(list) do need[k] = math.ceil(b.label:GetStringWidth() or 0) + 22; sum = sum + need[k] end
  local room = w - gap * (#list - 1)
  if sum > room and #list > 1 then
    for k, b in ipairs(list) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", holder, "TOPLEFT", x0, -(y + (k - 1) * (h + gap))); b:SetSize(w, h) end
    return #list * h + (#list - 1) * gap
  end
  local more, x = (room - sum) / #list, x0
  for k, b in ipairs(list) do
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y); b:SetSize(need[k] + more, h)
    x = x + need[k] + more + gap
  end
  return h
end
function I.Card(name, width)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetFrameStrata("HIGH"); f:SetClampedToScreen(true); f:EnableMouse(true)
  f:SetSize(width, 100)
  K.round(f, "bg", 6, "BACKGROUND", -8); K.round(f, "bg2", 6, "BACKGROUND", -7)
  local inner = width - 2 * PADX
  f.logo = f:CreateTexture(nil, "ARTWORK"); f.logo:SetTexture(I.MEDIA .. "logo"); f.logo:SetSize(320, 80); f.logo:SetPoint("TOP", 0, -14)
  f.head = K.word(f, 18, "gold", true); f.head:SetWordWrap(true)
  f.tag = K.word(f, 12, "dim", false, "RIGHT"); f.tag:SetPoint("TOPRIGHT", -PADX, -19)
  f.text = K.word(f, 14, "text"); f.text:SetWordWrap(true); f.text:SetWidth(inner)
  if f.text.SetSpacing then f.text:SetSpacing(3) end
  f.task = CreateFrame("Frame", nil, f); f.task:SetSize(inner, 36)
  K.round(f.task, "bg", 4)
  f.ring = f.task:CreateTexture(nil, "ARTWORK", nil, 0); f.ring:SetTexture(I.MEDIA .. "dl_ring64"); f.ring:SetSize(20, 20); f.ring:SetPoint("LEFT", 10, 0); f.ring:SetVertexColor(0.373, 0.878, 0.478)
  f.tick = f.task:CreateTexture(nil, "ARTWORK", nil, 1); f.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); f.tick:SetSize(20, 20); f.tick:SetPoint("LEFT", 10, 0)
  f.todo = K.word(f.task, 14, "text"); f.todo:SetPoint("LEFT", 40, 0); f.todo:SetWidth(inner - 50)
  f.foot = K.word(f, 12, "dim")
  f.quit = CreateFrame("Button", nil, f)
  f.quit.label = K.word(f.quit, 12, "dim", false, "RIGHT"); f.quit.label:SetPoint("RIGHT")
  f.quit:SetScript("OnEnter", function(s) tint(s.label, "gold") end); f.quit:SetScript("OnLeave", function(s) tint(s.label, "dim") end)
  f.quit:SetScript("OnClick", function(s) if s.fn then s.fn() end end)
  f.b, f.g = {}, {}
  -- (a box to tick, with its words; empty each time the card is set)
  local function check()
    local c = CreateFrame("Button", nil, f)
    c:SetSize(inner, 24)
    local box = CreateFrame("Frame", nil, c); box:SetSize(20, 20); box:SetPoint("LEFT"); box:EnableMouse(false)
    K.round(box, "track", 4)
    c.tick = box:CreateTexture(nil, "OVERLAY"); c.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); c.tick:SetSize(18, 18); c.tick:SetPoint("CENTER")
    c.label = K.word(c, 14, "text"); c.label:SetPoint("LEFT", 30, 0)
    function c.Put(on) c.on = on and true or false; c.tick:SetShown(c.on) end
    c:SetScript("OnClick", function() c.Put(not c.on) end)
    c:SetScript("OnEnter", function() tint(c.label, "gold") end); c:SetScript("OnLeave", function() tint(c.label, "text") end)
    return c
  end
  function f.Set(o)
    local y = 16
    f.logo:SetShown(o.logo and true or false)
    if o.logo then y = 102 end
    f.tag:SetText(o.tag or "")
    local tw = o.tag and math.ceil(f.tag:GetStringWidth() or 0) + 12 or 0
    f.head:SetJustifyH(o.logo and "CENTER" or "LEFT"); f.head:SetWidth(inner - tw); f.head:SetText(o.head or "")
    f.head:ClearAllPoints(); f.head:SetPoint("TOPLEFT", PADX, -y)
    y = y + (f.head:GetStringHeight() or 20) + 8
    f.text:SetJustifyH(o.logo and "CENTER" or "LEFT"); f.text:SetText(o.text or "")
    f.text:ClearAllPoints(); f.text:SetPoint("TOPLEFT", PADX, -y)
    y = y + (f.text:GetStringHeight() or 17) + 14
    f.task:SetShown(o.task ~= nil)
    if o.task then
      f.todo:SetText(o.task); f.ring:SetShown(not o.done); f.tick:SetShown(o.done and true or false)
      f.task:ClearAllPoints(); f.task:SetPoint("TOPLEFT", PADX, -y)
      y = y + 36 + 10
    end
    for k = 1, math.max(#(o.groups or {}), #f.g) do
      local def, g = o.groups and o.groups[k], f.g[k]
      if def then
        if not g then g = CreateFrame("Frame", nil, f); K.round(g, "bg", 5); g.b = {}; f.g[k] = g end
        local list, cur = {}, def.get()
        for n = 1, math.max(#def.items, #g.b) do
          local it, b = def.items[n], g.b[n]
          if it then
            if not b then b = button(g); b.label:SetShadowColor(0, 0, 0, 0); g.b[n] = b end
            b.on = it.id == cur
            b.label:SetText(it.label); b.box:SetShown(b.on); tint(b.box, "accent"); tint(b.label, b.on and "ink" or "text")
            b.fn = function() def.set(it.id) end
            b:Show(); list[#list + 1] = b
          elseif b then b:Hide() end
        end
        g:ClearAllPoints(); g:SetPoint("TOPLEFT", PADX, -y)
        local gh = spread(list, g, 3, 3, inner - 6, 30, 2) + 6
        g:SetSize(inner, gh); g:Show()
        y = y + gh + 10
      elseif g then g:Hide() end
    end
    if o.check then
      if not f.check then f.check = check() end
      f.check.label:SetText(o.check); f.check.Put(false)
      f.check:SetWidth(math.min(inner, 34 + math.ceil(f.check.label:GetStringWidth() or 0)))
      f.check:ClearAllPoints(); f.check:SetPoint("TOPLEFT", PADX, -y)
      y = y + 24 + 12
    end
    if f.check then f.check:SetShown(o.check ~= nil) end
    local at = 0
    for _, row in ipairs(o.rows or {}) do
      local list = {}
      for _, e in ipairs(row) do
        at = at + 1
        local b = f.b[at]
        if not b then b = button(f); f.b[at] = b end
        b.label:SetText(e[1]); b.fn = e[2]; b.main = e[3] and true or false
        tint(b.box, e[3] and "accent" or "track"); tint(b.label, e[3] and "ink" or "text")
        b.label:SetShadowColor(0, 0, 0, e[3] and 0 or 0.8)
        b:Show(); list[#list + 1] = b
      end
      y = y + spread(list, f, PADX, y, inner, 34, 8) + 8
    end
    for k = at + 1, #f.b do f.b[k]:Hide() end
    f.foot:SetText(o.foot or ""); f.foot:SetShown(o.foot ~= nil)
    f.quit:SetShown(o.quit ~= nil)
    if o.quit then f.quit.label:SetText(o.quit[1]); f.quit.fn = o.quit[2]; f.quit:SetSize(math.ceil(f.quit.label:GetStringWidth() or 0) + 4, 20) end
    if o.foot or o.quit then
      local qw = o.quit and f.quit:GetWidth() + 12 or 0
      f.foot:SetWidth(inner - qw)
      f.foot:ClearAllPoints(); f.foot:SetPoint("TOPLEFT", PADX, -(y + 6))
      f.quit:ClearAllPoints(); f.quit:SetPoint("TOPRIGHT", -PADX, -(y + 2))
      y = y + 24
    end
    f:SetHeight(y + 8)
    -- (the colours and corners as they are now: Questicus' look can have been changed since)
    return f
  end
  f:Hide()
  return f
end

-- ------------------------------------------------------------------ whose turn it is
local function shown(f) return type(f) == "table" and type(f.IsShown) == "function" and not (f.IsForbidden and f:IsForbidden()) and f:IsShown() and true or false end
-- windows of the first login: known by name (his own addons and others), and any whose name says so
local KNOWN = { "QuesticusSurvey", "QuesticusWelcome", "QuesticusNews", "EyeKneedIntro", "EyeKneedIntroShade", "CC_BOABIntro", "CC_TourGlow", "Toque_Setup", "MeFirstSetup", "WuberQuickSetupFrame",
  "WelcomeMatScreen", "MovieFrame", "CinematicFrame" }
local WORDS = { "setup", "intro", "tour", "welcome", "tutorial", "onboard", "survey", "wizard", "firsttime", "firstrun" }
-- (up for longer than this it isn't a setup: a window you keep open, a watermark)
local KEPT = 600
local since = {}
local function named(f)
  if type(f) ~= "table" or f.IsForbidden and f:IsForbidden() or type(f.GetName) ~= "function" then return nil end
  local n = f:GetName()
  if type(n) ~= "string" or I.Secret(n) or n:find("^EverArrow") or n:find("^WelcomeMat") then return nil end
  local l = n:lower()
  for _, w in ipairs(WORDS) do if l:find(w, 1, true) then return n end end
end
-- -> its name, if it's a setup that is up now
local function setting(f, now)
  if shown(f) then
    local n = named(f)
    if n then since[n] = since[n] or now; if now - since[n] < KEPT then return n end end
  elseif next(since) then local n = named(f); if n then since[n] = nil end end
end
-- an addon's own word: true while its first-time guide is open or still to come (Questicus has it). Not for ever, should it never end
local ASK = { "Questicus", "EyeKneed", "CommandCenter", "HealAssist", "PsstMessenger", "Toque", "WelcomeMat", "TheCollective", "SecondNature", "LeaderLockbox", "AltOrders" }
local TRUST = 240
local trust = {}
-- -> the name of what is setting up now, or nil (d: the seconds since it was asked last)
function IN.Others(d)
  for _, n in ipairs(KNOWN) do if shown(rawget(_G, n)) then return n end end
  for _, n in ipairs(ASK) do
    local A = rawget(_G, n)
    if type(A) == "table" and type(A.SetupBusy) == "function" and (trust[n] or 0) < TRUST then
      local ok, busy = pcall(A.SetupBusy, A)
      if ok and busy == true then trust[n] = (trust[n] or 0) + (d or 0) return n end
    end
  end
  -- (EyeKneed's waits a few seconds after Questicus': it says so)
  local E = rawget(_G, "EyeKneed")
  local EI = type(E) == "table" and rawget(E, "Intro")
  if type(EI) == "table" and rawget(EI, "waiting") and (trust.eye or 0) < TRUST then trust.eye = (trust.eye or 0) + (d or 0) return "EyeKneed" end
  if UIParent.GetChildren then
    local now = GetTime()
    local ok, all = pcall(function() return { UIParent:GetChildren() } end)
    -- (each on its own: one that can't be asked is skipped, it doesn't stop the rest)
    for _, f in ipairs(ok and all or {}) do
      local fine, n = pcall(setting, f, now)
      if fine and n then return n end
    end
  end
end
-- something else has the screen: a fight, a film, the layout mode
local fight                                  -- (a fight is starting this very moment: the game says so a little later)
local function covered()
  if fight or I.InCombat() or not UIParent:IsVisible() or I.OnTaxi() then return true end
  if InCinematic and InCinematic() then return true end
  if I.Layout and I.Layout.Active and I.Layout:Active() then return true end
  if UnitIsDeadOrGhost then local ok, v = pcall(UnitIsDeadOrGhost, "player"); if ok and not I.Secret(v) and v then return true end end
  return false
end

-- ------------------------------------------------------------------ where the card stands: under the bar or the dial, over it where there is no room
local card, hello
local function place(f)
  f:ClearAllPoints()
  if not P.On() then f:SetPoint("CENTER", UIParent, "CENTER", 340, 40) return end
  local b = P.Frame()
  -- (never shown yet: it has no spot)
  if not IN.placed then IN.placed = true; if not P.preview then P:Apply() end end
  local k = (b:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  local low = (b:GetBottom() or 400) * k
  if low - 12 - f:GetHeight() > 8 or low > (UIParent:GetHeight() or 768) / 2 then f:SetPoint("TOP", b, "BOTTOM", 0, -12) else f:SetPoint("BOTTOM", b, "TOP", 0, 12) end
end
local function say(o)
  if not card then card = I.Card("EverArrowCard", 400); K.Use() end
  card.Set(o)
  place(card)
  card:Show()
end
local function put(o)
  if not hello then hello = I.Card("EverArrowHello", 430); hello:SetPoint("CENTER", 0, 90); K.Use() end
  hello.Set(o); hello:Show()
end
local function away() if card then card:Hide() end if hello then hello:Hide() end end

-- ------------------------------------------------------------------ the first walk
local SRC = "EverArrow guide"
local at, hidden                             -- the page (0 to 4), and whether it stepped aside
local walk                                   -- { k = "look" / "go" / "there" / "none", pt }
local eye
local function store() I.db.intro = type(I.db.intro) == "table" and I.db.intro or {}; local s = I.db.intro; if type(s.seen) ~= "table" then s.seen = {} end return s end
IN.Store = store
local function drop() if walk and walk.pt then I:ClearTarget(SRC, true) end walk = nil end
-- a spot some 30 yards off that can be walked to nearly straight, before you if possible
local function spot(here)
  local face = GetPlayerFacing and GetPlayerFacing()
  if type(face) ~= "number" or I.Secret(face) then face = 0 end
  for _, r in ipairs({ 30, 22, 40 }) do
    for _, a in ipairs({ 0, 30, -30, 60, -60, 100, -100, 140, -140, 180 }) do
      local t = face + math.rad(a)
      local to = { i = here.i, x = here.x + math.cos(t) * r, y = here.y + math.sin(t) * r }
      local ok, p, len = pcall(I.Nav.MeshPath, here, to)
      if ok and p and type(len) == "number" and len <= r * 1.3 + 4 then return to end
    end
  end
end
local function lead(mine, pt)
  -- (stepped aside meanwhile: it starts anew when the card is back)
  if walk ~= mine or hidden then return end
  if not pt then mine.k = "none"; IN.Draw() return end
  mine.pt, mine.k = pt, "go"
  local ok = I:SetTarget({ source = SRC, i = pt.i, wx = pt.x, wy = pt.y, title = "Practice walk", mode = "waypoint", priority = 101, quiet = true, nopin = I:TargetOf("pin") ~= nil or nil })
  if not ok then mine.k, mine.pt = "none", nil end
  IN.Draw()
end
local function startWalk()
  drop()
  local mine = { k = "look", t = 0 }
  walk = mine
  local here = D:PlayerPos()
  local inside = IsInInstance and IsInInstance()
  if not here or inside or not (I.Nav and I.Nav.MeshPath) then mine.k = "none" return end
  local from = { i = here.i, x = here.x, y = here.y, z = here.z, fz = here.fz }
  if I.Nav.bgFrame then I.Nav.BackgroundDo("guide:spot", function() local pt = spot(from); I.After(0, function() lead(mine, pt) end) end, { gone = function() return walk ~= mine end })
  else lead(mine, spot(from)) end
end
-- small, medium, large: of whichever way it's shown
local SIZES = { { id = 1, label = "Small" }, { id = 2, label = "Medium" }, { id = 3, label = "Large" } }
local OF = { on = { 0.6, 0.8, 1 }, classic = { 0.8, 1, 1.25 } }
local function size() local v, l = P.On() and P.Scale() or I.db.arrow.scale or 1, P.On() and OF.on or OF.classic; for k, s in ipairs(l) do if math.abs(v - s) < 0.01 then return k end end end
local function setSize(k)
  if P.On() then P.SetScale(OF.on[k]) return end
  local v = OF.classic[k]
  I.db.arrow.scale, I.db.guide.scale, I.HeadsUp.Cfg().scale = v, v, v
end
-- the button with the timetable of the boats, zeppelins and the tram
local RIDES = "A button can show where they all are and when they come and leave. Point at it for the timetable, click a dock and the arrow leads you there. Drag it where you like."
local PLACES = { { id = "minimap", label = "On the minimap" }, { id = "screen", label = "On the screen" }, { id = "off", label = "No button" } }
-- (the example is put away, the change made, and shown again: it can be another window now)
local function relook(fn) P:Guide(false); fn(); P:Apply(); P:Guide(true); IN.Draw() end

local function finish()
  local s = store()
  s.done, s.at = true, nil
  at, hidden = nil, nil
  drop(); P:Guide(false); away()
  IN.last = GetTime()
  if TK.UpdateArrow then pcall(TK.UpdateArrow) end
  IN.Watch()
end
IN.Finish = finish
function IN.Go(n)
  if n > 4 then return finish() end
  local was = at
  at, hidden = n, nil
  store().at = n
  if was == 1 and n ~= 1 or n == 0 then drop() end
  if n == 1 and (was ~= 1 or not walk) then startWalk() end
  P:Guide(n == 2 or n == 3)
  IN.pointed = nil
  IN.Draw()
  IN.Watch()
end
function IN.Draw()
  if not at or hidden then return end
  away()
  local skip = { "Skip the walk", finish }
  local back = function() IN.Go(at - 1) end
  local on = function() IN.Go(at + 1) end
  if at == 0 then
    put({ logo = true, head = "Let's take a short walk", text = "Follow the arrow once and pick how it looks. The rest is explained when you get to it: flights, zeppelins, dungeons.",
      rows = { { { "Show me (1 min)", on, true } }, { { "Just pick the look", function() IN.Go(3) end }, { "I know my way", finish } } } })
  elseif at == 1 then
    local k = walk and walk.k or "none"
    local there = k == "there"
    -- (no walk: the example shows what it's about)
    if k == "none" and not P.guiding then P:Guide(true) end
    say({ tag = "Step 1 of 4", head = there and "You made it" or "Follow the arrow",
      text = there and "That is all there is to it. Quests, map pins and vendors all work the same way."
        or k == "none" and "It points the way you have to go, round walls and over bridges, and tips up or down with the way. (There is no room for a practice walk here.)"
        or "It points the way you have to go, round walls and over bridges. When it tips up or down, so does the way.",
      task = k == "look" and "Looking for a spot near you..." or k ~= "none" and "Walk to where it points" or nil, done = there,
      rows = { { { "Back", back }, { "Next", on, there or k == "none" } } }, quit = not there and skip or nil })
  elseif at == 2 then
    local three = not P.On()
    say({ tag = "Step 2 of 4", head = "If you want something else",
      text = three and "On the step card: Skip step goes on to the next thing, Re-route looks for another way. Shift + right-click the arrow to stop."
        or "Point at it and its buttons appear: skip a step, look for a new way, or stop.",
      task = not three and "Point at the example" or nil, done = IN.pointed,
      rows = { { { "Back", back }, { "Next", on, three or IN.pointed } } }, quit = skip })
  elseif at == 3 then
    say({ tag = "Step 3 of 4", head = "How should it look?", text = "It changes right away. You can drag it anywhere on your screen.",
      groups = { { items = P.STYLES, get = P.Style, set = function(id) relook(function() P.SetStyle(id) end) end }, { items = SIZES, get = size, set = function(id) relook(function() setSize(id) end) end } },
      rows = { { { "Back", back }, { "Next", on, true } } } })
  else
    -- (Public Transportation; in the middle, above where its button comes: user 2026-12-29 "make sure public transportation module is covered in first time setup")
    local PT = I.PublicTransportation
    put({ tag = "Step 4 of 4", head = "Boats, zeppelins and the tram", text = RIDES, foot = "Later: Settings > Public Transportation",
      groups = { { items = PLACES, get = PT.Where, set = function(id) PT.Put(id); IN.Draw() end } },
      rows = { { { "Back", back }, { "Start playing", function() store().seen.transport = true; on() end, true } } } })
  end
end
function IN.Active() return at ~= nil end
function IN.Page() return at, walk and walk.k end
-- (asked by hand: at once, whatever was done before)
function IN.Start()
  if I.InCombat() then I:Print("Not in a fight - try again after it.") return end
  if I.Settings and I.Settings.IsOpen() then I.Settings.Close() end
  IN.waiting = nil
  IN.CloseTip()
  IN.Go(0)
end
-- for other addons (EverArrow:SetupBusy()): only while it's on the screen - it waits for them, not the other way round
function I:SetupBusy() return at ~= nil and not hidden end

-- ------------------------------------------------------------------ the cards that come as you go
local function step()
  local _, route, idx = I.Guide:Describe()
  return route and route.steps and route.steps[idx], route, idx
end
local function dungeonMap() local S = I.Dungeon and I.Dungeon.State(); return S and I.DROOMS and I.DROOMS[S.inst] and S or nil end
local function mapKey() local k = GetBindingKey and GetBindingKey("TOGGLEWORLDMAP"); return type(k) == "string" and not I.Secret(k) and k ~= "" and k or "M" end
IN.TIPS = {
  { id = "fly", name = "Flights", head = "Flying is faster here", text = "What should happen when you open the flight map?", foot = "Hold Shift there to choose yourself",
    opts = { "Show a button", "Fly by itself", "Nothing" }, ids = { "button", "auto", "off" },
    get = function() return I.Fly.Mode() end, set = function(v) I.db.fly = v end,
    when = function() return not I.OnTaxi() and I.Fly.Wanted() ~= nil end },
  { id = "hearth", name = "Hearthstone", head = "Your hearthstone is the fastest way", text = "Click its picture to use it, it never goes off by itself. Should EverArrow count on it?",
    opts = { "Yes", "Not for 30 min", "Never" }, ids = { "on", "now", "off" },
    get = function() return TR:HearthOff() or "on" end,
    set = function(v) if v == "now" then TR:HearthNotNow() elseif (TR:HearthOff() or "on") ~= v then TR:SetHearth(v == "on") end end,
    when = function() local s = step(); return s ~= nil and s.type == "hearth" and not s.spell end },
  { id = "ship", name = "Boats, zeppelins", head = "It knows the timetable", text = "The time counts down to the next one. Want a sound just before it comes and leaves?",
    opts = { "Yes, warn me", "No sound" }, ids = { true, false },
    get = function() return I.db.shipAlarm ~= false end, set = function(v) I.db.shipAlarm = v end,
    when = function() local s = step(); return s ~= nil and s.type == "ride" and s.ship ~= nil and I.Ships ~= nil and (I.Ships.At(s.ship.id, s.ship.from) or {}).sure == true end },
  -- (whoever skipped that page of the first walk, or took it before there was one)
  { id = "transport", name = "Public Transportation", head = "Boats, zeppelins and the tram", text = RIDES,
    opts = { "On the minimap", "On the screen", "No button" }, ids = { "minimap", "screen", "off" },
    get = function() return I.PublicTransportation.Where() end, set = function(v) I.PublicTransportation.Put(v) end,
    when = function() return not I.PublicTransportation.On() and I.PublicTransportation.Now() ~= nil end },
  { id = "stairs", name = "Stairs and lifts", head = "This place has floors", text = "Stairs and lifts are steps of their own. They are on your maps too.",
    opts = { "Got it", "Hide them on maps" }, ids = { true, false },
    get = function() return I.db.stairs ~= false end, set = function(v) I.db.stairs = v; if I.FloorPins then I.FloorPins:Refresh() end end,
    when = function() local k = TK:Current() and TK.st.k; return k == "stairs" or k == "lift" end },
  { id = "herbs", name = "Herbs and ore", head = "You can gather this", text = "EverArrow lights up herbs and ore, only on characters who can gather them.",
    opts = { "Light them up", "No, thanks" }, ids = { true, false },
    get = function() local c = I.Glow.cats(); return c.herb ~= false or c.ore ~= false end, set = function(v) local c = I.Glow.cats(); c.herb, c.ore = v, v end,
    when = function()
      if not I.Glow.Active() then return false end
      local p = I.Glow.Professions()
      if not (p and (p.herb or p.ore)) then return false end
      local ok, cat = pcall(I.Glow.Classify)
      return ok and (cat == "herb" and p.herb or cat == "ore" and p.ore) and true or false
    end },
  { id = "roads", name = "Roads", head = "Along the road, or straight there?", text = "The road is safer, but often longer.",
    opts = { "Ask me each time", "Always roads", "Straight" }, ids = { "ask", "always", "never" },
    get = function() return I.db.roads or "ask" end, set = function(v) if v ~= (I.db.roads or "ask") then I.db.roads = v; I.Nav.RoadsChanged() end end,
    when = function() return false end },              -- (it comes with the question itself: IN.RoadsTip)
  { id = "dungeon", name = "Dungeons", head = "Dungeons have a map",
    text = function() return ("Press %s. Click a boss for his loot, a quest to focus it. It works out where you are from what you loot and kill. Want it see-through on your screen as well?"):format(mapKey()) end,
    opts = { "Yes, show me", "Only on the map" }, ids = { true, false },
    get = function() return I.DungeonGlass.On() end, set = function(v) I.DungeonGlass.Set(v) end,
    when = function() return dungeonMap() ~= nil end },
}
local BY = {}
for _, d in ipairs(IN.TIPS) do BY[d.id] = d end
-- what it's set to now, in words
function IN.Now(id) local d = BY[id]; local v = d.get(); for k, x in ipairs(d.ids) do if x == v then return d.opts[k] end end return d.opts[1] end
local GAP, FIRST = 300, 60                   -- seconds between two cards; after logging in or the walk
local tip                                    -- { d, forced, t = when, out = seconds its moment has been over }
function IN.Tip() return tip and tip.d.id end
-- (answered: one closed without an answer tells whoever asked for it)
function IN.CloseTip(answered)
  local was = tip
  tip = nil
  if was then IN.last = GetTime(); if not at and card then card:Hide() end end
  if was and was.gone and answered ~= true then was.gone() end
  return was
end
local function answer(k)
  local was = IN.CloseTip(true)
  if not was then return end
  store().seen[was.d.id] = true
  local ok, e = pcall(was.d.set, was.d.ids[k])
  if not ok then I:Debug(e) end
  if was.after then was.after(was.d.ids[k]) end
  if I.Settings and I.Settings.IsOpen() then I.Settings.Refresh() end
end
local function noMore()
  local was = IN.CloseTip(true)
  store().tips = false
  if was and was.after then was.after() end
  I:Print("No more tips. Settings > Guide and tips turns them on again.")
end
local function draw(d)
  local row = {}
  for k, l in ipairs(d.opts) do row[k] = { l, function() answer(k) end, k == 1 } end
  -- (asked for in the settings: no word about how often, and a way out that leaves everything as it is)
  local f = tip and tip.forced
  say({ tag = not f and "New" or nil, head = d.head, text = type(d.text) == "function" and d.text() or d.text, rows = { row }, foot = d.foot or not f and "You only see this once" or nil,
    quit = f and { "Close", function() IN.CloseTip() end } or { "No more tips", noMore } })
end
function IN.ShowTip(id, forced, after, gone)
  local d = BY[id]
  if not d or at then return false end
  if tip then IN.CloseTip() end
  tip = { d = d, forced = forced, after = after, gone = gone, out = 0 }
  draw(d)
  IN.Watch()
  return true
end
local function tipsOn() return store().tips ~= false and store().done == true end
IN.TipsOn = tipsOn
function IN.SetTips(on) store().tips = on; if not on then IN.CloseTip() end IN.Watch() end
local function left() for _, d in ipairs(IN.TIPS) do if not store().seen[d.id] then return true end end return false end
-- the screen is free for one: no other window of ours or of an addon that asks something
local function free()
  return not covered() and not at and not IN.waiting and not (I.Settings and I.Settings.IsOpen()) and not shown(rawget(_G, "WorldMapFrame")) and not shown(rawget(_G, "QuesticusAsk"))
end
-- (Nav.lua: the question about the roads is about to come) -> true: the card comes first, and asks it afterwards where you want to be asked
function IN.RoadsTip(ask, gone)
  local function after(v) if v == nil or v == "ask" then ask() end end
  -- (still up for the walk before this one: it asks for this one now)
  if tip and tip.d.id == "roads" and not tip.forced then
    local was = tip.gone
    tip.after, tip.gone = after, gone
    if was then was() end
    return true
  end
  if not tipsOn() or store().seen.roads or tip or not free() or IN.Others(0) then return false end
  return IN.ShowTip("roads", false, after, gone)
end

-- ------------------------------------------------------------------ the watch: only while there is something to wait for
local QUIET, AFTER = 20, 120                 -- seconds with nothing in the way; after another addon's setup, so they don't come back to back
local last                                   -- the card whose moment it was a second ago
local function tour(d)
  if at == 1 and walk and walk.k == "go" then
    local t, here = I:TargetOf(SRC), D:PlayerPos()
    if here then walk.lost = nil end
    local near = here and here.i == walk.pt.i and D.Dist(here, walk.pt) or nil
    if not t or t.done and t.doneWhy ~= "arrived" then walk.k = "none"; I:ClearTarget(SRC, true); IN.Draw()
    elseif t.done or near and near < 4 then walk.k = "there"; I:ClearTarget(SRC, true); IN.Draw()
    -- (no position for a moment: wait for it)
    elseif not here and (walk.lost or 0) < 10 then walk.lost = (walk.lost or 0) + d
    -- (gone somewhere else meanwhile: a new spot)
    elseif not near or near > 150 then startWalk(); IN.Draw() end
  elseif at == 1 and walk and walk.k == "look" then
    walk.t = walk.t + d
    if walk.t > 6 then walk.k = "none"; IN.Draw() end
  elseif (at == 2 or at == 3) and not IN.pointed and P.On() and P.GuideDraw() then
    IN.pointed = true
    if at == 2 then IN.Draw() end
  elseif P.guiding then P.GuideDraw() end
end
local function tips(d)
  if tip then
    if tip.forced then if covered() then IN.CloseTip() end return end
    local gone = covered() or tip.d.id == "roads" and not TK:Current() or tip.d.id ~= "roads" and not tip.d.when()
    tip.out = gone and tip.out + d or 0
    -- (its moment is over: next time. Three times left unanswered: it isn't wanted)
    if covered() or tip.out > 5 then
      local s = store()
      s.left = type(s.left) == "table" and s.left or {}
      s.left[tip.d.id] = (s.left[tip.d.id] or 0) + 1
      if s.left[tip.d.id] >= 3 then s.seen[tip.d.id] = true end
      IN.CloseTip()
    end
    return
  end
  local now = GetTime()
  if now - (IN.last or 0) < (IN.lastTip and GAP or FIRST) or not free() then last = nil return end
  for _, x in ipairs(IN.TIPS) do
    if not store().seen[x.id] then
      local ok, yes = pcall(x.when)
      if ok and yes then
        if last ~= x.id then last = x.id elseif not IN.Others(d) then last = nil; IN.lastTip = true; IN.ShowTip(x.id) end
        return
      end
    end
  end
  last = nil
end
local function tick(d, sec)
  if at then
    if covered() or sec and IN.Others(sec) then
      if not hidden then
        hidden = true
        away(); P:Guide(false)
        if walk and walk.pt then I:ClearTarget(SRC, true) end
      end
    elseif hidden and sec then
      hidden = nil
      if at == 1 and walk and (walk.k == "go" or walk.k == "look") then startWalk() end
      P:Guide(at == 2 or at == 3)
      IN.Draw()
    elseif not hidden then tour(d) end
    return
  end
  if not sec then return end
  if IN.waiting then
    if covered() then IN.quiet = 0 return end
    if IN.Others(sec) then IN.quiet, IN.busy = 0, true return end
    IN.quiet = (IN.quiet or 0) + sec
    if IN.quiet < (IN.busy and AFTER or QUIET) then return end
    IN.waiting = nil
    if not store().done then IN.Go(math.max(0, math.min(4, math.floor(tonumber(store().at) or 0)))) end
    return
  end
  if tip or tipsOn() and left() then tips(sec) else eye:Hide() end
end
function IN.Watch()
  if not eye then
    eye = CreateFrame("Frame")
    eye.t, eye.n = 0, 0
    eye:SetScript("OnUpdate", function(s, el)
      s.t = s.t + (el or 0)
      if s.t < 0.25 then return end
      local d = s.t
      s.t, s.n = 0, s.n + d
      -- (about once a second: how long it was since the last time)
      local sec = s.n >= 0.99 and s.n or nil
      if sec then s.n = 0 end
      local ok, e = pcall(tick, d, sec)
      if not ok then I:Debug(e) end
    end)
  end
  eye:Show()
end
I:On("PLAYER_REGEN_DISABLED", function() if at or tip then fight = true; pcall(tick, 0, 0); fight = nil end end)
I:On("IN_READY", function()
  IN.last = GetTime()
  local s = store()
  if not s.done then IN.waiting, IN.quiet = true, 0 end
  if not s.done or tipsOn() and left() then IN.Watch() end
end)
I:Command("guide", "the first walk again: how the arrow works, and how it looks", function() IN.Start() end)
