-- The fight is over, nobody is on us any more, and the server still counts us
-- in combat: something holds us there. In an instance a creature that cannot
-- come to us does not let go by itself (the server's Creature::CanNotReachTarget
-- ends only in the open world), and in combat nobody drinks, eats or raises.
-- (Ourdan's five, the Underbog, 2026-12-26: three Underbog Frenzies, fish,
-- joined a fight from their pond at 17:11:33; "fight over" a second later, the
-- five walked on, and from 17:11:43 to 17:51 the healer did not drink once.)
-- Those of us who shoot kill it where it is; nobody walks to it.
-- A critter holds us just so, and is no enemy: it strikes nobody and names nobody.
-- To one of these we walk, whoever is in combat; the healer only when it has not
-- been done in as long again. Not where others would see us. (Ourdan's five, the
-- Mana-Tombs, 2026-12-26 23:35:34, from the recording: our hunter's trap caught a
-- Spider of level 1; from then on hunter and healer were in combat, and the tank lay
-- dead beside them for over ten minutes.)
--
-- A critter never comes and never lets go, so it is not waited for: at once when nobody else fights, before the
-- party goes on, which waits for who is at it (`going`, party.lua). And it is remembered from the fight: with the
-- fallen of a pull about, one 45 yards off is not among the units we are shown. (Scholomance, 28 December 2026,
-- from the recordings: two Rats by the first hall, caught in our spells at 06:12:34 and 09:46:19, held four of
-- Maldan's five in combat until one of them died at 07:45:44, and four of Sevdan's, the longest for
-- three hours. "Nobody in view who fights" was said after fight upon fight, and Malsyn left Rattlegore's body closed.)
local field = include("field")
local M = {}

local LETS_GO = 40    -- ticks: the server's ten seconds for one that has lost us
local RANGE = 30      -- yards: what our shooters' spells and shots reach (Spell.dbc)

local VIEW = 60       -- yards: as far as units are shown to us (contract.h, kViewYards)
local FAILED = 120    -- ticks: thirty seconds and no nearer is a way that failed (party.lua, wb.approach)
local CRITTER = 8     -- the creature type (CreatureType.dbc)

local function critter(u)
  local kind = u.entry and u.entry ~= 0 and wb.creature and wb.creature(u.entry)
  return type(kind) == "table" and kind.type == CRITTER
end

local function holds(u, ours)
  return (u.hostile or critter(u)) and not u.dead and not u.is_player and (u.health or 0) > 0 and not ours[u.guid] and field.in_fight(u)
end

-- One that has mended itself whole because it finds no way to us (field.lua,
-- mended_itself) is the exception: it is let be. In a dungeon such a creature gives
-- up one of us after another, ten seconds each, and goes home when the last is given
-- up; whoever strikes or shoots at it, or whose pet does, is on its list again.
-- (Degdan's five, Shadowfang Keep, 2026-12-27 15:48:26 to 16:09:16, from the
-- recording: a Whitescalp stuck at the foot of a stair turned from one of us to the
-- next every ten seconds for twenty minutes, while our mage and warlock and his imp
-- shot at it until they had no mana. Forty seconds after two of them were led off and
-- shot no more it went home. Not in a raid: there it never gives up.)
function M.evades(u)
  local v = memory.no_fight
  return type(v) == "table" and type(v.evades) == "table" and v.evades[u.guid] ~= nil
end

-- Set aside, for it cannot come to us and we do not come to it (field.lua, set_aside).
function M.aside(u)
  local v = memory.no_fight
  local f = type(v) == "table" and type(v.foes) == "table" and v.foes[u.guid]
  return type(f) == "table" and f.out == true
end

local function let_be(obs, foes, say)
  local pet = rawget(wb, "pet") and rawget(wb, "pet_mode") and wb.pet() or nil
  local l, it = memory.let_be, nil
  if #foes == 0 and obs.in_combat and not obs.dead and not obs.ghost then
    for _, u in ipairs(obs.units or {}) do if not u.dead and field.in_fight(u) and M.evades(u) then it = u break end end
  end
  if not it then
    if type(l) == "table" and l.pet and l.pet == pet then wb.pet_mode("defensive") end
    memory.let_be = nil
    return
  end
  if type(l) ~= "table" or l.guid ~= it.guid or l.pet ~= pet then
    if not (type(l) == "table" and l.guid == it.guid) then
      say(obs, string.format("%s, %.0f yards off, finds no way to us and holds us in combat: nobody touches it, and it goes home", it.name or tostring(it.entry), it.distance or 0))
    end
    if pet then wb.pet_mode("passive") if rawget(wb, "pet_follow") then wb.pet_follow() end end
    memory.let_be = { guid = it.guid, pet = pet }
  end
  if obs.attack_target == it.guid and obs.attacking ~= false then wb.stop_attack() end
  -- Shots repeat by themselves and end only when it is no longer before us (held_back.lua).
  if obs.attack_target == it.guid and not obs.moving and rawget(wb, "face") and math.abs(it.bearing or math.pi) < math.pi / 2 and type(it.x) == "number" then
    wb.face((math.atan2(it.y - obs.y, it.x - obs.x) + math.pi) % (2 * math.pi))
  end
end

-- Would one that is not in the fight notice us at `at`?
local function seen_at(obs, at)
  for _, o in ipairs(field.others(obs, { at })) do
    if field.gap(o, at) < field.notice(o, obs.level or o.level or 0) then return true end
  end
  return false
end

-- And on the straight way there? Looked at every ten yards: nobody notices from nearer than five (field.lua).
local function way_seen(obs, u)
  local d = field.gap(obs, u)
  for i = 1, math.floor(d / 10) do
    local part = 10 * i / d
    if seen_at(obs, { guid = "way", x = obs.x + (u.x - obs.x) * part, y = obs.y + (u.y - obs.y) * part, z = obs.z + (u.z - obs.z) * part }) then return true end
  end
  return seen_at(obs, u)
end

-- The critters in the fight, by guid, where each was seen last; forgotten when dead or at peace, or when we are out of it.
local function note(obs)
  local list = memory.critters_hold
  if not obs.in_combat or obs.dead or obs.ghost then memory.critters_hold = nil return {} end
  if type(list) ~= "table" then list = {} memory.critters_hold = list end
  for _, u in ipairs(obs.units or {}) do
    if u.guid and critter(u) then
      if u.dead or (u.health or 0) <= 0 or not field.in_fight(u) then list[u.guid] = nil
      else
        local c = list[u.guid]
        if type(c) ~= "table" then c = {} list[u.guid] = c end
        c.x, c.y, c.z, c.name = u.x, u.y, u.z, u.name or tostring(u.entry)
      end
    end
  end
  return list
end

-- Tried on this very walk and no nearer for so long: that one is no more walked to. Taken up again later, it is counted afresh.
local function no_nearer(obs, c, d)
  if type(c.d) ~= "number" or type(c.at) ~= "number" or type(c.tick) ~= "number" or obs.tick - c.tick > 1 or obs.tick < c.tick or d < c.d - 1 then c.d, c.at = d, obs.tick end
  c.tick = obs.tick
  return obs.tick - c.at >= FAILED
end

-- The nearest of those not among the units shown: walked to where it was. True when this tick went to it.
local function go_back(obs, list, say)
  local shown, near, guid = {}, nil, nil
  for _, u in ipairs(obs.units) do shown[u.guid] = true end
  for g, c in pairs(list) do
    if type(c) == "table" and type(c.x) == "number" and type(c.y) == "number" and type(c.z) == "number" and not shown[g] and not c.no then
      local d = field.gap(obs, c)
      if d <= VIEW and (not near or d < near.d) then near, guid = { guid = g, x = c.x, y = c.y, z = c.z, d = d, name = c.name }, g end
    end
  end
  if not near then return false end
  if near.d <= 5 then list[guid] = nil return false end      -- there, and it is not: gone or dead
  if way_seen(obs, near) then return false end
  local c = list[guid]
  -- Tried on this very walk, and nearer since? Taken up again later, it is counted afresh.
  if no_nearer(obs, c, near.d) or not obs.moving and not wb.move_to(near.x, near.y, near.z) then c.no = true return false end      -- no way there: not again
  if memory.back_to ~= guid then
    memory.back_to = guid
    say(obs, string.format("%s, %.0f yards off, was in the fight and holds us in combat: back to it", near.name, near.d))
  end
  return true
end

-- At a critter that holds us, or on the way: the party waits for us.
function M.going(obs)
  local at = memory.at_critter
  return type(at) == "number" and obs.tick >= at and obs.tick - at < 6      -- as chance.lua's own word for the same
end

-- True when this tick went to it. `shoots`: we are one of those who shoot.
function M.step(obs, foes, shoots, fight, say, healer)
  let_be(obs, foes, say)
  local kept = note(obs)
  if #foes > 0 or not obs.in_combat or obs.dead or obs.ghost then memory.held_by = nil return false end
  local h = memory.held_by
  if type(h) ~= "table" or type(h.since) ~= "number" or obs.tick < h.since then h = { since = obs.tick } memory.held_by = h end
  local ours, list, at, small, others = field.ours(obs), {}, nil, nil, false
  local early = obs.tick - h.since < LETS_GO
  local given, reach = false, false
  for _, u in ipairs(obs.units) do
    if holds(u, ours) then
      list[#list + 1] = string.format("%s, %.0f yards off", u.name or tostring(u.entry), u.distance or 0)
      others = others or not critter(u)
      if critter(u) and type(kept[u.guid]) == "table" and kept[u.guid].no or not critter(u) and M.aside(u) then given = true else reach = true end
      if shoots and not (early and not critter(u)) and not M.evades(u) and (u.distance or 99) <= RANGE and (not at or u.distance < at.distance) and
         not (wb.sight and wb.sight(u.guid) == false) then at = u end
      if critter(u) and not (type(kept[u.guid]) == "table" and kept[u.guid].no) and (healer ~= true or not early) and (not small or u.distance < small.distance) and
         not way_seen(obs, u) then small = u end
    end
  end
  -- Only such as we gave up reaching: as good as nobody in view, for who must drink or raise (kept_in.lua). (Paxdan's five,
  -- Scholomance, 29 Dec 2026, 13:52:54 to 14:14: three Rats in a wall; out by the portal, and nobody was in combat.)
  h.given = given and not reach or nil
  if early and (others or healer == true) then return false end      -- a fight not over yet, or let go by itself
  if not early and (not h.said or (#list > 0 and h.said == "none")) then
    h.said = #list > 0 and "some" or "none"
    say(obs, "still in combat ten seconds after the fight: " .. (#list > 0 and table.concat(list, "; ") or "nobody in view who fights"))
  end
  if not at and small then
    if (small.distance or 99) <= RANGE and (shoots or small.distance <= 5) and not (wb.sight and wb.sight(small.guid) == false) then at = small
    else
      -- In a wall, or behind one: the same end as for one not shown. Whoever shoots has it from elsewhere, on our way.
      -- (Sevsyn, Scholomance, 29 Dec 2026, 13:45:44 to 13:59:27: a Rat 3.4 yards off, "the closest reachable point is
      -- 3.2 yd from it", and the party waited for the hunter; one shot from thirty yards killed it.)
      local c = kept[small.guid]
      if type(c) == "table" and no_nearer(obs, c, small.distance or 99) then
        c.no = true
        say(obs, string.format("%s holds us in combat, and thirty seconds brought us no nearer than %.0f yards: on without it", small.name or tostring(small.entry), small.distance or 0))
        return false
      end
      if not obs.moving and not wb.approach(small.guid, 3) then return false end
      memory.at_critter = obs.tick
      return true
    end
  end
  if not at and not small and not others and go_back(obs, kept, say) then memory.at_critter = obs.tick return true end
  if not at then return false end
  if obs.moving then wb.stop() end
  fight(obs, at)
  return true
end

return M
