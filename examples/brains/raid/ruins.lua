-- The Ruins of Ahn'Qiraj: what its bosses ask beyond an ordinary fight.
-- From the public scripts, not yet seen in play (24 Dec 2026).
--
--   ruins.run(obs, foes, boss, stop, how)   -- true: this tick is spent
--   how: me, role, holds (he is ours to hold), go(p), stand(), say(text), strike(unit), alive(name)
--
-- A stop says which of them it is about (data.lua, `ruins`):
--   "trap"      the ground gives way five seconds after a trap is set under one of us
--   "mana"      he drinks our mana and bursts when his is full: all but his tank step out of it
--   "eggs"      he runs after one of us; an egg that breaks beside him takes 7% of him
--   "crystals"  too strong for any tank until a crystal beside him is used, again and again
local camp = include("dungeon/camp")
-- For some hours of 25 Dec this file kept a table under a name the classes keep a number under
-- (class.lua): a mage who had it did nothing any more. Memory outlives a reload, so it is cleared.
if type(memory) == "table" and type(memory.channel) == "table" then memory.channel = nil end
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
-- Nothing of ours takes his mana: Drain Mana and Mana Burn both missed, every cast (24 Dec 15:16
-- and 17:12). It comes from ours, a twentieth of his 25,000 each second with twenty alive and
-- next to none with four, and when it is full everyone within 45 yards takes 3,000 to 3,900
-- (Arcane Eruption): every twenty seconds, and half B died of it twice. So whoever does not hold
-- him is 49 yards off when it comes, and back when it has gone.
local ERUPTS, FULL, LATE, STONE, FIEND = 49, 0.62, 0.78, 0.72, 15527      -- STONE was 0.86: with his Fiends out his mana went from 60% to 97% in six seconds and four died in the burst, none having left (25 Dec 06:57)
function M.mana(obs, boss, how, foes, row)
  -- Another who fills with our mana (data.mana): `out` and `from` are his.
  local out, leave = row and row.out or ERUPTS, row and row.from
  if (boss.max_power or 0) <= 0 then return false end
  local full = boss.power / boss.max_power
  -- Healers stay: with all of them out, the tanks stood unhealed and four of them died, he at 49%
  -- with sixteen of us alive (17:22). Who stands at range needs three seconds, so leaves later.
  local d = flat(boss, obs)
  -- While he is stone his mana climbs slowly, 2% a second, and his three Mana Fiends are among us:
  -- with everyone out and waiting from 62% they killed the healers and then all (17:36, he at 37%,
  -- one dead before they came). They are fought, and we step out only at the very end.
  local fiends = false
  for _, u in ipairs(foes or {}) do if u.entry == FIEND and not u.dead then fiends = true end end
  local from = leave or fiends and STONE or d > 20 and not memory.erupt and LATE or FULL
  -- Healers by turns: all staying, each took every burst and all four were dead at 57, 57, 80 and
  -- 102 seconds, the tanks five seconds after the last, he at 30% (25 Dec 06:35). Half of them
  -- are out for each burst, the other half for the next; so each takes every other one.
  local m = memory.bursts
  if not m or m.boss ~= boss.guid then m = { boss = boss.guid, n = 0 } memory.bursts = m end
  if m.high and full < 0.3 then m.n, m.high = m.n + 1, nil elseif full > 0.8 then m.high = true end
  local stays = not leave and how.role == "healer" and ((how.healer or 0) + m.n) % 2 == 0
  -- Leaving by how fast it fills was tried twice (25 Dec 07:17, 07:30) and taken out: 31% and
  -- 22% where the thresholds alone had given 12%; the walking cost more than the bursts.
  -- Of the tanks only he who holds him stays: three who held nobody died in the one burst that felled
  -- the holder's half too, he at 20% (27 Dec 00:37:44; 00:41:23 two more, the other half).
  if how.holds or stays or full < from then memory.erupt = nil return false end
  if not memory.erupt then memory.erupt = obs.tick how.say(string.format("his mana is at %.0f%%: %d yards from him until it has burst, I am at %.0f", full * 100, out, d)) end
  if d < out - 2 then how.go(beyond(boss, obs, out - d)) return true end
  -- Out here: what he sent after us (his Mana Fiends while he is stone) is fought, he is not.
  local near
  for _, u in ipairs(foes or {}) do
    if u.guid ~= boss.guid and not u.dead and flat(boss, u) > out - 6 and u.distance < 30 and (not near or u.distance < near.distance) then near = u end
  end
  if near and how.role ~= "healer" then how.strike(near) return true end
  if obs.moving then how.stand() end
  return true
end

-- ------------------------------------------------------------------ the eggs
local EGG, HATCHLING = 15514, 15521
-- What a healer gives while it runs, in this order: ticks between two (the spell's cooldown in Spell.dbc,
-- or how long it lasts); low: only with his tank under half; on: only over that spell. Four ran 33 to 40
-- yards from one who led him 232 yards and gave Renew, Rejuvenation and a shield alone, some 1,000 in two
-- seconds; he died a step short, at 205 (30 Dec 01:51:38 to 01:52:08). All of these reach forty yards.
M.RUNNING = {
  { "Swiftmend", 60, low = true, on = "Rejuvenation" }, { "Pain Suppression", 720, low = true }, { "Holy Shock", 24 },
  { "Power Word: Shield", 60 }, { "Rejuvenation", 40 }, { "Renew", 48 }, { "Wild Growth", 24 },
}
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
        -- Not one he stands at already: left as he came up, it was chosen again the next tick, the others
        -- being farther than its sixty; four stepped to and fro beside him until they were dead, and he
        -- lived at 21% (30 Dec 01:02:45, 01:05:14, 01:06:16, 01:07:04).
        if his > M.BREAK and (not best or cost < best) then best, egg = cost, e end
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
local WEAK = { [25177] = "fire", [25178] = "frost", [25180] = "nature", [25181] = "arcane", [25183] = "shadow" }
M.AT = { { x = -9407.7, y = 1960.2, z = 85.6 }, { x = -9388.4, y = 1940.2, z = 85.6 }, { x = -9357.9, y = 1929.1, z = 85.6 }, { x = -9383.3, y = 2012.7, z = 85.7 },
         { x = -9248.4, y = 1974.8, z = 85.6 }, { x = -9432.4, y = 1782.5, z = 85.6 }, { x = -9299.7, y = 1748.5, z = 85.6 }, { x = -9406.1, y = 1862.4, z = 85.6 },
         { x = -9506.2, y = 1865.6, z = 85.6 }, { x = -9282.1, y = 1887.3, z = 85.6 }, { x = -9244.4, y = 1809.0, z = 85.6 }, { x = -9367.2, y = 1780.9, z = 85.6 } }
