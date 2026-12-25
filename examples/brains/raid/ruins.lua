-- The Ruins of Ahn'Qiraj: what its bosses ask beyond an ordinary fight.
-- From the public scripts, not yet seen in play (24 Dec 2026).
--
--   ruins.run(obs, foes, boss, stop, how)   -- true: this tick is spent
--   how: me, role, holds (he is ours to hold), go(p), stand(), say(text), strike(unit), alive(name)
--
-- A stop says which of them it is about (data.lua, `ruins`):
--   "trap"      the ground gives way five seconds after a trap is set under one of us
--   "mana"      he drinks our mana and bursts when his is full: it is burned away
--   "eggs"      he runs after one of us; an egg that breaks beside him takes 7% of him
--   "crystals"  too strong for any tank until a crystal beside him is used, again and again
local camp = include("dungeon/camp")
local allies = include("raid/allies")
local M = {}

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- The place `yards` beyond b, seen from a.
local function beyond(a, b, yards)
  local d = math.max(flat(a, b), 0.1)
  return { x = b.x + (b.x - a.x) / d * yards, y = b.y + (b.y - a.y) / d * yards, z = b.z }
end
M.beyond = beyond

-- ------------------------------------------------------------------ the trap
local TRAP, TRAP_WIDE = { [180647] = true }, 9
function M.trap(obs, boss, how)
  local worst
  for _, o in ipairs(obs.objects or {}) do
    if (TRAP[o.entry] or o.name == "Sand Trap") and o.distance < TRAP_WIDE and (not worst or o.distance < worst.distance) then worst = o end
  end
  if not worst then memory.trap = nil return false end
  -- Straight out of it; standing in its very middle, away from him.
  if not memory.trap then memory.trap = obs.tick how.say(string.format("a trap %.0f yards off: out of it", worst.distance)) end
  local from = worst.distance > 1 and worst or boss
  local d = math.max(flat(from, obs), 0.1)
  how.go({ x = worst.x + (obs.x - from.x) / d * (TRAP_WIDE + 3), y = worst.y + (obs.y - from.y) / d * (TRAP_WIDE + 3), z = obs.z })
  return true
end

-- ------------------------------------------------------------------ the mana
local DRAIN = { [5] = "Mana Burn" }      -- not Drain Mana: he is immune, every cast missed (24 Dec 15:16)
function M.mana(obs, boss, how)
  local spell = DRAIN[obs.class]
  if not spell or (boss.max_power or 0) <= 0 or boss.power < boss.max_power * 0.2 or not camp.known(spell) then return false end
  -- A priest burns before anything else, healer or not. His mana is 25,000 and was full every
  -- twenty seconds: each time 3,000 to 3,900 to everyone within 45 yards (Arcane Eruption), five
  -- times in two minutes, and half B died of it with him at 31% (24 Dec 17:04). One burn takes a
  -- tenth of his mana, at most a fifth of the priest's own: about 1,700 every three seconds.
  if obs.power < obs.max_power * 0.08 then return false end
  if not memory.burns or memory.burns ~= boss.guid then memory.burns = boss.guid how.say(string.format("his mana is at %.0f%%: burning it", boss.power / boss.max_power * 100)) end
  if obs.casting_spell or wb.channeling and wb.channeling() then return true end
  if boss.distance > 28 then return false end
  if obs.moving then how.stand() return true end
  return camp.press(obs, spell, boss.guid) and true or false
end

