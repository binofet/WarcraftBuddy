-- A hunter's aspect costs no global cooldown: it goes while one runs, and the shot after it does not wait for one (hunter.lua).
local inc = { bars = false }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local Z = { 0, 0, 0 }
local function fact(name, range) return { name = name, effects = { 2, 0, 0 }, auras = Z, points = Z, targets = { range > 0 and 6 or 1, 0, 0 }, triggers = Z, cost = 0, cost_percent = 0,
  power_type = 0, cooldown = 0, cast_time = 0, range = range, range_friend = range, range_min = 0, duration = 0 } end
local FACTS = { [13165] = fact("Aspect of the Hawk", 0), [3044] = fact("Arcane Shot", 35), [75] = fact("Auto Shot", 35) }
local FOE, worn, cast, tick = "f1300010cf000092", true, {}, 0
memory = {}
wb = setmetatable({ name = "Ourfay", kept = function() return {} end, keep = function() return true end, spell_count = function() return 3 end,
  spellbook = function() local t = {} for id, f in pairs(FACTS) do t[#t + 1] = { id = id, name = f.name, level = 1, passive = false } end return t end,
  spell = function(i) return FACTS[i] end, cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end, combo_points = function() return 0 end,
  auras = function(g) return g == "me" and worn and { { spell = 13165, remaining = -1, mine = true } } or {} end,
  item = function(e) return e == 1 and { class = 2, subclass = 2, inventory_type = 15, name = "a bow", level = 1 } or { class = 6, subclass = 2, inventory_type = 24, name = "arrows", level = 1, required_level = 1, damage_max = 1 } end, items = function() return {} end, ammo = function() return 200 end,
  cast = function(i) cast[#cast + 1] = tick .. ":" .. FACTS[i].name if i == 13165 then worn = true end return true end }, { __index = function() return none end })
local class = include("class")
for i = 0, 11 do
  tick = 1000 + i
  if i == 2 then worn = false end   -- the aspect falls off while the shot's global cooldown runs
  local foe = { guid = FOE, entry = 4303, name = "Foe", kind = "creature", hostile = true, attackable = true, is_player = false, dead = false, health = 900, max_health = 1000, x = 20, y = 0, z = 0, distance = 20,
                bearing = 0, level = 60, unit_flags = 0x80000, power = 0, max_power = 0, power_type = 1, target = "tank", in_combat = true }
  class.fight({ guid = "me", class = 3, tick = tick, time = tick / 4, level = 60, health = 1000, max_health = 1000, power = 900, max_power = 1000, power_type = 0, base_mana = 500, x = 0, y = 0, z = 0, facing = 0,
    in_combat = true, moving = false, move_remaining = 0, units = { foe }, party = {}, auras = {}, presses = {}, attack_target = FOE,
    items = { { slot = 17, entry = 1, count = 1, worn = true, inventory_type = 15 }, { slot = 30, bag = 0, entry = 2, count = 200 } } }, foe)
end
local all = table.concat(cast, " ")
local hawk, shots = nil, {}
for _, s in ipairs(cast) do
  local t, n = s:match("^(%d+):(.*)$")
  if n == "Aspect of the Hawk" then hawk = tonumber(t) elseif n == "Arcane Shot" then shots[#shots + 1] = tonumber(t) end
end
expect(hawk == 1002, "it falls off while a global cooldown runs: on again at once", all)
expect(#shots >= 2 and shots[2] - shots[1] == 6, "and the next shot comes when the shot's own global cooldown ends", all)
if bad > 0 then error(bad .. " wrong") end