M.NEAR = 9      -- so near he must be to the crystal when it is used
-- And so near it may be used: the spell reaches thirty yards at the end of its five seconds. Waited
-- for within nine, he stood ten yards from it for half a minute, his reach keeping him so far from
-- the tank beside it; it was used twelve seconds after his Strength was back, and eight were dead
-- (25 Dec 14:42:20 to 14:42:49).
M.USE = 20
-- Yards a second he comes when he is led: 120 to 83 in nine seconds, and with five reckoned he was
-- eighty-three yards short as his Strength came back (25 Dec 13:54:49).
M.PACE = 4
local OF, LIVE, MASK, EVERY
local ALWAYS = 45      -- seconds a weakness lasts, when the aura itself does not say

-- Seconds he is still weak; 0 when he is not.
function M.weak(obs, boss)
  -- Two may lie on him, the last one's end and the new one's beginning: the one that lasts longest counts.
  -- The first of the list was read, three seconds were left of it and forty of the other, and the next
  -- crystal was used with thirty-five to go; standing still he lost 13% in the nineteen before (30 Dec 02:03:25).
  local best
  for _, a in ipairs(wb.auras(boss.guid) or {}) do
    if WEAK[a.spell] and (not best or (a.remaining or 0) > (best.remaining or 0)) then best = a end
  end
  if best then
    local a = best
    -- By the aura's own name where the client gives it ("Arcane Weakness"): by number I had
    -- arcane and shadow each under the other's name for a whole try (25 Dec 11:11).
    local named = type(a.name) == "string" and string.match(string.lower(a.name), "^(%a+) weakness")
    memory.weak_to = named and OF[named] and named or WEAK[a.spell]
    if a.remaining and a.remaining > 0 then return a.remaining end
    if not memory.weak_at or obs.tick < memory.weak_at or obs.tick - memory.weak_at > ALWAYS * 4 then memory.weak_at = obs.tick end
    return math.max(1, ALWAYS - (obs.tick - memory.weak_at) / 4)
  end
  memory.weak_at = nil
  return 0
end
-- The crystal to go for: of those in sight the nearest to him, and the same one until it is gone.
function M.crystal(obs, boss)
  local pick, kept
  -- Before the first blow has told (he is whole), the one nearest our own place, where all of us
  -- wait: with two in sight the runner took the one nearer to him, 67 yards from us, the first
  -- was used nineteen seconds into the fight, and three tanks were dead by then (25 Dec 09:46).
  local from = boss
  if boss.health and boss.max_health and boss.health >= boss.max_health * 0.995 then from = M.AT[1] end
  -- Every one the server has shown us, where the client can say so (wb.objects): the
  -- observation's own list ends at eighty yards, and the runner found the next crystal by
  -- walking six places in forty-nine seconds, one second before the weakness ended (25 Dec 10:28).
  local all = rawget(wb, "objects") and wb.objects(300) or obs.objects
  for _, o in ipairs(all or {}) do
    if o.entry == CRYSTAL and o.ready ~= false then
      o.distance = o.distance or flat(o, obs)
      if o.guid == memory.crystal then kept = o end
      if not pick or flat(o, from) < flat(pick, from) then pick = o end
    end
  end
  -- None in our own sight: the one the runner has called. His tank could not see the next, 188 yards
  -- off, knew no way to lead him and stood twelve seconds of his weakness, with the runner looking
  -- at it (25 Dec 15:31:57). One called and near us but not to be seen has been used.
  local t = memory.called_c
  if not pick and type(t) == "table" then
    if obs.tick < t.tick or obs.tick - t.tick > 240 or flat(t, obs) < 60 then memory.called_c = nil
    else pick = { guid = t.guid, x = t.x, y = t.y, z = t.z, distance = flat(t, obs), called = true } end
  end
  if from ~= boss then memory.crystal = pick and pick.guid return pick end
  if kept and flat(kept, boss) > flat(pick, boss) + 25 then kept = nil end
  pick = kept or pick
  memory.crystal = pick and pick.guid
  return pick
end
LIVE = { "Shield Block", "Last Stand", "Shield Wall", "Barkskin", "Survival Instincts", "Frenzied Regeneration", "Divine Protection", "Ice Barrier", "Mana Shield", "Power Word: Shield" }
-- The school of a spell by its own mask, so that a wrong line in the table below casts nothing.
MASK = { fire = 4, nature = 8, frost = 16, shadow = 32, arcane = 64 }
local function fits(id, school)
  local f = type(id) == "number" and wb.spell(id)
  return not f or not f.school or math.floor(f.school / MASK[school]) % 2 == 1
end
-- Ticks between one press and the next, for what has a cooldown or goes on working by itself.
EVERY = { ["Serpent Sting"] = 60, ["Arcane Shot"] = 25, ["Earth Shock"] = 25, ["Flame Shock"] = 25, ["Frost Shock"] = 25, ["Mind Blast"] = 25, ["Arcane Missiles"] = 20 }
-- What each class casts of each school (5 priest, 7 shaman, 8 mage, 9 warlock, 11 druid).
OF = {
  casts = { [5] = true, [7] = true, [8] = true, [9] = true, [11] = true },
  fire = { [8] = { "Fireball" }, [9] = { "Searing Pain", "Immolate" }, [7] = { "Flame Shock" } },
  frost = { [8] = { "Frostbolt" }, [7] = { "Frost Shock" } },
  arcane = { [3] = { "Arcane Shot" }, [8] = { "Arcane Missiles" }, [11] = { "Starfire" } },
  shadow = { [9] = { "Shadow Bolt" }, [5] = { "Mind Blast" } },
  nature = { [3] = { "Serpent Sting" }, [7] = { "Earth Shock", "Lightning Bolt" }, [11] = { "Wrath" } },
}
-- Which of these stands on a way we may run: within forty yards of a line between two of the
-- crystals' places no more than a hundred and fifty apart. The nearest of them. A Guardian killed
-- one runner on the way to the second crystal and met the next (25 Dec 13:25:16, 13:31:06), so
-- all such are killed before he is woken.
-- One that walks about: seen on a way once it is wanted until it is dead, wherever it is now.
-- `known` keeps them by guid with where each was last. One seen 166 yards off was out of sight when
-- we came, the way was called clear with nothing killed, and it walked in on us at him at 40% with
-- eighteen alive: all dead in forty seconds (25 Dec 15:23:58, 15:32:12). Returns the nearest of
-- them in sight, or nil and one that is known and not in sight.
function M.hunted(obs, foes, wanted, known)
  local best, lost
  for guid, k in pairs(known) do if obs.tick < k.tick then known[guid] = nil else k.seen = false end end
  for _, u in ipairs(foes or {}) do
    if u.x and wanted(u) then
      if u.dead or (u.health or 1) <= 0 then known[u.guid] = nil
      elseif known[u.guid] or M.on_route(obs, { u }, wanted) then
        known[u.guid] = { x = u.x, y = u.y, z = u.z, tick = obs.tick, seen = true, name = u.name }
        if not best or flat(u, obs) < flat(best, obs) then best = u end
      end
    elseif known[u.guid] and u.x then   -- in sight, but let be for now: not lost
      if u.dead or (u.health or 1) <= 0 then known[u.guid] = nil else known[u.guid].seen = true end
    end
  end
  if best then return best end
  for guid, k in pairs(known) do if not k.seen and (not lost or flat(k, obs) < flat(lost, obs)) then lost = k lost.guid = guid end end
  return nil, lost
