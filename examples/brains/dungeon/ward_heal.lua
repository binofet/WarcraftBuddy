-- Somebody we walk with (a stop with `follow`) is a friend with health: the
-- healer mends him like one of the party once the party is safe. (The
-- Disciple of Naralex, the Horde 19s, 2026-12-25 15:26:52 to 15:27:50: 1,299
-- health gone in 58 seconds with no heal on him; the healing rules read
-- players only.) Every member knows the dungeon's stops, so no word is needed.
local M = {}

local HURT = 0.7     -- of his health: under it he is mended
local TANK = 0.75    -- of the tank's: under it the tank comes first
local OURS = 0.6     -- of another of ours: under it that one comes first
local MANA = 0.25    -- of ours: under it what is left is the party's
local REACH = 36     -- yards
-- Slow and cheap before quick and dear; the first one known is used.
local HEALS = { "Greater Heal", "Heal", "Lesser Heal", "Healing Wave", "Healing Touch", "Holy Light" }

local function part(u) return (u.max_health or 0) > 0 and (u.health or 0) / u.max_health or 1 end

-- Him, alive, a friend, in reach and hurt; or nil.
function M.hurt(obs, stops)
  local best
  for _, st in ipairs(stops or {}) do
    if type(st) == "table" and st.follow and type(st.talk) == "number" then
      for _, u in ipairs(obs.units or {}) do
        if u.entry == st.talk and u.hostile == false and not u.is_player and not u.dead and (u.health or 0) > 0 and part(u) < HURT and
           (u.distance or 999) <= REACH and (not best or part(u) < part(best)) then best = u end
      end
    end
  end
  return best
end

function M.safe(obs, lead)
  if type(lead) ~= "table" or lead.dead or part(lead) < TANK then return false end
  if (obs.max_power or 0) <= 0 or (obs.power or 0) < obs.max_power * MANA or part(obs) < OURS then return false end
  for _, m in ipairs(obs.party or {}) do
    if not m.dead and m.in_view ~= false and (m.health or 0) > 1 and part(m) < OURS then return false end
  end
  return true
end

-- True when a heal on him was pressed.
function M.mend(obs, stops, lead, press, say)
  local him = M.hurt(obs, stops)
  if not him or not M.safe(obs, lead) then return false end
  for _, name in ipairs(HEALS) do
    if press(obs, name, him.guid) then
      if memory.ward_heal ~= him.guid then
        memory.ward_heal = him.guid
        say(obs, string.format("mending %s, who walks with us: %.0f%% health", him.name or tostring(him.entry), 100 * part(him)))
      end
      return true
    end
  end
  return false
end

return M
