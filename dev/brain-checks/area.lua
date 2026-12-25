-- A shaman's Chain Lightning goes by the foes of the fight within ten yards
-- of the one it is cast at: Lightning Bolt at one or two, the chain at three.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local chain, bolt = "Chain Lightning", "Lightning Bolt"
local function first(places)
  inc, memory = { bars = false }, {}
  wb = {}
  local shaman = include("classes/shaman")
  local units = {}
  for i, at in ipairs(places) do
    units[i] = { guid = "e" .. i, hostile = true, health = 1000, max_health = 1000, distance = 25, x = at[1], y = at[2], unit_flags = at[3] == false and 0 or 0x80000 }
  end
  local cast
  local no = function() return false end
  local c = setmetatable({ enemy = units[1], dist = 25, hp = 1, mana = 1,
    obs = { tick = 5, level = 40, in_combat = true, moving = false, units = units, presses = {}, x = 0, y = 0 },
    known = function() return true end, ready = function() return true end,
    cast = function(n) if n == chain or n == bolt then cast = cast or n return true end return false end },
    { __index = function() return no end })
  shaman.fight(c)
  return cast
end
local function case(want, what, places) local got = first(places) expect(got == want, what, got) end
case(bolt, "one foe: Lightning Bolt", { { 25, 0 } })
case(bolt, "two foes together: Lightning Bolt", { { 25, 0 }, { 27, 3 } })
case(chain, "three foes together: Chain Lightning", { { 25, 0 }, { 27, 3 }, { 22, -4 } })
case(bolt, "three foes, two of them thirty yards from the target: Lightning Bolt", { { 25, 0 }, { 25, 30 }, { -5, 0 } })
case(bolt, "three together, one of them not in the fight: Lightning Bolt", { { 25, 0 }, { 27, 3 }, { 22, -4, false } })
if bad > 0 then error("failed: " .. bad) end