end
function M.on_route(obs, foes, wanted)
  local best
  for _, u in ipairs(foes or {}) do
    if u.x and not u.dead and (u.health or 1) > 0 and wanted(u) then
      local on = false
      for i, a in ipairs(M.AT) do
        for j = i + 1, #M.AT do
          local b = M.AT[j]
          local len = flat(a, b)
          if len > 1 and len <= 150 then
            local t = ((u.x - a.x) * (b.x - a.x) + (u.y - a.y) * (b.y - a.y)) / (len * len)
            t = math.max(0, math.min(1, t))
            if flat(u, { x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t }) <= 40 then on = true break end
          end
        end
        if on then break end
      end
      if on and (not best or flat(u, obs) < flat(best, obs)) then best = u end
    end
  end
  return best
end
-- War Stomp: every thirty seconds from his waking, to the second in seven tries, within twenty yards.
-- It took half of all we lost in the best try: seventeen of us struck at once for 24,000, twice, and
-- the raid was dead half a minute after the second with him still weak (25 Dec 14:12:20, 14:12:50).
-- The seconds until the next one, nil when none is known.
-- To twenty-seven yards and not to twenty-three: he comes after them. Nineteen of the 80 who set off
-- were still 9 to 19 yards from him as it came, though most had gone 19 to 26 yards (25 Dec 16:19).
M.STOMP, M.CLEAR, M.OUT = 25188, 8, 27
function M.stomp(obs, boss)
  local s = memory.stomp
  if type(s) ~= "table" or s.guid ~= boss.guid or obs.tick < s.seen or obs.tick - s.seen > 80 then
    s = { guid = boss.guid, seen = obs.tick }
    memory.stomp = s
  end
  s.seen = obs.tick
  local awake = boss.target and string.find(boss.target, "[1-9a-f]")
  if not s.at and awake and boss.health and boss.max_health and boss.health >= boss.max_health * 0.995 then s.at = obs.tick end
  if rawget(wb, "casts") then
    for _, c in ipairs(wb.casts(boss.guid, 10) or {}) do
      if c.spell == M.STOMP and c.went then s.at = obs.tick - math.floor((c.ago or 0) * 4 + 0.5) end
    end
  end
  if not s.at then return nil end
  -- One and a half seconds late it is taken for passed unseen, and the next is counted from there.
  local left = 120 - (obs.tick - s.at) % 120
  if left > 114 and obs.tick - s.at >= 120 then return 0 end
  return left / 4
end
-- Who uses them: the first alive of the runners, by turns of who is there.
local function runner(stop, how)
  for _, name in ipairs(stop.runners or {}) do if how.alive(name) then return name end end