-- ------------------------------------------------------------------ the eggs
local EGG, HATCHLING = 15514, 15521
M.BREAK, M.READY = 12, 0.3      -- broken when he is this near; worn down to so much before
local function eggs(obs)
  local list = {}
  local seen = {}
  for _, from in ipairs({ obs.units, wb.foes and wb.foes(90) or {} }) do      -- the second looks farther and leaves nobody out
    for _, u in ipairs(from) do if u.entry == EGG and not u.dead and u.x and not seen[u.guid] then seen[u.guid] = true list[#list + 1] = u end end
  end
  return list
end
function M.eggs(obs, foes, boss, how)
  if boss.health <= boss.max_health * 0.205 then memory.egg = nil return false end      -- naked now: an ordinary fight
  local list = eggs(obs)
  if boss.target == obs.guid then
    if obs.attacking then wb.stop_attack() end
    -- He is after us: to an egg we reach before him, and a few steps past it, so that he
    -- comes to stand at it; then on to the next.
    local egg
    for _, e in ipairs(list) do if e.guid == memory.egg then egg = e end end
    if egg and boss.distance < 9 and flat(obs, egg) < 14 then egg, memory.egg = nil, nil end
    if not egg then
      local best
      for _, e in ipairs(list) do
        local mine, his = flat(obs, e), flat(boss, e)
        local cost = mine + math.max(0, mine - his + 10) * 3 + (e.guid == memory.egg_was and 60 or 0)
        if not best or cost < best then best, egg = cost, e end
      end
      if egg then
        memory.egg, memory.egg_was = egg.guid, egg.guid
        how.say(string.format("he is after me: to the egg %.0f yards off", flat(obs, egg)))
      end
    end
    local to
    if egg then to = beyond(boss, egg, 8)
    else      -- none in sight: to a place of theirs far from him, else straight away from him
      local best
      for _, s in ipairs(wb.spawns and wb.spawns(EGG) or {}) do
        local cost = flat(obs, s) - flat(boss, s) * 0.7
        if flat(obs, s) > 15 and (not best or cost < best) then best, to = cost, s end
      end
      to = to or beyond(boss, obs, 25)
    end
    if flat(obs, to) < 2.5 then
      if obs.moving then how.stand() end
      return true
    end
    how.go(to)
    return true
  end
  memory.egg = nil
  if how.role == "healer" then return false end
  -- What crept out of the last one, first.
  local small
  for _, u in ipairs(foes) do
    if u.entry == HATCHLING and not u.dead and u.distance < 35 and (not small or u.distance < small.distance) then small = u end
  end
  if small then how.strike(small) return true end
  -- The egg where he is being led: worn down beforehand, broken when he is beside it.
  local chased = boss.target and allies.find(obs, boss.target)
  local egg, best
  for _, e in ipairs(list) do
    local cost = flat(boss, e) + (chased and chased.x and flat(chased, e) or 0)
    if not best or cost < best then best, egg = cost, e end
  end
  if egg then
    local gap = flat(boss, egg)
    if gap <= M.BREAK or egg.health > egg.max_health * M.READY then
      if gap <= M.BREAK and memory.broke ~= egg.guid then memory.broke = egg.guid how.say(string.format("he is %.0f yards from the egg: it goes", gap)) end
      how.strike(egg)
      return true
    end
  end
  if obs.attacking then wb.stop_attack() end
  if boss.distance < 18 then how.go(beyond(boss, obs, 20)) return true end
  if obs.moving then how.stand() end
  return true
end

-- -------------------------------------------------------------- the crystals
local CRYSTAL = 180619
local WEAK = { [25177] = true, [25178] = true, [25180] = true, [25181] = true, [25183] = true }
M.AT = { { x = -9407.7, y = 1960.2, z = 85.6 }, { x = -9388.4, y = 1940.2, z = 85.6 }, { x = -9357.9, y = 1929.1, z = 85.6 }, { x = -9383.3, y = 2012.7, z = 85.7 },
         { x = -9248.4, y = 1974.8, z = 85.6 }, { x = -9432.4, y = 1782.5, z = 85.6 }, { x = -9299.7, y = 1748.5, z = 85.6 }, { x = -9406.1, y = 1862.4, z = 85.6 },
         { x = -9506.2, y = 1865.6, z = 85.6 }, { x = -9282.1, y = 1887.3, z = 85.6 }, { x = -9244.4, y = 1809.0, z = 85.6 }, { x = -9367.2, y = 1780.9, z = 85.6 } }
M.NEAR = 9      -- so near he must be to the crystal when it is used
local ALWAYS = 45      -- seconds a weakness lasts, when the aura itself does not say

-- Seconds he is still weak; 0 when he is not.
function M.weak(obs, boss)
  for _, a in ipairs(wb.auras(boss.guid) or {}) do
    if WEAK[a.spell] then
      if a.remaining and a.remaining > 0 then return a.remaining end
      if not memory.weak_at or obs.tick < memory.weak_at or obs.tick - memory.weak_at > ALWAYS * 4 then memory.weak_at = obs.tick end
      return math.max(1, ALWAYS - (obs.tick - memory.weak_at) / 4)
    end
  end
  memory.weak_at = nil
  return 0
end
-- The crystal to go for: of those in sight the nearest to him, and the same one until it is gone.
function M.crystal(obs, boss)
  local pick, kept
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == CRYSTAL and o.ready ~= false then
      if o.guid == memory.crystal then kept = o end
      if not pick or flat(o, boss) < flat(pick, boss) then pick = o end
    end
  end
  if kept and flat(kept, boss) > flat(pick, boss) + 25 then kept = nil end
  pick = kept or pick
  memory.crystal = pick and pick.guid
  return pick
end
-- Who uses them: the first alive of the runners, by turns of who is there.
local function runner(stop, how)
  for _, name in ipairs(stop.runners or {}) do if how.alive(name) then return name end end
end
function M.crystals(obs, boss, stop, how)
  local weak, c = M.weak(obs, boss), M.crystal(obs, boss)
  if weak > 0 and memory.was_weak ~= true then how.say(string.format("weak for %.0f s", weak)) end
  memory.was_weak = weak > 0
  if runner(stop, how) == how.me then
    if not c then      -- none in sight: to the first place, or on round the known ones
      local i = memory.look or 1
      if flat(obs, M.AT[i]) < 8 then i = i % #M.AT + 1 memory.look = i end
      how.go(M.AT[i])
      return true
    end
    memory.look = nil
    if c.distance > 4 then how.go({ x = c.x, y = c.y, z = c.z }) return true end
    if obs.moving then how.stand() return true end
    local gap = flat(c, boss)
    if gap < M.NEAR and weak < 1.5 and not (memory.used_at and obs.tick >= memory.used_at and obs.tick - memory.used_at < 6) then
      memory.used_at = obs.tick
      how.say(string.format("uses the crystal, he is %.0f yards from it", gap))
      wb.use_object(c.guid)
    end
    return true
  end
  -- His tank leads him from one to the next: there and three yards past it.
  if boss.target == obs.guid and how.role == "tank" then
    local to = c or not memory.led_to and M.AT[1]
    if to then
      memory.led_to = true
      local spot = beyond(boss, { x = to.x, y = to.y, z = to.z }, 3)
      if flat(to, boss) > M.NEAR - 3 and flat(obs, spot) > 2 then how.go(spot) return true end
    end
  end
  -- While he is strong everyone else keeps out of his arms' reach; spells and arrows go on.
  if weak == 0 and not how.holds and boss.target ~= obs.guid and how.role ~= "tank" and (obs.class == 4 or obs.class == 1) and boss.distance < 14 then
    if obs.attacking then wb.stop_attack() end
    how.go(beyond(boss, obs, 18))
    return true
  end
  return false
end

function M.run(obs, foes, boss, stop, how)
  local kind = stop.ruins
  if kind == "trap" then return not how.holds and M.trap(obs, boss, how) end      -- his tank stays: he would come along
  if kind == "mana" then return M.mana(obs, boss, how) end
  if kind == "eggs" then return M.eggs(obs, foes, boss, how) end
  if kind == "crystals" then return M.crystals(obs, boss, stop, how) end
  return false
end

return M
