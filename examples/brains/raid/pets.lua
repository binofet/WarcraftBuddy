-- A hunter's pet and a warlock's demon in the raid. What they do in a fight, and that they are
-- passive here, is class.lua's; this gives it the tick it needs from the policy.
--
--   pets.run(obs)   every tick. True while the hunter tames: nothing else is ordered then, a step
--                   breaks the channel. The same call lets class.lua call the pet back once its
--                   master has fought nothing for two seconds: a pet left behind at a scorpion
--                   held its hunter in combat for a minute (26 Dec 04:12)
--   pets.order(text)   "pets in": hunters bring theirs. "pets out", and until told otherwise:
--                   one that is out is dismissed when no fight is on, and none is called. No
--                   pet comes into a raid before it was seen working in a dungeon (26 Dec)
local M = {}
local EVERY = 24      -- ticks between two presses of Dismiss Pet, which takes five seconds
local TRIES, REST = 3, 480

function M.order(text)
  if text ~= "pets in" and text ~= "pets out" then return false end
  memory.pets_in = text == "pets in"
  return true
end

function M.run(obs)
  if obs.class ~= 3 and obs.class ~= 9 then return false end
  local camp = include("dungeon/camp")
  camp.heel(obs)      -- no taunt of its own: the tanks hold what we fight
  local class = include("class")
  if type(class) ~= "table" then return false end
  if class.taming and class.taming(obs) == true then return true end
  if obs.class == 3 then
    local away = memory.pets_in ~= true
    if class.pet_away then class.pet_away(away) end      -- each tick: a change of policy clears it
    -- Only where nobody calls it again: else it would be dismissed and called without end.
    if away and class.pet_away and not obs.in_combat and not obs.moving and wb.pet and wb.pet() then
      local t = memory.pet_sent
      if type(t) ~= "table" or obs.tick < t.tick or obs.tick - t.tick >= REST then t = { tick = obs.tick - EVERY, n = 0 } memory.pet_sent = t end
      if t.n < TRIES then
        if obs.tick - t.tick >= EVERY then
          t.tick, t.n = obs.tick, t.n + 1
          wb.log(string.format("PETS mine is sent away, try %d: none in the raid until told \"pets in\"", t.n))
          camp.press(obs, "Dismiss Pet")
        end
        return true      -- stands still for it
      end      -- it will not go (a dead one cannot be dismissed): the raid goes on, asked again in two minutes
    end
  end
  return false
end

return M