end
function M.crystals(obs, boss, stop, how)
  local weak, c = M.weak(obs, boss), M.crystal(obs, boss)
  local pct = boss.health and boss.max_health and boss.max_health > 0 and boss.health / boss.max_health * 100 or 0
  if weak > 0 and memory.was_weak ~= true then how.say(string.format("weak for %.0f s to %s: he has %.0f%%", weak, tostring(memory.weak_to), pct)) end
  if weak == 0 and memory.was_weak == true then how.say(string.format("his Strength is back: he has %.0f%%", pct)) end
  memory.was_weak = weak > 0
  -- A crystal used, seen by every one of us alike: the one we looked to is gone from those that
  -- are ready, and he stood beside it. Seven seconds from then nobody leads him on (below).
  local seen = memory.seen_c
  -- Also when no next one is in sight: it stood two hundred yards off, the tank he looked at knew
  -- of no crystal used, led him on, and he was 44 yards from it when it went off (25 Dec 15:14:06).
  local gone = seen and (c and seen.guid ~= c.guid or not c and flat(seen, obs) < 60)
  -- To eighty yards: used as he comes from fifty-seven, the next was called that same moment, he
  -- was led off to it and was forty from the first as it went off: all dead with him at 99%
  -- (25 Dec 15:43:36).
  if gone and flat(seen, boss) < 80 then
    memory.used_seen, memory.used_place = obs.tick, { x = seen.x, y = seen.y, z = seen.z }
    how.say(string.format("a crystal is used with him %.0f yards from it: he has %.0f%%", flat(seen, boss), pct))
  end
  if gone then memory.seen_c = nil end
  if c then memory.seen_c = { guid = c.guid, x = c.x, y = c.y, z = c.z } end
  -- Arcane Missiles are five seconds of one channel, which is not in obs.casting_spell
  -- (wb.channeling tells of it, a moment after the press; so the five seconds are counted): no
  -- step and no other press until they are out, unless he is out of reach or they were refused.
  local ch = memory.missiles
  if type(ch) == "table" then
    local over = obs.tick < ch.at or obs.tick - ch.at >= 20 or flat(obs, boss) > 38
    for _, p in ipairs(obs.presses or {}) do
      -- Refused, it is asked for again at once: each mage had four tries in the 45 seconds of an
      -- arcane weakness, three refused (51 moving, 67 not ready) and five seconds waited after each
      -- as if it had gone off, and he lost four points in it (25 Dec 14:01:54).
      if p.spell == ch.spell and p.stage == "failed" and (p.age or 99) <= (obs.tick - ch.at) / 4 + 0.3 then
        over = true
        if type(memory.school_at) == "table" then memory.school_at["Arcane Missiles"] = nil end
        if type(memory.camp_at) == "table" then memory.camp_at[ch.spell] = nil end
      end
    end
    if not over then return true end
    memory.missiles = nil
  end
  if runner(stop, how) == how.me then
    if not c then      -- none in sight: round the known places, the nearest not yet looked at first
      -- In the order of the list the next lay anywhere: one crystal was used, the runner walked
      -- seventeen seconds and found no second before his weakness ended, and sixteen died in
      -- forty seconds (25 Dec 08:22).
      local seen = memory.looked
      if type(seen) ~= "table" then seen = {} memory.looked = seen end
      local i, best
      for k, p in ipairs(M.AT) do
        if flat(obs, p) < 8 then seen[k] = true end
        if not seen[k] and (not best or flat(obs, p) < best) then i, best = k, flat(obs, p) end
      end
      if not i then memory.looked = {} i = 1 end
      -- Where the runner is on that way, every five seconds: 81 yards took him 71 seconds and no
      -- line said why (25 Dec 08:54).
      if memory.look == i and obs.tick % 20 == 0 then
        how.say(string.format("runner at %.0f %.0f: %.0f yards to the place, %s", obs.x, obs.y, flat(obs, M.AT[i]), obs.moving and "walking" or "standing"))
      end
      if memory.look ~= i then memory.look = i how.say(string.format("no crystal in sight: to the place at %.0f %.0f, %.0f yards", M.AT[i].x, M.AT[i].y, flat(obs, M.AT[i]))) end
      how.go(M.AT[i])
      return true
    end
    if memory.look or memory.seen_crystal ~= c.guid then
      memory.seen_crystal = c.guid
      how.say(string.format("crystal at %.0f %.0f: %.0f yards from me, %.0f from him", c.x, c.y, c.distance or 0, flat(c, boss)))
    end
    memory.look, memory.looked = nil, nil
    if how.call and not c.called and (memory.call_c ~= c.guid or obs.tick < memory.call_at or obs.tick - memory.call_at >= 32) then
      memory.call_c, memory.call_at = c.guid, obs.tick
      how.call(c)
    end
    -- Hunters run first, by the Cheetah while there is a way to go; a rogue is worth more at his back.
    if c.distance > 20 and camp.known("Aspect of the Cheetah") and not camp.aura(obs.guid, "Aspect of the Cheetah") and camp.press(obs, "Aspect of the Cheetah") then return true end
    if c.distance > 4 then how.go({ x = c.x, y = c.y, z = c.z }) return true end
    if obs.moving then how.stand() return true end
    local gap = flat(c, boss)
    -- The first of a try as he comes, not when he is there: it works five seconds after it is
    -- used, and in those seconds, strong among us at the crystal, he killed two or three
    -- every try (used 11:32:58 with him 7 yards off, weak 11:33:03, three dead between). He
    -- ran the last eighty yards to us in eight seconds, so from forty-five he is beside it in
    -- time. Only at full health, coming nearer, and awake.
    local coming = memory.gap_was and gap < memory.gap_was - 1
    memory.gap_was = gap
    -- (Asked "coming nearer and in a fight" it never spoke, 11:42; awake is: he looks at one of ours.)
    local early = weak == 0 and boss.target and string.find(boss.target, "[1-9a-f]") and boss.health and boss.max_health and boss.health >= boss.max_health * 0.995 and gap < 45
    -- Later ones as he comes too: when at his pace of the last two seconds he is beside it in the
    -- five it takes to work, so that the runner is away before he is there.
    local w = memory.pace
    if type(w) ~= "table" or w.guid ~= c.guid or obs.tick < w.at or obs.tick - w.at > 16 then w = { guid = c.guid, at = obs.tick, gap = gap } memory.pace = w end
    local ran = obs.tick - w.at
    -- Once he has been struck down a little his pace is taken for three yards a second at most: a
    -- burst of two seconds made sixty-one yards look near enough, he was 37 off as it went off, and
    -- a half with all twenty alive was dead in a minute (25 Dec 16:21:13); from 37 he was 24 off,
    -- and it gave nothing either (15:55:11). His first run at us, at full health, is faster.
    local pace = ran > 0 and (w.gap - gap) / ran or 0
    if boss.health and boss.max_health and boss.health < boss.max_health * 0.98 then pace = math.min(pace, 0.75) end
    local due = ran >= 8 and w.gap - gap > 2 and gap - pace * 20 < M.USE
    -- And hurt with him beside it, at once: one stood at the third with him on it and twelve
    -- seconds of weakness left, waiting for eight, and was dead a second too soon (25 Dec 13:26:11).
    local hurt = gap < M.USE and obs.health and obs.max_health and obs.health < obs.max_health * 0.7
    -- But only near the end of a weakness: used for a hurt runner with 24 seconds of it left, those were
    -- lost, and he was at 41% when the last of us fell (30 Dec 02:01:15). Fourteen, as before a stomp.
    if hurt and weak >= 8 and weak < 14 or (gap < M.USE or early or due) and weak < 8 then early = true else early = false end
    -- Its spell is five seconds of casting, by a hidden creature beside the crystal and not by who
    -- uses it. Used one second before his stomp with him eleven yards off, it was gone and no
    -- weakness came (25 Dec 15:34:20); whether the stomp broke that cast is not known. With one due
    -- in those seconds it is used before that, or when it has passed.
    local stomp = gap < 26 and M.stomp(obs, boss)
    if stomp and stomp > 0 then
      if stomp <= 5.5 then
        if early and memory.stomp_wait ~= c.guid then memory.stomp_wait = c.guid how.say(string.format("a stomp in %.0f s: the crystal is used after it", stomp)) end
        early = false
      elseif not early and gap < M.USE and weak >= 8 and weak < 14 and stomp - (weak - 8) <= 5.5 then early = true end
    end
    if early and not (memory.used_at and obs.tick >= memory.used_at and obs.tick - memory.used_at < 6) then
      memory.used_at = obs.tick
      how.say(string.format("uses the crystal, he is %.0f yards from it%s", gap, gap >= M.USE and " and coming" or hurt and ", and I am hurt" or ""))
      wb.use_object(c.guid)
    end
    return true
  end
  -- As it goes off, five seconds after its use: how far he is from it. Two gave no weakness with him
  -- in reach and no stomp near, by lines two seconds apart (25 Dec 14:33:01, 15:55:11).
  local due = memory.used_seen and memory.used_place
  if due and memory.off_said ~= memory.used_seen and obs.tick - memory.used_seen >= 19 and obs.tick - memory.used_seen < 28 then
    memory.off_said = memory.used_seen
    how.say(string.format("the crystal goes off: he is %.1f yards from it, weak for %.0f s yet", flat(due, boss), weak))
  end
  -- One used as he comes is the one he is led to until it has worked, not the next: used with him
  -- 32 yards off, it was gone from sight, his tanks turned that same second for one 138 yards
  -- away, no weakness came, and all were dead in a minute with him at 68% (25 Dec 14:08:19).
  local held = memory.used_seen and obs.tick >= memory.used_seen and obs.tick - memory.used_seen < 28
  local place = held and type(memory.used_place) == "table" and memory.used_place or nil
  if place and flat(place, boss) > M.NEAR then
    held, c = false, { guid = "used", x = place.x, y = place.y, z = place.z or boss.z }
  end
  -- His tank leads him from one to the next: there and three yards past it.
  -- Whoever he looks at, not a tank alone: with the leader dead at ten seconds he looked at a
  -- warlock and a shaman through his weakness, stood at the first crystal the whole of it, and
  -- the next one, seen 79 yards off two seconds after the first was used, was never reached
  -- (25 Dec 09:25).
  -- The one he looks at uses what it has to live, as he turns to it and not at a third of its
  -- health: weak, he strikes a tank for 1,251 to 1,762 every 1.7 seconds, our tanks have some
  -- 6,100, and each lasted ten to twenty seconds (25 Dec 12:48). One at a time, each tried
  -- again after thirty seconds.
  -- His Enveloping Winds stun the one he looks at for ten seconds, every twenty, and he stands there
  -- with it: with tanks holding him the whole of a leg he went 105 yards in thirty-six seconds (25
  -- Dec 16:09:39), where he follows one who runs at five to seven a second. Nothing takes them off
  -- but what frees oneself of a stun; each stun is told, with whether that was at hand.
  local wound = camp.aura(obs.guid, "Enveloping Winds")
  if wound and not memory.wound then
    memory.wound = obs.tick
    how.say(string.format("WINDS on me%s", boss.target == obs.guid and ", and he looks at me" or ""))
  elseif not wound and memory.wound then
    how.say(string.format("WINDS off me after %.1f s", (obs.tick - memory.wound) / 4))
    memory.wound = nil
  end
  if wound and boss.target == obs.guid and camp.known("Every Man for Himself") then
    local at = memory.freed
    if (not at or obs.tick < at or obs.tick - at > 480) and camp.press(obs, "Every Man for Himself") then
      memory.freed = obs.tick
      how.say("WINDS: Every Man for Himself")
    end
  end
  if boss.target == obs.guid and boss.distance and boss.distance < 40 then
    memory.lived = type(memory.lived) == "table" and memory.lived or {}
    -- Ten seconds between one and the next: Vendan and Gardan each spent all three within a
    -- second of his turning to them (25 Dec 12:52:21, 12:52:30).
    local last = memory.lived_at
    local due = not last or obs.tick < last or obs.tick - last >= 40
    for _, name in ipairs(due and LIVE or {}) do
      local at = memory.lived[name]
      if camp.known(name) and (not at or obs.tick < at or obs.tick - at > 120) then
        if camp.press(obs, name) then memory.lived[name] = obs.tick memory.lived_at = obs.tick how.say("he looks at me: " .. name) break end
      end
    end
  end
  if boss.target == obs.guid then
    if memory.leads ~= boss.guid then memory.leads = boss.guid how.say(string.format("he looks at me: I lead him to the next crystal%s", c and string.format(", %.0f yards", flat(c, boss)) or "")) end
    -- A crystal just used works some five seconds after (used 10:18:15, weak 10:18:20), and only
    -- on one who is still beside it: at the second, used at 10:19:03, the next was in sight a
    -- second later, he was led off towards it, no weakness came, and sixteen died in thirty-three
    -- seconds (25 Dec 10:19). So: seven seconds held where the one we led him to was used.
    if held then
      if memory.hold_said ~= memory.used_seen then memory.hold_said = memory.used_seen how.say("the crystal is used: I hold him here until it works") end
      return false
    end
    -- Not led on while there is weakness to spare: all of us left for a crystal 96 yards off as
    -- a fire weakness began, walked through it, and took four points off him in forty-five
    -- seconds, where fifteen fell in thirty-seven with the next crystal 32 yards off (25 Dec
    -- 12:43 and 11:22). He is fought where he stands until the weakness left is the walk's time
    -- (M.PACE) and ten seconds more.
    -- That is for one who is no tank. A tank leads him from the start: kept standing until the
    -- walk was due, with three tanks alive the whole weakness, he came to the next crystal 98
    -- yards off twenty-nine seconds after his Strength was back (25 Dec 13:02). Nobody else
    -- stops striking for it (below).
    if weak > 0 and c and how.role ~= "tank" and weak > flat(c, boss) / M.PACE + 10 then
      if memory.stay_said ~= c.guid then memory.stay_said = c.guid how.say(string.format("weak for %.0f s yet and the next crystal %.0f yards off: I keep him here", weak, flat(c, boss))) end
      return false
    end
    local to = c or not memory.led_to and M.AT[1]
    -- With none in his tank's own sight, to the runner, who stands at the next or is on his way
    -- to it: the tank held him where the first had been and no second was ever reached.
    if not c and memory.led_to and rawget(wb, "roster") then
      local name = runner(stop, how)
      local r = wb.roster()
      for _, m in ipairs(r and r.members or {}) do
        if name and string.lower(m.name or "") == name and not m.dead and m.x and flat(m, boss) < 200 and flat(m, boss) > M.NEAR then to = m end
      end
    end
    if to then
      memory.led_to = true
      local spot = beyond(boss, { x = to.x, y = to.y, z = to.z }, 3)
      if flat(to, boss) > M.NEAR - 3 and flat(obs, spot) > 2 then how.go(spot) return true end
    end
  end
  -- The one he looks at leads him. The other tanks strike him until the walk is due, and then go
  -- just ahead of him and strike from there, where to be looked at brings him on. Striking from
  -- behind they won him back: thirty yards of 135 in a whole weakness, with nobody dead and him at
  -- 68% (25 Dec 13:38:30). With hands off him for the whole of it they came to the crystal in
  -- time, but he takes no taunt: 2,177 struck by tanks where 20,626 had been, 22 of his 25 blows
  -- on those who are no tanks where 2 of 27 had been, everybody's hands held, and he lost 8%
  -- where he had lost 32% (13:48:28).
  if weak > 0 and c and how.role == "tank" and boss.target ~= obs.guid and how.holder and not (held and flat(c, boss) <= 60) then
    local d = flat(c, boss)
    local well = how.holder(boss.target)
    -- On a long leg they leave at once and keep fourteen yards before him. His winds stunned the
    -- one who led him ninety-six yards from the crystal, the next was behind them both, and he ran
    -- forty-five yards back to it: the leg was lost by that and half B with it (25 Dec 16:45:18).
    local long = d > 60
    if d > M.NEAR + 6 and weak <= d / M.PACE + 10 and well and (long or well >= 1 / 3) then
      local front = ((obs.x - boss.x) * (c.x - boss.x) + (obs.y - boss.y) * (c.y - boss.y)) / d
      if memory.before_him ~= c.guid then memory.before_him = c.guid how.say(string.format("the walk is due: just ahead of him to the next crystal, %.0f yards", d)) end
      if long then
        if front >= 12 then if obs.moving then how.stand() end return true end
        how.go({ x = boss.x + (c.x - boss.x) / d * 16, y = boss.y + (c.y - boss.y) / d * 16, z = c.z })
        return true
      end
      if front > 1 and flat(obs, boss) <= 5 then return false end
      local p = { x = boss.x + (c.x - boss.x) / d * 4, y = boss.y + (c.y - boss.y) / d * 4, z = c.z }
      if flat(obs, p) > 1.5 then how.go(p) elseif obs.moving then how.stand() end
      return true
    end
  end
  -- One brings him, the runner waits at the next crystal, and nobody else walks for the walk's
  -- sake: when all of us walked, a fire weakness took four points off him (25 Dec 12:43). Those
  -- who strike or mend from afar stay where they are while he is within twenty-eight yards;
  -- beyond it they go to a place eighteen yards past him on the way to the next crystal, so
  -- that he comes towards them. Blades are at him and go with him of themselves.
  local blade = obs.class == 1 or obs.class == 4 or how.role == "tank"
  -- A heal reaches forty yards, so a healer stands to thirty-four; and a cast begun is finished
  -- first while he is within thirty-eight. Healers set off at twenty-eight in the middle of
  -- their heals, and tanks died with heals broken off at that distance (25 Dec 13:15).
  -- And in long strides: gone after him, they go on until he is within eighteen. Stopping just
  -- inside the reach each began a heal of three seconds, he was led out of it before the end, and
  -- they set off again: 1,528 healed in the ten seconds in which the second tank died, where
  -- 10,000 had been, with three healers standing (25 Dec 13:25:50). What needs no standing still
  -- they give on the way. A press not yet answered is a cast as well.
  local reach = how.role == "healer" and 34 or 28
  local off = flat(obs, boss)
  local far = weak > 0 and boss.target ~= obs.guid and not blade
  local busy = obs.casting_spell and obs.casting_spell ~= 0 or rawget(wb, "channeling") and wb.channeling() ~= nil
  for _, p in ipairs(obs.presses or {}) do if (p.stage == "sent" or p.stage == "started") and (p.age or 99) < 1 then busy = true end end
  -- Out of the stomp's twenty yards before it comes, all but the tanks and the one he looks at. A
  -- cast in hand is finished first, so they set off two and a half seconds before the walk is due.
  local stomp = M.stomp(obs, boss)
  -- Twelve who had set off two to five seconds before it were struck dead within its twenty yards
  -- (25 Dec 15:55:29), and nothing told how far they had come. As it is due: each says so.
  local from = memory.stomp_from
  if from and (obs.tick < from.t or obs.tick - from.t > 40) then memory.stomp_from = nil
  elseif from and stomp and stomp <= 0.5 then
    how.say(string.format("STOMP due: he is %.0f yards from me, at %.0f %.0f; I came %.0f yards in %.1f s, he stood %.0f from me then, moving=%s", off, obs.x, obs.y,
      flat(from, obs), (obs.tick - from.t) / 4, from.off, tostring(obs.moving)))
    memory.stomp_from = nil
  end
  -- In his Strength one stomp struck twelve dead who had set off two to five seconds before it (25
  -- Dec 15:55:29): then nobody but the one he looks at is within its reach in the eight seconds
  -- before it, the other tanks neither.
  local deadly = weak == 0 and stomp and stomp <= M.CLEAR
  -- One he is walking away from need not step out: three healers at 22 yards went backwards for a
  -- stomp in four seconds while he went from them at six yards a second; two seconds after it they
  -- were 48 to 53 yards from the tank he looked at, and it died (25 Dec 16:43:04 to 16:43:11).
  local then_at = memory.his_way
  if type(then_at) ~= "table" or then_at.guid ~= boss.guid or obs.tick < then_at.t or obs.tick - then_at.t > 12 then then_at = nil memory.his_way = { guid = boss.guid, x = boss.x, y = boss.y, t = obs.tick }
  elseif obs.tick - then_at.t >= 8 then memory.his_way = { guid = boss.guid, x = boss.x, y = boss.y, t = obs.tick, vx = (boss.x - then_at.x) / (obs.tick - then_at.t), vy = (boss.y - then_at.y) / (obs.tick - then_at.t) } end
  local v = memory.his_way
  local gone = false
  if stomp and weak > 0 and v.vx and (v.vx ^ 2 + v.vy ^ 2) ^ 0.5 * 4 > 3 then
    gone = flat(obs, { x = boss.x + v.vx * stomp * 4, y = boss.y + v.vy * stomp * 4 }) >= M.OUT and flat(obs, { x = boss.x + v.vx * 4, y = boss.y + v.vy * 4 }) > off
  end
  if stomp and not gone and (how.role ~= "tank" or deadly) and boss.target ~= obs.guid and (deadly or stomp <= math.max(0, M.OUT - off) / 7 + 3) then
    if off < M.OUT and not busy then
      if memory.stomp_said ~= memory.stomp.at then memory.stomp_from = { x = obs.x, y = obs.y, t = obs.tick, off = off } memory.stomp_said = memory.stomp.at how.say(string.format("a stomp in %.0f s and he is %.0f yards from me: I step out of it", stomp, off)) end
      if obs.attacking then wb.stop_attack() end
      how.go(beyond(boss, obs, M.OUT + 3 - off))
      return true
    end
    far = false
    if blade and off >= 20 then
      if obs.attacking then wb.stop_attack() end
      return true
    end
  end
  -- On a long leg half the healers go before him as the crystal is used, and stand while he comes by.
  -- Led well he goes six yards a second and we seven: all four healers set off after him at
  -- thirty-four yards and walked for twelve seconds, and a tank had nothing but Renew in the thirteen
  -- before it died to blows of 1,300 (25 Dec 16:32:54 to 16:33:09).
  local used = memory.used_seen
  if how.role == "healer" and how.van and c and used and obs.tick >= used and obs.tick - used < 48 and memory.van_there ~= used and boss.target ~= obs.guid then
    local d = flat(c, boss)
    if d > 60 then
      local ux, uy = (c.x - boss.x) / d, (c.y - boss.y) / d
      if (obs.x - boss.x) * ux + (obs.y - boss.y) * uy >= 27 then memory.van_there = used
      elseif not busy then
        if memory.van_said ~= used then memory.van_said = used how.say(string.format("a leg of %.0f yards: I go before him, he is %.0f yards from me", d, off)) end
        how.go({ x = boss.x + ux * 32, y = boss.y + uy * 32, z = boss.z or c.z })
        return true
      end
    end
  end
  -- And with the tank he looks at under half, one who comes after him stops at twenty-six to heal.
  local low = how.role == "healer" and how.holder and off <= 26 and (how.holder(boss.target) or 1) < 0.5
  if not far or off <= 18 or low then memory.striding = nil elseif off > reach then memory.striding = true end
  if far and memory.striding and not (busy and off <= 38) then
    local d = c and flat(c, boss) or 0
    local p = d > 18 and { x = boss.x + (c.x - boss.x) / d * 18, y = boss.y + (c.y - boss.y) / d * 18, z = c.z } or { x = boss.x, y = boss.y, z = boss.z }
    if memory.moved_to ~= (c and c.guid or "him") then memory.moved_to = c and c.guid or "him" how.say(string.format("he is %.0f yards from me: on along his way", off)) end
    if how.role == "healer" and boss.target and obs.moving then
      memory.on_way = type(memory.on_way) == "table" and memory.on_way or {}
      local left = how.holder and how.holder(boss.target) or 1
      for _, h in ipairs(M.RUNNING) do
        local name, at = h[1], memory.on_way[h[1]]
        if camp.known(name) and not (at and obs.tick >= at and obs.tick - at < h[2]) and (not h.low or left < 0.5)
           and (not h.on or camp.aura(boss.target, h.on)) and camp.press(obs, name, boss.target) then
          memory.on_way[name] = obs.tick
          if h.low then how.say(string.format("on the way: %s, his tank has %.0f%%", name, left * 100)) end
          return true
        end
      end
    end
    how.go(p)
    return true
  end
  -- While he is strong everyone else keeps out of his arms' reach; spells and arrows go on.
  -- His tanks too, all but the one he looks at: each tank went to him in his Strength and all
  -- were dead before the first weakness in four tries running, thirteen seconds at the least,
  -- and through the weakness he then killed one who was no tank every four seconds (25 Dec
  -- 09:46 to 10:05). A tank kept whole takes him when he is weak.
  if weak == 0 and boss.target ~= obs.guid and (how.role == "tank" or not how.holds and (obs.class == 4 or obs.class == 1)) and boss.distance < (stomp and stomp < 22 and 22 or 14) then
    if how.role == "tank" and memory.strong_off ~= boss.guid then memory.strong_off = boss.guid how.say("he is strong and looks at another: I keep out of his reach until he is weak") end
    if obs.attacking then wb.stop_attack() end
    -- Out of his stomp's reach as well, but for the first eight seconds after one.
    how.go(beyond(boss, obs, stomp and stomp < 22 and math.max(24 - flat(boss, obs), 4) or 18))
    return true
  end
  memory.leads = nil
  -- A tank's hand on him first. No taunt takes him ("Taunt ... missed 1, kind 8", every press),
  -- he goes to whoever has struck him most, and in every try he killed the hunters, then the
  -- warlocks, then a tank who had not touched him (25 Dec 11:33). So nobody but a tank
  -- strikes him in his Strength, nor in his weakness until he has looked at one same tank for
  -- three seconds, six for hunters and warlocks; and again after each time he turns.
  if how.role ~= "tank" and how.role ~= "healer" and boss.target ~= obs.guid and how.tanked then
    -- On any tank, not one same tank three seconds: he went from tank to tank, the count began
    -- again each time, a mage's hand was held 18, 15 and 26 seconds of 94 and cast ten
    -- Frostbolts in a frost weakness (1,295 apiece); 99% to 88% in three weaknesses with fifteen
    -- of us alive (25 Dec 12:21). Hunters and warlocks wait two seconds, the rest none.
    local on = weak > 0 and boss.target and how.tanked(boss.target) and true or nil
    if on ~= memory.tank_has then memory.tank_has, memory.tank_since = on, on and obs.tick or nil end
    local wait = (obs.class == 3 or obs.class == 9) and 8 or 0
    -- Only in his weakness. Held in his Strength too, nobody struck him at all, he went from
    -- healer to healer away from the crystal as it was used, no weakness came, and all were dead
    -- in thirty seconds (25 Dec 11:42).
    if weak > 0 and (not memory.tank_since or obs.tick < memory.tank_since or obs.tick - memory.tank_since < wait) then
      if memory.held_hand ~= true then memory.held_hand = true how.say("my hand is held: he looks at one who is no tank") end
      if obs.attacking then wb.stop_attack() end
      return true
    end
    if memory.held_hand then memory.held_hand = nil how.say("a tank has him: I strike") end
    if how.threat and M.early(obs, boss) then
      if memory.first_said ~= memory.boss_woke.at then memory.first_said = memory.boss_woke.at how.say("he is just awake: five seconds for his tank alone") end
      if obs.attacking then wb.stop_attack() end
      return true
    end
    if how.threat and M.over(obs, boss, c, weak, how) then return true end
  end
  -- In his weakness each caster casts the school he is weak to, read from the aura he carries:
  -- through three weaknesses Frostbolts struck him for 97 to 388, thirteen Shadow Bolts for
  -- 2,456 together, and all of us took ten points off him a round (25 Dec 11:01). One with
  -- nothing of the school casts what it has; blades and healers go on as they are.
  local school = weak > 0 and memory.weak_to
  if not school then memory.school_said = nil end
  if school and how.role ~= "tank" and how.role ~= "healer" and not how.holds then      -- (how.healer is a number: for one try the healers cast Mind Blast and Wrath and three tanks died in twenty seconds, 25 Dec 11:23)
    local mine = OF[school][obs.class or 0]
    if OF.casts[obs.class or 0] and memory.school_said ~= school then
      memory.school_said = school
      local have
      for _, name in ipairs(mine or {}) do if camp.known(name) then have = have or name end end
      how.say(string.format("weak to %s: I cast %s", school, have or "(none of it) what I have"))
    end
    -- The burn (raid.lua presses it while memory.burn_until runs) in the first weakness whose
    -- school this one has, a blade or hunter in the first of all: a fire weakness took fifteen
    -- points off him in thirty-seven seconds where the others took ten (25 Dec 11:22). His
    -- leader is dead by then and calls nothing, so each sets its own, once in five minutes.
    local has = not OF.casts[obs.class or 0]
    for _, name in ipairs(mine or {}) do has = has or camp.known(name) ~= nil and camp.known(name) ~= false end
    local b = memory.oss_burnt
    if has and (not b or obs.tick < b or obs.tick - b > 1200) then
      memory.oss_burnt, memory.burn_until = obs.tick, obs.tick + 120
      how.say(string.format("BURN in his %s weakness", school))
    end
    if mine and boss.distance and boss.distance <= 30 and not obs.moving then
      for _, name in ipairs(mine) do
        -- Turned to him first: 4, 4 and 3 Shadow Bolts of three warlocks were refused for not
        -- facing him (134), he being led about (25 Dec 13:02).
        local id = camp.known(name)
        memory.school_at = type(memory.school_at) == "table" and memory.school_at or {}
        local at = memory.school_at[name]
        if id and fits(id, school) and not (at and obs.tick >= at and obs.tick - at < (EVERY[name] or 0)) then
          if not obs.casting_spell and rawget(wb, "face_unit") then wb.face_unit(boss.guid) end
          if camp.press(obs, name, boss.guid) then
            memory.school_at[name] = obs.tick
            if name == "Arcane Missiles" then memory.missiles = { at = obs.tick, spell = id } end
            return true
          end
        end
      end
    end
  end
  return false
