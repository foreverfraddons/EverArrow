-- EverArrow: how much of each frame it takes in a real session (audit 2026-12-26). The game measures every addon itself (C_AddOnProfiler);
-- this only reads that now and then, keeps one line for each version, and says whether it stays within its own limits:
-- half a millisecond a frame on average, and no more than one frame over 50 ms in a thousand seconds of play.
-- /everarrow perf shows it; the last versions are kept to compare.
local I = EverArrow
local L = I.L
local F = {}
I.Perf = F
F.LIMIT = { avg = 0.5, slow = 1 / 1000 }

local function metric(name)
  local A, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
  if not (A and A.GetAddOnMetric and E and E[name]) then return nil end
  local ok, v = pcall(A.GetAddOnMetric, I.name, E[name])
  return ok and type(v) == "number" and not I.Secret(v) and v or nil
end
local function on()
  local A = C_AddOnProfiler
  if not (A and A.GetAddOnMetric) then return false end
  if A.IsEnabled then local ok, v = pcall(A.IsEnabled); if ok and v == false then return false end end
  return true
end
-- this session so far -> { avg, peak (ms), over5, over10, over50 (frames), secs } | nil
local since
function F.Now()
  if not on() then return nil end
  local r = { avg = metric("SessionAverageTime"), recent = metric("RecentAverageTime"), peak = metric("PeakTime"), over5 = metric("CountTimeOver5Ms"), over10 = metric("CountTimeOver10Ms"), over50 = metric("CountTimeOver50Ms"),
    secs = since and GetTime() - since or 0 }
  return r.avg and r or nil
end
function F.Fits(r)
  if not (r and r.avg) then return nil end
  return r.avg <= F.LIMIT.avg and (r.over50 or 0) <= math.max(1, (r.secs or 0) * F.LIMIT.slow)
end
-- (one line a version: the longest session's numbers stand for it)
local function keep()
  local r = F.Now()
  if not r or not I.db or r.secs < 300 then return end
  local all = type(I.db.perf) == "table" and I.db.perf or {}
  I.db.perf = all
  local o = all[I.REV]
  if type(o) ~= "table" or (o.secs or 0) <= r.secs then
    all[I.REV] = { v = I.version, avg = r.avg, peak = r.peak, over5 = r.over5, over10 = r.over10, over50 = r.over50, secs = math.floor(r.secs), at = time and time() or 0 }
  end
  local revs = {}
  for k in pairs(all) do if type(k) == "number" then revs[#revs + 1] = k else all[k] = nil end end
  table.sort(revs)
  while #revs > 8 do all[table.remove(revs, 1)] = nil end
end
F.Keep = keep
I:On("IN_READY", function() since = GetTime() end)
I:On("PLAYER_LOGOUT", function() pcall(keep) end)
local function line(r) return ("%.2f ms a frame, the longest %.0f ms; %d frames over 5 ms, %d over 10, %d over 50, in %s"):format(r.avg, r.peak or 0, r.over5 or 0, r.over10 or 0, r.over50 or 0, I.Time(r.secs or 0)) end
I:Command("perf", "how much of each frame EverArrow takes", function()
  local r = F.Now()
  if not r then I:Print("This client doesn't measure addons (or it's switched off), so there is nothing to show.") return end
  I:Print(I.version .. ": " .. line(r) .. ". " .. (F.Fits(r) and "|cff7fdc5aWithin its limits.|r" or "|cffff6152Over its limits.|r"))
  -- (asked for by hand only: counting every addon's memory takes a moment itself)
  if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage and not I.InCombat() then
    pcall(UpdateAddOnMemoryUsage)
    local ok, kb = pcall(GetAddOnMemoryUsage, I.name)
    local ok2, nav = pcall(GetAddOnMemoryUsage, "ForeverDB_Nav")
    if ok and type(kb) == "number" then I:Print(("Memory: %.1f MB, the walking map %.1f MB."):format(kb / 1024, ok2 and type(nav) == "number" and nav / 1024 or 0)) end
  end
  local revs = {}
  for k, o in pairs(I.db.perf or {}) do if type(k) == "number" and k ~= I.REV and type(o) == "table" and type(o.avg) == "number" then revs[#revs + 1] = k end end
  table.sort(revs, function(a, b) return a > b end)
  for k = 1, math.min(3, #revs) do local o = I.db.perf[revs[k]]; I:Print("  " .. tostring(o.v) .. ": " .. line(o)) end
end)
