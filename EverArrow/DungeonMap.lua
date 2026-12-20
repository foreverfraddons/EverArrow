-- EverArrow: the dungeon map - the instance's rooms as the game's own minimap draws them (Rooms.lua, r80), the
-- walking map's edges where there's no room picture, the way to your target, where you were last confirmed (with
-- how far off you may be since) and the room it's in, the bosses (r81: buttons - their loot, killed this run), your
-- quests' objective spots (hover / click to lead / right-click for the quest log), and the target. The game gives no
-- position inside: Dungeon.lua picks it up as you go; no marking by hand (r82).
-- r83 (user 2026-12-19: "implement the map into the actual map so its not standalone and I can just hit m like a
-- would for any other map, make an overlay for the minimap that is the same, also can we work in a way to detect
-- floors and shift map to highlight the floor/area of the dungeon were in so its easier to read, maybe mark
-- transition points going up and down"):
--   * it's drawn inside the world map (M) while you're in a dungeon - "World map" in its corner (or browsing to
--     another map) shows the game's own map instead for that time - and over the minimap: the game's minimap still
--     draws the rooms round where you really are, so only the markers go over it (your way, the target, bosses,
--     stairs, quest spots), and only while where you are is known within 40 yd; "/everarrow dmap mini full" draws
--     the whole picture over it instead (for a minimap that shows nothing inside);
--   * your floor (the rooms at the height you were last confirmed at) is bright and the rest faint; Up / Down step
--     through the other floors (DG.Levels), "My floor" comes back;
--   * stairs and ramps between floors are marked (DG.Transitions) - an up or down arrow from the floor shown;
--     click one to see the floor it leads to - and where your way climbs or drops, so is the way.
-- The views are the same drawing on different frames (V): "world" (in WorldMapFrame), "mini" (on the Minimap, no
-- mouse), "window" (a window of its own: only where the client has no world map frame). North is up.
local I = EverArrow
local T = I.T
local DG = I.Dungeon
local DM = {}
I.DungeonMap = DM

local MAX_PICS = 500
local ZOOMS = { 0.5, 0.75, 1, 1.5, 2, 3, 4 }  -- yards per pixel
local MAX_LINES = 1400
local CELL = 40                              -- yards: the edges' grid (Dungeon.lua DG.Edges)
-- the minimap's width in yards (the game's zoom steps, indoors and out)
local MINI_YARDS = { [0] = 300, 240, 180, 120, 80, 50 }
local MINI_YARDS_OUT = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }
local MINI_KNOWN = 40                         -- yd: markers over the minimap only while you're known this closely
local function cfg()
  I.db.dmap = type(I.db.dmap) == "table" and I.db.dmap or {}
  return I.db.dmap
end
DM.Cfg = cfg

local views = {}                              -- kind -> V
DM.Views = views

-- ------------------------------------------------------------------ one view
local function scaleOf(V) return V.yards or ZOOMS[V.zoom] or 1 end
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
  return -(y - V.cy) / s + V.panX, (x - V.cx) / s + V.panY
end
local function toWorld(V, px, py)
  local s = scaleOf(V)
  return V.cx + (py - V.panY) * s, V.cy - (px - V.panX) * s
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

local function line(V, r, g, b, a, w, x1, y1, x2, y2)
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
  l:SetColorTexture(r, g, b, a)
  l:SetThickness(w)
  l:SetStartPoint("CENTER", V.canvas, x1, y1)
  l:SetEndPoint("CENTER", V.canvas, x2, y2)
  l:Show()
end
local function mark(V, key, tex, size, x, y, r, g, b, a, text, rot)
  local m = V.marks[key]
  if not m then
    m = masked(V, V.canvas:CreateTexture(nil, "OVERLAY"))
    m.label = V.canvas:CreateFontString(nil, "OVERLAY")
    m.label:SetFont(T.FONT, 10, "OUTLINE")
    V.marks[key] = m
  end
  m:SetTexture(tex)
  m:SetSize(size, size)
  m:SetVertexColor(r, g, b, a or 1)
  if m.SetRotation then m:SetRotation(rot or 0) end
  m:ClearAllPoints()
  m:SetPoint("CENTER", V.canvas, "CENTER", x, y)
  m:Show()
  m.label:SetText(text or "")
  m.label:ClearAllPoints()
  m.label:SetPoint("TOP", m, "BOTTOM", 0, -1)
  m.label:SetShown(text ~= nil and not V.mini)
  m.used = true
