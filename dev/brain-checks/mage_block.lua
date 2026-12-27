-- A mage nearly dead: Ice Block, a cast of its own given up for it; Cold Snap only for a block that is
-- cooling, and neither while Hypothermia is on it.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local ID = { ["Ice Block"] = 45438, ["Cold Snap"] = 11958, Frostbolt = 116, Hypothermia = 41425 }
local NAME = {}
for n, id in pairs(ID) do NAME[id] = n end
local function run(o)
  inc, memory = {}, {}
  local pressed, last = {}, nil
  local casting, gone_at = o.casting and 116 or nil, nil
  local book = { { id = 45438, name = "Ice Block", level = 30 }, { id = 11958, name = "Cold Snap", level = 30 }, { id = 116, name = "Frostbolt", level = 4 } }
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return NAME[i] and { name = NAME[i], cost = 10, cost_percent = 0, power_type = 0, cooldown = i == 45438 and 300 or i == 11958 and 480 or 0,
      cast_time = i == 116 and 2.5 or 0, gcd = i == 11958 and 0 or 1.5, range = i == 116 and 30 or 0, range_min = 0, range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 },
      auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function(i) return i == 45438 and o.left or 0 end,
    auras = function(g) return g == "me" and o.wears and { { spell = o.wears, harmful = o.wears == 41425 } } or {} end,
    cancel = function(id) pressed[#pressed + 1] = "cancel " .. tostring(NAME[id]) casting = nil end,
    cast = function(id) pressed[#pressed + 1] = NAME[id] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  for t = 100, 100 + (o.ticks or 1) - 1 do
    if o.pressed_before then memory.pressed, memory.pressed_at, memory.pressed_spell = t - o.pressed_before, t - o.pressed_before, 116 o.pressed_before = o.pressed_before + 1 end
    local foe = { guid = "foe", hostile = true, dead = false, health = 900, max_health = 1000, x = 15, y = 0, z = 0, distance = 15, bearing = 0, targeting_me = true,
                  target = "me", moving = false, is_player = false, level = 60 }
    class.fight({ guid = "me", class = 8, tick = t, time = t / 4, level = 60, health = (o.hp or 0.1) * 1000, max_health = 1000, dead = false, power = 900, max_power = 1000,
                  power_type = 0, base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true, attack_target = "foe", casting_spell = casting, cast_remaining = casting and 1 or nil,
                  units = { foe }, auras = {}, presses = { last }, items = {} }, foe)
  end
  return table.concat(pressed, ", ")
end
local function case(want, what, o) local got = run(o) expect(got == want, what, got) end
case("Ice Block", "nearly dead: Ice Block", {})
case("Frostbolt", "at half health: Frostbolt", { hp = 0.5 })
case("Cold Snap", "nearly dead, the block cooling: Cold Snap", { left = 200 })
case("", "nearly dead, the block waits for the global cooldown only: no Cold Snap", { left = 1, pressed_before = 2 })
case("Frostbolt", "Hypothermia on us, the block cooling: no Cold Snap, the fight goes on", { left = 280, wears = 41425 })
case("", "in our own Ice Block: nothing pressed", { left = 290, wears = 45438 })
case("cancel Frostbolt", "nearly dead in the middle of a cast: given up", { casting = true, pressed_before = 7 })
case("cancel Frostbolt, Ice Block", "and Ice Block the tick after", { casting = true, pressed_before = 7, ticks = 2 })
case("", "in the middle of a cast, the block cooling: the cast goes on", { casting = true, pressed_before = 7, left = 200 })
case("", "in the middle of a cast, Hypothermia on us: the cast goes on", { casting = true, pressed_before = 7, wears = 41425 })
case("", "in the middle of a cast at half health: it goes on", { casting = true, pressed_before = 7, hp = 0.5 })
if bad > 0 then error("failed: " .. bad) end
