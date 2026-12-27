-- EverArrow: a mage in your party can open portals (audit 2026-12-26). Which ones he has, no addon can see: you tick them, and your way may use
-- them while a mage is in the group. Ticks go when the group ends.
local I = EverArrow
local T, L = I.T, I.L
local TR = I.Travel
local M = {}
I.Portals = M

-- the mages' portals: the teleport to the same city (ForeverDB's place is that one's), the city, its zone's map
M.CITIES = {
  { spell = 3567, map = 1454, name = "Orgrimmar", side = "H" }, { spell = 3563, map = 1458, name = "Undercity", side = "H" }, { spell = 3566, map = 1456, name = "Thunder Bluff", side = "H" },
  { spell = 3561, map = 1453, name = "Stormwind", side = "A" }, { spell = 3562, map = 1455, name = "Ironforge", side = "A" }, { spell = 3565, map = 1457, name = "Darnassus", side = "A" },
}
local function cityName(c)
  local ok, info = pcall(C_Map and C_Map.GetMapInfo or error, c.map)
  return ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" and info.name or c.name
end
M.Name = cityName
local function ticks() local c = I.char; if not c then return {} end; if type(c.portals) ~= "table" then c.portals = {} end; return c.portals end
-- a mage in your group besides you -> his name (or true)
function M.Mage()
  if not (IsInGroup and IsInGroup()) then return nil end
  local raid = IsInRaid and IsInRaid()
  for k = 1, raid and 40 or 4 do
    local u = (raid and "raid" or "party") .. k
    local okE, there = pcall(UnitExists, u)
    if okE and not I.Secret(there) and there then
      local okC, _, class = pcall(UnitClass, u)
      local okS, me = pcall(UnitIsUnit or error, u, "player")
      if okS and I.Secret(me) then me = false end
      if okC and not I.Secret(class) and class == "MAGE" and not (okS and me) then
        local okN, n = pcall(UnitName, u)
        return okN and type(n) == "string" and not I.Secret(n) and n or true
      end
    end
  end
end
-- (Travel.lua: the ones to count on now)
function M.List()
  local out, any = {}, next(ticks())
  if not any then return out end
  local who = M.Mage()
  if not who then return out end
  for _, c in ipairs(M.CITIES) do if ticks()[c.spell] and c.side == I.player.faction then out[#out + 1] = { spell = c.spell, name = cityName(c), who = who } end end
  return out
end
local function again() if I.Guide:Active() and not I.OnTaxi() then I.Guide:Replan() elseif I.Track:Current() then I.Providers.Relead() end end
I:On("GROUP_LEFT", function()
  local had = I.char and next(ticks()) ~= nil
  if I.char then I.char.portals = nil end
  -- (a way that counted on one is worked out again)
  if had and I.ready then pcall(again) end
end)

local win
function M.Toggle()
  if not win then
    win = T.Window("EverArrowPortals", 300, 210, L["Portals of your party's mage"])
    win:SetFrameStrata("FULLSCREEN_DIALOG")          -- (over the settings window, whose button opens it)
    local n = T.Text(win, 11, T.c.dim); n:SetPoint("TOPLEFT", 14, -36); n:SetWidth(272); n:SetWordWrap(true); n:SetJustifyH("LEFT")
    win.note = n
    win.checks = {}
    local y = -84
    for _, c in ipairs(M.CITIES) do
      if c.side == I.player.faction then
        local b = T.Check(win, cityName(c), function() return ticks()[c.spell] == true end, function(on) ticks()[c.spell] = on and true or nil; again() end)
        b:SetPoint("TOPLEFT", 16, y)
        y = y - 28
        win.checks[#win.checks + 1] = b
      end
    end
    win:Hide()
  end
  if win:IsShown() then win:Hide() return end
  win.note:SetText(M.Mage() and L["Tick the portals your mage can open: your way may use them. They are forgotten when you leave the group."]
    or L["No mage in your group now. What you tick counts while one is, and is forgotten when you leave the group."])
  for _, b in ipairs(win.checks) do if b.Refresh then b:Refresh() end end
  win:Show()
end
I:Command("portals", "tick the portals your party's mage can open", function() M.Toggle() end)
