-- EverArrow: the dungeon map, in the world map (M) while you're in a dungeon, with its markers over the minimap too.
-- r85 (user 2026-12-22: "need better stratholme map", "Maps need a legend on the side that you can click to toggle things
-- on and off", "Boss names need to be easier to read overall the dungeon maps need to be more user friendly and feel
-- less like a dev tool"):
--   * the picture: the land from above (Rooms.lua ground), the streets, the rooms - as the game's own minimap draws them;
--     your floor in full colour, rooms lying over or under it faint, everything else as it is;
--   * the side panel: a legend - click a line to hide or show that kind of thing - and the dungeon's bosses, numbered in
--     their order, ticked off as they fall; click one: the map goes to it and shows its loot;
--   * on the map: the bosses' numbers, their names on dark plates that never lie over each other, the areas' names, your
--     quests' spots, the way in gold, stairs, the doors;
--   * along the bottom, in words: where you are.
-- From before: a boss's card (r81: loot, "Lead me here"), quest spots (hover: details, click: lead there, right-click: the
-- quest log), "World map" / browsing away shows the game's own map (r83), no marking by hand (r82). The game gives no
-- position inside: Dungeon.lua picks it up as you go. North is up.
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
local SIDE = 216                             -- the side panel's width
-- the minimap's width in yards (the game's zoom steps, indoors and out)
local MINI_YARDS = { [0] = 300, 240, 180, 120, 80, 50 }
local MINI_YARDS_OUT = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }
local MINI_STEPS = 12                         -- yd walked since, not followed
local MINI_KNOWN = 40                         -- yd: markers over the minimap only while you're known this closely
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
  you = { 0.3, 0.8, 1 }, route = { 0.95, 0.76, 0.3 }, target = { 1, 0.82, 0.2 }, boss = { 0.72, 0.1, 0.08 }, rare = { 0.62, 0.62, 0.7 },
  quest = { 1, 0.82, 0.1 }, stairs = { 0.45, 0.9, 1 }, door = { 0.25, 0.75, 0.4 }, area = { 0.96, 0.88, 0.68 }, land = { 0.45, 0.55, 0.3 },
  stop = { 1, 0.8, 0.3 },
}
local LEGEND = {
  { key = "you", label = "You", tex = DISC, c = COL.you },
  { key = "route", label = "Your route", tex = DIAMOND, c = COL.route },
  { key = "bosses", label = "Bosses", tex = DISC, c = COL.boss },
  { key = "rares", label = "Rare enemies", tex = DISC, c = COL.rare },
  { key = "quests", label = "Quest objectives", tex = DISC, c = COL.quest },
  { key = "doors", label = "Entrances", tex = DISC, c = COL.door },
  { key = "stairs", label = "Stairs up and down", tex = ARROW_TEX, c = COL.stairs, up = true },
  { key = "names", label = "Area names", text = "Aa", c = COL.area },
  { key = "floors", label = "Other floors", text = "=", c = COL.rare },
  { key = "land", label = "Surroundings", tex = DISC, c = COL.land },
  -- (only there while an addon - Questicus - has numbered your run: last, so the others stay where they are)
  { key = "stops", label = "Run order", text = "1", c = COL.stop },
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
local function bounds(inst)
  local R = DG.Rooms and DG.Rooms(inst)
  if not R or #R.groups == 0 then return nil end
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
local function fit(V)
  local S = DG.State()
  local b = S and bounds(S.inst)
  if not b then return false end
  local w, h = sizeOf(V)
  V.cx, V.cy = (b[1] + b[2]) / 2, (b[3] + b[4]) / 2
  V.s = clampS(math.max((b[4] - b[3]) / math.max(50, w - 40), (b[2] - b[1]) / math.max(50, h - 90)))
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
-- st: land (dark) / open (the land when it is the map) / other (another floor, over or under yours) / street / near / mine
local LOOK = {
  land = { "BACKGROUND", 3, 0.42, 0.42, 0.42, 1 }, open = { "BACKGROUND", 3, 0.92, 0.92, 0.92, 1 },
  other = { "BORDER", 0, 0.55, 0.55, 0.62, 0.2, true }, street = { "BORDER", 1, 1, 1, 1, 1 },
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
local ORDER = { "mine", "near", "street", "other" }
local function drawRooms(V, S, vz)
  local R = DG.Rooms and DG.Rooms(S.inst)
  if not R then return false end
  if V.mini and not V.full then return true end
  local s = scaleOf(V)
  local L = looks(S.inst, R, vz)
  if shown("land") or R.open then
    for _, p in ipairs(R.ground or {}) do
      local px, py = toPx(V, p.x, p.y)
      if inView(V, px, py, p.w / s / 2) then pic(V, p, px, py, s, R.open and "open" or "land") end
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
  return #R.groups > 0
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
  if b.SetFrameLevel and V.canvas.GetFrameLevel then b:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 5) end
  b:SetSize(size, size)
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

local QUAL = { [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
local function buildCard(V)
  if V.card then return V.card end
  local card = CreateFrame("Frame", nil, V.frame)
  V.card = card
  card:SetSize(262, 122)
  if card.SetFrameLevel then card:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 40) end
  if T.Panel then T.Panel(card, true) end
  card:EnableMouse(true)
  card.title = T.Text(card, 15, T.c.gold); card.title:SetPoint("TOPLEFT", 12, -10)
  card.title:SetPoint("TOPRIGHT", -30, -10); card.title:SetJustifyH("LEFT")
  card.status = T.Text(card, 11, T.c.dim); card.status:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -3)
  card.items = {}
  for k = 1, 8 do
    local it = CreateFrame("Button", nil, card)
    it:SetSize(27, 27)
    it:SetPoint("TOPLEFT", 12 + (k - 1) * 30, -48)
    it.edge = it:CreateTexture(nil, "BACKGROUND"); it.edge:SetPoint("TOPLEFT", -1, 1); it.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    it.icon = it:CreateTexture(nil, "ARTWORK"); it.icon:SetAllPoints()
    if it.icon.SetTexCoord then it.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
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
  card.none = T.Text(card, 11, T.c.dim); card.none:SetPoint("TOPLEFT", 12, -54)
  card.lead = T.Button(card, "Lead me here", 120, 22); card.lead:SetPoint("BOTTOMLEFT", 12, 10)
  card.close = T.Button(card, "x", 20, 20); card.close:SetPoint("TOPRIGHT", -6, -6)
  card.close:SetScript("OnClick", function() card.boss = nil; card:Hide() end)
  card:Hide()
  return card
end
local function kindOf(b, dead)
  if dead then return "Defeated this run" end
  return b.rare and "Rare enemy" or "Boss"
end
function DM.ShowBoss(b, px, py, V)
  V = V or DM.Main()
  if not V then return end
  local card = buildCard(V)
  card.boss = b
  card.title:SetText(b.name)
  local dead = DG.IsDead and DG.IsDead(b.name)
  local x, _, room = b.x, nil, nil
  if not x and DG.BossSpot then x, _, room = DG.BossSpot(b) end
  card.status:SetText(kindOf(b, dead) .. ((not dead and room) and (" - appears in " .. room) or "") .. ((not dead and not x) and " - appears during the run" or ""))
  local loot = DG.Loot and DG.Loot(b.id) or {}
  for k, it in ipairs(card.items) do
    local l = loot[k]
    it.item = l
    if l then
      it.icon:SetTexture(l.icon or 134400)
      if it.icon.SetDesaturated then it.icon:SetDesaturated(dead and true or false) end
      local q = QUAL[l.q] or { 0.4, 0.4, 0.4 }
      it.edge:SetColorTexture(q[1], q[2], q[3], 1)
      it:Show()
    else
      it:Hide()
    end
  end
  card.none:SetText(#loot == 0 and "No special loot known yet." or "")
  local picked = DG.Picked and DG.Picked()
  local leading = picked and picked.kind == "boss" and picked.name == b.name
  card.lead:SetText(leading and "Stop leading me" or "Lead me here")
  card.lead:SetShown(b.x ~= nil and not (dead and not leading))
  card.lead:SetScript("OnClick", function()
    DG.Pick({ kind = "boss", name = b.name, x = b.x, y = b.y, title = b.name })
    DM.ShowBoss(b, px, py, V)
    DM.Draw()
  end)
  card:ClearAllPoints()
  local w, h = V.w or 420, V.h or 360
  local cx = math.max(-w / 2 + 134, math.min(w / 2 - 134, px))
  local cy = math.max(-h / 2 + 100, math.min(h / 2 - 90, py > 0 and py - 84 or py + 84))
  card:SetPoint("CENTER", V.canvas, "CENTER", cx, cy)
  card:Show()
end
-- a boss (its number in the list) or a rare one
-- (with a run numbered - DG.SetStops - his number is his place in it, not the list's; the next one stands out)
local function bossMarker(V, b, px, py, room)
  local dead = DG.IsDead and DG.IsDead(b.name)
  local st = V.stopOf and V.stopOf[b.name]
  local nxt = st and not dead and st == V.nextStop
  if V.mini then
    local c = b.rare and COL.rare or COL.boss
    mark(V, "b:" .. b.name, DISC, b.rare and 6 or 9, px, py, dead and 0.4 or c[1], dead and 0.4 or c[2], dead and 0.4 or c[3], dead and 0.6 or 1)
    return
  end
  local size = nxt and 23 or st and 19 or b.rare and 12 or 19
  local btn = button(V, px, py, size, dead and { 0.28, 0.28, 0.28 } or (b.rare and { 0.35, 0.36, 0.45 } or COL.boss),
    dead and "" or st and tostring(st.n) or (not b.rare and not V.stopOf and tostring(b.order or "")) or "", dead and { 0.45, 0.45, 0.45 } or nxt and { 1, 1, 1 } or (b.rare and { 0.8, 0.82, 0.9 } or { 0.95, 0.78, 0.35 }))
  if dead then
    btn.icon:SetTexture(CHECK)
    btn.icon:SetVertexColor(1, 1, 1, 0.9)
  end
  btn.boss = b
  if not b.rare and btn.SetFrameLevel and V.canvas.GetFrameLevel then btn:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + (dead and 5 or 6)) end
  claim(V, px, py, size + 4, size + 4)
  btn.onEnter = function(self)
    local l = { { b.name }, { kindOf(b, dead), 0.8, 0.8, 0.8 } }
    if st and not dead then l[#l + 1] = { nxt and "The next stop of your run" or ("Stop " .. st.n .. " of your run"), COL.stop[1], COL.stop[2], COL.stop[3] } end
    if room then l[#l + 1] = { "Appears somewhere in " .. room, 0.8, 0.8, 0.8 } end
    if (b.spots or 1) > 1 then l[#l + 1] = { "One of " .. b.spots .. " places it can be", 0.8, 0.8, 0.8 } end
    local loot = DG.Loot and DG.Loot(b.id) or {}
    if #loot > 0 then l[#l + 1] = { "Best drop: " .. loot[1].name, 0.6, 0.8, 1 } end
    l[#l + 1] = { "Click for loot and directions", 0.5, 0.9, 0.5 }
    tip(self, l)
  end
  btn.onClick = function() untip(); DM.ShowBoss(b, px, py, V) end
  return dead
end
DM.BossButton = function(b, px, py, V) return bossMarker(V or DM.Main(), b, px, py) end
local function questTitle(qid)
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, tt = pcall(C_QuestLog.GetTitleForQuestID, qid)
    if ok and type(tt) == "string" and not (I.Secret and I.Secret(tt)) then return tt end
  end
  return "Quest"
end
local function questMarker(V, s, px, py, count)
  local e = s.e
  local picked = DG.Picked and DG.Picked()
  local on = picked and picked.kind == "quest" and picked.qid == s.qid and picked.obj == e.obj
    and math.sqrt((picked.x - e.pt.x) ^ 2 + (picked.y - e.pt.y) ^ 2) < 45
  if V.mini then
    mark(V, "q:" .. V.nq, DISC, on and 7 or 5, px, py, COL.quest[1], COL.quest[2], COL.quest[3], 0.9)
    return
  end
  local btn = button(V, px, py, on and 17 or 14, COL.quest, "!", on and { 1, 1, 1 } or { 0.25, 0.17, 0.02 })
  btn.sign:SetTextColor(0.12, 0.06, 0, 1)
  btn.quest = s
  claim(V, px, py, 18, 18)
  btn.onEnter = function(self)
    local l = { { questTitle(s.qid) } }
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
      local ok, objs = pcall(C_QuestLog.GetQuestObjectives, s.qid)
      for k, o in ipairs(ok and type(objs) == "table" and objs or {}) do
        local tx = type(o) == "table" and o.text
        if type(tx) == "string" and not (I.Secret and I.Secret(tx)) then
          local done = o.finished == true
          local here = k == e.obj
          l[#l + 1] = { "- " .. tx, done and 0.5 or 1, done and 0.5 or (here and 0.9 or 0.8), done and 0.5 or (here and 0.5 or 0.8) }
        end
      end
    end
    if e.name then l[#l + 1] = { "Here: " .. e.name .. ((count or 1) > 1 and (" (" .. count .. " spots)") or ""), 0.7, 0.85, 1 } end
    l[#l + 1] = { on and "Click to stop leading here" or "Click to be led here", 0.5, 0.9, 0.5 }
    l[#l + 1] = { "Right-click for the quest log", 0.5, 0.9, 0.5 }
    tip(self, l)
  end
  btn.onClick = function(_, which)
    untip()
    if which == "RightButton" then
      DG.OpenQuest(s.qid)
    elseif on then
      DG.Pick(nil); DM.Draw()
    else
      DG.Pick({ kind = "quest", qid = s.qid, obj = e.obj, key = e.key, x = e.pt.x, y = e.pt.y, title = questTitle(s.qid) .. (e.name and (": " .. e.name) or "") })
      DM.Draw()
    end
  end
end
DM.QuestButton = function(s, px, py, V) return questMarker(V or DM.Main(), s, px, py) end
-- the spots of one quest line lying close together: one marker (Stratholme's 15 souls were 60 dots)
local function clusters(list)
  local out = {}
  for _, s in ipairs(list) do
    local hit
    for _, c in ipairs(out) do
      if c.s.qid == s.qid and c.s.e.obj == s.e.obj and math.sqrt((c.s.e.pt.x - s.e.pt.x) ^ 2 + (c.s.e.pt.y - s.e.pt.y) ^ 2) < 45 then hit = c; break end
    end
    if hit then hit.n = hit.n + 1 else out[#out + 1] = { s = s, n = 1 } end
  end
  return out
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
    tip(self, { { up and down and "Stairs up and down" or (up and "Stairs up" or "Stairs down") }, { "Click to see that floor", 0.5, 0.9, 0.5 } })
  end
  btn.onClick = function() untip(); V.vz = goes; DM.Draw() end
end

-- ------------------------------------------------------------------ the run's stops (DG.SetStops), numbered
-- which stop each boss is (his marker carries the number); nil without a run, or with its numbers hidden
local function stopsFor(V)
  V.stopOf, V.nextStop, V.stopList = nil, nil, nil
  local list = DG.Stops and DG.Stops()
  if not list or not shown("stops") then return end
  -- (a next step without a spot isn't in the list: then none of these is the next one)
  V.stopOf, V.nextStop, V.stopList = {}, list[1].n == 1 and list[1] or nil, list
  local all = {}
  for _, b in ipairs(DG.Bosses and DG.Bosses() or {}) do all[#all + 1] = b end
  for _, b in ipairs(DG.Rares and DG.Rares() or {}) do all[#all + 1] = b end
  for _, s in ipairs(list) do
    if s.kind == "boss" then
      for _, b in ipairs(all) do
        if not V.stopOf[b.name] and ((s.key and (s.key == b.key or (b.id and s.key == "c" .. b.id))) or (not s.key and s.title == b.name)) then V.stopOf[b.name] = s; break end
      end
    end
  end
end
local KIND = { boss = "Boss", event = "Something to do here", quest = "Quest objective", turnin = "Hand in a quest", accept = "Pick up a quest", leave = "The way out" }
-- the others (and a boss with no marker of his own): a badge each; those on one spot share one
local function drawStops(V, hasMarker)
  local groups = {}
  for _, s in ipairs(V.stopList or {}) do
    if not hasMarker[s] then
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

-- ------------------------------------------------------------------ the side panel: legend and bosses
-- (the legend's last line only while there's a run; everything under it moves with it)
local function sideTop(V, run)
  local p = V.side
  if p.run == run then return end
  p.run = run
  local top = 32 + (#LEGEND - (run and 0 or 1)) * 19 + 8
  p.rows.stops:SetShown(run)
  p.rule:ClearAllPoints(); p.rule:SetPoint("TOPLEFT", 10, -top); p.rule:SetPoint("TOPRIGHT", -10, -top)
  p.bhead:ClearAllPoints(); p.bhead:SetPoint("TOPLEFT", 12, -top - 9)
  p.count:ClearAllPoints(); p.count:SetPoint("TOPRIGHT", -12, -top - 11)
  p.top = top + 30
  for k, r in pairs(p.list) do r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, -p.top - (k - 1) * 18) end
end
local function buildSide(V)
  if V.side then return V.side end
  local f = V.frame
  local p = CreateFrame("Frame", nil, f)
  V.side = p
  p:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0); p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  p:SetWidth(SIDE)
  if p.SetFrameLevel then p:SetFrameLevel((f:GetFrameLevel() or 1) + 32) end
  p:EnableMouse(true)
  local bg = p:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.085, 0.06, 0.04, 0.97)
  local edge = p:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT"); edge:SetWidth(1); edge:SetColorTexture(0.42, 0.29, 0.18, 1)
  p.head = T.Text(p, 14, T.c.gold); p.head:SetPoint("TOPLEFT", 12, -12); p.head:SetText("Legend")
  p.fold = T.Button(p, "Hide", 48, 18); p.fold:SetPoint("TOPRIGHT", -8, -9)
  p.fold:SetScript("OnClick", function() cfg().side = false; DM.Layout(V); draw(V) end)
  p.rows = {}
  for k, L in ipairs(LEGEND) do
    local r = CreateFrame("Button", nil, p)
    p.rows[L.key] = r
    r:SetSize(SIDE - 12, 19)
    r:SetPoint("TOPLEFT", 6, -32 - (k - 1) * 19)
    r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 0.85, 0.5, 0.12); r.hl:Hide()
    if L.tex then
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(12, 12); r.icon:SetPoint("CENTER", r, "LEFT", 14, 0)
      r.icon:SetTexture(L.tex)
      if L.up and r.icon.SetRotation then r.icon:SetRotation(math.pi) end
      r.icon:SetVertexColor(L.c[1], L.c[2], L.c[3], 1)
    else
      r.icon = r:CreateFontString(nil, "ARTWORK"); r.icon:SetFont(T.FONT, 11, "OUTLINE"); r.icon:SetPoint("CENTER", r, "LEFT", 14, 0)
      r.icon:SetText(L.text); r.icon:SetTextColor(L.c[1], L.c[2], L.c[3], 1)
    end
    r.label = T.Text(r, 12, T.c.text); r.label:SetPoint("LEFT", 28, 0); r.label:SetText(L.label)
    r.state = T.Text(r, 11, T.c.dim); r.state:SetPoint("RIGHT", -6, 0); r.state:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function() DM.Toggle(L.key) end)
    r:SetScript("OnEnter", function(self) self.hl:Show(); tip(self, { { L.label }, { shown(L.key) and "Click to hide" or "Click to show", 0.5, 0.9, 0.5 } }) end)
    r:SetScript("OnLeave", function(self) self.hl:Hide(); untip() end)
  end
  p.rule = p:CreateTexture(nil, "ARTWORK"); p.rule:SetHeight(1); p.rule:SetColorTexture(0.42, 0.29, 0.18, 1)
  p.bhead = T.Text(p, 14, T.c.gold); p.bhead:SetText("Bosses")
  p.count = T.Text(p, 11, T.c.dim); p.count:SetJustifyH("RIGHT")
  p.list, p.off = {}, 0
  sideTop(V, false)
  if p.EnableMouseWheel then p:EnableMouseWheel(true) end
  p:SetScript("OnMouseWheel", function(_, d) p.off = math.max(0, p.off - d * 2); draw(V) end)
  p.more = T.Text(p, 10, T.c.dim); p.more:SetPoint("BOTTOM", 0, 6)
  return p
end
local ROW = 18
local function bossRow(V, k)
  local p = V.side
  local r = p.list[k]
  if r then return r end
  r = CreateFrame("Button", nil, p)
  p.list[k] = r
  r:SetSize(SIDE - 12, ROW)
  r:SetPoint("TOPLEFT", 6, -p.top - (k - 1) * ROW)
  r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 0.85, 0.5, 0.12); r.hl:Hide()
  r.num = T.Text(r, 11, T.c.gold); r.num:SetPoint("RIGHT", r, "LEFT", 22, 0); r.num:SetJustifyH("RIGHT")
  r.check = r:CreateTexture(nil, "ARTWORK"); r.check:SetTexture(CHECK); r.check:SetSize(13, 13); r.check:SetPoint("CENTER", r, "LEFT", 15, 0)
  r.name = r:CreateFontString(nil, "OVERLAY"); r.name:SetFont(T.FONT, 12, ""); r.name:SetPoint("LEFT", 28, 0); r.name:SetPoint("RIGHT", -4, 0); r.name:SetJustifyH("LEFT")
  if r.name.SetWordWrap then r.name:SetWordWrap(false) end
  r:SetScript("OnEnter", function(self)
    self.hl:Show()
    local b = self.boss
    if not b then return end
    local dead = DG.IsDead(b.name)
    local x, _, room = b.x, nil, nil
    if not x then x, _, room = DG.BossSpot(b) end
    tip(self, { { b.name }, { kindOf(b, dead), 0.8, 0.8, 0.8 }, room and { "Appears somewhere in " .. room, 0.8, 0.8, 0.8 } or (not x and { "Appears during the run", 0.8, 0.8, 0.8 }) or { "Click to see where", 0.5, 0.9, 0.5 } })
  end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); untip() end)
  r:SetScript("OnClick", function(self)
    local b = self.boss
    if not b then return end
    untip()
    local x, y = DG.BossSpot(b)
    if x then
      V.follow, V.cx, V.cy = false, x, y
      V.s = math.min(V.s or 1, 1)
      -- (its floor, where only one lies there)
      local S2, one, many = DG.State(), nil, false
      local R2 = S2 and DG.Rooms(S2.inst)
      for _, g in ipairs(b.x and R2 and R2.groups or {}) do
        if not g.out and x >= g.x0 and x <= g.x1 and y >= g.y0 and y <= g.y1 then
          if one then many = true end
          one = g
        end
      end
      if one and not many and #DG.Levels(S2.inst) >= 2 then V.vz = one.z0 + 2 end
    end
    draw(V)
    DM.ShowBoss(b, 0, 0, V)
  end)
  return r
end
local function drawSide(V, S, n)
  local p = V.side
  if not (p and p:IsShown()) then return end
  sideTop(V, S and DG.Stops and DG.Stops() ~= nil or false)
  for _, L in ipairs(LEGEND) do
    local r = p.rows[L.key]
    local on = shown(L.key)
    r:SetAlpha(on and 1 or 0.42)
    r.state:SetText(on and (n[L.key] and n[L.key] > 0 and tostring(n[L.key]) or "") or "hidden")
  end
  local list = S and DG.Bosses() or {}
  -- (a run is numbered: in its order, then those not on it, the fallen last)
  local of = S and V.stopOf
  if of then
    local at, sorted = {}, {}
    for k, b in ipairs(list) do sorted[k] = b; at[b] = (DG.IsDead(b.name) and 2000 or of[b.name] and of[b.name].n or 1000) + k / 1000 end
    table.sort(sorted, function(a, b) return at[a] < at[b] end)
    list = sorted
  end
  local _, h = sizeOf(V)
  local room = math.max(3, math.floor(((V.fullH or h) - p.top - 20) / ROW))
  p.off = math.max(0, math.min(p.off, #list - room))
  local dead = 0
  for _, b in ipairs(list) do if DG.IsDead(b.name) then dead = dead + 1 end end
  p.count:SetText(#list > 0 and (dead .. " of " .. #list .. " defeated") or (S and "not known yet" or ""))
  for k = 1, room do
    local b = list[k + p.off]
    local r = b and bossRow(V, k) or p.list[k]
    if b then
      local d = DG.IsDead(b.name)
      r.boss = b
      r.num:SetText(d and "" or of and (of[b.name] and tostring(of[b.name].n) or "-") or tostring(b.order or (k + p.off)))
      r.check:SetShown(d and true or false)
      r.name:SetText(b.name)
      if d then r.name:SetTextColor(0.5, 0.47, 0.42, 1) else r.name:SetTextColor(0.97, 0.9, 0.78, 1) end
      r:Show()
    elseif r then
      r.boss = nil; r:Hide()
    end
  end
  for k = room + 1, #p.list do p.list[k].boss = nil; p.list[k]:Hide() end
  p.more:SetText(#list > room and "Scroll for more" or "")
end
-- the map beside the panel, or over the whole width with it folded away
function DM.Layout(V)
  if not V.side then return end
  local open = cfg().side ~= false
  V.side:SetShown(open)
  if V.unfold then V.unfold:SetShown(not open) end
  local r = open and -SIDE or 0
  V.canvas:ClearAllPoints()
  V.canvas:SetPoint("TOPLEFT", V.frame, "TOPLEFT", 0, 0)
  V.canvas:SetPoint("BOTTOMRIGHT", V.frame, "BOTTOMRIGHT", r, 0)
end

-- ------------------------------------------------------------------ drawing a view
function draw(V)
  if not (V and V.frame and V.frame:IsShown()) or (V.win and not V.win:IsShown()) then return end
  local S = DG.State()
  V.w, V.h = sizeOf(V)
  V.nLines, V.nPics, V.nButtons, V.nLabels, V.nq, V.nt = 0, 0, 0, 0, 0, 0
  V.rects, V.first, V.later, V.areas = {}, {}, {}, {}
  for _, m in pairs(V.marks) do m.used = nil end
  local foot, empty
  local n = {}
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
    elseif V.follow and e then
      V.cx, V.cy = e.x, e.y
      V.fitted = nil
    elseif V.follow and V.fitted ~= S.inst .. ":" .. math.floor(V.w) then
      -- (again when the world map's size changes)
      if fit(V) then V.follow, V.fitted = true, S.inst .. ":" .. math.floor(V.w) elseif t then V.cx, V.cy = t.pt.x, t.pt.y end
    end
    -- the floor shown: yours, unless you looked at another
    local myZ = e and e.z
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
    -- the way, gold on dark; where it climbs or drops 5 yd or more over the next 30, an arrow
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
            else line(V, COL.route[1], COL.route[2], COL.route[3], 1, V.mini and 2 or 3, x1, y1, x2, y2, 2) end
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
                mark(V, "ra:" .. nArrows, ARROW_TEX, V.mini and 10 or 14, x1, y1, 1, 0.82, 0.2, 1, dz > 0 and math.pi or 0)
              end
            end
          end
        end
      end
    end
    -- stairs and ramps from the floor shown (a dungeon with floors over each other; not zoomed far out)
    if shown("stairs") and vz and #levels >= 2 and scaleOf(V) <= 2.2 and DG.Transitions then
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
    stopsFor(V)
    local hasMarker = {}
    n.stops = V.stopList and #V.stopList or nil
    for _, b in ipairs(DG.Bosses and DG.Bosses() or {}) do
      if not DG.IsDead(b.name) then n.bosses = (n.bosses or 0) + 1 end
      if shown("bosses") then
        local x, y, room = DG.BossSpot(b)
        if x then
          local px, py = toPx(V, x, y)
          if inView(V, px, py, 0) then
            local dead = bossMarker(V, b, px, py, room or nil)
            if V.stopOf and V.stopOf[b.name] then hasMarker[V.stopOf[b.name]] = true end
            if not V.mini then
              table.insert(V.later, dead and #V.later + 1 or 1, { b.name, px, py, V.nextStop and V.stopOf[b.name] == V.nextStop and 14 or 12, dead and { size = 11, c = { 0.62, 0.6, 0.56 }, pa = 0.5 } or { size = 13, c = { 1, 0.95, 0.82 }, pa = 0.8 } })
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
          if not V.mini and scaleOf(V) <= 1.3 then V.later[#V.later + 1] = { b.name, px, py, 8, { size = 11, c = { 0.82, 0.86, 1 }, pa = 0.6 } } end
        end
      end
    end
    -- your quests' objective spots in here
    local qs = clusters(DG.QuestSpots and DG.QuestSpots() or {})
    n.quests = #qs
    if shown("quests") then
      for _, c in ipairs(qs) do
        if V.nq < 60 then
          local px, py = toPx(V, c.s.e.pt.x, c.s.e.pt.y)
          if inView(V, px, py, 0) then V.nq = V.nq + 1; questMarker(V, c.s, px, py, c.n) end
        end
      end
    end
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
      mark(V, "yourim", DISC, 17, px, py, 1, 1, 1, close and 1 or 0.6)
      mark(V, "you", DISC, 12, px, py, COL.you[1], COL.you[2], COL.you[3], close and 1 or 0.7)
      if not V.mini then label(V, close and "You" or "You were here", px, py, 10, { size = 12, c = { 0.75, 0.93, 1 }, pa = 0.75, force = false }) end
    end
    -- the names: yours and the doors first, then the living bosses, the fallen, the rare ones, the areas
    for _, l in ipairs(V.first) do label(V, l[1], l[2], l[3], l[4], l[5]) end
    for _, l in ipairs(V.later) do label(V, l[1], l[2], l[3], l[4], l[5]) end
    if shown("names") and not V.mini then
      local R = DG.Rooms(S.inst)
      for name, nm in pairs(R and R.byName or {}) do
        if nm.useful and name ~= S.name then
          n.names = (n.names or 0) + 1
          -- (on the room of that name nearest the middle of them all)
          local mx, my = (nm.x0 + nm.x1) / 2, (nm.y0 + nm.y1) / 2
          local bx, by, bd
          for _, g in ipairs(nm.groups) do
            local gx, gy = (g.x0 + g.x1) / 2, (g.y0 + g.y1) / 2
            local d = (gx - mx) ^ 2 + (gy - my) ^ 2
            if not bd or d < bd then bx, by, bd = gx, gy, d end
          end
          local px, py = toPx(V, bx, by)
          -- (not when the area is smaller on the screen than its own name)
          if inView(V, px, py, 0) and (nm.x1 - nm.x0 + nm.y1 - nm.y0) / 2 / scaleOf(V) > 46 then V.areas[#V.areas + 1] = { name, px, py } end
        end
      end
      table.sort(V.areas, function(a, b) return a[1] < b[1] end)
      for _, a in ipairs(V.areas) do label(V, a[1], a[2], a[3], 0, { size = 14, c = COL.area, a = 0.92, plate = false, mid = true }) end
    end
    foot = DG.Where and DG.Where() or nil
    if not foot then foot = "Finding you - the map fills in as you play" end
    -- the floor shown, in words
    if V.floorText then
      local many = #levels >= 2
      for _, k in ipairs({ "up", "down" }) do V.ctl[k]:SetShown(many) end
      if not many then V.floorText:SetText("")
      else
        local k = DG.LevelAt(S.inst, vz)
        local mine = DG.LevelAt(S.inst, myZ)
        V.floorText:SetText(k and ("Floor " .. k .. " of " .. #levels .. ((mine and mine == k) and " (you)" or "")) or "All floors")
      end
    end
    if V.title and V.title.SetText and S.name then V.title:SetText(S.name) end
  end
  if V.foot then V.foot:SetText(foot or "") end
  if V.empty then V.empty:SetText(empty or "") end
  drawSide(V, S, n)
  for k = V.nLines + 1, #V.lines do V.lines[k]:Hide() end
  for k = V.nLabels + 1, #V.labels do V.labels[k].fs:Hide(); V.labels[k].plate:Hide() end
  for k = V.nButtons + 1, #V.buttons do local b = V.buttons[k]; b:Hide(); b.onEnter, b.onClick, b.boss, b.quest, b.stair, b.stop = nil, nil, nil, nil, nil, nil end
  -- (an open boss card follows its boss: killed, led to, moved with the view)
  local card = V.card
  if card and card:IsShown() and card.boss and not card.busy then
    card.busy = true
    local bx, by = DG.BossSpot(card.boss)
    local cpx, cpy = 0, 0
    if bx then cpx, cpy = toPx(V, bx, by) end
    pcall(DM.ShowBoss, card.boss, cpx, cpy, V)
    card.busy = nil
  end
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
    labels = {}, nLabels = 0, rects = {}, later = {}, areas = {},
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
local function controls(V, bar)
  local zin = T.Button(bar, "+", 24, 20)
  local zout = T.Button(bar, "-", 24, 20)
  local whole = T.Button(bar, "Whole map", 78, 20)
  local me = T.Button(bar, "Find me", 62, 20)
  local up = T.Button(bar, "Up", 36, 20)
  local down = T.Button(bar, "Down", 46, 20)
  V.ctl = { zin = zin, zout = zout, whole = whole, mine = me, up = up, down = down }
  zin:SetPoint("BOTTOMRIGHT", -10, 8)
  zout:SetPoint("RIGHT", zin, "LEFT", -4, 0)
  whole:SetPoint("RIGHT", zout, "LEFT", -8, 0)
  me:SetPoint("RIGHT", whole, "LEFT", -4, 0)
  down:SetPoint("RIGHT", me, "LEFT", -14, 0)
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
    local L = DG.Levels(S.inst)
    if #L == 0 then return end
    local e = DG.Estimate()
    local k = DG.LevelAt(S.inst, V.vz or (e and e.z))
    k = k and k + dir or (dir > 0 and 1 or #L)
    if L[k] then V.vz = L[k] + 2; draw(V) end
  end
  up:SetScript("OnClick", function() step(1) end)
  down:SetScript("OnClick", function() step(-1) end)
  V.floorText = T.Text(bar, 12, T.c.gold)
  V.floorText:SetPoint("RIGHT", up, "LEFT", -8, 0)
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
  V.foot = T.Text(bar, 13, T.c.text)
  V.foot:SetJustifyH("LEFT")
  if V.foot.SetWordWrap then V.foot:SetWordWrap(false) end
  V.empty = V.over:CreateFontString(nil, "OVERLAY")
  V.empty:SetFont(T.FONT, 15, "OUTLINE")
  V.empty:SetTextColor(0.9, 0.82, 0.66, 1)
  V.empty:SetPoint("CENTER", canvas, "CENTER", 0, 0)
end

-- the world map: drawn over the game's map while you're in a dungeon
local function worldHost() return WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame) or nil end
local function buildWorld()
  if views.world then return views.world end
  local host = worldHost()
  if not host then return nil end
  local f = CreateFrame("Frame", "EverArrowDungeonWorldMap", host)
  f:SetAllPoints(host)
  if f.SetFrameLevel then f:SetFrameLevel(math.min(9000, (host:GetFrameLevel() or 1) + 5000)) end   -- (over the game map's own pins, which sit at 2000 and up)
  f:EnableMouse(true)                      -- (the game's map under it takes no clicks meanwhile)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetAllPoints(f)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local V = newView("world", f, canvas)
  V.W0, V.H0 = 800, 660
  V.s = clampS(tonumber(cfg().scale) or 1)
  buildSide(V)
  -- (along the bottom of the map: where you are, the floors, the zoom)
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT"); bar:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT"); bar:SetHeight(36)
  if bar.SetFrameLevel then bar:SetFrameLevel((f:GetFrameLevel() or 1) + 30) end
  local barBg = bar:CreateTexture(nil, "BACKGROUND")
  barBg:SetAllPoints(); barBg:SetColorTexture(0.05, 0.035, 0.025, 0.88)
  controls(V, bar)
  V.foot:SetPoint("LEFT", bar, "LEFT", 12, 0)
  V.foot:SetPoint("RIGHT", V.ctl.up, "LEFT", -130, 0)      -- (room for "Floor 10 of 10 (you)")
  f.foot = V.foot
  -- (along its top: the dungeon's name)
  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT", canvas, "TOPLEFT"); top:SetPoint("TOPRIGHT", canvas, "TOPRIGHT"); top:SetHeight(34)
  if top.SetFrameLevel then top:SetFrameLevel((f:GetFrameLevel() or 1) + 30) end
  local topBg = top:CreateTexture(nil, "BACKGROUND")
  topBg:SetAllPoints(); topBg:SetColorTexture(0.05, 0.035, 0.025, 0.72)
  V.title = T.Text(top, 18, T.c.gold)
  V.title:SetPoint("LEFT", 12, 0)
  -- "World map": the game's own map for now; back with "Dungeon map"
  local away = T.Button(top, "World map", 84, 20)
  away:SetPoint("RIGHT", -8, 0)
  V.unfold = T.Button(top, "Legend", 64, 20)
  V.unfold:SetPoint("RIGHT", away, "LEFT", -6, 0)
  V.unfold:SetScript("OnClick", function() cfg().side = nil; DM.Layout(V); draw(V) end)
  local back = T.Button(WorldMapFrame, "Dungeon map", 100, 20)
  back:SetPoint("TOPRIGHT", host, "TOPRIGHT", -10, -8)
  if back.SetFrameLevel then back:SetFrameLevel(math.min(9100, (host:GetFrameLevel() or 1) + 5010)) end
  away:SetScript("OnClick", function() V.away = true; f:Hide(); back:Show() end)
  back:SetScript("OnClick", function() V.away = nil; back:Hide(); f:Show(); draw(V) end)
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
        V.s = clampS(tonumber(cfg().scale) or 1)
        V.frame:Show()
      end
      draw(V)
    end
  else
    V.frame:Hide(); V.back:Hide()
    V.drag = nil
    if not open then V.away = nil end
    if V.card then V.card.boss = nil; V.card:Hide() end
  end
end
local hooked
local function hookWorld()
  if hooked or not WorldMapFrame then return end
  hooked = true
  WorldMapFrame:HookScript("OnShow", function()
    local okM, m = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
    if views.world then views.world.openMap = okM and m or nil end
    pcall(DM.SyncWorld)
  end)
  WorldMapFrame:HookScript("OnHide", function() pcall(DM.SyncWorld) end)
  -- (browsing to another map: the game's own map for it; "Dungeon map" brings this back)
  if hooksecurefunc and WorldMapFrame.OnMapChanged then
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function()
      local V = views.world
      if not (V and V.frame:IsShown()) then return end
      local okM, m = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
      m = okM and m or nil
      if V.openMap ~= nil and m ~= nil and m ~= V.openMap then V.away = true; pcall(DM.SyncWorld) end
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
function DM.SyncMini()
  local V = views.mini or buildMini()
  if not V then return end
  V.full = cfg().miniFull == true
  V.bg:SetShown(V.full)
  local e = DG.State() and DG.Estimate()
  -- (markers only: while where you are is known closely - else they'd sit in the wrong place on the real minimap)
  -- (user 2026-12-22: "Routes in dungeons should stay in a fixed location on the minimap": followed by a ping they do -
  -- Ping.lua. Not followed, the minimap moves on under them as you walk: only shown until you've gone a few steps)
  local S = DG.State()
  local known = V.full or (e and (e.live and e.r <= 60 or ((e.r or 1e9) <= MINI_KNOWN and (S.moved or 0) < MINI_STEPS)))
  if DG.State() and miniOn() and Minimap:IsVisible() and known then
    if not V.frame:IsShown() then V.frame:Show() end
    draw(V)
  else
    V.frame:Hide()
  end
end

-- a window of its own: only where the client has no world map frame
local function buildWindow()
  if views.window then return views.window end
  local W, H = 640, 460
  local f = T.Window("EverArrowDungeonMap", W + 20, H + 76, "Dungeon map", cfg())
  local body = CreateFrame("Frame", nil, f)
  body:SetSize(W, H)
  body:SetPoint("TOP", 0, -32)
  local canvas = CreateFrame("Frame", nil, body)
  canvas:SetAllPoints(body)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local bg = canvas:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  local V = newView("window", body, canvas)
  V.W0, V.H0 = W - SIDE, H
  V.title = f.title
  V.win = f
  buildSide(V)
  controls(V, f)
  V.foot:SetPoint("BOTTOMLEFT", 12, 12)
  V.foot:SetPoint("BOTTOMRIGHT", -430, 12)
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
    return
  end
  V = buildWindow()
  V.win:Show()
  draw(V)
end
function DM.Hide()
  for _, V in pairs(views) do
    if V.card then V.card.boss = nil; V.card:Hide() end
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
  if not DG.State() then
    if views.mini and views.mini.frame:IsShown() then views.mini.frame:Hide() end
    return
  end
  pcall(DM.SyncMini)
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
      if views.mini then views.mini.frame:Hide() end
      lookCache.key = nil
    end
  end)
end)
I:On("IN_DUNGEON", function() DM.Draw() end)

I:Command("dmap", "the dungeon map (in a dungeon it's in the world map, M); 'world' / 'mini' turn it on / off in the world map / over the minimap; 'mini full': the whole picture over the minimap", function(arg)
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
    cfg().miniFull = not cfg().miniFull
    I:Print("The whole dungeon map over the minimap (not just markers): " .. (cfg().miniFull and "on" or "off"))
    pcall(DM.SyncMini)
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
