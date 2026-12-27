-- EverArrow in EllesmereUI's Unlock Mode (user 2026-12-08: the arrow, the heads up, the step card and the
-- objective pop-up movable "in both layout mode and elle's unlock mode"). Only EllesmereUI's documented
-- API (AddOns\EllesmereUI\PLUGINS_API.md): EllesmereUI.MakeUnlockElement, :RegisterUnlockElements(list,
-- "EverArrow"), :RegisterUnlockModeListener("EverArrow", fn). Every call is checked and pcall'd; nothing
-- happens without EllesmereUI. Spots are kept where EverArrow keeps them (its layout mode uses the same).
local I = EverArrow
local E = {}
I.Ellesmere = E
local FOLDER = "EverArrow"

local function EUI()
  if rawget(_G, "EUI_CLIENT_BLOCKED") then return nil end
  local e = rawget(_G, "EllesmereUI")
  return type(e) == "table" and e or nil
end
function E.On() return EUI() ~= nil end

-- the real frame of each element, built when it isn't there yet
local FRAMES = {
  panel = function() return I.Panel.On() and I.Panel.Style() ~= "feet" and I.Panel.Frame() or nil end,
  arrow = function() return I.Track.Frame and I.Track.Frame() or _G.EverArrowArrow end,
  guide = function() return I.Guide.Frame and I.Guide.Frame() or _G.EverArrowGuide end,
  headsup = function() return I.HeadsUp.Frame() end,
  popup = function() return I.Objectives.PopupFrame() end,
}

local function sizeOf(el)
  if el.size then return el.size() end
  return el.w, el.h
end

-- ------------------------------------------------------------------ options (Plugin API)
-- EverArrow's section in EllesmereUI's options: the arrow and the heads up (the cog of their Unlock
-- Mode movers opens these pages)
local function W() local e = EUI(); return e and e.Widgets end
local function row(fn, ...)
  if type(fn) ~= "function" then return 0 end
  local ok, _, h = pcall(fn, ...)
  return ok and (tonumber(h) or 30) or 0
end
local function arrowLook() if I.Menu and I.Menu.ApplyLook then pcall(I.Menu.ApplyLook, I.Menu) end end
local pages = {}
pages.Arrow = function(parent, y)
  local w, a = W(), I.db.arrow
  local shapes, order = {}, {}
  for i, name in ipairs(I.Track.ARROWS) do shapes[i] = name; order[i] = i end
  y = y - row(w.SectionHeader, w, parent, "Arrow", y)
  local how, horder = {}, {}
  for i, s in ipairs(I.Panel.STYLES) do how[s.id] = s.label; horder[i] = s.id end
  y = y - row(w.Dropdown, w, parent, "Arrow and steps", y, how, function() return I.Panel.Style() end, function(v) I.Panel.SetStyle(v) end, horder)
  y = y - row(w.Toggle, w, parent, "Show the arrow", y, function() return a.shown ~= false end, function(v) a.shown = v; arrowLook() end)
  y = y - row(w.Dropdown, w, parent, "Shape", y, shapes, function() return a.style or 1 end, function(v) a.style = v; arrowLook() end, order)
  y = y - row(w.Slider, w, parent, "Size", y, 0.6, 2.5, 0.05, function() return a.scale or 1 end, function(v) a.scale = v; arrowLook() end)
  y = y - row(w.Toggle, w, parent, "Lock it in place", y, function() return I.Panel.Locked() end, function(v) I.Panel.SetLocked(nil, v) end)
  y = y - row(w.SectionHeader, w, parent, "Leading", y)
  y = y - row(w.WideButton, w, parent, "Lead again (what you stopped)", y, function() I:Resume() end)
  y = y - row(w.WideButton, w, parent, "All EverArrow settings", y, function()
    local e = EUI()
    if e and e.Toggle then pcall(e.Toggle, e) end
    if I.Menu then I.Menu:Open() end
  end)
  return math.abs(y)
end
pages["Heads up"] = function(parent, y)
  local w, H = W(), I.HeadsUp
  local h = H.Cfg()
  local function upd() H:Refresh() end
  y = y - row(w.SectionHeader, w, parent, "Heads up", y)
  y = y - row(w.Toggle, w, parent, "Show the heads up", y, function() return h.shown ~= false end, function(v) h.shown = v; upd() end)
  y = y - row(w.SectionHeader, w, parent, "What it shows", y)
  for _, it in ipairs(H.PARTS) do
    y = y - row(w.Toggle, w, parent, it[2], y, function() return h[it[1]] ~= false end, function(v) h[it[1]] = v; upd() end)
  end
  y = y - row(w.Slider, w, parent, "Size", y, 0.6, 2, 0.05, function() return h.scale or 1 end, function(v) h.scale = v; upd() end)
  y = y - row(w.Toggle, w, parent, "Lock it in place", y, function() return I.Panel.Locked("headsup") end, function(v) I.Panel.SetLocked("headsup", v) end)
  y = y - row(w.WideButton, w, parent, "Reset the heads up", y, function() h.scale, h.at = 1, nil; H:Refresh() end)
  return math.abs(y)
