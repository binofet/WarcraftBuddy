-- Who among us can hold one enemy out of a fight, and of which kind.
--
-- The mage's Polymorph was the only one used. A priest's Shackle Undead was
-- never pressed: the Alliance five at the second gong of Razorfen Downs, four
-- Tomb Reavers on the tank at once (2026-12-26 13:45:12 to 13:46:16, recording
-- dga-rfd-pk1), 10,030 damage in a minute, three of them dead after 46
-- seconds, the healer dry, and the last one killed the tank. A Shackle costs
-- the healer 75 mana and holds one for thirty seconds; what one of the four
-- did in that time cost three Flash Heals and more.
--
--   hold.kinds(obs)    -- { [creature type] = true } that somebody alive among us can hold; nil: none
--   hold.free(obs)     -- a healer: nobody in reach needs a heal
--   hold.aura(guid)    -- held by one of these now: the aura, or nil
--   hold.word(obs)     -- what we say of ourselves in "hi": 0, 1 (Polymorph), 2 (Shackle Undead), 3 (a Succubus), 4 (Banish) or 5 (both)
--
-- And a second one, held by a warlock's Succubus (memory.charmed, the last
-- word of "st"). A mage takes a humanoid too, so it is named beside the
-- sleeper, by the same count: three on us without the sleeper.
--   hold.charm(obs, foes, may) -- the leader's: who that is now, or nil
--   hold.without(foes, guid)   -- the foes but that one; all, when nobody else is left
local camp = include("camp")
local M = {}

M.SPELLS = { [5] = "Shackle Undead", [8] = "Polymorph", [9] = "Seduction" }   -- by class; the warlock's is the demon's

local POLYMORPH = { [1] = true, [7] = true, [8] = true }   -- beast, humanoid, critter
local SHACKLE = 6                                          -- undead

function M.kinds(obs)
  local list
  for _, h in pairs(memory.heard or {}) do
    if type(h) == "table" and (h.control or h.shackle) and obs.time - h.time < 15 and not h.dead then
      list = list or {}
      if h.control then for k in pairs(POLYMORPH) do list[k] = true end end
      if h.shackle then list[SHACKLE] = true end
    end
  end
  return list
end

-- The creature type a Seduction takes, by the spell's own words, and none other.
local HUMANOID = 7
-- And those a Banish takes (spells 710, 18647): demons and elementals. The warlock's own
-- spell, in the same one place as the charmed one: one warlock, one held. Nothing hurts a
-- banished one, so nobody need spare it, and nothing ends it early. (Archaedas, dga-ulda-pk4,
-- 27 Dec 2026, a wipe with him at 8%: two Vault Warders, elementals of 5,836 health, dealt
-- 5,191 of the party's damage from 02:58:55 on, he 2,370 in the whole fight. Bolvar's find.)
local BANISHED = { [3] = true, [4] = true }
local function type_of(unit) local kind = unit and wb.creature(unit.entry) return kind and kind.type end
function M.banishable(unit) return BANISHED[type_of(unit)] == true end

-- Whether a warlock of ours can: seduce one of that creature type, or banish it; no type: either.
function M.charmer(obs, kind)
  for _, h in pairs(memory.heard or {}) do
    if type(h) == "table" and obs.time - h.time < 15 and not h.dead and
       (h.charm and (kind == nil or kind == HUMANOID) or h.banish and (kind == nil or BANISHED[kind])) then return true end
  end
  return false
end
local function on(guid) return camp.aura(guid, "Seduction") or camp.aura(guid, "Banish") end

-- A harm on it that strikes on by itself would end the hold at its next blow:
-- damage over time (aura 3), a leech (53), a share of its health (89).
-- `within`: seconds; what is over by then does not count.
local LASTING = { [3] = true, [53] = true, [89] = true }
function M.bleeds(guid, within)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = not (within and type(a.remaining) == "number" and a.remaining > 0 and a.remaining <= within) and wb.spell(a.spell) or nil
    for i = 1, 3 do if f and f.auras and LASTING[f.auras[i]] then return true end end
  end
  return false
end

