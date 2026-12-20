-- EverArrow: the dungeon map - the instance's rooms as the game's own minimap draws them (Rooms.lua, r80; user
-- 2026-12-19: "update landmark mode to look better, with actual maps"), the walking map's edges where there's no
-- room picture (open caves, the Deadmines' cove), the way to your target, where you're taken to be (with how far off
-- it may be) and the room it's in, the bosses, and the target (user 2026-12-14: "Add position tracking for dungeon,
-- using our navmesh and questicus maps"). The game gives no position inside: Dungeon.lua picks it up as you go;
-- right-click where you are only to correct it. Your floor is drawn bright, the others dim. Opens by itself in a
-- dungeon (off in /everarrow dmap auto), else /everarrow dmap. North is up.
local I = EverArrow
local T = I.T
local DG = I.Dungeon
local DM = {}
I.DungeonMap = DM

local W, H = 420, 360
local MAX_PICS = 500
local ZOOMS = { 0.5, 0.75, 1, 1.5, 2, 3 }     -- yards per pixel
local MAX_LINES = 1400
local CELL = 40                              -- yards: the edges' grid
local function cfg()
  I.db.dmap = type(I.db.dmap) == "table" and I.db.dmap or {}
  return I.db.dmap
end

local f, canvas, lines, nLines, marks, nPics
local byPic, free = {}, {}                    -- [room picture] = texture; textures not in use
local view = { cx = 0, cy = 0, zoom = 3, panX = 0, panY = 0 }
local outlines = {}                           -- [inst] = edges (NavMesh M.Outline), once per instance

local function scale() return ZOOMS[view.zoom] or 1 end
-- world (x north, y west) -> canvas pixels from its centre (right = east, up = north)
local function toPx(x, y)
  local s = scale()
  return -(y - view.cy) / s + view.panX, (x - view.cx) / s + view.panY
end
local function toWorld(px, py)
  local s = scale()
  return view.cx + (py - view.panY) * s, view.cy - (px - view.panX) * s
end
DM.ToPx, DM.ToWorld = toPx, toWorld

local function line(r, g, b, a, w, x1, y1, x2, y2)
  nLines = nLines + 1
  local l = lines[nLines]
  if not l then
    l = canvas:CreateLine(nil, "ARTWORK")
    lines[nLines] = l
  end
  l:SetColorTexture(r, g, b, a)
  l:SetThickness(w)
  l:SetStartPoint("CENTER", canvas, x1, y1)
  l:SetEndPoint("CENTER", canvas, x2, y2)
  l:Show()
end
local function mark(key, tex, size, x, y, r, g, b, a, text)
  local m = marks[key]
  if not m then
    m = canvas:CreateTexture(nil, "OVERLAY")
    m.label = canvas:CreateFontString(nil, "OVERLAY")
    m.label:SetFont(T.FONT, 10, "OUTLINE")
    marks[key] = m
  end
  m:SetTexture(tex)
  m:SetSize(size, size)
  m:SetVertexColor(r, g, b, a or 1)
  m:ClearAllPoints()
  m:SetPoint("CENTER", canvas, "CENTER", x, y)
  m:Show()
  m.label:SetText(text or "")
  m.label:ClearAllPoints()
  m.label:SetPoint("TOP", m, "BOTTOM", 0, -1)
  m.label:SetShown(text ~= nil)
  m.used = true
end

local function inView(px, py, m) m = m or 20 return math.abs(px) <= W / 2 + m and math.abs(py) <= H / 2 + m end

-- one room picture: its texture box is the turned picture's upright bounding box, and its 4 corners' texture
-- coords put the picture in it turned (affine SetTexCoord - no SetRotation, which only turns the image inside an
-- upright box, scaled down); what falls outside the picture is clamped to clear
local function pic(p, px, py, s, same)
  if nPics >= MAX_PICS then return end
  nPics = nPics + 1
  local tx = byPic[p]
  if not tx then
    tx = table.remove(free) or canvas:CreateTexture(nil, "BORDER")
    byPic[p] = tx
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
    if tx.SetDrawLayer then tx:SetDrawLayer("BORDER", same and 3 or 0) end
    if tx.SetDesaturated then tx:SetDesaturated(not same) end
    tx:SetVertexColor(same and 1 or 0.6, same and 1 or 0.6, same and 1 or 0.7, same and 1 or 0.4)
    tx._same = same
  end
  tx:ClearAllPoints()
  tx:SetPoint("CENTER", canvas, "CENTER", px, py)
  tx:Show()
end
-- the rooms in view; your floor (where you're taken to be) first - bright and on top
local function drawRooms(S, ez)
  local R = DG.Rooms and DG.Rooms(S.inst)
  if not R then return false end
  local s = scale()
  for pass = 1, 2 do
    for _, g in ipairs(R.groups) do
      local same = not ez or (ez >= g.z0 - 4 and ez <= g.z1 + 2)
      if (pass == 1) == same then
        for _, p in ipairs(g.pics) do
          local px, py = toPx(p.x, p.y)
          if inView(px, py, math.max(p.w, p.h) / s) then pic(p, px, py, s, same) end
        end
      end
    end
  end
  return true
end
-- the walking map's cells a room picture covers (its edges aren't drawn there: the picture shows the walls)
local function covered(inst)
  local R = DG.Rooms and DG.Rooms(inst)
  local out = {}
  if not R then return out end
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
  return out
end

function DM.Draw()
  if not (f and f:IsShown()) then return end
  local S = DG.State()
  nLines, nPics = 0, 0
  for _, m in pairs(marks) do m.used = nil end
  if not S then
    f.foot:SetText("Not in a dungeon.")
  else
    local e = DG.Estimate()
    local t = DG.Target()
    -- (centred on you; not known yet: on the target, else the place's middle)
    local c = e or (t and t.pt)
    local Mh = I.Mesh
    local edges = outlines[S.inst]
    if edges == nil and Mh and Mh.Outline and Mh.Has and Mh.Has(S.inst) and not I.InCombat() then
      local ok, o = pcall(Mh.Outline, S.inst)
      edges = ok and o or false
      -- (in cells of CELL yards, so a draw looks only at the edges in view: Naxxramas has ~96,000)
      if edges then
        local grid = {}
        for k, ed in ipairs(edges) do
          local c = math.floor((ed[1] + ed[4]) / 2 / CELL) * 100000 + math.floor((ed[2] + ed[5]) / 2 / CELL)
          local l = grid[c]
          if not l then l = {}; grid[c] = l end
          l[#l + 1] = k
        end
        edges.grid = grid
        edges.cover = covered(S.inst)
      end
      outlines[S.inst] = edges
      if edges and not c then
        local sx, sy, n = 0, 0, 0
        for _, ed in ipairs(edges) do sx, sy, n = sx + ed[1], sy + ed[2], n + 1 end
        if n > 0 then outlines[S.inst].mid = { x = sx / n, y = sy / n } end
      end
    end
    c = c or (edges and edges.mid)
    if c then view.cx, view.cy = c.x, c.y end
    local ez = e and e.z
    -- the rooms, as the game's minimap draws them
    local hasRooms = drawRooms(S, ez)
    -- the place's edges: your level bright, the ones above and below faint (not where a room picture shows it)
    if edges and edges.grid then
      -- (the cells the view covers: half its size in yards each way from the middle, and the pan)
      local x0, y0 = toWorld(0, 0)
      local half = (math.max(W, H) / 2 + 30) * scale()
      for cx = math.floor((x0 - half) / CELL), math.floor((x0 + half) / CELL) do
        for cy = math.floor((y0 - half) / CELL), math.floor((y0 + half) / CELL) do
          local cell = cx * 100000 + cy
          for _, k in ipairs((not (edges.cover and edges.cover[cell])) and edges.grid[cell] or {}) do
            if nLines >= MAX_LINES then break end
            local ed = edges[k]
            local x1, y1 = toPx(ed[1], ed[2])
            local x2, y2 = toPx(ed[4], ed[5])
            if inView(x1, y1) and inView(x2, y2) then
              local same = not ez or math.abs((ed[3] + ed[6]) / 2 - ez) < 6
              if same then line(0.85, 0.72, 0.5, 0.9, 1.5, x1, y1, x2, y2)
              else line(0.55, 0.55, 0.6, 0.3, 1, x1, y1, x2, y2) end
            end
          end
        end
      end
    elseif not hasRooms and (edges == false or not (Mh and Mh.Has and Mh.Has(S.inst))) then
      f.foot:SetText("No walking map for this place.")
    end
    -- the bosses and named elites (ForeverDB: rank 3, or an elite with one spawn) - landmarks to say "I'm here" by
    local ix = DG.Index and DG.Index(S.inst)
    local db = I.Data.db
    if ix and db and db.npc then
      local nb = 0
      for name, list in pairs(ix.c) do
        local p = list[1]
        local id = p and tonumber(p.key:sub(2))
        local rec = id and db.npc[id]
        -- (a boss, or a named elite: one spawn of its own)
        if rec and (rec[5] == 3 or ((rec[5] or 0) >= 1 and #list == 1)) and nb < 30 then
          local px, py = toPx(p.x, p.y)
          if inView(px, py, 0) then
            nb = nb + 1
            mark("b" .. nb, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", 12, px, py, 1, 1, 1, 0.8, name)
          end
        end
      end
    end
    -- the way: walked part faint, the rest gold
    local route = DG.Route()
    if route then
      for k = 1, #route - 1 do
        local p, q = route[k], route[k + 1]
        local x1, y1 = toPx(p.x, p.y)
        local x2, y2 = toPx(q.x, q.y)
        local ahead = not e or not e.k or k >= e.k
        if ahead then line(0.88, 0.69, 0.29, 1, 3, x1, y1, x2, y2) else line(0.88, 0.69, 0.29, 0.3, 2, x1, y1, x2, y2) end
      end
    end
    if t then
      local px, py = toPx(t.pt.x, t.pt.y)
      if inView(px, py, 0) then mark("target", I.MEDIA .. "wp_diamond", 16, px, py, 1, 0.82, 0.2, 1, t.title) end
    end
    if e then
      local px, py = toPx(e.x, e.y)
      local rpx = math.max(10, (e.r or 10) / scale() * 2)
      mark("ring", I.MEDIA .. "qg_ring_soft", rpx, px, py, 0.3, 0.8, 1, 0.5)
      mark("you", I.MEDIA .. "disc", 10, px, py, 0.3, 0.85, 1, 1)
      local a = S.anchor
      local room = DG.RoomAt and DG.RoomAt(S.inst, e.x, e.y, e.z)
      f.foot:SetText(string.format("%sLast known: %s - %.0f yd moved since (within ~%.0f yd)", room and room.name and ("In " .. room.name .. ". ") or "",
        tostring(a and a.why or "?"), S.moved or 0, e.r or 0) .. "\nPicked up as you go; right-click to correct it.")
    elseif S then
      f.foot:SetText("Where you are isn't known yet - it's picked up as you go (a room, a boss, someone you pass).\nOr right-click on the map where you are.")
    end
    if f.title and f.title.SetText and S.name then f.title:SetText(S.name) end
  end
  for k = nLines + 1, #lines do lines[k]:Hide() end
  for p, tx in pairs(byPic) do
    if tx._used then tx._used = nil
    else tx:Hide(); byPic[p] = nil; free[#free + 1] = tx end
  end
  for _, m in pairs(marks) do if not m.used then m:Hide(); m.label:Hide() end end
end

local function build()
  if f then return f end
  local store = cfg()
  f = T.Window("EverArrowDungeonMap", W + 20, H + 92, "Dungeon map", store)
  canvas = CreateFrame("Frame", nil, f)
  canvas:SetSize(W, H)
  canvas:SetPoint("TOP", 0, -32)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local bg = canvas:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.04, 0.03, 0.88)
  lines, nLines, marks, nPics = {}, 0, {}, 0
  f.foot = T.Text(f, 10, T.c.dim)
  f.foot:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", 2, -6)
  f.foot:SetPoint("RIGHT", canvas, "RIGHT", 0, 0)
  f.foot:SetJustifyH("LEFT")
  local zin = T.Button(f, "+", 22, 20); zin:SetPoint("BOTTOMRIGHT", -10, 8)
  local zout = T.Button(f, "-", 22, 20); zout:SetPoint("RIGHT", zin, "LEFT", -4, 0)
  local mid = T.Button(f, "Centre", 60, 20); mid:SetPoint("RIGHT", zout, "LEFT", -4, 0)
  zin:SetScript("OnClick", function() view.zoom = math.max(1, view.zoom - 1); DM.Draw() end)
  zout:SetScript("OnClick", function() view.zoom = math.min(#ZOOMS, view.zoom + 1); DM.Draw() end)
  mid:SetScript("OnClick", function() view.panX, view.panY = 0, 0; DM.Draw() end)
  canvas:EnableMouse(true)
  if canvas.EnableMouseWheel then canvas:EnableMouseWheel(true) end
  canvas:SetScript("OnMouseWheel", function(_, d)
    view.zoom = math.max(1, math.min(#ZOOMS, view.zoom - d))
    DM.Draw()
  end)
  -- left-drag: move the view; right-click: "I'm here"
  local drag
  canvas:SetScript("OnMouseDown", function(self, button)
    local s = self:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    mx, my = mx / s, my / s
    local cx, cy = self:GetCenter()
    if button == "RightButton" then
      DM.Here(mx - cx, my - cy)
    else
      drag = { mx = mx, my = my, px = view.panX, py = view.panY }
    end
  end)
  canvas:SetScript("OnMouseUp", function() drag = nil end)
  local acc = 0
  f:SetScript("OnUpdate", function(_, el)
    if drag then
      local s = canvas:GetEffectiveScale()
      local mx, my = GetCursorPosition()
      view.panX, view.panY = drag.px + mx / s - drag.mx, drag.py + my / s - drag.my
    end
    acc = acc + el
    if acc < (drag and 0.03 or 0.25) then return end
    acc = 0
    DM.Draw()
  end)
  f:SetScript("OnShow", function() DM.Draw() end)
  f:Hide()
  return f
end

-- you're here: px, py from the canvas' centre
function DM.Here(px, py)
  local S = DG.State()
  if not S then return false end
  local x, y = toWorld(px, py)
  -- (the floor: the one nearest the height you were taken to be at, else the lowest)
  local z
  local Mh = I.Mesh
  local e = DG.Estimate()
  if Mh and Mh.Candidates then
    local ok, cands = pcall(Mh.Candidates, S.inst, x, y, nil, 4)
    for _, c in ipairs(ok and cands or {}) do
      local hz = Mh.HeightAt(c[2], c[3], x, y) or c[2].cz[c[3]]
      if e and e.z then
        if not z or math.abs(hz - e.z) < math.abs(z - e.z) then z = hz end
      elseif not z or hz < z then z = hz end
    end
  end
  DG.SetAnchor(x, y, z, 5, "you showed it on the map")
  view.panX, view.panY = 0, 0
  DM.Draw()
  return true
end

function DM.Show() build(); f:Show(); DM.Draw() end
function DM.Hide() if f then f:Hide() end end
function DM.Frame() return f end

-- opens by itself in a dungeon, closes outside
I:On("PLAYER_ENTERING_WORLD", function()
  I.After(2.5, function()
    local S = DG.State()
    if S then
      -- (raids' walking maps are big - Naxxramas ~96,000 edges, a third of a second to draw up: by hand only)
      if cfg().auto ~= false and S.kind ~= "raid" then DM.Show() end
    else
      DM.Hide()
      wipe(outlines)                            -- (a raid's edges are ~10 MB: not kept outside)
    end
  end)
end)
I:On("IN_DUNGEON", function() if f and f:IsShown() then DM.Draw() end end)

I:Command("dmap", "the dungeon map (inside a dungeon); 'auto' turns opening it by itself on / off", function(arg)
  if arg == "auto" then
    cfg().auto = cfg().auto == false
    I:Print("Dungeon map opens by itself in dungeons: " .. (cfg().auto ~= false and "on" or "off"))
    return
  end
  if f and f:IsShown() then DM.Hide() else DM.Show() end
end)
