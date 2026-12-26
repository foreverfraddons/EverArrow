-- EverArrow in your language (audit 2026-12-26): the steps, the bar, the settings and the chat lines. The code stays English as written; what is
-- shown goes through I.Tr, which knows whole phrases and phrases with a gap ("Go to the flight master in %s"). What it doesn't know stays as it
-- is. The packs are LangPacks.lua's; English needs nothing: then I.Tr hands everything back at once.
local I = EverArrow
local LG = {}
I.Lang = LG

local pack                                    -- { ["English"] = "translation" }
local pats, memo, held = {}, {}, 0
local SPECIAL = "[%^%$%(%)%%%.%[%]%*%+%-%?]"
-- "Fly to %s, about %d" -> "^Fly to (.-), about (%-?%d+)$", and in which order its gaps go into the translation ("%2$s": the second)
local function compile(en, tr)
  local p, n, at = "^", 0, 1
  while true do
    local a, b, kind = en:find("%%([sd])", at)
    p = p .. en:sub(at, (a or 0) - 1):gsub(SPECIAL, "%%%0")
    if not a then break end
    n = n + 1
    p = p .. (kind == "d" and "(%-?%d+)" or "(.-)")
    at = b + 1
  end
  -- (the words before the first gap: a quick look whether it can fit at all)
  local first = en:find("%%[sd]") or 1
  return { pat = p .. "$", tr = tr, head = en:sub(1, first - 1), tail = en:match("%%[sd]([^%%]*)$") or "", n = n, len = #en - 2 * n }
end
local function fill(tr, args)
  local k = 0
  return (tr:gsub("%%(%d?)%$?([sd])", function(which)
    k = k + 1
    return args[tonumber(which) or k] or ""
  end))
end
local one
local function known(t)
  local v = pack[t]
  if v then return v end
  v = I.L[t]                                             -- (the highlights' own phrases: HighlightsLocale.lua)
  if v ~= t then return v end
  for _, p in ipairs(pats) do
    if #t >= p.len and t:sub(1, #p.head) == p.head and (p.tail == "" or t:sub(-#p.tail) == p.tail) then
      local got = { t:match(p.pat) }
      if got[1] then
        for k, g in ipairs(got) do got[k] = one(g) end
        return fill(p.tr, got)
      end
    end
  end
end
-- (one line; colours round the whole of it, and "a, b" where only the parts are known)
function one(t)
  if t == "" or not t:find("%a") then return t end
  local v = known(t)
  if v then return v end
  local a, mid, z = t:match("^(|c%x%x%x%x%x%x%x%x)(.-)(|r)$")
  if a and not mid:find("|c", 1, true) then return a .. one(mid) .. z end
  local x, y = t:match("^(.-), (.+)$")
  if x then
    local kx, ky = known(x), known(y)
    -- (a capital the second part has only on its own)
    if kx or ky then return (kx or x) .. ", " .. (ky or one(y)) end
  end
  return t
end
function I.Tr(t)
  if not pack or type(t) ~= "string" or I.Secret(t) then return t end
  local m = memo[t]
  if m then return m end
  local out
  if known(t) then out = known(t)
  elseif t:find("\n", 1, true) then out = t:gsub("[^\n]+", one)
  else out = one(t) end
  held = held + 1
  if held > 600 then wipe(memo); held = 1 end          -- (distances and clocks make new ones all the time)
  memo[t] = out
  return out
end
function LG.Use(p)
  pack, pats, memo, held = nil, {}, {}, 0
  if type(p) ~= "table" or not next(p) then return end
  pack = p
  for en, tr in pairs(p) do
    if en:find("%%[sd]") then pats[#pats + 1] = compile(en, tr) end
  end
  -- (the longest first: "Go to the flight master in %s" before "Go to %s")
  table.sort(pats, function(a, b) if a.len ~= b.len then return a.len > b.len end return a.pat < b.pat end)
  I.AddPhrases(p)
end
function LG.On() return pack ~= nil end
-- a font string that translates what is written on it (only in another language than English)
function LG.Wear(fs)
  if not pack or fs.eaPlain then return fs end
  local set = fs.SetText
  fs.eaPlain = set
  fs.SetText = function(s, t, ...) return set(s, I.Tr(t), ...) end
  return fs
end
