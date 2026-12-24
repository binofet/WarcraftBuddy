-- class.lua: a class file's escape press at the chaser behind us, on the run.
-- Without { turn = true } c.cast refuses it (as in a fight); with it, we stop,
-- turn to it, and press on the next tick (Varian, 23 Dec). Harness after
-- Varian's dev/brain-checks/escape.lua.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local function scene(turn, aura)
  inc, memory = { bars = false }, {}
  local pressed, stopped, faced = {}, 0, nil
  local book = { { id = 101, name = "Hamstring", level = 10 } }
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if i ~= 101 then return nil end
      return { name = "Hamstring", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 5, range_friend = 5,
               range_min = 0, effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { aura or 33, 0, 0 }, targets = { 0, 0, 0 } }
    end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end,
    pet = function() return nil end, item = function() return nil end,
    stop = function() stopped = stopped + 1 end, face_unit = function(g) faced = g end,
    cast = function(i) pressed[#pressed + 1] = i return #pressed end }, { __index = function() return none end })
  inc["classes/warrior"] = { escape = function(c, chaser) return c.cast("Hamstring", chaser, turn and { turn = true } or nil) end }
  local class = include("class")
  local chaser = { guid = "foe", hostile = true, dead = false, health = 1000, max_health = 1000, x = -3, y = 0, z = 0, distance = 3, bearing = 3,
                   moving = true, targeting_me = true, is_player = true, class = 1, level = 30 }
  local o = { guid = "me", class = 1, tick = 100, time = 25, level = 30, health = 800, max_health = 1000, power = 100, max_power = 100,
              moving = true, move_remaining = 80, power_type = 1, base_mana = 500, x = 0, y = 0, z = 0, in_combat = true,
              units = { chaser }, items = {}, auras = {}, presses = {}, party = {} }
  local spent = class.escape(o, chaser, { slowed = true, foes = 1 })
  return spent, #pressed, stopped, faced
end

local spent, n, stopped = scene(false)
expect(not spent and n == 0 and stopped == 0, "behind us on the run, no turn asked: refused, the run goes on", tostring(spent) .. "/" .. n)
spent, n, stopped, faced = scene(true)
expect(spent and n == 0 and stopped == 1 and faced == "foe", "with turn: stopped and turned, the press next tick", tostring(spent) .. "/" .. n .. "/" .. stopped)
spent, n, stopped = scene(true, 3)      -- periodic damage: no stop for it
expect(not spent and n == 0 and stopped == 0, "with turn, but damage only: refused, the run goes on", tostring(spent) .. "/" .. stopped)
if bad > 0 then error(bad .. " wrong") end
