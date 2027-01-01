-- raid/buffs.lua, the potion kept for a boss who is worst at the end (Princess Huhuran).
local bad, inc = 0, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local used, auras, bag = {}, {}, {}
wb = { log = function() end, use_item = function(g) used[#used + 1] = g end, auras = function() return auras end, spell = function() end, inventory = function() return bag end, name = "X", aura = function() end }
memory = {}
local camp = include("dungeon/camp")
camp.holdings = function() return bag end
camp.aura = function() return true end
local buffs = include("raid/buffs")
buffs.elixir = function() return false end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local d = { item = 13458, aura = 17546, at = 0.33 }
local me = { guid = "me", class = 1, tick = 1000, in_combat = true, health = 1000, max_health = 6000, power_type = 1, power = 0, max_power = 100 }
bag = { { entry = 13458, guid = "nature" }, { entry = 13446, guid = "heal" } }
expect(not buffs.fight(me, false, d, 0.9) and #used == 0, "hurt, but the potion is kept for his end", used[1])
expect(memory.potion_kept == 1000, "and class.lua is told so", memory.potion_kept)
expect(buffs.fight(me, false, d, 0.33) and used[1] == "nature", "at a third of his health it is drunk", used[1])
auras = { { spell = 17546 } }
me.tick = 1400
buffs.fight(me, false, d, 0.2)
expect(used[2] == "heal", "with that on, another is asked for as ever", used[2])
auras, bag, used, memory.drunk = {}, { { entry = 13446, guid = "heal" } }, {}, nil
expect(buffs.fight(me, false, d, 0.9) and used[1] == "heal", "who has none of it drinks what it has", used[1])
if bad > 0 then error("failed: " .. bad) end
