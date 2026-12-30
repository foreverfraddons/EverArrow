-- EverArrow: Public Transportation (r143). User 2026-12-29: "detect when on boats and zepplins and provide timers for arrivals/departures, make a module
-- within everarrow called PublicTransporation Its just a togglable option that puts a moveable button on the screen or minimap(user choice) that
-- when you hover over it/click it, it provides where all the zepplins are and boats and timers for them, tram included from sw to if".
-- The times are Ships.lua's: your rides, the calls at the docks, guild and group, else the server's clock ("~": not looked at yet).
--   the button   on the screen or on the minimap's edge; at a dock or on board it says how long still
--   the board    hover: it shows while you point at the button or at it; click: it stays. Every ship with where it is between its docks and when it
--                comes and leaves at each; the ones near you first. A click on a dock: the arrow leads there
local I = EverArrow
local T, D, TR, SH, P = I.T, I.Data, I.Travel, I.Ships, I.Panel
local K = P.Kit
local PT = {}
I.PublicTransportation = PT

local SIZE = 40                               -- (the button)
local AT_DOCK = 120                            -- (yd: at a dock, its ships' times are on the button)
local W, ROW, PAD = 452, 40, 12
local ICON = { boat = "boat", zeppelin = "zeppelin", tram = "tram" }      -- (Media\pt_...: art/transport.py)
-- the docks by the names on their signs (the flight master nearby is sometimes another town's)
local DOCK = { [1] = "Ratchet", [2] = "Booty Bay", [3] = "Grom'gol", [4] = "Orgrimmar", [5] = "Menethil Harbor", [6] = "Theramore", [7] = "Rut'theran Village",
  [8] = "Auberdine", [9] = "Menethil Harbor", [10] = "Auberdine", [11] = "Grom'gol", [12] = "Undercity", [13] = "Orgrimmar", [14] = "Undercity",
  [15] = "Feathermoon", [16] = "Feralas coast", [17] = "Southshore", [18] = "Steamwheedle Port", [19] = "Riverglades", [20] = "Dalaran",
  [21] = "Zephras Isle", [22] = "Mulgore", [23] = "Zephras Isle", [24] = "Auberdine", [25] = "Stormwind", [1101] = "Ironforge", [1102] = "Stormwind" }
local TRAM = { 176080, 176082 }

function PT.Cfg()
  local c = I.db.transport
  if type(c) ~= "table" then c = {}; I.db.transport = c end
  return c
end
function PT.On() return I.db ~= nil and PT.Cfg().on == true end

-- (known only roughly: in steps of ten seconds)
local function clock(ms, sure, er)
  if not sure and (er or 0) > 8000 then ms = math.floor(ms / 10000 + 0.5) * 10000 end
  return (sure and "" or "~") .. SH.Clock(ms)
end
local function mine(f) return f == nil or f == (I.player.faction == "A" and "Alliance" or "Horde") end

-- ------------------------------------------------------------------ what there is
-- lines = { { ids, kind, faction, stops = { { name, pt, k } } } }: one a ship; the tram's two cars are one line
local lines
local function build()
  if lines then return lines end
  local R = SH.Routes()
  if not next(R) then return {} end
  lines = {}
  local seen = {}
  local function add(ids)
    local r = R[ids[1]]
    if not r then return end
    local l = { ids = ids, id = ids[1], kind = r.kind, faction = r.faction, stops = {} }
    for k, st in ipairs(r.stops) do l.stops[k] = { name = DOCK[st.dock] or st.pt and TR.PlaceName(st.pt) or "?", dock = st.dock, pt = st.pt, k = k } end
    for _, id in ipairs(ids) do seen[id] = true end
    lines[#lines + 1] = l
  end
  if R[TRAM[1]] and R[TRAM[2]] then add(TRAM) end
  local ids = {}
  for id in pairs(R) do if not seen[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  for _, id in ipairs(ids) do add({ id }) end
  return lines
end
-- the stop of route `id` at a dock (the tram's cars count theirs the other way round)
local function stopAt(id, dock)
  for k, st in ipairs(SH.Routes()[id].stops) do if st.dock == dock then return k end end
end
-- when something is at a line's dock: -> { here, leaves, comes, sure } of the one that matters first (nil: not known)
function PT.At(l, s)
  local best
  for _, id in ipairs(l.ids) do
    local k = stopAt(id, s.dock)
    local a = k and SH.At(id, k)
    -- (one that stands there; else the first to come)
    if a and (not best or a.here and not best.here or a.here == best.here and (a.here and a.leaves > best.leaves or not a.here and a.comes < best.comes)) then best = a end
  end
  return best
end
-- where a line's ships are between its docks: -> { { at (0 the first dock, 1 the second, ...), here } ... }
function PT.Between(l)
  local out = {}
  for _, id in ipairs(l.ids) do
    local e = SH.Known(id)
    local r, now = SH.Routes()[id], I.Nav.ServerMs()
    if e and now then
      local n, t = #r.stops, (now - e.s) % r.P
      local at = {}
      for k, st in ipairs(r.stops) do at[k] = stopAt(l.id, st.dock) - 1 end
      for k, st in ipairs(r.stops) do
        local nx = k % n + 1
        local stay = (st.d - st.a) % r.P
        local since = (t - st.a) % r.P
        if since < stay then out[#out + 1] = { at = at[k], here = true } break end
        local whole = (r.stops[nx].a - st.d) % r.P
        local gone = (t - st.d) % r.P
        if gone < whole then out[#out + 1] = { at = at[k] + (at[nx] - at[k]) * gone / whole, right = at[nx] > at[k] } break end
      end
    end
  end
  return out
end
local function nearest(l, here)
  local bs, bd
  for _, s in ipairs(l.stops) do
    local d = here and s.pt and s.pt.i == here.i and D.Dist(here, s.pt)
    if d and (not bd or d < bd) then bs, bd = s, d end
  end
  return bs, bd
end
-- the lines in the order of the board: yours by how far their nearest dock is, then the other side's
function PT.Lines()
  local here = D:PlayerPos()
  local out = {}
  for k, l in ipairs(build()) do
    if mine(l.faction) or PT.Cfg().both ~= false then
      local s, d = nearest(l, here)
      out[#out + 1] = { l = l, mine = mine(l.faction), near = s, d = d, k = k }
    end
  end
  table.sort(out, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    if (a.d or 1e9) ~= (b.d or 1e9) then return (a.d or 1e9) < (b.d or 1e9) end
    return a.k < b.k
  end)
  return out
end
-- now, for the button and the board's first line: -> text, clock, kind (nil: neither on board nor at a dock)
function PT.Now()
  local on, r, left, sure = SH.Aboard()
  if on then
    if not (r and left) then return "On board", nil, r and r.kind end
    local best
    for k, st in ipairs(r.stops) do local a = SH.At(r.id, k); if a and (not best or a.comes < best[1]) then best = { a.comes, st.dock } end end
    return I.L("On board: docks at %s in", DOCK[best[2]] or "?"), clock(left, sure), r.kind
  end
  local here = D:PlayerPos()
  local bl, bs, ba, bw
  for _, l in ipairs(here and build() or {}) do
    if mine(l.faction) then
      for _, s in ipairs(l.stops) do
        if s.pt and s.pt.i == here.i and D.Dist(here, s.pt) < AT_DOCK then
          local a = PT.At(l, s)
          local w = a and (a.here and a.leaves or a.comes)
          if w and (not bw or w < bw) then bl, bs, ba, bw = l, s, a, w end
        end
      end
    end
  end
  if not bl then return nil end
  -- (where to: the next dock after this one)
  local to = bl.stops[bs.k % #bl.stops + 1]
  local name = to and to.name or "?"
  if ba.about then return I.L("To %s: due about now", name), nil, bl.kind end
  return I.L(ba.here and "To %s: leaves in" or "To %s: comes in", name), clock(bw, ba.sure, ba.er), bl.kind, ba.here
end

-- ------------------------------------------------------------------ the board
local btn, board
local function tint(o, key) if o.lk ~= key then o.lk = key; K.shade(o) end end
-- the pictures in the size nearest above the one on the screen: the game shrinks a big one roughly, with jagged edges (as the dial's, Panel.lua)
local pics = {}
local function sharpen(t, high)
  local sc = t.of:GetEffectiveScale()
  if type(sc) ~= "number" or sc <= 0 then sc = 1 end
  local px = t.size * sc * high / 768
  local z = px <= 18 and 16 or px <= 36 and 32 or (px <= 72 or t.name ~= "disc") and 64 or 128
  if t.z ~= z or t.drawn ~= t.name then t.z, t.drawn = z, t.name; t:SetTexture(I.MEDIA .. "pt_" .. t.name .. z) end
end
local function screen()
  local _, high
  if GetPhysicalScreenSize then _, high = GetPhysicalScreenSize() end
  return type(high) == "number" and high > 0 and high or 768
end
-- (another scale of the window or the screen: looked at whenever it is drawn)
local function sharp(of) local high = screen(); for _, t in ipairs(pics) do if t.top == of then sharpen(t, high) end end end
local function pic(f, top, name, size, layer, sub)
  local t = f:CreateTexture(nil, layer, nil, sub)
  t:SetSize(size, size)
  t.of, t.top, t.name, t.size = f, top, name, size
  pics[#pics + 1] = t
  sharpen(t, screen())
  return t
end
local function lead(s)
  if not s.pt then return end
  -- (a target of its own, not one of your /ways; Providers.lua: whatever you pick next takes its place)
  I:SetTarget({ source = "transport", pt = { i = s.pt.i, x = s.pt.x, y = s.pt.y, z = s.pt.z }, title = s.name, priority = 93 })
end
local function makeRow(f)
  local r = CreateFrame("Frame", nil, f)
  r:SetSize(W - 2 * PAD, ROW)
  r.box = K.round(r, "bg2", 4)
  r.icon = pic(r, f, "boat", 24, "ARTWORK"); r.icon:SetPoint("LEFT", 8, 0); K.wear(r.icon, "gold")
  -- the way between the docks, and what is on it
  r.way = CreateFrame("Frame", nil, r); r.way:SetSize(120, 4); r.way:SetPoint("CENTER", 16, 9); K.round(r.way, "track", 2)
  -- (on a frame of their own over it: a line in a frame inside the row is drawn over all the row's own pictures)
  local top = CreateFrame("Frame", nil, r); top:SetAllPoints(); top:SetFrameLevel(r.way:GetFrameLevel() + 1); top:EnableMouse(false)
  r.ends, r.dots = {}, {}
  for k = 1, 3 do local t = pic(top, f, "disc", 8, "ARTWORK", 1); K.wear(t, "dim"); r.ends[k] = t end
  for k = 1, 2 do local t = pic(top, f, "boat", 18, "OVERLAY"); K.wear(t, "gold"); r.dots[k] = t end
  r.stops = {}
  for k = 1, 3 do
    local b = CreateFrame("Button", nil, r)
    b:SetHeight(ROW - 4)
    b.hl = K.round(b, nil, 4, "HIGHLIGHT", 0); b.hl:SetVertexColor(1, 1, 1, 0.07)
    b.name = K.word(b, 13, "text"); b.name:SetWordWrap(false)
    b.time = K.word(b, 12, "dim"); b.time:SetWordWrap(false)
    b:SetScript("OnClick", function() if b.s then lead(b.s) end end)
    b:SetScript("OnEnter", function() if b.s then GameTooltip:SetOwner(b, "ANCHOR_TOP"); GameTooltip:SetText(I.Tr(b.s.name), 1, 1, 1); GameTooltip:AddLine(I.Tr("Click: the arrow leads you to this dock"), 0.7, 0.7, 0.7); GameTooltip:Show() end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.stops[k] = b
  end
  return r
end
local function layRow(r, n)
  if r.n == n then return end
  r.n = n
  local full = W - 2 * PAD - 40
  r.way:SetWidth(n == 3 and 190 or 104)
  r.way:ClearAllPoints(); r.way:SetPoint("CENTER", r, "LEFT", 40 + full / 2, n == 3 and 14 or 0)
  for k, b in ipairs(r.stops) do
    b:SetShown(k <= n)
    if k <= n then
      local w = n == 3 and (full - 8) / 3 or (full - 124) / 2
      b:ClearAllPoints(); b:SetWidth(w)
      if n == 3 then b:SetHeight(ROW - 12); b:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 40 + (k - 1) * (w + 2), 1)
      else b:SetHeight(ROW - 4); b:SetPoint("LEFT", r, "LEFT", k == 1 and 40 or 40 + full - w - 4, 0) end
      local j = k == 1 and "LEFT" or k == n and "RIGHT" or "CENTER"
      for i, o in ipairs({ b.name, b.time }) do
        o:ClearAllPoints(); o:SetJustifyH(j); o:SetWidth(w - 8)
        o:SetPoint("CENTER", b, "CENTER", 0, i == 1 and 8 or -7)
      end
    end
  end
  for k, t in ipairs(r.ends) do
    t:SetShown(k <= n)
    if k <= n then t:ClearAllPoints(); t:SetPoint("CENTER", r.way, "LEFT", r.way:GetWidth() * (k - 1) / (n - 1), 0) end
  end
end
local function fillRow(r, e, here)
  local l = e.l
  r.e = e
  local n = #l.stops
  layRow(r, n)
  r.icon.name = ICON[l.kind] or "boat"
  r:SetAlpha(e.mine and 1 or 0.6)
  for k, s in ipairs(l.stops) do
    local b = r.stops[k]
    b.s = s
    b.name:SetText(s.name)
    local a = PT.At(l, s)
    if not a then b.time:SetText("not timed yet"); tint(b.time, "dim")
    elseif a.about then b.time:SetText("due about now"); tint(b.time, "gold")
    elseif a.here then b.time:SetText(I.L("leaves in %s", clock(a.leaves, a.sure, a.er))); tint(b.time, "good")
    else b.time:SetText(I.L("comes in %s", clock(a.comes, a.sure, a.er))); tint(b.time, "dim") end
    -- (the dock you stand at)
    tint(b.name, here and s.pt and s.pt.i == here.i and D.Dist(here, s.pt) < AT_DOCK and "gold" or "text")
  end
  local at = PT.Between(l)
  for k, t in ipairs(r.dots) do
    local q = at[k]
    t:SetShown(q ~= nil)
    if q then
      t.name = ICON[l.kind] or "boat"
      -- (drawn with its nose to the left: turned round when it goes right, or stands at the left dock)
      local right = q.right or q.here and q.at == 0
      t:SetTexCoord(right and 1 or 0, right and 0 or 1, 0, 1)
      t:ClearAllPoints(); t:SetPoint("CENTER", r.way, "LEFT", r.way:GetWidth() * q.at / math.max(1, n - 1), 0)
      tint(t, q.here and "good" or "gold")
    end
  end
end
local function over(f) return f and f:IsShown() and f.IsMouseOver and f:IsMouseOver() end
local function drawBoard()
  local list, here = PT.Lines(), D:PlayerPos()
  local text, left = PT.Now()
  board.now:SetText(text and (I.Tr(text) .. (left and " " .. left or "")) or "")
  local y = text and 58 or 38
  local head, any, rough
  for k, e in ipairs(list) do
    if not e.mine and not head then head = true; board.other:ClearAllPoints(); board.other:SetPoint("TOPLEFT", PAD, -y - 4); y = y + 22 end
    local r = board.rows[k]
    if not r then r = makeRow(board); board.rows[k] = r end
    r:Show(); r:ClearAllPoints(); r:SetPoint("TOPLEFT", PAD, -y)
    fillRow(r, e, here)
    y = y + ROW + 4
    any = true
    for _, id in ipairs(e.l.ids) do local q, sure = SH.Known(id); if q and not sure then rough = true end end
  end
  for k = #list + 1, #board.rows do board.rows[k]:Hide() end
  board.other:SetShown(head == true)
  board.foot:SetText(not any and "ForeverDB isn't there: no ships known." or rough and "~ worked out from the server's clock. Ride it once and it's exact." or "Click a dock: the arrow leads you there.")
  board.foot:ClearAllPoints(); board.foot:SetPoint("TOPLEFT", PAD, -y - 4)
  board:SetHeight(y + 26)
  local uh = UIParent:GetHeight() or 768
  board:SetScale(math.min(PT.Scale(), (uh - 20) / (y + 26)))
  sharp(board)
end
function PT.Scale() return tonumber(PT.Cfg().board) or 0.9 end
-- beside the button, on the side with the room, as high as it but wholly on the screen
local function placeBoard()
  board:ClearAllPoints()
  if not (btn and btn:IsShown()) then board:SetPoint("CENTER"); return end
  local x, y = btn:GetCenter()
  local u = UIParent:GetEffectiveScale() or 1
  local s, b = (btn:GetEffectiveScale() or 1) / u, board:GetScale() or 1
  local uw, uh = UIParent:GetWidth() or 1365, UIParent:GetHeight() or 768
  x, y = (x or 0) * s, (y or 0) * s
  local half, h = SIZE / 2 * s + 8, (board:GetHeight() or 0) * b
  local top = math.max(math.min(y + h / 2, uh - 8), math.min(h + 8, uh - 8))
  local left = x + half
  if x > uw / 2 then left = x - half - W * b end
  board:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(4, math.min(uw - W * b - 4, left)) / b, top / b)
end
local function buildBoard()
  board = CreateFrame("Frame", "EverArrowTransport", UIParent)
  board:SetSize(W, 300); board:SetFrameStrata("DIALOG"); board:SetClampedToScreen(true); board:EnableMouse(true)
  K.round(board, "bg", 6, "BACKGROUND", -8)
  board.rows = {}
  board.title = K.word(board, 15, "gold", true); board.title:SetPoint("TOPLEFT", PAD, -12); board.title:SetText("Public Transportation")
  board.now = K.word(board, 13, "good"); board.now:SetPoint("TOPLEFT", PAD, -35)
  board.other = K.word(board, 12, "dim"); board.other:SetText("The other faction's")
  board.foot = K.word(board, 12, "dim"); board.foot:SetWidth(W - 2 * PAD); board.foot:SetWordWrap(false)
  local x = CreateFrame("Button", nil, board); x:SetSize(24, 24); x:SetPoint("TOPRIGHT", -8, -7)
  x.t = pic(x, board, "close", 14, "ARTWORK"); x.t:SetPoint("CENTER"); K.wear(x.t, "dim")
  x:SetScript("OnClick", function() PT.Close() end)
  board.x = x
  local g = CreateFrame("Button", nil, board); g:SetSize(24, 24); g:SetPoint("RIGHT", x, "LEFT", -2, 0)
  g.t = pic(g, board, "gear", 16, "ARTWORK"); g.t:SetPoint("CENTER"); K.wear(g.t, "dim")
  g:SetScript("OnClick", function() PT.Close(); I.Menu:Open("transport") end)
  board.gear = g
  board.acc, board.gone = 0, 0
  board:SetScript("OnUpdate", function(f, el)
    f.acc = f.acc + el
    if f.acc < 0.2 then return end
    local dt = f.acc
    f.acc = 0
    -- (hovered open: it goes a moment after you point elsewhere)
    if not f.pinned then
      if over(btn) or over(f) then f.gone = 0 else f.gone = f.gone + dt; if f.gone > 0.4 then PT.Close() return end end
    end
    local ok, e = pcall(drawBoard)
    if not ok then I:Debug(e) end
  end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EverArrowTransport") end
  board:SetScript("OnHide", function(f) f.pinned = nil; GameTooltip:Hide() end)
  board:Hide()
end
function PT.Open(pinned)
  if not D:Load() then return end
  if not board then K.Use(); buildBoard() end
  board.pinned = pinned or board.pinned or nil
  board.gone = 0
  if not board:IsShown() then
    -- (whoever has the time shares it, once in ten minutes at most)
    for _, l in ipairs(build()) do if mine(l.faction) then for _, id in ipairs(l.ids) do local _, sure = SH.Known(id); if not sure then SH.Ask(id) end end end end
    drawBoard(); placeBoard(); board:Show()
  end
end
function PT.Close() if board then board.pinned = nil; board:Hide() end end
function PT.IsOpen() return board ~= nil and board:IsShown() end
function PT.Toggle() if PT.IsOpen() and board.pinned then PT.Close() else PT.Open(true) end end

-- ------------------------------------------------------------------ the button
local function onMinimap() return PT.Cfg().place == "minimap" and Minimap ~= nil end
local function edge()
  local deg = PT.Cfg().angle or 205
  local CC = _G.CommandCenter
  if CC and CC.MinimapEdge then return CC.MinimapEdge(deg, 10) end
  local a, r = math.rad(deg), (Minimap:GetWidth() / 2) + 10
  return math.cos(a) * r, math.sin(a) * r
end
local function placeButton()
  if not btn or btn.moving then return end
  btn:ClearAllPoints()
  if onMinimap() then
    btn:SetParent(Minimap); btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(9); btn:SetScale(31 / SIZE)
    local x, y = edge()
    btn:SetPoint("CENTER", Minimap, "CENTER", x * SIZE / 31, y * SIZE / 31)
  else
    btn:SetParent(UIParent); btn:SetFrameStrata("MEDIUM"); btn:SetScale(tonumber(PT.Cfg().size) or 1)
    T.Place(btn, PT.Cfg().at, "CENTER", 0, -180 / (tonumber(PT.Cfg().size) or 1))
  end
end
local function dragEdge()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  PT.Cfg().angle = math.deg((math.atan2 or math.atan)(cy / s - my, cx / s - mx)) % 360
  btn.moving = nil; placeButton(); btn.moving = true
end
-- the button's words: only at a dock or on board
local function paint()
  local text, left, kind, here = PT.Now()
  btn.icon.name = ICON[kind or ""] or "zeppelin"; sharp(btn)
  tint(btn.icon, text and (here and "good" or "gold") or "text")
  -- (due about now: only the sign for "about")
  if text and not left and not SH.Aboard() then left = "~" end
  btn.time:SetText(left or "")
  btn.pill:SetShown(left ~= nil)
  if left then btn.pill:SetWidth(math.max(34, (btn.time:GetStringWidth() or 28) + 12)) end
end
local function buildButton()
  btn = CreateFrame("Button", "EverArrowTransportButton", UIParent)
  btn:SetSize(SIZE, SIZE); btn:SetClampedToScreen(true); btn:SetMovable(true)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp"); btn:RegisterForDrag("LeftButton")
  local function disc(size, key, sub) local t = pic(btn, btn, "disc", size, "BACKGROUND", sub); t:SetPoint("CENTER"); return K.wear(t, key) end
  disc(SIZE, "gold", 0); disc(SIZE - 3, "bg", 1)
  btn.icon = pic(btn, btn, "zeppelin", 24, "ARTWORK"); btn.icon:SetPoint("CENTER"); K.wear(btn.icon, "text")
  btn.hl = pic(btn, btn, "disc", SIZE - 3, "HIGHLIGHT"); btn.hl:SetPoint("CENTER"); btn.hl:SetVertexColor(1, 1, 1, 0.1)
  btn.pill = CreateFrame("Frame", nil, btn); btn.pill:SetSize(40, 16); btn.pill:SetPoint("TOP", btn, "BOTTOM", 0, 5); btn.pill:EnableMouse(false); K.round(btn.pill, "bg", 6)
  btn.time = K.word(btn.pill, 12, "text", true, "CENTER"); btn.time:SetPoint("CENTER", 0, 0)
  btn:SetScript("OnEnter", function() if not btn.moving then PT.Open() end end)
  btn:SetScript("OnClick", function(_, b)
    if b == "RightButton" then PT.Close(); I.Menu:Open("transport") else PT.Toggle() end
  end)
  btn:SetScript("OnDragStart", function(b)
    if PT.Cfg().locked then return end
    PT.Close()
    b.moving = true
    if onMinimap() then b:SetScript("OnUpdate", dragEdge) else b:StartMoving() end
  end)
  btn:SetScript("OnDragStop", function(b)
    if not b.moving then return end
    b.moving = nil
    if onMinimap() then b:SetScript("OnUpdate", nil)
    else
      b:StopMovingOrSizing()
      local x, y = b:GetCenter()
      local s = b:GetScale() or 1
      -- (kept from the screen's middle to its own)
      if x then PT.Cfg().at = { "CENTER", x - (UIParent:GetWidth() or 0) / 2 / s, y - (UIParent:GetHeight() or 0) / 2 / s } end
    end
    placeButton()
  end)
  local CC = _G.CommandCenter
  if CC and CC.OnMinimapChange then pcall(CC.OnMinimapChange, CC, function() if btn and onMinimap() then placeButton() end end) end
end
function PT.Refresh()
  if not PT.On() then if btn then btn:Hide() end PT.Close() return end
  if not btn then K.Use(); buildButton() end
  placeButton(); paint(); btn:Show()
end
-- (switched by hand, wherever: decided, the card at a dock doesn't ask any more)
function PT.Set(on) PT.Cfg().on = on and true or nil; if I.Intro then I.Intro.Store().seen.transport = true end PT.Refresh() end
-- "off", "minimap" or "screen" in one (the first walk and its card, Intro.lua)
function PT.Where() return not PT.On() and "off" or PT.Cfg().place == "minimap" and "minimap" or "screen" end
function PT.Put(w)
  if w ~= "off" then PT.Cfg().place = w end
  PT.Set(w ~= "off")
end
-- (its middle stays where it is)
function PT.SetSize(v)
  local c = PT.Cfg()
  local s0 = tonumber(c.size) or 1
  if c.at and c.at[1] == "CENTER" then c.at = { "CENTER", (c.at[2] or 0) * s0 / v, (c.at[3] or 0) * s0 / v } end
  c.size = v
  PT.Refresh()
end
function PT.Reset() local c = PT.Cfg(); c.at, c.angle, c.size, c.board, c.locked = nil, nil, nil, nil, nil; PT.Refresh() end

I:On("IN_READY", function()
  PT.Refresh()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function()
    if btn and btn:IsShown() then local ok, e = pcall(paint); if not ok then I:Debug(e) end end
  end) end
end)
I:Command("transport", "where the boats, zeppelins and the tram are, and when they come (on / off: its button)", function(rest)
  rest = (rest or ""):lower()
  if rest == "on" or rest == "off" then PT.Set(rest == "on") return end
  PT.Toggle()
end)
