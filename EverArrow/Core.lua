-- EverArrow: core namespace, saved variables, events, player info, helpers.
-- One pathfinding system for anything that sets a target: the game's own map pin and tracked quest,
-- TomTom-style waypoints (Questie and others), Questicus, EyeKneed, or any addon through EverArrow:SetTarget.
-- It finds the way (round walls, along known ground, with flights, boats and your hearthstone), points
-- an arrow, draws the line on the world map and the minimap and marks the spot in the world.
local ADDON = ...
local I = {}
_G.EverArrow = I
I.name = ADDON or "EverArrow"
I.version = "0.6.100"
I.REV = 122
I.MEDIA = "Interface\\AddOns\\EverArrow\\Media\\"

-- WoW 12 "secret" values (GUIDs / names in some situations): never touch them as strings
function I.Secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) or false end
function I.ParseGUID(guid)
  if type(guid) ~= "string" or I.Secret(guid) then return end
  local ok, kind, _, _, _, _, id = pcall(strsplit, "-", guid)
  if not ok or I.Secret(kind) then return end
  return kind, tonumber(id)
end
function I.UnitGUID(unit)
  if not UnitGUID then return end
  local ok, g = pcall(UnitGUID, unit)
  if ok and not I.Secret(g) then return g end
end
-- "c123" / "o123" for the npc / object a unit is, or nil
function I.UnitKey(unit)
  local kind, id = I.ParseGUID(I.UnitGUID(unit))
  if not id then return end
  if kind == "Creature" or kind == "Vehicle" then return "c" .. id end
  if kind == "GameObject" then return "o" .. id end
end
function I.OnTaxi() return UnitOnTaxi and UnitOnTaxi("player") and true or false end
function I.InCombat() return InCombatLockdown and InCombatLockdown() and true or false end

