-- EverArrow: the dungeon map - the instance's walking map drawn from its edges (walls, ledges), the way to your
-- target, where you're taken to be (with how far off it may be), the bosses, and the target (user 2026-12-14: "Add
-- position tracking for dungeon, using our navmesh and questicus maps"). The game gives no position inside, so
-- right-click where you are and EverArrow goes from there (Dungeon.lua). Opens by itself in a dungeon (off in
-- /everarrow dmap auto), else /everarrow dmap. North is up.
local I = EverArrow
local T = I.T
local DG = I.Dungeon
local DM = {}
I.DungeonMap = DM

local W, H = 340, 300
local ZOOMS = { 0.5, 0.75, 1, 1.5, 2, 3 }     -- yards per pixel
local MAX_LINES = 1400
local CELL = 40                              -- yards: the edges' grid
local function cfg()
  I.db.dmap = type(I.db.dmap) == "table" and I.db.dmap or {}
  return I.db.dmap
end

local f, canvas, lines, nLines, marks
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

function DM.Draw()
  if not (f and f:IsShown()) then return end
  local S = DG.State()
  nLines = 0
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
    -- the place's edges: your level bright, the ones above and below faint
    if edges and edges.grid then
      -- (the cells the view covers: half its size in yards each way from the middle, and the pan)
      local x0, y0 = toWorld(0, 0)
      local half = (math.max(W, H) / 2 + 30) * scale()
      for cx = math.floor((x0 - half) / CELL), math.floor((x0 + half) / CELL) do
        for cy = math.floor((y0 - half) / CELL), math.floor((y0 + half) / CELL) do
          for _, k in ipairs(edges.grid[cx * 100000 + cy] or {}) do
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
    elseif edges == false or not (Mh and Mh.Has and Mh.Has(S.inst)) then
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
      f.foot:SetText(string.format("Last known: %s - %.0f yd moved since (within ~%.0f yd)\nRight-click where you are to set it.", tostring(a and a.why or "?"), S.moved or 0, e.r or 0))
    elseif S then
      f.foot:SetText("Where you are isn't known yet: right-click on the map where you are.")
    end
  end
  for k = nLines + 1, #lines do lines[k]:Hide() end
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
  bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.45)
  lines, nLines, marks = {}, 0, {}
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
