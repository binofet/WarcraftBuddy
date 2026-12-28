-- The glance (the owner, 26 Dec): now and then one who is being filmed stops on its way, turns about to the camera, which
-- follows behind its back, looks at it for a moment and walks on. The stream's talk (tools/wb_camtalk.py) knows who is on
-- air, decides how often, asks with "glance now" and speaks the line at the turn. By itself nobody does it, unless told a rate.
--   glance.step(obs)      -- one call a tick, before anything else moves the body: true while the tick is the glance's
--   glance.input(text)    -- "glance 20": once in twenty minutes of being filmed, on the average; "glance hold 6": looks for
--                            six seconds; "glance off": not even when asked; "glance on": as written here; "glance now": within twenty seconds, or not at all
-- Only from a walk, so it is one turn about and one back, and nobody who trades, sits, casts or waits is disturbed.
-- wb.watched() counts every open picture: a camera that stands ready counts like the one on air. Who is on air, the talk knows.
local M = {}
-- Chosen, not measured; the owner turns it while it runs. Five seconds: time for one short sentence.
local HOLD = 5
local ASKED = 20          -- seconds the talk waits for the turn (tools/wb_camtalk.py): later, nobody would say anything to it
local NOTICED = 45        -- yards: the farthest a creature notices anyone from (GetAttackDistance, as in raid/stone.lua)
local OPEN_WORLD = { [0] = true, [1] = true, [530] = true, [571] = true }

-- Read once and remembered: M.input below is the only one who changes it, and wb.kept() builds the whole of what we
-- keep, up to 256 KB. (28 Dec: asked for each tick, here and in resident.lua, it was nearly half of all thinking.)
local function turned(s)
  if type(s.set) ~= "table" then
    local k = wb.kept and wb.kept() or {}
    s.set = type(k.glance) == "table" and k.glance or {}
  end
  return s.set
end
-- How long until the next one: by chance, so that nobody can set a watch by it.
local function draw(every) return -math.log(1 - math.random()) * every * 60 end

local function at_ease(obs)
  if obs.dead or obs.ghost or obs.in_combat or (obs.casting_spell or 0) ~= 0 or not OPEN_WORLD[obs.map] then return false end
  if wb.riding and wb.riding() then return false end                              -- a boat, a zeppelin, a lift
  if memory.rally and memory.rally.run then return false end                      -- running to somebody's help
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and (u.is_player or u.distance <= NOTICED) then return false end
  end
  return true
end

function M.step(obs)
  local s = memory.glance
  if type(s) ~= "table" then s = { filmed = 0 } memory.glance = s end
  local gone = s.time and obs.time - s.time or 0
  s.time = obs.time
  if s.till then
    if not at_ease(obs) or obs.time >= s.till or obs.time < s.from then
      s.till, s.from, s.to = nil, nil, nil
      return false
    end
    if s.to and not obs.moving then                       -- it stands: about, once
      wb.face(s.to)
      s.to = nil
      wb.log(string.format("glance: looks at the camera, filmed for %.0f minutes since the last time", s.filmed / 60))
      s.filmed = 0
    end
    return true
  end
  local set = turned(s)
  if s.now then
    s.asked = s.asked or obs.time
    if set.off or obs.time - s.asked > ASKED or obs.time < s.asked then s.now, s.asked = nil, nil end
  end
  if not s.now then
    if set.off or not set.every or not (wb.watched and wb.watched()) then return false end
    if gone > 0 and gone < 5 then s.filmed = s.filmed + gone end       -- (a longer gap is a restart or a pause, not a film)
    local every = set.every
    if not s.due or s.every ~= every then s.due, s.every = s.filmed + draw(every), every end
    if s.filmed < s.due then return false end
  end
  if not obs.moving or not at_ease(obs) then return false end
  s.now, s.asked, s.due = nil, nil, nil
  s.from, s.till, s.to = obs.time, obs.time + (set.hold or HOLD), (obs.facing + math.pi) % (2 * math.pi)
  wb.stop()
  return true
end

function M.input(text)
  local what = string.match(text, "^glance (.+)$")
  if not what then return false end
  if what == "now" then
    if type(memory.glance) ~= "table" then memory.glance = { filmed = 0 } end
    memory.glance.now, memory.glance.asked = true, nil
    return true
  end
  local k = wb.kept() or {}
  local g = type(k.glance) == "table" and k.glance or {}
  local every, hold = tonumber(what), tonumber(string.match(what, "^hold (%S+)$"))
  if what == "off" then g.off = true
  elseif what == "on" then g = {}
  elseif every and every > 0 then g.every, g.off = every, nil
  elseif hold and hold > 0 then g.hold = hold
  else error("glance: minutes, hold and seconds, on, off or now") end
  k.glance = next(g) and g or nil
  wb.keep(k)
  if type(memory.glance) == "table" then memory.glance.set = nil end
  wb.log("glance: " .. what)
  return true
end

return M
