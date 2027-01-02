-- EverArrow in-world waypoint (from Questicus): a marker standing over the destination in the world, with a beam of
-- light, the distance, when you'll get there and what it is. Close up it turns into a pinpoint over the
-- target that says what it is; off screen, a pointer at the edge shows which way to turn.
-- It rides on the game's own navigation frame (where the game draws its waypoint marker), so it works
-- for any waypoint that's tracked: Questicus' own, a pin you put on the map, /way, a map link.
-- (EverArrow's own copy of Questicus' Beacon.lua: inside this file `Q` is EverArrow. With Questicus installed
-- EverArrow's stands down - Questicus' marker shows every tracked waypoint - EXCEPT while Questicus hands
-- its route to EverArrow ("Let EverArrow lead"): then this is the marker and shows Questicus' step.)
local Q = EverArrow
local L = Q.L
local T, D = Q.T, Q.Data
local B = {}
Q.Beacon = B

local MEDIA = Q.MEDIA
local frame
local cfg = function() return Q.db.beacon end

-- ------------------------------------------------------------------ what's tracked
local COLORS = {
  accept = { 1, 0.82, 0.1 },        -- a quest to pick up
  turnin = { 1, 0.62, 0.15 },       -- ready to hand in
  complete = { 0.25, 0.82, 0.79 },  -- objectives
  buy = { 0.6, 0.85, 0.35 },
  corpse = { 1, 0.3, 0.25 },
  pin = { 0.35, 0.7, 1 },           -- your own map pin / /way
  travel = { 0.55, 0.75, 1 },       -- flight master, boat, a place to go
}
B.COLORS = COLORS
local ICONS = {
  accept = "Interface\\GossipFrame\\AvailableQuestIcon",
  turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
  complete = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",
  buy = "Interface\\GossipFrame\\VendorGossipIcon",
  corpse = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
  pin = "Interface\\Minimap\\Tracking\\None",
  travel = "Interface\\Minimap\\Tracking\\FlightMaster",
}

local function coordText(m, x, y)
  if not (m and x) then return nil end
  local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return ("%s %.1f, %.1f"):format(info and info.name or "", x * 100, y * 100)
end

-- a quest's objective: the quest's name alone on top, what it asks for under it (user 2027-01-01, "Southern vial placed - Valuable Vant..." over
-- "Southern vial placed": "The objective should not be in the top line of text, just the quest name, objective is in the bottom").
-- "Hogger - Wanted +2" -> "Wanted +2", "Hogger"; nil: none of the titles ends it
local function split(name, titles)
  local bare, more = name:match("^(.-)( %+%d+)$")
  bare, more = bare or name, more or ""
  local quest
  for _, q in ipairs(titles) do
    if type(q) == "string" and q ~= "" and (bare == q or bare:sub(-#q - 3) == " - " .. q) and (not quest or #q > #quest) then quest = q end
  end
  if not quest then return nil end
  local what = bare:sub(1, -#quest - 4)
  return quest .. more, what ~= "" and what or nil
end
-- (at the flight master or the dock on the way there it isn't done yet)
local function onTheWay() return Q.Track and Q.Track.OnTheWay and Q.Track.OnTheWay() or false end
-- { kind, name, sub } for the waypoint being tracked
-- (Questicus' own B.Context, word for word, for the step Questicus hands over: its name comes from
-- Questicus' ShortText, the line under it says what to do there)
local function questicusContext()
  local QQ = rawget(_G, "Questicus")
  local G = QQ and QQ.Guide
  if not (G and G.Target) then return end
  local ok, _, s = pcall(G.Target, G)
  if not ok or not s then return end
  local t = s.type
  local kind = (t == "accept" or t == "turnin" or t == "buy" or t == "complete") and t or "travel"
  local name = ""
  if QQ.Arrow and QQ.Arrow.ShortText then
    local ok2, n = pcall(QQ.Arrow.ShortText, s)
    if ok2 and type(n) == "string" then name = n end
  end
  if name == "" and G.StepText then
    local ok2, n = pcall(G.StepText, s)
    if ok2 and type(n) == "string" then name = n end
  end
  -- (not "Credit - Valuable Vantages": Data.lua, D:Helper)
  local tgt = Q:GetTarget()
  if tgt and tgt.helper then name = Q.Data:WithoutHelper(name, tgt.helper[1], tgt.helper[2]) end
  local sub = (kind == "accept" and "Pick up") or (kind == "turnin" and "Ready to hand in")
    or (kind == "buy" and "Buy")
    or ((t == "fp" or t == "fly") and "Flight master") or ((t == "boat") and "Boat / zeppelin")
    or (t == "explore" and "Explore") or "Next step"
  -- (no objective known: no second line - user 2027-01-01, "WHy is objectives showing with no objective?")
  if kind == "complete" then
    sub = nil
    local titles = {}
    for _, q in ipairs(type(s.titles) == "table" and s.titles or {}) do titles[#titles + 1] = q end
    local of = type(G.targetOf) == "table" and G.targetOf.id
    if of and C_QuestLog and C_QuestLog.GetTitleForQuestID then
      local ok3, q = pcall(C_QuestLog.GetTitleForQuestID, of)
      if ok3 and type(q) == "string" and not Q.Secret(q) then titles[#titles + 1] = q end
    end
    local quest, what = split(name, titles)
    -- (full: as it was said, so the next objective of the same quest is another place to go - the sounds)
    if quest then return { kind = kind, name = quest, sub = not onTheWay() and what or nil, full = name } end
  end
  return { kind = kind, name = name, sub = sub }
end
local function context()
  local aim = Q.Track and Q.Track:Current()
  local tgt = Q.GetTarget and Q:GetTarget()
  if aim and tgt then
    -- (your corpse - EverArrow's own lead, or the one Questicus hands over - is your corpse, not the next step)
    if tgt.source == "corpse" or (tgt.source == "Questicus" and tonumber(tgt.priority) == 95) then
      return { kind = "corpse", name = tgt.title or "Your corpse", sub = "Run back to it" }
    end
    if tgt.source == "Questicus" then
      local c = questicusContext()
      if c then return c end
    end
    local info = Q.TargetInfo and Q:TargetInfo()
    if info and info.kind then
      local t = info.kind
      local kind = (t == "accept" or t == "turnin" or t == "buy" or t == "complete") and t or "travel"
      local sub = (kind == "accept" and "Pick up") or (kind == "turnin" and "Ready to hand in")
        or (kind == "buy" and "Buy")
        or ((t == "fp" or t == "fly") and "Flight master") or ((t == "boat") and "Boat / zeppelin")
        or (t == "explore" and "Explore") or "Next step"
      -- (Questicus without a step for a moment: the words stay as they were)
      local name = info.title or aim.label or ""
      local quest, what
      if kind == "complete" then sub = nil; quest, what = split(name, info.quests or {}) end
      if quest then return { kind = kind, name = quest, sub = not onTheWay() and what or nil, full = name } end
      return { kind = kind, name = name, sub = sub }
    end
    -- (the tracked quest, followed by EverArrow itself: Objectives.lua)
    if tgt.quest then
      return { kind = aim.kind or "travel", name = tgt.quest, sub = not onTheWay() and tgt.goal or aim.sub, full = tgt.title }
    end
    if tgt.source ~= "pin" then
      return { kind = aim.kind or "travel", name = tgt.title or aim.label or "", sub = aim.sub }
    end
  end
  local wp = C_Map and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
  if wp and wp.position then
    local x, y = wp.position.x, wp.position.y
    if wp.position.GetXY then x, y = wp.position:GetXY() end
    return { kind = "pin", name = L["Map pin"], sub = coordText(wp.uiMapID, x, y) }
  end
  return { kind = "pin", name = "Waypoint" }
end
-- (what you're sent for as its picture, the same as on the maps: Track.lua's TK.Mark)
function B.Context()
  local c = context()
  -- (an invisible helper's place: what is to be done there, in the quest log's words)
  -- (not while it stands at the flight master or the dock on the way there)
  local line = c.kind ~= "pin" and c.kind ~= "corpse" and Q.Objectives and Q.Objectives.TargetLine() or nil
  if line and not onTheWay() then c.sub = line end
  -- (the far marker's one line: "Western vial placed - Valuable Vantages", whoever leads)
  if line and (c.full or c.name) == c.name then c.full = line .. " - " .. c.name end
  if c.kind ~= "pin" and c.kind ~= "corpse" and Q.Track and Q.Track.Mark and not Q.Track.OnTheWay() then c.icon = (Q.Track.Mark()) end
  return c
end

local function colorOf(kind)
  local c = cfg()
  if c.customColor and c.color then return c.color end
  return COLORS[kind] or COLORS.pin
end

-- ------------------------------------------------------------------ text
local function distText(d)
  if cfg().meters then
    d = d * 0.9144
    if d >= 1000 then return L("%.1f km", d / 1000) end
    return ("%d m"):format(math.floor(d + 0.5))
  end
  return L("%d yd", math.floor(d + 0.5))
end
B.DistText = distText
local function etaText(s)
  if not s or s ~= s or s > 5940 then return nil end
  s = math.floor(s + 0.5)
  if s >= 60 then return L("%dm %02ds", math.floor(s / 60), s % 60) end
  return ("%ds"):format(s)
end
B.EtaText = etaText

-- arrival time: how fast the distance is going down (smoothed)
local speed, lastD, lastT = 0, nil, nil
local function sample(d)
  local now = GetTime()
  if lastD and now - lastT >= 0.5 then
    local v = (lastD - d) / (now - lastT)
    if math.abs(lastD - d) > 200 then v = 0 end          -- (a new destination: start over)
    speed = speed * 0.7 + v * 0.3
    lastD, lastT = d, now
  elseif not lastD then
    lastD, lastT = d, now
  end
  if speed > 0.8 then return d / speed end
end

-- ------------------------------------------------------------------ sounds
local SOUNDS = {
  show = function() return SOUNDKIT and SOUNDKIT.MAP_PING or 3175 end,
  near = function() return SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE or 619 end,
  leave = function() return SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_CLOSE or 876 end,
}
local function play(which)
  local c = cfg()
  if not c.sound then return end
  -- (the "getting close" chime - the game's quest-complete fanfare - only on the way to a quest hand-in;
  -- user 2026-12-09: the level-up-like sound was playing for everything)
  if which == "near" and not (Q.IsHandIn and Q:IsHandIn()) then return end
  local custom = c.sounds and tonumber(c.sounds[which])
  if custom and custom > 0 then
    if PlaySoundFile then pcall(PlaySoundFile, custom, "Master") end
    return
  end
  if c.sounds and c.sounds[which] == 0 then return end   -- muted
  if PlaySound then pcall(PlaySound, SOUNDS[which](), "Master") end
end
B.Play = play

-- ------------------------------------------------------------------ frames
local function build()
  local parent = cfg().alwaysShow and WorldFrame or UIParent
  frame = CreateFrame("Frame", "EverArrowBeacon", parent)
  frame:SetSize(40, 40)
  frame:SetFrameStrata("BACKGROUND")
  frame:SetFrameLevel(2)
  frame:Hide()

  -- the waypoint: diamond, beam, info under it
  local wpf = CreateFrame("Button", nil, frame)
  wpf:SetSize(30, 30)
  wpf:SetPoint("CENTER")
  wpf:RegisterForClicks("RightButtonUp")
  frame.wp = wpf
  wpf.beam = wpf:CreateTexture(nil, "BACKGROUND")
  wpf.beam:SetTexture(MEDIA .. "wp_beam")
  wpf.beam:SetBlendMode("ADD")
  wpf.beam:SetSize(26, 360)
  wpf.beam:SetPoint("BOTTOM", wpf, "CENTER", 0, 6)
  wpf.glow = wpf:CreateTexture(nil, "BORDER")
  wpf.glow:SetTexture(MEDIA .. "glow")
  wpf.glow:SetBlendMode("ADD")
  wpf.glow:SetSize(64, 64)
  wpf.glow:SetPoint("CENTER")
  wpf.back = wpf:CreateTexture(nil, "ARTWORK")
  wpf.back:SetTexture(MEDIA .. "wp_diamond")
  wpf.back:SetAllPoints()
  wpf.edge = wpf:CreateTexture(nil, "ARTWORK", nil, 1)
  wpf.edge:SetTexture(MEDIA .. "wp_diamond_edge")
  wpf.edge:SetPoint("CENTER")
  wpf.edge:SetSize(36, 36)
  wpf.icon = wpf:CreateTexture(nil, "OVERLAY")
  wpf.icon:SetSize(16, 16)
  wpf.icon:SetPoint("CENTER")
  wpf.line1 = T.Text(wpf, 13, T.c.text, "OUTLINE")
  wpf.line1:SetPoint("TOP", wpf, "BOTTOM", 0, -4)
  wpf.line2 = T.Text(wpf, 11, T.c.dim, "OUTLINE")
  wpf.line2:SetPoint("TOP", wpf.line1, "BOTTOM", 0, -2)

  -- the pinpoint: a card over the target with what it is
  local pp = CreateFrame("Button", nil, frame)
  pp:SetSize(220, 44)
  pp:SetPoint("BOTTOM", frame, "CENTER", 0, 40)
  pp:RegisterForClicks("RightButtonUp")
  frame.pp = pp
  pp.bg = T.RFill(pp, { 0.05, 0.06, 0.08, 0.82 }, 8)
  pp.bar = pp:CreateTexture(nil, "ARTWORK")
  pp.bar:SetColorTexture(1, 1, 1, 1)
  pp.bar:SetPoint("TOPLEFT", 6, -6)
  pp.bar:SetPoint("BOTTOMLEFT", 6, 6)
  pp.bar:SetWidth(3)
  pp.icon = pp:CreateTexture(nil, "ARTWORK")
  pp.icon:SetSize(22, 22)
  pp.icon:SetPoint("LEFT", 16, 0)
  pp.name = T.Text(pp, 13, T.c.text, "OUTLINE")
  pp.name:SetPoint("TOPLEFT", pp.icon, "TOPRIGHT", 8, 2)
  pp.name:SetPoint("RIGHT", -8, 0)
  pp.name:SetJustifyH("LEFT")
  pp.name:SetWordWrap(false)
  pp.sub = T.Text(pp, 11, T.c.dim, "OUTLINE")
  pp.sub:SetPoint("TOPLEFT", pp.name, "BOTTOMLEFT", 0, -2)
  pp.sub:SetPoint("RIGHT", -8, 0)
  pp.sub:SetJustifyH("LEFT")
  pp.sub:SetWordWrap(false)
  pp.tail = pp:CreateTexture(nil, "ARTWORK")
  pp.tail:SetTexture(MEDIA .. "wp_diamond")
  pp.tail:SetSize(12, 12)
  pp.tail:SetPoint("TOP", pp, "BOTTOM", 0, -26)

  -- the navigator: at the screen's edge, pointing to it
  local nv = CreateFrame("Button", nil, frame)
  nv:SetSize(34, 34)
  nv:SetPoint("CENTER")
  nv:RegisterForClicks("RightButtonUp")
  frame.nv = nv
  nv.back = nv:CreateTexture(nil, "ARTWORK")
  nv.back:SetTexture(MEDIA .. "wp_diamond")
  nv.back:SetAllPoints()
  nv.icon = nv:CreateTexture(nil, "OVERLAY")
  nv.icon:SetSize(16, 16)
  nv.icon:SetPoint("CENTER")
  nv.arrow = nv:CreateTexture(nil, "OVERLAY", nil, 1)
  nv.arrow:SetTexture(MEDIA .. "arrow")
  nv.arrow:SetSize(26, 26)
  nv.dist = T.Text(nv, 11, T.c.text, "OUTLINE")
  nv.dist:SetPoint("TOP", nv, "BOTTOM", 0, -3)

  for _, b in ipairs({ wpf, pp, nv }) do
    b:SetScript("OnClick", function() if cfg().rightClear then B.Clear() end end)
    b:SetScript("OnEnter", function(s)
      if not cfg().rightClear then return end
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      local c = B.Context()
      GameTooltip:AddLine(c.name or L["Waypoint"], 1, 0.82, 0.3)
      if c.sub then GameTooltip:AddLine(c.sub, 0.9, 0.9, 0.9) end
      GameTooltip:AddLine(L["Right-click: clear"], 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
end

-- right-click: EverArrow's own waypoint = stop tracking; any other pin = cleared
function B.Clear()
  local W = Q.Waypoint
  if Q.Track and Q.Track:Current() and W and W:IsOurs() then Q.Track:Stop("you")
  elseif C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
end

local function tint(c, kind)
  local col = colorOf(kind)
  local conf = cfg()
  local ic = c.icon or ICONS[kind] or ICONS.pin
  for _, t in ipairs({ frame.wp.back, frame.nv.back, frame.pp.tail }) do t:SetVertexColor(col[1], col[2], col[3], 1) end
  frame.wp.edge:SetVertexColor(1, 1, 1, 0.9)
  frame.wp.glow:SetVertexColor(col[1], col[2], col[3], 0.55)
  local bc = (conf.customColor and conf.beamColor) or col
  frame.wp.beam:SetVertexColor(bc[1], bc[2], bc[3], 1)
  frame.pp.bar:SetVertexColor(col[1], col[2], col[3], 1)
  frame.nv.arrow:SetVertexColor(col[1], col[2], col[3], 1)
  for _, t in ipairs({ frame.wp.icon, frame.nv.icon, frame.pp.icon }) do
    t:SetTexture(ic)
    if conf.customColor and conf.tintIcon then t:SetVertexColor(col[1], col[2], col[3], 1) else t:SetVertexColor(1, 1, 1, 1) end
  end
  frame.pp.name:SetText(c.name or "")
  frame.pp.sub:SetText(c.sub or "")
  frame.pp.sub:SetShown(conf.ppInfo ~= false and conf.ppExtended ~= false and c.sub ~= nil)
  frame.pp.name:SetShown(conf.ppInfo ~= false)
  local w = math.max(frame.pp.name:GetStringWidth() or 0, frame.pp.sub:IsShown() and frame.pp.sub:GetStringWidth() or 0)
  frame.pp:SetWidth(math.min(320, math.max(120, w + 58)))
  frame.pp:SetHeight(frame.pp.sub:IsShown() and 44 or 32)
  -- (one line: level with the picture)
  frame.pp.name:ClearAllPoints()
  if frame.pp.sub:IsShown() then frame.pp.name:SetPoint("TOPLEFT", frame.pp.icon, "TOPRIGHT", 8, 2) else frame.pp.name:SetPoint("LEFT", frame.pp.icon, "RIGHT", 8, 0) end
  frame.pp.name:SetPoint("RIGHT", -8, 0)
end

-- ------------------------------------------------------------------ hiding the game's own marker
local function hideBlizzard()
  local f = _G.SuperTrackedFrame
  if f and (B.active or B.suppress) and f:IsShown() then f:Hide() end
end
local hooked
local function hookBlizzard()
  if hooked or not _G.SuperTrackedFrame then return end
  hooked = true
  hooksecurefunc(SuperTrackedFrame, "Show", hideBlizzard)
  hooksecurefunc(SuperTrackedFrame, "SetShown", hideBlizzard)
end
local function restoreBlizzard()
  local f = _G.SuperTrackedFrame
  if f and f.CheckInitializeNavigationFrame then
    pcall(f.CheckInitializeNavigationFrame, f)
    f:SetShown(f.navFrame ~= nil)
  end
end

-- ------------------------------------------------------------------ every frame
local lastKey, wasNear, shownAt = nil, nil, 0
-- (client 1.60.2: the game no longer tells addons where the spot is on the screen - C_Navigation only for its own code, the frame's position
-- not to be measured. No marker can be drawn there, and the game's own frame, closed code of its own by then, is left alone)
local function open() return C_Navigation and C_Navigation.GetFrame and true or false end
local function navFrame()
  if not (C_Navigation and C_Navigation.GetFrame) then return end
  local ok, f = pcall(C_Navigation.GetFrame)
  return ok and f or nil
end
local function distance()
  if C_Navigation and C_Navigation.GetDistance then
    local ok, d = pcall(C_Navigation.GetDistance)
    if ok and d and d > 0 then return d end
  end
end

-- the size: larger close up, smaller far away (or a fixed size)
local function scaleFor(d)
  local c = cfg()
  local s = c.scale or 1
  if c.worldScale ~= false then
    local lo, hi = c.minScale or 0.6, c.maxScale or 1.2
    local f = 1 - math.min(1, math.max(0, (d - 30) / 500))
    s = s * (lo + (hi - lo) * f)
  end
  return s
end

function B:Update()
  local c = cfg()
  -- Questicus' marker draws every tracked waypoint - unless Questicus hands its route to EverArrow
  -- (Questicus.Arrow.EverArrow()): then this one is the marker, with Questicus' step on it
  local QQ = rawget(_G, "Questicus")
  local ceded = QQ and QQ.Arrow and QQ.Arrow.EverArrow and select(2, pcall(QQ.Arrow.EverArrow))
  local down = B.standDown and not (ceded and not B.waypointUI)
  local f = c.on and not down and navFrame()
  local d = f and distance()
  -- while EverArrow leads (its arrow / heads up / marker), the game's own navigation arrow and marker
  -- stay hidden - also when EverArrow's marker can't be drawn right now (far off, no distance yet ...)
  local leading = Q.Track and Q.Track:Current() and not down and not B.waypointUI and true or false
  if leading ~= (B.suppress or false) then
    B.suppress = leading or nil
    if leading then hookBlizzard(); hideBlizzard() elseif not B.active then restoreBlizzard() end
  elseif leading then hideBlizzard() end
  if not f or not d or (Q.OnTaxi and Q.OnTaxi()) then
    if frame and frame:IsShown() then frame:Hide() end
    if B.active then B.active = false; if not B.suppress then restoreBlizzard() end end
    lastD, speed, lastKey, wasNear, B.lastDest = nil, 0, nil, nil, nil
    return
  end
  if not frame then build() end
  B.active = true
  hookBlizzard()
  hideBlizzard()
  -- arrived: nothing to show (Questicus' route moves on by itself)
  local hideAt = c.hideAt or 4
  if d <= hideAt then frame:Hide(); return end

  local ctx = B.Context()
  local key = ctx.kind .. "|" .. (ctx.name or "") .. "|" .. (ctx.sub or "") .. "|" .. tostring(ctx.icon or "")
  if key ~= lastKey then
    tint(ctx, ctx.kind)
    lastKey = key
    -- a new destination (not just its text changing): a sound, and "near" starts over
    local dest = ctx.kind .. "|" .. (ctx.full or ctx.name or "")
    if dest ~= B.lastDest then
      B.lastDest = dest
      if GetTime() - shownAt > 1 then play("show") end
      shownAt = GetTime()
      wasNear = nil
    end
  end
  -- sounds: getting there / walking away
  local prox = c.proxDist or 20
  if c.proximity ~= false then
    if d <= prox and wasNear == false then play("near") end
    if d > prox + 10 and wasNear == true then play("leave") end
  end
  if d <= prox then wasNear = true elseif d > prox + 10 then wasNear = false end

  -- where on screen (the game's frame is clamped to the edge when the place is off screen)
  local cx, cy = f:GetCenter()
  if not cx then frame:Hide(); return end
  local es = f:GetEffectiveScale()
  local parent = frame:GetParent()
  local ps = parent:GetEffectiveScale()
  local x, y = cx * es / ps, cy * es / ps
  local clamped = C_Navigation.WasClampedToScreen and C_Navigation.WasClampedToScreen()
  -- (the NPC's lit name plate, when there is one: the NPC on its own floor - the game's marker stands on the
  -- ground under the spot, a floor too low upstairs. Track.LitPlate measures only friendly plates)
  local lp = not clamped and Q.Track and Q.Track.LitPlate and Q.Track.LitPlate()
  if lp then
    local okP, px, py = pcall(lp.GetCenter, lp)
    if okP and type(px) == "number" and not (Q.Secret and Q.Secret(px)) then
      local les = lp:GetEffectiveScale()
      x, y = px * les / ps, py * les / ps - 46
    end
  end
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", parent, "BOTTOMLEFT", x, y)
  frame:Show()

  local alpha = c.alpha or 1
  local mode
  if clamped then mode = c.navigator ~= false and "nav" or nil
  elseif d <= (c.pinpointAt or 60) then mode = c.pinpoint ~= false and "pp" or "wp"
  else mode = c.waypoint ~= false and "wp" or nil end
  frame.wp:SetShown(mode == "wp")
  frame.pp:SetShown(mode == "pp")
  frame.nv:SetShown(mode == "nav")
  if not mode then return end
  local hover = c.fadeHover ~= false and ((mode == "wp" and frame.wp:IsMouseOver()) or (mode == "pp" and frame.pp:IsMouseOver()))
  if hover then alpha = alpha * 0.3 end
  frame:SetAlpha(alpha)
  local eta = sample(d)

  if mode == "wp" then
    local s = scaleFor(d)
    frame.wp:SetScale(s)
    frame.wp.beam:SetShown(c.beam ~= false)
    frame.wp.beam:SetAlpha(c.beamAlpha or 0.7)
    local info = c.info or "all"
    local l1, l2
    if info == "all" then
      l1 = distText(d) .. ((etaText(eta) and ("  ·  " .. etaText(eta))) or "")
      l2 = ctx.full or ctx.name                     -- (one line for it from afar: both in it)
    elseif info == "distance" then l1 = distText(d)
    elseif info == "eta" then l1 = etaText(eta) or distText(d)
    elseif info == "name" then l1 = ctx.full or ctx.name end
    frame.wp.line1:SetText(l1 or "")
    frame.wp.line2:SetText(l2 or "")
    frame.wp.line1:SetShown(c.footer ~= false and l1 ~= nil)
    frame.wp.line2:SetShown(c.footer ~= false and l2 ~= nil)
    frame.wp.line1:SetAlpha(c.footerAlpha or 1)
    frame.wp.line2:SetAlpha((c.footerAlpha or 1) * (c.subAlpha or 0.8))
  elseif mode == "pp" then
    frame.pp:SetScale(c.ppScale or 1)
    -- a slow bob, so it reads as a marker over the target
    local bob = math.sin(GetTime() * 2.2) * 3
    frame.pp:ClearAllPoints()
    frame.pp:SetPoint("BOTTOM", frame, "CENTER", 0, 40 + bob)
    frame.pp.icon:SetShown(c.ppIcon ~= false)
  else
    -- pointer: on the edge, turned away from the middle of the screen
    frame.nv:SetScale(c.navScale or 1)
    local w, h = parent:GetWidth(), parent:GetHeight()
    local ang = math.atan2 and math.atan2(y - h / 2, x - w / 2) or math.atan(y - h / 2, x - w / 2)
    local inset = c.navInset or 60
    local px = math.max(inset, math.min(w - inset, x))
    local py = math.max(inset, math.min(h - inset, y))
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", parent, "BOTTOMLEFT", px, py)
    frame.nv.arrow:SetShown(c.navArrow ~= false)
    frame.nv.arrow:SetSize(26 * (c.navArrowScale or 1), 26 * (c.navArrowScale or 1))
    frame.nv.arrow:ClearAllPoints()
    frame.nv.arrow:SetPoint("CENTER", frame.nv, "CENTER", math.cos(ang) * 30, math.sin(ang) * 30)
    -- (the arrow art points up: turn it to the angle)
    frame.nv.arrow:SetRotation(ang - math.pi / 2)
    frame.nv.icon:SetShown(c.navIcon ~= false)
    frame.nv.dist:SetText(distText(d))
  end
end

-- ------------------------------------------------------------------ start
-- (1.60.2 and later: closed, so nothing of this runs - no loop, no window. When 1.60.2 is the live game this whole file goes, with its
-- settings in Core.lua, its sounds and its pictures: see the project note r153)
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(s, el)
  if not open() then s:SetScript("OnUpdate", nil); s:Hide(); return end
  acc = acc + el
  if acc < 0.016 then return end
  acc = 0
  local ok, err = pcall(B.Update, B)
  if not ok and not B.err then B.err = true; Q:Debug("beacon: " .. tostring(err)) end
end)

-- moving between "show when the interface is hidden" (on the world) and normal
function B.Reparent()
  if not frame then return end
  frame:SetParent(cfg().alwaysShow and WorldFrame or UIParent)
  frame:SetFrameStrata("BACKGROUND")
end
function B.Refresh()
  lastKey = nil
  if frame then B.Reparent() end
end

Q:On("IN_READY", function()
  -- Questicus and WaypointUI draw the same marker for every tracked waypoint: stand down while one of
  -- them is running, so you don't get two
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  -- (Questicus handing its route to EverArrow: EverArrow's marker is the one - see B:Update)
  if _G.Questicus or (loaded and (loaded("Questicus") or loaded("WaypointUI"))) then B.standDown = true end
  B.waypointUI = loaded and loaded("WaypointUI") or false
end)
