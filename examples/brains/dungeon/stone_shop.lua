-- Home by the hearthstone to shop, all five: only where the stones take all of us to one place on the dungeon's own
-- land. (Toldan's five of residents, Maraudon, 29 Dec 2026, 03:33:57: out for water after 44 fights without a death,
-- the smith 2,210 yards off; "home by the hearthstone to shop, all five": one landed in Southshore, two in
-- Menethil, two in Ironforge, all over the sea; two hours later the run was given up. A resident is bound where it lives,
-- while the lead's own fives are bound at one inn.)
--   stone_shop.no(obs, u, ask)   -- nil: the stone will do; "wait": an answer is still out; else why not
-- u: party, me, out (the row's outside), holdings, now, tell_all. `ask`: those not heard lately are asked now.
local homes, by_home = include("homes"), include("by_home")
local M = {}

local WAIT, SAY = 40, 12   -- ticks for the answers, and between two askings: by_home.lua's

function M.no(obs, u, ask)
  local mine = by_home.mine(u.holdings(obs))
  if not mine then return nil end
  if type(u.out) == "table" and u.out.map == obs.map and mine.map ~= obs.map then return "our home lies over the sea" end
  local waits
  for _, n in ipairs(u.party) do
    local h = n ~= u.me and homes.of(n, u.now)
    if h and not homes.one(h, mine) then return "the hearthstones lead apart: " .. n end
    if n ~= u.me and not h then waits = true end
  end
  if not ask or not waits then return nil end
  local s = memory.stone_shop
  if type(s) ~= "table" or type(s.at) ~= "number" or type(s.asked) ~= "number" or obs.tick < s.at or obs.tick - s.at > 480 then
    s = { at = obs.tick, asked = obs.tick - SAY }   -- not asked again within two minutes, as long as an answer is good (homes.lua)
    memory.stone_shop = s
  end
  if obs.tick - s.at >= WAIT then return nil end   -- no word of it: as before
  if obs.tick - s.asked >= SAY then s.asked = obs.tick u.tell_all("homes") end
  return "wait"
end

return M
