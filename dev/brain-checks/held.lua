-- Held by the enemy: no press while stunned, feared or dead, and no spell
-- that costs mana while silenced. (22 Dec,
-- lab3: 38 presses refused as stunned or silenced and 9 as dead, of some
-- 1,300 caster presses; each refusal is a sound on the stream.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local HOLDS = { [900] = { 12, 0, 0 }, [901] = { 27, 0, 0 }, [902] = { 7, 0, 0 } }
local function run(class_id, kit, how)
  inc, memory = {}, {}
  local names, book, pressed = {}, {}, {}
  local last
  for i, name in ipairs(kit) do names[100 + i] = name; book[i] = { id = 100 + i, name = name, level = 10 } end
  local none = function() return true end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if HOLDS[i] then return { name = "hold", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0, range_min = 0, range_friend = 0,
                                effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = HOLDS[i], targets = { 0, 0, 0 } } end
      local n = names[i]
      return n and { name = n, cost = how.rage and 10 or 30, cost_percent = 0, power_type = how.rage and 1 or 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0, range_friend = 40,
                     effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
    auras = function(g) if g == "me" and how.hold then return { { spell = how.hold, harmful = true } } end return {} end,
    item = function() return nil end, channeling = function() return false end, attack = function() end, combo_points = function() return 0 end,
    cast = function(id)
      pressed[#pressed + 1] = names[id]
      last = how.answer and { id = #pressed, spell = id, stage = "failed", reason = how.answer } or nil
      return #pressed
    end },
    { __index = function() return none end })
  local class = include("class")
  for t = 1, 8 do
    local foe = { guid = "foe", hostile = true, dead = false, health = 600, max_health = 1000, x = 15, y = 0, z = 0, distance = how.d or 15, bearing = 0,
                  targeting_me = true, target = "me", moving = false, is_player = true, level = 60 }
    class.fight({ guid = "me", class = class_id, tick = t, time = t / 4, level = 60, health = 900, max_health = 1000, dead = how.dead or false,
                  power = 500, max_power = 1000, power_type = how.rage and 1 or 0, base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true,
                  attack_target = "foe", units = { foe }, auras = {}, presses = { last }, items = {} }, foe)
  end
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local MAGE = { "Frostbolt", "Ice Block" }
local p = run(8, MAGE, {})
expect(p:find("Frostbolt", 1, true) ~= nil, "a free mage: Frostbolt", p)
p = run(8, { "Frostbolt" }, { hold = 900 })
expect(p == "", "a stunned mage: no press", p)
p = run(8, { "Frostbolt" }, { hold = 902 })
expect(p == "", "a feared mage: no press", p)
p = run(8, { "Frostbolt" }, { hold = 901 })
expect(p == "", "a silenced mage: no Frostbolt", p)
p = run(8, { "Frostbolt" }, { dead = true })
expect(p == "", "a dead mage: no press", p)
-- Locked out of the school (a Kick): every spell answers "not ready" (67).
p = run(5, { "Smite", "Mind Blast", "Holy Fire" }, { answer = 67 })
expect(select(2, p:gsub(",", "")) <= 1, "a priest locked out: at most two presses in two seconds, not one a tick", p)
if bad > 0 then error("failed: " .. bad) end
