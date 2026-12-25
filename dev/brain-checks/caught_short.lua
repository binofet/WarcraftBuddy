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
-- Risen after a death to players: ground first, 150 yd from where the last
-- of them was seen, and only then rest (Thrall, 24 Dec).
do
  local life = setup()
  memory.stats = { stuck = 0 }
  memory.life.pvp_rose = { at = 190, map = 0, x = -20, y = 0 }
  local r = o(200, 50, 90, {}) r.in_combat = false
  expect(life.ground_first(r, memory.life) == true and has("150 yd off from -20 0"), "up at half health, 20 yd from where they were: walking off, no rest", said[#said])
  r = o(260, 50, 90, {}) r.in_combat, r.x = false, 135
  expect(life.ground_first(r, memory.life) == false and has("now to rest"), "155 yd off: now it may rest")
  r = o(300, 50, 90, {}) r.in_combat, r.x = false, 0
  expect(life.ground_first(r, memory.life) == false, "and it is not sent off a second time")
  -- A fight that comes to us is fought.
  life = setup()
  memory.life.pvp_rose = { at = 190, map = 0, x = -20, y = 0 }
  expect(life.ground_first(o(200, 50, 90, { player(30) }), memory.life) == false, "in combat: no walking off")
  -- Two minutes on: its ordinary business.
  life = setup()
  memory.life.pvp_rose = { at = 190, map = 0, x = -20, y = 0 }
  r = o(190 + 500, 50, 90, {}) r.in_combat = false
  expect(life.ground_first(r, memory.life) == false, "two minutes after getting up: no longer")
  -- For ten minutes a player in sight at 60 yd ends the rest; after that, 40 as before.
  life = setup()
  memory.life.pvp_rose = { at = 190, map = 0, x = -400, y = 0, done = true }
  r = o(600, 60, 90, { player(30, 60) }) r.in_combat = false
  expect(life.rest_off(r, memory.life) == true, "ten minutes after players killed us: one in sight 60 yd off, no rest")
end
-- The town closed to us for its players: the flight does not run there.
do
  local life = setup()
  life.flee(o(100, 100, 20, { player(30) }), side)
  expect(has("running to Town"), "the town open: the flight runs to it")
  life = setup()
  include("quest").contest(o(99, 100, 100, {}), 300, 0, 1500, 14400)
  local went = life.flee(o(100, 100, 20, { player(30) }), side)
  expect(went == true and not has("running to Town") and has("running to away from them (the town is closed to us), 300 yd"),
         "the town closed: 300 yd straight away from them", said[#said])
  expect(moved[#moved] == nil or moved[#moved].x > 0, "away: east, the player being west of us", moved[#moved] and moved[#moved].x)
end
if bad > 0 then error(bad .. " wrong") end
