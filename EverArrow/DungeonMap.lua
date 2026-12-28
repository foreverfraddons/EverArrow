-- EverArrow: the dungeon map, in the world map (M) while you're in a dungeon, with its markers over the minimap too.
-- r96 (user 2026-12-23, chosen from drawn designs: "I just want the steps part from 4, everything else like number 1"; then quests by type with
-- their steps, and "make sure that legend is available for users"):
--   * on top: the run - every boss in his order, grouped by area, ticked off as they fall, you between the last and the next;
--   * the map under it: the land from above, the streets, the rooms (Rooms.lua) as the game's own minimap draws them, your floor in full colour; the
--     bosses' faces, your quests' square signs by type (DungeonQuests.lua), your way in green, the picked quest's in gold;
--   * on the right one card with two sides: the boss (loot, his quests, how far, "Lead me here") and your quests with their steps;
--   * along the bottom: Way / Bosses / Quests / Names, the floors, the zoom, the Legend: what every sign means, and more to hide.
-- From before: hover for details, right-click a quest for the log, "World map" / browsing away shows the game's own map (r83), no marking by hand
-- (r82). The game gives no position inside: Dungeon.lua picks it up as you go. North is up.
-- The views are the same drawing on different frames (V): "world" (in WorldMapFrame), "mini" (on the Minimap, no
-- mouse), "window" (a window of its own: only where the client has no world map frame).
local I = EverArrow
local T = I.T
local DG = I.Dungeon
local DM = {}
I.DungeonMap = DM

local MAX_PICS = 600
local MIN_S, MAX_S = 0.35, 8                  -- yards per pixel
local MAX_LINES = 1400
local CELL = 40                              -- yards: the edges' grid (Dungeon.lua DG.Edges)
-- the minimap's width in yards (the game's zoom steps, indoors and out)
local MINI_YARDS = { [0] = 300, 240, 180, 120, 80, 50 }
local MINI_YARDS_OUT = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }
local DISC, DIAMOND = I.MEDIA .. "disc", I.MEDIA .. "wp_diamond"
local ARROW_TEX = "Interface\\Buttons\\UI-MicroStream-Yellow"   -- (points down; turned half round for up)
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local function cfg()
  I.db.dmap = type(I.db.dmap) == "table" and I.db.dmap or {}
  return I.db.dmap
end
DM.Cfg = cfg

-- ------------------------------------------------------------------ the legend: what can be shown
local COL = {
  you = { 0.25, 1, 0.54 }, route = { 0.25, 1, 0.54 }, target = { 0.55, 1, 0.7 }, qway = { 0.94, 0.71, 0.27 }, boss = { 0.72, 0.1, 0.08 }, rare = { 0.62, 0.62, 0.7 },
  quest = { 1, 0.82, 0.1 }, stairs = { 0.45, 0.9, 1 }, door = { 0.25, 0.75, 0.4 }, area = { 0.96, 0.88, 0.68 }, land = { 0.45, 0.55, 0.3 },
  stop = { 1, 0.8, 0.3 },
}
local LEGEND = {
  { key = "you", label = "You", tex = DISC, c = COL.you, what = "The last place EverArrow is sure of" },
  { key = "route", label = "Your way", tex = DIAMOND, c = COL.route, what = "Green: where you're led. Gold: to the quest you picked" },
  { key = "bosses", label = "Bosses", tex = DISC, c = COL.boss, what = "Click one for his loot and the way to him" },
  { key = "rares", label = "Rare enemies", tex = DISC, c = COL.rare, what = "Not in every run, or worth a look" },
  { key = "quests", label = "Quests", tex = I.MEDIA .. "sq_fill", c = COL.quest, what = "The square signs on the left" },
  { key = "doors", label = "Entrances", tex = DISC, c = COL.door, what = "The ways in and out" },
  { key = "stairs", label = "Stairs up and down", tex = ARROW_TEX, c = COL.stairs, up = true, what = "Click them on the map to see that floor" },
  { key = "names", label = "Area names", text = "Aa", c = COL.area, what = "What each part is called" },
  { key = "floors", label = "Other floors", text = "=", c = COL.rare, what = "Rooms over and under yours, faint" },
  { key = "land", label = "Surroundings", tex = DISC, c = COL.land, what = "The land around it" },
  -- (only there while an addon - Questicus - has numbered your run)
  { key = "stops", label = "Stops of your run", text = "1", c = COL.stop, what = "Doors, levers and more, numbered in order" },
}
DM.LEGEND = LEGEND
local function shown(key)
  local h = cfg().hide
  return not (type(h) == "table" and h[key])
end
DM.Shown = shown
function DM.Toggle(key)
  local c = cfg()
  c.hide = type(c.hide) == "table" and c.hide or {}
  c.hide[key] = not c.hide[key] or nil
  DM.Draw()
end

local views = {}                              -- kind -> V
DM.Views = views
local draw

-- ------------------------------------------------------------------ one view
local function scaleOf(V) return V.yards or V.s or 1 end
local function sizeOf(V)
  local w = V.canvas.GetWidth and V.canvas:GetWidth() or 0
  local h = V.canvas.GetHeight and V.canvas:GetHeight() or 0
  if type(w) ~= "number" or w < 50 then w = V.W0 or 420 end
  if type(h) ~= "number" or h < 50 then h = V.H0 or 360 end
  return w, h
end
-- world (x north, y west) -> canvas pixels from its centre (right = east, up = north)
local function toPx(V, x, y)
  local s = scaleOf(V)
  return -(y - V.cy) / s, (x - V.cx) / s
end
local function toWorld(V, px, py)
  local s = scaleOf(V)
  return V.cx + py * s, V.cy - px * s
end
DM.ToPx, DM.ToWorld = toPx, toWorld
local function inView(V, px, py, m)
  m = m or 20
  return math.abs(px) <= V.w / 2 + m and math.abs(py) <= V.h / 2 + m
end
-- (the minimap is round: everything on it is cut to the circle)
local function masked(V, region)
  if V.mask and region.AddMaskTexture then pcall(region.AddMaskTexture, region, V.mask) end
  return region
end
local function clampS(s) return math.max(MIN_S, math.min(MAX_S, s)) end
-- the whole dungeon in view: its middle, and the scale that fits it
-- (a place in pieces: the one a spot lies in, or the nearest)
local function partAt(P, x, y)
  local best, bd
  for i, p in ipairs(P) do
    local dx, dy = math.max(p[1] - x, 0, x - p[2]), math.max(p[3] - y, 0, y - p[4])
    local d = dx * dx + dy * dy
    if not bd or d < bd then best, bd = i, d end
  end
  return best
end
-- the piece in view (you, while the map follows you; the first while nobody knows where you are) -> its number, all of them, yours
local function partOf(V, S)
  local R = S and DG.Rooms and DG.Rooms(S.inst)
  local P = R and R.parts
  if not P then return nil end
  local e = DG.Estimate()
  local mine = e and partAt(P, e.x, e.y) or nil
  if V.follow or not V.cx then return mine or 1, P, mine end
  return partAt(P, V.cx, V.cy), P, mine
