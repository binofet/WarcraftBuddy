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
-- to release instead: their way back is as long. (And that we cannot raise: "release" is taken
-- from the leader and the healer alone.)
-- And all of us, at the leader's word, where the same one is fought again and again and
-- nothing comes of it: it stands out of sight and does not come, we wait for it round the
-- corner, the fight is over, we go on, see it, and wait again. (Paxdan's five, Scholomance,
-- 28 Dec 2026, 02:59:53 to 03:21:05: a Necromancer left over from the fight before, every
-- 28 seconds, 46 fights and not a blow. Out by hand at 03:22:35, combat was over.) Waited for
-- twice in vain, nothing it has lost, nobody else in either fight: the third is not begun.
-- And all of us where the leader is the only one left who raises, and it is he who is kept: alone he does not go, as the
-- others follow him; the fallen stay where they lie. Once for a stop in a run, as the above; after that the dead release.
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

-- The leader, every tick: fights with one alone that end with its health untouched, in a row.
local OVER = 16       -- ticks without a foe: the fight is over (party.lua)
function M.watch(obs, foes)
  local v = memory.in_vain
  if type(v) ~= "table" or type(v.n) ~= "number" then v = { n = 0 } memory.in_vain = v end
  if #foes > 0 then
    local u = foes[1]
    if v.guid ~= u.guid or #foes > 1 then v.guid, v.n, v.health, v.spoilt = u.guid, 0, u.health or 0, #foes > 1 or nil end
    if not v.fights then v.health = u.health or 0 end
    if (u.health or 0) < (v.health or 0) then v.spoilt = true end
    v.fights, v.last = true, obs.tick
  elseif v.fights and (type(v.last) ~= "number" or obs.tick < v.last or obs.tick - v.last >= OVER) then
    v.n = v.spoilt and 0 or v.n + 1
    v.fights, v.spoilt = nil, nil
  end
  if not obs.in_combat then v.n = 0 end
end

-- Is another of us alive who raises? Then it is for that one to go out.
local function another_raises(obs)
  local can = include("raid/raise").can
  for _, m in ipairs(obs.party or {}) do
    local u = m.unit and obs.units and obs.units[m.unit]
    if not m.dead and m.online ~= false and can(u and u.class or m.class) then return true end
  end
  return false
end

-- The leader's word: all of us out.
function M.heard(peer, text, leader)
  if text ~= "all out" then return false end
  if peer == leader then memory.kept_all = memory.now or 0 end
  return true
end

-- True while we walk out. `tell`: the leader's voice to the others. `raises`: we know a spell that raises; `stays`: the one all wait by
-- (tank, leader); `out()` takes the next step to the exit.
function M.step(obs, here, foes, raises, stays, say, out, tell)
  local k, h = memory.kept_in, memory.held_by
  local all = type(memory.kept_all) == "number"
  if all and (not obs.in_combat or obs.map ~= here.map or obs.time < memory.kept_all) then memory.kept_all, all = nil, false end
  if tell and not all and #foes == 0 and obs.in_combat and type(memory.in_vain) == "table" and (tonumber(memory.in_vain.n) or 0) >= 2 then
    local run = type(memory.run) == "table" and memory.run or {}
    if type(run.vain) ~= "table" then run.vain = {} end
    if not run.vain[tostring(memory.stop or 0)] then all = true end   -- once for a stop in a run (Thrall)
  end
  if all and type(h) ~= "table" then h = { since = obs.tick } end
  if type(k) ~= "table" then k = {} end
  if obs.map ~= here.map or not obs.in_combat or #foes > 0 or obs.dead or obs.ghost or type(h) ~= "table" or type(h.since) ~= "number" or not all and h.said ~= "none" and not h.given or obs.tick < h.since then
    if k.on and obs.map ~= here.map then say(obs, "out by the portal, " .. (obs.in_combat and "still in combat" or "in combat no more") .. ": in again") end
    memory.kept_in = nil
    return false
  end
  memory.kept_in = k
  if k.over and not (all and not k.all) then return false end
  if all and not k.all then k.all, k.over, k.way = true, nil, nil end
  if all then stays = false end
  local dead = dead_of(obs)
  local raise = raises and #dead > 0
  local mine = tell ~= nil and stays and raise and not another_raises(obs)
  if mine then stays = false end
  if not k.on then
    if not raise and not all and not (not stays and obs.power_type == 0 and obs.power < obs.max_power * DRINK) then return false end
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
    if not all and kept < 2 * yards / ((obs.run_speed or 0) > 0 and obs.run_speed or 7) then return false end
    local free = k.way and true or false
    if free then
      local others = field.others(obs, {})
      for i, p in ipairs(k.way.points) do
        if i > 1 and field.to_spare(obs, others, { x = p[1], y = p[2], z = p[3] }) <= 0 then free = false end
      end
    end
    if mine then
      if type(memory.run) ~= "table" then memory.run = {} end
      if type(memory.run.vain) ~= "table" then memory.run.vain = {} end
      free = free and not memory.run.vain[tostring(memory.stop or 0)]
      memory.run.vain[tostring(memory.stop or 0)] = true
      if free then memory.kept_all = obs.time tell("all out") end
    elseif all and tell then
      memory.run.vain[tostring(memory.stop or 0)] = true
      say(obs, string.format("waited for twice in vain, and it holds us in combat: %s", free and "all of us out by the portal and in again" or "no free way out, we go on as before"))
      if free then memory.kept_all = obs.time tell("all out") end
    end
    if not free then
      k.over = true
      if not raise then return false end
      for _, m in ipairs(dead) do wb.tell(string.lower(m.name), "release") wb.tell(string.lower(m.name), "cannot raise") end
      say(obs, string.format("kept in combat %.0f s by nobody in view, no raise in that, and no free way out: %d told to release", kept, #dead))
      return false
    end
    k.on, k.still = true, 0
    say(obs, string.format("kept in combat %.0f s by nobody in view, %s: out by the portal and in again, %.0f yards", kept,
                           all and "all of us" or raise and #dead .. " to raise" or string.format("mana at %.0f%%", obs.power / math.max(obs.max_power, 1) * 100), yards))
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
