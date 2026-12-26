-- EverArrow: "Fly there" (audit 2026-12-26). At a flight master with a flight as the next thing on your way: a button on the flight map that takes
-- it, so you don't look for the place on the map. Or, if you set it so, it takes off by itself.
local I = EverArrow
local T, L = I.T, I.L
local TR, G = I.Travel, I.Guide
local Y = {}
I.Fly = Y

function Y.Mode() local m = I.db and I.db.fly; return (m == "auto" or m == "off") and m or "button" end
-- the flight your way takes from here: this step, or the next one when this one is the walk to the flight master
function Y.Wanted()
  local _, route, idx = G:Describe()
  local s = route and route.steps[idx]
  if s and s.type == "walk" and not s.final then s = route.steps[idx + 1] end
  if s and s.type == "fly" and s.node and not s.unplanned then return s.node end
end
local btn
local function host()
  for _, n in ipairs({ "FlightMapFrame", "TaxiFrame" }) do
    local f = rawget(_G, n)
    if type(f) == "table" and f.IsShown and f:IsShown() then return f end
  end
end
local function hide() if btn then btn:Hide(); btn.slot = nil end end
local function take(slot) if TakeTaxiNode then pcall(TakeTaxiNode, slot) end end
function Y.Show()
  hide()
  if not (I.ready and I.db) or Y.Mode() == "off" or TR:Planned() then return end
  local n = Y.Wanted()
  if not n then return end
  local slot, here = TR:SlotOf(n.id)
  if not slot or here then return end
  -- (Shift held: not this time)
  if Y.Mode() == "auto" and not (IsShiftKeyDown and IsShiftKeyDown()) then
    I:Print(L("Taking off for %s. (Hold Shift at the flight master to choose yourself.)", n.name))
    take(slot)
    return
  end
  if not btn then
    btn = T.Button(UIParent, "", 240, 30, true)
    btn:SetFrameStrata("DIALOG")
    btn:SetScript("OnClick", function(b) local s = b.slot; hide(); if s then take(s) end end)
  end
  local f = host()
  btn:ClearAllPoints()
  if f then btn:SetPoint("TOP", f, "BOTTOM", 0, -6) else btn:SetPoint("CENTER", 0, -220) end
  btn.label:SetText(L("Fly to %s", n.name:match("^(.-),") or n.name))
  btn:SetWidth(math.max(180, (btn.label:GetStringWidth() or 150) + 40))
  btn.slot = slot
  btn:Show()
end
-- (after the map has been read - Travel.lua, 0.2 s - and the step can have changed to the flight)
local open                                     -- (closed again meanwhile: nothing)
I:On("TAXIMAP_OPENED", function()
  local mine = {}
  open = mine
  I.After(0.35, function() if open == mine then pcall(Y.Show) end end)
end)
I:On("TAXIMAP_CLOSED", function() open = nil; hide() end)
I:On("IN_TAKEOFF", hide)
