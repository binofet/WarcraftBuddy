-- A boss killed in the moment it went out of our sight is down (killed_unseen.lua):
-- Jandice Barov, Vendan's five, 2026-12-28 02:33:55, numbers from the recording.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local JAN, ME = "F130002907000088", "0000000000000400"

-- Seen for ten ticks with `health`; from then on out of sight. `blows`: { { tick, amount, kind } }.
local function scene(opt)
  for k in pairs(inc) do inc[k] = nil end
  said = {}
  local now = 0
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end, kept = function() return {} end, keep = none,
    path = function(x, y, z) return { length = 20, points = { { x, y, z } }, partial = false } end, move_to = function() return true end, approach = function() return true end,
    blows = opt.no_blows and none or function(seconds)
      local out = {}
      for _, b in ipairs(opt.blows or {}) do
        local age = (now - b[1]) / 4 + 0.1
        if now >= b[1] and age <= seconds then out[#out + 1] = { by = "0000000000000683", to = b[4] or JAN, kind = b[3] or "spell", spell = 25304, amount = b[2], landed = true, age = age } end
      end
      return out
    end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, spawns = function() return {} end, uses = function() return {} end, on_mount = function() return false end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance scholo")
  local jandice
  for i, s in ipairs(include("instances").instances.scholo.stops) do if s.boss == 10503 then jandice = i end end
  memory.shop, memory.woke, memory.inside = false, "used", true
  memory.phase, memory.since, memory.stop, memory.on_map, memory.arrived, memory.arrived_time = "fight", 0, jandice, 289, 0, 0
  memory.run = { n = 1, at = 1, down = {}, back = {}, pulls = 5, last_fight = 0 }
  memory.fighting, memory.anchor, memory.boss_life = 1, { x = 268, y = 74, z = 105 }, opt.memory
  for t = 1, 40 do
    now = t
    local o = { tick = t, time = t / 4, guid = ME, map = 289, x = 268, y = 78, z = 105, facing = 0, health = 6000, max_health = 6000, power = 50, max_power = 100, power_type = 1, level = 60, race = 1, class = 1,
                money = 100000, free_slots = 20, items = {}, units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, base_mana = 100, run_speed = 7, in_combat = true, moving = false,
                move_remaining = 0, dead = false, ghost = false, casting_spell = 0 }
    memory.now = o.time
    if t <= 10 or opt.back and t >= opt.back then
      o.units[1] = { guid = JAN, name = "Jandice Barov", entry = 10503, x = 268, y = 74, z = 105, distance = 4, level = 61, health = opt.dead and t >= 9 and 0 or opt.health or 742, max_health = 30180, hostile = true,
                     dead = opt.dead and t >= 9 or false, target = ME, unit_flags = 0x80000, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    decide(o)
  end
  return memory.run.down[10503] == true, memory.run.bosses or 0
end
local down, n = scene({ blows = { { 11, 882 } } })
expect(down and n == 1 and has("boss down Jandice Barov") and has("was killed out of our sight"), "742 left, gone, struck for 882: down, counted once", tostring(down) .. " " .. n .. " " .. table.concat(said, " | "):sub(1, 400))
expect(select(2, scene({ blows = { { 11, 882 }, { 12, 300 }, { 13, 900 } } })) == 1, "struck on: counted once all the same")
expect(scene({ blows = { { 11, 400 }, { 13, 400 } } }), "two blows that make it up together: down")
expect(not scene({ blows = { { 11, 700 } } }), "struck for less than it had: not down")
expect(not scene({ blows = { { 11, 700 }, { 12, 500, "heal" }, { 13, 500 } } }), "healed between: not down")
expect(not scene({ blows = { { 9, 882 } } }), "the blow that brought it so low, before it went: not counted")
expect(not scene({ blows = { { 11, 882, "spell", "F130002CAF000001" } } }), "one of the images struck: not her")
expect(not scene({ health = 9000, blows = { { 11, 882 } }, back = 20 }), "gone and back: alive")
expect(not scene({ no_blows = true }), "a client that tells no blows: as before, no error")
expect(select(2, scene({ dead = true, blows = { { 11, 882 } } })) == 1, "seen to lie dead: counted once, as before")
expect(scene({ memory = { [JAN] = 3, x = "y" }, blows = { { 11, 882 } } }), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
