-- EverArrow: your quests inside a dungeon, as the dungeon map shows them (user 2026-12-23: "what do quests look like on the map, and what do they
-- look like for different types, and is there visible steps if needed for quests on the map?").
-- A quest = its steps: something that has to be done first (kegs broken before Hurley comes), the lines of the quest log, the hand-in when that's in
-- here too. Each step has a type (its sign), its spots in here, the boss it's about, how far you are. Only what really has an order is numbered;
-- the game's log gives no order, so what comes before a boss is written down here (CALL). Quests somebody in here has for you are listed as new.
local I = EverArrow
local DG = I.Dungeon
local D = I.Data
local DQ = {}
I.DungeonQuests = DQ

-- the types: [kind] = { picture, what it is, the legend's line }
DQ.KIND = {
  take = { "dq_take", "Pick up", "Somebody here has a quest for you" },
  give = { "dq_give", "Hand in", "Take the quest back here" },
  kill = { "dq_kill", "Kill", "Enemies to defeat" },
  bag = { "dq_bag", "Collect", "Something to loot" },
  use = { "dq_use", "Use", "Something to click or use" },
  talk = { "dq_talk", "Talk", "Somebody to speak to" },
  find = { "dq_find", "Find a place", "Go there to finish it" },
  escort = { "dq_escort", "Escort", "Somebody to keep alive on the way" },
}
DQ.KINDS = { "take", "give", "kill", "bag", "use", "talk", "find", "escort" }

-- what has to be done before a boss is there (or can be reached): [instance] = { [boss's creature id] = { where, what, past = bosses behind it,
-- there = he stands there from the start, behind it: seeing him says nothing, only his fight does } }
-- (facts from Questicus' run guide, RunData.lua; test t64 checks that every spot exists)
DQ.CALL = {
  [36] = { [639] = { "o16398", "Fire the Defias Cannon at the iron door", there = true, past = { "Mr. Smite", "Cookie", "Captain Greenskin" } } },
  [43] = { [3654] = { "c3678", "Talk to the Disciple of Naralex and keep him alive" } },
  [48] = { [12876] = { "o177964", "Take the Fathom Core out of the Fathom Stone" }, [4829] = { "o21118", "Light the four fires, one at a time", there = true } },
  [70] = { [2748] = { "o130511", "Use the Altar of the Keepers together", there = true } },
  [109] = { [5710] = { "c5712", "Kill the six trolls on the balconies", there = true } },
  [129] = { [7355] = { "o148917", "Ring the gong three times, kill what comes" } },
  [209] = { [7273] = { "o141832", "Strike the gong with the Mallet of Zul'Farrak" } },
  [229] = { [10584] = { "o175584", "Use the pike on Urok's Tribute Pile" } },
  [230] = { [9537] = { "o164911", "Break the three Thunderbrew kegs" } },
  [289] = { [10506] = { "o175564", "Use the Blood of Innocents at the brazier" } },
  [329] = { [10440] = { "c10438", "Kill the acolytes in all three ziggurats", there = true, past = { "Magistrate Barthilas", "Ramstein the Gorger" } } },
  [429] = { [11492] = { "o176907", "Talk to Ironbark: he breaks the door", there = true, past = {} }, [11496] = { "o177259", "Switch off the five crystal generators", there = true } },
}

-- where a boss without a spot of his own comes: [instance] = { [his creature id] = the spot of ... } (from the same run guide)
DQ.AT = {
  [36] = { [643] = "c642" }, [43] = { [3654] = "c3679" }, [90] = { [7361] = "o146085" }, [129] = { [7355] = "o148917", [7356] = "o152097" },
  [209] = { [7273] = "o141832", [7275] = "c7604", [7796] = "c7604" }, [229] = { [10584] = "o175584", [10268] = "c10220" }, [230] = { [10096] = "o181074", [9537] = "o164911" },
  [289] = { [10506] = "o175564" }, [329] = { [10808] = "o176349", [10439] = "c10440" }, [48] = { [12876] = "o177964" },
}

local function plain(v) if v == nil or (I.Secret and I.Secret(v)) then return nil end return v end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function nameOf(key)
  local db, id = D.db, tonumber(tostring(key):sub(2))
  local rec = db and id and ((key:sub(1, 1) == "c" and db.npc or db.obj) or {})[id]
  return type(rec) == "table" and rec[1] or nil
end
local function points(inst, key)
  local out = {}
  for _, p in ipairs(DG.Index(inst).keys[key] or {}) do out[#out + 1] = { x = p.x, y = p.y, key = key } end
  return out
end
local function has(mask, k)
  mask = tonumber(mask) or 0
  return mask == 0 or math.floor(mask / 2 ^ (k - 1)) % 2 == 1
end
local function flag(v, bit) return math.floor((tonumber(v) or 0) / bit) % 2 == 1 end

-- ------------------------------------------------------------------ a boss who came (his fight began, or he was seen): what calls him is done
local called = {}                              -- { S = the visit, dead = its kills' table, [name] = true }
local function calledNow()
  local S = DG.State()
  if called.S ~= S or (called.dead and S and called.dead ~= S.dead) then called = { S = S, dead = S and S.dead } end
  if S and not called.dead then called.dead = S.dead end
  return called
end
local soon
-- fight: his fight began (else he was only seen)
local function came(name, fight)
  name = plain(name)
  if type(name) ~= "string" or not DG.State() or not DG.BossNamed(name) then return end
  local c = calledNow()
  if c[name] == "fight" or (c[name] and not fight) then return end
  c[name] = fight and "fight" or "seen"
  soon()
end
DQ.Came = came
local function unitCame(unit)
  if not DG.State() then return end
  local ok, n = pcall(UnitName, unit)
  if ok then came(n) end
end
I:On("PLAYER_TARGET_CHANGED", function() unitCame("target") end)
I:On("UPDATE_MOUSEOVER_UNIT", function() unitCame("mouseover") end)
I:On("NAME_PLATE_UNIT_ADDED", function(u) if plain(u) then unitCame(u) end end)
I:On("ENCOUNTER_START", function(id, name)
  if not DG.State() then return end
  DG.Bosses()
  came(plain(id) and DG.EncounterName(id), true); came(name, true)
end)

-- ------------------------------------------------------------------ quests somebody in here has for you
local givers = {}                              -- [instance] = { { qid, keys = { where he is in here } } }
local function giversIn(inst)
  if givers[inst] then return givers[inst] end
  local out = {}
  if not D:Load() then return out end
  local db, keys = D.db, DG.Index(inst).keys
  for qid, list in pairs(db.qg or {}) do
    local here, ends
    for _, k in ipairs(list) do if keys[k] then here = here or {}; here[#here + 1] = k end end
    -- (an object that only takes the quest back is sometimes listed as giving it: The Monument, Dark Iron Legacy)
    if here and #list > 1 then
      ends = {}
      for _, k in ipairs(db.qe and db.qe[qid] or {}) do ends[k] = true end
      for j = #here, 1, -1 do if here[j]:sub(1, 1) == "o" and ends[here[j]] then table.remove(here, j) end end
    end
    if here and #here > 0 then out[#out + 1] = { qid = qid, keys = here } end
  end
  table.sort(out, function(a, b) return a.qid < b.qid end)
  givers[inst] = out
  return out
end
local function done(qid)
  if not (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) then return nil end
  local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
  v = ok and plain(v)
  if v == nil then return nil end
  return v == true
end
-- can you take it? Only when everything known says so
function DQ.CanTake(qid, inLog)
  local db = D.db
  local q, x = db.quest and db.quest[qid], db.qx and db.qx[qid]
  if not q or not x or inLog[qid] or done(qid) ~= false then return false end
  -- (the log can leave out quests under a folded heading)
  if C_QuestLog.IsOnQuest then
    local okQ, on = pcall(C_QuestLog.IsOnQuest, qid)
    if okQ and plain(on) ~= false then return false end
  end
  if db.qgone and db.qgone[qid] then return false end
  local fl = db.qflag and db.qflag[qid]
  if type(fl) == "string" and fl:find("[uenp]") then return false end
  local okL, lvl = pcall(UnitLevel, "player")
  lvl = okL and tonumber(plain(lvl))
  if not lvl or lvl < (tonumber(q[3]) or 1) then return false end
  local okR, _, _, race = pcall(UnitRace or function() end, "player")
  race = okR and tonumber(plain(race))
  if (tonumber(x[1]) or 0) ~= 0 and not (race and has(x[1], race)) then return false end
  local okC, _, _, class = pcall(UnitClass, "player")
  class = okC and tonumber(plain(class))
  if (tonumber(x[2]) or 0) ~= 0 and not (class and has(x[2], class)) then return false end
  if x[14] or x[19] then return false end      -- (a skill or a standing: not judged here)
  if type(x[3]) == "table" and #x[3] > 0 then
    local any
    for _, p in ipairs(x[3]) do if done(math.abs(p)) then any = true end end
    if not any then return false end
  end
  for _, p in ipairs(type(x[4]) == "table" and x[4] or {}) do if not done(math.abs(p)) then return false end end
  for _, p in ipairs(type(x[5]) == "table" and x[5] or {}) do if inLog[p] or done(p) then return false end end
  if x[17] and not inLog[x[17]] then return false end
  return true
end

-- ------------------------------------------------------------------ the list
local function kindOf(o, entries, escort)
  local t = plain(o.type)
  if t == "item" then return "bag" end
  if t == "object" then return "use" end
  if t == "monster" then
    for _, e in ipairs(entries) do
      if type(e.key) == "string" and I.Objectives and I.Objectives.Fixed and I.Objectives.Fixed(e.key) then return "talk" end
    end
    return "kill"
  end
  if escort then return "escort" end
  if t == "event" or t == "areatrigger" then return "find" end
  if t == "spell" or t == "progressbar" then return "use" end
  return "kill"
end
local function step(q, s)
  s.q, s.k = q, #q.steps + 1
  s.spots = s.spots or {}
  q.steps[s.k] = s
  return s
end
-- every spot's boss, when each one is a boss's: { [name] = true } and the rest of the spots
local function bossesOf(spots, bossKey)
  local names, rest
  for _, p in ipairs(spots) do
    local b = bossKey[p.key]
    if b then names = names or {}; names[b.name] = names[b.name] or b else rest = rest or {}; rest[#rest + 1] = p end
  end
  return names, rest or {}
end
local function build()
  local S = DG.State()
  if not (S and D:Load()) then return {} end
  local db, inst = D.db, S.inst
  local keys = DG.Index(inst).keys
  local bossKey, order, bossId = {}, {}, {}
  for k, b in ipairs(DG.Bosses()) do if b.id then bossId[b.id] = b end if b.key then bossKey[b.key] = b end; order[b.name] = k end
  for _, b in ipairs(DG.Rares()) do if b.key and not bossKey[b.key] then bossKey[b.key] = b end end
  local out, inLog = {}, {}
  local log = DG.QuestIds()
  for _, qid in ipairs(log) do inLog[qid] = true end
  for _, qid in ipairs(log) do
    local entries = DG.QuestEntries(qid) or {}
    local okO, objs = false, nil
    if C_QuestLog and C_QuestLog.GetQuestObjectives then okO, objs = pcall(C_QuestLog.GetQuestObjectives, qid) end
    objs = okO and type(objs) == "table" and objs or {}
    local enders, giveAt = db.qe and db.qe[qid] or {}, nil
    for _, k in ipairs(enders) do if keys[k] then giveAt = k; break end end
    -- (what it wants from a boss nobody has recorded a spot for: he's still what it's about)
    local x = db.qx and db.qx[qid] or {}
    local about = {}
    for _, c in ipairs(type(x[8]) == "table" and x[8] or {}) do local b = bossId[c]; if b and not b.x then about[#about + 1] = { b = b, word = b.name } end end
    for _, it in ipairs(type(x[10]) == "table" and x[10] or {}) do
      it = type(it) == "table" and it[1] or it
      local from = db.drop and db.drop[it]
      for j = 1, type(from) == "table" and #from - 1 or 0, 2 do
        local b = bossId[from[j]]
        if b and not b.x then about[#about + 1] = { b = b, word = db.item and db.item[it] and db.item[it][1] } end
      end
    end
    if #entries > 0 or giveAt or #about > 0 then
      local escort = flag(x[12], 2) and flag(x[13], 2)
      local q = { qid = qid, name = DG.QuestTitle(qid), steps = {} }
      local tied = {}
      for _, e in ipairs(entries) do
        local oi = e.obj or (#objs == 1 and 1) or 0
        tied[oi] = tied[oi] or {}
        table.insert(tied[oi], e)
      end
      local open = false
      local function add(o, oi, list)
        local fin = o and o.finished == true or false
        local spots = {}
        for _, e in ipairs(list) do if e.pt and e.pt.i == inst then spots[#spots + 1] = { x = e.pt.x, y = e.pt.y, key = e.key, name = e.name } end end
        local bs, rest = bossesOf(spots, bossKey)
        local text = o and plain(o.text)
        for _, a in ipairs(about) do
          if o and (#objs == 1 or type(text) == "string" and a.word and text:find(a.word, 1, true)) then bs = bs or {}; bs[a.b.name] = a.b end
        end
        text = type(text) == "string" and DG.ObjectiveName(text) or list[1] and list[1].name or "Something to do here"
        local have, need = o and tonumber(plain(o.numFulfilled)), o and tonumber(plain(o.numRequired))
        -- (what calls the only boss it's about, before it)
        local one, n = nil, 0
        for _, b in pairs(bs or {}) do one, n = b, n + 1 end
        local c = one and n == 1 and #rest == 0 and DQ.CALL[inst] and DQ.CALL[inst][one.id]
        local first
        if c and #points(inst, c[1]) > 0 then
          local how = calledNow()[one.name]
          local came2 = fin or DG.IsDead(one.name) or how == "fight" or (how == "seen" and not c.there) or false
          for _, b in ipairs(c.past or {}) do if DG.IsDead(b) then came2 = true end end
          first = step(q, { kind = c[1]:sub(1, 1) == "c" and (c[2]:find("^Talk") and "talk" or "kill") or "use", text = c[2], spots = points(inst, c[1]), done = came2, what = "call", boss1 = one.name })
          q.ordered = true
        end
        -- (an item only he has: from whom)
        if one and n == 1 and #rest == 0 and o and plain(o.type) == "item" and I.DungeonMap then text = text .. " - " .. I.DungeonMap.Short(one.name) end
        local s = step(q, { kind = o and kindOf(o, list, escort) or "use", text = text, spots = rest, bosses = bs, obj = oi > 0 and oi or nil, done = fin, what = "obj",
          have = have, need = need, after = first })
        if not fin then open = true end
        return s
      end
      for oi, o in ipairs(objs) do if type(o) == "table" then add(o, oi, tied[oi] or {}) end end
      -- (spots no line of the log names: one step for each kind of creature / object, open while anything is)
      if tied[0] then
        local by, seq = {}, {}
        for _, e in ipairs(tied[0]) do
          if not by[e.key] then by[e.key] = {}; seq[#seq + 1] = e.key end
          table.insert(by[e.key], e)
        end
        local was = open
        for _, k in ipairs(seq) do if #q.steps < 12 then local s = add(nil, 0, by[k]); s.done = #objs > 0 and not was; s.loose = true end end
        open = was or #objs == 0
      end
      if giveAt then
        local who = nameOf(giveAt)
        step(q, { kind = "give", text = (giveAt:sub(1, 1) == "o" and "Hand in at " or "Hand in to ") .. (who or "somebody here"), spots = points(inst, giveAt), what = "give", needs = true, ready = not open })
        if #q.steps > 1 then q.ordered = true end
      elseif enders[1] then
        local who = nameOf(enders[1])
        q.back = who and ((enders[1]:sub(1, 1) == "o" and "Hand in at " or "Hand in to ") .. who) or nil
      end
      q.complete = not open and not giveAt
      -- (later: what can't be done yet)
      for _, s in ipairs(q.steps) do
        s.later = not s.done and ((s.after and not s.after.done) or (s.what == "give" and open)) or false
        if not s.done and not s.later and not q.now then q.now = s end
      end
      out[#out + 1] = q
    end
  end
  for _, g in ipairs(giversIn(inst)) do
    if DQ.CanTake(g.qid, inLog) then
      local spots = {}
      for _, k in ipairs(g.keys) do for _, p in ipairs(points(inst, k)) do spots[#spots + 1] = p end end
      local title = DG.QuestTitle(g.qid)
      local q = { qid = g.qid, name = title ~= "Quest" and title or (db.quest[g.qid] or {})[1] or "Quest", new = true, steps = {} }
      q.now = step(q, { kind = "take", text = (g.keys[1]:sub(1, 1) == "o" and "Pick up at " or "Pick up from ") .. (nameOf(g.keys[1]) or "somebody here"), spots = spots, what = "take" })
      out[#out + 1] = q
    end
  end
  -- (in the order of the bosses they're about, or are nearest to: it stays the same while you walk)
  for _, q in ipairs(out) do
    local at, bd
    for _, s in ipairs(q.steps) do
      for name in pairs(s.bosses or {}) do if order[name] and (not at or order[name] < at) then at = order[name] end end
    end
    if not at then
      local p
      for _, s in ipairs(q.steps) do p = p or s.spots[1] end
      for _, b in ipairs(DG.Bosses()) do
        if p and b.x then local d = dist(p, b); if not bd or d < bd then at, bd = order[b.name] + 0.5, d end end
      end
    end
    q.at = (q.complete and 1000 or 0) + (at or 500)
  end
  table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.qid < b.qid end)
  return out
end
local list, listAt, listS = nil, -1, nil
function DQ.List()
  local S = DG.State()
  if not S then return {} end
  local t = GetTime and GetTime() or 0
  if list and listS == S and t - listAt < 1 then return list end
  local ok, l = pcall(build)
  if not ok then I:Debug("dungeon quests: " .. tostring(l)); l = {} end
  list, listAt, listS = l, t, S
  return l
end
function DQ.Forget() list = nil end
function DQ.Get(qid) for _, q in ipairs(DQ.List()) do if q.qid == qid then return q end end end
-- the quest a boss's sign shows: the one picked first, then the first with something open -> quest, step
function DQ.OnBoss(name, qid)
  local fq, fs
  for _, q in ipairs(DQ.List()) do
    for _, s in ipairs(q.steps) do
      if s.bosses and s.bosses[name] and not s.done then
        if q.qid == qid then return q, s end
        if not fq or (fs.later and not s.later) then fq, fs = q, s end
      end
    end
  end
  return fq, fs
end
-- the spots a step is at: its own, or its bosses' -> { x, y, boss }
function DQ.Spots(s)
  local out = {}
  for _, p in ipairs(s.spots) do out[#out + 1] = p end
  for name, b in pairs(s.bosses or {}) do
    if not DG.IsDead(name) then
      local x, y = DG.BossSpot(b)
      if x then out[#out + 1] = { x = x, y = y, boss = name, key = b.key, name = name } end
    end
  end
  return out
end
-- the nearest of them to where you are (or to the first)
-- (as the crow flies a spot behind a wall looks close: of the four nearest groups of them the one with the shortest walk; it's chosen again
-- when you've gone a good way, not at every step)
local near = {}                                -- [step] = { where you were, how many spots, the spot }
function DQ.Nearest(s)
  local e = DG.Estimate()
  local spots = DQ.Spots(s)
  if #spots == 0 then return nil end
  if not e then return spots[1] end
  local S = DG.State()
  local id = S.inst .. ":" .. s.q.qid .. ":" .. s.k
  local was = near[id]
  if was and was.n == #spots and dist(was.e, e) < 60 then
    for _, p in ipairs(spots) do if p.x == was.x and p.y == was.y then return p end end
  end
  table.sort(spots, function(a, b) return dist(e, a) < dist(e, b) end)
  local pick = {}
  for _, p in ipairs(spots) do
    local own = true
    for _, o in ipairs(pick) do if dist(o, p) < 45 then own = false; break end end
    if own then pick[#pick + 1] = p end
    if #pick == 4 then break end
  end
  local best, bd = pick[1], nil
  local Mh = I.Mesh
  if #pick > 1 and Mh and Mh.Has and Mh.Has(S.inst) then
    for _, p in ipairs(pick) do
      local ok, way = pcall(Mh.Path, S.inst, e.x, e.y, p.x, p.y, { az = e.z })
      if ok and type(way) == "table" and #way > 0 then
        local d, at = 0, e
        for _, w in ipairs(way) do d = d + dist(at, w); at = w end
        if not bd or d < bd then best, bd = p, d end
      end
    end
  end
  near[id] = { e = { x = e.x, y = e.y }, n = #spots, x = best.x, y = best.y }
  return best
end

-- ------------------------------------------------------------------ led through a quest, step by step
local lead                                     -- { qid, step key }
local function idOf(s) return s.q.qid .. ":" .. s.what .. ":" .. tostring(s.obj or s.boss1 or s.k) end
function DQ.Leading(qid)
  local p = DG.Picked()
  return p ~= nil and p.qid == qid
end
-- p: the spot (nil: the nearest)
function DQ.Lead(s, p)
  p = p or DQ.Nearest(s)
  if not p then return false end
  local was = DG.Picked()
  lead = { id = idOf(s), qid = s.q.qid }
  local title = s.q.name .. ": " .. s.text
  if s.what == "obj" and not s.loose then
    DG.Pick({ kind = "quest", qid = s.q.qid, obj = s.obj, key = p.key, x = p.x, y = p.y, title = title })
  else
    DG.Pick({ kind = "qstep", qid = s.q.qid, key = p.key, x = p.x, y = p.y, title = title })
  end
  if was and not DG.Picked() then lead = nil end          -- (the same spot again: off)
  return DG.Picked() ~= nil
end
function DQ.Stop() lead = nil; if DG.Picked() then DG.Pick(nil) end end
local function find(id) for _, q in ipairs(DQ.List()) do for _, s in ipairs(q.steps) do if idOf(s) == id then return s, q end end end end
-- the step you're led to is done: the quest's next one (one you ended yourself, or another pick, ends it)
function DQ.Follow()
  if not DG.State() then lead = nil return end
  local p = DG.Picked()
  if not lead then return end
  if p and p.qid ~= lead.qid then lead = nil return end
  local s, q = find(lead.id)
  q = q or DQ.Get(lead.qid)
  local over = not s or s.done
  if not over then
    if not p then lead = nil end
    return
  end
  if p then DG.Pick(nil) end
  local nxt = q and q.now
  if not nxt or not DQ.Nearest(nxt) then lead = nil return end
  I.Providers.auto = true                                       -- (by itself: not your word - Providers.lua)
  pcall(DQ.Lead, nxt)
  I.Providers.auto = nil
end
function soon() DQ.Forget(); if DG.State() then I.Throttle("eadqf", 0.7, function() DQ.Forget(); pcall(DQ.Follow); if I.DungeonMap then I.DungeonMap.Draw() end end) end end
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "IN_DUNGEON" }) do I:On(e, soon) end
I:On("IN_DUNGEON_PICK", function() DQ.Forget() end)
