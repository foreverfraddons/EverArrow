-- EverArrow "Guide me": the fastest way to the target as steps, shown ONE at a time on a small card
-- (like Questicus' guide): go to the flight master, fly to ..., take the zeppelin, use your
-- hearthstone, go to <who you need>. Each step ticks itself off; the card goes away when you arrive.
-- I:Go(candidate, mode) starts either this ("guide") or the plain waypoint ("waypoint").
local I = EverArrow
local T, D = I.T, I.Data
local TK, TR = I.Track, I.Travel
local G = {}
I.Guide = G
-- (the step card can be turned off in the settings: "Show the step card")
-- (nor beside the bar, the dial or the ring - Panel.lua)
local function panelOn() return I.Panel ~= nil and I.Panel.On() end
local function cardOn() return not (I.db and I.db.guide and I.db.guide.shown == false) and not panelOn() end

local card, hsBtn
local cur                       -- { c = candidate, label, route, idx }
local wasOnTaxi

local STEP_ICON = {
  walk = "Interface\\Icons\\Ability_Rogue_Sprint",
  fly = "Interface\\Icons\\Ability_Mount_Wyvern_01",
  ride = "Interface\\Icons\\INV_Misc_Spyglass_02",
  hearth = "Interface\\Icons\\INV_Misc_Rune_01",
  done = "Interface\\RaidFrame\\ReadyCheck-Ready",
}

-- ------------------------------------------------------------------ the card
-- the hearthstone, to click: a secure button of its own (not a child of the card, so the card can
-- still open and close in a fight), laid over the card's icon. Made, moved, shown and hidden only
-- out of combat.
local function makeHearth()
  hsBtn = CreateFrame("Button", "EverArrowHearthButton", UIParent, "SecureActionButtonTemplate")
  hsBtn:SetSize(44, 44)
  hsBtn:SetFrameStrata("HIGH")
  hsBtn:RegisterForClicks("AnyUp", "AnyDown")
  hsBtn:SetAttribute("type", "item")
  hsBtn:SetAttribute("item", "item:" .. TR.HS_ITEM)
  local hl = hsBtn:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.25)
  hsBtn:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:SetText(I.Tr("Click: use your Hearthstone"), 1, 1, 1)
    GameTooltip:Show()
  end)
  hsBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hsBtn:Hide()
