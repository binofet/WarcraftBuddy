-- raid/mend.lua: a druid named the healer leaves Moonkin Form, tops the tank
-- up early, and turns to whoever is worse off.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NAMES = { "Regrowth", "Rejuvenation", "Healing Touch", "Moonkin Form", "Innervate" }
local cast, gone, worn = {}, {}, {}
wb = setmetatable({ spell_count = function() return #NAMES end,
  spellbook = function() local t = {} for i, n in ipairs(NAMES) do t[i] = { id = i, name = n, level = 60 } end return t end,
  spell = function(id) return { name = NAMES[id], cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, range = 40 } end,
  cast = function(id, guid) cast[#cast + 1] = NAMES[id] .. ">" .. tostring(guid) return true end,
  cancel_aura = function(id) gone[#gone + 1] = id end,
  auras = function(guid) return worn[guid] or {} end }, { __index = function() return function() end end })
local tick = 0
local function look(units, class)
  tick, cast, memory = tick + 100, {}, {}
  return { tick = tick, time = tick / 4, guid = "me", class = class or 11, health = 4000, max_health = 4000, power = 900, max_power = 1000, power_type = 0,
    base_mana = 900, units = units, party = {}, presses = {}, auras = {}, bar = {}, moving = false, in_combat = true }
end
local function man(guid, part) return { guid = guid, is_player = true, hostile = false, dead = false, health = 4000 * part, max_health = 4000, distance = 10 } end
local mend = include("raid/mend")
worn.me = { { spell = 4 } }
expect(mend.shape(look({})) and gone[1] == 4, "out of Moonkin Form")
worn.me = nil
expect(not mend.shape(look({})), "and nothing to leave after that")
mend.run(look({ man("tank", 0.9), man("mage", 0.95) }), "tank")
expect(cast[1] == "Rejuvenation>tank", "a scratched tank gets the small one", cast[1])
mend.run(look({ man("tank", 0.6), man("mage", 0.95) }), "tank")
expect(cast[1] == "Healing Touch>tank", "a hurt tank gets the big one", cast[1])
mend.run(look({ man("tank", 0.9), man("mage", 0.3) }), "tank")
expect(cast[1] == "Regrowth>mage", "the mage near death comes before a scratched tank", cast[1])
expect(not mend.run(look({ man("tank", 0.7), man("mage", 1) }), "tank", true) and #cast == 0, "no topping up while the pack is still being brought", cast[1])
mend.run(look({ man("tank", 0.4), man("mage", 1) }), "tank", true)
expect(cast[1] == "Healing Touch>tank", "unless the tank is in danger", cast[1])
expect(not mend.run(look({ man("tank", 1), man("mage", 1) }), "tank") and #cast == 0, "nobody hurt, nothing pressed", cast[1])
expect(not mend.run(look({ man("tank", 0.3) }, 5), "tank") and #cast == 0, "a priest is left to its own part", cast[1])
-- Out of sight: walked to, and healed again once seen.
local walked
wb.approach = function(guid) walked = guid return true end
local far = man("tank", 0.5)
far.distance = 20
mend.run(look({ far }), "tank")
local o = look({ far })
memory.mended = "tank"
o.presses = { { spell = 1, stage = "failed", reason = 47, age = 0.3 } }
expect(mend.run(o, "tank") and walked == "tank" and #cast == 0, "a tank out of sight is walked up to", walked)
o.tick, o.presses = o.tick + 20, {}
mend.run(o, "tank")
expect(cast[1] == "Healing Touch>tank", "and healed after that", cast[1])
if bad > 0 then error("failed: " .. bad) end
