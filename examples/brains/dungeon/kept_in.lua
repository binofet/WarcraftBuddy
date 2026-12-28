-- The fight is over, nobody who fights is in view, and the server still counts us in combat
-- (held_by.lua says so after ten seconds): no drink, and no raise. Out by the portal and in
-- again ends it at once. (Hoxmir and Hoxbel, Scholomance, 28 Dec 2026: kept from 01:32:58,
-- two dead beside a healer full of mana for six minutes; led out by hand at 01:40:59, out of
-- combat in that moment, in again eight seconds later, and still out of it.)
-- How long to wait for it to end by itself: as long as the way out and in takes. Of 74 such
-- in our recordings of 25 to 28 December 20 were over within 47 seconds; of the other 54 half
-- lasted more than four minutes, the longest more than sixteen. The longer it has lasted,
-- the longer it goes on, so no more than the trip itself is ever lost by waiting.
-- Only who needs it: a raiser with one of ours dead, or one who would sit down to drink.
-- Where others would notice us on the way, or there is none on foot, the dead get the word
-- to release instead: their way back is as long.
local field = include("field")
local M = {}
local DRINK = 0.72    -- of the mana: under it we drink out of a fight (camp.lua, consume)
local STUCK = 12      -- ticks without a step: as party.lua's walk back with a pull

local function dead_of(obs)
  local list = {}
  for _, m in ipairs(obs.party or {}) do
    if m.dead and m.in_view ~= false and m.online ~= false and type(m.name) == "string" then list[#list + 1] = m end
  end
  return list
end

-- True while we walk out. `raises`: we know a spell that raises; `stays`: the one all wait by
-- (tank, leader); `out()` takes the next step to the exit.
function M.step(obs, here, foes, raises, stays, say, out)
  local k, h = memory.kept_in, memory.held_by
  if type(k) ~= "table" then k = {} end
  if obs.map ~= here.map or not obs.in_combat or #foes > 0 or obs.dead or obs.ghost or type(h) ~= "table" or type(h.since) ~= "number" or h.said ~= "none" or obs.tick < h.since then
    if k.on and obs.map ~= here.map then say(obs, "out by the portal, " .. (obs.in_combat and "still in combat" or "in combat no more") .. ": in again") end
    memory.kept_in = nil
    return false
  end
  memory.kept_in = k
  if k.over then return false end
  local dead = dead_of(obs)
  local raise = raises and #dead > 0
  if not k.on then
    if not raise and not (not stays and obs.power_type == 0 and obs.power < obs.max_power * DRINK) then return false end
    if not here.exit then k.over = true return false end
    -- The way, asked from where we stand until it is answered; again once we stand elsewhere.
    if type(k.from) ~= "table" or field.gap(obs, k.from) > 3 then k.from, k.way = { x = obs.x, y = obs.y }, nil end
    if k.way == nil and not stays and not here.hearth_out then
      local ok, w, why = pcall(wb.path, here.exit.x, here.exit.y, here.exit.z)
      if ok and not w and type(why) == "string" and string.find(why, "planning", 1, true) then return false end
      -- An exit lies in a wall: the way may end short of its middle, at most the eight yards the portal takes us from.
      local last = ok and type(w) == "table" and type(w.length) == "number" and type(w.points) == "table" and w.points[#w.points]
      k.way = last and field.gap({ x = last[1], y = last[2] }, here.exit) <= 8 and w or false
    end
    local yards = k.way and k.way.length or field.gap(obs, here.exit)
    local kept = (obs.tick - h.since) / 4
    if kept < 2 * yards / ((obs.run_speed or 0) > 0 and obs.run_speed or 7) then return false end
    local free = k.way and true or false
    if free then
      local others = field.others(obs, {})
      for i, p in ipairs(k.way.points) do
        if i > 1 and field.to_spare(obs, others, { x = p[1], y = p[2], z = p[3] }) <= 0 then free = false end
      end
    end
    if not free then
      k.over = true
      if not raise then return false end
      for _, m in ipairs(dead) do wb.tell(string.lower(m.name), "release") end
      say(obs, string.format("kept in combat %.0f s by nobody in view, no raise in that, and no free way out: %d told to release", kept, #dead))
      return false
    end
    k.on, k.still = true, 0
    say(obs, string.format("kept in combat %.0f s by nobody in view, %s: out by the portal and in again, %.0f yards", kept,
                           raise and #dead .. " to raise" or string.format("mana at %.0f%%", obs.power / math.max(obs.max_power, 1) * 100), yards))
  end
  local held = obs.rooted or include("class").helpless(obs) or obs.moving or field.gap(obs, here.exit) < 8
  k.still = held and 0 or (tonumber(k.still) or 0) + 1
  if k.still > STUCK then
    k.on, k.over = nil, true
    say(obs, "no step on the way out: we stay")
    return false
  end
  out()
  return true
end

return M