end
DM.PartOf = partOf
local function bounds(inst)
  local R = DG.Rooms and DG.Rooms(inst)
  if not R or (#R.groups == 0 and not R.box) then return nil end
  if not R.box then
    local b = { 1e9, -1e9, 1e9, -1e9 }
    for _, g in ipairs(R.groups) do b[1], b[2] = math.min(b[1], g.x0), math.max(b[2], g.x1); b[3], b[4] = math.min(b[3], g.y0), math.max(b[4], g.y1) end
    -- (open air: the land's own reach, as far as something stands on it)
    if R.open then
      for _, list in pairs(DG.Index and DG.Index(inst).keys or {}) do
        for _, p in ipairs(list) do b[1], b[2] = math.min(b[1], p.x), math.max(b[2], p.x); b[3], b[4] = math.min(b[3], p.y), math.max(b[4], p.y) end
      end
    end
    R.box = b
  end
  return R.box
end
-- the floors with names of their own (Rooms.lua), the one shown in this view, yours; nil: none here
function DM.FloorShown(V)
  local S = DG.State()
  local R = S and DG.Rooms and DG.Rooms(S.inst)
  if not (R and R.floors) then return nil end
  local mine = DG.FloorNow()
  return R.floors, V.vz and DG.LevelAt(S.inst, V.vz) or mine, mine
end
local function fit(V)
  local S = DG.State()
  local k, P = partOf(V, S)
  -- (a place with floors of its own: the one shown)
  local F, fk = DM.FloorShown(V)
  local b = P and P[k] or F and fk and F[fk].box or S and bounds(S.inst)
  if not b then return false end
  local w, h = sizeOf(V)
  local cw = DM.CardWidth and DM.CardWidth(V) or 0
  V.s = clampS(math.max((b[4] - b[3]) / math.max(50, w - cw - 30), (b[2] - b[1]) / math.max(50, h - 70)))
  V.cx, V.cy = (b[1] + b[2]) / 2, (b[3] + b[4]) / 2 - cw / 2 * V.s
  V.follow = false
  return true
end
DM.Fit = fit

local function line(V, r, g, b, a, w, x1, y1, x2, y2, layer)
  -- (on the round minimap: only what lies inside the circle - a line can't always be cut to it)
  if V.mask then
    local rr = (math.min(V.w, V.h) / 2 - 2) ^ 2
    if x1 * x1 + y1 * y1 > rr or x2 * x2 + y2 * y2 > rr then return end
  end
  V.nLines = V.nLines + 1
  local l = V.lines[V.nLines]
  if not l then
    l = masked(V, V.canvas:CreateLine(nil, "ARTWORK"))
    V.lines[V.nLines] = l
  end
  if l.SetDrawLayer then l:SetDrawLayer("ARTWORK", layer or 0) end
  l:SetColorTexture(r, g, b, a)
  l:SetThickness(w)
  l:SetStartPoint("CENTER", V.canvas, x1, y1)
  l:SetEndPoint("CENTER", V.canvas, x2, y2)
  l:Show()
end
local function mark(V, key, tex, size, x, y, r, g, b, a, rot)
  local m = V.marks[key]
  if not m then
    m = masked(V, V.canvas:CreateTexture(nil, "OVERLAY"))
    V.marks[key] = m
  end
  m:SetTexture(tex)
  m:SetSize(size, size)
  m:SetVertexColor(r, g, b, a or 1)
  if m.SetRotation then m:SetRotation(rot or 0) end
  m:ClearAllPoints()
  m:SetPoint("CENTER", V.canvas, "CENTER", x, y)
  m:Show()
  m.used = true
  return m
end

-- names on the map: on a dark plate, never one over another (nor over a marker) -> shown or not
local function hits(V, x0, x1, y0, y1)
  for _, r in ipairs(V.rects) do
    if x0 < r[2] and x1 > r[1] and y0 < r[4] and y1 > r[3] then return true end
  end
  return false
end
local function claim(V, x, y, w, h) V.rects[#V.rects + 1] = { x - w / 2, x + w / 2, y - h / 2, y + h / 2 } end
local function label(V, text, px, py, off, o)
  if V.mini then return false end
  V.nLabels = V.nLabels + 1
  local l = V.labels[V.nLabels]
  if not l then
    l = { plate = V.over:CreateTexture(nil, "ARTWORK"), fs = V.over:CreateFontString(nil, "OVERLAY") }
    V.labels[V.nLabels] = l
  end
  if l.size ~= o.size then l.fs:SetFont(T.FONT, o.size, "OUTLINE"); l.size = o.size end
  l.fs:SetText(text)
  local w = l.fs.GetStringWidth and l.fs:GetStringWidth() or 0
  if type(w) ~= "number" or w < 4 then w = #text * o.size * 0.52 end
  local W, H = w + 10, o.size + 6
  local spots = o.mid and { { 0, 0 } } or { { 0, -(off + H / 2) }, { 0, off + H / 2 }, { off + W / 2, 0 }, { -(off + W / 2), 0 } }
  for _, s in ipairs(spots) do
    local x, y = px + s[1], py + s[2]
    if o.force or (math.abs(x) + W / 2 < V.w / 2 and math.abs(y) + H / 2 < V.h / 2 and not hits(V, x - W / 2, x + W / 2, y - H / 2, y + H / 2)) then
      claim(V, x, y, W, H)
      l.fs:ClearAllPoints(); l.fs:SetPoint("CENTER", V.canvas, "CENTER", x, y)
      l.fs:SetTextColor(o.c[1], o.c[2], o.c[3], o.a or 1)
      if o.plate ~= false then
        l.plate:SetColorTexture(0.04, 0.03, 0.02, o.pa or 0.72)
        l.plate:SetSize(W, H)
        l.plate:ClearAllPoints(); l.plate:SetPoint("CENTER", V.canvas, "CENTER", x, y)
        l.plate:Show()
      else
        l.plate:Hide()
      end
      l.fs:Show()
      return true
    end
  end
  V.nLabels = V.nLabels - 1
  return false
end

-- one picture: its texture box is the turned picture's upright bounding box, and its 4 corners' texture coords put the
-- picture in it turned (affine SetTexCoord - no SetRotation, which only turns the image inside an upright box, scaled
-- down); what falls outside the picture is clamped to clear
-- st: soft (a floor whose pictures are toned down) / deep (the land over or under a closed floor) / land (dark) / open (the land when it is the map) / other (another floor, over or under yours) / street / near / mine
local LOOK = {
  land = { "BACKGROUND", 3, 0.42, 0.42, 0.42, 1 }, open = { "BACKGROUND", 3, 0.92, 0.92, 0.92, 1 },
  other = { "BORDER", 0, 0.55, 0.55, 0.62, 0.2, true }, street = { "BORDER", 1, 1, 1, 1, 1 },
  soft = { "BORDER", 3, 0.74, 0.8, 0.88, 1 }, deep = { "BACKGROUND", 3, 0.2, 0.2, 0.23, 1 },
  near = { "BORDER", 2, 0.86, 0.86, 0.86, 1 }, mine = { "BORDER", 3, 1, 1, 1, 1 },
}
local function pic(V, p, px, py, s, st)
  if V.nPics >= MAX_PICS then return end
  V.nPics = V.nPics + 1
  local tx = V.byPic[p]
  if not tx then
    tx = table.remove(V.free) or masked(V, V.canvas:CreateTexture(nil, "BORDER"))
    V.byPic[p] = tx
    tx._s, tx._st = nil, nil
    tx:SetTexture(p.f, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  end
  tx._used = true
  if tx._s ~= s then
    -- (a hair larger than it is: the pictures' edges fade over half a dot, which left dark seams between neighbours)
    local w, h = p.w / s * 1.004 + 0.8, p.h / s * 1.004 + 0.8
    local ca, sa = math.cos(p.a), math.sin(p.a)
    local bw, bh = w * math.abs(ca) + h * math.abs(sa), w * math.abs(sa) + h * math.abs(ca)
    tx:SetSize(math.max(1, bw), math.max(1, bh))
    -- (a box corner (ex right, ny up, px from the middle) -> into the picture's own axes -> u, v (v down))
    local function uv(ex, ny)
      local lu, lv = ex * ca + ny * sa, -ex * sa + ny * ca
      return lu / w + 0.5, 0.5 - lv / h
    end
    local ulx, uly = uv(-bw / 2, bh / 2)
    local llx, lly = uv(-bw / 2, -bh / 2)
    local urx, ury = uv(bw / 2, bh / 2)
    local lrx, lry = uv(bw / 2, -bh / 2)
    tx:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
    tx._s = s
  end
  if tx._st ~= st then
    local k = LOOK[st]
    if tx.SetDrawLayer then tx:SetDrawLayer(k[1], k[2]) end
    if tx.SetDesaturated then tx:SetDesaturated(k[7] or false) end
    tx:SetVertexColor(k[3], k[4], k[5], k[6])
    tx._st = st
  end
  tx:ClearAllPoints()
  tx:SetPoint("CENTER", V.canvas, "CENTER", px, py)
  tx:Show()
end
-- is height range [z0, z1] on the floor at height vz
local function onFloor(vz, z0, z1) return not vz or (vz >= z0 - 4 and vz <= z1 + 2) end
DM.OnFloor = onFloor
-- how each room is drawn with the floor at height vz shown -> { [group] = look }
local lookCache = {}
local function looks(inst, R, vz)
  local key = inst .. ":" .. (vz and math.floor(vz + 0.5) or "-")
  if lookCache.key == key then return lookCache.t end
  local out, floor = {}, {}
  local levels = DG.Levels and #DG.Levels(inst) or 0
  -- (floors with names of their own: a room is on one of them; the others faint, and nothing of what's under the open city)
  if R.floors and vz then
    local k = DG.LevelAt(inst, vz)
    for _, g in ipairs(R.groups) do
      if g.fl == k then out[g] = R.floors[k].soft and "soft" or g.out and "street" or "mine"
      elseif not R.floors[k].sky and not g.out then out[g] = "other" end
    end
    lookCache.key, lookCache.t = key, out
    return out
  end
  for _, g in ipairs(R.groups) do
    if g.out then out[g] = "street"
    elseif levels < 2 or not vz or onFloor(vz, g.z0, g.z1) then out[g] = vz and "mine" or "near"; floor[#floor + 1] = g end
  end
  for _, g in ipairs(R.groups) do
    if not out[g] then
      local over
      for _, m in ipairs(floor) do
        if m.x0 < g.x1 and m.x1 > g.x0 and m.y0 < g.y1 and m.y1 > g.y0 and DG.StackedOver(m, g) then over = true; break end
      end
      out[g] = over and "other" or "near"
    end
  end
  lookCache.key, lookCache.t = key, out
  return out
end
local ORDER = { "mine", "soft", "near", "street", "other" }
local function drawRooms(V, S, vz)
  local R = DG.Rooms and DG.Rooms(S.inst)
  if not R then return false end
  if V.mini and not V.full then return true end
  local s = scaleOf(V)
  local L = looks(S.inst, R, vz)
  local under = R.open and "open" or "land"
  if R.floors and vz and not R.floors[DG.LevelAt(S.inst, vz)].sky then under = "deep" end
  if shown("land") or R.open then
    for _, p in ipairs(R.ground or {}) do
      local px, py = toPx(V, p.x, p.y)
      if inView(V, px, py, p.w / s / 2) then pic(V, p, px, py, s, under) end
    end
  end
  -- (the floor shown first: when the pictures run out, it's the others that go)
  for _, st in ipairs(ORDER) do
    if st ~= "other" or shown("floors") then
      for _, g in ipairs(R.groups) do
        if L[g] == st then
          for _, p in ipairs(g.pics) do
            local px, py = toPx(V, p.x, p.y)
            if inView(V, px, py, math.max(p.w, p.h) / s) then pic(V, p, px, py, s, st) end
          end
        end
      end
    end
  end
  return #R.groups > 0 or #R.ground > 0
end

-- ------------------------------------------------------------------ clickable markers
local function tip(owner, lines)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  for k, l in ipairs(lines) do
    if k == 1 then GameTooltip:SetText(l[1], 1, 0.82, 0.2) else GameTooltip:AddLine(l[1], l[2] or 1, l[3] or 1, l[4] or 1, true) end
  end
  GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end
-- a round marker: a rim, its colour, a sign on it
local function button(V, px, py, size, c, sign, rim)
  V.nButtons = V.nButtons + 1
  local b = V.buttons[V.nButtons]
  if not b then
    b = CreateFrame("Button", nil, V.canvas)
    b.rim = b:CreateTexture(nil, "BACKGROUND")
    b.rim:SetTexture(DISC)
    b.rim:SetPoint("CENTER")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.sign = b:CreateFontString(nil, "OVERLAY")
    b.sign:SetPoint("CENTER", 0, 0)
    b.face = b:CreateTexture(nil, "ARTWORK", nil, 1); b.face:SetAllPoints()
    b.tick = b:CreateTexture(nil, "OVERLAY"); b.tick:SetTexture(CHECK); b.tick:SetPoint("BOTTOMRIGHT", 3, -3)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnEnter", function(self)
      if self.rim:IsShown() then self.rim:SetVertexColor(1, 1, 1, 1) end
      if self.onEnter then self.onEnter(self) end
    end)
    b:SetScript("OnLeave", function(self)
      local r = self.rimc
      if r then self.rim:SetVertexColor(r[1], r[2], r[3], 1) end
      untip()
    end)
    b:SetScript("OnClick", function(self, which) if self.onClick then self.onClick(self, which) end end)
    V.buttons[V.nButtons] = b
  end
  -- (used again from the last drawing: nothing of what it was - an entrance kept a boss's click)
  b.onEnter, b.onClick, b.boss, b.quest, b.stair, b.stop = nil, nil, nil, nil, nil, nil
  if b.SetAlpha then b:SetAlpha(1) end
  b.at = { px, py }
  if b.SetFrameLevel and V.canvas.GetFrameLevel then b:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 5) end
  b:SetSize(size, size)
  b.face:Hide(); b.tick:Hide(); b.icon:Show()
  b.icon:SetTexture(DISC)
  if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
  if b.icon.SetRotation then b.icon:SetRotation(0) end
  b.icon:SetVertexColor(c[1], c[2], c[3], 1)
  b.rimc = rim
  if rim then
    b.rim:SetSize(size + 4, size + 4); b.rim:SetVertexColor(rim[1], rim[2], rim[3], 1); b.rim:Show()
  else
    b.rim:Hide()
  end
  if b.signSize ~= size then b.sign:SetFont(T.FONT, math.max(9, math.floor(size * 0.62)), "OUTLINE"); b.signSize = size end
  b.sign:SetText(sign or "")
  b.sign:SetTextColor(1, 1, 1, 1)
  b:ClearAllPoints()
  b:SetPoint("CENTER", V.canvas, "CENTER", px, py)
  b:Show()
  return b
end

-- ------------------------------------------------------------------ the bosses' faces
-- The creature's own portrait (like the target frame's). The game wants its model's number for that, which only a model that has loaded tells: one
-- hidden model asks for one boss at a time, and what it learns is kept (EverArrowDB.dfaces). Until then - or where the game has none - his number.
local asker, asking, askAt, askList, tries = nil, nil, 0, {}, {}
local function faces()
  I.db.dfaces = type(I.db.dfaces) == "table" and I.db.dfaces or {}
  return I.db.dfaces
end
local function readFace()
  if not (asker and asking and asker.GetDisplayInfo) then return false end
  -- (only once this one's model has come: before, the game may still tell the last one's number)
  if not asker.came then return false end
  local ok, d = pcall(asker.GetDisplayInfo, asker)
  if ok and I.Secret and I.Secret(d) then return false end
  if ok and type(d) == "number" and d > 0 then
    if d == asker.last and (GetTime and GetTime() or 0) - askAt < 1.2 then return false end
    asker.last = d
    faces()[asking] = d; asking = nil; return true end
  return false
end
local function askNext()
  local t = GetTime and GetTime() or 0
  if asking then
    if readFace() then DM.Draw()
    elseif t - askAt < 2 then return
    else asking = nil end
  end
  local id = table.remove(askList, 1)
  if not id then if asker then asker:Hide() end return end
  if not asker then
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, UIParent)
    if not (ok and m and m.SetCreature) then askList = {}; tries = setmetatable({}, { __index = function() return 9 end }); return end
    asker = m
    m:SetSize(8, 8); m:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0); m:SetAlpha(0)
    if m.EnableMouse then m:EnableMouse(false) end
    if not pcall(m.SetScript, m, "OnModelLoaded", function(x) x.came = true end) then askList = {}; asker = nil; tries = setmetatable({}, { __index = function() return 9 end }); return end
  end
  tries[id] = (tries[id] or 0) + 1
  asker:Show()
  asking, askAt = id, t
  if asker.ClearModel then pcall(asker.ClearModel, asker) end
  asker.came = false
  if not pcall(asker.SetCreature, asker, id) then asking = nil end
end
function DM.Face(id)
  if not (id and SetPortraitTextureFromCreatureDisplayID) then return nil end
  local d = faces()[id]
  if d then return d end
  if asking ~= id and (tries[id] or 0) < 3 then
    for _, k in ipairs(askList) do if k == id then return nil end end
    askList[#askList + 1] = id
  end
  return nil
end
-- the head on a button: his face, or a disc with his number
local function setFace(b, boss, size, dead, sign)
  local d = boss and DM.Face(boss.id)
  if d and b.faceId ~= d then
    b.faceId = nil
    if pcall(SetPortraitTextureFromCreatureDisplayID, b.face, d) then b.faceId = d end
  end
  local on = d ~= nil and b.faceId == d
  b.face:SetShown(on)
  b.icon:SetShown(not on)
  if on then
    if b.face.SetDesaturated then b.face:SetDesaturated(dead and true or false) end
    local k = dead and 0.45 or 1
    b.face:SetVertexColor(k, k, k, 1)
    b.sign:SetText("")
  else
    b.sign:SetText(sign or "")
  end
  b.tick:SetShown(on and dead and true or false)
  if on and dead then b.tick:SetSize(math.max(10, size * 0.55), math.max(10, size * 0.55)) end
  return on
end
DM.SetFace = setFace

-- a boss's name, short enough to stand under his head
local SHORT = { ["Hurley Blackbreath"] = "Hurley", ["Ribbly Screwspigot"] = "Ribbly", ["Plugger Spazzring"] = "Plugger", ["Princess Moira Bronzebeard"] = "Moira",
  ["Ancient Stone Keeper"] = "Stone Keeper", ["Lady Illucia Barov"] = "Illucia", ["Lord Alexei Barov"] = "Alexei", ["Mechanical Menagerie"] = "Menagerie",
  ["The Four Horsemen"] = "Horsemen", ["Three Little Wolves"] = "Wolves", ["Silithid Royalty"] = "Royalty", ["Doctor Theolen Krastinov"] = "Krastinov" }
local function short(name)
  if SHORT[name] then return SHORT[name] end
  local s = name:match("^(.-) of the ") or name:match("^(.-) the ") or name
  if #s <= 11 then return s end
  local last = s:match("(%S+)$") or s
  if last:find("%d") then last = s:match("(%S+)%s+%S+$") or last end
  return last
end
DM.Short = short

-- ------------------------------------------------------------------ what is picked: a boss or a quest, in the card on the right
local CARD = 262
local function cardOpen(V) return V.card ~= nil and V.card:IsShown() and V.cardOff ~= true end
-- the room the card takes from the map (nothing on a small one)
local function cardWidth(V)
  local w = V.w or sizeOf(V)
  return cardOpen(V) and w > 560 and CARD + 12 or 0
end
-- those spots in view, in the free part of the map
local function frameOn(V, pts, near)
  local x0, x1, y0, y1
  for _, p in ipairs(pts) do
    if p and p.x then
      x0, x1 = math.min(x0 or p.x, p.x), math.max(x1 or p.x, p.x)
      y0, y1 = math.min(y0 or p.y, p.y), math.max(y1 or p.y, p.y)
    end
  end
  if not x0 then return false end
  local w, h = sizeOf(V)
  local cw = cardWidth(V)
  V.s = clampS(math.max(near or 0.8, (y1 - y0) / math.max(50, w - cw - 130), (x1 - x0) / math.max(50, h - 110)))
  V.cx, V.cy = (x0 + x1) / 2, (y0 + y1) / 2 - cw / 2 * V.s
  V.follow = false
  return true
end
DM.FrameOn = frameOn
-- the room somebody stands in: rooms lie over each other, his height says which
function DM.RoomOf(inst, x, y)
  local z = I.Mesh and I.Mesh.SpawnZ and I.Mesh.SpawnZ(inst, x, y)
  return z and DG.RoomAt(inst, x, y, z) or DG.RoomAt(inst, x, y)
end
-- the floor of a spot, where only one room lies there
local function floorOf(V, x, y)
  local S = DG.State()
  local R = S and DG.Rooms(S.inst)
  local z = S and I.Mesh and I.Mesh.SpawnZ and I.Mesh.SpawnZ(S.inst, x, y)
  if R and R.floors then
    local k = z and DG.FloorAt(S.inst, x, y, z)
    if not z then
      for _, g in ipairs(R.groups) do
        if x >= g.x0 and x <= g.x1 and y >= g.y0 and y <= g.y1 then if k and k ~= g.fl then return end k = g.fl end
      end
    end
    if k then V.vz = R.floors[k].z end
    return
  end
  if z then if #DG.Levels(S.inst) >= 2 then V.vz = z end return end
  local one, many = nil, false
  for _, g in ipairs(R and R.groups or {}) do
    if not g.out and x >= g.x0 and x <= g.x1 and y >= g.y0 and y <= g.y1 then
      if one then many = true end
      one = g
    end
  end
  if one and not many and #DG.Levels(S.inst) >= 2 then V.vz = one.z0 + 2 end
end
-- how far it is to walk from where you are taken to be, worked out once for a spot
local function wayTo(V, x, y)
  local S = DG.State()
  local a = S and DG.Estimate()
  if not a then return nil end
  local key = string.format("%d:%.0f:%.0f:%.0f:%.0f", S.inst, a.x / 15, a.y / 15, x, y)
  V.ways = V.ways or {}
  local w = V.ways[key]
  if w then return w end
  if (V.nWays or 0) > 60 then V.ways, V.nWays = {}, 0 end
  w = { { x = a.x, y = a.y } }
  local Mh = I.Mesh
  local ok, p
  if Mh and Mh.Has and Mh.Has(S.inst) then ok, p = pcall(Mh.Path, S.inst, a.x, a.y, x, y, { az = a.z }) end
  for _, q in ipairs(ok and type(p) == "table" and p or {}) do w[#w + 1] = { x = q.x, y = q.y, z = q.z } end
  if #w == 1 then w[2] = { x = x, y = y }; w.guess = true end
  w.d = 0
  for k = 1, #w - 1 do w.d = w.d + math.sqrt((w[k + 1].x - w[k].x) ^ 2 + (w[k + 1].y - w[k].y) ^ 2) end
  V.ways[key], V.nWays = w, (V.nWays or 0) + 1
  return w
end
DM.WayTo = wayTo
local function yards(V, x, y)
  local w = x and wayTo(V, x, y)
  if not w or w.guess then return "" end
  return string.format("%d yd", math.max(5, math.floor(w.d / 5 + 0.5) * 5))
end

local QUAL = { [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
-- a quest sign: a square with its type's picture; its place in the quest when it has one
local function buildSign(parent)
  local b = CreateFrame("Button", nil, parent)
  b.fill = b:CreateTexture(nil, "BACKGROUND"); b.fill:SetAllPoints(); b.fill:SetTexture(I.MEDIA .. "sq_fill"); b.fill:SetVertexColor(0.114, 0.09, 0.063, 1)
  b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -1); b.glow:SetTexture(I.MEDIA .. "sq_fill"); b.glow:SetPoint("TOPLEFT", -4, 4); b.glow:SetPoint("BOTTOMRIGHT", 4, -4)
  b.glow:SetVertexColor(1, 0.92, 0.47, 0.35); b.glow:Hide()
  b.edge = b:CreateTexture(nil, "BORDER"); b.edge:SetAllPoints(); b.edge:SetTexture(I.MEDIA .. "sq_edge")
  b.pic = b:CreateTexture(nil, "ARTWORK"); b.pic:SetPoint("CENTER")
  b.dot = b:CreateTexture(nil, "OVERLAY", nil, 1); b.dot:SetTexture(DISC); b.dot:SetVertexColor(0.94, 0.71, 0.27, 1); b.dot:SetPoint("CENTER", b, "TOPLEFT", 1, -1)
  b.num = b:CreateFontString(nil, "OVERLAY", nil); if b.num.SetDrawLayer then b.num:SetDrawLayer("OVERLAY", 2) end
  b.num:SetPoint("CENTER", b.dot, "CENTER", 0, 0)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  return b
end
-- o: { n = its number, sel = picked, new, later }
local function setSign(b, kind, size, o)
  o = o or {}
  b:SetSize(size, size)
  b.pic:SetTexture(I.MEDIA .. (DG and I.DungeonQuests.KIND[kind] or I.DungeonQuests.KIND.kill)[1])
  b.pic:SetSize(size * 0.72, size * 0.72)
  b.glow:SetShown(o.sel and true or false)
  local c = o.sel and { 1, 0.92, 0.47 } or o.new and { 0.25, 1, 0.35 } or { 0.73, 0.54, 0.23 }
  b.edge:SetVertexColor(c[1], c[2], c[3], 1)
  b:SetAlpha(o.later and not o.sel and 0.55 or 1)
  b.dot:SetShown(o.n ~= nil)
  local d = math.max(11, math.floor(size * 0.52))
  b.dot:SetSize(d + 2, d + 2)
  if b.numSize ~= d then b.num:SetFont(T.FONT, math.max(8, d - 3), ""); b.numSize = d end
  b.num:SetTextColor(0.1, 0.07, 0.02, 1)
  b.num:SetText(o.n and tostring(o.n) or "")
end
DM.BuildSign, DM.SetSign = buildSign, setSign

local function kindOf(b, dead)
  if dead then return "Defeated this run" end
  return b.rare and "Rare enemy" or "Boss"
end
local function buildCard(V)
  if V.card then return V.card end
  local card = CreateFrame("Frame", nil, V.frame)
  V.card = card
  card:SetSize(CARD, 160)
  if card.SetFrameLevel then card:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 40) end
  card:SetPoint("TOPRIGHT", V.canvas, "TOPRIGHT", -10, -10)
  if T.Panel then T.Panel(card, true) end
  card:EnableMouse(true)
  -- two sides: the boss, your quests
  card.tabs = {}
  for k, t in ipairs({ { "b", "Boss" }, { "q", "Quests" } }) do
    local b = CreateFrame("Button", nil, card)
    card.tabs[t[1]] = b
    b:SetSize((CARD - 34) / 2, 26)
    b:SetPoint("TOPLEFT", 4 + (k - 1) * (CARD - 34) / 2, -3)
    b.label = T.Text(b, 13, T.c.text); b.label:SetPoint("CENTER"); b.label:SetText(t[2])
    b.line = b:CreateTexture(nil, "ARTWORK"); b.line:SetPoint("BOTTOMLEFT", 6, 0); b.line:SetPoint("BOTTOMRIGHT", -6, 0); b.line:SetHeight(2)
    b:SetScript("OnClick", function() V.tab = t[1]; V.cardAt = 0; draw(V) end)
  end
  card.close = CreateFrame("Button", nil, card)
  card.close:SetSize(22, 22); card.close:SetPoint("TOPRIGHT", -4, -5)
  card.close.icon = card.close:CreateTexture(nil, "ARTWORK"); card.close.icon:SetSize(11, 11); card.close.icon:SetPoint("CENTER")
  card.close.icon:SetTexture(I.MEDIA .. "i_close"); card.close.icon:SetVertexColor(T.rgba(T.c.dim))
  card.close:SetScript("OnClick", function() V.cardOff = true; draw(V) end)
  -- the boss
  local p = CreateFrame("Frame", nil, card)
  card.bossSide = p
  p:SetPoint("TOPLEFT", 0, -30); p:SetPoint("BOTTOMRIGHT")
  card.head = CreateFrame("Frame", nil, p); card.head:SetSize(44, 44); card.head:SetPoint("TOPLEFT", 12, -10)
  local hd = card.head
  hd.rim = hd:CreateTexture(nil, "BACKGROUND"); hd.rim:SetTexture(DISC); hd.rim:SetPoint("TOPLEFT", -2, 2); hd.rim:SetPoint("BOTTOMRIGHT", 2, -2); hd.rim:SetVertexColor(0.95, 0.78, 0.35, 1)
  hd.icon = hd:CreateTexture(nil, "ARTWORK"); hd.icon:SetAllPoints(); hd.icon:SetTexture(DISC); hd.icon:SetVertexColor(COL.boss[1], COL.boss[2], COL.boss[3], 1)
  hd.face = hd:CreateTexture(nil, "ARTWORK", nil, 1); hd.face:SetAllPoints()
  hd.sign = hd:CreateFontString(nil, "OVERLAY"); hd.sign:SetFont(T.FONT, 20, "OUTLINE"); hd.sign:SetPoint("CENTER")
  hd.tick = hd:CreateTexture(nil, "OVERLAY"); hd.tick:SetTexture(CHECK); hd.tick:SetPoint("BOTTOMRIGHT", 4, -4)
  card.title = T.Text(p, 15, T.c.gold); card.title:SetPoint("TOPLEFT", hd, "TOPRIGHT", 10, -4)
  card.title:SetWidth(CARD - 78); card.title:SetJustifyH("LEFT")
  if card.title.SetWordWrap then card.title:SetWordWrap(false) end
  card.status = T.Text(p, 11, T.c.dim); card.status:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
  card.status:SetWidth(CARD - 76); card.status:SetJustifyH("LEFT")
  if card.status.SetWordWrap then card.status:SetWordWrap(false) end
  card.quests = {}
  for k = 1, 3 do
    local r = CreateFrame("Button", nil, p)
    card.quests[k] = r
    r:SetSize(CARD - 20, 18)
    r.pic = r:CreateTexture(nil, "ARTWORK"); r.pic:SetSize(14, 14); r.pic:SetPoint("LEFT", 4, 0)
    r.label = T.Text(r, 12, T.c.text); r.label:SetPoint("LEFT", 24, 0); r.label:SetPoint("RIGHT", -4, 0); r.label:SetJustifyH("LEFT")
    if r.label.SetWordWrap then r.label:SetWordWrap(false) end
    r:SetScript("OnClick", function(self) if self.qid then DM.ShowQuest(self.qid, V) end end)
    r:SetScript("OnEnter", function(self) self.label:SetTextColor(T.rgba(T.c.gold)) end)
    r:SetScript("OnLeave", function(self) self.label:SetTextColor(T.rgba(T.c.text)) end)
  end
  card.items = {}
  for k = 1, 8 do
    local it = CreateFrame("Button", nil, p)
    it:SetSize(27, 27)
    it.edge = it:CreateTexture(nil, "BACKGROUND"); it.edge:SetPoint("TOPLEFT", -1, 1); it.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    it.icon = it:CreateTexture(nil, "ARTWORK"); it.icon:SetAllPoints()
    if it.icon.SetTexCoord then it.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    it.pct = T.Text(it, 9, T.c.dim); it.pct:SetPoint("TOP", it, "BOTTOM", 0, -2)
    it:SetScript("OnEnter", function(self)
      if not (GameTooltip and self.item) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, self.item.id)
      if not ok then GameTooltip:SetText(self.item.name) end
      GameTooltip:AddLine(string.format("Drops %s%% of the time", self.item.ch >= 1 and string.format("%.0f", self.item.ch) or string.format("%.1f", self.item.ch)), 0.7, 0.7, 0.7)
      GameTooltip:Show()
    end)
    it:SetScript("OnLeave", untip)
    it:SetScript("OnClick", function(self)
      -- (shift-click: its link into chat)
      if not self.item then return end
      if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
        local okI, _, link = pcall(GetItemInfo, self.item.id)
        if okI and link then pcall(ChatEdit_InsertLink, link) end
      end
    end)
    card.items[k] = it
  end
  card.none = T.Text(p, 11, T.c.dim)
  card.yards = T.Text(p, 12, T.c.dim); card.yards:SetPoint("BOTTOMLEFT", 14, 15)
  card.lead = T.Button(p, "Lead me here", 112, 22); card.lead:SetPoint("BOTTOMRIGHT", -10, 10)
  -- the quests
  local q = CreateFrame("Frame", nil, card)
  card.questSide = q
  q:SetPoint("TOPLEFT", 0, -30); q:SetPoint("BOTTOMRIGHT")
  card.rows, card.lines = {}, {}
  card.empty = T.Text(q, 12, T.c.dim); card.empty:SetPoint("TOPLEFT", 12, -10); card.empty:SetWidth(CARD - 24)
  card.sel = q:CreateTexture(nil, "BACKGROUND"); card.sel:SetColorTexture(1, 0.75, 0.5, 0.09)
  card.selEdge = q:CreateTexture(nil, "BORDER"); card.selEdge:SetColorTexture(0.94, 0.71, 0.27, 1); card.selEdge:SetWidth(2)
  card.back = T.Text(q, 11, T.c.dim); card.back:SetWidth(CARD - 46)
  if card.back.SetWordWrap then card.back:SetWordWrap(false) end
  card.qyards = T.Text(q, 12, T.c.dim)
  card.log = T.Button(q, "Log", 40, 21); card.log.tip = "Its page in the quest log"
  card.qlead = T.Button(q, "Lead me here", 100, 21)
  card.more = T.Text(q, 10, T.c.dim); card.more:SetPoint("BOTTOM", 0, 5)
  if card.EnableMouseWheel then card:EnableMouseWheel(true) end
  card:SetScript("OnMouseWheel", function(_, d) V.cardAt = math.max(0, (V.cardAt or 0) - d); draw(V) end)
  card:Hide()
  return card
end
-- the bosses in the run's order: the fallen, those still to come (by the run's numbers when there's a run), the ones that aren't on it
local function runOrder(V)
  local list, of = {}, V.run
  local at = {}
  for k, b in ipairs(DG.Bosses and DG.Bosses() or {}) do
    list[#list + 1] = b
    at[b] = (DG.IsDead(b.name) and 0 or DG.OtherHalf(nil, nil, nil, b.name) and 9000 or of and (of[b.name] and 1000 + (tonumber(of[b.name].n) or 0) * 10 or 5000) or 1000) + k / 1000
  end
  table.sort(list, function(a, b) return at[a] < at[b] end)
  local dead, nxt = 0, nil
  for _, b in ipairs(list) do
    if DG.IsDead(b.name) then dead = dead + 1 elseif not nxt and (not of or of[b.name]) and not DG.OtherHalf(nil, nil, nil, b.name) then nxt = b end
  end
  return list, dead, nxt
end
DM.RunOrder = runOrder
-- the boss the card shows: the one clicked, the one you're led to, the next one
local function cardBoss(V)
  if V.sel then
    for _, l in ipairs({ DG.Bosses(), DG.Rares() }) do for _, b in ipairs(l) do if b.name == V.sel then return b end end end
  end
  local p = DG.Picked and DG.Picked()
  if p and p.kind == "boss" then local b = DG.BossNamed(p.name); if b then return b end end
  local list, _, nxt = runOrder(V)
  return nxt or list[1]
end
local function layBoss(V, b)
  local card, DQ = V.card, I.DungeonQuests
  card.boss = b
  local dead = DG.IsDead and DG.IsDead(b.name)
  card.title:SetText(b.name)
  setFace(card.head, b, 44, dead, b.rare and "" or tostring(b.order or ""))
  local x, y, room = DG.BossSpot(b)
  local S = DG.State()
  local g = x and not room and S and DM.RoomOf(S.inst, x, y)
  local where = room and ("Appears in " .. room) or g and g.name and g.name ~= S.name and g.name or nil
  card.status:SetText(dead and kindOf(b, true) or where or (not x and (b.hint or "Appears during the run")) or kindOf(b))
  local yy = 62
  local nq = 0
  for _, q in ipairs(DQ and DQ.List() or {}) do
    local s
    for _, t in ipairs(q.steps) do if t.bosses and t.bosses[b.name] and not t.done then s = s or t end end
    if s and nq < 3 then
      nq = nq + 1
      local r = card.quests[nq]
      r.qid = q.qid
      r.pic:SetTexture(I.MEDIA .. DQ.KIND[s.kind][1])
      r.label:SetText(q.name)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 10, -yy)
      r:Show()
      yy = yy + 18
    end
  end
  for k = nq + 1, 3 do card.quests[k].qid = nil; card.quests[k]:Hide() end
  if nq > 0 then yy = yy + 5 end
  local loot = DG.Loot and DG.Loot(b.id) or {}
  for k, it in ipairs(card.items) do
    local l = loot[k]
    it.item = l
    if l then
      it:ClearAllPoints(); it:SetPoint("TOPLEFT", 13 + (k - 1) * 30, -yy)
      it.icon:SetTexture(l.icon or 134400)
      if it.icon.SetDesaturated then it.icon:SetDesaturated(dead and true or false) end
      local c = QUAL[l.q] or { 0.4, 0.4, 0.4 }
      it.edge:SetColorTexture(c[1], c[2], c[3], 1)
      it.pct:SetText((l.ch >= 1 and string.format("%.0f", l.ch) or "<1") .. "%")
      it:Show()
    else
      it:Hide()
    end
  end
  card.none:ClearAllPoints(); card.none:SetPoint("TOPLEFT", 13, -yy)
  card.none:SetText(#loot == 0 and "No special loot known yet." or "")
  yy = yy + (#loot == 0 and 16 or 41)
  local picked = DG.Picked and DG.Picked()
  local leading = picked and picked.kind == "boss" and picked.name == b.name
  local can = b.x ~= nil and not (dead and not leading)
  local yd = can and yards(V, b.x, b.y) or ""
  card.yards:SetText(b.about and yd ~= "" and "about " .. yd or yd)
  card.lead:SetText(leading and "Stop leading me" or "Lead me here")
  card.lead:SetShown(can)
  card.lead:SetScript("OnClick", function()
    DG.Pick({ kind = "boss", name = b.name, x = b.x, y = b.y, title = b.name })
    V.sel = b.name
    DM.Draw()
  end)
  card:SetHeight(30 + yy + (can and 40 or 8))
end
-- the quest list, one of them open with its steps
local function qRow(V, k)
  local card = V.card
  local r = card.rows[k]
  if r then return r end
  r = CreateFrame("Button", nil, card.questSide)
  card.rows[k] = r
  r:SetSize(CARD, 25)
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 0.85, 0.5, 0.08); r.hl:Hide()
  r.pic = r:CreateTexture(nil, "ARTWORK"); r.pic:SetSize(16, 16); r.pic:SetPoint("LEFT", 11, 0)
  r.right = T.Text(r, 11, T.c.dim); r.right:SetPoint("RIGHT", -11, 0); r.right:SetJustifyH("RIGHT")
  r.label = r:CreateFontString(nil, "OVERLAY"); r.label:SetFont(T.FONT, 13, ""); r.label:SetPoint("LEFT", 34, 0); r.label:SetPoint("RIGHT", r.right, "LEFT", -6, 0); r.label:SetJustifyH("LEFT")
  if r.label.SetWordWrap then r.label:SetWordWrap(false) end
  r:SetScript("OnEnter", function(self) self.hl:Show(); if self.q then DM.QuestTip(self, self.q) end end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); untip() end)
  r:SetScript("OnClick", function(self, which)
    local q = self.q
    if not q then return end
    untip()
    if which == "RightButton" then if not q.new then DG.OpenQuest(q.qid) end return end
    if V.qsel == q.qid then V.qsel = nil; draw(V) else DM.ShowQuest(q.qid, V) end
  end)
  return r
end
local function qLine(V, k)
  local card = V.card
  local l = card.lines[k]
  if l then return l end
  l = CreateFrame("Frame", nil, card.questSide)
  card.lines[k] = l
  l:SetSize(CARD, 18)
  l.num = T.Text(l, 12, T.c.gold); l.num:SetPoint("CENTER", l, "LEFT", 19, 0)
  l.tick = l:CreateTexture(nil, "ARTWORK"); l.tick:SetTexture(CHECK); l.tick:SetSize(13, 13); l.tick:SetPoint("CENTER", l, "LEFT", 19, 0)
  l.count = l:CreateFontString(nil, "OVERLAY"); l.count:SetFont(T.FONT, 12, ""); l.count:SetPoint("TOPRIGHT", -11, -2); l.count:SetJustifyH("RIGHT")
  l.label = l:CreateFontString(nil, "OVERLAY"); l.label:SetFont(T.FONT, 12, ""); l.label:SetPoint("TOPLEFT", 34, -2); l.label:SetJustifyH("LEFT")
  return l
end
local function countOf(s) return s.need and s.need > 0 and (s.need > 1 or s.kind == "bag") and ((s.have or 0) .. "/" .. s.need) or "" end
DM.CountOf = countOf
-- how far a quest is, in a word or two
local function progress(q)
  if q.new then return "New", true end
  if q.complete then return "Done", true end
  local done, n = 0, #q.steps
  for _, s in ipairs(q.steps) do if s.done then done = done + 1 end end
  if q.ordered and q.now then return "Step " .. q.now.k .. " of " .. n end
  if n > 1 then return done .. " of " .. n end
  return q.now and countOf(q.now) or ""
end
DM.Progress = progress
local function layQuests(V, list)
  local card, DQ = V.card, I.DungeonQuests
  local _, h = sizeOf(V)
  local maxH = math.max(120, h - 20 - 30)
  local foldH = 4 + #list * 25
  local open = V.qsel and DQ.Get(V.qsel)
  if open then foldH = foldH + #open.steps * 18 + (open.back and 17 or 0) + 34 end
  V.cardAt = math.max(0, math.min(V.cardAt or 0, foldH > maxH and #list - 1 or 0))
  card.empty:SetText(#list == 0 and "None of your quests lead in here." or "")
  local y, nl, cut = 4, 0, false
  local nr = 0
  card.sel:Hide(); card.selEdge:Hide(); card.log:Hide(); card.qlead:Hide(); card.back:SetText(""); card.qyards:SetText("")
  for k = V.cardAt + 1, #list do
    local q = list[k]
    local on = V.qsel == q.qid
    local need = 25 + (on and #q.steps * 18 + (q.back and 17 or 0) + 34 or 0)
    if y + need > maxH and nr > 0 then cut = true; break end
    nr = nr + 1
    local r = qRow(V, nr)
    r.q = q
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y)
    local s = q.now or q.steps[#q.steps]
    r.pic:SetTexture(I.MEDIA .. DQ.KIND[s and s.kind or "kill"][1])
    r.pic:SetAlpha(q.complete and 0.5 or 1)
    local pr, good = progress(q)
    r.right:SetText(pr)
    r.right:SetTextColor(T.rgba(good and T.c.good or T.c.dim))
    r.label:SetText(q.name)
    r.label:SetTextColor(T.rgba(on and T.c.gold or q.complete and T.c.dim or T.c.text))
    r:Show()
    local top = y
    y = y + 25
    if on then
      for _, s2 in ipairs(q.steps) do
        nl = nl + 1
        local l = qLine(V, nl)
        l:ClearAllPoints(); l:SetPoint("TOPLEFT", 0, -y)
        l.tick:SetShown(s2.done and true or false)
        l.num:SetText(s2.done and "" or q.ordered and (s2.k .. ".") or "-")
        l.count:SetText(countOf(s2))
        l.label:SetText(s2.text)
        l.label:SetWidth(CARD - 48 - (countOf(s2) ~= "" and 42 or 0))
        if l.label.SetWordWrap then l.label:SetWordWrap(false) end
        local c = s2.done and { 0.5, 0.48, 0.44 } or s2.later and { 0.66, 0.62, 0.55 } or { 1, 1, 1 }
        l.label:SetTextColor(c[1], c[2], c[3], 1); l.count:SetTextColor(c[1], c[2], c[3], 1)
        l:Show()
        y = y + 18
      end
      if q.back then
        card.back:ClearAllPoints(); card.back:SetPoint("TOPLEFT", 34, -y - 2); card.back:SetText(q.back)
        y = y + 17
      end
      local now = q.now and DQ.Nearest(q.now)
      card.qyards:ClearAllPoints(); card.qyards:SetPoint("TOPLEFT", 34, -y - 8)
      card.qyards:SetText(now and yards(V, now.x, now.y) or "")
      card.qlead:ClearAllPoints(); card.qlead:SetPoint("TOPRIGHT", -10, -y - 4)
      card.qlead:SetShown(now ~= nil)
      card.qlead:SetText(DQ.Leading(q.qid) and "Stop" or "Lead me here")
      card.qlead:SetScript("OnClick", function()
        if DQ.Leading(q.qid) then DQ.Stop() elseif q.now then DQ.Lead(q.now) end
        DM.Draw()
      end)
      card.log:ClearAllPoints()
      if now then card.log:SetPoint("RIGHT", card.qlead, "LEFT", -5, 0) else card.log:SetPoint("TOPRIGHT", -10, -y - 4) end
      card.log:SetShown(not q.new)
      card.log:SetScript("OnClick", function() DG.OpenQuest(q.qid) end)
      y = y + 34
      card.sel:ClearAllPoints(); card.sel:SetPoint("TOPLEFT", 1, -top); card.sel:SetSize(CARD - 2, y - top); card.sel:Show()
      card.selEdge:ClearAllPoints(); card.selEdge:SetPoint("TOPLEFT", 1, -top); card.selEdge:SetHeight(y - top); card.selEdge:Show()
    end
  end
  for k = nr + 1, #card.rows do card.rows[k].q = nil; card.rows[k]:Hide() end
  for k = nl + 1, #card.lines do card.lines[k]:Hide() end
  local more = cut or V.cardAt > 0
  card.more:SetText(more and "Scroll for more" or "")
  card:SetHeight(30 + math.max(y, #list == 0 and 36 or 0) + (more and 18 or 6))
end
local function drawCard(V, S)
  local card = V.card
  if not card then return end
  local list = I.DungeonQuests and I.DungeonQuests.List() or {}
  local b = S and cardBoss(V)
  local any = S ~= nil and (b ~= nil or #list > 0)
  if V.uncard then V.uncard:SetShown(any and V.cardOff == true) end
  if not any or V.cardOff then card:Hide(); card.boss = nil return end
  card:Show()
  local tab = V.tab == "q" and "q" or b and "b" or "q"
  V.tabShown = tab
  card.tabs.q.label:SetText(#list > 0 and ("Quests " .. #list) or "Quests")
  for k, t in pairs(card.tabs) do
    local on = k == tab
    t.line:SetColorTexture(T.c.gold[1], T.c.gold[2], T.c.gold[3], on and 1 or 0.15)
    t.label:SetTextColor(T.rgba(on and T.c.text or T.c.dim))
  end
  card.bossSide:SetShown(tab == "b"); card.questSide:SetShown(tab == "q")
  if tab == "b" then layBoss(V, b) else card.boss = nil; layQuests(V, list) end
end
-- a boss's card; from a click on him: the map goes to him too (keep = it stays where it is)
function DM.ShowBoss(b, px, py, V, keep)
  V = V or DM.Main()
  if not (V and b) then return end
  buildCard(V)
  V.sel, V.tab, V.cardOff = b.name, "b", nil
  if not keep then
    local x, y = DG.BossSpot(b)
    if x then
      V.card:Show()
      frameOn(V, { { x = x, y = y } }, math.min(V.s or 1, 1))
      if b.x then floorOf(V, x, y) end
    elseif b.floor then
      -- (no spot known, but his floor is)
      local F = DM.FloorShown(V)
      if F and F[b.floor] then V.vz = F[b.floor].z; fit(V) end
    end
  end
  draw(V)
end
-- a quest's steps in the card, the map on them
function DM.ShowQuest(qid, V, keep)
  V = V or DM.Main()
  local DQ = I.DungeonQuests
  local q = V and DQ and DQ.Get(qid)
  if not q then return end
  buildCard(V)
  V.tab, V.qsel, V.cardOff = "q", qid, nil
  if not keep then
    V.card:Show()
    local pts = {}
    local e = DG.Estimate()
    if e and (e.r or 0) <= 60 then pts[1] = e end
    for _, s in ipairs(q.steps) do if not s.done then local p = DQ.Nearest(s); if p then pts[#pts + 1] = p end end end
    frameOn(V, pts)
    local p = q.now and DQ.Nearest(q.now)
    if p then V.vz = nil; floorOf(V, p.x, p.y) end
  end
  draw(V)
end

-- ------------------------------------------------------------------ markers on the map
-- a boss: his face (or his number), his quest's sign on his head; a rare one smaller. The next one stands out
local function sign(V, x, y, size)
  V.nSigns = V.nSigns + 1
  local b = V.signs[V.nSigns]
  if not b then
    b = buildSign(V.canvas)
    b:SetScript("OnEnter", function(self) if self.onEnter then self.onEnter(self) end end)
    b:SetScript("OnLeave", untip)
    b:SetScript("OnClick", function(self, which) if self.onClick then self.onClick(self, which) end end)
    V.signs[V.nSigns] = b
  end
  b.quest, b.onEnter, b.onClick, b.at = nil, nil, nil, { x, y }
  b:ClearAllPoints(); b:SetPoint("CENTER", V.canvas, "CENTER", x, y)
  b:Show()
  return b
end
function DM.QuestTip(owner, q, here, count, on)
  local l = { { q.name } }
  if q.new then l[#l + 1] = { "You can take this quest", 0.4, 1, 0.5 } end
  for _, s in ipairs(q.steps) do
    local c = s.done and { 0.5, 0.5, 0.5 } or s == here and { 1, 0.92, 0.5 } or { 0.82, 0.8, 0.76 }
    local n = countOf(s)
    l[#l + 1] = { (q.ordered and (s.k .. ". ") or "- ") .. s.text .. (n ~= "" and (" " .. n) or "") .. (s.done and " (done)" or ""), c[1], c[2], c[3] }
  end
  if q.back then l[#l + 1] = { q.back, 0.6, 0.75, 0.9 } end
  if here and (count or 1) > 1 then l[#l + 1] = { count .. " spots round here", 0.7, 0.85, 1 } end
  if here then l[#l + 1] = { on and "Click to stop leading here" or "Click to be led here", 0.5, 0.9, 0.5 } else l[#l + 1] = { "Click for its steps", 0.5, 0.9, 0.5 } end
  if not q.new then l[#l + 1] = { "Right-click for the quest log", 0.5, 0.9, 0.5 } end
  tip(owner, l)
end
local function signFor(V, q, s, px, py, size, p, count)
  local sel = V.tabShown == "q" and V.qsel == q.qid
  local pk = DG.Picked and DG.Picked()
  local on = pk and pk.qid == q.qid and math.sqrt((pk.x - p.x) ^ 2 + (pk.y - p.y) ^ 2) < 45
  local b = sign(V, px, py, size)
  setSign(b, s.kind, size, { n = q.ordered and s.k or nil, sel = sel or on, new = q.new, later = s.later })
  if b.SetFrameLevel and V.canvas.GetFrameLevel then b:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + (sel and 9 or 7)) end
  -- (a quest of the half you aren't doing stands back)
  if b.SetAlpha and not (sel or on) and DG.OtherHalf(p.x, p.y, p.key) then b:SetAlpha(0.35) end
  b.quest = { qid = q.qid, step = s, e = { obj = s.obj, pt = p, key = p.key } }
  claim(V, px, py, size + 4, size + 4)
  b.onEnter = function(self) DM.QuestTip(self, q, s, count, on) end
  b.onClick = function(_, which)
    untip()
    if which == "RightButton" then if not q.new then DG.OpenQuest(q.qid) end return end
    if on then I.DungeonQuests.Stop() else V.tab, V.qsel, V.cardOff = "q", q.qid, nil; I.DungeonQuests.Lead(s, p) end
    DM.Draw()
  end
  return b, sel
end
local BESIDE = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, -1 }, { 0, 1 }, { 1, -1 }, { -1, 1 } }
local function bossMarker(V, b, px, py, room)
  local dead = DG.IsDead and DG.IsDead(b.name)
  local st = V.stopOf and V.stopOf[b.name]
  local nxt = st and not dead and st == V.nextStop
  if V.mini then
    local c = b.rare and COL.rare or COL.boss
    mark(V, "b:" .. b.name, DISC, b.rare and 6 or 9, px, py, dead and 0.4 or c[1], dead and 0.4 or c[2], dead and 0.4 or c[3], dead and 0.6 or 1)
    return
  end
  local sel = V.tabShown == "b" and V.card and V.card.boss == b and V.card:IsShown()
  local size = b.rare and 18 or (nxt or sel) and 34 or 28
  -- (two at one spot: side by side, both to be seen and clicked)
  for _, o in ipairs(BESIDE) do
    local x, y, free = px + o[1] * 23, py + o[2] * 23, true
    for k = 1, V.nButtons do
      local q = V.buttons[k]
      if q.boss and q.at and math.abs(q.at[1] - x) < 16 and math.abs(q.at[2] - y) < 16 then free = false; break end
    end
    if free then px, py = x, y; break end
  end
  local btn = button(V, px, py, size, dead and { 0.28, 0.28, 0.28 } or (b.rare and { 0.35, 0.36, 0.45 } or COL.boss), "",
    sel and { 1, 0.92, 0.47 } or dead and { 0.45, 0.45, 0.45 } or nxt and { 0.25, 1, 0.54 } or (b.rare and { 0.8, 0.82, 0.9 } or { 0.72, 0.6, 0.42 }))
  local faced = setFace(btn, b, size, dead, dead and "" or st and tostring(st.n) or (not b.rare and not V.stopOf and tostring(b.order or "")) or "")
  if dead and not faced then
    btn.icon:SetTexture(CHECK)
    btn.icon:SetVertexColor(1, 1, 1, 0.9)
  end
  btn.boss = b
  -- (in the half you aren't doing: he stands back)
  local other = not dead and not sel and DG.OtherHalf(b.x, b.y, b.key, not b.rare and b.name or nil)
  if btn.SetAlpha then btn:SetAlpha(other and 0.35 or 1) end
  if not b.rare and btn.SetFrameLevel and V.canvas.GetFrameLevel then btn:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + (dead and 5 or (sel or nxt) and 7 or 6)) end
  claim(V, px, py, size + 4, size + 4)
  btn.onEnter = function(self)
    local l = { { b.name }, { kindOf(b, dead), 0.8, 0.8, 0.8 } }
    if st and not dead then l[#l + 1] = { nxt and "The next stop of your run" or ("Stop " .. st.n .. " of your run"), COL.stop[1], COL.stop[2], COL.stop[3] } end
    if other then l[#l + 1] = { "In the part you aren't doing", 0.8, 0.8, 0.8 } end
    if room then l[#l + 1] = { "Appears somewhere in " .. room, 0.8, 0.8, 0.8 } end
    if (b.spots or 1) > 1 then l[#l + 1] = { "One of " .. b.spots .. " places it can be", 0.8, 0.8, 0.8 } end
    local loot = DG.Loot and DG.Loot(b.id) or {}
    if #loot > 0 then l[#l + 1] = { "Best drop: " .. loot[1].name, 0.6, 0.8, 1 } end
    l[#l + 1] = { "Click for loot and directions", 0.5, 0.9, 0.5 }
    tip(self, l)
  end
  btn.onClick = function() untip(); DM.ShowBoss(b, px, py, V, true) end
  -- (his quest)
  local DQ = I.DungeonQuests
  if DQ and shown("quests") and not dead then
    local q, s = DQ.OnBoss(b.name, V.tabShown == "q" and V.qsel or nil)
    local bx, by = DG.BossSpot(b)
    if q and bx then signFor(V, q, s, px - size * 0.42, py + size * 0.42, 19, { x = bx, y = by, key = b.key }, 1) end
  end
  return dead, sel or nxt
end
-- the spots of a step lying close together: one sign (Stratholme's 15 souls were 60 dots), the biggest first
local clusterOf = setmetatable({}, { __mode = "k" })
local function clusters(spots)
  local had = clusterOf[spots]
  if had then return had end
  local out = {}
  for _, p in ipairs(spots) do
    local hit
    for _, c in ipairs(out) do if math.sqrt((c.p.x - p.x) ^ 2 + (c.p.y - p.y) ^ 2) < 45 then hit = c; break end end
    if hit then hit.n = hit.n + 1 else out[#out + 1] = { p = p, n = 1, k = #out } end
  end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.k < b.k end)
  clusterOf[spots] = out
  return out
end
-- the shaded ground of the quest picked: where its enemies / things are
local function shade(V, px, py, size)
  V.nShade = V.nShade + 1
  local t = V.shades[V.nShade]
  if not t then t = V.canvas:CreateTexture(nil, "ARTWORK", nil, -1); t:SetTexture(DISC); t:SetVertexColor(0.94, 0.71, 0.27, 0.22); V.shades[V.nShade] = t end
  t:SetSize(size, size)
  t:ClearAllPoints(); t:SetPoint("CENTER", V.canvas, "CENTER", px, py)
  t:Show()
end
local function drawQuests(V, list)
  for _, q in ipairs(list) do
    local sel = V.tabShown == "q" and V.qsel == q.qid
    for _, s in ipairs(q.steps) do
      if not s.done then
        local cl = clusters(s.spots)
        for k = 1, math.min(#cl, V.mini and 12 or sel and 10 or 3) do
          local c = cl[k]
          local px, py = toPx(V, c.p.x, c.p.y)
          -- (what calls a boss is where he comes: beside his head)
          if s.what == "call" and not V.mini then px, py = px + 27, py - 12 end
          -- (two lines of one quest at one place - guards and footmen together - share a sign)
          local same = false
          for j = 1, V.mini and 0 or V.nSigns do
            local o = V.signs[j]
            if o.quest and o.quest.qid == q.qid and o.quest.step.what ~= "call" and s.what ~= "call" and o.at and math.abs(o.at[1] - px) < 26 and math.abs(o.at[2] - py) < 26 then same = true; break end
          end
          if V.nq < 60 and not same and inView(V, px, py, 0) then
            V.nq = V.nq + 1
            if V.mini then
              local pk = DG.Picked and DG.Picked()
              mark(V, "q:" .. V.nq, DISC, pk and pk.qid == q.qid and 7 or 5, px, py, COL.quest[1], COL.quest[2], COL.quest[3], s.later and 0.5 or 0.9)
            else
              signFor(V, q, s, px, py, sel and 28 or 24, c.p, c.n)
              if sel and k == 1 then
                local n = countOf(s)
                table.insert(V.first, 1, { s.text .. (n ~= "" and (" " .. n) or ""), px, py, 18, { size = 12, c = { 1, 0.86, 0.5 }, pa = 0.85 } })
              end
            end
          end
        end
        if sel and not s.later and not V.mini and (s.kind == "kill" or s.kind == "bag") and #s.spots > 1 then
          local d = math.max(10, 28 / scaleOf(V))
          for k, p in ipairs(s.spots) do
            if k > 120 or V.nShade >= 200 then break end
            local px, py = toPx(V, p.x, p.y)
            if inView(V, px, py, d / 2) then shade(V, px, py, d) end
          end
        end
      end
    end
  end
end
-- a stair / ramp between floors: an arrow up or down from the floor shown
local function stairMarker(V, c, px, py, vz)
  local up, down = c.hi > vz + 5, c.lo < vz - 5
  if not (up or down) then return end
  if V.mini then
    mark(V, "t:" .. V.nt, ARROW_TEX, 12, px, py, COL.stairs[1], COL.stairs[2], COL.stairs[3], 1, up and math.pi or 0)
    return
  end
  local btn = button(V, px, py, 17, COL.stairs, "")
  btn.icon:SetTexture(ARROW_TEX)
  btn.icon:SetVertexColor(COL.stairs[1], COL.stairs[2], COL.stairs[3], 1)
  if btn.icon.SetRotation then btn.icon:SetRotation(up and math.pi or 0) end
  btn.stair = c
  local goes = up and c.hi or c.lo
  btn.onEnter = function(self)
    tip(self, { { up and down and "Stairs up and down" or c.to and ((up and "Up to " or "Down to ") .. c.to) or (up and "Stairs up" or "Stairs down") }, { "Click to see that floor", 0.5, 0.9, 0.5 } })
  end
  btn.onClick = function() untip(); V.vz = goes; DM.Draw() end
end

-- ------------------------------------------------------------------ the run's stops (DG.SetStops), numbered
-- which stop each boss is (his marker carries the number); nil without a run, or with its numbers hidden
local function stopsFor(V)
  V.stopOf, V.nextStop, V.stopList, V.run = nil, nil, nil, nil
  local list = DG.Stops and DG.Stops()
  if not list then return end
  -- (V.run: the bosses' places in it, for the run on top; the rest is what's drawn on the map)
  V.run = {}
  local run = V.run
  local all = {}
  for _, b in ipairs(DG.Bosses and DG.Bosses() or {}) do all[#all + 1] = b end
  for _, b in ipairs(DG.Rares and DG.Rares() or {}) do all[#all + 1] = b end
  for _, s in ipairs(list) do
    if s.kind == "boss" then
      for _, b in ipairs(all) do
        if not run[b.name] and ((s.key and (s.key == b.key or (b.id and s.key == "c" .. b.id))) or (not s.key and s.title == b.name)) then run[b.name] = s; break end
      end
    end
  end
  -- (a next step without a spot isn't in the list: then none of these is the next one)
  if shown("stops") then V.stopOf, V.nextStop, V.stopList = run, list[1].n == 1 and list[1] or nil, list end
end
local KIND = { boss = "Boss", event = "Something to do here", quest = "Quest objective", turnin = "Hand in a quest", accept = "Pick up a quest", leave = "The way out" }
-- the others (and a boss with no marker of his own): a badge each; those on one spot share one
local function drawStops(V, hasMarker)
  local groups = {}
  for _, s in ipairs(V.stopList or {}) do
    -- (a quest's spot has its own sign there already)
    local signed = false
    -- (never the next one)
    if s ~= V.nextStop and (s.kind == "quest" or s.kind == "turnin" or s.kind == "accept") then
      for k = 1, V.nSigns do
        local q = V.signs[k].quest
        if q and (q.e.pt.x - s.x) ^ 2 + (q.e.pt.y - s.y) ^ 2 < 900 then signed = true; break end
      end
    end
    if not hasMarker[s] and not signed then
      local px, py = toPx(V, s.x, s.y)
      if inView(V, px, py, 0) then
        local g
        for _, o in ipairs(groups) do if math.abs(o.px - px) < 13 and math.abs(o.py - py) < 13 then g = o; break end end
        if g then g[#g + 1] = s else groups[#groups + 1] = { s, px = px, py = py } end
      end
    end
  end
  for _, g in ipairs(groups) do
    local s = g[1]
    local nxt = s == V.nextStop
    local size = nxt and 21 or 17
    -- (beside a marker that's already there - the quest's own "!", a door - not over it)
    local x, y = g.px, g.py
    for _, o in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
      local tx, ty = g.px + o[1] * 19, g.py + o[2] * 19
      if not hits(V, tx - size / 2, tx + size / 2, ty - size / 2, ty + size / 2) then x, y = tx, ty; break end
    end
    local picked = DG.Picked and DG.Picked()
    local on = picked and picked.kind == "stop" and math.abs(picked.x - s.x) < 3 and math.abs(picked.y - s.y) < 3
    local btn = button(V, x, y, size, nxt and COL.stop or { 0.16, 0.12, 0.07 }, tostring(s.n) .. (#g > 1 and "+" or ""), (nxt or on) and { 1, 1, 1 } or COL.stop)
    if not nxt then btn.sign:SetTextColor(COL.stop[1], COL.stop[2], COL.stop[3], 1) end
    if btn.SetFrameLevel and V.canvas.GetFrameLevel then btn:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 6) end
    btn.stop = s
    claim(V, x, y, size + 4, size + 4)
    btn.onEnter = function(self)
      local l = { { nxt and "The next stop of your run" or "Your run" } }
      for k, q in ipairs(g) do
        if k > 8 then l[#l + 1] = { "and " .. (#g - 8) .. " more", 0.8, 0.8, 0.8 }; break end
        l[#l + 1] = { q.n .. ". " .. (q.title or KIND[q.kind] or "Stop"), 1, 0.92, 0.7 }
      end
      l[#l + 1] = { on and "Click to go back to the run's order" or "Click to be led here", 0.5, 0.9, 0.5 }
      tip(self, l)
    end
    btn.onClick = function()
      untip()
      if on then DG.Pick(nil) else DG.Pick({ kind = "stop", stop = s.kind, key = s.key, x = s.x, y = s.y, title = s.title or KIND[s.kind] or "Next stop" }) end
      DM.Draw()
    end
    if nxt and s.title then table.insert(V.first, 1, { s.title, x, y, size / 2 + 3, { size = 13, c = { 1, 0.9, 0.6 }, pa = 0.8 } }) end
  end
end

-- ------------------------------------------------------------------ the run on top: every boss in his order, grouped by the area he's in
local AREA = {}                                -- [boss] = the area's name, or false
local function areaOf(S, b)
  if AREA[b] == nil then
    local bx, by = DG.BossSpot(b)
    local g = bx and DM.RoomOf(S.inst, bx, by)
    local R = DG.Rooms(S.inst)
    local n = g and g.name and g.name ~= S.name and R and R.byName[g.name]
    AREA[b] = n and n.useful and (g.name:gsub("^The ", "")) or b.part or false
    -- (about in a part too wide to place you by its name: still where he is. No room of a name, no spot known: "", he isn't put into his neighbour's part)
    if not AREA[b] and type(b.about) == "string" then AREA[b] = b.about end
    if not AREA[b] then AREA[b] = "" end
  end
  return AREA[b]
end
DM.AreaOf = areaOf
local function buildStrip(V)
  local p = CreateFrame("Frame", nil, V.frame)
  V.strip = p
  if p.SetFrameLevel then p:SetFrameLevel((V.frame:GetFrameLevel() or 1) + 30) end
  p:EnableMouse(true)
  local bg = p:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.03, 0.022, 0.016, 1)
  local e = p:CreateTexture(nil, "BORDER"); e:SetPoint("BOTTOMLEFT"); e:SetPoint("BOTTOMRIGHT"); e:SetHeight(1); e:SetColorTexture(0.42, 0.29, 0.18, 1)
  p.boxes, p.heads, p.links = {}, {}, {}
  p.you = p:CreateTexture(nil, "OVERLAY"); p.you:SetTexture(DISC); p.you:SetVertexColor(COL.route[1], COL.route[2], COL.route[3], 1); p.you:SetSize(12, 12)
  p.youRim = p:CreateTexture(nil, "ARTWORK", nil, 3); p.youRim:SetTexture(DISC); p.youRim:SetVertexColor(0.02, 0.1, 0.05, 1); p.youRim:SetSize(17, 17)
  p.youRim:SetPoint("CENTER", p.you, "CENTER")
  return p
end
local function stripHead(V, k)
  local p = V.strip
  local h = p.heads[k]
  if h then return h end
  h = CreateFrame("Button", nil, p)
  p.heads[k] = h
  if h.SetFrameLevel then h:SetFrameLevel((p:GetFrameLevel() or 1) + 2) end
  h.rim = h:CreateTexture(nil, "BACKGROUND"); h.rim:SetTexture(DISC)
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetTexture(DISC)
  h.face = h:CreateTexture(nil, "ARTWORK", nil, 1)
  h.sign = h:CreateFontString(nil, "OVERLAY")
  h.tick = h:CreateTexture(nil, "OVERLAY"); h.tick:SetTexture(CHECK)
  h.pic = h:CreateTexture(nil, "OVERLAY", nil, 2)
  h.name = h:CreateFontString(nil, "OVERLAY")
  for _, t in ipairs({ h.icon, h.face }) do t:SetPoint("CENTER", h.rim, "CENTER") end
  h.sign:SetPoint("CENTER", h.rim, "CENTER")
  h.tick:SetPoint("CENTER", h.rim, "BOTTOMRIGHT", -4, 4)
  h.pic:SetPoint("CENTER", h.rim, "TOPLEFT", 2, -2)
  if h.RegisterForClicks then h:RegisterForClicks("LeftButtonUp") end
  h:SetScript("OnEnter", function(self)
    local b = self.boss
    if not b then return end
    local dead = DG.IsDead(b.name)
    local x, _, room = DG.BossSpot(b)
    local st = V.run and V.run[b.name]
    tip(self, { { b.name }, { kindOf(b, dead), 0.8, 0.8, 0.8 }, st and not dead and { "Stop " .. st.n .. " of your run", COL.stop[1], COL.stop[2], COL.stop[3] } or AREA[b] and { AREA[b], 0.8, 0.8, 0.8 } or { "Boss " .. tostring(b.order or ""), 0.8, 0.8, 0.8 },
      room and { "Appears somewhere in " .. room, 0.8, 0.8, 0.8 } or (not x and { b.hint or "Appears during the run", 0.8, 0.8, 0.8 }) or { "Click to see where, and his loot", 0.5, 0.9, 0.5 } })
  end)
  h:SetScript("OnLeave", untip)
  h:SetScript("OnClick", function(self) local b = self.boss; if b then untip(); DM.ShowBoss(b, 0, 0, V) end end)
  return h
end
-- its height for a map that wide with that many bosses
-- (only as high as it has to be: no line for the areas where the dungeon has none, the names in one row where they fit next to each other;
-- widths: each name's, in order)
local function stripSize(w, n, widths, titled)
  if n == 0 then return 0 end
  local step = math.min(104, (w - 24) / n)
  local head = math.max(16, math.min(30, math.floor(step * 0.66)))
  local rows = step >= 33 and 1 or 0
  if rows == 1 then
    for i = 1, n - 1 do if ((widths[i] or 0) + (widths[i + 1] or 0)) / 2 + 6 > step then rows = 2 break end end
  end
  local top = titled and 20 or 5
  return top + head + 2 + rows * 13 + 5, step, head, rows, top
end
DM.StripSize = stripSize
local function drawStrip(V, S)
  local p = V.strip
  if not p then return end
  local list, dead, nxt = {}, 0, nil
  if S then list, dead, nxt = runOrder(V) end
  local n = #list
  local fw = V.frame.GetWidth and V.frame:GetWidth() or 0
  if type(fw) ~= "number" or fw < 200 then fw = V.w end
  local widths, titled = {}, false
  local probe = p.probe
  if not probe then probe = T.Text(p, 11, T.c.text); probe:SetPoint("TOPLEFT"); probe:SetAlpha(0); p.probe = probe; p.widths = {} end
  for i, b in ipairs(list) do
    local t = short(b.name)
    if not p.widths[t] then
      probe:SetText(t)
      local tw = probe.GetStringWidth and probe:GetStringWidth()
      if type(tw) == "number" and tw > 0 then p.widths[t] = tw end
      probe:SetText("")
    end
    widths[i] = p.widths[t] or #t * 6
    if (areaOf(S, b) or "") ~= "" then titled = true end
  end
  local H, step, head, rows, topY = stripSize(fw, n, widths, titled)
  local names = (rows or 0) > 0
  if V.stripH ~= H then V.stripH = H; DM.Layout(V) end
  p:SetShown(n > 0)
  if n == 0 then return end
  local x0 = 12 + step / 2 + math.max(0, (fw - 24 - n * step) / 2)
  -- the areas: those next to each other of one name are one; too narrow for a name of its own, it joins the next
  local groups = {}
  for k, b in ipairs(list) do
    local a = areaOf(S, b) or nil
    local g = groups[#groups]
    if g and (g.area == a or not a) then g.n = g.n + 1
    elseif g and not g.area then g.area, g.title, g.n = a, a, g.n + 1
    else groups[#groups + 1] = { from = k, n = 1, area = a, title = a or "" } end
  end
  local k = 1
  while k < #groups do
    local g, o = groups[k], groups[k + 1]
    -- (two too narrow for their names share a box; a wide one stays by itself, its name is true for all in it)
    if g.n * step < 72 and o.n * step < 72 and g.title ~= "" and o.title ~= "" then
      if o.title ~= "" and not (", " .. g.title .. ","):find(", " .. o.title .. ",", 1, true) then g.title = g.title ~= "" and (g.title .. ", " .. o.title) or o.title; g.mixed = true end
      g.n = g.n + o.n
      table.remove(groups, k + 1)
    else k = k + 1 end
  end
  local function fitTitle(fs, g, w)
    fs:SetWidth(0)
    fs:SetText(g.title)
    local tw = fs.GetStringWidth and fs:GetStringWidth() or 0
    -- (two areas in it and no room for both names: none, rather than one that's wrong for half of them)
    if type(tw) == "number" and tw > w and (g.mixed or w < 50) then fs:SetText("") end
  end
  for i, g in ipairs(groups) do
    local b = p.boxes[i]
    if not b then
      b = { bg = p:CreateTexture(nil, "BORDER"), fs = T.Text(p, 11, T.c.dim) }
      b.fs:SetJustifyH("CENTER"); if b.fs.SetWordWrap then b.fs:SetWordWrap(false) end
      p.boxes[i] = b
    end
    local bx, bw = x0 + (g.from - 1.5) * step + 2, g.n * step - 4
    b.bg:ClearAllPoints(); b.bg:SetPoint("TOPLEFT", bx - 2, -6); b.bg:SetSize(1, H - 13); b.bg:SetColorTexture(0.42, 0.29, 0.18, 0.8)
    b.bg:SetShown(titled and i > 1)              -- (a thin line between two areas, no box behind them: user 2026-12-23 "the back drop color is cut off and looks rough")
    b.fs:ClearAllPoints(); b.fs:SetPoint("TOPLEFT", bx + 2, -4); fitTitle(b.fs, g, bw - 4); b.fs:SetWidth(math.max(1, bw - 4)); b.fs:Show()
  end
  for i = #groups + 1, #p.boxes do p.boxes[i].bg:Hide(); p.boxes[i].fs:Hide() end
  local cy = -(topY + head / 2)
  local DQ = I.DungeonQuests
  local cur = V.tabShown == "b" and V.card and V.card:IsShown() and V.card.boss
  for i, b in ipairs(list) do
    local h = stripHead(V, i)
    local d = DG.IsDead(b.name)
    h.boss = b
    h:ClearAllPoints(); h:SetPoint("TOP", p, "TOPLEFT", x0 + (i - 1) * step, -topY); h:SetSize(math.max(1, step - 2), H - topY - 2)
    h.rim:ClearAllPoints(); h.rim:SetPoint("CENTER", p, "TOPLEFT", x0 + (i - 1) * step, cy); h.rim:SetSize(head, head)
    local inner = head - (cur == b and 5 or 3)
    h.icon:SetSize(inner, inner); h.face:SetSize(inner, inner)
    local sz = head .. ":" .. rows .. ":" .. (step >= 50 and 1 or 0)
    if h.size ~= sz then
      h.size = sz
      h.sign:SetFont(T.FONT, math.max(8, math.floor(head * 0.45)), "OUTLINE")
      h.name:SetFont(T.FONT, rows == 1 and 11 or step >= 50 and 11 or 10, "")
    end
    local faced = setFace(h, b, head, d, tostring(V.run and V.run[b.name] and V.run[b.name].n or b.order or i))
    if not faced then
      if d then h.icon:SetVertexColor(0.24, 0.23, 0.22, 1); h.tick:Show(); h.tick:SetSize(head * 0.55, head * 0.55); h.sign:SetText("")
      else h.icon:SetVertexColor(COL.boss[1], COL.boss[2], COL.boss[3], 1) end
    end
    local off = not d and (V.run and not V.run[b.name] or DG.OtherHalf(nil, nil, nil, b.name))
    h:SetAlpha(off and 0.5 or 1)
    local c = cur == b and { 1, 0.92, 0.47 } or d and { 0.35, 0.32, 0.28 } or (V.run and nxt == b) and { 0.94, 0.71, 0.27 } or { 0.72, 0.6, 0.42 }
    h.rim:SetVertexColor(c[1], c[2], c[3], 1)
    local q, s
    if DQ and shown("quests") and not d then q, s = DQ.OnBoss(b.name) end
    h.pic:SetShown(q ~= nil)
    if q then local z = math.max(10, math.floor(head * 0.42)); h.pic:SetTexture(I.MEDIA .. DQ.KIND[s.kind][1]); h.pic:SetSize(z, z) end
    h.name:SetShown(names)
    if names then
      h.name:ClearAllPoints(); h.name:SetPoint("TOP", p, "TOPLEFT", x0 + (i - 1) * step, -(topY + head + 2) - (rows == 2 and i % 2 == 0 and 13 or 0))
      h.name:SetText(short(b.name))
      local tc = cur == b and T.c.gold or d and { 0.55, 0.52, 0.47 } or T.c.text
      h.name:SetTextColor(tc[1], tc[2], tc[3], 1)
    end
    h:Show()
    -- the line to him
    local l = p.links[i]
    if i > 1 then
      if not l then l = p:CreateTexture(nil, "ARTWORK"); p.links[i] = l end
      l:ClearAllPoints(); l:SetPoint("CENTER", p, "TOPLEFT", x0 + (i - 1.5) * step, cy); l:SetSize(math.max(1, step - head + 2), 3)
      if i <= dead then l:SetColorTexture(0.72, 0.6, 0.42, 1) elseif i == dead + 1 then l:SetColorTexture(COL.route[1], COL.route[2], COL.route[3], 1) else l:SetColorTexture(0.35, 0.32, 0.28, 1) end
      l:Show()
    end
  end
  for i = n + 1, #p.heads do p.heads[i].boss = nil; p.heads[i]:Hide(); if p.links[i] then p.links[i]:Hide() end end
  -- you: between the last one defeated and the next
  p.you:ClearAllPoints(); p.you:SetPoint("CENTER", p, "TOPLEFT", math.max(8, x0 + (dead - 0.5) * step), cy)
  p.you:SetShown(dead < n); p.youRim:SetShown(dead < n)
end

-- ------------------------------------------------------------------ the legend: what every sign means, there whenever you want it
-- (user 2026-12-23: "make sure that legend is available for users so they can refer it for understanding if needed"; 2026-12-22: "Maps need a
-- legend on the side that you can click to toggle things on and off")
local LW, LH = 560, 372
local function buildSide(V)
  if V.side then return V.side end
  local p = CreateFrame("Frame", nil, V.frame)
  V.side = p
  p:SetSize(LW, LH)
  if p.SetFrameLevel then p:SetFrameLevel((V.frame:GetFrameLevel() or 1) + 58) end
  T.Panel(p, true)
  local solid = p:CreateTexture(nil, "BACKGROUND", nil, 1); solid:SetPoint("TOPLEFT", 4, -4); solid:SetPoint("BOTTOMRIGHT", -4, 4); solid:SetColorTexture(T.c.bg[1], T.c.bg[2], T.c.bg[3], 1)
  p:EnableMouse(true)
  p.head = T.Text(p, 15, T.c.gold); p.head:SetPoint("TOPLEFT", 14, -11); p.head:SetText("What the signs mean")
  p.fold = CreateFrame("Button", nil, p); p.fold:SetSize(24, 24); p.fold:SetPoint("TOPRIGHT", -6, -6)
  p.fold.icon = p.fold:CreateTexture(nil, "ARTWORK"); p.fold.icon:SetSize(12, 12); p.fold.icon:SetPoint("CENTER"); p.fold.icon:SetTexture(I.MEDIA .. "i_close")
  p.fold.icon:SetVertexColor(T.rgba(T.c.dim))
  p.fold:SetScript("OnClick", function() DM.Legend(V, false) end)
  local function head(x, y, t) local h = T.Text(p, 13, T.c.gold); h:SetPoint("TOPLEFT", x, -y); h:SetText(t) end
  local DQ = I.DungeonQuests
  -- your quests, by type
  head(14, 38, "Your quests")
  p.kinds = {}
  for k, kind in ipairs(DQ.KINDS) do
    local K = DQ.KIND[kind]
    local y = 58 + (k - 1) * 22
    local s = buildSign(p); s:EnableMouse(false)
    setSign(s, kind, 19, { new = kind == "take" }); s:SetPoint("CENTER", p, "TOPLEFT", 25, -y - 8)
    local a = T.Text(p, 12, T.c.text); a:SetPoint("TOPLEFT", 42, -y - 2); a:SetText(K[2])
    local b = T.Text(p, 11, T.c.dim); b:SetPoint("TOPLEFT", 118, -y - 3); b:SetText(K[3])
    p.kinds[kind] = s
  end
  -- their steps
  head(14, 242, "Their steps")
  local STEPS = {
    { "use", { n = 1 }, "Do this one now", "The number is its place in the quest" },
    { "give", { n = 2, later = true }, "Later", "Faded until the step before is done" },
    { "kill", { sel = true }, "The quest you picked", "Its steps light up" },
  }
  for k, e in ipairs(STEPS) do
    local y = 262 + (k - 1) * 23
    local s = buildSign(p); s:EnableMouse(false)
    setSign(s, e[1], 19, e[2]); s:SetPoint("CENTER", p, "TOPLEFT", 25, -y - 8)
    local a = T.Text(p, 12, T.c.text); a:SetPoint("TOPLEFT", 42, -y - 2); a:SetText(e[3])
    local b = T.Text(p, 11, T.c.dim); b:SetPoint("LEFT", a, "RIGHT", 8, 0); b:SetText(e[4])
  end
  local area = p:CreateTexture(nil, "ARTWORK"); area:SetTexture(DISC); area:SetVertexColor(0.94, 0.71, 0.27, 0.45); area:SetSize(19, 19); area:SetPoint("CENTER", p, "TOPLEFT", 25, -339)
  local aa = T.Text(p, 12, T.c.text); aa:SetPoint("TOPLEFT", 42, -333); aa:SetText("Shaded ground")
  local ab = T.Text(p, 11, T.c.dim); ab:SetPoint("LEFT", aa, "RIGHT", 8, 0); ab:SetText("Where to find them, once picked")
  -- everything else on the map: click a line to hide it
  local X = 326
  local rule = p:CreateTexture(nil, "ARTWORK"); rule:SetPoint("TOPLEFT", X - 12, -38); rule:SetSize(1, LH - 52); rule:SetColorTexture(0.42, 0.29, 0.18, 1)
  head(X, 38, "On the map")
  p.rows = {}
  for k, L in ipairs(LEGEND) do
    local r = CreateFrame("Button", nil, p)
    p.rows[L.key] = r
    r:SetSize(LW - X - 6, 22)
    r:SetPoint("TOPLEFT", X - 4, -56 - (k - 1) * 22)
    r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 0.85, 0.5, 0.12); r.hl:Hide()
    if L.tex then
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(13, 13); r.icon:SetPoint("CENTER", r, "LEFT", 14, 0)
      r.icon:SetTexture(L.tex)
      if L.up and r.icon.SetRotation then r.icon:SetRotation(math.pi) end
      r.icon:SetVertexColor(L.c[1], L.c[2], L.c[3], 1)
    else
      r.icon = r:CreateFontString(nil, "ARTWORK"); r.icon:SetFont(T.FONT, 11, "OUTLINE"); r.icon:SetPoint("CENTER", r, "LEFT", 14, 0)
      r.icon:SetText(L.text); r.icon:SetTextColor(L.c[1], L.c[2], L.c[3], 1)
    end
    r.label = T.Text(r, 12, T.c.text); r.label:SetPoint("LEFT", 28, 0); r.label:SetText(L.label)
    r.state = T.Text(r, 11, T.c.dim); r.state:SetPoint("RIGHT", -8, 0); r.state:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function() DM.Toggle(L.key) end)
    r:SetScript("OnEnter", function(self) self.hl:Show(); tip(self, { { L.label }, { L.what, 0.85, 0.82, 0.76 }, { shown(L.key) and "Click to hide" or "Click to show", 0.5, 0.9, 0.5 } }) end)
    r:SetScript("OnLeave", function(self) self.hl:Hide(); untip() end)
  end
  p.hint = T.Text(p, 11, T.c.dim); p.hint:SetPoint("BOTTOMLEFT", X, 14); p.hint:SetText("Click a line to hide it or show it again.")
  p:Hide()
  return p
end
function DM.Legend(V, on)
  V = V or DM.Main()
  if not V then return end
  buildSide(V)
  if on == nil then on = not V.side:IsShown() end
  V.side:SetShown(on and true or false)
  draw(V)
end
local function drawSide(V, S, n)
  local p = V.side
  if not (p and p:IsShown()) then return end
  -- (all of it on a small map too)
  local w, h = sizeOf(V)
  p:SetScale(math.max(0.5, math.min(1.15, (w - 12) / LW, (h - 8) / LH)))
  p:ClearAllPoints(); p:SetPoint("CENTER", V.canvas, "CENTER", 0, 0)
  for _, L in ipairs(LEGEND) do
    local r = p.rows[L.key]
    local on = shown(L.key)
    if L.key == "stops" then r:SetShown(V.run ~= nil) end
    r:SetAlpha(on and 1 or 0.42)
    r.state:SetText(on and (n[L.key] and n[L.key] > 0 and tostring(n[L.key]) or "") or "hidden")
  end
end
-- where the run on top, the map and the bar below sit
local TOP, BAR = 30, 34
-- how big everything on the world map's dungeon map is: laid out for a map about 1000 by 600, and as much smaller or bigger as the real
-- one is (user 2026-12-23: "all the elements should scale based on the size of the map and resolution the user is running so it all fits
-- neatly"). w, h: the map's size on the screen in its own units; px: screen pixels in one of those. The smallest writing (11) stays
-- readable, unless the buttons along the bottom wouldn't fit side by side any more.
function DM.ScaleFor(w, h, px)
  local k = math.min(w / 1000, h / 600)
  k = math.max(k, 0.95 / math.max(0.4, px or 1))
  return math.max(0.35, math.min(1.35, k, w / 750))
end
function DM.Layout(V)
  if not V.strip then return end
  V.strip:ClearAllPoints()
  V.strip:SetPoint("TOPLEFT", V.frame, "TOPLEFT", 0, -(V.topH or 0)); V.strip:SetPoint("TOPRIGHT", V.frame, "TOPRIGHT", 0, -(V.topH or 0))
  V.strip:SetHeight(math.max(1, V.stripH or 1))
  V.canvas:ClearAllPoints()
  V.canvas:SetPoint("TOPLEFT", V.frame, "TOPLEFT", 0, -(V.topH or 0) - (V.stripH or 0))
  V.canvas:SetPoint("BOTTOMRIGHT", V.frame, "BOTTOMRIGHT", 0, V.botH or 0)
end

DM.CardWidth = cardWidth
DM.StopsFor = stopsFor
-- the run so far: how many are down; time, gold and XP where Questicus keeps them
function DM.RunText(V)
  local list, dead = runOrder(V)
  local out = {}
  local ok = pcall(function()
    local R = _G.Questicus and _G.Questicus.Runs
    local run = R and R.Current and R:Current()
    if not (run and run.start) or not R.Clock or not R.Money then return end
    out[1] = R.Clock(run.done or ((run.ended or (GetServerTime or time)()) - run.start))
    out[2] = R.Money(run.money or 0)
    if (run.xp or 0) > 0 then out[3] = "|cffc79bff" .. (BreakUpLargeNumbers and BreakUpLargeNumbers(run.xp) or tostring(run.xp)) .. " XP|r" end
  end)
  if not ok then out = {} end
  if #list > 0 then out[#out + 1] = dead .. " of " .. #list .. " defeated" end
  return table.concat(out, "   ")
end

-- ------------------------------------------------------------------ drawing a view
function draw(V)
  if not (V and V.frame and V.frame:IsShown()) or (V.win and not V.win:IsShown()) then return end
  local S = DG.State()
  if V.host then DM.Fitting(V) end
  V.w, V.h = sizeOf(V)
  V.nLines, V.nPics, V.nButtons, V.nLabels, V.nq, V.nt, V.nSigns, V.nShade = 0, 0, 0, 0, 0, 0, 0, 0
  V.rects, V.first, V.later, V.areas = {}, {}, {}, {}
  if V.youPin then V.youPin.on = nil end
  V.youAt = nil
  for _, m in pairs(V.marks) do m.used = nil end
  local foot, empty
  local n = {}
  local function cardClaim()
    -- (no name behind the card)
    if cardWidth(V) > 0 then
      local ch = V.card.GetHeight and V.card:GetHeight() or 0
      if type(ch) == "number" and ch > 0 then claim(V, V.w / 2 - 10 - CARD / 2, V.h / 2 - 10 - ch / 2, CARD, ch) end
    end
  end
  if S then stopsFor(V) end
  if not V.mini then
    -- (the run on top sets the map's height, the card its free width)
    drawStrip(V, S)
    drawCard(V, S)
    V.w, V.h = sizeOf(V)
    cardClaim()
  end
  if S then
    local plainMini = V.mini and not V.full
    local e = DG.Estimate()
    local t = DG.Target()
    -- (on you as you're found; not known yet: the whole dungeon)
    if V.mini then
      if e then V.cx, V.cy = e.x, e.y end
      -- (the minimap's own zoom: yards across it, indoors or out, over its width)
      local okZ, z = pcall(Minimap.GetZoom, Minimap)
      z = okZ and tonumber(z) or 0
      local okI, indoors = pcall(IsIndoors)
      local out = okI and indoors == false
      V.yards = (I.Ping and 2 * I.Ping.Radius() or (out and MINI_YARDS_OUT or MINI_YARDS)[z] or 180) / math.max(50, V.w)
      -- (the picture over it, not followed: all of the way in the circle, as you walk off from where it began)
      local way = V.full and DG.Route()
      if way and #way > 1 then
        local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
        for _, p in ipairs(way) do x0, x1, y0, y1 = math.min(x0, p.x), math.max(x1, p.x), math.min(y0, p.y), math.max(y1, p.y) end
        V.cx, V.cy = (x0 + x1) / 2, (y0 + y1) / 2
        local far = 25
        for _, p in ipairs(way) do far = math.max(far, math.sqrt((p.x - V.cx) ^ 2 + (p.y - V.cy) ^ 2)) end
        V.yards = 2 * far * 1.15 / math.max(50, V.w)
      end
    elseif V.follow and e then
      V.cx, V.cy = e.x, e.y - cardWidth(V) / 2 * scaleOf(V)
      V.fitted = nil
    elseif V.follow and V.fitted ~= S.inst .. ":" .. math.floor(V.w) .. ":" .. cardWidth(V) then
      -- (again when the world map's size changes)
      if fit(V) then V.follow, V.fitted = true, S.inst .. ":" .. math.floor(V.w) .. ":" .. cardWidth(V) elseif t then V.cx, V.cy = t.pt.x, t.pt.y end
    end
    -- the floor shown: yours, unless you looked at another
    -- (another dungeon: a floor picked in the last one says nothing here)
    if V.inst ~= S.inst then if V.inst then V.vz = nil end V.inst, V.myFloor = S.inst, nil end
    local F, _, myFloor = DM.FloorShown(V)
    -- (you went to another floor: the map goes with you)
    if F and V.myFloor ~= myFloor then
      if V.myFloor and myFloor then V.vz, V.fitted = nil, nil end
      V.myFloor = myFloor
      -- (following you, and your spot is known: on you; else all of that floor)
      if not V.mini and not (V.follow and e) then local was = V.follow; fit(V); V.follow = was end
    end
    local _, floorZ = DG.FloorNow()
    local myZ = floorZ
    local vz = V.vz or myZ
    local hasRooms = drawRooms(V, S, vz)
    local levels = DG.Levels and DG.Levels(S.inst) or {}
    -- (no pictures of this place: the walking map's edges)
    local edges = not hasRooms and not V.mini and DG.Edges and DG.Edges(S.inst) or nil
    if edges and edges.grid then
      if V.follow and not e and edges.mid and not t then V.cx, V.cy = edges.mid.x, edges.mid.y end
      local x0, y0 = toWorld(V, 0, 0)
      local half = (math.max(V.w, V.h) / 2 + 30) * scaleOf(V)
      for gx = math.floor((x0 - half) / CELL), math.floor((x0 + half) / CELL) do
        for gy = math.floor((y0 - half) / CELL), math.floor((y0 + half) / CELL) do
          for _, k in ipairs(edges.grid[gx * 100000 + gy] or {}) do
            if V.nLines >= MAX_LINES then break end
            local ed = edges[k]
            local x1, y1 = toPx(V, ed[1], ed[2])
            local x2, y2 = toPx(V, ed[4], ed[5])
            if inView(V, x1, y1) and inView(V, x2, y2) then
              local same = not vz or math.abs((ed[3] + ed[6]) / 2 - vz) < 6
              if same then line(V, 0.85, 0.72, 0.5, 0.9, 1.5, x1, y1, x2, y2)
              else line(V, 0.55, 0.55, 0.6, 0.18, 1, x1, y1, x2, y2) end
            end
          end
        end
      end
    elseif not hasRooms and not V.mini then
      empty = "There's no map for this dungeon yet.\nThe game keeps its map files locked for now."
    end
    -- the way to the picked quest's next step, gold (not when that's where you're led)
    local DQ = I.DungeonQuests
    local quests = DQ and DQ.List() or {}
    local sq = V.tabShown == "q" and V.qsel and DQ and DQ.Get(V.qsel) or nil
    if sq and shown("route") and shown("quests") and not V.mini and not DQ.Leading(sq.qid) then
      local p = sq.now and DQ.Nearest(sq.now)
      local w = p and wayTo(V, p.x, p.y)
      for pass = 1, 2 do
        for k = 1, w and not w.guess and #w - 1 or 0 do
          local x1, y1 = toPx(V, w[k].x, w[k].y)
          local x2, y2 = toPx(V, w[k + 1].x, w[k + 1].y)
          if inView(V, x1, y1, 200) or inView(V, x2, y2, 200) then
            if pass == 1 then line(V, 0.08, 0.05, 0.02, 0.8, 5, x1, y1, x2, y2, 0) else line(V, COL.qway[1], COL.qway[2], COL.qway[3], 1, 2.5, x1, y1, x2, y2, 1) end
          end
        end
      end
    end
    -- the way, green on dark; where it climbs or drops 5 yd or more over the next 30, an arrow
    local route = shown("route") and DG.Route() or nil
    if route then
      local nArrows, lastA = 0, nil
      for pass = 1, 2 do
        for k = 1, #route - 1 do
          local p, q = route[k], route[k + 1]
          local x1, y1 = toPx(V, p.x, p.y)
          local x2, y2 = toPx(V, q.x, q.y)
          if inView(V, x1, y1, 200) or inView(V, x2, y2, 200) then
            if pass == 1 then line(V, 0.08, 0.05, 0.02, 0.85, V.mini and 3 or 6, x1, y1, x2, y2, 1)
            else line(V, COL.route[1], COL.route[2], COL.route[3], 1, V.mini and 2 or 3.5, x1, y1, x2, y2, 2) end
          end
          if pass == 2 and p.z and nArrows < 12 and shown("stairs") then
            local acc, j, dz = 0, k, 0
            while j < #route and acc < 30 do
              local a, b2 = route[j], route[j + 1]
              acc = acc + math.sqrt((b2.x - a.x) ^ 2 + (b2.y - a.y) ^ 2)
              if b2.z then dz = b2.z - p.z end
              j = j + 1
            end
            if math.abs(dz) >= 5 and not (lastA and math.sqrt((p.x - lastA.x) ^ 2 + (p.y - lastA.y) ^ 2) < 25) then
              lastA = p
              nArrows = nArrows + 1
              if inView(V, x1, y1, 0) then
                mark(V, "ra:" .. nArrows, ARROW_TEX, V.mini and 10 or 14, x1, y1, 0.7, 1, 0.8, 1, dz > 0 and math.pi or 0)
              end
            end
          end
        end
      end
    end
    -- stairs and ramps from the floor shown (a dungeon with floors over each other; not zoomed far out)
    if F and shown("stairs") and vz then
      -- (where a floor with a name goes over into another)
      local k = DG.LevelAt(S.inst, vz)
      for _, l in ipairs(F.links) do
        local to = l[3] == k and l[4] or l[4] == k and l[3]
        local px, py = toPx(V, l[1], l[2])
        if to and inView(V, px, py, 0) then V.nt = V.nt + 1; stairMarker(V, { x = l[1], y = l[2], lo = F[math.min(k, to)].z, hi = F[math.max(k, to)].z, to = F[to].name }, px, py, vz) end
      end
    elseif shown("stairs") and vz and #levels >= 2 and scaleOf(V) <= 2.2 and DG.Transitions then
      local kept = {}
      for _, tr in ipairs(DG.Transitions(S.inst)) do
        if tr.lo <= vz + 5 and tr.hi >= vz - 5 then
          local px, py = toPx(V, tr.x, tr.y)
          local near
          for _, k in ipairs(kept) do if math.abs(k[1] - px) < 26 and math.abs(k[2] - py) < 26 then near = true; break end end
          if not near and inView(V, px, py, 0) then kept[#kept + 1] = { px, py }; V.nt = V.nt + 1; stairMarker(V, tr, px, py, vz) end
        end
      end
    end
    -- the doors
    if shown("doors") and not V.mini then
      local many = I.DOORS and I.DOORS[S.inst] and I.Doors and I.Doors(S.inst)
      for _, d in ipairs(many or DG.ARRIVE[S.inst] or {}) do
        local x, y, name = d[1], d[2], "Entrance"
        if many then x, y, name = d.inx, d.iny, d.name end
        if (many or not d.exit) and x then
          n.doors = (n.doors or 0) + 1
          local px, py = toPx(V, x, y)
          if inView(V, px, py, 0) then
            local btn = button(V, px, py, 14, COL.door, "", { 0.85, 1, 0.85 })
            btn.onEnter = function(self) tip(self, { { name }, { "The way in and out", 0.8, 0.8, 0.8 } }) end
            claim(V, px, py, 18, 18)
            -- (the short name on the map; the whole one in its tooltip)
            V.first[#V.first + 1] = { (name:gsub("%s*%b()", "")), px, py, 9, { size = 12, c = { 0.72, 1, 0.76 } } }
          end
        end
        if not many then break end
      end
    end
    -- the bosses, then the rare ones; names once every marker has its place
    local hasMarker = {}
    n.stops = V.stopList and #V.stopList or nil
    for _, b in ipairs(DG.Bosses and DG.Bosses() or {}) do
      if not DG.IsDead(b.name) then n.bosses = (n.bosses or 0) + 1 end
      if shown("bosses") then
        local x, y, room = DG.BossSpot(b)
        if x then
          local px, py = toPx(V, x, y)
          if inView(V, px, py, 0) then
            local dead, big = bossMarker(V, b, px, py, room or nil)
            if V.stopOf and V.stopOf[b.name] then hasMarker[V.stopOf[b.name]] = true end
            -- (his name: the next one, the one picked, those of the picked quest; everybody's with "Names")
            local ofq = false
            for _, st in ipairs(sq and sq.steps or {}) do if not st.done and st.bosses and st.bosses[b.name] then ofq = true end end
            if not V.mini and (cfg().names == true or big or ofq) then
              table.insert(V.later, dead and #V.later + 1 or 1, { (big or scaleOf(V) <= 1.5) and b.name or short(b.name), px, py, big and 20 or 17, dead and { size = 11, c = { 0.62, 0.6, 0.56 }, pa = 0.5 } or { size = 13, c = { 1, 0.95, 0.82 }, pa = 0.8 } })
            end
          end
        end
      end
    end
    for _, b in ipairs(DG.Rares and DG.Rares() or {}) do
      n.rares = (n.rares or 0) + 1
      if shown("rares") then
        local px, py = toPx(V, b.x, b.y)
        if inView(V, px, py, 0) then
          bossMarker(V, b, px, py)
          if V.stopOf and V.stopOf[b.name] then hasMarker[V.stopOf[b.name]] = true end
          if not V.mini and cfg().names == true and scaleOf(V) <= 1.3 then V.later[#V.later + 1] = { b.name, px, py, 8, { size = 11, c = { 0.82, 0.86, 1 }, pa = 0.6 } } end
        end
      end
    end
    -- your quests in here
    n.quests = #quests
    if shown("quests") then drawQuests(V, quests) end
    if not V.mini then drawStops(V, hasMarker) end
    -- what you're being led to
    if t and shown("route") then
      local px, py = toPx(V, t.pt.x, t.pt.y)
      if inView(V, px, py, 0) then mark(V, "target", DIAMOND, V.mini and 12 or 20, px, py, COL.target[1], COL.target[2], COL.target[3], 1) end
    end
    -- you: a spot while you're known closely, else the area you're in
    if e and shown("you") and not plainMini then
      local px, py = toPx(V, e.x, e.y)
      local close = (e.r or 0) <= 45
      if not close then
        local rpx = math.max(24, (e.r or 10) / scaleOf(V) * 2)
        mark(V, "ring", I.MEDIA .. "qg_ring_soft", math.min(rpx, 1600), px, py, COL.you[1], COL.you[2], COL.you[3], 0.35)
      end
      if V.mini then
        mark(V, "yourim", DISC, 17, px, py, 1, 1, 1, close and 1 or 0.6)
        mark(V, "you", DISC, 12, px, py, COL.you[1], COL.you[2], COL.you[3], close and 1 or 0.7)
      elseif inView(V, px, py, 0) then
        -- (at a boss: a ring round his head, right there - beside it you'd stand in the lava or off the map: user 2026-12-24 "I think when you
        -- kill a boss it should just use the bosses location")
        -- (heads close together are moved apart: the one whose real spot is nearest)
        local head, hd
        for k = 1, V.nButtons do
          local b = V.buttons[k]
          if b.boss and b.at and math.abs(b.at[1] - px) < 34 and math.abs(b.at[2] - py) < 34 then
            local bx, by = b.boss.x, b.boss.y
            if DG.BossSpot then local ok, p, q = pcall(DG.BossSpot, b.boss); if ok and type(p) == "table" then bx, by = p.x, p.y elseif ok and type(p) == "number" then bx, by = p, q end end
            if type(bx) == "number" and type(by) == "number" then
              local d = math.sqrt((bx - e.x) ^ 2 + (by - e.y) ^ 2)
              local why = S.anchor and S.anchor.why
              local him = type(why) == "string" and b.boss.name and why:find(b.boss.name, 1, true) and -1 or d      -- (two at one spot: the one you met)
              if d / scaleOf(V) < 16 and (not hd or him < hd) then head, hd = b, him end
            end
          end
        end
        if head then px, py = head.at[1], head.at[2] end
        local u = V.youPin
        if not u then
          u = CreateFrame("Frame", nil, V.canvas)
          V.youPin = u
          u:SetSize(20, 20)
          if u.SetFrameLevel then u:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 12) end
          if u.EnableMouse then u:EnableMouse(false) end
          u.text = T.Text(u, 12, { 0.55, 1, 0.72, 1 }); u.text:SetPoint("LEFT", u, "RIGHT", 1, 0)
          u.plate = u:CreateTexture(nil, "BACKGROUND"); u.plate:SetPoint("LEFT", u, "CENTER", 0, 0); u.plate:SetPoint("RIGHT", u.text, "RIGHT", 6, 0); u.plate:SetHeight(18); u.plate:SetColorTexture(0.015, 0.09, 0.045, 0.88)
          u.rim = u:CreateTexture(nil, "BORDER"); u.rim:SetTexture(DISC); u.rim:SetSize(20, 20); u.rim:SetPoint("CENTER"); u.rim:SetVertexColor(COL.you[1], COL.you[2], COL.you[3], 1)
          u.mid = u:CreateTexture(nil, "ARTWORK"); u.mid:SetTexture(DISC); u.mid:SetSize(15, 15); u.mid:SetPoint("CENTER"); u.mid:SetVertexColor(0.015, 0.09, 0.045, 1)
          u.ring = u:CreateTexture(nil, "ARTWORK", nil, 2); u.ring:SetTexture(I.MEDIA .. "ring"); u.ring:SetPoint("CENTER"); u.ring:SetVertexColor(COL.you[1], COL.you[2], COL.you[3], 1)
          u.dot = u:CreateTexture(nil, "OVERLAY"); u.dot:SetTexture(DISC); u.dot:SetSize(8, 8); u.dot:SetPoint("CENTER"); u.dot:SetVertexColor(COL.you[1], COL.you[2], COL.you[3], 1)
        end
        local hw = head and head.GetWidth and head:GetWidth()
        local size = head and (type(hw) == "number" and hw > 0 and hw or 28) + 12 or 20
        u:SetSize(size, size); u.ring:SetSize(size, size)
        u.ring:SetShown(head ~= nil); u.rim:SetShown(not head); u.mid:SetShown(not head); u.dot:SetShown(not head)
        u.plate:ClearAllPoints(); u.plate:SetPoint("LEFT", u, head and "RIGHT" or "CENTER", head and -2 or 0, 0); u.plate:SetPoint("RIGHT", u.text, "RIGHT", 6, 0)
        u.text:SetText(close and "You" or "You were here")
        u:SetAlpha(close and 1 or 0.75)
        u:ClearAllPoints(); u:SetPoint("CENTER", V.canvas, "CENTER", px, py)
        u.on = true
        V.youAt = { px, py, head and size / 2 or 0 }
      end
    end
    -- the names: yours and the doors first, then the living bosses, the fallen, the rare ones, the areas
    for _, l in ipairs(V.first) do label(V, l[1], l[2], l[3], l[4], l[5]) end
    if V.youAt then claim(V, V.youAt[1] + 14 + (V.youAt[3] or 0), V.youAt[2], 56, 22) end
    for _, l in ipairs(V.later) do label(V, l[1], l[2], l[3], l[4], l[5]) end
    if shown("names") and not V.mini then
      local R = DG.Rooms(S.inst)
      for name, nm in pairs(R and R.byName or {}) do
        local fk = F and vz and DG.LevelAt(S.inst, vz)
        if nm.useful and name ~= S.name and not (fk and not (nm.fl and nm.fl[fk])) then
          n.names = (n.names or 0) + 1
          -- (on the room of that name nearest the middle of them all)
          local mx, my = (nm.x0 + nm.x1) / 2, (nm.y0 + nm.y1) / 2
          local bx, by, bd
          for _, g in ipairs(nm.groups) do
            local gx, gy = (g.x0 + g.x1) / 2, (g.y0 + g.y1) / 2
            local d = (gx - mx) ^ 2 + (gy - my) ^ 2
            if (not fk or g.fl == fk) and (not bd or d < bd) then bx, by, bd = gx, gy, d end
          end
          local px, py = toPx(V, bx, by)
          -- (not when the area is smaller on the screen than its own name)
          if inView(V, px, py, 0) and (nm.x1 - nm.x0 + nm.y1 - nm.y0) / 2 / scaleOf(V) > 46 then V.areas[#V.areas + 1] = { name, px, py, nm } end
        end
      end
      table.sort(V.areas, function(a, b) return a[1] < b[1] end)
      for _, a in ipairs(V.areas) do
        local o = { size = 14, c = COL.area, a = 0.92, plate = false, mid = true }
        local done = label(V, a[1], a[2], a[3], 0, o)
        -- (an open place's area: a boss on its middle - then elsewhere in it, the nearest free spot)
        if not done and a[4].area then
          local try = {}
          for _, g in ipairs(a[4].groups) do
            for fx = 1, 7 do for fy = 1, 7 do
              local px, py = toPx(V, g.x0 + (g.x1 - g.x0) * fx / 8, g.y0 + (g.y1 - g.y0) * fy / 8)
              try[#try + 1] = { px, py, (px - a[2]) ^ 2 + (py - a[3]) ^ 2 }
            end end
          end
          table.sort(try, function(p, q) return p[3] < q[3] end)
          for _, t in ipairs(try) do if label(V, a[1], t[1], t[2], 0, o) then break end end
        end
      end
    end
    foot = DG.Where and DG.Where() or nil
    if not foot then foot = "Finding you - the map fills in as you play" end
    -- the floor shown, in words
    if V.floorText then
      local part, parts, mypart = partOf(V, S)
      local many = parts ~= nil or #levels >= 2
      for _, k in ipairs({ "up", "down" }) do V.ctl[k]:SetShown(many) end
      if V.inParts ~= (parts ~= nil) then
        V.inParts = parts ~= nil
        V.ctl.up:SetText(parts and "Next" or "Up"); V.ctl.down:SetText(parts and "Back" or "Down")
      end
      if parts then V.floorText:SetText(parts[part].name .. " (" .. part .. " of " .. #parts .. (mypart == part and ", you" or "") .. ")")
      elseif not many then V.floorText:SetText("")
      else
        local k = DG.LevelAt(S.inst, vz)
        local mine = DG.LevelAt(S.inst, myZ)
        V.floorText:SetText(F and k and (F[k].name .. " (" .. k .. " of " .. #F .. (mine == k and ", you" or "") .. ")") or k and ("Floor " .. k .. " of " .. #levels .. ((mine and mine == k) and " (you)" or "")) or "All floors")
      end
    end
    if V.title and V.title.SetText and S.name then V.title:SetText(S.name) end
  end
  if V.foot then V.foot:SetText(foot or "") end
  if V.count then V.count:SetText(S and DM.RunText(V) or "") end
  if V.empty then V.empty:SetText(empty or "") end
  drawSide(V, S, n)
  for k = V.nLines + 1, #V.lines do V.lines[k]:Hide() end
  for k = V.nLabels + 1, #V.labels do V.labels[k].fs:Hide(); V.labels[k].plate:Hide() end
  for k = V.nSigns + 1, #V.signs do local b = V.signs[k]; b:Hide(); b.quest, b.onEnter, b.onClick = nil, nil, nil end
  if V.youPin then V.youPin:SetShown(V.youPin.on == true) end
  for k = V.nShade + 1, #V.shades do V.shades[k]:Hide() end
  if V.switches then
    for _, b in ipairs(V.switches) do
      local on = b.on()
      T.SetBorderColor(b, T.rgba(on and T.c.accent or T.c.line)); b.label:SetTextColor(T.rgba(on and T.c.text or T.c.dim))
      b.isOn = on
    end
  end
  for k = V.nButtons + 1, #V.buttons do local b = V.buttons[k]; b:Hide(); b.onEnter, b.onClick, b.boss, b.quest, b.stair, b.stop = nil, nil, nil, nil, nil, nil end
  for p, tx in pairs(V.byPic) do
    if tx._used then tx._used = nil
    else tx:Hide(); V.byPic[p] = nil; V.free[#V.free + 1] = tx end
  end
  for _, m in pairs(V.marks) do if not m.used then m:Hide() end end
end
DM.DrawView = draw
function DM.Draw() for _, V in pairs(views) do pcall(draw, V) end end

-- ------------------------------------------------------------------ building the views
local function newView(kind, frame, canvas)
  local V = { kind = kind, frame = frame, canvas = canvas, lines = {}, nLines = 0, marks = {}, buttons = {}, nButtons = 0,
    labels = {}, nLabels = 0, rects = {}, later = {}, areas = {}, signs = {}, nSigns = 0, shades = {}, nShade = 0, tab = "b",
    byPic = {}, free = {}, nPics = 0, s = 1, cx = 0, cy = 0, follow = true }
  -- (the names lie over every marker)
  local over = CreateFrame("Frame", nil, canvas)
  over:SetAllPoints(canvas)
  if over.SetFrameLevel and canvas.GetFrameLevel then over:SetFrameLevel((canvas:GetFrameLevel() or 1) + 8) end
  if over.EnableMouse then over:EnableMouse(false) end
  V.over = over
  views[kind] = V
  return V
end
-- zoom by a factor, the spot under (px, py) staying where it is
local function zoomBy(V, f, px, py)
  local s0 = V.s or 1
  local s = clampS(s0 * f)
  if px and not V.follow then
    V.cx, V.cy = V.cx + py * (s0 - s), V.cy - px * (s0 - s)
  end
  V.s = s
  cfg().scale = s
  draw(V)
end
DM.ZoomBy = zoomBy
-- the controls of a view you work with; the mouse - drag to move, wheel to zoom
local function controls(V, bar, top)
  -- (what the map shows: the four you need most; the rest is in the legend)
  V.switches = {}
  local x = 8
  local function switch(text, w, on, set, tipText)
    local b = T.Button(bar, text, w, 22)
    b:SetPoint("BOTTOMLEFT", x, 6)
    x = x + w + 4
    b.on, b.tip = on, tipText
    b:SetScript("OnClick", function() set(); DM.Draw() end)
    b:HookScript("OnLeave", function() draw(V) end)
    V.switches[#V.switches + 1] = b
    return b
  end
  switch("Way", 44, function() return shown("route") end, function() DM.Toggle("route") end, "The way you're led, and the one to the quest you picked")
  switch("Bosses", 56, function() return shown("bosses") end, function() DM.Toggle("bosses") end, "The bosses on the map")
  switch("Quests", 56, function() return shown("quests") end, function() DM.Toggle("quests") end, "Your quests' signs")
  switch("Names", 52, function() return cfg().names == true end, function() cfg().names = cfg().names ~= true or nil end, "Every boss's name on the map")
  local leg = T.Button(bar, "Legend", 62, 22)
  leg:SetPoint("BOTTOMLEFT", x + 6, 6)
  leg.tip = "What every sign on the map means"
  leg:SetScript("OnClick", function() DM.Legend(V) end)
  V.legend = leg
  local zin = T.Button(bar, "+", 24, 22)
  local zout = T.Button(bar, "-", 24, 22)
  local whole = T.Button(bar, "Whole map", 74, 22)
  local me = T.Button(bar, "Find me", 58, 22)
  local up = T.Button(bar, "Up", 32, 22)
  local down = T.Button(bar, "Down", 44, 22)
  V.ctl = { zin = zin, zout = zout, whole = whole, mine = me, up = up, down = down }
  zin:SetPoint("BOTTOMRIGHT", -8, 6)
  zout:SetPoint("RIGHT", zin, "LEFT", -4, 0)
  whole:SetPoint("RIGHT", zout, "LEFT", -6, 0)
  me:SetPoint("RIGHT", whole, "LEFT", -4, 0)
  down:SetPoint("RIGHT", me, "LEFT", -10, 0)
  up:SetPoint("RIGHT", down, "LEFT", -4, 0)
  zin:SetScript("OnClick", function() zoomBy(V, 1 / 1.35) end)
  zout:SetScript("OnClick", function() zoomBy(V, 1.35) end)
  whole:SetScript("OnClick", function() if fit(V) then draw(V) end end)
  me:SetScript("OnClick", function()
    V.vz, V.follow, V.fitted = nil, true, nil
    if DG.Estimate() and (V.s or 1) > 1.6 then V.s = 1 end
    draw(V)
  end)
  local function step(dir)
    local S = DG.State()
    if not S then return end
    local part, parts = partOf(V, S)
    if parts then
      local p = parts[(part - 1 + dir) % #parts + 1]
      V.cx, V.cy, V.follow, V.vz = (p[1] + p[2]) / 2, (p[3] + p[4]) / 2, false, nil
      if fit(V) then draw(V) end
      return
    end
    local L = DG.Levels(S.inst)
    if #L == 0 then return end
    local F, fk = DM.FloorShown(V)
    if F then
      -- (all of that floor in view)
      fk = fk and fk + dir or (dir > 0 and 1 or #F)
      if F[fk] then V.vz = F[fk].z; fit(V); draw(V) end
      return
    end
    local e = DG.Estimate()
    local k = DG.LevelAt(S.inst, V.vz or (e and e.z))
    k = k and k + dir or (dir > 0 and 1 or #L)
    if L[k] then V.vz = L[k] + 2; draw(V) end
  end
  up:SetScript("OnClick", function() step(1) end)
  down:SetScript("OnClick", function() step(-1) end)
  V.floorText = T.Text(bar, 11, T.c.gold)
  V.floorText:SetPoint("RIGHT", up, "LEFT", -6, 0)
  local canvas = V.canvas
  canvas:EnableMouse(true)
  if canvas.EnableMouseWheel then canvas:EnableMouseWheel(true) end
  local function cursor(self)
    local s = self:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    return mx / s, my / s
  end
  canvas:SetScript("OnMouseWheel", function(self, d)
    local px, py
    local okC, cx, cy = pcall(self.GetCenter, self)
    if okC and type(cx) == "number" and type(cy) == "number" then
      local mx, my = cursor(self)
      px, py = mx - cx, my - cy
    end
    zoomBy(V, d > 0 and 1 / 1.25 or 1.25, px, py)
  end)
  -- (where you are is never set by hand: the mouse only moves the view)
  canvas:SetScript("OnMouseDown", function(self, which)
    if which ~= "LeftButton" then return end
    local mx, my = cursor(self)
    V.drag = { mx = mx, my = my, cx = V.cx, cy = V.cy }
  end)
  canvas:SetScript("OnMouseUp", function() V.drag = nil end)
  V.foot = T.Text(top or bar, 12, T.c.dim)
  V.foot:SetJustifyH("LEFT")
  if V.foot.SetWordWrap then V.foot:SetWordWrap(false) end
  V.empty = V.over:CreateFontString(nil, "OVERLAY")
  V.empty:SetFont(T.FONT, 15, "OUTLINE")
  V.empty:SetTextColor(0.9, 0.82, 0.66, 1)
  V.empty:SetPoint("CENTER", canvas, "CENTER", 0, 0)
end

-- the quest log's arrow in the map's corner (the game's, or Questicus Maps' in full screen) stays over the dungeon's map and gets its room
local function logToggle()
  local W = WorldMapFrame
  local t = W and W.SidePanelToggle
  if type(t) == "table" and t.IsShown and t:IsShown() then return t end
  for _, c in ipairs(W and W.GetChildren and { W:GetChildren() } or {}) do
    if type(c) == "table" and not (c.IsForbidden and c:IsForbidden()) and c.OpenButton and c.CloseButton and c.IsShown and c:IsShown() then return c end
  end
end
local STRATA = { WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
-- what other addons write on the map from a layer above it (coordinates): not seen while the dungeon's map is there
local faded = {}
local function clickable(c)                     -- (something in it takes the mouse: left alone)
  for _, k in ipairs(c.GetChildren and { c:GetChildren() } or {}) do
    if type(k) ~= "table" or k.IsForbidden and k:IsForbidden() or k.IsMouseEnabled and k:IsMouseEnabled() or clickable(k) then return true end
  end
  return false
end
local function fadeOthers(V)
  local host = V.host
  local mine = STRATA[V.frame.GetFrameStrata and V.frame:GetFrameStrata() or ""]
  if not mine then return end
  for _, c in ipairs(host.GetChildren and { host:GetChildren() } or {}) do
    if type(c) == "table" and c ~= V.frame and not (c.IsForbidden and c:IsForbidden()) and not faded[c] and c.GetFrameStrata and not (c.IsMouseEnabled and c:IsMouseEnabled())
      and (STRATA[c:GetFrameStrata() or ""] or 0) > mine and not (c.IsProtected and c:IsProtected()) and not clickable(c) then
      local a = c.GetAlpha and c:GetAlpha()
      if type(a) == "number" and a > 0 then faded[c] = a; c:SetAlpha(0) end
    end
  end
end
-- small buttons on the map that lie in a layer over ours (the game's map pin button: at the top left it covered the dungeon's name, user
-- 2026-12-23): put away meanwhile, mouse and all. One that can't be: the name starts beside it (-> how far in, screen units)
local put = {}
local function mice(c, out)
  if c.IsMouseEnabled and c:IsMouseEnabled() then out[#out + 1] = c end
  for _, k in ipairs(c.GetChildren and { c:GetChildren() } or {}) do if type(k) == "table" and not (k.IsForbidden and k:IsForbidden()) then mice(k, out) end end
  return out
end
local function rectOf(c)
  local ok, l, b, w, h = pcall(function() local e = c:GetEffectiveScale(); return c:GetLeft() * e, c:GetBottom() * e, c:GetWidth() * e, c:GetHeight() * e end)
  if ok and not (I.Secret and I.Secret(l)) and type(l) == "number" and type(b) == "number" then return l, b, w, h end
end
local function putAway(V, keep)
  local f, inset = V.frame, 0
  local L, B, W, H = rectOf(f)
  if not L then return 0 end
  local mine, lv, es = STRATA[f.GetFrameStrata and f:GetFrameStrata() or ""] or 3, f:GetFrameLevel() or 1, f:GetEffectiveScale()
  local most = 90 * es / V.k
  local function look(c)
    if type(c) ~= "table" or c == f or c == keep or c == V.back or not c.GetFrameStrata or c.IsForbidden and c:IsForbidden() or not c:IsShown() then return end
    if put[c] then if c:GetAlpha() ~= 0 then put[c].a = c:GetAlpha(); c:SetAlpha(0) end return end
    local st = STRATA[c:GetFrameStrata() or ""] or 0
    if st == STRATA.TOOLTIP or st < mine or st == mine and (c:GetFrameLevel() or 0) < lv then return end
    local l, b, w, h = rectOf(c)
    if not l or w < 4 or h < 4 or w > most or h > most then return end
    if l + w <= L + 1 or l >= L + W - 1 or b + h <= B + 1 or b >= B + H - 1 then return end
    if c.IsProtected and c:IsProtected() then
      if l < L + W * 0.25 and b + h > B + H - 30 * es then inset = math.max(inset, l + w - L) end
      return
    end
    local e = { a = c:GetAlpha() or 1, mice = mice(c, {}) }
    if e.a <= 0 then return end
    put[c] = e
    c:SetAlpha(0)
    for _, m in ipairs(e.mice) do if not (m.IsProtected and m:IsProtected()) then pcall(m.EnableMouse, m, false) end end
  end
  for _, c in ipairs(WorldMapFrame.GetChildren and { WorldMapFrame:GetChildren() } or {}) do look(c) end
  for _, c in ipairs(type(WorldMapFrame.overlayFrames) == "table" and WorldMapFrame.overlayFrames or {}) do look(c) end
  for _, c in ipairs(V.host.GetChildren and { V.host:GetChildren() } or {}) do look(c) end
  return inset
end
local function unfade()
  for c, e in pairs(put) do
    if c:GetAlpha() == 0 then pcall(c.SetAlpha, c, e.a) end
    for _, m in ipairs(e.mice) do if not (m.IsProtected and m:IsProtected()) then pcall(m.EnableMouse, m, true) end end
    put[c] = nil
  end
  for c, a in pairs(faded) do if c:GetAlpha() == 0 then pcall(c.SetAlpha, c, a) end; faded[c] = nil end
end
-- the size of everything, and what else sits on the map; again whenever the map's size or the screen's changes
function DM.Fitting(V)
  local host, f = V.host, V.frame
  if not host then return end
  local w, h = host.GetWidth and host:GetWidth(), host.GetHeight and host:GetHeight()
  if type(w) ~= "number" or type(h) ~= "number" or w < 50 or h < 50 then return end
  local es = host.GetEffectiveScale and host:GetEffectiveScale() or 1
  local _, ph
  if GetPhysicalScreenSize then _, ph = GetPhysicalScreenSize() end
  local px = (type(ph) == "number" and ph > 0 and ph / 768 or 1) * (type(es) == "number" and es > 0 and es or 1)
  local k = math.floor(DM.ScaleFor(w, h, px) * 100 + 0.5) / 100
  if V.k ~= k then
    V.k = k
    f:SetScale(k)
    V.fitted = V.fitted and "again" or nil
  end
  -- (the buttons along the bottom end before the quest log's arrow)
  local gap = 8
  local t = logToggle()
  if t then
    local tl, hr, te = t.GetLeft and t:GetLeft(), host.GetRight and host:GetRight(), t.GetEffectiveScale and t:GetEffectiveScale()
    if type(tl) == "number" and type(hr) == "number" and type(te) == "number" then
      local over = (hr * es - tl * te) / (es * k)
      if over > 0 and over < 90 then gap = math.floor(over + 6) end
    end
    local up = (f:GetFrameLevel() or 1) + 55
    if not (InCombatLockdown and InCombatLockdown()) and t.GetFrameLevel and (t:GetFrameLevel() or 0) < up then pcall(t.SetFrameLevel, t, up) end
  end
  if V.gap ~= gap then V.gap = gap; V.ctl.zin:ClearAllPoints(); V.ctl.zin:SetPoint("BOTTOMRIGHT", V.bar, "BOTTOMRIGHT", -gap, 6) end
  -- (the floor's name only where it has room)
  V.floorText:SetAlpha(w / k - gap >= 790 and 1 or 0)
  fadeOthers(V)
  local inset = putAway(V, t)
  if V.inset ~= inset then V.inset = inset; V.title:ClearAllPoints(); V.title:SetPoint("LEFT", 12 + inset / f:GetEffectiveScale(), 0) end
end

-- the world map: drawn over the game's map while you're in a dungeon
local function worldHost() return WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame) or nil end
local function buildWorld()
  if views.world then return views.world end
  local host = worldHost()
  if not host then return nil end
  local f = CreateFrame("Frame", "EverArrowDungeonWorldMap", host)
  f:SetAllPoints(host)
  -- (over all that lies on the game's map: its pins, its map pin button, coordinates, Questicus Maps' tabs and views, 9500 at the most;
  -- user 2026-12-23: "Map pin button needs moved aswell its cover our dungeon names". "World map" shows them again)
  if f.SetFrameLevel then f:SetFrameLevel(math.min(9920, (host:GetFrameLevel() or 1) + 9600)) end
  f:EnableMouse(true)                      -- (the game's map under it takes no clicks meanwhile)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  -- (the window round the map, its bar with the zone's name above ours: a see-through skin let the game show through beside our dark bars;
  -- behind everything in it, never over the quest log beside the map)
  local back0 = CreateFrame("Frame", nil, f)
  back0:SetPoint("TOPLEFT", WorldMapFrame, "TOPLEFT", 0, 0)
  back0:SetPoint("RIGHT", host, "RIGHT", 0, 0); back0:SetPoint("BOTTOM", WorldMapFrame, "BOTTOM", 0, 0)
  if back0.SetFrameLevel then back0:SetFrameLevel(WorldMapFrame:GetFrameLevel() or 0) end
  if back0.EnableMouse then back0:EnableMouse(false) end
  local b0 = back0:CreateTexture(nil, "BACKGROUND", nil, 7); b0:SetAllPoints(); b0:SetColorTexture(0.03, 0.022, 0.016, 1)
  f.back0 = back0
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetAllPoints(f)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local V = newView("world", f, canvas)
  V.W0, V.H0 = 800, 560
  V.topH, V.botH = TOP, BAR
  V.host = host
  V.s = clampS(tonumber(cfg().scale) or 1)
  buildStrip(V)
  -- (along the bottom of the map: what it shows, the legend, the floors, the zoom)
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT"); bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT"); bar:SetHeight(BAR)
  if bar.SetFrameLevel then bar:SetFrameLevel((f:GetFrameLevel() or 1) + 30) end
  bar:EnableMouse(true)
  local barBg = bar:CreateTexture(nil, "BACKGROUND")
  barBg:SetAllPoints(); barBg:SetColorTexture(0.03, 0.022, 0.016, 1)
  -- (along its top: the dungeon's name, where you are, the run so far)
  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT", f, "TOPLEFT"); top:SetPoint("TOPRIGHT", f, "TOPRIGHT"); top:SetHeight(TOP)
  if top.SetFrameLevel then top:SetFrameLevel((f:GetFrameLevel() or 1) + 31) end
  top:EnableMouse(true)
  local topBg = top:CreateTexture(nil, "BACKGROUND")
  topBg:SetAllPoints(); topBg:SetColorTexture(0.03, 0.022, 0.016, 1)
  V.title = T.Text(top, 16, T.c.gold)
  V.title:SetPoint("LEFT", 12, 0)
  -- "World map": the game's own map for now; back with "Dungeon map"
  local away = T.Button(top, "World map", 78, 20)
  away:SetPoint("RIGHT", -8, 0)
  -- (the map drawn over the game: DungeonGlass.lua)
  local glass = T.Button(top, "See-through", 80, 20)
  glass:SetPoint("RIGHT", away, "LEFT", -4, 0)
  glass.tip = "A see-through map over the game while you play. Click: show or hide it, and its options (size, transparency, a key)"
  glass:SetScript("OnClick", function()
    local GL = I.DungeonGlass
    if not GL then return end
    local on = not GL.On()
    GL.Set(on); GL.Options(on)
  end)
  V.glass = glass
  V.count = T.Text(top, 12, T.c.dim); V.count:SetPoint("RIGHT", glass, "LEFT", -12, 0); V.count:SetJustifyH("RIGHT")
  controls(V, bar, top)
  V.bar = bar
  if f.HookScript then f:HookScript("OnHide", unfade) end
  if host.HookScript then host:HookScript("OnSizeChanged", function() if f:IsShown() then draw(V) end end) end
  V.foot:SetPoint("LEFT", V.title, "RIGHT", 14, 0)
  V.foot:SetPoint("RIGHT", V.count, "LEFT", -12, 0)
  f.foot = V.foot
  buildCard(V)
  V.uncard = T.Button(f, "Boss and quests", 104, 22)
  V.uncard:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -10, -10)
  if V.uncard.SetFrameLevel then V.uncard:SetFrameLevel((f:GetFrameLevel() or 1) + 33) end
  V.uncard:SetScript("OnClick", function() V.cardOff = nil; draw(V) end)
  V.uncard:Hide()
  local back = T.Button(WorldMapFrame, "Dungeon map", 100, 20)
  back:SetPoint("TOP", host, "TOP", 0, -8)   -- (the corners have the game's and other addons' buttons)
  if back.SetFrameLevel then back:SetFrameLevel(f:GetFrameLevel()) end
  away:SetScript("OnClick", function() V.away = true; f:Hide(); back:Show() end)
  back:SetScript("OnClick", function() V.away = nil; back:Hide(); f:Show(); draw(V); DM.Fresh() end)
  back:Hide()
  V.away_btn, V.back = away, back
  DM.Layout(V)
  f:Hide()
  return V
end
local function worldOn() return cfg().world ~= false end
function DM.SyncWorld()
  local V = views.world or buildWorld()
  if not V then return end
  local S = DG.State()
  local open = WorldMapFrame and WorldMapFrame:IsShown()
  if S and open and worldOn() then
    if V.away then V.frame:Hide(); V.back:Show()
    else
      V.back:Hide()
      -- (opened: on you, your floor; where you are not known: the whole dungeon)
      if not V.frame:IsShown() then
        V.vz, V.follow, V.fitted = nil, true, nil
        V.sel, V.cardAt = nil, 0
        V.s = clampS(tonumber(cfg().scale) or 1)
        local DQ = I.DungeonQuests
        if V.tab == "q" and not (DQ and #DQ.List() > 0) then V.tab = "b" end
        V.frame:Show()
        -- (led somewhere: you and the way there, when that's readable; followed by a ping: you, as you go)
        local e, t = DG.Estimate(), DG.Target()
        if e and t and not e.live then
          draw(V)
          local pts = { e, t.pt }
          for _, p in ipairs(DG.Route() or {}) do pts[#pts + 1] = p end
          local s0 = V.s
          frameOn(V, pts)
          if V.s > 1.6 then V.s, V.follow = s0, true end
        end
      end
      draw(V)
    end
  else
    V.frame:Hide(); V.back:Hide()
    V.drag = nil
    if not open then V.away = nil end
    if V.side then V.side:Hide() end
  end
end
local hooked
-- browsing to another map is yours alone: a click on the map's window (its bar, the quest log, a menu of it) or its search box just before the
-- map changes. Questicus Maps changes the zone under its view by itself a moment after the map opens, and in a dungeon nothing holds it on a
-- place: taken for browsing, only the "Dungeon map" button was left (user 2026-12-24: "If I'm in a dungeon and press M it should
-- automatically show me that.")
local tapAt, tapFor = nil, 0
local function tapped(sec) tapAt, tapFor = GetTime(), sec end
local function partOf(f, top)
  for _ = 1, 40 do
    if type(f) ~= "table" then return false end
    if f == top then return true end
    if f.IsForbidden and f:IsForbidden() then return false end
    f = f.GetParent and f:GetParent()
  end
  return false
end
local downAt, openAt, turnedAt                             -- (the last click anywhere; when the map opened)
local function onTap()
  downAt = GetTime()
  if turnedAt == downAt and views.world and views.world.frame:IsShown() then turnedAt = nil; views.world.away = true; pcall(DM.SyncWorld) return end
  local V = views.world
  if not (V and V.frame:IsShown() and WorldMapFrame:IsShown()) then return end
  local f
  if GetMouseFoci then local l = GetMouseFoci(); f = type(l) == "table" and l[1] or nil elseif GetMouseFocus then f = GetMouseFocus() end
  if type(f) ~= "table" or f == WorldFrame then return end
  if partOf(f, V.frame) then tapAt = nil return end                -- (on the dungeon's map: nothing of the world's)
  local st = not (f.IsForbidden and f:IsForbidden()) and f.GetFrameStrata and f:GetFrameStrata() or ""
  -- (its own window, or a menu; anything else, a quest tracker's line, changes the map at once or not at all)
  tapped((partOf(f, WorldMapFrame) or st == "FULLSCREEN_DIALOG" or st == "TOOLTIP") and 1.5 or 0.15)
end
for _, e in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }) do I:On(e, function() pcall(onTap) end) end
local function mapNow()
  local okM, m = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
  return okM and m or nil
end
-- (just opened, or brought back: nothing browsed yet)
function DM.Fresh()
  tapAt, openAt, turnedAt = nil, nil, nil
  if views.world and WorldMapFrame then views.world.openMap = mapNow() end
end
-- (4 a second) typing in the map's search box; and inside with the map open and nothing over it, whatever the reason: ours comes
function DM.KeepWorld()
  if not (hooked and WorldMapFrame and WorldMapFrame:IsShown()) then return end
  local V = views.world
  if V and V.frame:IsShown() then
    local box = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if box and partOf(box, WorldMapFrame) and not partOf(box, V.frame) then tapped(1.5) end
  elseif DG.State() and worldOn() and not (V and V.away) then
    DM.SyncWorld()
    DM.Fresh()
  end
end
local function hookWorld()
  if hooked or not WorldMapFrame then return end
  hooked = true
  WorldMapFrame:HookScript("OnShow", function()
    pcall(DM.SyncWorld)
    DM.Fresh()
    openAt = GetTime()
  end)
  WorldMapFrame:HookScript("OnHide", function() pcall(DM.SyncWorld) end)
  -- (browsing to another map: the game's own map for it; "Dungeon map" brings this back)
  if hooksecurefunc and WorldMapFrame.OnMapChanged then
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function()
      local V = views.world
      if not (V and V.frame:IsShown()) then return end
      local m = mapNow()
      if m == nil or m == V.openMap then return end
      local was = V.openMap
      V.openMap = m
      local t = GetTime()
      -- (a quest's "show on map" with the map closed: opened and turned to its zone at one go, by a click. M has no click)
      local asked = openAt == t and downAt == t
      if openAt == t then turnedAt = t end
      if asked or was ~= nil and tapAt and t - tapAt <= tapFor then V.away = true; pcall(DM.SyncWorld) end
    end)
  end
end
DM.HookWorld = hookWorld

-- the minimap: the same markers round you, no mouse (the minimap's own clicks go through)
local function buildMini()
  if views.mini then return views.mini end
  if not Minimap then return nil end
  local f = CreateFrame("Frame", "EverArrowDungeonMinimap", Minimap)
  f:SetAllPoints(Minimap)
  if f.SetFrameLevel then f:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 2) end
  if f.EnableMouse then f:EnableMouse(false) end
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetAllPoints(f)
  if canvas.EnableMouse then canvas:EnableMouse(false) end
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local V = newView("mini", f, canvas)
  V.mini = true
  V.W0, V.H0 = 140, 140
  -- (round unless the minimap is square - GetMinimapShape, the convention minimap addons answer)
  local okS, shape = pcall(function() return GetMinimapShape and GetMinimapShape() end)
  if not (okS and shape == "SQUARE") and canvas.CreateMaskTexture then
    local mk = canvas:CreateMaskTexture()
    mk:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mk:SetAllPoints(canvas)
    V.mask = mk
  end
  local bg = masked(V, canvas:CreateTexture(nil, "BACKGROUND"))
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  V.bg = bg
  f:Hide()
  return V
end
local function miniOn() return cfg().mini ~= false end
-- In a dungeon the game tells no position, not even by a ping (Ping.lua), and its minimap moves on under anything drawn on it. So the way
-- can't lie on it. The game's minimap stays as it always is, moving, with your dot (user 2026-12-24: "Fix minimap in dungeon it is not
-- moving at all, that isn't going to work, it needs to still function as it does normally" - R-15); the way is on the big map and the
-- see-through one. Who wants it, a small button in the minimap's corner lays the dungeon's own picture over it, all of the way on it, both
-- staying put, and takes it away again.
-- the picture can lie there: you're led, your last spot is known, there are pictures of the place
local function canCover(e)
  local S = DG.State()
  return S and e and not e.live and DG.Target() and shown("route") and DG.Rooms and DG.Rooms(S.inst) and true or false
end
function DM.MiniOn() return miniOn() and cfg().miniFull == true end
function DM.SetMini(on)
  if on then cfg().mini = nil; cfg().miniFull = true else cfg().miniFull = nil end
  DM.SyncMini()
end
function DM.MiniFull(e)
  return cfg().miniFull == true and canCover(e)
end
local function miniSwitch(V)
  if V.switch then return V.switch end
  local b = CreateFrame("Button", nil, Minimap)
  V.switch = b
  b:SetSize(22, 22)
  local round = V.mask ~= nil
  -- (on the round minimap: on its rim, at the lower left)
  if round then b:SetPoint("CENTER", Minimap, "BOTTOMLEFT", 26, 26) else b:SetPoint("BOTTOMLEFT", Minimap, "BOTTOMLEFT", 3, 3) end
  if b.SetFrameLevel then b:SetFrameLevel((V.frame:GetFrameLevel() or 1) + 40) end
  b.rim = b:CreateTexture(nil, "BACKGROUND"); b.rim:SetTexture(DISC); b.rim:SetAllPoints(); b.rim:SetVertexColor(0.72, 0.6, 0.42, 1)
  b.bg = b:CreateTexture(nil, "BORDER"); b.bg:SetTexture(DISC); b.bg:SetPoint("TOPLEFT", 1.5, -1.5); b.bg:SetPoint("BOTTOMRIGHT", -1.5, 1.5); b.bg:SetVertexColor(0.05, 0.035, 0.025, 1)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("CENTER")
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:SetScript("OnClick", function(_, which)
    if which == "RightButton" then DM.Show() return end
    DM.SetMini(not DM.MiniOn())
    if GameTooltip then GameTooltip:Hide() end
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if DM.MiniOn() then
      GameTooltip:SetText("Dungeon map with your way")
      GameTooltip:AddLine("The green dot is where EverArrow last knew you to be: it moves on at a boss, something you loot, somebody you talk to, a new area.", 0.8, 0.8, 0.8, true)
      GameTooltip:AddLine("Click: the game's minimap with your own dot", 1, 0.82, 0)
    else
      GameTooltip:SetText("The game's minimap")
      GameTooltip:AddLine("Click: the dungeon map with your way", 1, 0.82, 0)
    end
    GameTooltip:AddLine("Right-click: the big dungeon map", 1, 0.82, 0)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:Hide()
  return b
end
function DM.SyncMini()
  local V = views.mini or buildMini()
  if not V then return end
  local e = DG.State() and DG.Estimate() or nil
  V.full = DM.MiniFull(e)
  V.bg:SetShown(V.full)
  local there = DG.State() ~= nil and miniOn() and Minimap:IsVisible()
  if there and (V.full or e and e.live and e.r <= 60) then
    if not V.frame:IsShown() then V.frame:Show() end
    draw(V)
  else
    V.frame:Hide()
  end
  local b = miniSwitch(V)
  local on = there and canCover(e) or false
  b:SetShown(on)
  if on then
    -- (what a click gives you: the game's dot, or the way)
    local full = V.full
    b.icon:SetTexture(I.MEDIA .. (full and "arrow" or "wp_diamond")); b.icon:SetSize(full and 13 or 14, full and 13 or 14)
    b.icon:SetVertexColor(full and 1 or COL.route[1], full and 0.85 or COL.route[2], full and 0.3 or COL.route[3], 1)
  end
end

-- a window of its own: only where the client has no world map frame
local function buildWindow()
  if views.window then return views.window end
  local W, H = 800, 560
  local f = T.Window("EverArrowDungeonMap", W + 20, H + 76, "Dungeon map", cfg())
  local body = CreateFrame("Frame", nil, f)
  body:SetSize(W, H)
  body:SetPoint("TOP", 0, -28)
  local canvas = CreateFrame("Frame", nil, body)
  canvas:SetAllPoints(body)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local bg = canvas:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  local V = newView("window", body, canvas)
  V.W0, V.H0 = W, H
  V.title = f.title
  V.win = f
  buildStrip(V)
  buildCard(V)
  controls(V, f)
  V.foot:SetPoint("LEFT", f.title, "RIGHT", 14, 0)
  f.foot = V.foot
  DM.Layout(V)
  f:SetScript("OnShow", function() draw(V) end)
  f:Hide()
  return V
end

-- the main view (the one you click on): the world map's, else the window
function DM.Main() return views.world or views.window end
function DM.Show()
  hookWorld()
  local V = worldHost() and buildWorld()
  if V then
    V.away = nil
    if not WorldMapFrame:IsShown() then
      if ToggleWorldMap then pcall(ToggleWorldMap) elseif ShowUIPanel then pcall(ShowUIPanel, WorldMapFrame) else WorldMapFrame:Show() end
    end
    DM.SyncWorld()
    DM.Fresh()
    return
  end
  V = buildWindow()
  V.win:Show()
  draw(V)
end
-- (R-13, Questicus 2026-12-23) the map with a spot in its middle, its floor too; with a boss's name his card, with a quest's id its steps:
-- { name, x, y, title, qid }
function DM.Focus(p)
  if type(p) ~= "table" or not DG.State() then return false end
  local V = DM.Main()
  if not (V and V.frame:IsShown() and (V.win or V.frame):IsVisible()) then DM.Show(); V = DM.Main() end
  -- (the map turned off in the world map: nothing to show it on)
  if not (V and V.frame:IsShown()) then return false end
  if p.qid and I.DungeonQuests and I.DungeonQuests.Get(p.qid) then DM.ShowQuest(p.qid, V) return true end
  if p.name then
    for _, l in ipairs({ DG.Bosses(), DG.Rares() }) do
      for _, b in ipairs(l) do
        if b.name == p.name then
          DM.ShowBoss(b, 0, 0, V, type(p.x) == "number")
          if type(p.x) == "number" and type(p.y) == "number" then frameOn(V, { p }, math.min(V.s or 1, 1)); V.vz = nil; floorOf(V, p.x, p.y); draw(V) end
          return true
        end
      end
    end
  end
  if type(p.x) ~= "number" or type(p.y) ~= "number" then return false end
  frameOn(V, { p }, math.min(V.s or 1, 1))
  V.vz = nil; floorOf(V, p.x, p.y)
  draw(V)
  return true
end
function DM.Hide()
  for _, V in pairs(views) do
    if V.side then V.side:Hide() end
    if V.kind ~= "mini" then (V.win or V.frame):Hide() end
  end
  if views.world and views.world.back then views.world.back:Hide() end
end
function DM.Frame() local V = DM.Main(); return V and (V.win or V.frame) end

-- ------------------------------------------------------------------ keeping them up to date (4 a second)
local ticker = CreateFrame("Frame")
local acc, miniAcc = 0, 0
ticker:SetScript("OnUpdate", function(_, el)
  local dragging
  for _, V in pairs(views) do
    if V.drag then
      dragging = true
      local s = V.canvas:GetEffectiveScale()
      local mx, my = GetCursorPosition()
      local dx, dy = mx / s - V.drag.mx, my / s - V.drag.my
      if math.abs(dx) + math.abs(dy) > 2 then
        V.follow = false
        local k = scaleOf(V)
        V.cx, V.cy = V.drag.cx - dy * k, V.drag.cy + dx * k
      end
    end
  end
  acc = acc + el
  -- (followed: the minimap's drawing keeps up with the minimap itself, 25 times a second)
  miniAcc = miniAcc + el
  if miniAcc >= 0.04 then
    miniAcc = 0
    local V = views.mini
    if V and V.frame:IsShown() and I.Ping and I.Ping.At() then pcall(DM.SyncMini) end
  end
  if acc < (dragging and 0.03 or 0.25) then return end
  acc = 0
  if DG.State() and (asking or #askList > 0) then pcall(askNext) end
  if not DG.State() then
    local m = views.mini
    if m then m.frame:Hide(); if m.switch then m.switch:Hide() end end
    return
  end
  pcall(DM.SyncMini)
  if not hooked then hookWorld() end
  pcall(DM.KeepWorld)
  for kind, V in pairs(views) do
    if kind ~= "mini" then pcall(draw, V) end
  end
end)

I:On("PLAYER_ENTERING_WORLD", function()
  I.After(2.5, function()
    hookWorld()
    if DG.State() then
      -- (the world map, if it's open, and the minimap show it now)
      pcall(DM.SyncWorld)
      pcall(DM.SyncMini)
    else
      DM.Hide()
      if views.mini then views.mini.frame:Hide(); if views.mini.switch then views.mini.switch:Hide() end end
      lookCache.key = nil
    end
  end)
end)
I:On("IN_DUNGEON", function() DM.Draw() end)
I:On("IN_DUNGEON_PICK", function() I.Throttle("eadmpick", 0.05, function() DM.Draw() end) end)

I:Command("dmap", "the dungeon map (in a dungeon it's in the world map, M); 'world' / 'mini' turn it on / off in the world map / over the minimap; 'mini full': the game's minimap, or the dungeon map with your way over it", function(arg)
  if arg == "world" then
    cfg().world = cfg().world == false
    I:Print("Dungeon map in the world map: " .. (worldOn() and "on" or "off"))
    pcall(DM.SyncWorld)
    return
  end
  if arg == "mini" then
    cfg().mini = cfg().mini == false
    I:Print("Dungeon map markers over the minimap: " .. (miniOn() and "on" or "off"))
    pcall(DM.SyncMini)
    return
  end
  if arg == "mini full" then
    pcall(DM.SetMini, not DM.MiniOn())
    I:Print("The dungeon map over the minimap: " .. (DM.MiniOn() and "on" or "off"))
    return
  end
  local V = DM.Main()
  if V and (V.win or V.frame):IsShown() then
    DM.Hide()
    if V.kind == "world" and WorldMapFrame and WorldMapFrame:IsShown() then
      if ToggleWorldMap then pcall(ToggleWorldMap) else WorldMapFrame:Hide() end
    end
  else
    DM.Show()
  end
end)