function M.without(foes, guid)
  if type(guid) ~= "string" then return foes end
  local list = {}
  for _, u in ipairs(foes) do if u.guid ~= guid then list[#list + 1] = u end end
  return #list > 0 and list or foes
end

-- The one named, while it is still to be held: the warlock can, it lives and is in
-- view, and no more than the eight seconds are gone without the hold.
local function still(obs)
  if type(memory.charmed) ~= "string" then return nil end
  local now
  for _, u in ipairs(obs.units) do if u.guid == memory.charmed and not u.dead and (u.health or 0) > 1 then now = u end end
  if not now then return nil end
  if type(memory.sleepless) == "table" and memory.sleepless[now.guid] and not on(now.guid) then return nil end      -- given up (uncharmed.lua)
  -- Banished it is out of it, whatever has become of the warlock.
  if not camp.aura(now.guid, "Banish") and (not M.charmer(obs, type_of(now)) or include("uncharmed").known(now.entry)) then return nil end
  local since = memory.charmed_at
  if type(since) ~= "number" or obs.tick < since or on(now.guid) then since = obs.tick end
  memory.charmed_at = since
  if obs.tick - since <= 32 then return now end
  memory.sleepless = memory.sleepless or {}
  -- Said, that the log can tell a hold refused time and again from one never asked for. (The second
  -- Vault Warder, dga-ulda-pk5, 27 Dec 2026, 05:24:33: given up without a word.)
  if not memory.sleepless[now.guid] then
    wb.log(string.format("DG given up holding %s (%s): eight seconds without the spell on it", tostring(now.name or now.entry), now.guid))
  end
  memory.sleepless[now.guid] = true
  return nil
end

-- Nobody but the charmed one among the foes (held, it is not even that).
function M.alone(foes, guid)
  if type(guid) ~= "string" or guid == "none" then return false end   -- "none": the leader's word for nobody
  for _, u in ipairs(foes) do if u.guid ~= guid then return false end end
  return true
end

-- The leader's: the charmed one is the last awake and the healer dry (`dry`). A sheep
-- would be left asleep then; a Seduction ends after 15 seconds by the spell's data and
-- it would come at us resting. So she holds it on, the fight not over, until the healer
-- has mana again or she cannot: fought then. True while we wait. (Bolvar, reading PR 1645.)
-- A banished one cannot be fought: waited for in any case, and while the healer is dry banished
-- again; but one under a sheep is fought first, meanwhile.
-- The second value: that one, when its Banish has run out and the next is not on it yet: it strikes, and is struck.
-- (Zeshil's five after Archaedas, 1 January 2027, 14:30:58 to 14:33:28: three Banishes held, the next three came to
-- nothing; the tank stood with his hands down before a free Vault Warder and died, "pressed in the fight's 10 s: nothing".)
function M.keep(obs, foes, dry, say)
  if not M.alone(foes, memory.charmed) then return false end
  if not dry then
    if not camp.aura(memory.charmed, "Banish") then return false end
    for _, u in ipairs(obs.units) do if u.guid == memory.sleeper and not u.dead and (u.health or 0) > 1 then return false end end
  end
  local u = still(obs)
  if not u then return false end
  if memory.charm_kept ~= u.guid then
    memory.charm_kept = u.guid
    say(obs, string.format("the last one is %s: %s; %s", M.banishable(u) and "banished" or "charmed", tostring(u.name or u.entry),
      dry and "held on until the healer has mana" or "fought when it is back"))
  end
  return true, M.banishable(u) and not camp.aura(u.guid, "Banish") and u or nil
end

-- Why nobody was named in a fight, in ticks of it: a Seduction was on offer; one named already; asked whom;
-- too few on us; none of them fit. (dg5a-bf-charm1, 27 Dec 2026: 31 minutes, six fights of four
-- and more, none named, and in two of them she had the mana; no log could say why.)
function M.note(obs)
  local n = memory.charm_note
  if type(n) ~= "table" or n.fight ~= memory.fighting then
    n = { fight = memory.fighting, offered = 0, asked = 0, few = 0, unfit = 0, named = 0, had = 0 }
    memory.charm_note = n
  end
  return n
end
function M.offered(obs)
  if not M.charmer(obs) then return end
  local n = M.note(obs)
  n.offered = n.offered + 1
  if memory.charm_trial and type(memory.run) == "table" then memory.run.charm_trial = tonumber(memory.run.charm_trial) or 0 end
  if type(memory.charmed) == "string" then n.had = n.had + 1 end   -- one named already: nobody asks then
end

-- A trial, by word to the leader ("charm early", "charm turns", "charm off"; off until told):
-- with the sheep asleep, a second one is named at two others on us, not three: one asleep, one
-- charmed, one struck. "turns": every other fight, the other way round in the next run, so one
-- five gives both sides. (Thrall, 27 Dec 2026; most fights have three on us, the sheep among them:
-- dg5h-bf-pk1, 14 fights, 1,298 of 1,381 times too few.) True: this fight is played so.
function M.trial(text)
  local how = string.match(text or "", "^charm (%a+)$")
  if how ~= "early" and how ~= "turns" and how ~= "off" then return false end
  memory.charm_trial = how ~= "off" and how or nil
  wb.log("DG charm: " .. (how == "off" and "a second one held at three beside the sheep, as before" or how == "early" and "a second one held at two beside the sheep" or
         "a second one held at two beside the sheep, every other fight"))
  return true
end
local function early()
  if memory.charm_trial == "early" then return true end
  local r = type(memory.run) == "table" and memory.run or {}
  return memory.charm_trial == "turns" and ((tonumber(r.pulls) or 0) + (tonumber(r.n) or 0)) % 2 == 0
end
-- A death in a fight played the new way ends the trial at once, for this five until told again (Thrall).
-- The leader's; whether one was charmed in it is not asked.
function M.death()
  if not early() then return end
  memory.charm_trial = nil
  wb.log(string.format("DG charm: a death in fight %d, played with a second one held at two: the trial is off", tonumber((memory.run or {}).pulls) or 0))
end
-- For the run's line: nothing when no fight of it was in the trial, else how many were named by it.
function M.run_word(r) return type(r.charm_trial) == "number" and " charm_trial=" .. r.charm_trial or "" end

function M.told(obs, say, healer_mana)
  local n = memory.charm_note
  memory.charm_note = nil
  if type(n) ~= "table" or n.fight ~= memory.fighting or n.offered == 0 then return end
  say(obs, string.format("charm: %d ticks on offer, one named already in %d, asked in %d, too few in %d, none fit in %d, named %d%s", n.offered, n.had, n.asked, n.few, n.unfit, n.named,
    memory.charm_trial and string.format("; trial: %s, two beside the sheep in %d, healer %.0f%%", early() and "early" or "as before", n.two or 0, (healer_mana or 0) * 100) or ""))
end

-- `may(unit)`: party.lua's word that this one may be held at all, as for the sleeper.
-- The one named is kept while it lives and is in view: held, it has no target and is
-- in no list of foes. Eight seconds without the hold: given up, as a sleeper is.
function M.charm(obs, foes, may)
  if memory.charmed ~= memory.target and memory.charmed ~= memory.sleeper then
    local now = still(obs)
    if now then
      -- Between two Banishes: one with more health has come, and so would live longest: that one now.
      if M.banishable(now) and not on(now.guid) then
        for _, u in ipairs(foes) do
          if (u.max_health or 0) > (now.max_health or 0) and u.guid ~= memory.sleeper and u.guid ~= memory.target and not u.dead and M.banishable(u) and
             may(u, wb.creature(u.entry)) then now = u memory.charmed_at = obs.tick end
        end
      end
      return now.guid
    end
  end
  if not M.charmer(obs) then return nil end
  local note = M.note(obs)
  note.asked = note.asked + 1
  local n, best = 0, nil
  for _, u in ipairs(foes) do
    if u.guid ~= memory.sleeper and not u.dead then
      n = n + 1
      local kind = wb.creature(u.entry)
      if u.guid ~= memory.target and kind and M.charmer(obs, kind.type) and may(u, kind) then
        -- A Banish before a Seduction, on the one with the most health; else a caster first.
        local bans, had = BANISHED[kind.type], best and M.banishable(best)
        if bans then
          if not had or (u.max_health or 0) > (best.max_health or 0) then best = u end
        elseif not had and not M.bleeds(u.guid) and (not best or u.power_type == 0 and (u.max_power or 0) > 0 and best.power_type ~= 0) then best = u end
      end
    end
  end
  local few = n < (memory.big and 2 or 3)
  if few and best and n == 2 and type(memory.sleeper) == "string" and M.aura(memory.sleeper) then
    note.two = (note.two or 0) + 1   -- where the trial differs, counted on both sides of it
    if early() then
      few = false
      if type(memory.run) == "table" then memory.run.charm_trial = (tonumber(memory.run.charm_trial) or 0) + 1 end
    end
  end
  if few then note.few = note.few + 1 elseif not best then note.unfit = note.unfit + 1 end
  if few or not best then return nil end
  note.named = note.named + 1
  memory.charmed_at = obs.tick
  return best.guid
end

-- The fight's list is empty, and the one asleep, if any, is gone: the charmed one is
-- the last then, and is fought as the last sleeper is (asleep.lua).
function M.hand_over(obs)
  if type(memory.charmed) ~= "string" then return end
  for _, u in ipairs(obs.units) do if u.guid == memory.sleeper and not u.dead and (u.health or 0) > 1 then return end end
  memory.sleeper, memory.charmed, memory.changed = memory.charmed, nil, true
end

-- An undead with less health than our tank falls sooner than holding it is
-- worth: the first three shackles went on Splinterbone Skeletons of 305 health
-- (dga, Razorfen Downs, 2026-12-26 13:58:16 to 13:58:57), struck dead within
-- seconds by the next blow; a Tomb Reaver has 3,831, our tank 1,845. The
-- other kinds are judged as before (swarm.lua).
function M.worth(obs, unit, kind)
  return kind.type ~= SHACKLE and not BANISHED[kind.type] or (unit.max_health or 0) >= (obs.max_health or 0)
end

-- Somebody else of theirs is in the fight: the last one is fought, not held.
function M.others(foes, guid)
  for _, u in ipairs(foes) do if u.guid ~= guid and not u.dead then return true end end
  return false
end

-- Whether a healer may hold one now: nobody it can reach is under the health at which
-- it heals, by its class file (`HEALS`; one that names none: nobody is hurt at all). That the heals had nothing to do this moment does
-- not say so: between two presses they wait too. (Ragmir, the second gong of Razorfen
-- Downs, 2026-12-26 23:13:26, recording dgh-rfd-pk1: the tank at 493 of 2,135, Inner Focus,
-- and a fifth of a second later the Shackle spent it; the heal came a second too late.)
local HEALER = { [2] = "paladin", [5] = "priest", [7] = "shaman", [11] = "druid" }
function M.free(obs)
  local ok, own = pcall(include, "classes/" .. (HEALER[obs.class] or "priest"))
  local HEALS = ok and type(own) == "table" and own.HEALS or 1
  if (obs.health or 0) < HEALS * (obs.max_health or 0) then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and not m.dead and (m.max_health or 0) > 0 and (m.health or 0) > 0 and m.health < HEALS * m.max_health and (m.distance or 99) <= 40 and
       not (rawget(wb, "sight") and wb.sight(m.guid) == false) then return false end
  end
  return true
end

function M.aura(guid)
  for _, spell in pairs(M.SPELLS) do
    local a = camp.aura(guid, spell)
    if a then return a end
  end
  return nil
end

-- A raid's healers are not asked: who holds what there is the raid's own.
function M.word(obs, raid)
  local spell = M.SPELLS[obs.class]
  if obs.class == 9 then
    local id, _, short = include("class").charmer(obs)
    if (short ~= nil) ~= (memory.charm_short == true) then   -- said when it turns
      memory.charm_short = short ~= nil or nil
      wb.log(short and "Succubus: no Seduction to offer, " .. short or "Succubus: a Seduction to offer again, or none asked of her")
    end
    local banish = camp.known("Banish") and true or false
    return raid and 0 or id and banish and 5 or banish and 4 or id and 3 or 0
  end
  if not spell or not camp.known(spell) then return 0 end
  if obs.class == 5 then return raid and 0 or 2 end
  return 1
end

return M
