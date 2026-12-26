-- What a rogue's rest begins and ends with (world/rest_note.lua). It only writes in the log.
-- A rogue died within 30 seconds of beginning a rest 20 times in 1,000, every other class
-- 0.3 to 3.5 times (118 deaths, 26 Dec), most of them already walking off from the
-- creature. The log did not say whether it was hidden, how hurt, or still hunted.
-- To be taken out once that is known.
local M = {}
local ROGUE, FOR = 4, 120             -- thirty seconds from the start of a rest

local function has(obs, name)
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.name == name then return true end
  end
  return false
end
local function harm(obs)              -- something harmful still on us: a poison, a bleed
  for _, a in ipairs(wb.auras(obs.guid) or {}) do if a.harmful then return true end end
  return false
end
local function line(obs, what, since)
  local near
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and (not near or (u.distance or 99) < near.distance) then near = u end
  end
  local fled = memory.fled and obs.tick >= memory.fled and obs.tick - memory.fled < 480 and string.format("%.0f s ago", (obs.tick - memory.fled) / 4) or "no"
  wb.log(string.format("rest note: %s after %.1f s, health %.0f%%, vanished %s, hidden %s, ill %s, nearest %s", what, since / 4, 100 * obs.health / math.max(obs.max_health, 1), fled,
                       tostring(has(obs, "Stealth") or has(obs, "Vanish")), tostring(harm(obs)),
                       near and string.format("%s %.0f yd level %d%s", near.name or near.entry or "?", near.distance or 99, near.level or 0, near.targeting_me and " after us" or "") or "none"))
end

function M.step(obs)
  if obs.class ~= ROGUE then return end
  local s = type(memory.rest_note) == "table" and memory.rest_note or {}
  memory.rest_note = s
  local r = memory.errands and memory.errands.resting
  local since = type(r) == "table" and r.since or nil
  if since and since ~= s.of and not obs.in_combat then
    s.of, s.at = since, obs.tick
    line(obs, "begins", 0)
  end
  if s.at and (obs.tick - s.at > FOR or obs.tick < s.at) then s.at = nil end
  if s.at and (obs.dead or obs.ghost) then line(obs, "dead", obs.tick - s.at) s.at = nil
  elseif s.at and obs.in_combat and not s.hit then s.hit = true line(obs, "attacked", obs.tick - s.at)
  elseif not obs.in_combat then s.hit = nil end
end

return M