end
-- (the page Questicus had in EllesmereUI's window: Highlights are EverArrow's now - request R-4)
pages.Highlights = function(parent, y)
  local w, G = W(), I.Glow
  local L = I.L
  y = y - row(w.SectionHeader, w, parent, L["Highlights"], y)
  y = y - row(w.Toggle, w, parent, L["Highlights on"], y, function() return G.cfg().on end, function(v) G.SetOn(v) end)
  y = y - row(w.Slider, w, parent, L["Fade out when this close"], y, 0, 10, 0.5,
    function() return G.cfg().fadeNear or 2 end, function(v) G.cfg().fadeNear = v end)
  y = y - row(w.Slider, w, parent, L["Fade in from"], y, 0, 40, 1,
    function() return G.cfg().fadeFar or 0 end, function(v) G.cfg().fadeFar = v end)
  y = y - row(w.WideButton, w, parent, L["All highlight settings"], y, function() G.ShowSettings() end)
  return math.abs(y)
end
local PAGE_ORDER = { "Arrow", "Heads up", "Highlights" }
function E.RegisterPlugin()
  local e = EUI()
  if E.plugin ~= nil or not (e and e.RegisterPlugin) then return end
  local ok, done = pcall(e.RegisterPlugin, FOLDER, {
    label = "EverArrow",
    modules = { {
      key = "EverArrow", title = "EverArrow",
      description = "One pathfinding arrow for every target: the arrow, the heads up and where they sit, and the highlights on ore, herbs and quest objects.",
      pages = PAGE_ORDER,
      buildPage = function(name, parent, yOffset)
        local fn = pages[name]
        local ok2, h = pcall(fn or function() return 0 end, parent, yOffset or 0)
        return ok2 and h or 0
      end,
    } },
  })
  E.plugin = (ok and done ~= false) and true or false
end

local registered
function E.Register()
  local e = EUI()
  local LM = I.Layout
  if registered or not (e and e.RegisterUnlockElements and e.MakeUnlockElement and LM and LM.ELEMS) then return end
  registered = true
  pcall(E.RegisterPlugin)
  local moduleKey
  if E.plugin and e.GetPluginModuleKey then
    local ok, k = pcall(e.GetPluginModuleKey, FOLDER, "EverArrow")
    if ok and type(k) == "string" then moduleKey = k end
  end
  local list = {}
  for i, el in ipairs(LM.ELEMS) do
    local getF = FRAMES[el.key] or el.frame
    local opts = {
      key = "EverArrow_" .. el.key,
      label = "EverArrow: " .. el.label,
      group = "EverArrow",
      order = i,
      noInitHook = true,               -- (EverArrow places its frames itself)
      getFrame = function() local ok, f = pcall(getF); return ok and f or nil end,
      getSize = function() return sizeOf(el) end,
      isHidden = function() return el.hidden and el.hidden() or el.gone and el.gone() or false end,
      loadPos = function()
        local at = el.get()
        if not (at and at[1]) then return nil end
        return { point = at[1], relPoint = at[1], x = at[2] or 0, y = at[3] or 0 }
      end,
      savePos = function(_, point, relPoint, x, y)
        if not point then return end
        local ok, f = pcall(getF)
        f = ok and f or nil
        if f then
          -- put it there, then keep the spot the way EverArrow keeps every spot moved in its layout mode
          pcall(function()
            f:ClearAllPoints()
            f:SetPoint(point, UIParent, relPoint or point, x or 0, y or 0)
          end)
          local s = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
          local left, top = f:GetLeft(), f:GetTop()
          if left and top then
            local sc = el.scale() or 1
            el.set({ "TOPLEFT", left * s / sc, (top * s - (UIParent:GetHeight() or 900)) / sc })
            return
          end
        end
        el.set({ point, x or 0, y or 0 })
      end,
      clearPos = function() el.set(nil) end,
      applyPos = function()
        if not LM.Apply then return end
        -- (the arrow stays put while its example is up - here you are moving that very example)
        local p = I.Track.preview
        if el.key == "arrow" then I.Track.preview = nil end
        pcall(LM.Apply, el)
        I.Track.preview = p
      end,
      elementOptions = (moduleKey and (el.key == "arrow" or el.key == "headsup" or el.key == "panel"))
        and { module = moduleKey, page = el.key == "headsup" and "Heads up" or "Arrow" } or nil,
    }
    local ok, made = pcall(e.MakeUnlockElement, opts)
    list[#list + 1] = (ok and type(made) == "table") and made or opts
  end
  pcall(e.RegisterUnlockElements, e, list, FOLDER)
  -- while Unlock Mode is open: everything with an example on it, so you see what you move
  if e.RegisterUnlockModeListener then
    pcall(e.RegisterUnlockModeListener, e, FOLDER, function(active)
      E.unlock = active and true or nil
      if active then
        if I.Layout:Active() then I.Layout:Leave() end
        if I.Track.Preview then pcall(I.Track.Preview, I.Track, true) end
        if I.Guide and I.Guide.Preview then pcall(I.Guide.Preview, I.Guide, true) end
        LM.PreviewExtras(true)
      else
        if I.Guide and I.Guide.Preview then pcall(I.Guide.Preview, I.Guide, false) end
        if I.Track.Preview then pcall(I.Track.Preview, I.Track, false) end
        LM.PreviewExtras(false)
        for _, el in ipairs(LM.ELEMS) do if LM.Apply then pcall(LM.Apply, el) end end
      end
    end)
  end
end

-- EllesmereUI loads before or after EverArrow: try at login and once more a little later
I:On("PLAYER_LOGIN", function() I.After(2, function() pcall(E.Register) end) end)
I:On("ADDON_LOADED", function(name) if name == "EllesmereUI" then I.After(1, function() pcall(E.Register) end) end end)