end

-- On a long leg his tank must stay the one he looks at: led by a tank he walked five to seven yards
-- a second, going from one damage dealer to the next two (25 Dec 15:16:56, 15:32:09). From the use
-- of a crystal with the next over 120 yards off until he is within forty of it, who stands above
-- four fifths of his tank's threat stops, and strikes again below it. The list is the server's; with
-- none, or an old one, nobody is held, and that is said. Healers are never asked.
M.LONG, M.LONG_END, M.SHARE = 120, 40, 0.8

-- Ticks since he woke, nil when that is not known: he is seen in combat at full health.
function M.woke(obs, boss)
  local w = memory.boss_woke
  if type(w) ~= "table" or w.guid ~= boss.guid or obs.tick < w.at then w = nil end
  if not boss.in_combat then w = nil
  elseif not w and boss.max_health and (boss.health or 0) >= boss.max_health * 0.995 then w = { guid = boss.guid, at = obs.tick } end
  memory.boss_woke = w
  return w and obs.tick - w.at or nil
end

-- His first five seconds are his tank's: he looked at a healer four seconds after waking, for the
-- heals on a tank who had hardly struck him, and three healers were dead in twelve seconds more
-- (25 Dec 15:43:31). Until then no heal but a shield, unless one of us is under two fifths.
M.FIRST = 20
function M.early(obs, boss)
  local t = M.woke(obs, boss)
  return t ~= nil and t < M.FIRST
