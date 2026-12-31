-- One who sends waves from two doors, and comes himself when enough of them have fallen: Nefarian.
--
--   throne.of(stops)             his row (data.lua, `waves`), or nil
--   throne.lead(obs, stop, foes, act)   the leader, once he is spoken to: where all stand now; true while there is
--                                nobody to fight and it is waited for
--   throne.hide(obs, stop, act)  who wears no cloak: behind the throne from when he is first seen until his landing's
--                                flame is out; true while there
--   throne.hush(obs, known)      a priest he has called: no direct heal is pressed while that is on
--
-- act: go, stand, near, say; lead: set_phase; hide: cloaked() -> is the cloak worn
-- His landing's flame (Spell.dbc 22992) lasts eleven seconds and goes from place to place by leaps of 25 yards; whoever
-- wears no Onyxia Scale Cloak takes 20,000 of it (22993). The guides know one place it does not reach: behind his
-- throne. So the waves are fought beside the throne, and those without a cloak have six steps to go, not seventy, and
-- nobody needs to count the fallen. NOT YET TRIED: the first landing shows whether that place holds.
local M = {}
local FLAME, LASTS = 22992, 44                -- ticks: eleven seconds (SpellDuration.dbc)
local CALLED = 23401                          -- Corrupted Healing: direct heals harm whom they are laid on
local DIRECT = { "Flash Heal", "Greater Heal", "Heal", "Lesser Heal", "Prayer of Healing", "Binding Heal", "Circle of Healing" }

function M.of(stops)
  for _, s in ipairs(stops or {}) do if s.waves then return s end end
end

local function seen(obs, entry)
  for _, u in ipairs(obs.units or {}) do if u.entry == entry and not u.dead then return u end end
  for _, u in ipairs(rawget(wb, "foes") and wb.foes(200) or {}) do if u.entry == entry and not u.dead then return u end end
end

function M.lead(obs, stop, foes, act)
  local c = memory.call
  if not stop or not stop.waves or type(c) ~= "table" or c.boss ~= stop.boss or not c.chosen or obs.tick < c.chosen then return false end
  local he = seen(obs, stop.boss)
  local t = memory.throne
  if type(t) ~= "table" or t.of ~= c.chosen then
    t = { of = c.chosen, quiet = obs.tick } memory.throne = t
    act.say(obs, stop.name .. ": his waves are met beside the throne")
  end
  local at = he and stop or stop.waves
  if t.at ~= at then
    t.at = at
    memory.anchor, memory.behind, memory.changed, memory.stepped = at.stand, at.wait, true, nil
    if he then act.say(obs, string.format("%s himself is here, %.0f s after the talk, at %.0f %.0f %.0f", stop.name, (obs.tick - c.chosen) / 4, he.x or 0, he.y or 0, he.z or 0)) end
  end
  if #foes > 0 then t.quiet = obs.tick return false end
  -- He sits there and talks to us again: the waves are over and lost, or never began.
  if not he and obs.tick - t.quiet > 480 then
    for _, u in ipairs(obs.units or {}) do
      if u.entry == stop.talk and not u.dead and not u.hostile then
        act.say(obs, stop.name .. ": nobody has come for two minutes and he can be spoken to: once more")
        memory.call, memory.throne = nil, nil
        return false
      end
    end
  end
  if (obs.tick - t.quiet) % 240 == 239 then act.say(obs, string.format("%s: nobody to fight for %.0f s", stop.name, (obs.tick - t.quiet) / 4)) end
  if memory.phase ~= "fight" and memory.phase ~= "pull" then act.set_phase(obs, "pull") end
  if not act.near(obs, at.stand, 3) then act.go(obs, at.stand) elseif obs.moving then act.stand(obs) end
  return true
end

function M.hide(obs, stop, act)
  if not stop or not stop.aside or obs.dead or obs.ghost then return false end
  local he = seen(obs, stop.boss)
  if not he then memory.landing = nil return false end
  local l = memory.landing
  if type(l) ~= "table" or l.guid ~= he.guid or obs.tick < l.since then
    l = { guid = he.guid, since = obs.tick, burns = nil } memory.landing = l
    act.say(obs, string.format("%s seen at height %.0f: %s", stop.name, he.z or 0, act.cloaked() and "my cloak is on, I stay" or "behind the throne"))
  end
  if l.over then return false end
  for _, a in ipairs(he.guid and wb.auras(he.guid) or {}) do
    if a.spell == FLAME then
      if not l.lit then act.say(obs, string.format("%s: the landing's flame, %.0f s after he was seen", stop.name, (obs.tick - l.since) / 4)) end
      l.lit = obs.tick
    end
  end
  -- Down on our ground and at one of us, he has landed: from then the flame's own time, and from its last sight again.
  local down = he.target and string.find(he.target, "[1-9a-f]") and math.abs((he.z or 999) - stop.stand.z) < 8
  if down and not l.down then l.down = obs.tick end
  local from = l.lit or l.down
  if from and obs.tick - from > LASTS then
    l.over = true
    act.say(obs, string.format("%s: the flame is out, %.0f s after he landed", stop.name, (obs.tick - (l.down or from)) / 4))
    return false
  end
  if act.cloaked() then return false end
  if not act.near(obs, stop.aside, 1.5) then act.go(obs, stop.aside) elseif obs.moving then act.stand(obs) end
  return true
end

function M.hush(obs, known)
  if obs.class ~= 5 then return false end
  local on = false
  for _, a in ipairs(wb.auras(obs.guid) or {}) do on = on or a.spell == CALLED end
  if on ~= (memory.hushed or false) then
    memory.hushed = on or nil
    wb.log(on and "CALLED: direct heals harm, Renew and Shield alone" or "CALLED: over, all heals again")
  end
  if not on then return false end
  memory.camp_at = memory.camp_at or {}
  for _, name in ipairs(DIRECT) do
    local id = known(name)
    if id then
      memory.camp_at[id] = obs.tick
      if obs.casting_spell == id and rawget(wb, "cancel") then wb.cancel() end
    end
  end
  return true
end

return M
