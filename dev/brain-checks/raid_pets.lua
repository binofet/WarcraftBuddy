-- raid/pets.lua: a hunter who tames is left alone, the pet's Growl is looked after, nobody else is touched.
memory, wb = {}, {}
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local asked, heeled, tames = 0, 0, false
local class = { taming = function() asked = asked + 1 return tames end }
local given = { ["class"] = class, ["dungeon/camp"] = { heel = function() heeled = heeled + 1 end } }
function include(name) return given[name] end
local pets = assert(loadfile(BRAINS .. "/raid/pets.lua"))()
expect(pets.run({ class = 1 }) == false and asked == 0 and heeled == 0, "a warrior: nothing asked")
expect(pets.run({ class = 3 }) == false and asked == 1 and heeled == 1, "a hunter: asked each tick, the raid goes on", asked)
tames = true
expect(pets.run({ class = 3 }) == true, "a hunter taming: the tick is taken")
-- A demon is asked for as well; a hunter's own pet stays out of the raid until "pets in".
tames = false
memory = {}
local away, pressed, out = nil, 0, "p"
class.pet_away = function(on) away = on end
given["dungeon/camp"].press = function(_, name) pressed = pressed + (name == "Dismiss Pet" and 1 or 0) return true end
wb = { pet = function() return out end, log = function() end }
local function at(tick, class_id, more) local o = { tick = tick, class = class_id, in_combat = false, moving = false } for k, v in pairs(more or {}) do o[k] = v end return o end
local before = asked
expect(pets.run(at(1, 9)) == false and asked == before + 1 and pressed == 0 and away == nil, "a warlock: asked, the demon stays")
expect(pets.run(at(1, 3, { in_combat = true })) == false and pressed == 0 and away == true, "a hunter's pet in a fight: not now, but none is called")
expect(pets.run(at(2, 3)) == true and pressed == 1, "out of it: sent away, the hunter stands still", pressed)
local held = 0
for t = 3, 200 do if pets.run(at(t, 3)) then held = held + 1 end end
expect(pressed == 3 and held < 80, "one that will not go: three tries, then the raid goes on", pressed .. " presses, held " .. held)
out = nil
expect(pets.run(at(201, 3)) == false and away == true, "none out: on with the raid, none called")
out = "p"
expect(pets.order("pets in") and not pets.order("pull") and pets.run(at(202, 3)) == false and away == false and pressed == 3, "\"pets in\": it stays and may be called")
expect(pets.order("pets out") and pets.run(at(700, 3)) == true and pressed == 4, "\"pets out\": sent away again")
class.pet_away, pressed = nil, 0
expect(pets.run(at(1300, 3)) == false and pressed == 0, "a class file that would call it again at once: left alone")
given.class = {}
expect(pets.run({ class = 3 }) == false, "a class file without it: the raid goes on")
-- The policy itself: the tick of a taming hunter ends there, before any order; without a tame it goes on.
do
  local DIR, kept, went = BRAINS .. "/raid", {}, 0
  kept["raid/pets"] = { run = function(o) asked, went = asked + 1, 0 return tames end }
  function include(name)
    if kept[name] ~= nil then return kept[name] end
    for _, up in ipairs({ "/", "/../", "/../../" }) do
      local f = loadfile(DIR .. up .. name .. ".lua")
      if f then local got = f() kept[name] = got == nil and true or got return kept[name] end
    end
    error("no " .. name)
  end
  memory = {}
  wb = setmetatable({ name = "Malbel", spellbook = function() return {} end, spell_count = function() return 0 end },
    { __index = function() return function() end end })
  assert(loadfile(DIR .. "/raid.lua"))()
  local function look()      -- what is read of it after the question is counted
    local all = { tick = 5, time = 1, class = 3, level = 61, map = 1, x = 0, y = 0, z = 0, health = 9, max_health = 9,
      units = {}, items = {}, presses = {}, objects = {}, auras = {}, errands = {}, party = {} }
    return setmetatable({}, { __index = function(_, k) went = went + 1 return all[k] end, __newindex = all })
  end
  asked, tames = 0, true
  decide(look())
  local before = went
  expect(asked == 1, "the policy asks once a tick", asked)
  tames = false
  pcall(decide, look())
  expect(asked == 2 and before == 0 and went > 0, "taming ends the tick, no taming goes on with it", before .. " then " .. went)
end
if bad > 0 then error("failed: " .. bad) end
