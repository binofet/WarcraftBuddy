-- Two heals pressed one after the other beside the class (dungeon/camp.lua): the second waits for the global
-- cooldown of the first. (Paxmir at Nefarian, 31 Dec 2026, 11:20: Rejuvenation, and a quarter of a second
-- later Regrowth, refused "not ready", again and again.) Against a server that keeps the cooldown.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ALONE = "Rejuvenation@0 Rejuvenation@6 Rejuvenation@12 Rejuvenation@18 Regrowth@24 Regrowth@32"
local FACTS = { [1] = { name = "Rejuvenation", cast_time = 0, gcd = 1.5 }, [2] = { name = "Regrowth", cast_time = 2, gcd = 1.5 }, [3] = { name = "Nature's Swiftness", cast_time = 0, gcd = 0 } }
for _, f in pairs(FACTS) do f.cost, f.cost_percent, f.power_type, f.cooldown, f.range, f.range_friend, f.range_min = 0, 0, 0, 0, 40, 40, 0 f.effects, f.auras, f.points, f.targets = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } end
local inc, tick, presses, gcd_until, casting, done, went, refused, stun
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local function new()
  inc, memory, tick, presses, gcd_until, casting, done, went, refused, stun = {}, {}, 1000, {}, 0, nil, 0, {}, 0, nil
  wb = setmetatable({ spell_count = function() return 3 end, spellbook = function() return { { id = 1, name = "Rejuvenation", level = 1 }, { id = 2, name = "Regrowth", level = 1 }, { id = 3, name = "Nature's Swiftness", level = 1 } } end,
    spell = function(i) return FACTS[i] end, cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end, items = function() return {} end,
    channeling = function() return nil end, pet = function() return nil end,
    cast = function(id)
      local p = { id = tick * 10 + #presses, spell = id, age = 0 }
      table.insert(presses, 1, p)
      if stun or FACTS[id].gcd > 0 and tick < gcd_until then
        p.stage, p.reason, refused = "failed", stun and 108 or 67, refused + 1
      else
        if FACTS[id].gcd > 0 then gcd_until = tick + 6 end
        went[#went + 1] = { FACTS[id].name, tick }
        p.stage = "launched"
        if FACTS[id].cast_time > 0 then p.stage, casting, done = "started", id, tick + FACTS[id].cast_time * 4 end
      end
    end }, { __index = function() return none end })
end
local function obs() 
  if casting and tick >= done then casting = nil presses[1].stage = "launched" end
  local list = {}   -- as the client: what it knew as the tick began
  for i, p in ipairs(presses) do p.age = p.age + 0.25 list[i] = {} for k, v in pairs(p) do list[i][k] = v end end
  return { guid = "me", class = 11, tick = tick, time = tick / 4, level = 60, health = 9, max_health = 9, power = 9000, max_power = 9000, power_type = 0, base_mana = 1000, x = 0, y = 0, z = 0,
           moving = false, move_remaining = 0, in_combat = true, units = {}, party = {}, auras = {}, items = {}, presses = list, casting_spell = casting }
end
local function names() local t = {} for _, w in ipairs(went) do t[#t + 1] = w[1] .. "@" .. (w[2] - 1000) end return table.concat(t, " ") end
new()
for _ = 1, 40 do
  local o = obs()
  if not include("camp").press(o, "Rejuvenation", "tank") then include("camp").press(o, "Regrowth", "tank") end
  tick = tick + 1
end
expect(refused == 0, "Rejuvenation, then Regrowth: none pressed into the other's global cooldown", refused .. " refused, " .. names())
expect(went[1][1] == "Rejuvenation" and went[2] and went[2][1] == "Regrowth" and went[2][2] - went[1][2] == 6, "the second goes as soon as the cooldown is over", names())
new()
include("camp").press(obs(), "Rejuvenation", "tank") tick = tick + 1
expect(include("camp").press(obs(), "Nature's Swiftness") == true and #went == 2, "one without a global cooldown is not held back", names())
new()
stun = true include("camp").press(obs(), "Rejuvenation", "tank") tick, stun = tick + 1, nil
expect(include("camp").press(obs(), "Regrowth", "tank") == true and #went == 1, "the first refused: it started no cooldown, the next goes at once", names())
new()
include("camp").press(obs(), "Rejuvenation", "tank") tick = tick + 1
memory.side_press = "x"
expect(pcall(function() return include("camp").press(obs(), "Regrowth", "tank") end), "memory of another shape: no error")
-- A healer outside dungeon and raid (a resident): the class presses alone, nobody beside it. Nothing changes there: the
-- same presses at the same ticks as before this rule (this case passes without it too), and no note is taken.
new()
for _ = 1, 40 do
  local o = obs()
  local hp = tick < 1020 and 70 or 45   -- a small heal at first, then the big one
  local hurt = { guid = "tank", name = "Tank", is_player = true, in_party = true, hostile = false, health = hp, max_health = 100, distance = 10, x = 10, y = 0, z = 0, bearing = 0, level = 60, class = 1, dead = false }
  o.units = { hurt }
  o.party = { { guid = "tank", name = "Tank", unit = 1, in_view = true, online = true, dead = false, health = hp, max_health = 100, distance = 10, x = 10, y = 0, z = 0, level = 60 } }
  include("class").support(o)
  tick = tick + 1
end
expect(refused == 0 and #went > 1 and memory.side_press == nil and names() == ALONE, "the class alone: the same presses as before", refused .. " refused, " .. names())
if bad > 0 then error("failed: " .. bad) end