-- ------------------------------------------------------------------ events
local ev = CreateFrame("Frame")
local handlers = {}
I.FORBIDDEN_EVENTS = { COMBAT_LOG_EVENT_UNFILTERED = true, COMBAT_LOG_EVENT = true }
function I:On(event, fn)
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
    -- (our own messages start with "IN_"; anything else is a game event - never one this client forbids addons:
    -- registering it raises "tried to call UNKNOWN()" even inside pcall, T-0022)
    if event:sub(1, 3) ~= "IN_" and not I.FORBIDDEN_EVENTS[event] then pcall(ev.RegisterEvent, ev, event) end
  end
  list[#list + 1] = fn
end
function I:Fire(event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then I:Debug("error in " .. event .. ": " .. tostring(err)) end
  end
end
ev:SetScript("OnEvent", function(_, event, ...) I:Fire(event, ...) end)

function I.After(sec, fn)
  if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end
end
-- run fn once, `sec` after the first call with this key
local pending = {}
function I.Throttle(key, sec, fn)
  if pending[key] then return end
  pending[key] = true
  I.After(sec, function() pending[key] = nil; fn() end)
end

-- ------------------------------------------------------------------ output
function I:Print(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff4fd1c5Ever|r|cffe0b04aArrow|r: " .. tostring(msg)) end
end
function I:Debug(msg)
  if EverArrowDB and EverArrowDB.debug then I:Print("|cff888888" .. tostring(msg) .. "|r") end
end
function I.Money(c)
  c = math.floor((tonumber(c) or 0) + 0.5)
  -- (the game's own coin icons when it offers them)
  local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  if f then
    local ok, str = pcall(f, c)
    if ok and type(str) == "string" and not I.Secret(str) then return str end
  end
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = "|cffffd700" .. g .. "g|r" end
  if s > 0 then out[#out + 1] = "|cffc7c7cf" .. s .. "s|r" end
  if k > 0 or #out == 0 then out[#out + 1] = "|cffeda55f" .. k .. "c|r" end
  return table.concat(out, " ")
end
function I.Yards(d)
  if not d then return "" end
  if d >= 1000 then return ("%.1fk yd"):format(d / 1000) end
  return ("%d yd"):format(math.floor(d + 0.5))
end
function I.Time(sec)
  sec = math.floor((sec or 0) + 0.5)
  if sec >= 60 then return ("%d min"):format(math.floor(sec / 60 + 0.5)) end
  return sec .. " s"
end

-- text: English as written. I.L["phrase"] / I.L("format %s", ...) - the shape Questicus' code expects,
-- so a language pack can slot in later.
-- (translations: I.AddPhrases(t) with ["English"] = "translation" - Highlights' phrases, HighlightsLocale.lua)
local PHRASES = {}
function I.AddPhrases(t) for k, v in pairs(t) do if type(v) == "string" and v ~= "" then PHRASES[k] = v end end end
I.L = setmetatable({}, {
  __index = function(_, k) return PHRASES[k] or k end,
  __call = function(_, fmt, ...) fmt = PHRASES[fmt] or fmt; return select("#", ...) > 0 and fmt:format(...) or fmt end,
})

-- ------------------------------------------------------------------ saved variables
local DEFAULT_GLOBAL = {
  debug = false,
  mark = true,             -- a skull on the quest's mob in view (Questicus' rule) (Objectives.lua)
  calib = true,            -- offer to wait and time a respawn nobody has timed (Objectives.lua)
  stairs = true,           -- stairs / ladder icons of places with floors on the world map and the minimap
  dev = false,             -- the author's tools on the world map (/everarrow dev)
  follow = true,           -- lead to the game's own map pin and tracked quest (Providers.lua)
  tomtom = true,           -- do TomTom's job for addons that send waypoints through it
  mode = "smart",          -- smart (steps when a flight / boat helps), guide (always steps), waypoint (arrow only)
  share = true,            -- hand walls / ways / flight times to ForeverDB's collector (Share.lua)
  button = { shown = true, locked = false, scale = 1 },   -- the EverArrow button (Menu.lua)
  arrow = { shown = true, locked = false, scale = 1, style = 1, side = "left" },    -- the direction arrow (Track.lua)
  guide = { scale = 1 },                                  -- the step card (Guide.lua)
  minimap = { hide = false, angle = 232 },                -- minimap button (Host.lua)
  collect = true,          -- learn the ground you walk for the pathing (EverArrowCollect)
  -- the in-world waypoint marker (Beacon.lua; the same settings as Questicus')
  beacon = {
    on = true, waypoint = true, pinpoint = true, navigator = true,
    beam = true, beamAlpha = 0.7, footer = true, info = "all", footerAlpha = 1, subAlpha = 0.8,
    scale = 1, worldScale = true, minScale = 0.6, maxScale = 1.2, alpha = 1,
    pinpointAt = 60, hideAt = 4, ppInfo = true, ppExtended = true, ppIcon = true, ppScale = 1,
    navArrow = true, navIcon = true, navScale = 1, navArrowScale = 1,
    rightClear = true, fadeHover = true, alwaysShow = false, meters = false,
    customColor = false, tintIcon = true,
    sound = true, proximity = true, proxDist = 20, sounds = {},
  },
  line = true,             -- the way drawn on the world map and the minimap
  glow = true,             -- light the target up when you're close
  plates = true,           -- ... by showing its name plate (friendly NPCs only; others' plates hidden; put back after)
  sound = true,
  -- learned in game (this account): who repairs, who sells food / drink, what trainers charge
  -- how it looks (the settings panel, Menu.lua): theme, panel transparency, borders, corners, the
  -- slim list, the sizes of the list and the detail window
  look = { theme = "classic", alpha = 1, border = "theme", square = false, compact = false, menuScale = 1, winScale = 1,
    grid = true, snap = false, gridSize = 32 },      -- (+ menuAt, winAt: spots given in the layout mode)
  hidden = {},             -- rows of the list you slid away: [order key] = true
  shown = {},              -- rows that aren't for this character but you brought into the list anyway
  repair = {},             -- [npc] = true / false   (MERCHANT_SHOW: CanMerchantRepair)
  sells = {},              -- [npc] = { food = true, drink = true }
  rankCost = {},           -- [skill line] = { [rank 1-4] = copper }   (profession trainers)
  teaches = {},            -- [npc] = the highest profession rank seen in his list
}
local DEFAULT_CHAR = {
  taxi = {},               -- flight masters this character knows (read when a flight map opens)
  recipes = {},            -- recipe names seen in your profession windows (lower case)
  -- hearth = { i, x, y, name }   where your hearthstone takes you (learned when you set / use it)
  -- mountSpeed = yards a second, the fastest seen while mounted
}

local function fill(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      fill(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end
I.fill = fill

I.player = { faction = "H", class = "WARRIOR", classID = 1, className = "Warrior", level = 1 }
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
I.CLASS_ID = CLASS_ID
local function readPlayer()
  local p = I.player
  local f = UnitFactionGroup and UnitFactionGroup("player")
  if f == "Alliance" then p.faction = "A" elseif f == "Horde" then p.faction = "H" end
  if UnitClass then
    local name, token, id = UnitClass("player")
    if token then p.class = token; p.classID = CLASS_ID[token] or id or p.classID; p.className = name or token end
  end
  p.level = (UnitLevel and UnitLevel("player")) or p.level
  if type(p.level) ~= "number" or I.Secret(p.level) then p.level = 1 end
end
I.ReadPlayer = readPlayer

function I:InitDB()
  EverArrowDB = fill(EverArrowDB or {}, DEFAULT_GLOBAL)
  EverArrowChar = fill(EverArrowChar or {}, DEFAULT_CHAR)
  -- (r90, T-0023: before this, the world map's word was taken for which flight paths are yours, and it calls every one of
  -- them found - the list is worthless and starts again from the flight maps you open)
  if EverArrowChar.taxiV ~= 2 then EverArrowChar.taxi, EverArrowChar.taxiV = {}, 2 end
  -- what EverArrow learns about the ground as you walk (account): trail, zcross, pathk, avoid
  EverArrowCollect = type(EverArrowCollect) == "table" and EverArrowCollect or {}
  I.db, I.char = EverArrowDB, EverArrowChar
end

I:On("ADDON_LOADED", function(name)
  if name ~= I.name then return end
  I:InitDB()
  I:Fire("IN_LOADED")
end)
I:On("PLAYER_LOGIN", function()
  if not I.db then I:InitDB() end
  readPlayer()
  I.ready = true
  I:Fire("IN_READY")
end)
I:On("PLAYER_LEVEL_UP", function(level)
  if type(level) == "number" then I.player.level = level else readPlayer() end
end)

-- ------------------------------------------------------------------ slash
local commands, order = {}, {}
function I:Command(word, help, fn)
  commands[word] = { help = help, fn = fn }
  order[#order + 1] = word
end
SLASH_EVERARROW1 = "/everarrow"
SLASH_EVERARROW2 = "/earrow"
SlashCmdList.EVERARROW = function(msg)
  msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local word, rest = msg:match("^(%S*)%s*(.-)$")
  local c = commands[(word or ""):lower()]
  if c then c.fn(rest or "") return end
  if msg == "" then
    if I.Menu then I.Menu:Toggle() end
    return
  end
  if msg:lower() == "help" or msg == "?" then
    I:Print("/everarrow - settings.  Put a pin on the map or track a quest and EverArrow leads you there.")
    for _, w in ipairs(order) do I:Print("/everarrow " .. w .. " - " .. commands[w].help) end
    return
  end
  I:Print("Unknown: /everarrow " .. msg .. "  (/everarrow help)")
end
