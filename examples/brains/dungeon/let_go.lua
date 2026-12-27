-- What swims and lets go of us the moment we fight it from dry ground is not
-- pulled from there again, and is no reason to fall back and rest. (The
-- Underbog, Ghaz'an's walkway, dg5h run 5, 2026-12-26 20:55 to 21:15, by the
-- recording: the Underbog Frenzies below turned round within half a second of
-- the first blow and shed every aura, twelve times; one died. After each the
-- party fell back 14 to 34 yards and rested up to a minute, at full health. By
-- our logs of seven such ways to the leap: 1 to 4 minutes with at most one of
-- these fights, 8 to 26 with seven to sixteen.)
-- Known only from our own fights of this run: the first of a kind is pulled as
-- ever. One that comes for us is fought as ever.
local M = {}

-- wb.water answers only for a point with water over it.
local function wet(p)
  if not rawget(wb, "water") or type(p.x) ~= "number" or type(p.y) ~= "number" or type(p.z) ~= "number" then return nil end
  return wb.water(p.x, p.y, p.z) ~= nil
end

local function kinds()
  local run = memory.run
  if type(run) ~= "table" then return nil end
  if type(run.let_go) ~= "table" then run.let_go = {} end
  return run.let_go
end

local fought = {}      -- by guid, this fight's

function M.saw(foes)
  for _, u in ipairs(foes) do if u.guid and u.entry and not u.is_player then fought[u.guid] = true end end
end

-- The fight is over: whoever of it is alive and in no fight has let go.
function M.over(obs, say)
  local list = kinds()
  if list and wet(obs) == false then
    for _, u in ipairs(obs.units or {}) do
      if fought[u.guid] and not list[u.entry] and not u.dead and (u.health or 0) > 0 and not include("field").in_fight(u) and wet(u) then
        list[u.entry] = true
        say(obs, string.format("%s let go of us: it swims and we stand dry; none of its kind is pulled from dry ground in this run", u.name or tostring(u.entry)))
      end
    end
  end
  fought = {}
end

-- One of such a kind, in the water, and we are not.
function M.leave(obs, u)
  local list = type(memory.run) == "table" and memory.run.let_go
  return type(list) == "table" and list[u.entry or 0] == true and wet(obs) == false and wet(u) == true
end

-- How many of those within `yards` of us.
function M.count(obs, yards)
  local n = 0
  if type(memory.run) == "table" and type(memory.run.let_go) == "table" and next(memory.run.let_go) then
    for _, u in ipairs(obs.units or {}) do
      if include("field").real(u) and type(u.distance) == "number" and u.distance < yards and M.leave(obs, u) then n = n + 1 end
    end
  end
  return n
end

return M
