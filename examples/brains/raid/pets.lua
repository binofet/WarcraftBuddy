-- A hunter's pet in the raid. What the pet does in a fight, and that it is passive here, is
-- class.lua's; this gives it the tick it needs from the policy.
--
--   pets.run(obs)   every tick. True while the hunter tames: nothing else is ordered then, a step
--                   breaks the channel. The same call lets class.lua call the pet back once its
--                   hunter has fought nothing for two seconds: a pet left behind at a scorpion
--                   held its hunter in combat for a minute (26 Dec 04:12)
local M = {}

function M.run(obs)
  if obs.class ~= 3 then return false end
  include("dungeon/camp").heel(obs)      -- no Growl of its own: the tanks hold what we fight
  local class = include("class")
  if type(class) ~= "table" or not class.taming then return false end
  return class.taming(obs) == true
end

return M