end

-- The threat of the second of his living tanks, and ours; nil when his list is not known or old.
function M.second(how, boss)
  local list = how.threat and how.holder and how.threat(boss.guid)
  if not list or (list.age or 0) >= 3 then return nil end
  local top, next_, mine = nil, nil, 0
  for _, e in ipairs(list) do
    if e.guid == how.guid then mine = e.threat
    elseif how.holder(e.guid) then
      if not top or e.threat > top then top, next_ = e.threat, top elseif not next_ or e.threat > next_ then next_ = e.threat end
    end
  end
  return next_ and next_ > 0 and { mine = mine, tank = next_ } or nil
end

function M.over(obs, boss, c, weak, how)
  -- And from his waking to his first weakness the same measure, on whatever leg.
  local t = M.woke(obs, boss)
  if t and weak > 0 then memory.boss_woke.weak = true end
  local opening = t and t < 160 and not memory.boss_woke.weak
  local leg = memory.long_leg
  if type(leg) ~= "table" or obs.tick < leg.at or obs.tick - leg.at > 400 then leg = nil end
  local d = c and flat(c, boss)
  if how.long and d and weak > 0 and d > M.LONG and not (leg and leg.guid == c.guid) then
    leg = { guid = c.guid, at = obs.tick }
    how.say(string.format("a long leg, %.0f yards: I stay under %.0f%% of his tank's threat", d, M.SHARE * 100))
  end
  if leg and d and (c.guid ~= leg.guid or d <= M.LONG_END) then leg = nil end
  memory.long_leg = leg
  local over = false
  -- The second trial, on the same half: nobody but the tanks at all on such a leg. With the measure
  -- alone he went 80 yards in forty-two seconds (25 Dec 16:09:36), and with the leading tank stunned
  -- by his winds he went through three damage dealers (16:21:47).
  -- But who has less than four fifths of the threat of his SECOND tank may strike: his winds take the first
  -- away for ten seconds, and he then looks at the next on his list, which is still a tank. With nobody at
  -- all, legs of 149 and 138 yards took a whole weakness each and three points and one of his health (30 Dec
  -- 02:55:09 to 02:56:36), where the legs of 31 and 88 yards in the other half's kill took 25 and more.
  how.guid = obs.guid
  local second = leg and how.stop and M.second(how, boss)
  if second and second.mine < second.tank * M.SHARE then
    if memory.leg_free ~= leg.guid then memory.leg_free = leg.guid how.say(string.format("a long leg, my threat %.0f, his second tank's %.0f: I strike", second.mine, second.tank)) end
    memory.leg_over = nil
    return false
  end
  if leg and how.stop then
    if memory.leg_over ~= true then how.say("a long leg: only his tanks strike until he is within forty yards of the next") end
    memory.leg_over = true
    if (obs.casting_spell or 0) ~= 0 then wb.cancel(obs.casting_spell) end
    if obs.attacking then wb.stop_attack() end
    return true
  end
  if opening then leg = memory.boss_woke end
  if leg and boss.target and how.tanked(boss.target) then
    local list = how.threat(boss.guid)
    local his, mine
    if list and (list.age or 0) < 3 then
      for _, e in ipairs(list) do
        if e.guid == boss.target then his = e.threat end
        if e.guid == obs.guid then mine = e.threat end
      end
    end
    if not his and not leg.blind then leg.blind = true how.say("no threat list of him: nothing is held back") end
    if his and his > 0 and mine and mine > his * M.SHARE then
      over = true
      if not memory.leg_over then how.say(string.format("my threat is %.0f%% of his tank's: I stop", mine / his * 100)) end
    end
  end
  if memory.leg_over and not over then how.say("under it again, or the leg is over: I strike") end
  memory.leg_over = over or nil
  if not over then return false end
  if (obs.casting_spell or 0) ~= 0 then wb.cancel(obs.casting_spell) end
  if obs.attacking then wb.stop_attack() end
  return true
