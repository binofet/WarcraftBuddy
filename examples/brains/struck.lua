-- Which players of the other side have truly struck us or ours. For the dungeon parties (dungeon/fend.lua, Bolvar's
-- rule and its reasons) and for those who quest in the world (world/band.lua, world/company.lua).
--
-- One who only has one of us selected has done nothing. (Questers of the Alliance and Husdan's five of the Horde at the
-- Deadmines' mine, 2026-12-26 09:37: each took the other's selection for an attack, selected in its turn, and a real
-- war came of it.) It has begun it when it is in combat, with one of ours for its target who is in combat too, and that
-- one of ours was wounded with no creature on them. The wound is asked for everywhere, not only where a creature is seen
-- in a fight: the combat flag outlasts the creature. (The same mine, 10:01:30, both sides with the rule that asked for it
-- only beside creatures: in the three seconds between two Defias both cried "struck" at once, with nobody wounded, and
-- five of ours were dead 26 to 41 seconds later.)
--
-- Where the client can say who struck whom (wb.blows, clients started since 26 December 10:15), that is asked, and
-- no wound is weighed: it has begun it when it struck one of ours, missed or not. A blow that comes our way from a spell
-- meant for the creatures around it is no attack: beside a creature in a fight it must have one of ours for its target as
-- well. A beast's bite is its master's doing, and whose beast it is we are not told: it counts for those of their hunters,
-- warlocks, mages and death knights who have one of ours for their target.
--
--   struck.list(obs, s, ours, reach)   -- those players, nearest first, and the guids of ours wounded so. Every tick.
--                                         s: the caller's store, { on = {}, left = {}, hp = {} }
--   struck.refused(obs, since)         -- the server said "bad target" to a press of ours since then
--   struck.world(obs)                  -- the same list for a group in the world, looked up once a tick, in memory.struck_by
--   struck.pick(obs, fits)             -- the one of them to fight; once refused as no target, it is left alone
local M = {}

M.HOLD = 20            -- seconds one that struck is still a foe with another target or none
M.LEFT = 120           -- seconds one is left alone that cannot be fought
local WORLD = 60       -- yards: as far as band.lua and company.lua went to help before
local BAD_TARGET = 12
local MASTERS = { [3] = true, [6] = true, [8] = true, [9] = true }      -- classes with a beast, a demon, a ghoul, an elemental

local function in_fight(u) return type(u.unit_flags) == "number" and math.floor(u.unit_flags / 0x80000) % 2 == 1 end

-- Who of ours was wounded by no creature since the last look. One on them at the last look counts too: its blow and its
-- death can come to us together.
local function wounds(obs, s, ours)
  local bitten, before = {}, type(s.bitten) == "table" and s.bitten or {}
  for _, u in ipairs(obs.units or {}) do
    if not u.is_player and u.hostile and not u.dead and (u.health or 0) > 1 and u.target and u.target ~= "0" and in_fight(u) then
      if ours[u.target] then bitten[u.target] = true end
    end
  end
  local now, hurt = { [obs.guid] = obs.health }, {}
  for _, m in ipairs(obs.party or {}) do if m.guid then now[m.guid] = m.health end end
  for guid, health in pairs(now) do
    local was = s.hp[guid]
    if type(was) == "number" and type(health) == "number" and health < was and not bitten[guid] and not before[guid] then hurt[guid] = true end
  end
  s.hp, s.bitten = now, bitten
  return hurt
end

-- Whom of ours each player of the other side has struck since the last look, by the server's own word: { [striker] =
-- struck }, and all of ours so struck. nil on a client that cannot say.
local function struck_by(obs, ours)
  if type(rawget(wb, "blows")) ~= "function" then return nil end
  local list = wb.blows(1)                                 -- four looks a second: none is missed, one seen twice is no harm
  if type(list) ~= "table" then return nil end
  local by, hurt, creatures, beasts, target = {}, {}, false, {}, {}
  for _, u in ipairs(obs.units or {}) do
    if u.is_player then
      if u.hostile then target[u.guid] = u.target or "0" end
    elseif u.hostile and not ours[u.guid] then
      if type(u.unit_flags) == "number" and math.floor(u.unit_flags / 0x8) % 2 == 1 then beasts[u.guid] = true      -- a player's
      elseif not u.dead and (u.health or 0) > 1 and in_fight(u) then creatures = true end
    end
  end
  for _, b in ipairs(list) do
    if b.kind ~= "heal" and ours[b.to] then
      if target[b.by] and (ours[target[b.by]] or not creatures) then by[b.by], hurt[b.to] = b.to, true end
      if beasts[b.by] then
        for _, u in ipairs(obs.units) do
          if MASTERS[u.class] and target[u.guid] and ours[target[u.guid]] then by[u.guid], hurt[b.to] = by[u.guid] or b.to, true end
        end
      end
    end
  end
  return by, hurt