end

-- one room picture: its texture box is the turned picture's upright bounding box, and its 4 corners' texture
-- coords put the picture in it turned (affine SetTexCoord - no SetRotation, which only turns the image inside an
-- upright box, scaled down); what falls outside the picture is clamped to clear
local function pic(V, p, px, py, s, same)
  if V.nPics >= MAX_PICS then return end
  V.nPics = V.nPics + 1
  local tx = V.byPic[p]
  if not tx then
    tx = table.remove(V.free) or masked(V, V.canvas:CreateTexture(nil, "BORDER"))
    V.byPic[p] = tx
    tx._s, tx._same = nil, nil
    tx:SetTexture(p.f, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  end
  tx._used = true
  if tx._s ~= s then
    local w, h = p.w / s, p.h / s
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
  if tx._same ~= same then
    -- (your floor bright and on top; the others faint, grey)
    if tx.SetDrawLayer then tx:SetDrawLayer("BORDER", same and 3 or 0) end
    if tx.SetDesaturated then tx:SetDesaturated(not same) end
    tx:SetVertexColor(same and 1 or 0.5, same and 1 or 0.5, same and 1 or 0.55, same and 1 or 0.22)
    tx._same = same
  end
  tx:ClearAllPoints()
  tx:SetPoint("CENTER", V.canvas, "CENTER", px, py)
  tx:Show()
end
-- is height range [z0, z1] on the floor at height vz
local function onFloor(vz, z0, z1) return not vz or (vz >= z0 - 4 and vz <= z1 + 2) end
DM.OnFloor = onFloor
local function drawRooms(V, S, vz)
  local R = DG.Rooms and DG.Rooms(S.inst)
  if not R then return false end
  if V.mini and not V.full then return true end
  local s = scaleOf(V)
  -- (the floor shown first: when the pictures run out, it's the others that go)
  for pass = 1, 2 do
    for _, g in ipairs(R.groups) do
      local same = onFloor(vz, g.z0, g.z1)
      if (pass == 1) == same then
        for _, p in ipairs(g.pics) do
          local px, py = toPx(V, p.x, p.y)
          if inView(V, px, py, math.max(p.w, p.h) / s) then pic(V, p, px, py, s, same) end
        end
      end
    end
  end
  return true
end
-- the walking map's cells a room picture covers (its edges aren't drawn there: the picture shows the walls)
local coverCache = {}
local function covered(inst)
  if coverCache[inst] then return coverCache[inst] end
  local R = DG.Rooms and DG.Rooms(inst)
  local out = {}
  if R then
    for _, g in ipairs(R.groups) do
      for cx = math.floor(g.x0 / CELL), math.floor(g.x1 / CELL) do
        for cy = math.floor(g.y0 / CELL), math.floor(g.y1 / CELL) do
          local k = cx * 100000 + cy
          if not out[k] then
            local x, y = (cx + 0.5) * CELL, (cy + 0.5) * CELL
            for _, p in ipairs(g.pics) do
              local dx, dy = x - p.x, y - p.y
              local ca, sa = math.cos(p.a), math.sin(p.a)
              local e, n = -dy, dx
              local u, v = e * ca + n * sa, -e * sa + n * ca
              if math.abs(u) <= p.w / 2 and math.abs(v) <= p.h / 2 then out[k] = true; break end
            end
          end
        end
      end
    end
  end
  coverCache[inst] = out
  return out
end

-- ------------------------------------------------------------------ clickable markers (r81)
local function tip(owner, lines)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  for k, l in ipairs(lines) do
    if k == 1 then GameTooltip:SetText(l[1], 1, 0.82, 0.2) else GameTooltip:AddLine(l[1], l[2] or 1, l[3] or 1, l[4] or 1, true) end
  end
  GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end
local function button(V, px, py, size)
  V.nButtons = V.nButtons + 1
  local b = V.buttons[V.nButtons]
  if not b then
    b = CreateFrame("Button", nil, V.canvas)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.label = b:CreateFontString(nil, "OVERLAY")
    b.label:SetFont(T.FONT, 10, "OUTLINE")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -1)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnEnter", function(self) if self.onEnter then self.onEnter(self) end end)
    b:SetScript("OnLeave", untip)
    b:SetScript("OnClick", function(self, which) if self.onClick then self.onClick(self, which) end end)
    V.buttons[V.nButtons] = b
  end
  if b.SetFrameLevel and V.canvas.GetFrameLevel then b:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 5) end
  b:SetSize(size, size)
  if b.icon.SetRotation then b.icon:SetRotation(0) end
  b:ClearAllPoints()
  b:SetPoint("CENTER", V.canvas, "CENTER", px, py)
  b:Show()
  return b