end
local function placeHearth()
  if I.InCombat() then return end
  local s = cur and cur.route and cur.route.steps[cur.idx]
  if not hsBtn then
    if not (s and s.type == "hearth") then return end
    makeHearth()
  end
  -- (on the picture of a button on the bar, the dial or beside the ring; else over the card's icon)
  local spot = panelOn() and I.Panel.HearthSpot() or nil
  if spot and not (spot:GetLeft() and spot:GetTop()) then spot = nil end
  if s and s.type == "hearth" and (spot or card and card:IsShown() and card:GetLeft()) then
    -- (the hearthstone, or the spell that takes you there: Astral Recall, a mage's teleport)
    hsBtn:SetAttribute("type", s.spell and "spell" or "item")
    hsBtn:SetAttribute("spell", s.spell)
    hsBtn:ClearAllPoints()
    local on = spot or card
    local sc = on:GetEffectiveScale() / UIParent:GetEffectiveScale()
    hsBtn:SetScale(sc)
    if spot then hsBtn:SetSize(spot:GetWidth(), spot:GetHeight()) else hsBtn:SetSize(44, 44) end
    local by = spot and 0 or 10
    hsBtn:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", on:GetLeft() + by, on:GetTop() - by)
    hsBtn:Show()
  else
    hsBtn:Hide()
  end
end
G.PlaceHearth = placeHearth
local SKIP_TIP = "Done already, or you'd rather do it another way: on to the next step."
-- (user 2026-12-25: "on a hearth stone step card, add button to say you don't want to use your hearth stone and then guide them the
-- quickiest way possible without the hearthstone")
local NOHS_TIP = "Keep it for later: the quickest way there without your hearthstone or a teleport, with the flights and ships you have. For 30 minutes; EverArrow's settings turn it off for good."
G.NOHS_TIP = NOHS_TIP
-- the flight you're on (the one picked at the flight master, or what was worked out here)
function G.Flight() return TR.flight or (I.OnTaxi() and cur and cur.air) or nil end
local function build()
  local cfg = I.db.guide
  local f = CreateFrame("Frame", "EverArrowGuide", UIParent)
  card = f
  f:SetSize(310, 84)
  f:SetScale(cfg.scale or 1)
  f:SetFrameStrata("MEDIUM")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  T.Place(f, cfg.at, "TOP", 0, -150)
  -- (the arrow sits beside this card while it's up: Track.lua)
  f:SetScript("OnShow", function() if I.Track and I.Track.PlaceArrow then I.Track:PlaceArrow() end end)
  f:SetScript("OnHide", function() if I.Track and I.Track.PlaceArrow then I.Track:PlaceArrow() end end)
  f:SetScript("OnDragStart", function(s) if not I.Panel.Locked() then s.moving = true; s:StartMoving() end end)      -- (one lock for it and the arrow)
  f:SetScript("OnDragStop", function(s) if not s.moving then return end s.moving = nil; s:StopMovingOrSizing(); cfg.at = T.SaveSpot(s); placeHearth() end)
  T.Panel(f)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(44, 44)
  f.icon:SetPoint("TOPLEFT", 10, -10)
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f.head = T.Text(f, 10, T.c.dim)
  f.head:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, 1)
  f.head:SetPoint("RIGHT", f, "RIGHT", -64, 0)
  f.head:SetWordWrap(false)
  f.count = T.Text(f, 10, T.c.dim)
  f.count:SetPoint("TOPRIGHT", -30, -9)
  f.count:SetJustifyH("RIGHT")
  f.text = T.Text(f, 13, T.c.gold)
  f.text:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -3)
  f.text:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  f.text:SetWordWrap(true)
  f.text:SetMaxLines(2)
  f.sub = T.Text(f, 11, T.c.text)
  f.sub:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 64, 9)
  f.sub:SetPoint("RIGHT", f, "RIGHT", -138, 0)
  f.sub:SetWordWrap(false)
  -- when the boat or zeppelin is there (Ships.lua): a line of its own, the card a little taller for it
  f.ship = T.Text(f, 12, T.c.text)
  f.ship:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 64, 30)
  f.ship:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  f.ship:SetWordWrap(false)
  f.ship:Hide()
  local close = CreateFrame("Button", nil, f)
  close:SetSize(18, 18)
  close:SetPoint("TOPRIGHT", -6, -6)
  close.x = T.Text(close, 14, T.c.dim)
  close.x:SetPoint("CENTER")
  close.x:SetText("x")
  close:SetScript("OnEnter", function(s) s.x:SetTextColor(1, 0.4, 0.35) end)
  close:SetScript("OnLeave", function(s) s.x:SetTextColor(T.rgba(T.c.dim)) end)
  -- (the first walk shows an example: its buttons do nothing to what really leads)
  local function example() return I.Panel and I.Panel.guiding end
  close:SetScript("OnClick", function() if not example() then TK:Stop("you") end end)
  f.skip = T.Button(f, "Skip step", 62, 18)
  f.skip:SetPoint("BOTTOMRIGHT", -8, 7)
  f.skip.tip = SKIP_TIP
  f.skip:SetScript("OnClick", function() if not example() then G:Next(true) end end)
  -- the flight's progress (only while in the air)
  f.bar = CreateFrame("Frame", nil, f)
  f.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 64, 30)
  f.bar:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  f.bar:SetHeight(6)
  f.bar.bg = f.bar:CreateTexture(nil, "BACKGROUND")
  f.bar.bg:SetAllPoints()
  f.bar.bg:SetColorTexture(0, 0, 0, 0.45)
  f.bar.fill = f.bar:CreateTexture(nil, "ARTWORK")
  f.bar.fill:SetPoint("TOPLEFT"); f.bar.fill:SetPoint("BOTTOMLEFT")
  f.bar.fill:SetWidth(1)
  f.bar.fill:SetColorTexture(T.rgba(T.c.gold))
  f.bar:Hide()
  f.redo = T.Button(f, "Re-route", 58, 18)
  f.redo:SetPoint("RIGHT", f.skip, "LEFT", -4, 0)
  f.redo.tip = "Work the way out again from where you are now."
  f.redo:SetScript("OnClick", function() if not example() then G:Replan(true) end end)
  f:Hide()
