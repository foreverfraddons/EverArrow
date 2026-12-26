-- EverArrow: Highlights - ore, herbs, quest objects, chests and your fishing bobber light up as you
-- come up to them. (Taken over from Questicus, request R-4: "Highlights should be a feature built into
-- everarrow slice that code out and pass it to ever arrow" - Questicus #278's Glow.lua, its code and art.)
-- How: the game's soft targeting always picks ONE thing you could interact with (the "softinteract"
-- unit) and can give it a nameplate. EverArrow puts a light on that nameplate, coloured by what the
-- object is (read from the cursor the game would show on it, its tooltip and your quest log), and
-- animated by its state: out of reach, within reach, or unusable for now. Art: Media\qg_*.tga;
-- settings in EverArrowDB.highlights (account; EverArrowDB.glow is the light over the NPC you are led to) and the character's categories (EverArrowChar.glowCats).
-- Gathering along the way (Gather.lua) reads what is lit here: G.Classify / G.Find / G.Unit.
local I = EverArrow
local L = I.L
local D = I.Data
local G = {}
I.Glow = G

local SOFT = "softinteract"
local UNIT = SOFT       -- what the game picked, as a unit: "softinteract", or its nameplate's unit (find())
local M = I.MEDIA
local S = I.Secret

G.CATS = { "ore", "herb", "quest", "chest", "bobber", "other" }
G.CAT_NAMES = { ore = "Ore", herb = "Herbs", quest = "Quest objects", chest = "Chests", bobber = "Fishing bobber", other = "Other objects" }
G.CAT_TIPS = {
  ore = L["Mineral veins and deposits."],
  herb = L["Plants you can gather."],
  quest = L["Objects one of your quests needs."],
  chest = L["Chests, crates and other things you can loot."],
  bobber = L["The bobber of your fishing line."],
  other = L["Everyday objects: doors, mailboxes, levers..."],
}
G.SAMPLES = { ore = "Copper Vein", herb = "Peacebloom", quest = "Supply Crate", chest = "Battered Chest", bobber = "Fishing Bobber", other = "Mailbox" }

local DEFAULTS = {
  on = true,
  range = 15,            -- how far the game may pick an object (yards; the client stops near 15)
  arc = 2,               -- 0 straight ahead, 1 in front, 2 all around
  effect = "aura",
  size = 110,
  intensity = 100,
  offsetY = -90,         -- the light, up / down from the object's nameplate (it floats above the object)
  follow = false,        -- fades with the nameplate (object behind scenery ...)
  fadeNear = 2,          -- yards: the light is gone when you're this close (right on top of it: see the object); 0 = never
  fadeFar = 0,           -- yards: the light only starts this close (fades in from here); 0 = as soon as the game picks it
  name = false,          -- the object's name over it, written by EverArrow (the game already shows one on the plate)
  icon = false,          -- and its interaction icon (the game draws one on the plate already)
  textSize = 100,
  exclusive = true,      -- the game only points out what gets a light (no icons on every NPC)
  glowOnly = false,      -- the light only: name and icon left to the game
  hideCombat = false, hideInstance = false, hideLocked = false, hideUntrained = true,
  colors = {
    ore = { 1, 0.6, 0.18 }, herb = { 0.4, 1, 0.42 }, quest = { 1, 0.84, 0.15 },
    chest = { 0.45, 0.78, 1 }, bobber = { 1, 0.45, 0.4 }, other = { 0.9, 0.9, 0.94 },
  },
  own = {},              -- category -> its own look { effect, size, intensity, offsetY, ... }
  ignored = {},          -- lower-case name -> name: never lit
  silhouette = false,    -- the light is cut out around your character
  cut = { scale = 100, shift = 0 },
  switch = false,        -- two gathering professions: alternate Find Herbs / Find Minerals
  switchYards = 15,
  debug = false,
}
local CHAR_DEFAULTS = { ore = true, herb = true, quest = true, chest = true, bobber = true, other = false }
-- the settings a category can have its own value for (colour is always per category)
G.LOOK = { "effect", "size", "intensity", "offsetY", "follow", "name", "icon", "textSize" }
G.LIMITS = { range = { 5, 15 }, size = { 40, 300 }, intensity = { 30, 150 }, offsetY = { -200, 200 },
  textSize = { 60, 200 }, cutScale = { 40, 300 }, cutShift = { -100, 100 }, switchYards = { 10, 50 } }

local function fill(t, d)
  for k, v in pairs(d) do
    if t[k] == nil then
      if type(v) == "table" then t[k] = fill({}, v) else t[k] = v end
    elseif type(v) == "table" and type(t[k]) == "table" and k ~= "own" and k ~= "ignored" then
      fill(t[k], v)
    end
  end
  return t
