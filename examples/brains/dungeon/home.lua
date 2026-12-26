-- The tank far forward of where we fight, and one of ours struck far behind
-- him: he turns round for it. Two parties died of it in one evening. (The
-- Alliance 25s, Gnomeregan, 2026-12-25 21:47:18: "alone: bexhil fighting
-- Mechanized Guardian, 31 yards from the tank", he 25 yards forward on
-- another; back beside them at 21:47:27, the healer dry fourteen seconds
-- later. The Horde 62s, the Blood Furnace, 22:22:36: he 33 yards forward, an
-- Adept on the healer.) What sent him forward was another rule each time;
-- this one asks only how it stands.
local field = include("field")
local camp = include("camp")
local M = {}

local FORWARD = 15    -- yards from the anchor: he is not where we fight
local BEHIND = 20     -- yards from him to the one struck: beyond his reach
local LONG = 60       -- ticks after one creature; then it is let be
local PAUSE = 160     -- for as long

local function placed(u) return type(u.x) == "number" and type(u.y) == "number" end

-- The creature to turn round for, nearest first, or nil. Of `foes`, all in the
-- fight; not one that sleeps in truth (marked for sleep only, it strikes yet).
function M.back(obs, foes, anchor, say)
  if type(anchor) ~= "table" or not placed(anchor) or obs.rooted then return nil end
  local out = field.gap(obs, anchor)
  if out <= FORWARD then return nil end
  local h = memory.homeward
  if type(h) ~= "table" or type(h.at) ~= "table" then h = { at = {} } memory.homeward = h end
  local best, on
  for _, u in ipairs(foes) do
    if not u.dead and placed(u) and u.target and u.target ~= obs.guid then
      local at = h.at[u.guid]
      if type(at) ~= "number" or obs.tick < at or obs.tick - at > LONG + PAUSE then at = nil h.at[u.guid] = nil end
      for _, m in ipairs(obs.party or {}) do
        if m.guid == u.target and not m.dead and m.in_view ~= false and placed(m) and field.gap(obs, m) > BEHIND and
           field.gap(m, anchor) < out and not camp.aura(u.guid, "Polymorph") and (not at or obs.tick - at <= LONG) and (not best or (u.distance or 0) < (best.distance or 0)) then
          best, on = u, m
        end
      end
    end
  end
  if not best then return nil end
  if not h.at[best.guid] then
    h.at[best.guid] = obs.tick
    say(obs, string.format("%s on %s, %.0f yards behind us, we %.0f forward of the place: back to it", best.name or best.entry or "?",
                           on.name or "?", field.gap(obs, on), out))
  end
  return best
end

return M