end

local function paint()
  if not (card and cur) then return end
  local steps = cur.route.steps
  local s = steps[cur.idx]
  if not s then return end
  card.icon:SetTexture(STEP_ICON[s.type] or STEP_ICON.walk)
  card.head:SetText("EverArrow: " .. (cur.c.name or ""))
  card.count:SetText(#steps > 1 and (cur.idx .. " / " .. #steps) or "")
  local f = TR.flight or (I.OnTaxi() and cur.air) or nil
  if s.type == "fly" and f and f.name then
    card.text:SetText("In flight to " .. (f.name:match("^(.-),") or f.name))
  elseif s.type == "fly" and f and s.node and s.node.name then
    card.text:SetText("In flight to " .. (s.node.name:match("^(.-),") or s.node.name))
  else
    card.text:SetText(s.text or "")
  end
  card.bar:SetShown(s.type == "fly" and f ~= nil and f ~= false)
  local hearth = s.type == "hearth"
  card.skip:SetText(hearth and (s.spell and "Not this time" or "No hearthstone") or "Skip step")
  card.skip:SetWidth(hearth and 100 or 62)
  card.skip.tip = hearth and NOHS_TIP or SKIP_TIP
  card.skip:SetShown(cur.idx < #steps)
  card.redo:SetShown(not hearth)
  placeHearth()
end
local function clock(s) s = math.max(0, math.floor(s + 0.5)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end
-- the ship: how long till it's there, and whether you make it (the short words go under the arrow too, card or none)
local function shipLine()
  G.shipText = nil               -- (for Panel.lua)
  local s = cur and cur.route.steps[cur.idx]
  if not s then return nil end
  local here = D:PlayerPos()
  local line, how, short
  local ship = s.ship
  if not ship then local nx = cur.route.steps[cur.idx - 1]; ship = I.Ships and I.Ships.Aboard() and nx and nx.ship or nil end
  if ship and I.Ships and not I.OnTaxi() then
    local walk
    if s.type == "walk" and s.ship and here and here.i == s.to.i then
      local d = D.Dist(here, s.to)
      walk = d > 25 and d * 1.25 / TR.Speed() or nil
    end
    local ok, a, b, c = pcall(I.Ships.Line, ship, walk)
    if ok then line, how, short = a, b, c end
  end
  local a = TK:Current()
  if a then a.note = short end
  G.shipText = line
  return line, how
end
-- the line under the step: how far, or what the step says to do
local function paintSub()
  if not (card and card:IsShown() and cur) then if cur then shipLine() end return end
  local s = cur.route.steps[cur.idx]
  if not s then return end
  local here = D:PlayerPos()
  local txt
  -- (the flight picked at a flight master - Travel.lua - or what the card worked out itself: cur.air)
  local f = TR.flight or (I.OnTaxi() and cur.air) or nil
  if f and s.type == "fly" then
    local el = GetTime() - f.start
    local w = card.bar:GetWidth() or 0
    if f.secs then
      local p = math.min(1, el / f.secs)
      card.bar.fill:SetWidth(math.max(1, w * p))
      local left = f.secs - el
      if f.exact then
        txt = left > 0 and (clock(left) .. " left") or "Landing..."
      else
        txt = (left > 0 and ("about " .. I.Time(left) .. " left") or "Landing soon") .. (f.guess and "" or "  -  timing this flight")
      end
    else
      -- how long it takes isn't known: the bar fills over and over, the clock counts up
      card.bar.fill:SetWidth(math.max(1, w * ((el % 8) / 8)))
      txt = "In the air " .. clock(el) .. (f.guess and "  -  next step when you land" or "  -  timing this flight")
    end
  elseif I.OnTaxi() then
    txt = "In flight"
  elseif s.type == "walk" and here and here.i == s.to.i then
    local d = D.Dist(here, s.to)
    txt = I.Yards(d) .. "  -  about " .. I.Time(d * 1.25 / TR.Speed())
    if s.sub then txt = s.sub .. "  -  " .. txt end
  elseif s.type == "fly" then
    txt = (s.secs and ("About " .. I.Time(s.secs) .. " in the air. ") or "") .. (s.sub or "")
  elseif s.type == "hearth" then
    -- (nothing: the hint over the card says it - user: "remove the white text at the bottom, the faded text at the
    -- top is more than enough")
    txt = (hsBtn and hsBtn:IsShown()) and "" or (s.spell and "Cast it from your spellbook" or "Use your Hearthstone (bags)")
  else
    txt = s.sub or ""
  end
  card.sub:SetText(txt)
  local line, how = shipLine()
  if (line ~= nil) ~= card.ship:IsShown() then
    card.ship:SetShown(line ~= nil)
    card:SetHeight(line and 102 or 84)
    placeHearth()
  end
  if line then
    card.ship:SetText(line)
    local c = how == 1 and T.c.good or how == 3 and T.c.dim or T.c.text
    if c then card.ship:SetTextColor(T.rgba(c)) end
  end
end

-- ------------------------------------------------------------------ steps
local function aimStep()
  local c = cur.c
  local s = cur.route.steps[cur.idx]
  local a = { label = s.text, final = s.final, nopin = c.nopin, keeppin = c.keeppin, area = c.area, tight = c.tight }
  if s.type == "fly" and (I.OnTaxi() or TR.flight) then
    a.pt, a.radius, a.label = s.to, 0, s.node and ("In flight to " .. (s.node.name:match("^(.-),") or s.node.name)) or "In flight"
  elseif s.type == "fly" then
    -- stay pointed at the flight master you leave from until you're in the air
    a.pt = s.from and TR.MasterPoint(s.from) or s.to
    a.key = a.pt.npc and ("c" .. a.pt.npc) or nil
    a.npcName = a.pt.npcName
    a.radius = 0
  elseif s.type == "ride" then
    a.pt = s.from or s.to
    a.radius = 0
    if s.ask then a.far = s.sub end
  elseif s.type == "hearth" then
    a.pt = s.to
    a.radius = 120
    a.far = "use your Hearthstone"
  elseif s.final then
    a.pt = c.pt
    a.key = (c.id and ("c" .. c.id)) or c.key
    a.npcName = c.npcName or (c.key and c.key:sub(1, 1) == "c" and c.name) or nil
    a.label = c.name
  else
    a.pt = s.to
    a.key, a.npcName = s.key, s.sub
    a.radius = s.dockStep and 25 or 8
  end
  TK.onReach = function(_, how)
    local step = cur and cur.route.steps[cur.idx]
    if step ~= s then return end
    if s.type == "fly" or s.type == "ride" then return end      -- (those end when you land / cross)
    G:Next()
  end
  TK:Aim(a, c.pt)
end

function G:Next(manual)
  if not cur then return end
  local steps = cur.route.steps
  -- (a hearth step skipped: what comes after it was worked out from your inn - from here it was the whole way on foot, no
  -- flight in it. User 2026-12-25: "after trying to skip heartstone step, the route didn't include the flightplan")
  -- (a second click of the same hurry: the button is the next step's "Skip step" by then, and the way to the flight master went)
  local t = GetTime and GetTime() or 0
  if manual and G.noHsAt and t - G.noHsAt < 1.5 then return end
  if manual and steps[cur.idx] and steps[cur.idx].type == "hearth" then return G:NoHearth() end
  if cur.idx >= #steps then
    if manual then return end
    G:Arrived()
    return
  end
  cur.idx = cur.idx + 1
  if I.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT then pcall(PlaySound, SOUNDKIT.IG_QUEST_LIST_SELECT) end
  aimStep()
  paint(); paintSub()
end

local function arrivedSound()
  if I.SoundOK and I.SoundOK() and PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE then pcall(PlaySound, SOUNDKIT.IG_QUEST_LIST_COMPLETE) end
end
function G:Arrived()
  local c = cur and cur.c
  if not c then return end
  if c.stay then return end       -- (a quest's spot: being there isn't the end - Objectives.lua moves it on)
  local name = c.name
  cur = nil
  TK:Stop("arrived")
  arrivedSound()
  I:Print("You're there: |cffe0b04a" .. (name or "") .. "|r.")
  if panelOn() then I.Panel:Arrived(name) end
  if card then
    -- one last look, then the card goes
    card.icon:SetTexture(STEP_ICON.done)
    card.text:SetText("You're there: " .. (name or ""))
    card.sub:SetText("")
    card.count:SetText("")
    card.skip:Hide(); card.redo:Hide()
    if hsBtn and not I.InCombat() then hsBtn:Hide() end
    if cardOn() then card:Show() end
    local mine = card
    I.After(3, function() if not cur and mine then mine:Hide() end end)
  end
end

function G:Replan(loud)
  if not cur then return end
  local here = D:PlayerPos()
  local c = cur.c
  local route = here and TR:Route(here, c.pt, c.name)
  if not route then
    if loud then I:Print("No way found from here - the arrow still points at it when you're on the same continent.") end
    return
  end
  if I.Providers and I.Providers.DropPlan then I.Providers.DropPlan() end
  cur.route, cur.idx = route, 1
  if c.hold then c.hold = nil; I:GoSay(c, "guide") end          -- (the line that waited for the full plan)
  if not I.OnTaxi() then cur.air = nil end
  aimStep()
  paint(); paintSub()
  if loud then I:Print("New way: " .. #route.steps .. (#route.steps == 1 and " step" or " steps") .. ", about " .. I.Time(route.t) .. ".") end
end

-- not with the hearthstone (or a teleport) this time: the quickest way without it, from where you stand
function G:NoHearth()
  if not cur then return end
  local here = D:PlayerPos()
  -- (asked first: where nothing else leads there, the step stays)
  if here and not TR:Route(here, cur.c.pt, cur.c.name, { noHearth = true }) then
    I:Print("I know no other way there from here - the hearthstone step stays.")
    return
  end
  G.noHsAt = GetTime and GetTime() or 0
  TR:HearthNotNow()              -- (IN_HEARTH_USE, below: planned again)
  if not cur then return end
  -- (in the air: planned again when you land)
  if I.OnTaxi() then I:Print("Without the hearthstone for 30 minutes.") return end
  local s = cur.route.steps
  I:Print("Without the hearthstone for 30 minutes: " .. #s .. (#s == 1 and " step" or " steps") .. ", about " .. I.Time(cur.route.t) .. ".")
  TR:TellMissingFlight(here, cur.c.pt, cur.route)
end
I:On("IN_HEARTH_USE", function() if cur and not I.OnTaxi() then G:Replan() end end)

function G:Start(c)
  local here = D:PlayerPos()
  local route = c.route or here and TR:Route(here, c.pt, c.name)
  c.route = nil
  if not route then return false end
  if not card then build() end
  cur = { c = c, route = route, idx = 1 }
  wasOnTaxi = I.OnTaxi()
  aimStep()
  if cardOn() then card:Show() end
  paint(); paintSub()
  return true
end
-- the setting changed: the card goes / comes back
function G:ApplyShown()
  if not card then return end
  if cardOn() and cur then card:Show(); paint(); paintSub()
  elseif not G.preview then card:Hide() end
  if not I.InCombat() and hsBtn and not card:IsShown() then hsBtn:Hide() end
end
function G:Active() return cur ~= nil end
function G.Step() return cur and cur.idx end

-- the same words again within a minute (a target that keeps changing starts its trip each time): said once
local saidAt = {}
local function sayOnce(msg)
  local now = GetTime and GetTime() or 0
  if saidAt[msg] and now - saidAt[msg] < 60 then return end
  saidAt[msg] = now
  I:Print(msg)
end
-- no flight paths known for this character yet (they're learned from a flight master's map): say so
-- once a day for each character, and only for a trip a flight could shorten, naming the nearest of your flight masters, and re-route by itself once they're known
function G:FlightTip(here)
  if not cur or TR:KnownCount() > 0 then return end
  for _, s in ipairs(cur.route.steps) do if s.type == "fly" then return end end
  local to = cur.c.pt
  if here and here.i == to.i and D.Dist(here, to) < 1500 then return end
  local now = time and time() or 0
  if I.char.flightTip and now - I.char.flightTip < 86400 and now >= I.char.flightTip then return end
  I.char.flightTip = now
  local n, d
  if here then n, d = TR:NearestMine(here) end
  I:Print("I don't know your flight paths yet, so this way doesn't fly. Talk to any flight master and open the flight map once"
    .. (n and d and d < 3000 and (" (nearest: " .. (n.name:match("^(.-),") or n.name) .. ", " .. I.Yards(d) .. ")") or "")
    .. " - I'll learn them all and work the way out again.")
end
-- the flight was picked (before the taxi even moves): straight to the "in flight" step
I:On("IN_TAKEOFF", function(f)
  if not cur then return end
  local steps, at = cur.route.steps, nil
  for i = cur.idx, #steps do
    if steps[i].type == "fly" and steps[i].node and steps[i].node.id == f.to then at = i break end
  end
  if not at then
    -- a flight the route didn't plan: one stand-in step, the way is worked out again on landing
    at = cur.idx
    table.insert(steps, at, { type = "fly", to = TR.MasterPoint(f.node), node = f.node, text = "Fly to " .. f.name, secs = f.secs, unplanned = true })
  end
  cur.idx = at
  aimStep()
  paint(); paintSub()
end)
I:On("IN_LANDED", function(f)
  if not cur then return end
  -- (picked but never taken off - no money, shapeshifted: back to the flight master, not on to where it would have gone)
  local s = cur.route.steps[cur.idx]
  if not f and s and s.type == "fly" and not I.OnTaxi() then
    if s.unplanned then G:Replan() return end
    aimStep()
  end
  paint(); paintSub()
end)
I:On("IN_TAXI_LEARNED", function()
  if not cur or I.OnTaxi() then return end
  local hadFly
  for _, s in ipairs(cur.route.steps) do if s.type == "fly" then hadFly = true end end
  if not hadFly then G:Replan(true) end
end)
function G:Describe()
  if not cur then return end
  return cur.c, cur.route, cur.idx
end

-- tracking stopped some other way (the arrow's right-click, the menu): the card goes too
I:On("IN_STOPPED", function(why)
  if why == "arrived" then return end
  cur = nil
  if card then card:Hide() end
  if hsBtn and not I.InCombat() then hsBtn:Hide() end
end)
I:On("PLAYER_REGEN_ENABLED", function() if card or hsBtn then placeHearth() end end)
-- (no stone or teleport works in a fight, and the button couldn't be taken away in one: it would stay there unseen after its step)
I:On("PLAYER_REGEN_DISABLED", function() if hsBtn then pcall(hsBtn.Hide, hsBtn) end end)

-- ------------------------------------------------------------------ flights, ships, hearth
local function near(here, pt, r) return here and pt and here.i == pt.i and D.Dist(here, pt) <= r end
local function tick()
  if not cur then return end
  paintSub()
  local s = cur.route.steps[cur.idx]
  local here = D:PlayerPos()
  local taxi = I.OnTaxi()
  if wasOnTaxi and not taxi and here then
    -- landed
    if s.type == "fly" then
      if near(here, s.node, 250) and not s.unplanned then G:Next() else G:Replan() end
    elseif s.type == "walk" and cur.route.steps[cur.idx + 1] and cur.route.steps[cur.idx + 1].type == "fly"
      and near(here, cur.route.steps[cur.idx + 1].node, 250) then
      cur.idx = cur.idx + 1          -- you were already talking to the flight master: both steps done
      G:Next()
    else
      G:Replan()
    end
  elseif not wasOnTaxi and taxi and s.type == "walk" and not s.final then
    local nx = cur.route.steps[cur.idx + 1]
    if nx and nx.type == "fly" then G:Next() end                -- took off: on to "fly to ..."
  end
  if not cur then wasOnTaxi = taxi return end
  if taxi then
    -- in the air the card always shows a flight step with its bar, never a walking step:
    s = cur.route.steps[cur.idx]
    if s.type ~= "fly" then
      -- (you were on a flight already when this started, or it was planned again in the air: a stand-in
      -- step, and the way is worked out again when you land)
      table.insert(cur.route.steps, cur.idx, { type = "fly", to = cur.c.pt, text = "In flight", unplanned = true, unknown = true })
      cur.air = cur.air or { start = GetTime(), guess = true }
      cur.air.secs = nil
      aimStep()
      paint(); paintSub()
    elseif not TR.flight and not cur.air then
      -- a planned flight whose take-off wasn't seen: its bar runs on the planned time
      cur.air = { start = GetTime(), secs = s.secs, guess = true }
      paint(); paintSub()
    end
  elseif cur.air then
    cur.air = nil
  end
  wasOnTaxi = taxi
  if taxi or not here or not cur then return end
  s = cur.route.steps[cur.idx]
  if s.type == "ride" then
    -- (a ship that calls somewhere else first: over there isn't yet where you get off)
    if near(here, s.to, 180) or (not s.stayOn and s.from and s.from.i ~= s.to.i and here.i == s.to.i) then G:Next() end
  elseif s.type == "hearth" then
    if near(here, s.to, 200) then G:Next() end
  elseif s.type == "walk" and not s.final and here.i ~= s.to.i then
    G:Replan()                                                  -- you're somewhere else altogether
  end
  -- (close to the target itself on a step of a trip planned from further off - a hearth, a ship: walking straight
  -- there may well be the way now. Worked out again, every few seconds - user 2026-12-14, beside Varimathras with
  -- "use your Hearthstone to Gallows' End" still up: "literally right beside it")
  local s2 = cur and cur.route.steps[cur.idx]
  if s2 and not s2.final and s2.type ~= "fly" and near(here, cur.c.pt, 150) and not I.InCombat() then
    local t = GetTime and GetTime() or 0
    -- (only taken when the way changes - a plain walk now; the same trip again: asked less often, then not at all)
    cur.nearWait = cur.nearWait or 5
    if t - (cur.nearCheck or 0) > cur.nearWait and cur.nearWait < 60 then
      cur.nearCheck = t
      local r = TR:Route(here, cur.c.pt, cur.c.name)
      local f = r and r.steps[1]
      if f and (#r.steps ~= #cur.route.steps - cur.idx + 1 or f.type ~= s2.type) then
        cur.route, cur.idx = r, 1
        cur.nearWait = nil
        aimStep(); paint(); paintSub()
      else
        cur.nearWait = cur.nearWait * 3                       -- 5, 15, 45 s, then no more
      end
    end
  end
  -- wherever the steps are: at the target is at the target
  -- (but not right over or under it on another floor: on the grass above Lariss Pavilion's tunnel, under an innkeeper)
  if cur and near(here, cur.c.pt, 6) and not (I.Floors and I.Floors.Elsewhere and I.Floors.Elsewhere(here, cur.c.pt)) then G:Arrived() end
end
I:On("IN_READY", function()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() pcall(tick) end) end
end)
I:On("IN_HEARTHED", function()
  local s = cur and cur.route.steps[cur.idx]
  if s and s.type == "hearth" then G:Next() elseif cur then G:Replan() end
end)
I:On("PLAYER_ENTERING_WORLD", function()
  if cur then I.After(2.5, function() if cur and not I.OnTaxi() then
    local s = cur.route.steps[cur.idx]
    local here = D:PlayerPos()
    if here and s and s.type == "walk" and here.i ~= s.to.i then G:Replan() end
  end end) end
end)

-- ------------------------------------------------------------------ start either kind
-- mode: "waypoint" (pin, arrow, line, light) or "guide" (the same, step by step)
function I:Go(c, mode)
  if not (c and c.pt) then return end
  TK:Stop("new")
  local here = D:PlayerPos()
  if mode == "guide" then
    if G:Start(c) then
      if not c.hold then I:GoSay(c, mode) end
      return true
    end
    sayOnce("No route found to " .. c.name .. " from here (no flight path or ship you can use) - a waypoint instead.")
  end
  TK.onReach = function()
    if c.stay then return end
    TK:Stop("arrived")
    arrivedSound()
    I:Print("You're there: |cffe0b04a" .. c.name .. "|r.")
  end
  local key = (c.id and ("c" .. c.id)) or c.key
  TK:Aim({ pt = c.pt, label = c.name, key = key, final = true, nopin = c.nopin, keeppin = c.keeppin, area = c.area, tight = c.tight,
    npcName = c.npcName or (c.key and c.key:sub(1, 1) == "c" and c.name) or nil,
    far = (here and here.i ~= c.pt.i) and "on another continent - try Guide me" or nil })
  if mode ~= "guide" and not c.hold then I:GoSay(c, mode) end
  return true
end
-- the chat line for it (c.hold: said once the way is known for sure - Providers.lua)
function I:GoSay(c, mode)
  if mode == "guide" and cur then
    local r = cur.route
    if not c.quiet then sayOnce("Guiding you to |cffe0b04a" .. c.name .. "|r: " .. #r.steps .. (#r.steps == 1 and " step" or " steps")
      .. ", about " .. I.Time(r.t) .. ".") end
    G:FlightTip(D:PlayerPos())
  elseif mode ~= "guide" and not c.quiet then
    sayOnce("Waypoint: |cffe0b04a" .. c.name .. "|r" .. (D:ZoneName(c.pt) and (" in " .. D:ZoneName(c.pt)) or "") .. ".")
  end
end

-- ------------------------------------------------------------------ layout mode
function G.Frame()
  if not card then build(); if not (cur or G.preview) then card:Hide() end end
  return card
end
-- the real step card, shown with an example step while you move and style it (Layout.lua)
function G:Preview(on)
  if panelOn() then on = false end
  G.preview = on and true or nil
  if on then
    if not card then build() end
    if not cur then
      card.icon:SetTexture(STEP_ICON.fly)
      card.head:SetText("EverArrow: Example target")
      card.count:SetText("2 / 3")
      card.text:SetText("Fly to Orgrimmar")
      card.sub:SetText("about 4 min")
      card.bar:Hide()
      card.skip:Show(); card.redo:Show()
    end
    card:EnableMouse(false)
    card:Show()
  elseif card then
    card:EnableMouse(true)
    card:SetScale(I.db.guide.scale or 1)
    T.Place(card, I.db.guide.at, "TOP", 0, -150)
    if cur then paint(); paintSub() end
    if not (cur and cardOn()) then card:Hide() end
  end
end