end

-- The server's "bad target" to a press of ours since we took this one: it cannot be fought, nor fight us.
function M.refused(obs, since)
  for _, p in ipairs(obs.presses or {}) do
    if p.reason == BAD_TARGET and p.stage == "failed" and type(p.age) == "number" and p.age < obs.time - since then return true end
  end
  return false
end

local function foe(u) return u.is_player and u.hostile and not u.dead and (u.health or 0) > 1 end

function M.list(obs, s, ours, reach)
  local fighting, list = {}, {}
  if type(s.whom) ~= "table" then s.whom = {} end
  for _, u in ipairs(obs.units or {}) do if in_fight(u) then fighting[u.guid] = true end end
  if obs.in_combat then fighting[obs.guid] = true end
  local any = false
  for _, u in ipairs(obs.units or {}) do if foe(u) and not ours[u.guid] then any = true break end end
  local blows, hurt
  if any then blows, hurt = struck_by(obs, ours) end
  if not blows then hurt = wounds(obs, s, ours) end
  local was, seen = type(s.seen) == "table" and s.seen or {}, {}
  for guid, t in pairs(s.on) do if obs.time < t or obs.time - t > M.HOLD then s.on[guid], s.whom[guid] = nil, nil end end
  for guid, t in pairs(s.left) do if obs.time >= t or t - obs.time > M.LEFT then s.left[guid] = nil end end
  for _, u in ipairs(obs.units or {}) do
    if foe(u) and not ours[u.guid] and (u.distance or 99) <= reach then
      local whom = blows and blows[u.guid] or
                   not blows and u.target and ours[u.target] and in_fight(u) and fighting[u.target] and hurt[u.target] and u.target
      if whom then
        s.on[u.guid], s.whom[u.guid], s.left[u.guid] = obs.time, whom, nil
      elseif s.on[u.guid] and type(was[u.guid]) == "number" and u.health < was[u.guid] then
        s.on[u.guid] = obs.time                          -- it struck us, and is being hurt: the fight goes on
      end
      seen[u.guid] = u.health
      if s.on[u.guid] and not s.left[u.guid] then list[#list + 1] = u end
    end
  end
  s.seen = seen
  table.sort(list, function(a, b) return a.distance < b.distance end)
  return list, hurt
end

-- ---------------------------------------------------------- in the world

local function store()
  local s = memory.struck_by
  if type(s) ~= "table" then s = {} memory.struck_by = s end
  for _, k in ipairs({ "on", "left", "hp", "whom" }) do if type(s[k]) ~= "table" then s[k] = {} end end
  return s
end

local at, found                                          -- this tick's answer
function M.world(obs)
  if at == obs and found then return found end
  at, found = obs, {}
  if #(obs.party or {}) == 0 or type(obs.time) ~= "number" then return found end
  local any = false
  for _, u in ipairs(obs.units or {}) do if foe(u) and (u.distance or 99) <= WORLD then any = true break end end
  if not any then
    if type(memory.struck_by) == "table" then memory.struck_by.hp = nil end
    return found
  end
  local s, ours = store(), { [obs.guid] = true }
  for _, m in ipairs(obs.party) do if m.guid then ours[m.guid] = true end end
  if s.tick ~= obs.tick - 1 then s.hp = {} end           -- not looked for a while: what was lost meanwhile tells nothing
  s.tick = obs.tick
  if s.at and s.took ~= obs.tick - 1 then s.at = nil end
  if s.at and M.refused(obs, s.since) then
    wb.log(string.format("%s is no target for us, the server says, nor we for it: left alone for %d s", tostring(s.at), M.LEFT))
    s.left[s.at], s.on[s.at], s.at = obs.time + M.LEFT, nil, nil
    wb.stop_attack()
  end
  found = M.list(obs, s, ours, WORLD)
  return found
end

-- The one all of us fight: the weakest that `fits(unit, whom)`, and that one while it lives. whom: the guid of ours it struck.
function M.pick(obs, fits)
  local best
  for _, u in ipairs(M.world(obs)) do
    if fits(u, store().whom[u.guid]) then
      if u.guid == store().at then best = u break end
      if not best or u.health < best.health then best = u end
    end
  end
  if not best then return nil end
  local s = store()
  if s.at ~= best.guid then
    s.at, s.since = best.guid, obs.time
    wb.log(string.format("struck by a player: at %s (level %s, %.0f yards)", tostring(best.name or best.guid), tostring(best.level or "?"), best.distance or 0))
  end
  s.took = obs.tick
  return best
end

return M