end

local function buildCard(V)
  if V.card then return V.card end
  local card = CreateFrame("Frame", nil, V.frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
  V.card = card
  card:SetSize(220, 104)
  if card.SetFrameLevel then card:SetFrameLevel((V.canvas:GetFrameLevel() or 1) + 20) end
  card.bg = card:CreateTexture(nil, "BACKGROUND")
  card.bg:SetAllPoints(); card.bg:SetColorTexture(0.06, 0.05, 0.04, 0.95)
  card:EnableMouse(true)
  card.title = T.Text(card, 12, T.c.gold); card.title:SetPoint("TOPLEFT", 8, -6)
  card.status = T.Text(card, 10, T.c.dim); card.status:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -2)
  card.items = {}
  for k = 1, 8 do
    local it = CreateFrame("Button", nil, card)
    it:SetSize(22, 22)
    it:SetPoint("TOPLEFT", 8 + (k - 1) * 25, -40)
    it.icon = it:CreateTexture(nil, "ARTWORK"); it.icon:SetAllPoints()
    it:SetScript("OnEnter", function(self)
      if not (GameTooltip and self.item) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, self.item.id)
      if not ok then GameTooltip:SetText(self.item.name) end
      GameTooltip:AddLine(string.format("Drops %s%%", self.item.ch >= 1 and string.format("%.0f", self.item.ch) or string.format("%.1f", self.item.ch)), 0.7, 0.7, 0.7)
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
  card.none = T.Text(card, 10, T.c.dim); card.none:SetPoint("TOPLEFT", 8, -44)
  card.lead = T.Button(card, "Lead me here", 100, 20); card.lead:SetPoint("BOTTOMLEFT", 8, 8)
  card.close = T.Button(card, "Close", 60, 20); card.close:SetPoint("BOTTOMRIGHT", -8, 8)
  card.close:SetScript("OnClick", function() card:Hide() end)
  card:Hide()
  return card