end
local filled
function G.cfg()
  -- (before EverArrow's saved settings load: the defaults, read only)
  if not I.db then return DEFAULTS end
  -- (defaults filled once per settings table - this runs several times a frame)
  if filled and I.db.highlights == filled then return filled end
  -- (made here before the import at login ran: marked, so the import still takes Questicus' over it)
  if type(I.db.highlights) ~= "table" and not I.db.glowImported then I.db.highlights = { fresh = true } end
  I.db.highlights = fill(type(I.db.highlights) == "table" and I.db.highlights or {}, DEFAULTS)
  local c = I.db.highlights
  filled = c
  -- (settings from earlier builds: no second name over the game's, the game's icon back on the plate,
  -- the light lower down over the object)
  if (c.v or 1) < 4 then
    c.v = 4
    c.name, c.icon = false, false
    if c.offsetY == -40 then c.offsetY = -90 end
    for _, own in pairs(c.own) do
      if own.offsetY == -40 then own.offsetY = -90 end
      own.name, own.icon = nil, nil
    end
  end
  return c
end
function G.cats()
  I.char.glowCats = fill(type(I.char.glowCats) == "table" and I.char.glowCats or {}, CHAR_DEFAULTS)
  return I.char.glowCats
end
-- one look setting for a category: its own value, else everyone's
function G.Look(cat, key)
  local c = G.cfg()
  local own = cat and c.own[cat]
  if own and own[key] ~= nil then return own[key] end
  return c[key]
end
function G.Defaults() return DEFAULTS end

-- (an older Questicus that still has its own Highlights - before its #279: it lights and owns the game's
-- targeting settings, EverArrow's stay out of the way entirely: no second light, no fight over the settings)
function G.TheirsStill()
  local QQ = rawget(_G, "Questicus")
  return type(QQ) == "table" and type(rawget(QQ, "Glow")) == "table" and QQ.Glow ~= G
end
function G.Active() return G.cfg().on and not G.TheirsStill() end

local function dprint(...)
  if G.cfg().debug then I:Print("|cff888888highlight:|r " .. table.concat({ ... }, " ")) end
end

-- ------------------------------------------------------------------ game settings (soft targeting)
local CV = {
  "SoftTargetInteract", "SoftTargetInteractRange", "SoftTargetInteractArc", "SoftTargetNameplateInteract",
  "SoftTargetIconInteract", "SoftTargetIconGameObject", "SoftTargetInteractOnlyInRange", "SoftTargetInteractRangeIsHard",
  "nameplateGameObjectMaxDistance",
}
local function getc(n)
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  local ok, v = pcall(f, n)
  if ok and v ~= nil then return v end
end
local pendingCV = {}
local function setc(n, v)
  if getc(n) == nil then return end
  v = tostring(v)
  if getc(n) == v then pendingCV[n] = nil return end          -- (what was still waiting for the end of the fight is out of date)
  if InCombatLockdown and InCombatLockdown() then pendingCV[n] = v return end
  local f = (C_CVar and C_CVar.SetCVar) or SetCVar
  pcall(f, n, v)
end
local fishing = false
function G.ApplyCVars()
  if G.TheirsStill() then return end
  local c = G.cfg()
  if not c.on then
    -- off: the game gets back exactly what it had
    if c.orig then
      for n, v in pairs(c.orig) do setc(n, v) end
      -- (in a fight they only go back after it: kept till then, or turned on again meanwhile ours would be taken for yours)
      if not (InCombatLockdown and InCombatLockdown()) then c.orig = nil end
    end
    return
  end
  -- (the game's own values, kept once to give back; a setting added later is kept the first time too)
  c.orig = c.orig or {}
  for _, n in ipairs(CV) do if c.orig[n] == nil then c.orig[n] = getc(n) end end
  setc("SoftTargetInteract", 3)                                  -- always, mouse and keyboard too
  setc("SoftTargetInteractRange", fishing and 60 or c.range)     -- (a bobber often lands further out)
  setc("SoftTargetInteractArc", c.arc)
  setc("SoftTargetInteractOnlyInRange", 0)      -- picked while still out of reach too (left on, nothing until you're on top of it)
  setc("SoftTargetInteractRangeIsHard", 0)
  -- (objects' nameplates as far out as a bobber can land)
  local far = tonumber(c.orig.nameplateGameObjectMaxDistance or "") or 0
  if far < 60 then setc("nameplateGameObjectMaxDistance", 60) end
  -- no nameplate for what the game picks: with soft targeting "always" the game also picks friendly
  -- NPCs you merely look at, and this setting is what gave THEM a nameplate and health bar (user
  -- 2026-12-08: shopkeepers in Stormwind got plates just from looking at them). Objects get theirs from
  -- SoftTargetIconGameObject below, so the light doesn't need it (Lueur found the same in game, 2026-11-30).
  setc("SoftTargetNameplateInteract", 0)
  -- the game's icon on objects stays on: it's what makes the game give an object its nameplate,
  -- which the light hangs from (turned off, objects got no plate and no light)
  setc("SoftTargetIconGameObject", 1)
  -- exclusive: no icon on the NPCs and other things that get no light
  setc("SoftTargetIconInteract", (c.exclusive and not c.glowOnly) and 0 or 1)
end
I:On("PLAYER_REGEN_ENABLED", function()
  for n, v in pairs(pendingCV) do pendingCV[n] = nil; setc(n, v) end
  if not G.cfg().on and G.cfg().orig then G.ApplyCVars() end
end)

-- ------------------------------------------------------------------ what is it?
local CURSOR_CAT = {
  mine = "ore", gatherherbs = "herb", picklock = "chest", lootall = "chest", pickup = "chest",
  fishing = "bobber", fishingcursor = "bobber", interact = "other", gamepadinteract = "other", inspect = "other",
}
local SERVICE = { mail = true, speak = true, buy = true, trainer = true, taxi = true, innkeeper = true,
  repair = true, repairnpc = true, stablemaster = true }
local BOBBER = { [35591] = true }
local CHEST_WORDS = { "chest", "crate", "strongbox", "coffer", "footlocker", "barrel", "cache", "stash", "lockbox", "box", "trunk", "sack" }

-- the cursor the game would show on it: "Mine", "UnableGatherHerbs", "QuestTurnIn" ...
local function cursorFile()
  if not UnitCursorTexture then return end
  local ok, t = pcall(UnitCursorTexture, UNIT)
  if not ok or t == nil or S(t) or type(t) ~= "string" then return end
  return (t:match("([^\\/]+)$") or t):gsub("%.%w+$", "")
end
G.cursorFile = cursorFile

-- quest objectives in the log, by the text of what they ask for (an object's name is found in it)
local objectiveText
local function objectives()
  if objectiveText then return objectiveText end
  objectiveText = {}
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return objectiveText end
  for i = 1, C_QuestLog.GetNumQuestLogEntries() do
    local id = C_QuestLog.GetQuestIDForLogIndex and C_QuestLog.GetQuestIDForLogIndex(i)
    if id and id > 0 then
      local open = false
      for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
        if not o.finished and type(o.text) == "string" and not S(o.text) then
          objectiveText[#objectiveText + 1] = { o.text:lower(), id }
          open = true
        end
      end
      -- the line under the quest's title ("Collect 15 Windstone Clusters from Raw Windstones"): the
      -- progress lines only name the item, the object it comes from is named here
      if open then
        local txt
        if GetQuestLogQuestText then
          local ok, _, obj = pcall(GetQuestLogQuestText, i)
          if ok and type(obj) == "string" and not S(obj) then txt = obj end
        end
        local QC = rawget(_G, "QuesticusCollect")
        local rec = (QC and QC.qinfo and QC.qinfo[id])
          or (D.db and D.db.qinfo and D.db.qinfo[id])
        if not txt and rec and type(rec.o) == "string" then txt = rec.o end
        if txt and txt ~= "" then objectiveText[#objectiveText + 1] = { txt:lower(), id } end
      end
    end
  end
  return objectiveText
end
I:On("QUEST_LOG_UPDATE", function() objectiveText = nil end)
local function questFor(name, objId)
  -- the object is where a quest you have gets its items (ForeverDB / recordings: quest sources)
  -- (the quests in your log that aren't complete yet: the game's quest log)
  if objId and C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
    local key = "o" .. objId
    local QC = rawget(_G, "QuesticusCollect")
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local qid = C_QuestLog.GetQuestIDForLogIndex and C_QuestLog.GetQuestIDForLogIndex(i)
      if qid and qid > 0 then
        local src = (D.db and D.db.qsrc and D.db.qsrc[qid])
        local own = QC and QC.qsrc and QC.qsrc[qid]
        if (src and src[key]) or (own and (own[key] or own["o:" .. objId])) then
          local okC, done = pcall(C_QuestLog.IsComplete or function() return false end, qid)
          if not (okC and done == true) then return qid end
        end
      end
    end
  end
  if not name then return end
  local n = name:lower()
  for _, e in ipairs(objectives()) do
    if e[1]:find(n, 1, true) then return e[2] end
  end
end

-- your gathering professions (herbalism 182, mining 186, fishing 356)
local LINES = { [182] = "herb", [186] = "ore", [356] = "fish" }
local LINE_EN = { Herbalism = "herb", Mining = "ore", Fishing = "fish" }
-- (the ids of GetProfessions: any of them can be nil - no first profession, or no archaeology before fishing - and a list ends there)
local function professionIds()
  local ok, a, b, c, d, e, f = pcall(GetProfessions)
  local out = {}
  if ok then for k = 1, 6 do out[#out + 1] = select(k, a, b, c, d, e, f) or nil end end
  return out
end
G.ProfessionIds = professionIds
local trained, trainedAt
local function professions()
  local now = GetTime and GetTime() or 0
  -- (one that's missing is asked for again every few seconds: right after the login the game may not know them yet)
  if trained and (trained.herb and trained.ore and trained.fish or now - trainedAt < 5) then return trained end
  trained, trainedAt = {}, now
  if GetProfessions and GetProfessionInfo then
    for _, i in ipairs(professionIds()) do
      local ok, _, _, _, _, _, _, line = pcall(GetProfessionInfo, i)
      if ok and LINES[line] then trained[LINES[line]] = true end
    end
  end
  -- (older clients: the skill list)
  if not (trained.herb or trained.ore) and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local n = GetSkillLineInfo(i)
      if LINE_EN[n] then trained[LINE_EN[n]] = true end
    end
  end
  return trained
end
G.Professions = professions
for _, ev in ipairs({ "SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED" }) do
  I:On(ev, function() trained = nil end)
end

local function tooltipLines()
  if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return {} end
  local ok, data = pcall(C_TooltipInfo.GetUnit, UNIT)
  local out = {}
  if ok and data and data.lines then
    for _, l in ipairs(data.lines) do
      local t = l.leftText
      if type(t) == "string" and not S(t) then out[#out + 1] = t end
    end
  end
  return out
end

-- the object the game picked. Asked as "softinteract" on some clients; on this one that unit stays
-- empty for objects - their nameplate's unit ("nameplate3") is the way to it
local function find()
  if UnitExists and UnitExists(SOFT) then UNIT = SOFT return true end
  if C_NamePlate and C_NamePlate.GetNamePlates then
    local okP, plates = pcall(C_NamePlate.GetNamePlates)
    local obj
    for _, p in ipairs(okP and plates or {}) do
      local tok = rawget(p, "namePlateUnitToken") or rawget(p, "unitToken")
      if type(tok) == "string" and not S(tok) then
        local okS, same = pcall(UnitIsUnit, tok, SOFT)
        if okS and not S(same) and same == true then UNIT = tok return true end
        if not obj and UnitIsGameObject then
          local okO, isObj = pcall(UnitIsGameObject, tok)
          if okO and not S(isObj) and isObj == true then obj = tok end
        end
      end
    end
    if obj then UNIT = obj return true end
  end
  UNIT = SOFT
  return false
end
G.Find = find
function G.Unit() return UNIT end

-- -> category, state ("far" | "ready" | "locked"), name, cursor file, quest id
function G.Classify()
  if not find() then return end
  local okN, name = pcall(UnitName, UNIT)
  if not okN or S(name) then name = nil end
  if UnitIsPlayer and UnitIsPlayer(UNIT) then return end
  -- only things in the world (veins, herbs, chests, quest objects, the bobber): never characters
  if UnitIsGameObject then
    local okO, isObj = pcall(UnitIsGameObject, UNIT)
    if okO and not S(isObj) and isObj == false then return "service", "far", name end
  end
  local cur = cursorFile()
  local lc = cur and cur:lower() or ""
  local locked = lc:find("^unable") ~= nil
  local base = lc:gsub("^unable", "")
  local cat = CURSOR_CAT[base]
  G.lastNode = nil
  if base:find("quest") or base:find("campaign") or base:find("legendary") or base:find("important")
    or base:find("recurring") or base:find("wrapper") then cat = "quest" end
  if SERVICE[base] then cat = "service" end
  local qid
  -- tied to a quest you have: the game says so, or an objective names it
  local okQ, rel = pcall(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest or function() end, UNIT)
  if okQ and not S(rel) and rel == true then cat = "quest" end
  local guid = UnitGUID and UnitGUID(UNIT)
  local objId
  if type(guid) == "string" and not S(guid) then
    local kind, id = I.ParseGUID(guid)
    if kind == "GameObject" then objId = id end
  end
  if cat ~= "service" then
    qid = questFor(name, objId)
    if qid then cat = "quest" end
  end
  if type(guid) == "string" and not S(guid) then
    local kind, id = I.ParseGUID(guid)
    if kind == "GameObject" and id and BOBBER[id] then cat = "bobber" end
    if kind == "Creature" or kind == "Vehicle" or kind == "Pet" then
      cat = "service"                                    -- people and animals (quest givers too): not ours to light
    end
  end
  -- (a herb or ore node ForeverDB knows: that, whatever the cursor and tooltip say - the cursor is the game's
  -- only word on it before you're within reach, and without it a herb fell to "Other objects", which is off:
  -- "Mountain Silversage didn't get marked when close to it", T-0006)
  local gn = objId and (D.db or not I.InCombat() and D:Load()) and D.db.gnode and D.db.gnode[objId]
  local k = type(gn) == "table" and gn.k
  if not cat or cat == "other" or cat == "chest" then
    if k == "h" then cat = "herb" elseif k == "m" then cat = "ore" end
  end
  if (not cat or cat == "other") and name then
    local ln = name:lower()
    if ln:find("bobber", 1, true) then cat = "bobber"
    elseif ln:find(" vein", 1, true) or ln:find(" deposit", 1, true) then cat = "ore"
    else
      for _, w in ipairs(CHEST_WORDS) do if ln:find(w, 1, true) then cat = "chest" break end end
    end
    if not cat or cat == "other" then
      -- (the game's own words too, for clients in another language)
      local function has(l, en, g)
        if l:find(en, 1, true) then return true end
        local w = _G[g]
        return type(w) == "string" and w ~= "" and not I.Secret(w) and l:find(w, 1, true) ~= nil
      end
      for _, l in ipairs(tooltipLines()) do
        if has(l, "Herbalism", "UNIT_SKINNABLE_HERB") then cat = "herb" break end
        if has(l, "Mining", "UNIT_SKINNABLE_ROCK") then cat = "ore" break end
        if l:find("Lockpicking", 1, true) or has(l, "Locked", "LOCKED") then cat = "chest" break end
      end
    end
  end
  cat = cat or "other"
  -- the profession it takes ("herb" / "ore" / "fish"), a quest's node too - unless the game's cursor says anybody can use it
  local need = k == "h" and "herb" or k == "m" and "ore" or k == "f" and "fish"
    or (cat == "herb" or cat == "ore") and cat or base == "gatherherbs" and "herb" or base == "mine" and "ore" or nil
  -- (a school ForeverDB doesn't know; never your own bobber)
  if not need and (base == "fishing" or base == "fishingcursor") and objId and not BOBBER[objId] then need = "fish" end
  -- (only its quest cursors say so: the plain "Interact" / "Pickup" is what a node shows from further off too)
  if need and not locked and (base:find("quest") or base:find("campaign") or base:find("legendary") or base:find("important") or base:find("recurring")) then need = nil end
  G.lastNode = need
  local state = "far"
  local okR, inR = pcall(UnitIsInInteractRange or function() end, UNIT)
  if okR and not S(inR) and inR == true then state = "ready" end
  if locked then state = "locked" end
  return cat, state, name, cur, qid
end

-- should it get a light at all? (nil, why) when not
function G.Wanted(cat, state, name)
  local c = G.cfg()
  if not c.on then return nil, "off" end
  if G.TheirsStill() then return nil, "Questicus still has its own highlights" end
  if cat == "service" then return nil, "a character or a service" end
  if not G.cats()[cat] then return nil, "category off" end
  if name and c.ignored[name:lower()] then return nil, "ignored" end
  if c.hideCombat and UnitAffectingCombat and UnitAffectingCombat("player") then return nil, "in combat" end
  if c.hideInstance and IsInInstance and select(2, IsInInstance()) ~= "none" and select(2, IsInInstance()) ~= nil then return nil, "in an instance" end
  if c.hideLocked and state == "locked" then return nil, "unusable for now" end
  -- (whatever the cursor says: from further off the game shows its plain pick on a node you could never gather, and it was lit.
  -- User 2026-12-26: "If a characters do not have the profession to gather a node, it should not be highlighted.")
  local need = G.lastNode or (cat == "herb" or cat == "ore") and cat
  if c.hideUntrained and need and not professions()[need] then return nil, "profession not learned" end
  return true
end

-- ------------------------------------------------------------------ light effects
-- Each: build(f) makes its textures in frame f, run(f, t, size, r, g, b, a, st) draws one moment
-- (st: "far" | "ready" | "locked"; t: seconds since the light came on).
local E = {}
G.EFFECTS = E
G.EFFECT_ORDER = { "aura", "subtle", "sigil", "brackets", "vortex", "flame", "rift", "storm", "geyser",
  "spirit", "beam", "beacon", "orbit", "ripple", "sparkle" }
G.EFFECT_NAMES = {
  aura = "Aura", subtle = "Subtle", sigil = "Sigil", brackets = "Brackets", vortex = "Vortex", flame = "Flame",
  rift = "Rift", storm = "Storm", geyser = "Geyser", spirit = "Spirit", beam = "Beam", beacon = "Beacon",
  orbit = "Orbit", ripple = "Ripple", sparkle = "Sparkles",
}
G.EFFECT_TIPS = {
  aura = L["A halo with a turning ring, two comets and drifting fireflies."],
  subtle = L["Just a soft glow."],
  sigil = L["A circle of runes turns around the object."],
  brackets = L["Four corners close in and lock on once it's within reach."],
  vortex = L["Arms of light coil around the object."],
  flame = L["Tongues of fire in the object's colour."],
  rift = L["A dark hole ringed with light pulls sparks in."],
  storm = L["A cloud over the object, lightning falling from it."],
  geyser = L["Sparks burst up from the object and fall back around it."],
  spirit = L["Two wisps dance around it, each with a trail."],
  beam = L["A column of light rises from the object."],
  beacon = L["A crystal hovers over it on a thread of light."],
  orbit = L["Three wisps circle it on their own orbits."],
  ripple = L["Rings spread out on the ground around it."],
  sparkle = L["Glints twinkle around it."],
}

local ALL = setmetatable({}, { __mode = "k" })   -- effect frame -> its textures
G.lockT = setmetatable({}, { __mode = "k" })   -- brackets: how locked on they are
G.ALL = ALL
local function tex(f, file, layer, sub, blend)
  local t = f:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  t:SetTexture(M .. file)
  t:SetBlendMode(blend or "ADD")
  ALL[f] = ALL[f] or {}
  table.insert(ALL[f], t)
  return t
end
local function at(t, f, x, y, w, h)
  t:ClearAllPoints()
  t:SetPoint("CENTER", f, "CENTER", x or 0, y or 0)
  t:SetSize(math.max(1, w), math.max(1, h or w))
end
local function col(t, r, g, b, a) t:SetVertexColor(r, g, b, math.max(0, math.min(1, a))) end
local function spin(t, ang)
  if t.SetRotation then t:SetRotation(ang) end
end
local sin, cos = math.sin, math.cos
local function speed(st) return st == "ready" and 1.6 or st == "locked" and 0.4 or 1 end

E.aura = {
  build = function(f)
    f.halo = tex(f, "qg_glow", "ARTWORK", 0)
    f.ring = tex(f, "qg_ring", "ARTWORK", 1)
    f.com = { tex(f, "qg_spark", "ARTWORK", 2), tex(f, "qg_spark", "ARTWORK", 2) }
    f.fly = {}
    for i = 1, 6 do f.fly[i] = tex(f, "qg_glow", "ARTWORK", 3) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    local pulse = 0.85 + 0.15 * sin(t * 3 * k)
    at(f.halo, f, 0, 0, s * 1.1 * pulse); col(f.halo, r, g, b, a * 0.75)
    at(f.ring, f, 0, 0, s * (0.78 + 0.04 * sin(t * 2))); col(f.ring, r, g, b, a * 0.8); spin(f.ring, t * 0.6 * k)
    for i, c in ipairs(f.com) do
      local ang = t * 2.2 * k + i * math.pi
      at(c, f, cos(ang) * s * 0.37, sin(ang) * s * 0.37, s * 0.22); col(c, r, g, b, a)
    end
    for i, fl in ipairs(f.fly) do
      local ph = (t * 0.35 * k + i / #f.fly) % 1
      at(fl, f, sin(i * 2.4 + t) * s * 0.35, -s * 0.2 + ph * s * 0.7, s * 0.08)
      col(fl, r, g, b, a * sin(ph * math.pi))
    end
  end,
}
E.subtle = {
  build = function(f) f.halo = tex(f, "qg_glow") end,
  run = function(f, t, s, r, g, b, a, st)
    at(f.halo, f, 0, 0, s * (0.9 + 0.08 * sin(t * 2 * speed(st)))); col(f.halo, r, g, b, a * 0.7)
  end,
}
E.sigil = {
  build = function(f) f.halo = tex(f, "qg_glow", "ARTWORK", 0); f.runes = tex(f, "qg_runes", "ARTWORK", 1); f.inner = tex(f, "qg_runes", "ARTWORK", 1) end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, 0, s * 0.8); col(f.halo, r, g, b, a * 0.45)
    at(f.runes, f, 0, 0, s); col(f.runes, r, g, b, a * 0.95); spin(f.runes, t * 0.35 * k)
    at(f.inner, f, 0, 0, s * 0.62); col(f.inner, r, g, b, a * 0.55); spin(f.inner, -t * 0.5 * k)
  end,
}
E.brackets = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.c = {}
    for i = 1, 4 do f.c[i] = tex(f, "qg_bracket", "ARTWORK", 1) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local lock = st == "ready" and 1 or 0
    local lt = (G.lockT[f] or 0)
    lt = lt + (lock - lt) * 0.15
    G.lockT[f] = lt
    local d = s * (0.48 - 0.16 * lt) + (1 - lt) * s * 0.03 * sin(t * 4)
    local cs = s * 0.3
    local pos = { { -1, 1, 0 }, { 1, 1, -math.pi / 2 }, { 1, -1, math.pi }, { -1, -1, math.pi / 2 } }
    for i, c in ipairs(f.c) do
      at(c, f, pos[i][1] * d, pos[i][2] * d, cs); col(c, r, g, b, a); spin(c, pos[i][3])
    end
    at(f.halo, f, 0, 0, s * 0.7); col(f.halo, r, g, b, a * (0.25 + 0.35 * lt))
  end,
}
E.vortex = {
  build = function(f) f.halo = tex(f, "qg_glow"); f.sw = tex(f, "qg_swirl", "ARTWORK", 1); f.sw2 = tex(f, "qg_swirl", "ARTWORK", 1) end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, 0, s * 0.8); col(f.halo, r, g, b, a * 0.5)
    at(f.sw, f, 0, 0, s * 1.05); col(f.sw, r, g, b, a); spin(f.sw, -t * 1.4 * k)
    at(f.sw2, f, 0, 0, s * 0.7); col(f.sw2, r, g, b, a * 0.6); spin(f.sw2, -t * 2.1 * k + 1)
  end,
}
E.flame = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.fl = {}
    for i = 1, 5 do f.fl[i] = tex(f, "qg_flame", "ARTWORK", 1) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, -s * 0.1, s * 0.75); col(f.halo, r, g, b, a * 0.55)
    for i, fl in ipairs(f.fl) do
      local x = (i - 3) * s * 0.11
      local h = s * (0.55 + 0.2 * sin(t * 7 * k + i * 1.7) + 0.08 * sin(t * 13 * k + i))
      at(fl, f, x, -s * 0.25 + h / 2, s * 0.28, h)
      col(fl, r * 0.6 + 0.4, g * 0.75 + 0.1, b * 0.6, a * (i == 3 and 1 or 0.75))
    end
  end,
}
E.rift = {
  build = function(f)
    f.core = tex(f, "qg_glow", "ARTWORK", 0, "BLEND")
    f.edge = tex(f, "qg_ring_soft", "ARTWORK", 1)
    f.sp = {}
    for i = 1, 8 do f.sp[i] = tex(f, "qg_spark", "ARTWORK", 2) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.core, f, 0, 0, s * 0.62); col(f.core, 0, 0, 0, a * 0.85)
    at(f.edge, f, 0, 0, s * 0.72 * (1 + 0.04 * sin(t * 3))); col(f.edge, r, g, b, a); spin(f.edge, t * k)
    for i, p in ipairs(f.sp) do
      local ph = (t * 0.5 * k + i / #f.sp) % 1
      local rad = s * 0.6 * (1 - ph)
      local ang = i * 2.1 + ph * 5
      at(p, f, cos(ang) * rad, sin(ang) * rad, s * 0.12 * (1 - ph * 0.5)); col(p, r, g, b, a * sin(ph * math.pi))
    end
  end,
}
E.storm = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.cloud = tex(f, "qg_cloud", "ARTWORK", 1, "BLEND")
    f.bolt = tex(f, "qg_bolt", "ARTWORK", 2)
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.cloud, f, 0, s * 0.62, s * 1.0, s * 0.5); col(f.cloud, 0.35 + r * 0.25, 0.35 + g * 0.25, 0.4 + b * 0.25, a * 0.8)
    local cyc = (t * 0.9 * k) % 1.6
    local flash = cyc < 0.12 and 1 or (cyc > 0.2 and cyc < 0.27) and 0.7 or 0
    at(f.bolt, f, (math.floor(t * 0.9 * k / 1.6) % 3 - 1) * s * 0.12, s * 0.2, s * 0.25, s * 0.7)
    col(f.bolt, r * 0.5 + 0.5, g * 0.5 + 0.5, b * 0.5 + 0.5, a * flash)
    at(f.halo, f, 0, -s * 0.12, s * 0.7); col(f.halo, r, g, b, a * (0.35 + 0.4 * flash))
  end,
}
E.geyser = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.p = {}
    for i = 1, 10 do f.p[i] = tex(f, "qg_glow", "ARTWORK", 1) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, -s * 0.15, s * 0.7); col(f.halo, r, g, b, a * 0.55)
    for i, p in ipairs(f.p) do
      local ph = (t * 0.55 * k + i / #f.p) % 1
      local vx = ((i * 37) % 11 - 5) / 5
      local x = vx * s * 0.35 * ph
      local y = -s * 0.15 + s * 1.6 * ph - s * 1.7 * ph * ph
      at(p, f, x, y, s * 0.09); col(p, r, g, b, a * (1 - ph))
    end
  end,
}
E.spirit = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.w = {}
    for i = 1, 2 do
      f.w[i] = {}
      for j = 1, 6 do f.w[i][j] = tex(f, "qg_glow", "ARTWORK", 1) end
    end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, 0, s * 0.6); col(f.halo, r, g, b, a * 0.35)
    for i, trail in ipairs(f.w) do
      for j, p in ipairs(trail) do
        local tt = t * 1.8 * k - j * 0.09
        local ang = tt + i * math.pi
        local x = cos(ang) * s * 0.4
        local y = sin(ang * 2) * s * 0.14 + sin(tt * 0.7 + i) * s * 0.08
        at(p, f, x, y, s * (0.16 - j * 0.018)); col(p, r, g, b, a * (1 - j / 7))
      end
    end
  end,
}
E.beam = {
  build = function(f)
    f.halo = tex(f, "qg_glow"); f.col = tex(f, "qg_beam", "ARTWORK", 1)
    f.col:SetTexCoord(0, 1, 1, 0)        -- (once, here: never on a texture the cut-out may have masked)
    f.p = {}
    for i = 1, 6 do f.p[i] = tex(f, "qg_spark", "ARTWORK", 2) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, -s * 0.15, s * 0.7); col(f.halo, r, g, b, a * 0.55)
    at(f.col, f, 0, s * 0.45, s * 0.35, s * 1.3); col(f.col, r, g, b, a * (0.75 + 0.15 * sin(t * 3)))
    for i, p in ipairs(f.p) do
      local ph = (t * 0.4 * k + i / #f.p) % 1
      at(p, f, sin(i * 1.9 + t) * s * 0.08, -s * 0.1 + ph * s * 1.1, s * 0.1); col(p, r, g, b, a * (1 - ph))
    end
  end,
}
E.beacon = {
  build = function(f)
    f.halo = tex(f, "qg_glow"); f.line = tex(f, "qg_beam", "ARTWORK", 1); f.gem = tex(f, "qg_gem", "ARTWORK", 2)
    f.line:SetTexCoord(0, 1, 1, 0)       -- (once, here: never on a texture the cut-out may have masked)
    f.gl = tex(f, "qg_glow", "ARTWORK", 1)
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    local bob = sin(t * 2 * k) * s * 0.05
    at(f.halo, f, 0, -s * 0.15, s * 0.55); col(f.halo, r, g, b, a * 0.5)
    at(f.line, f, 0, s * 0.25, s * 0.06, s * 0.75); col(f.line, r, g, b, a * 0.7)
    at(f.gl, f, 0, s * 0.68 + bob, s * 0.5); col(f.gl, r, g, b, a * 0.6)
    at(f.gem, f, 0, s * 0.68 + bob, s * 0.26, s * 0.36); col(f.gem, r * 0.5 + 0.5, g * 0.5 + 0.5, b * 0.5 + 0.5, a)
  end,
}
E.orbit = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.w = {}
    for i = 1, 3 do f.w[i] = tex(f, "qg_glow", "ARTWORK", 1) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, 0, s * 0.55); col(f.halo, r, g, b, a * 0.45)
    for i, w in ipairs(f.w) do
      local ang = t * (1.2 + i * 0.35) * k + i * 2.1
      local tilt = i * 1.05
      local ox, oy = cos(ang) * s * 0.45, sin(ang) * s * 0.16
      local x, y = ox * cos(tilt) - oy * sin(tilt), ox * sin(tilt) + oy * cos(tilt)
      at(w, f, x, y, s * 0.2); col(w, r, g, b, a)
    end
  end,
}
E.ripple = {
  build = function(f)
    f.halo = tex(f, "qg_glow")
    f.rg = {}
    for i = 1, 3 do f.rg[i] = tex(f, "qg_ring", "ARTWORK", 1) end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    at(f.halo, f, 0, -s * 0.2, s * 0.5, s * 0.25); col(f.halo, r, g, b, a * 0.6)
    for i, rg in ipairs(f.rg) do
      local ph = (t * 0.45 * k + i / 3) % 1
      at(rg, f, 0, -s * 0.2, s * 1.2 * ph, s * 0.45 * ph); col(rg, r, g, b, a * (1 - ph))
    end
  end,
}
E.sparkle = {
  build = function(f)
    f.p = {}
    for i = 1, 9 do f.p[i] = tex(f, "qg_spark") end
  end,
  run = function(f, t, s, r, g, b, a, st)
    local k = speed(st)
    for i, p in ipairs(f.p) do
      local ph = (t * 0.6 * k + i * 0.37) % 1
      local seed = math.floor(t * 0.6 * k + i * 0.37)
      local x = (((seed * 7 + i * 13) % 17) / 17 - 0.5) * s * 0.9
      local y = (((seed * 11 + i * 5) % 19) / 19 - 0.5) * s * 0.9
      at(p, f, x, y, s * 0.2 * sin(ph * math.pi)); col(p, r, g, b, a * sin(ph * math.pi))
    end
  end,
}

-- a light: one frame per effect (made when first used), the active one shown
local function newLight(parent)
  local L = CreateFrame("Frame", nil, parent)
  L:SetSize(10, 10)
  L.fx = {}
  function L:Use(name)
    name = E[name] and name or "aura"
    if self.cur == name then return self.fx[name] end
    for _, fx in pairs(self.fx) do fx:Hide() end
    local fx = self.fx[name]
    if not fx then
      fx = CreateFrame("Frame", nil, self)
      fx:SetAllPoints(self)
      E[name].build(fx)
      self.fx[name] = fx
      if self.mask then for _, t in ipairs(ALL[fx] or {}) do if t.AddMaskTexture then pcall(t.AddMaskTexture, t, self.mask) end end end
    end
    fx:Show()
    self.cur = name
    return fx
  end
  function L:Draw(t, size, rgb, alpha, st)
    local fx = self.fx[self.cur]
    if not fx then return end
    local r, g, b = rgb[1], rgb[2], rgb[3]
    if st == "locked" then r, g, b = r * 0.35 + 0.3, g * 0.35 + 0.3, b * 0.35 + 0.3 end   -- greyed: not usable now
    E[self.cur].run(fx, t, size, r, g, b, alpha, st)
  end
  -- cut out around your character (a full-screen mask with a soft hole)
  function L:SetCutout(on)
    if on and not self.mask and self.CreateMaskTexture then
      local mk = self:CreateMaskTexture()
      mk:SetTexture(M .. "qg_hole", "CLAMP", "CLAMP")
      mk:SetAllPoints(UIParent)
      self.mask = mk
      for _, fx in pairs(self.fx) do
        for _, t in ipairs(ALL[fx] or {}) do if t.AddMaskTexture then pcall(t.AddMaskTexture, t, mk) end end
      end
    end
    if self.mask then
      if on then G.PlaceCutout(self.mask) else
        for _, fx in pairs(self.fx) do
          for _, t in ipairs(ALL[fx] or {}) do if t.RemoveMaskTexture then pcall(t.RemoveMaskTexture, t, self.mask) end end
        end
        self.mask = nil
      end
    end
  end
  return L
end
G.NewLight = newLight

-- where your character is on screen (the middle, a little low; size / height to taste per character)
function G.CutoutRect()
  local c = G.cfg()
  local cs = I.char.glowCut or {}
  local sc = (cs.scale or c.cut.scale or 100) / 100
  local sh = (cs.shift or c.cut.shift or 0) / 100
  local W, H = UIParent:GetWidth(), UIParent:GetHeight()
  local hw, hh = 170 * sc, 300 * sc
  local cx, cy = W / 2, H / 2 - 30 + sh * hh
  return cx, cy, hw, hh, W, H
end
function G.PlaceCutout(mk)
  local cx, cy, hw, hh, W, H = G.CutoutRect()
  -- the mask covers the screen; its texture coordinates put the soft hole over the character
  local u0, u1 = 0.5 - cx / hw * 0.5, 0.5 + (W - cx) / hw * 0.5
  local v0, v1 = 0.5 - (H - cy) / hh * 0.5, 0.5 + cy / hh * 0.5
  mk:SetTexCoord(u0, u1, v0, v1)
end

-- ------------------------------------------------------------------ the light in the world
local host = CreateFrame("Frame", "EverArrowGlow", UIParent)
host:SetFrameStrata("BACKGROUND")
host:SetAllPoints(UIParent)
local light = newLight(host)
light:Hide()
local label = host:CreateFontString(nil, "OVERLAY")
label:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
local icon = host:CreateTexture(nil, "OVERLAY")
icon:SetSize(22, 22)
G.light, G.label, G.icon = light, label, icon

local cur = {}            -- what's lit: { key, cat, state, name, cursor, since, shown }
local fade = 0            -- 0..1 how much of the light is on
local stateSince, shownState, flashT = 0, "far", -9
local hiddenPlate

local function plateOf()
  local np = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(UNIT)
  return np
end

-- the game's own name on the object's nameplate: Questicus writes its own instead
-- (nameplates are restricted regions for addons now: Questicus leaves the game's own name on them
-- alone - its name option writes one more line only where the game shows none)
local function gameName() end

local function key()
  local g = UnitGUID and UnitGUID(UNIT)
  if type(g) == "string" and not S(g) then return g end
  local ok, n = pcall(UnitName, UNIT)
  return ok and not S(n) and n or "?"
end

-- ------------------------------------------------------------------ how far the object is
-- The game tells an addon nothing about where an object stands. ForeverDB knows where each kind of
-- object spawns (ore, herbs, chests, quest objects ...): the spawn of that kind nearest to you is taken
-- as the one that's lit (re-checked as you move, so by the time you're on top of it, it is that one).
-- No known spawn (a bobber, something ForeverDB doesn't have): no distance, the light doesn't fade.
local spawnCache = {}
local function spawnsOf(objId, inst)
  local ck = objId .. ":" .. inst
  local c = spawnCache[ck]
  if c then return c end
  c = {}
  local db = D.db
  for _, g in ipairs(db and db.spw and db.spw["o" .. objId] or {}) do
    if g[1] == inst then for j = 2, #g - 1, 2 do c[#c + 1] = g[j]; c[#c + 1] = g[j + 1] end end
  end
  local QC = rawget(_G, "QuesticusCollect")
  local own = QC and QC.nspawn and QC.nspawn["o" .. objId]
  for _, p in ipairs(type(own) == "table" and own or {}) do
    if p.i == inst and p.x then c[#c + 1] = p.x; c[#c + 1] = p.y end
  end
  spawnCache[ck] = c
  return c
end
-- -> yards to the lit object, or nil when it can't be told
local nearestOf, nearestN = {}, 0
function G.Distance(g)
  g = g or cur.guid
  if not g then return end
  local kind, id = I.ParseGUID(g)
  if kind ~= "GameObject" or not id then return end
  local here = D:PlayerPos()
  if not (here and here.i and here.x) then return end
  -- (the lit object doesn't move: its nearest known spawn is found once, then only the distance to it -
  -- common ore and herbs have thousands of spawns and this runs 8 times a second)
  local np = nearestOf[g]
  if not np or np.i ~= here.i then
    local pts = spawnsOf(id, here.i)
    local bx, by, best
    for j = 1, #pts - 1, 2 do
      local dx, dy = pts[j] - here.x, pts[j + 1] - here.y
      local d = dx * dx + dy * dy
      if not best or d < best then best, bx, by = d, pts[j], pts[j + 1] end
    end
    if not best then return end
    np = { i = here.i, x = bx, y = by }
    nearestOf[g] = np
    nearestN = nearestN + 1
    if nearestN > 200 then wipe(nearestOf); nearestN = 0; nearestOf[g] = np end
  end
  local dx, dy = np.x - here.x, np.y - here.y
  local best = math.sqrt(dx * dx + dy * dy)
  -- (further than the game picks things: not this spawn - the database doesn't have the real one)
  if best > (tonumber(G.cfg().range) or 15) + 20 then return end
  return best
end
-- 0..1: the light by how far you are (Highlight settings: fade in from / gone when this close)
function G.DistanceFade(d)
  local c = G.cfg()
  if not d then return 1 end
  local a = 1
  local near = tonumber(c.fadeNear) or 0
  if near > 0 then a = math.min(a, math.max(0, math.min(1, (d - near) / 2))) end      -- full 2 yd further out
  local far = tonumber(c.fadeFar) or 0
  if far > 0 then a = math.min(a, math.max(0, math.min(1, (far - d) / 3))) end        -- full 3 yd closer in
  return a
end

local POLL = 0.12
local pollAcc = 0
local function poll()
  -- (highlights off, or collection mode: no nameplate / cursor / tooltip scans at all)
  if not G.Active() then cur.on = false; return end
  local cat, st, name, cursor, qid = G.Classify()
  local want = cat and G.Wanted(cat, st, name)
  local plate = cat and plateOf()
  if hiddenPlate and hiddenPlate ~= plate then gameName(hiddenPlate, true); hiddenPlate = nil end
  if want and not plate and G.cfg().debug and cur.noPlateFor ~= name then
    cur.noPlateFor = name
    dprint(tostring(name), "-> " .. tostring(cat) .. L[", but the game gave it no nameplate (no light)"])
  end
  if not (want and plate) then
    if cat and plate and G.cfg().exclusive and not G.cfg().glowOnly then gameName(plate, false); hiddenPlate = plate end
    cur.on = false
    return
  end
  local k = key()
  if cur.key ~= k then
    cur.key, cur.since = k, GetTime()
    shownState, stateSince = st, GetTime()
    if G.cfg().debug then dprint(tostring(name), "->", cat, st, "(cursor " .. tostring(cursor) .. (qid and (", quest " .. qid) or "") .. ")") end
  end
  -- a state has to hold a moment before it shows (no flicker); unusable more carefully still
  if st ~= cur.state then cur.state, cur.stateAt = st, GetTime() end
  local hold = st == "locked" and 0.6 or 0.15
  if st ~= shownState and GetTime() - (cur.stateAt or 0) >= hold then
    if st == "ready" then flashT = GetTime() end
    shownState = st
  end
  cur.on, cur.cat, cur.name, cur.cursor, cur.plate = true, cat, name, cursor, plate
  local g = UnitGUID and UnitGUID(UNIT)
  cur.guid = type(g) == "string" and not S(g) and g or nil
  cur.dfade = G.DistanceFade(G.Distance())
  local c = G.cfg()
  local showName, showIcon = G.Look(cat, "name") and not c.glowOnly, G.Look(cat, "icon") and not c.glowOnly
  if showName then gameName(plate, false); hiddenPlate = plate end
  cur.showName, cur.showIcon = showName, showIcon
end

-- The light hangs a set way under the object's nameplate, and that way shrinks on the screen as the camera goes back:
-- with the same one at any zoom it lay under the herb (T-0026 "Green circle needs to go up just slightly to get on the
-- herb/node", a camera all the way out). Up to NEAR yards of camera it's the setting, further out less of it.
local NEAR = 10
function G.Drop(off)
  local ok, z = pcall(GetCameraZoom)
  if not ok or type(z) ~= "number" or S(z) or z <= NEAR then return off end
  return off * NEAR / z
end
local lastPlate
host:SetScript("OnUpdate", function(_, el)
  if not G.loggedIn then return end          -- (nothing before the login: the settings are taken over then)
  pollAcc = pollAcc + el
  if pollAcc >= POLL then pollAcc = 0; poll() end
  local target = cur.on and (cur.dfade or 1) or 0
  local step = el / ((cur.on and target > 0) and 0.45 or 0.4)
  if fade < target then fade = math.min(target, fade + step) elseif fade > target then fade = math.max(target, fade - step) end
  if fade <= 0 then light:Hide(); label:Hide(); icon:Hide(); return end
  local c = G.cfg()
  local cat = cur.cat or "other"
  local plate = cur.plate
  -- (the game doesn't let addons measure a nameplate - "restricted region" - but things can be
  -- anchored to it: the light follows the plate by its anchor, kept on the last one while it fades)
  if cur.on and plate and plate ~= lastPlate then lastPlate = plate end
  if not lastPlate then return end
  local size = G.Look(cat, "size") or 110
  local off = G.Drop(G.Look(cat, "offsetY") or -90)
  light:ClearAllPoints()
  light:SetPoint("CENTER", lastPlate, "CENTER", 0, off)
  light:SetSize(size, size)
  light:Use(G.Look(cat, "effect"))
  light:SetCutout(c.silhouette)
  light:Show()
  local t = GetTime() - (cur.since or GetTime())
  local inten = (G.Look(cat, "intensity") or 100) / 100
  local a = fade * inten * (shownState == "far" and 0.6 or shownState == "locked" and 0.5 or 1)
  -- (only the plate this poll confirmed as the object: while fading, the game may already have recycled
  -- lastPlate for another unit - an enemy - and its alpha is not read then)
  if G.Look(cat, "follow") and cur.on and plate == lastPlate and lastPlate.GetEffectiveAlpha then
    local okA, pa = pcall(lastPlate.GetEffectiveAlpha, lastPlate)
    if okA and type(pa) == "number" and not S(pa) then a = a * pa end
  end
  -- the moment it comes within reach: a flash
  local fl = GetTime() - flashT
  local scale = 1
  if fl < 0.5 then scale = 1 + 0.25 * math.sin(fl / 0.5 * math.pi); a = math.min(1.5, a * (1 + 0.6 * (1 - fl / 0.5))) end
  light:Draw(t, size * scale, c.colors[cat] or c.colors.other, math.min(1, a), shownState)
  -- name and icon over it
  local ts = (G.Look(cat, "textSize") or 100) / 100
  if cur.showName and cur.name then
    label:SetFont(STANDARD_TEXT_FONT, 13 * ts, "OUTLINE")
    label:ClearAllPoints()
    label:SetPoint("BOTTOM", lastPlate, "CENTER", 0, 6)
    local rgb = c.colors[cat] or c.colors.other
    label:SetTextColor(rgb[1] * 0.4 + 0.6, rgb[2] * 0.4 + 0.6, rgb[3] * 0.4 + 0.6, fade)
    label:SetText(cur.name)
    label:Show()
  else
    label:Hide()
  end
  if cur.showIcon and cur.cursor then
    icon:SetTexture("Interface\\Cursor\\" .. cur.cursor)
    icon:SetSize(22 * ts, 22 * ts)
    icon:ClearAllPoints()
    if label:IsShown() then icon:SetPoint("BOTTOM", label, "TOP", 0, 2) else icon:SetPoint("BOTTOM", lastPlate, "CENTER", 0, 6) end
    icon:SetAlpha(fade)
    icon:Show()
  else
    icon:Hide()
  end
end)

-- ------------------------------------------------------------------ fishing: further out while the line is in
local FISHING_ICON = 136245
local function channelCheck()
  local ok, name, _, tx = pcall(UnitChannelInfo, "player")
  local now = ok and tx == FISHING_ICON or false
  if now ~= fishing then
    fishing = now
    G.ApplyCVars()
  end
end
I:On("UNIT_SPELLCAST_CHANNEL_START", function(u) if u == "player" then channelCheck() end end)
I:On("UNIT_SPELLCAST_CHANNEL_STOP", function(u) if u == "player" then I.After(1.5, channelCheck) end end)

-- ------------------------------------------------------------------ two gathering professions: alternate the trackings
local FIND = { herb = 2383, ore = 2580 }      -- Find Herbs, Find Minerals
local lastSwitchAt
local function trackingIndex(spellName)
  if not (C_Minimap and C_Minimap.GetNumTrackingTypes) then return end
  for i = 1, C_Minimap.GetNumTrackingTypes() do
    local info = C_Minimap.GetTrackingInfo(i)
    local nm = type(info) == "table" and info.name or info
    if nm == spellName then return i, type(info) == "table" and info.active end
  end
end
local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  return GetSpellInfo and (GetSpellInfo(id))
end
function G.SwitchTracking()
  local c = G.cfg()
  if not (c.switch and c.on) or (InCombatLockdown and InCombatLockdown()) then return end
  local p = professions()
  if not (p.herb and p.ore) then return end
  local hi, hon = trackingIndex(spellName(FIND.herb))
  local oi, oon = trackingIndex(spellName(FIND.ore))
  if not (hi and oi and C_Minimap.SetTracking) then return end
  if hon then pcall(C_Minimap.SetTracking, oi, true) else pcall(C_Minimap.SetTracking, hi, true) end
end
local moveAcc = 0
local moveFrame = CreateFrame("Frame")
moveFrame:SetScript("OnUpdate", function(_, el)
  if not G.loggedIn then return end
  moveAcc = moveAcc + el
  if moveAcc < 1 then return end
  moveAcc = 0
  local c = I.db and I.db.highlights
  if not (c and c.switch and c.on) or G.TheirsStill() then return end
  local here = D:PlayerPos()
  if not here then return end
  if not lastSwitchAt or lastSwitchAt.i ~= here.i then lastSwitchAt = here return end
  if D.Dist(here, lastSwitchAt) >= (c.switchYards or 15) then
    lastSwitchAt = here
    G.SwitchTracking()
  end
end)

-- ------------------------------------------------------------------ the interact key (the game's own)
function G.InteractKey() return GetBindingKey and GetBindingKey("INTERACTTARGET") end
function G.SetInteractKey(k)
  if InCombatLockdown and InCombatLockdown() then I:Print(L["key bindings can't change in combat."]) return end
  local old = G.InteractKey()
  if old then pcall(SetBinding, old) end
  if k then
    local taken = GetBindingAction and GetBindingAction(k)
    if taken and taken ~= "" and taken ~= "INTERACTTARGET" then I:Print(k .. " no longer does \"" .. (_G["BINDING_NAME_" .. taken] or taken) .. "\".") end
    if not SetBinding(k, "INTERACTTARGET") then I:Print(L["the game refused the key "] .. k .. ".") end
  end
  if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
end

-- ------------------------------------------------------------------ ignoring objects
function G.Ignore(name)
  if not name then
    find()
    local ok, n = pcall(UnitName, UNIT)
    name = ok and not S(n) and n or nil
  end
  if not name then I:Print(L["no object in front of you to ignore."]) return end
  local c = G.cfg()
  local k = name:lower()
  if c.ignored[k] then
    c.ignored[k] = nil
    I:Print(name .. L[" is no longer ignored."])
  else
    c.ignored[k] = name
    I:Print(name .. L[" won't light up any more (/everarrow glow ignore again on it to undo)."])
  end
end

-- ------------------------------------------------------------------ start / commands
function G.SetOn(on)
  local c = G.cfg()
  c.on = on and true or false
  G.ApplyCVars()
  if not c.on then cur.on = false; if hiddenPlate then gameName(hiddenPlate, true); hiddenPlate = nil end end
  I:Print(L["highlights "] .. (c.on and "on." or L["off - your own targeting settings are back."]))
end

-- ------------------------------------------------------------------ taking over from Questicus (R-4)
local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
-- your Questicus highlight settings, once (Questicus' patch note promises they come with you): the account's
-- the first time, each character's the first time on it. Never Questicus' "orig" (the game's own values).
function G.Import()
  -- (an older Questicus still running its own: it keeps changing them there - taken once it has handed over)
  if G.TheirsStill() then return end
  local QD, QC = rawget(_G, "QuesticusDB"), rawget(_G, "QuesticusChar")
  if not I.db.glowImported then
    I.db.glowImported = true
    local mine = I.db.highlights
    if type(QD) == "table" and type(QD.glow) == "table" and (mine == nil or (type(mine) == "table" and mine.fresh)) then
      I.db.highlights = copy(QD.glow)
      I.db.highlights.orig = nil
      filled = nil
    elseif type(mine) == "table" then mine.fresh = nil end
    if type(QD) == "table" and type(QD.glowWin) == "table" and I.db.glowWin == nil then I.db.glowWin = copy(QD.glowWin) end
  end
  if not I.char.glowImported then
    I.char.glowImported = true
    if type(QC) == "table" and type(QC.glowCats) == "table" and I.char.glowCats == nil then I.char.glowCats = copy(QC.glowCats) end
    if type(QC) == "table" and type(QC.glowCut) == "table" and I.char.glowCut == nil then I.char.glowCut = copy(QC.glowCut) end
  end
end
-- the game's own targeting values: Questicus still holding them (it set the highlight values and never gave
-- them back) - they are the real ones, so they become EverArrow's to give back, and Questicus lets them be.
-- (At PLAYER_LOGIN, not EverArrow's ADDON_LOADED: Questicus loads after EverArrow.)
function G.TakeOriginals()
  if G.TheirsStill() then return end
  local QD = rawget(_G, "QuesticusDB")
  local qo = type(QD) == "table" and type(QD.glow) == "table" and QD.glow.orig
  if type(qo) ~= "table" then return end
  local c = G.cfg()
  c.orig = c.orig or {}
  for n, v in pairs(qo) do c.orig[n] = v end       -- (Questicus' are older than anything EverArrow saw)
  QD.glow.orig = nil
end
I:On("PLAYER_LOGIN", function()
  G.Import()
  G.loggedIn = true
  G.cfg(); G.cats()
  G.TakeOriginals()
  I.After(1, G.ApplyCVars)
  -- (the nodes' table: loaded now, not at the first herb you run up to)
  I.After(6, function() if G.Active() and not I.InCombat() then D:Load() end end)
end)
I:On("PLAYER_ENTERING_WORLD", function() I.After(2, G.ApplyCVars) end)

local function status()
  local c = G.cfg()
  local p = professions()
  I:Print(L("highlights %s, effect %s, range %d, direction %d, exclusive %s, glow only %s", c.on and "on" or "off",
    c.effect, c.range, c.arc, tostring(c.exclusive), tostring(c.glowOnly)))
  local on = {}
  for _, k in ipairs(G.CATS) do if G.cats()[k] then on[#on + 1] = G.CAT_NAMES[k] end end
  I:Print(L["lit on this character: "] .. table.concat(on, ", ") .. L[" | herbalism "] .. tostring(p.herb and true or false) .. L[", mining "] .. tostring(p.ore and true or false))
  for _, n in ipairs(CV) do I:Print("  " .. n .. " = " .. tostring(getc(n))) end
  local cat, st, name, cursor = G.Classify()
  if cat then
    local okW, why = G.Wanted(cat, st, name)
    I:Print(L("in front of you: %s -> %s, %s (cursor %s), nameplate %s, %s", tostring(name), cat, st, tostring(cursor),
      plateOf() and "yes" or "NO", okW and "lit" or ("not lit: " .. tostring(why))))
  else
    I:Print(L["nothing in front of you the game picked (soft target)."])
  end
end

I:Command("glow", "highlights: /everarrow glow [on | off | effect <name> | ignore | ignore list | ignore clear | status | debug]", function(arg)
  local a = tostring(arg or ""):lower()
  local c = G.cfg()
  if a == "" then if G.ShowSettings then G.ShowSettings() else status() end
  elseif a == "on" then G.SetOn(true)
  elseif a == "off" then G.SetOn(false)
  elseif a == "status" then status()
  elseif a == "debug" then c.debug = not c.debug; I:Print(L["highlight diagnostics "] .. (c.debug and "on" or "off"))
  elseif a == "ignore" then G.Ignore()
  elseif a == "ignore list" then
    local l = {}
    for _, n in pairs(c.ignored) do l[#l + 1] = n end
    table.sort(l)
    I:Print(#l == 0 and "no object is ignored." or ("ignored: " .. table.concat(l, ", ")))
  elseif a == "ignore clear" then c.ignored = {}; I:Print(L["no object is ignored any more."])
  elseif a:match("^effect") then
    local e = a:match("^effect%s+(%S+)")
    if e and E[e] then c.effect = e; I:Print(L["effect: "] .. G.EFFECT_NAMES[e])
    else I:Print(L["effects: "] .. table.concat(G.EFFECT_ORDER, ", ") .. " (now " .. c.effect .. ")") end
  else
    I:Print(L["/everarrow glow [on | off | effect <name> | ignore | ignore list | ignore clear | status | debug]"])
  end
end)
