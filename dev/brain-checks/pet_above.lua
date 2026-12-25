-- Outside an instance a pet leaves alone a creature far above us that does not
-- fight us: recalled, on passive, and not sent at it; on defensive again when
-- it fights us or is gone. Inside an instance, and at our own level, as ever.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function world(kind, mem)
  inc, memory = { bars = false }, mem or {}
  local did = {}
  local book = { { id = 501, name = "Shadow Bolt", level = 30 } }
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return book end,
    spell = function(i) return i == 501 and { name = "Shadow Bolt", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_friend = 30, range_min = 0,
                                              effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
    creature = function() return { type = 7, rank = 0 } end, pet = function() return "pet" end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, map_kind = function() return kind end, cast = function() return 1 end,
    pet_mode = function(m) did[#did + 1] = m end, pet_follow = function() did[#did + 1] = "follow" end, pet_attack = function(g) did[#did + 1] = "attack " .. g end,
  }, { __index = function() return none end })
  local class = include("class")
  local function unit(guid, level, d, target)
    return { guid = guid, entry = 7, name = guid, level = level, hostile = true, dead = false, health = 100, max_health = 100, is_player = false, x = d, y = 0, z = 0,
             distance = d, bearing = 0, target = target, targeting_me = target == "me" }
  end
  local function o(t, units, fight)
    return { guid = "me", class = 9, map = 0, tick = t, time = t / 4, level = 32, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 500,
             x = 0, y = 0, z = 0, in_combat = fight or false, units = units, auras = {}, presses = {}, items = {}, moving = false, party = { { guid = "tank", name = "Tank" } } }
  end
  local function all() local s = table.concat(did, ", ") for i = #did, 1, -1 do did[i] = nil end return s end
  return class, o, unit, all
end
local got
do
  local class, o, unit, all = world("world")
  local boss = unit("boss", 61, 59)
  class.taming(o(1, { boss }))
  got = all() expect(got == "passive, follow", "walking, level 61 at 59 yards from our 32: on passive, at heel", got)
  for t = 2, 40 do class.taming(o(t, { boss })) end
  got = all() expect(got == "", "said once, not every tick", got)
  class.fight(o(41, { boss }, true), boss)
  got = all() expect(not got:find("attack", 1, true) and not got:find("defensive", 1, true), "made our target while it leaves us alone: the pet is not sent", got)
  local mob = unit("mob", 32, 10, "me")
  class.fight(o(42, { boss, mob }, true), mob)
  got = all() expect(got == "attack mob", "one of our level on us meanwhile: the pet goes at that one", got)
  for t = 43, 55 do class.taming(o(t, {})) end
  got = all() expect(got == "", "out of sight three seconds: still on passive", got)
  for t = 56, 70 do class.taming(o(t, {})) end
  got = all() expect(got == "defensive", "out of sight five seconds: on defensive again", got)
end
do
  local class, o, unit, all = world("world")
  class.taming(o(1, { unit("boss", 61, 59) })) all()
  local boss = unit("boss", 61, 20, "tank")
  class.fight(o(2, { boss }, true), boss)
  got = all() expect(got == "defensive, attack boss", "it fights one of the party: on defensive, and sent", got)
end
do
  local class, o, unit, all = world("world", { pet_on = "boss", pet_mode = "pet" })
  local boss = unit("boss", 61, 25)
  class.fight(o(1, { boss }, true), boss)
  got = all() expect(got == "passive, follow", "on its way to one that leaves us alone: called back", got)
end
do
  local class, o, unit, all = world("world")
  class.taming(o(1, { unit("mob", 39, 30) }))
  got = all() expect(got == "", "seven levels above: nothing changes", got)
  class.taming(o(2, { unit("skull", -1, 30) }))
  got = all() expect(got == "passive, follow", "a level we cannot read: on passive", got)
end
do
  local class, o, unit, all = world("dungeon")
  local boss = unit("boss", 61, 20)
  class.fight(o(1, { boss }, true), boss)
  got = all() expect(got == "defensive, attack boss", "in an instance: as before", got)
end
do
  local class, o, unit, all = world("world", { pet_heel = true })
  class.taming(o(1, {}))
  got = all() expect(got == "", "a remembered value of another shape: no error", got)
end
if bad > 0 then error("failed: " .. bad) end
