-- Charges that blow at a known place (`blasts` of a talk stop in
-- instances.lua): the one who lays them steps back, and so do we.
--
-- Blastmaster Emi Shortfuse closes two tunnels in Gnomeregan. When she says
-- she will blow one up, players are to leave it (Warcraft Wiki, Gnomeregan).
-- How far it reaches is the spells' own data (12158, 12159: thirty yards);
-- no recording of ours has one going off yet. She leaves a tunnel forty seconds
-- and more before it blows, and then stands 48 and 51 yards from the place.
-- So: once she is well clear of it, nobody of ours stays there, fight or not;
-- what fights us comes along.
local M = {}

local CLEAR = 8   -- she is this far outside the reach before we follow

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The blast we stand in the reach of, and the one to go to; nil when none.
function M.under(obs, here)
  if type(here) ~= "table" or obs.map ~= here.map or type(here.stops) ~= "table" or type(obs.x) ~= "number" then return nil end
  for _, s in ipairs(here.stops) do
    if s.talk and type(s.blasts) == "table" then
      for _, u in ipairs(obs.units or {}) do
        if u.entry == s.talk and not u.dead and (u.health or 0) > 0 and type(u.x) == "number" and gap(u, s) > 6 then   -- she has set out
          for _, b in ipairs(s.blasts) do
            if gap(obs, b) < b.r and gap(u, b) > b.r + CLEAR then return b, u end
          end
        end
      end
    end
  end
  return nil
end

function M.step(obs, here, go, say)
  if obs.dead or obs.ghost then return false end
  local b, to = M.under(obs, here)
  if not b then memory.charges_said = nil return false end
  if memory.charges_said ~= true then
    memory.charges_said = true
    say(obs, string.format("the charges: %.0f yards from where they blow, out to %s, %.0f yards", gap(obs, b), to.name or "the one who laid them", gap(obs, to)))
  end
  go(obs, { x = to.x, y = to.y, z = to.z }, "out of the blast")
  return true
end

return M
