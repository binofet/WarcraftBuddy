-- Caught short by a player (world/life.lua flee): struck while low on mana,
-- under half health or resting is a reason to run; and rest_off: not down to
-- eat or drink with an enemy player within 40 yd.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moved = {}, {}
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, moved = {}, { life = {} }, {}, {}
  wb = setmetatable({ name = "Zulzin", log = function(t) said[#said + 1] = t end,
    approach = function() return true end,
    move_to = function(x, y, z) moved[#moved + 1] = { x = x, y = y } return true end },
    { __index = function() return function() end end })
  local life = include("life")
  inc["class"].escape = function() return false end
  return life
end
local function player(level, d) return { guid = "p", is_player = true, hostile = true, targeting_me = true, level = level, distance = d or 10, x = -(d or 10), y = 0, z = 0 } end
local function o(tick, hp, mana, units)
  return { tick = tick, map = 0, x = 0, y = 0, z = 0, level = 30, in_combat = true, moving = false, units = units, objects = {}, party = {},
           health = hp, max_health = 100, power = mana, max_power = 100, power_type = 0, auras = {} }
end
local side = { hubs = { { name = "Town", map = 0, x = 300, y = 0, z = 0, from = 1, to = 60 } } }

local life = setup()
expect(life.flee(o(100, 100, 90, { player(30) }), side) == false and not has("caught short"), "one player, full: no run")
life = setup()
expect(life.flee(o(100, 100, 20, { player(30) }), side) == true and has("caught short by a player (level 30): mana 20%"), "one player, mana 20%: runs, said")
expect(has("running to") and has("caught short by 1 player (level 30)"), "the run line says why")
life.flee(o(110, 100, 20, { player(30) }), side)
local n = 0 for _, l in ipairs(said) do if l:find("caught short by a player", 1, true) then n = n + 1 end end
expect(n == 1, "said once per trigger", n)
life = setup()
expect(life.flee(o(100, 40, 90, { player(30) }), side) == true and has("health 40%"), "one player, health 40%: runs")
life = setup()
memory.errands = { resting = { since = 90 } }
expect(life.flee(o(100, 90, 90, { player(30) }), side) == true and has("caught resting"), "struck while resting: runs")
-- Only at the first hit: low mana late in a fight we chose to stand is not a reason.
life = setup()
life.flee(o(100, 100, 90, { player(30) }), side)
expect(life.flee(o(120, 100, 20, { player(30) }), side) == false and not has("caught short"), "low later in the fight: no run")
-- Held twenty seconds, then judged afresh.
life = setup()
life.flee(o(100, 100, 20, { player(30) }), side)
expect(life.flee(o(170, 100, 90, { player(30) }), side) == true, "held while the twenty seconds last")

-- Resting: off away from an enemy player within 40 yd first.
life = setup()
local r = o(200, 60, 90, { player(30, 25) }) r.in_combat = false
expect(life.rest_off(r, memory.life) == true and moved[1] and moved[1].x > 0 and has("moving off before resting"), "low, a player 25 yd off: moving off", moved[1] and moved[1].x)
life = setup()
r = o(200, 60, 90, { player(30, 60) }) r.in_combat = false
expect(life.rest_off(r, memory.life) == false, "the player 60 yd off: rest as before")
life = setup()
r = o(200, 95, 95, { player(30, 25) }) r.in_combat = false
expect(life.rest_off(r, memory.life) == false, "no need to rest: nothing")
-- By a guard, or at our inn: stay, not walked away from it.
life = setup()
r = o(200, 60, 90, { player(30, 25), { guid = "g", is_player = false, hostile = false, level = 60, distance = 12, x = 12, y = 0, z = 0 } }) r.in_combat = false
expect(life.rest_off(r, memory.life) == false and #moved == 0, "a guard 12 yd off: stays", #moved)
life = setup()
wb.home = function() return 0, 40, 0, 0 end
r = o(200, 60, 90, { player(30, 25) }) r.in_combat = false
expect(life.rest_off(r, memory.life) == false and #moved == 0, "at our inn (40 yd): stays", #moved)
if bad > 0 then error(bad .. " wrong") end