end
local draw
function DM.ShowBoss(b, px, py, V)
  V = V or DM.Main()
  if not V then return end
  local card = buildCard(V)
  card.boss = b
  card.title:SetText(b.name)
  local dead = DG.IsDead and DG.IsDead(b.name)
  card.status:SetText(dead and "Killed this run" or (b.rank == 3 and "Boss" or "Named elite"))
  local loot = DG.Loot and DG.Loot(b.id) or {}
  for k, it in ipairs(card.items) do
    local l = loot[k]
    it.item = l
    if l then
      it.icon:SetTexture(l.icon or 134400)
      if it.icon.SetDesaturated then it.icon:SetDesaturated(dead and true or false) end
      it:Show()
    else
      it:Hide()
    end
  end
  card.none:SetText(#loot == 0 and "No notable loot known." or "")
  local picked = DG.Picked and DG.Picked()
  local leading = picked and picked.kind == "boss" and picked.name == b.name
  card.lead:SetText(leading and "Stop leading" or "Lead me here")
  card.lead:SetScript("OnClick", function()
    DG.Pick({ kind = "boss", name = b.name, x = b.x, y = b.y, title = b.name })
    DM.ShowBoss(b, px, py, V)
    DM.Draw()
  end)
  card:ClearAllPoints()
  local w, h = V.w or 420, V.h or 360
  local cx = math.max(-w / 2 + 110, math.min(w / 2 - 110, px))
  local cy = math.max(-h / 2 + 52, math.min(h / 2 - 52, py > 0 and py - 70 or py + 70))
  card:SetPoint("CENTER", V.canvas, "CENTER", cx, cy)
  card:Show()
end
local function bossMarker(V, b, px, py)
  local dead = DG.IsDead and DG.IsDead(b.name)
  if V.mini then
    mark(V, "b:" .. b.name, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", 10, px, py, dead and 0.5 or 1, dead and 0.5 or 1, dead and 0.5 or 1, dead and 0.45 or 0.95)
    return
  end
  local btn = button(V, px, py, 14)
  btn.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
  if btn.icon.SetDesaturated then btn.icon:SetDesaturated(dead and true or false) end
  btn.icon:SetVertexColor(1, 1, 1, dead and 0.45 or 0.95)
  btn.label:SetText(dead and (b.name .. " (killed)") or b.name)
  btn.label:SetTextColor(dead and 0.55 or 1, dead and 0.55 or 1, dead and 0.55 or 1)
  btn.label:Show()
  btn.onEnter = function(self)
    local l = { { b.name }, { dead and "Killed this run" or (b.rank == 3 and "Boss" or "Named elite"), 0.8, 0.8, 0.8 } }
    local loot = DG.Loot and DG.Loot(b.id) or {}
    if #loot > 0 then l[#l + 1] = { #loot .. " notable drop" .. (#loot > 1 and "s" or ""), 0.6, 0.8, 1 } end
    l[#l + 1] = { "Click: its loot and lead me here", 0.5, 0.9, 0.5 }
    tip(self, l)
  end
  btn.onClick = function() untip(); DM.ShowBoss(b, px, py, V) end
end
DM.BossButton = function(b, px, py, V) return bossMarker(V or DM.Main(), b, px, py) end
local function questTitle(qid)
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, tt = pcall(C_QuestLog.GetTitleForQuestID, qid)
    if ok and type(tt) == "string" and not (I.Secret and I.Secret(tt)) then return tt end
  end
  return "Quest"
end
local function questMarker(V, s, px, py)
  local e = s.e
  local picked = DG.Picked and DG.Picked()
  local on = picked and picked.kind == "quest" and math.abs(picked.x - e.pt.x) < 1 and math.abs(picked.y - e.pt.y) < 1
  if V.mini then
    mark(V, "q:" .. V.nq, I.MEDIA .. "disc", on and 7 or 5, px, py, 1, 0.85, 0.1, 0.9)
    return
  end
  local btn = button(V, px, py, on and 12 or 9)
  btn.icon:SetTexture(I.MEDIA .. "disc")
  if btn.icon.SetDesaturated then btn.icon:SetDesaturated(false) end
  btn.icon:SetVertexColor(1, 0.85, 0.1, on and 1 or 0.85)
  btn.label:SetText("")
  btn.label:Hide()
  btn.onEnter = function(self)
    local l = { { questTitle(s.qid) } }
    if e.name then l[#l + 1] = { e.name, 1, 1, 1 } end
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
      local ok, objs = pcall(C_QuestLog.GetQuestObjectives, s.qid)
      for k, o in ipairs(ok and type(objs) == "table" and objs or {}) do
        local tx = type(o) == "table" and o.text
        if type(tx) == "string" and not (I.Secret and I.Secret(tx)) then
          local done = o.finished == true
          l[#l + 1] = { (k == e.obj and "> " or "  ") .. tx, done and 0.5 or 0.9, done and 0.5 or 0.9, done and 0.5 or 0.9 }
        end
      end
    end
    l[#l + 1] = { on and "Click: stop leading here" or "Click: lead here", 0.5, 0.9, 0.5 }
    l[#l + 1] = { "Right-click: open in the quest log", 0.5, 0.9, 0.5 }
    tip(self, l)
  end
  btn.onClick = function(_, which)
    untip()
    if which == "RightButton" then
      DG.OpenQuest(s.qid)
    else
      DG.Pick({ kind = "quest", qid = s.qid, obj = e.obj, key = e.key, x = e.pt.x, y = e.pt.y, title = questTitle(s.qid) .. (e.name and (": " .. e.name) or "") })
      DM.Draw()
    end
  end
end
DM.QuestButton = function(s, px, py, V) return questMarker(V or DM.Main(), s, px, py) end
-- a stair / ramp between floors: an arrow up or down from the floor shown
local ARROW_TEX = "Interface\\Buttons\\UI-MicroStream-Yellow"   -- (points down; turned half round for up)
local function stairMarker(V, c, px, py, vz)
  local up, down = c.hi > vz + 5, c.lo < vz - 5
  if not (up or down) then return end
  if V.mini then
    mark(V, "t:" .. V.nt, ARROW_TEX, 12, px, py, 0.4, 0.9, 1, 1, nil, up and math.pi or 0)
    return
  end
  local btn = button(V, px, py, 16)
  btn.icon:SetTexture(ARROW_TEX)
  if btn.icon.SetDesaturated then btn.icon:SetDesaturated(false) end
  btn.icon:SetVertexColor(0.4, 0.9, 1, 1)
  if btn.icon.SetRotation then btn.icon:SetRotation(up and math.pi or 0) end
  btn.label:SetText("")
  btn.label:Hide()
  local goes = up and c.hi or c.lo
  btn.onEnter = function(self)
    local l = { { up and down and "Stairs / ramp up and down" or (up and "Stairs / ramp up" or "Stairs / ramp down") } }
    l[#l + 1] = { string.format("from %.0f to %.0f yd high (this floor: %.0f)", c.lo, c.hi, vz), 0.8, 0.8, 0.8 }
    l[#l + 1] = { "Click: show the floor it leads to", 0.5, 0.9, 0.5 }
    tip(self, l)
  end
  btn.onClick = function()
    untip()
    V.vz = goes
    DM.Draw()
  end
end

-- ------------------------------------------------------------------ drawing a view
function draw(V)
  if not (V and V.frame and V.frame:IsShown()) then return end
  local S = DG.State()
  V.w, V.h = sizeOf(V)
  V.nLines, V.nPics, V.nButtons, V.nq, V.nt = 0, 0, 0, 0, 0
  for _, m in pairs(V.marks) do m.used = nil end
  local foot
  if not S then
    foot = "Not in a dungeon."
  else
    local e = DG.Estimate()
    local t = DG.Target()
    -- (centred on you; not known yet: on the target, else the place's middle)
    -- (the walking map's edges: only for a view that draws them - building a raid's is a big job)
    local edges = not (V.mini and not V.full) and DG.Edges and DG.Edges(S.inst) or nil
    local c = e or (t and t.pt) or (edges and edges.mid)
    if c then V.cx, V.cy = c.x, c.y end
    if V.mini then
      -- (the minimap's own zoom: yards across it, indoors or out, over its width)
      local okZ, z = pcall(Minimap.GetZoom, Minimap)
      z = okZ and tonumber(z) or 0
      local okI, indoors = pcall(IsIndoors)
      local out = okI and indoors == false
      V.yards = ((out and MINI_YARDS_OUT or MINI_YARDS)[z] or 180) / math.max(50, V.w)
      V.panX, V.panY = 0, 0
    end
    -- the floor shown: yours, unless you stepped to another
    local myZ = e and e.z
    local vz = V.vz or myZ
    -- the rooms, as the game's minimap draws them
    local hasRooms = drawRooms(V, S, vz)
    -- the walking map's edges, where no room picture shows them: the floor shown bright, the rest faint
    if edges and edges.grid and not (V.mini and not V.full) then
      local cover = covered(S.inst)
      local x0, y0 = toWorld(V, 0, 0)
      local s = scaleOf(V)
      local half = (math.max(V.w, V.h) / 2 + 30) * s
      local maxL = V.mini and 500 or MAX_LINES
      for gx = math.floor((x0 - half) / CELL), math.floor((x0 + half) / CELL) do
        for gy = math.floor((y0 - half) / CELL), math.floor((y0 + half) / CELL) do
          local cell = gx * 100000 + gy
          for _, k in ipairs((not cover[cell]) and edges.grid[cell] or {}) do
            if V.nLines >= maxL then break end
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
    elseif not hasRooms and not edges then
      foot = "No walking map for this place."
    end
    -- stairs and ramps from the floor shown
    if vz and DG.Transitions then
      for _, tr in ipairs(DG.Transitions(S.inst)) do
        if tr.lo <= vz + 5 and tr.hi >= vz - 5 then
          local px, py = toPx(V, tr.x, tr.y)
          if inView(V, px, py, 0) then V.nt = V.nt + 1; stairMarker(V, tr, px, py, vz) end
        end
      end
    end
    -- the bosses and named elites (buttons: their loot, killed this run)
    for _, b in ipairs(DG.Bosses and DG.Bosses() or {}) do
      local px, py = toPx(V, b.x, b.y)
      if inView(V, px, py, 0) then bossMarker(V, b, px, py) end
    end
    -- your quests' objective spots in here
    local seenQ = {}
    for _, s in ipairs(DG.QuestSpots and DG.QuestSpots() or {}) do
      local k = s.qid .. ":" .. math.floor(s.e.pt.x / 3) .. ":" .. math.floor(s.e.pt.y / 3)
      if not seenQ[k] and V.nq < 60 then
        seenQ[k] = true
        local px, py = toPx(V, s.e.pt.x, s.e.pt.y)
        if inView(V, px, py, 0) then V.nq = V.nq + 1; questMarker(V, s, px, py) end
      end
    end
    -- the way, gold; where it climbs or drops 5 yd or more over the next 30, an arrow
    local route = DG.Route()
    if route then
      local nArrows, lastA = 0, nil
      for k = 1, #route - 1 do
        local p, q = route[k], route[k + 1]
        local x1, y1 = toPx(V, p.x, p.y)
        local x2, y2 = toPx(V, q.x, q.y)
        line(V, 0.88, 0.69, 0.29, 1, V.mini and 2 or 3, x1, y1, x2, y2)
        if p.z and nArrows < 12 then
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
              mark(V, "ra:" .. nArrows, ARROW_TEX, V.mini and 10 or 14, x1, y1, 1, 0.82, 0.2, 1, nil, dz > 0 and math.pi or 0)
            end
          end
        end
      end
    end
    if t then
      local px, py = toPx(V, t.pt.x, t.pt.y)
      if inView(V, px, py, 0) then mark(V, "target", I.MEDIA .. "wp_diamond", V.mini and 12 or 16, px, py, 1, 0.82, 0.2, 1, t.title) end
    end
    if e and not (V.mini and not V.full) then
      local px, py = toPx(V, e.x, e.y)
      local rpx = math.max(10, (e.r or 10) / scaleOf(V) * 2)
      mark(V, "ring", I.MEDIA .. "qg_ring_soft", math.min(rpx, 2000), px, py, 0.3, 0.8, 1, 0.5)
      mark(V, "you", I.MEDIA .. "disc", 10, px, py, 0.3, 0.85, 1, 1)
    end
    if e then
      local a = S.anchor
      local room = DG.RoomAt and DG.RoomAt(S.inst, e.x, e.y, e.z)
      foot = string.format("%sLast confirmed: %s - %.0f yd walked since (somewhere within ~%.0f yd)", room and room.name and ("In " .. room.name .. ". ") or "",
        tostring(a and a.why or "?"), S.moved or 0, e.r or 0) .. "\nIt moves only when something confirms where you are."
    else
      foot = "Where you are isn't known yet - it's picked up as you go:\na room, a boss, someone you talk to or loot."
    end
    -- the floor shown, in words
    if V.floorText then
      if not vz then V.floorText:SetText("")
      elseif V.vz and myZ and math.abs(V.vz - myZ) >= 3 then
        V.floorText:SetText(string.format("Floor %.0f yd %s yours", math.abs(V.vz - myZ), V.vz > myZ and "above" or "below"))
      elseif V.vz and not myZ then V.floorText:SetText(string.format("Floor at %.0f yd", V.vz))
      else V.floorText:SetText("Your floor") end
    end
    if V.title and V.title.SetText and S.name then V.title:SetText(S.name) end
  end
  if V.foot then V.foot:SetText(foot or "") end
  for k = V.nLines + 1, #V.lines do V.lines[k]:Hide() end
  for k = V.nButtons + 1, #V.buttons do V.buttons[k]:Hide(); V.buttons[k].onEnter, V.buttons[k].onClick = nil, nil end
  -- (an open boss card follows its boss: killed, led to, moved with the view)
  local card = V.card
  if card and card:IsShown() and card.boss and not card.busy then
    card.busy = true
    local cpx, cpy = toPx(V, card.boss.x, card.boss.y)
    pcall(DM.ShowBoss, card.boss, cpx, cpy, V)
    card.busy = nil
  end
  for p, tx in pairs(V.byPic) do
    if tx._used then tx._used = nil
    else tx:Hide(); V.byPic[p] = nil; V.free[#V.free + 1] = tx end
  end
  for _, m in pairs(V.marks) do if not m.used then m:Hide(); m.label:Hide() end end
end
DM.DrawView = draw
function DM.Draw() for _, V in pairs(views) do pcall(draw, V) end end

-- ------------------------------------------------------------------ building the views
local function newView(kind, frame, canvas)
  local V = { kind = kind, frame = frame, canvas = canvas, lines = {}, nLines = 0, marks = {}, buttons = {}, nButtons = 0,
    byPic = {}, free = {}, nPics = 0, zoom = 5, cx = 0, cy = 0, panX = 0, panY = 0 }
  views[kind] = V
  return V
end
-- the controls of a view you work with: floors, zoom, centre; the mouse - drag to pan, wheel to zoom
local function controls(V, bar)
  local zin = T.Button(bar, "+", 22, 20)
  local zout = T.Button(bar, "-", 22, 20)
  local mid = T.Button(bar, "Centre", 60, 20)
  local up = T.Button(bar, "Up", 40, 20)
  local down = T.Button(bar, "Down", 46, 20)
  local mine = T.Button(bar, "My floor", 70, 20)
  V.ctl = { zin = zin, zout = zout, mid = mid, up = up, down = down, mine = mine }
  zin:SetPoint("BOTTOMRIGHT", -10, 8)
  zout:SetPoint("RIGHT", zin, "LEFT", -4, 0)
  mid:SetPoint("RIGHT", zout, "LEFT", -4, 0)
  mine:SetPoint("RIGHT", mid, "LEFT", -12, 0)
  down:SetPoint("RIGHT", mine, "LEFT", -4, 0)
  up:SetPoint("RIGHT", down, "LEFT", -4, 0)
  zin:SetScript("OnClick", function() V.zoom = math.max(1, V.zoom - 1); draw(V) end)
  zout:SetScript("OnClick", function() V.zoom = math.min(#ZOOMS, V.zoom + 1); draw(V) end)
  mid:SetScript("OnClick", function() V.panX, V.panY = 0, 0; draw(V) end)
  local function step(dir)
    local S = DG.State()
    if not S then return end
    local e = DG.Estimate()
    local from = V.vz or (e and e.z)
    if not from then
      local L = DG.Levels(S.inst)
      from = L[1] and (dir > 0 and L[1] - 7 or L[#L] + 7)
    end
    local nz = from and DG.NextLevel(S.inst, from, dir)
    if nz then V.vz = nz + 2; draw(V) end
  end
  up:SetScript("OnClick", function() step(1) end)
  down:SetScript("OnClick", function() step(-1) end)
  mine:SetScript("OnClick", function() V.vz = nil; V.panX, V.panY = 0, 0; draw(V) end)
  V.floorText = T.Text(bar, 11, T.c.gold)
  V.floorText:SetPoint("RIGHT", up, "LEFT", -8, 0)
  local canvas = V.canvas
  canvas:EnableMouse(true)
  if canvas.EnableMouseWheel then canvas:EnableMouseWheel(true) end
  canvas:SetScript("OnMouseWheel", function(_, d)
    V.zoom = math.max(1, math.min(#ZOOMS, V.zoom - d))
    draw(V)
  end)
  -- (where you are is never set by hand: the mouse only moves the view)
  canvas:SetScript("OnMouseDown", function(self, which)
    if which ~= "LeftButton" then return end
    local s = self:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    mx, my = mx / s, my / s
    V.drag = { mx = mx, my = my, px = V.panX, py = V.panY }
  end)
  canvas:SetScript("OnMouseUp", function() V.drag = nil end)
  V.foot = T.Text(bar, 10, T.c.dim)
  V.foot:SetJustifyH("LEFT")
end

-- the world map: drawn over the game's map while you're in a dungeon
local function worldHost() return WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame) or nil end
local function buildWorld()
  if views.world then return views.world end
  local host = worldHost()
  if not host then return nil end
  local f = CreateFrame("Frame", "EverArrowDungeonWorldMap", host)
  f:SetAllPoints(host)
  if f.SetFrameLevel then f:SetFrameLevel((host:GetFrameLevel() or 1) + 100) end
  f:EnableMouse(true)                      -- (the game's map under it takes no clicks meanwhile)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetAllPoints(f)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local V = newView("world", f, canvas)
  V.W0, V.H0 = 1000, 660
  V.zoom = 3
  V.title = T.Text(f, 14, T.c.gold)
  V.title:SetPoint("TOPLEFT", 12, -10)
  -- (along the bottom: the words, the floors, the zoom)
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("BOTTOMLEFT"); bar:SetPoint("BOTTOMRIGHT"); bar:SetHeight(36)
  if bar.SetFrameLevel then bar:SetFrameLevel((f:GetFrameLevel() or 1) + 30) end
  local barBg = bar:CreateTexture(nil, "BACKGROUND")
  barBg:SetAllPoints(); barBg:SetColorTexture(0, 0, 0, 0.55)
  controls(V, bar)
  V.foot:SetPoint("LEFT", bar, "LEFT", 10, 0)
  V.foot:SetPoint("RIGHT", V.floorText, "LEFT", -12, 0)
  f.foot = V.foot
  -- "World map": the game's own map for now; back with "Dungeon map"
  local away = T.Button(f, "World map", 90, 20)
  away:SetPoint("TOPRIGHT", -10, -8)
  if away.SetFrameLevel then away:SetFrameLevel((f:GetFrameLevel() or 1) + 30) end
  local back = T.Button(WorldMapFrame, "Dungeon map", 100, 20)
  back:SetPoint("TOPRIGHT", host, "TOPRIGHT", -10, -8)
  if back.SetFrameLevel then back:SetFrameLevel((host:GetFrameLevel() or 1) + 110) end
  away:SetScript("OnClick", function() V.away = true; f:Hide(); back:Show() end)
  back:SetScript("OnClick", function() V.away = nil; back:Hide(); f:Show(); draw(V) end)
  back:Hide()
  V.away_btn, V.back = away, back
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
      -- (opened: on you, your floor)
      if not V.frame:IsShown() then V.vz, V.panX, V.panY = nil, 0, 0; V.frame:Show() end
      draw(V)
    end
  else
    V.frame:Hide(); V.back:Hide()
    if not open then V.away = nil end
    if V.card then V.card:Hide() end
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

-- the minimap: the same picture round you, no mouse (the minimap's own clicks go through)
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
  local known = V.full or (e and (e.r or 1e9) <= MINI_KNOWN)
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
  local W, H = 420, 360
  local f = T.Window("EverArrowDungeonMap", W + 20, H + 92, "Dungeon map", cfg())
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetSize(W, H)
  canvas:SetPoint("TOP", 0, -32)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local bg = canvas:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 0.88)
  local V = newView("window", f, canvas)
  V.W0, V.H0 = W, H
  V.title = f.title
  controls(V, f)
  V.foot:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", 2, -6)
  V.foot:SetPoint("RIGHT", canvas, "RIGHT", 0, 0)
  V.floorText:ClearAllPoints()
  V.floorText:SetPoint("BOTTOMLEFT", 10, 12)
  f.foot = V.foot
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
  V.frame:Show()
  draw(V)
end
function DM.Hide()
  for _, V in pairs(views) do
    if V.card then V.card:Hide() end
    if V.kind ~= "mini" then V.frame:Hide() end
  end
  if views.world and views.world.back then views.world.back:Hide() end
end
function DM.Frame() local V = DM.Main(); return V and V.frame end

-- ------------------------------------------------------------------ keeping them up to date (4 a second)
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, el)
  local dragging
  for _, V in pairs(views) do
    if V.drag then
      dragging = true
      local s = V.canvas:GetEffectiveScale()
      local mx, my = GetCursorPosition()
      V.panX, V.panY = V.drag.px + mx / s - V.drag.mx, V.drag.py + my / s - V.drag.my
    end
  end
  acc = acc + el
  if acc < (dragging and 0.03 or 0.25) then return end
  acc = 0
  if not DG.State() then
    if views.mini and views.mini.frame:IsShown() then views.mini.frame:Hide() end
    return
  end
  pcall(DM.SyncMini)
  for kind, V in pairs(views) do
    if kind ~= "mini" and V.frame:IsShown() then pcall(draw, V) end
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
      wipe(coverCache)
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
  if V and V.frame:IsShown() then
    DM.Hide()
    if V.kind == "world" and WorldMapFrame and WorldMapFrame:IsShown() then
      if ToggleWorldMap then pcall(ToggleWorldMap) else WorldMapFrame:Hide() end
    end
  else
    DM.Show()
  end
end)
