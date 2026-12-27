-- One of ours in a fight out on the land, far from the leader: gone to before
-- anything else is set out for. (Ouldan's five, 2026-12-27: the healer up
-- again on the road to the Mana-Tombs, three beasts on it, 607 yards behind;
-- at 06:28:47 the word was "home by the hearthstone to shop, all five", which
-- nobody can follow in a fight, and the four then walked to the door. It
-- fought alone for twenty minutes and died 2,259 yards from them at 06:48:59.)
-- Within 250 yards the road's own wait does it (straggling in party.lua).
--
-- A member in a fight tells the leader so every three seconds ("struck
-- <map>"), as "hi" is said. The leader seeks it until they are together, or fifteen
-- minutes: one who dies meanwhile gets up among the same beasts. Dead, it is
-- waited for where we stand, since its frame shows the ghost.
--
-- Our healer is gone to so without a fight too, when it is nearer than the
-- door. (The same five, 07:21:52: the healer in Honor Hold with the sickness,
-- 520 yards behind, and the four set out for the door, 2,706 yards.) Farther
-- off than the door, the wait at the door does it, as before.
local M = {}

local SAY = 12        -- ticks: as often as "hi"
local FRESH = 15      -- seconds a word counts: party.lua's, for all it hears
local ROAD = 250      -- yards: what straggling() sees to
local WITH = 30       -- yards: with us, as straggling() counts it
local MOST = 900      -- seconds: how long whole.lua waits for one outside (Thrall, 2026-12-26: "fifteen minutes is right")

function M.tell(obs, leader)
  if leader and obs.in_combat and not obs.dead and not obs.ghost and obs.tick % SAY == 0 then wb.tell(leader, "struck " .. tostring(obs.map)) end
end

function M.heard(peer, text)
  local map = string.match(text, "^struck (%d+)$")
  if not map then return false end
  if type(memory.struck_far) ~= "table" then memory.struck_far = {} end
  memory.struck_far[peer] = { map = tonumber(map), time = memory.now or 0 }
  return true
end

local function recent(t, now) return type(t) == "table" and type(t.time) == "number" and now >= t.time and now - t.time < FRESH end

-- Whom we seek, and whether it lies dead; nil: nobody. Out on the land only.
-- `door`: the place outside we are bound for, with its map.
function M.who(obs, say, door)
  local now, s = obs.time, memory.sought
  if type(s) ~= "table" or type(s.name) ~= "string" or type(s.since) ~= "number" or now < s.since or s.map ~= obs.map then s = nil end
  local struck = type(memory.struck_far) == "table" and memory.struck_far or {}
  local best, fights
  local to_door = type(door) == "table" and door.map == obs.map and type(door.x) == "number" and math.sqrt((door.x - obs.x) ^ 2 + (door.y - obs.y) ^ 2) or 0
  for _, m in ipairs(obs.party or {}) do
    local name = string.lower(m.name or "")
    local h = type(memory.heard) == "table" and memory.heard[name]
    local here = m.online and type(m.x) == "number" and type(m.distance) == "number" and recent(h, now) and h.map == obs.map
    if s and s.name == name then
      if not here or m.distance <= WITH then
        say(obs, here and name .. " is with us again: on as before" or name .. " is off this land: not sought any more")
        memory.sought = nil
        return nil
      end
      if now - s.since < MOST then return name, (h.dead or m.dead) and true or false end
      if not s.over then s.over = true say(obs, string.format("fifteen minutes and %s is still %.0f yards off: on without it", name, m.distance)) end
      return nil
    end
    if here and not m.dead and not h.dead and m.distance > ROAD then
      local f = recent(struck[name], now) and struck[name].map == obs.map
      if (f or h.role == "healer" and m.distance < to_door) and (not best or f and not fights or f == fights and m.distance < best.distance) then best, fights = m, f end
    end
  end
  if not best then
    memory.sought = nil
    return nil
  end
  memory.sought = { name = string.lower(best.name), since = now, map = obs.map }
  say(obs, string.format(fights and "%s fights alone, %.0f yards off: to it first, all of us" or "our healer %s is %.0f yards off: to it first, all of us", memory.sought.name, best.distance))
  return memory.sought.name, false
end

return M