end

function M.run(obs, foes, boss, stop, how)
  local kind = stop.ruins
  if kind == "trap" then return not how.holds and M.trap(obs, boss, how) end      -- his tank stays: he would come along
  if kind == "mana" then return M.mana(obs, boss, how, foes, stop.from and stop) end
  if kind == "eggs" then return M.eggs(obs, foes, boss, how) end
  if kind == "crystals" then return M.crystals(obs, boss, stop, how) end
  return false
end

-- Past where a march begins (`march` in data.lua)? By height: up the ramp in Blackwing Lair, and `down` into the
-- Drones' tunnel in the Temple.
function M.past(m, obs)
  if m.down then return (obs.z or m.z) < m.z - 5 end
  return (obs.z or 0) > m.z + 5
end

-- The open ground (`open` in data.lua) of this instance that counts where we stand: not that of a floor above us
-- (`low`: we stand higher than this). The ramp in Blackwing Lair lies in the same circle as the hall two floors up.
function M.open(here, obs)
  local list = {}
  for _, f in ipairs(here.open or {}) do
    if (not f.low or (obs.z or f.low) >= f.low) and (not f.high or (obs.z or f.high) <= f.high) then list[#list + 1] = f end
  end
  return list
end

-- The open ground whose place off it lies out of sight (`hidden` in data.lua), if `anchor` is that place.
-- There all but the leader stay down: "the other tanks go with the one who fetches" and "a healer keeps
-- the leader in reach" took seven tanks and seven healers up the stairs to the pack, where they were dead
-- in ten seconds, while the other 25 stood below untouched (27 Dec 22:01).
function M.hidden(here, obs, anchor)
  if not anchor or obs.map ~= here.map then return nil end
  for _, f in ipairs(M.open(here, obs)) do
    if f.hidden and (anchor.x - f.anchor.x) ^ 2 + (anchor.y - f.anchor.y) ^ 2 < 1 then return f end
  end
end
-- Of `foes` those who are in sight of that place, or at arm's length of us. Whom the map cannot tell of counts as seen.
function M.come(obs, f, foes)
  local list, a = {}, f.anchor
  for _, u in ipairs(foes) do
    local seen = true
    if u.x and rawget(wb, "sight") then seen = wb.sight(a.x, a.y, a.z, u.x, u.y, u.z or a.z) end
    if seen ~= false or (u.distance or 99) <= 8 then list[#list + 1] = u end
  end
  return list
end

M.schools = { of = OF, fits = fits, every = EVERY }      -- for raid/school.lua

return M
