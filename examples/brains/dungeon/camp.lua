-- Between fights: loot, eat and drink, mend each other, and come back from
-- the dead. Each function returns true when it used the tick.
local class = include("class")
local field = include("field")
local protect = include("keep")
-- Everything held: wb.items() has no limit; obs.items stops at 64. Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  return holdings_list
end

local M = {}
M.holdings = holdings

local function pending(obs)
  local last = obs.presses[1]
  return obs.casting_spell ~= nil or wb.channeling() ~= nil or (last and last.age < 3 and (last.stage == "sent" or last.stage == "started")) or false
end

-- The highest rank known of a spell, by name.
local names, count = {}, -1
function M.known(name)
  if wb.spell_count() ~= count then
    count, names = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do
      local have = names[s.name]
      if not s.passive and (not have or s.level > have.level or (s.level == have.level and s.id > have.id)) then
        names[s.name] = s
      end
    end
  end
  return names[name] and names[name].id
end

-- Presses a spell by name, on a guid or on nobody. A refused one rests ten seconds.
function M.press(obs, name, guid)
  local id = M.known(name)
  if not id or pending(obs) then return false end
  memory.camp_at = memory.camp_at or {}
  -- In the global cooldown of the class's last press it would be refused, and rest two seconds for it: longer
  -- than the cooldown, so the class pressed first again and the next one was refused as well. (Degvar at
  -- Archaedas, 27 Dec 2026, 05:24:17 to 05:24:32: Banish refused five times so and once stunned, both Warders
  -- given up after their eight seconds; the tank fell to one.)
  if class.too_soon(obs, id) then return false end
  local at = memory.camp_at[id]
  if at and obs.tick >= at and obs.tick - at < 8 then return false end
  local f = wb.spell(id)
  local price = f.cost + f.cost_percent * obs.base_mana / 100
  if price > 0 and (f.power_type ~= obs.power_type or price > obs.power) then return false end
  if f.cast_time > 0 and obs.moving then wb.stop() return true end
  memory.camp_at[id] = obs.tick
  if guid then wb.cast(id, guid) else wb.cast(id) end
  class.pressed_beside(obs, id)
  return true
end

function M.aura(guid, name)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.name == name then return a end
  end
end

-- Whether a body lies where fetching it would wake somebody. A creature sets on
-- one who comes near only where it can see them (AzerothCore,
-- Creature::CanStartAttack ends in IsWithinLOSInMap): who has a floor or a wall
-- between counts for nothing. (Shadowfang Keep, dg4h, 2026-12-26 08:58 to
-- 09:01: Odo the Blindwatcher on the floor above, six yards across and nine
-- higher, kept Rethilgore's body closed till the party was gone. Nozdormu's
-- finding, from the film.)
local function guarded(obs, body)
  for _, unit in ipairs(obs.units) do
    if field.real(unit) and
       (unit.x - body.x) ^ 2 + (unit.y - body.y) ^ 2 < 20 ^ 2 and math.abs(unit.z - body.z) < 10 and
       not (rawget(wb, "sight") and wb.sight(body.x, body.y, body.z, unit.x, unit.y, unit.z) == false) then return true end
  end
  return false
end

-- The items our open quests still want: { [item] = true }, or nil for none.
local function quest_wants(obs)
  local set
  for _, q in ipairs(obs.quests or {}) do
    if not q.complete and not q.failed then
      for _, o in ipairs(q.objectives or {}) do
        if o.kind == "item" and not o.done then set = set or {} set[o.id] = true end
      end
    end
  end
  return set
end
local function drops_one(entry, set)
  local facts = wb.creature and wb.creature(entry)
  for _, id in ipairs(facts and facts.quest_items or {}) do if set[id] then return true end end
  return false
end

-- With the bags all but full and a quest still wanting an item, the last two
-- places are kept for it: only the bodies of those that drop it are opened.
-- (The residents' Deadmines, 2026-12-25 night: seven with runs past Sneed's
-- Shredder lack his Sprecklesprocket; one got it at the second try, "refused
-- by the bags" at the first. With no place left at all we open nothing.)
local KEPT = 2
-- A boss of the run (M.stops, set by party.lua): the places kept for a quest
-- are not kept from it. (Gelihast, dg4h, 2026-12-26 06:54:04: one and two
-- places left, a quest open, and nobody opened him.)
function M.boss(unit)
  for _, stop in ipairs(M.stops or {}) do
    if stop.boss and stop.boss == unit.entry then return true end
  end
  return false
end

-- Near enough to go and open it: thirty yards; a boss of the run as far as we
-- see it, until we have tried once. (Archmage Arugal, dg4h, 2026-12-26
-- 13:13:27: he teleports between places up to 34 yards apart in his room, and
-- his body lay at another than the one we fought at.)
local function in_reach(unit)
  return unit.distance < 30 or M.boss(unit) and not (memory.looted and memory.looted[unit.guid])
end

-- In combat by the server's mark alone, nobody in view fighting: no reason to leave a body closed. The server opens
-- one in combat too (AzerothCore, WorldSession::HandleLootOpcode and Player::SendLoot ask only whether we are
-- alive, stunned, charmed, fleeing or falling). (Rattlegore, 28 December 2026, 07:18:28: Malsyn eight yards off with
-- two places free, held in combat by a Rat far out of view: "left closed: in a fight". The four others had opened it and
-- found nothing left for them; the Viewing Room Key was never had.)
local function fighting(obs)
  if not obs.in_combat then return false end
  local ours = field.ours(obs)
  for _, u in ipairs(obs.units or {}) do
    if not u.dead and (u.health or 0) > 0 and field.in_fight(u) and
       (u.hostile or not u.is_player and not ours[u.guid] and u.target and ours[u.target]) then return true end
  end
  return false
end

-- A boss's body, left a moment ago because no way led to it from where we stood: no longer so once we are nearer by
-- the reach of the hand (LOOT_AT) or have it in reach. (Hazzas, the Sunken Temple, 1 January 2027: Ragdan, the only one
-- who could open him, thrown onto a ledge, "no way to it" for six seconds at 16:32:11; down at 16:32:24 and within a yard
-- of the body at 16:32:30, and walked past it, for a body tried is left for a minute. It stayed closed.)
local LOOT_AT = 4     -- yards
local function left(obs, unit)
  local at = memory.looted and memory.looted[unit.guid]
  if not (at and obs.tick >= at and obs.tick - at < 240) then return false end
  local from = type(memory.loot_far) == "table" and memory.loot_far[unit.guid]
  return not (type(from) == "number" and (unit.distance <= LOOT_AT or unit.distance < from - LOOT_AT))
end

function M.loot(obs)
  if obs.free_slots == 0 or fighting(obs) then return false end
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then return true end
  memory.looted = memory.looted or {}
  local wants = obs.free_slots <= KEPT and quest_wants(obs) or nil
  for _, unit in ipairs(obs.units) do
    if unit.lootable and unit.dead and in_reach(unit) and not left(obs, unit) and
       (not wants or M.boss(unit) or drops_one(unit.entry, wants)) and not guarded(obs, unit) then
      if unit.distance > LOOT_AT then
        -- Six seconds without a step towards it: no way there, left (a healer
        -- stood a minute over one, the way being worked out again each tick).
        local try = memory.loot_try
        if not try or try.guid ~= unit.guid or obs.moving or obs.tick < try.since or obs.tick - try.seen > 8 then
          -- On a walk begun for something else: that ends first, or it takes us
          -- past the body and away. (Archaedas, dgh, 2026-12-26 22:07:32 to
          -- 22:07:46: two of ours seven yards from him, on their way out, and
          -- sixty yards on "on the way to it".)
          local to_it = type(try) == "table" and try.guid == unit.guid and try.to_it == true
          if obs.moving and not to_it then wb.stop() end
          try = { guid = unit.guid, since = obs.tick, to_it = to_it }
          memory.loot_try = try
        end
        try.seen = obs.tick
        if not obs.moving then
          -- One refusal is not yet no way, for a boss: asked again until the
          -- six seconds are over, and the reason kept for the log
          -- (boss_body.lua). (The Stockade, 2026-12-26 18:58 to 19:14: four
          -- of the newcomers, up to 12 yards from Targorr's body and places
          -- free, left it "tried once" and came out without his head.)
          local ok, why
          local no = try.no
          if obs.tick - try.since <= 24 then
            ok, why = wb.approach(unit.guid, 2)
            try.to_it = ok and true or false
            try.no = not ok and tostring(why or "refused") or nil
          end
          if not ok and (obs.tick - try.since > 24 or not M.boss(unit)) then
            memory.looted[unit.guid] = obs.tick
            if M.boss(unit) then
              if type(memory.loot_no) ~= "table" then memory.loot_no = {} end
              memory.loot_no[unit.guid] = no or "no step in six seconds"
              if type(memory.loot_far) ~= "table" then memory.loot_far = {} end
              memory.loot_far[unit.guid] = unit.distance
            end
          end
        end
      elseif obs.moving then
        wb.stop()
      else
        memory.looted[unit.guid] = obs.tick
        if type(memory.loot_opened) ~= "table" then memory.loot_opened = {} end
        memory.loot_opened[unit.guid] = obs.tick
        if type(memory.loot_far) == "table" then memory.loot_far[unit.guid] = nil end      -- opened: once a minute, as ever
        wb.loot(unit.guid)
      end
      return true
    end
  end
  return false
end

-- Why M.loot leaves this body closed just now; nil when it would open it.
function M.closed(obs, unit)
  if obs.free_slots == 0 then return "no free place in the bags" end
  if fighting(obs) then return "in a fight" end
  local wants = obs.free_slots <= KEPT and quest_wants(obs) or nil
  if wants and not M.boss(unit) and not drops_one(unit.entry, wants) then return string.format("%d places left, kept for a quest", obs.free_slots) end
  if not in_reach(unit) then return string.format("%.0f yards off", unit.distance) end
  if guarded(obs, unit) then return "somebody living within twenty yards of it" end
  if left(obs, unit) then return "tried a moment ago" end
end

-- What a consumable restores, by the auras of its use: 84 health, 85 mana.
local function restores(item, aura)
  local info = item.use_spell and wb.item(item.entry)
  if not info or info.class ~= 0 or info.subclass ~= 5 then return false end
  local f = wb.spell(item.use_spell)
  return f ~= nil and (f.auras[1] == aura or f.auras[2] == aura)
end

-- What it gives in five seconds: the most of its spell's values (Drink 1133 gives 249, 1135 332, 1137 489; Spell.dbc).
local function strength(item)
  local f, most = wb.spell(item.use_spell), 0
  for i = 1, 3 do most = math.max(most, f and f.points and tonumber(f.points[i]) or 0) end
  return most
end
-- How many we hold, and the one that gives most. (Until 30 December 2026 it was the last one in the bags, whatever it
-- gave. A rest can be short: on Zul'Farrak's stair fifteen seconds between two waves.)
local function stock(obs, aura)
  local n, one, most = 0, nil, nil
  for _, item in ipairs(holdings(obs)) do
    if (item.required_level or 0) <= obs.level and restores(item, aura) then
      local gives = strength(item)
      n = n + item.count
      if not one or gives >= most then one, most = item, gives end
    end
  end
  return n, one
end

function M.drink(item) return restores(item, 85) end   -- it restores mana, sitting
function M.food(item) return restores(item, 84) end

-- Water from the party's mage, by trade (Joel: "Mages should make water for
-- themselves and other casters in their party"). A mage cannot see the
-- others' bags, so the one without water asks; the mage agrees to a party
-- member, puts two stacks of conjured water they can drink and accepts; the
-- one asked puts nothing and accepts only once the mage has. Never in a fight.
local MAGE = 8

-- What each rank of Conjure Water makes, and from what level it is drunk. The
-- trade puts water by item id: the harness finds a stack among everything
-- held, whatever we are shown.
local CONJURE = { [5504] = { 5350, 1 }, [5505] = { 2288, 5 }, [5506] = { 2136, 15 }, [6127] = { 3772, 25 },
                  [10138] = { 8077, 35 }, [10139] = { 8078, 45 }, [10140] = { 8079, 55 }, [37420] = { 30703, 65 }, [27090] = { 22018, 65 } }
local function water_for(level)
  local best, from, rank = nil, -1, -1
  for _, s in ipairs(wb.spellbook() or {}) do
    local c = CONJURE[s.id]
    -- Two are drunk from 65 (37420, learned at 65, and 27090, at 70): the higher rank, which is the one we press.
    if c and c[2] <= level and (c[2] > from or c[2] == from and (s.level or 0) > rank) then best, from, rank = c[1], c[2], s.level or 0 end
  end
  return best
end

-- How much we hold of the water we drink ourselves, the best we make.
local function own_water(obs)
  local id, n = water_for(obs.level), 0
  for _, item in ipairs(holdings(obs)) do if id and not item.worn and item.entry == id then n = n + item.count end end
  return n
end

local function party_member(obs, guid)
  for _, m in ipairs(obs.party) do if m.guid == guid then return m end end
end
local function mage_near(obs)
  for _, m in ipairs(obs.party) do
    local unit = m.unit and obs.units[m.unit]
    if unit and unit.class == MAGE and m.online ~= false and not m.dead and m.in_view then return m end
  end
end

-- A trade under way, answered every tick. True when it used the tick.
function M.hand(obs)
  if not wb.trade then return false end
  local t = wb.trade()
  if not t then
    local whole = memory.hand and wb.trade_last and wb.trade_last() == "complete"
    if memory.hand and memory.hand.potions then   -- mana potions to the healer (share.lua): no water in it
      include("share").over(whole)
      memory.hand = nil
      return false
    end
    if whole then
      local f = memory.funding
      if type(f) == "table" and f.gold and memory.hand.with == f.guid then
        wb.log(string.format("gold: %d c to %s", f.amount or 0, f.name or "?"))
        memory.funding = nil
      elseif memory.hand.put == 0 then memory.water_got = obs.tick end
    elseif memory.hand and not memory.hand.asked and memory.hand.they then
      -- The mage put water and accepted, and none came: the server found no
      -- room for it. Not asked again until we have more free slots than now,
      -- or ten minutes (water.lua's rule, the caster lead's; dg4h before the
      -- Wailing Caverns 2026-12-25 00:09-00:14: the priest, one or two slots
      -- free, asked the mage seven times, each "trade ended: status 12,
      -- inventory result 4", every second one open forty seconds).
      memory.water_full = { free = obs.free_slots or 0, at = obs.tick }
      wb.log(string.format("water: the trade ended after the mage accepted: no room for water, %d free slots; not asked again until there is more room, or ten minutes",
                           obs.free_slots or 0))
    end
    memory.hand = nil
    return false
  end
  local h = memory.hand
  if not h or h.with ~= t.with then
    h = { with = t.with, since = obs.tick, asked = t.stage == "asked", put = 0 }
    memory.hand = h
  end
  local m = party_member(obs, t.with)
  -- In a fight, from a stranger, or open too long: no.
  local no = (obs.in_combat and "in a fight") or ((obs.dead or obs.ghost) and "dead") or (not m and "not of the party " .. tostring(t.with)) or
             ((obs.tick - h.since > 160 or obs.tick < h.since) and "open too long")
  if no then
    wb.log("water: trade " .. t.stage .. " cancelled: " .. no)
    wb.trade_cancel()
    memory.hand = nil
    return false
  end
  if obs.moving then wb.stop() end
  if t.stage == "asked" then
    wb.trade_agree()
    return true
  end
  if t.stage ~= "open" then return true end
  -- Gold for a healer short of it (the party's funding, party.lua): put once, then accept.
  local f = memory.funding
  if type(f) == "table" and f.guid == t.with and type(f.amount) == "number" then
    if not f.gold then
      if wb.trade_gold and wb.trade_gold(f.amount) ~= false then f.gold = true end
      return true
    end
    if not t.we_accepted and obs.tick - h.since > 4 and obs.tick - (h.accepted or -99) >= 8 then h.accepted = obs.tick wb.trade_accept() end
    return true
  end
  if include("share").put(obs, t, h) then return true end
  if h.asked and obs.class == MAGE then
    -- Two stacks of the best water they can drink, by item id.
    local id = water_for(m.level and m.level > 0 and m.level or obs.level)
    -- Never the last stack of what we drink ourselves: the next is made first. (Garsyn, the gate of Stratholme,
    -- 27 Dec 2026, 06:32:37: twenty held, all twenty given; two seconds later "not going in dry: garsyn", and
    -- the five went home. Uther's find.)
    if id and id == water_for(obs.level) and not h.most then
      h.most = math.max(math.ceil(own_water(obs) / 20) - 1, 0)      -- twenty to a stack (item_template)
    end
    if id and h.put < math.min(h.most or 2, 2) and not h.out then
      if wb.trade_put(id) then h.put = h.put + 1 else h.out = true end
      return true
    end
    if h.put == 0 then
      wb.log(string.format("water: none for %s (level %s) yet", m.name or "?", tostring(m.level)))
      memory.water_wanted = obs.tick   -- none to give: no, and make some
      wb.trade_cancel()
      memory.hand = nil
      return false
    end
    if not t.we_accepted and obs.tick - h.since > 4 and obs.tick - (h.accepted or -99) >= 8 then h.accepted = obs.tick wb.trade_accept() end
    if h.put > 0 and not h.said then h.said = true wb.log(string.format("water: %d stacks to %s", h.put, m.name or "?")) end
    return true
  end
  -- Mana potions or a Healthstone handed to us are no water (share.lua): we may ask for that all the same.
  for _, i in ipairs(type(t.their_items) == "table" and t.their_items or {}) do
    for _, d in ipairs(M.MANA_POTIONS) do if d[2] == i.entry then h.potions = true end end
    local d = wb.item and wb.item(i.entry)
    if type(d) == "table" and string.find(d.name or "", "Healthstone", 1, true) then h.potions = true end
  end
  -- Ours to take: we put nothing, and accept once they have.
  if include("share").make_room(obs, t, h) then return true end
  if t.they_accepted then h.they = true end
  if t.they_accepted and not t.we_accepted and obs.tick - (h.accepted or -99) >= 8 then h.accepted = obs.tick wb.trade_accept() end
  return true
end

-- Out of water: ask the mage of the party (walking up to them first). A mage
-- keeps three stacks of conjured water.
local function restock(obs)
  if not wb.trade_ask or obs.in_combat or obs.power_type ~= 0 or obs.max_power == 0 then return false end
  if obs.class == MAGE then
    -- Two stacks to give and one to keep, of the best alone: older water is no gift for one of our level, and a mage
    -- with sixty of it would make no more. (Until 27 Dec 2026 at most three casts between two gifts, from when we were
    -- not shown all we held: what was drunk since counted as still there, and Garsyn stood at rest, full of
    -- mana, with one stack.)
    if obs.free_slots > 2 and own_water(obs) < 60 and M.press(obs, "Conjure Water") then return true end
    return false
  end
  -- Below a run's worth, not only when dry: a mage beside us gives before
  -- the run (Thrall, 2026-12-24 11:50: Ragtok held some 270 conjured water,
  -- Ragmir 40, and the leader set off on a supply trip).
  if stock(obs, 85) >= (M.run_drinks or 40) then memory.water_tries = nil return false end
  -- No room for what the mage would give: not asked (dga Kharanos
  -- 2026-12-24 12:10-12:16: Degmir, 0 free slots, asked Degzan a dozen
  -- times; each pair of stacks could not land).
  if type(obs.free_slots) == "number" and obs.free_slots < 1 then return false end
  -- Water came by trade lately: it may lie past what we are shown. Not again for ten minutes.
  if memory.water_got and obs.tick >= memory.water_got and obs.tick - memory.water_got < 2400 then return false end
  local full = memory.water_full
  if type(full) == "table" and type(full.free) == "number" and type(full.at) == "number" and (obs.free_slots or 0) <= full.free and
     obs.tick >= full.at and obs.tick - full.at < 2400 then return false end
  local mage = mage_near(obs)
  if not mage then return false end
  local tries = memory.water_tries or { n = 0, at = -999 }
  memory.water_tries = tries
  if obs.tick < tries.at then tries.at = -999 end
  if tries.n >= 6 and obs.tick - tries.at < 1200 then return false end   -- five minutes off after six asks
  if tries.n >= 6 then tries.n = 0 end
  if (mage.distance or 99) > 30 then return false end
  if mage.distance > 8 then
    if not obs.moving then wb.approach(mage.guid, 4) end
    return true
  end
  if obs.tick - tries.at < 60 then return false end
  tries.n, tries.at = tries.n + 1, obs.tick
  if obs.moving then wb.stop() end
  wb.trade_ask(mage.guid)
  wb.log("water: asking " .. (mage.name or "the mage"))
  return true
end

-- Sits down to food or water when low; stays down until full or disturbed.
-- `full`: a hard fight is next, so top up what is only a little down.
function M.consume(obs, full)
  if obs.in_combat then return false end
  if include("afterburn").step(obs, M) then return true end   -- one of ours still dying of the fight: before we drink
  if rawget(class, "tend") and class.tend(obs) then return true end   -- a wound that only full health ends: closed before we drink
  local mana = obs.power_type == 0 and obs.power / math.max(obs.max_power, 1) or 1
  local hp = obs.health / math.max(obs.max_health, 1)
  if M.aura(obs.guid, "Drink") and mana < 0.98 then return true end
  if M.aura(obs.guid, "Food") and hp < 0.98 then return true end
  if memory.ate and obs.tick >= memory.ate and obs.tick - memory.ate < 16 then return false end
  local _, item
  if mana < (full and 0.92 or 0.72) then _, item = stock(obs, 85) end
  if not item and hp < (full and 0.9 or 0.6) then _, item = stock(obs, 84) end
  if not item then return restock(obs) end
  if obs.moving then wb.stop() return true end
  memory.ate = obs.tick
  wb.use_item(item.guid)
  return true
end

-- Buffs on the others, topping up the wounded, water for ourselves.
-- `full`: up to the mark the leader waits for before a boss or a big pull (M.FULL). `quiet`: nobody fights us, whatever the mark
-- of combat says; the wounded are mended then too, and nothing else is done. (Paxdan's five, Scholomance, 29 Dec 2026, 11:26:54
-- to 11:39:18: a fight over, all but the rogue still held in combat by nobody in view. The tank at 3,689 of 4,331, 85.2%: over
-- the 85 mended to here, under the 90 waited for there, and in combat nothing was mended at all. The healer four yards off with
-- full mana; one heal sent by hand, and they pulled within fifteen seconds.)
M.FULL = 0.9
local GROUP = { ["Power Word: Fortitude"] = "Prayer of Fortitude", ["Arcane Intellect"] = "Arcane Brilliance", ["Mark of the Wild"] = "Gift of the Wild" }
local GIFTS = { [5] = "Power Word: Fortitude", [8] = "Arcane Intellect", [11] = "Mark of the Wild" }
function M.care(obs, role, full, quiet)
  if obs.in_combat and not quiet then return false end
  if role == "healer" and obs.power > obs.max_power * 0.25 then
    local worst, least = nil, full and M.FULL or 0.85
    if obs.health / obs.max_health < least then worst, least = obs, obs.health / obs.max_health end
    for _, m in ipairs(obs.party) do
      if m.in_view and not m.dead and m.max_health > 0 and m.distance < 35 and m.health / m.max_health < least then
        worst, least = m, m.health / m.max_health
      end
    end
    if worst then
      -- Greater Heal costs what Heal does (32% of base mana, the same cast time) for 1,966 against 712 (spell data, last ranks).
      for _, name in ipairs({ "Greater Heal", "Heal", "Lesser Heal", "Holy Light", "Healing Touch" }) do
        if M.press(obs, name, worst.guid) then return true end
      end
    elseif M.beside and M.beside(obs, least) then return true   -- then those of the place who fight beside us (party.lua)
    end
  end
  if obs.in_combat then return false end
  local gift = GIFTS[obs.class]
  if gift and M.known(gift) then
    memory.given = memory.given or {}
    for _, m in ipairs(obs.party) do
      local at = memory.given[m.guid]
      if m.in_view and not m.dead and m.distance < 28 and not (at and obs.tick >= at and obs.tick - at < 240) and
         not (gift == "Arcane Intellect" and m.power_type ~= 0) and not M.aura(m.guid, gift) and not M.aura(m.guid, GROUP[gift]) and
         M.press(obs, gift, m.guid) then
        memory.given[m.guid] = obs.tick
        return true
      end
    end
  end
  if M.known("Conjure Water") and obs.free_slots > 0 and stock(obs, 85) < 10 and M.press(obs, "Conjure Water") then return true end
  return false
end

-- A tank wears a shield when it has one, with a one-hander beside it.
function M.shield(obs)
  if M.keep_all then return false end
  if obs.in_combat then return false end
  local sword, shield
  for _, item in ipairs(holdings(obs)) do
    if item.inventory_type == 14 and (not shield or item.worn) then shield = item
    elseif (item.inventory_type == 13 or item.inventory_type == 21) and (item.required_level or 0) <= obs.level then
      -- The one worn already will do; which of two is better is for M.dress.
      if not sword or item.worn then sword = item end
    end
  end
  if not sword or not shield or (sword.worn and shield.worn) then return false end
  if memory.armed and obs.tick >= memory.armed and obs.tick - memory.armed < 12 then return true end
  memory.armed = obs.tick
  if not sword.worn then wb.equip(sword.guid, 15) else wb.equip(shield.guid, 16) end
  return true
end

-- Wears what is clearly better than what is on: a higher item level, and for
-- armor no lighter kind; a weapon by its damage. One piece a call. A tank
-- with a shield looks at one-handers only. A refused piece rests ten minutes.
local WORN = { [1] = { 0 }, [2] = { 1 }, [3] = { 2 }, [5] = { 4 }, [20] = { 4 }, [6] = { 5 }, [7] = { 6 }, [8] = { 7 },
  [9] = { 8 }, [10] = { 9 }, [16] = { 14 }, [11] = { 10, 11 }, [12] = { 12, 13 }, [13] = { 15 }, [21] = { 15 },
  [17] = { 15 }, [14] = { 16 }, [23] = { 16 }, [15] = { 17 }, [26] = { 17 } }
function M.dress(obs)
  if M.keep_all then return false end
  -- Undressed on purpose, or dressing by its own list (enemy_ground.lua).
  local bare = memory.enemy_ground
  if type(bare) == "table" and bare.stage ~= "dressed" then return false end
  if obs.in_combat or obs.tick % 8 ~= 0 then return false end
  local on = {}
  for _, item in ipairs(holdings(obs)) do if item.worn then on[item.slot] = item end end
  local two_hander = on[15] and on[15].inventory_type == 17
  memory.dressed = memory.dressed or {}
  for _, item in ipairs(holdings(obs)) do
    local slots = not item.worn and not (protect.prize and protect.prize(item)) and WORN[item.inventory_type or 0]
    local at = memory.dressed[item.guid]
    local new = slots and (item.required_level or 0) <= obs.level and not (at and obs.tick >= at and obs.tick - at < 2400) and
                wb.item(item.entry)
    if new and new.item_level and not (item.inventory_type == 17 and on[16]) and not (slots[1] == 16 and two_hander) then
      for _, slot in ipairs(slots) do
        local old = on[slot] and wb.item(on[slot].entry)
        local better = not on[slot]
        if old and old.item_level then
          if new.class == 2 then better = new.dps > old.dps * 1.03
          else better = new.item_level > old.item_level and new.armor >= old.armor * 0.8 end
        end
        if better then
          memory.dressed[item.guid] = obs.tick
          wb.equip(item.guid, slot)
          return true
        end
      end
    end
  end
  return false
end

-- Room in the bags: puts on a bag that lies among the others, and throws away
-- the clothes and weapon a character starts life with once something better is
-- worn. Nothing else is ever thrown away; the rest is for a vendor.
function M.room(obs)
  if M.keep_all then return false end
  if obs.in_combat or obs.tick % 8 ~= 3 then return false end
  -- The room in a quiver is no room: with one on, only the backpack counts.
  local free, packed, quiver = obs.free_slots, 0, false
  for _, item in ipairs(holdings(obs)) do
    if item.bag == 255 and item.slot >= 23 and item.slot <= 38 then packed = packed + 1 end
    if item.inventory_type == 18 and item.bag == 255 and item.slot < 23 then
      local info = wb.item(item.entry)
      if info and info.class == 11 then quiver = true end
    end
  end
  if quiver then free = math.min(free, 16 - packed) end
  -- A bag goes on only where a bag slot is empty: with all four taken the
  -- server refuses it, and we asked again every minute for an hour (dgh in
  -- Shadowfang Keep, 2026-12-23 12:36-13:40: four spare bags, four Small Silk
  -- Packs on, refused with code 20, each refusal a reason to stand).
  local bags = 0
  for _, item in ipairs(holdings(obs)) do
    if item.bag == 255 and item.slot >= 19 and item.slot <= 22 then bags = bags + 1 end
  end
  memory.dressed = memory.dressed or {}
  -- All four taken and a bigger one carried: in the place of the smallest
  -- (bags.lua). Refused, as by a client that knows no such place: not again
  -- for an hour.
  local bigger, off = include("bags").swap(holdings(obs))
  if bigger then
    if type(memory.rebagged) ~= "table" then memory.rebagged = {} end
    local at = memory.rebagged[bigger.guid]
    if not (type(at) == "number" and obs.tick >= at and obs.tick - at < 14400) then
      memory.rebagged[bigger.guid] = obs.tick
      wb.log(string.format("a bigger bag: %s in the place of %s", bigger.name or bigger.entry, off.name or off.entry))
      wb.equip(bigger.guid, off.slot)
      return true
    end
  end
  for _, item in ipairs(holdings(obs)) do
    local at = memory.dressed[item.guid]
    if not item.worn and not (at and obs.tick >= at and obs.tick - at < 240) then
      local kind = item.inventory_type or 0
      if kind == 18 and bags < 4 and not (item.bag == 255 and item.slot < 23) then
        memory.dressed[item.guid] = obs.tick
        wb.equip(item.guid)
        return true
      end
      if wb.destroy and free < 4 and kind > 0 and kind ~= 18 and (item.required_level or 0) <= 1 and
         (item.quality or 9) <= 1 and (item.sell_price or 999) > 0 and (item.sell_price or 999) <= 10 and not item.use_spell and item.count == 1 then
        memory.dressed[item.guid] = obs.tick
        wb.destroy(item.guid)
        return true
      end
    end
  end
  return false
end

-- What goes to the vendor: weapons and armor we could wear and do not (what
-- is better was put on already), grey things, cloth and stones, recipes.
-- Of food only what lies two ranks below our best, and scrolls (surplus.lua). Never water, a bag we could use, ammunition, quest things or what we cannot wear yet.
local SELLS = { [2] = true, [4] = true, [7] = true, [9] = true, [15] = true }
-- M.keep_all (party.lua sets it for the raid's fives): nothing carried is
-- sold, thrown away or put on by item level alone. A raider's bags hold what
-- is worn against one boss, books and tokens (Uther's forty, 2026-12-25: a
-- tank's spare shield and fire set would have gone to the first smith).
-- M.tank (party.lua sets it for the leader): its best arms stay (arms.lua).
local function for_sale(obs)
  local out = {}
  local stays = M.tank and include("arms").kept(holdings(obs), obs.level) or {}
  for _, item in ipairs(holdings(obs)) do
    if not item.worn and not (protect.prize and protect.prize(item)) and not stays[item.guid] and (item.sell_price or 0) > 0 and (item.required_level or 0) <= obs.level and item.inventory_type ~= 18 then
      local info = wb.item(item.entry)
      -- A mount stays till it is learned (class 15, kind 5). Ragmir's was bought in Sen'jin Village and sold back in the
      -- same second, three times over, for a place in the bags (1 January 2027, 13:15:20 to 13:15:42).
      if info and SELLS[info.class] and not (info.class == 15 and info.subclass == 5) then out[#out + 1] = item end
    end
  end
  if not M.keep_all then   -- scrolls, and food two ranks below our best (surplus.lua)
    for _, item in ipairs(include("surplus").list(holdings(obs), obs, function(i) return M.food(i) and not M.drink(i) end)) do out[#out + 1] = item end
  end
  return out
end

-- Undressed soon (party.lua sets M.bare_soon on the march to a door behind the
-- other side's guards): each worn piece that wears out needs a slot, and one
-- left on loses a tenth a death. (Ragmir and Ragsyn, Grom'gol, 2026-12-27
-- 07:16: no slot free, nine and four stacks of juice; five pieces stayed on.)
local function slots_short(obs)
  if not M.bare_soon or type(obs.free_slots) ~= "number" then return false end
  local n = 0
  for _, item in ipairs(holdings(obs)) do if item.worn and (item.max_durability or 0) > 0 then n = n + 1 end end
  return obs.free_slots < n
end

-- What else may go while M.places (below) are not free: surplus.lua, room.
local function for_room(obs)
  if M.keep_all or not M.places or type(obs.free_slots) ~= "number" or obs.free_slots >= M.places then return {} end
  return include("surplus").room(holdings(obs), obs, M.run_drinks or 40, M.drink, protect.prize, M.gems_stay)
end

local function goods(obs)
  if M.keep_all then return nil end
  local first = for_sale(obs)[1] or include("bags").spare(holdings(obs)) or for_room(obs)[1]   -- (spare: a bag we have no place for)
  if first or not slots_short(obs) then return first end
  return include("surplus").drinks(holdings(obs), M.run_drinks or 40, M.drink)[1]
end

-- What we fight in, for a smith: the pieces worn, and of a tank's kept arms (arms.lua) those
-- that lie in the bags less than whole. (Guxdan, 2026-12-26 22:44: sword and shield at 0 in the
-- bags, a whole two-hander on for them: "nothing worn is broken", and twice past a smith.)
-- Asked for only where such a piece is.
local function stays_worn(obs)
  local kept
  return function(item)
    if item.worn then return true end
    if not M.tank or (item.max_durability or 0) <= 0 or (item.durability or item.max_durability) >= item.max_durability then return false end
    kept = kept or include("arms").kept(holdings(obs), obs.level)
    return kept[item.guid] == true
  end
end

-- Too few places to begin a run with, and a smith who can mend that. M.places (party.lua,
-- outside the door): as many as the dungeon has bosses; else four. Only where what he buys
-- brings us to it, or to the four (dga 2026-12-25 02:21:53: Degzan at three free four
-- minutes after a full round, the rest water and food we keep; a town was asked for
-- again). A raid's five sells nothing: no round for it.
local function room_short(obs)
  local free = obs.free_slots
  if M.keep_all or type(free) ~= "number" or free >= (M.places or 4) then return false end
  local sell = #for_sale(obs) + #for_room(obs)
  return sell > 0 and (free + sell >= (M.places or 4) or free < 4 and free + sell >= 4)
end

local function wear(obs)
  local have, full = 0, 0
  local ours = stays_worn(obs)
  for _, item in ipairs(holdings(obs)) do
    if ours(item) and (item.max_durability or 0) > 0 then
      have, full = have + item.durability, full + item.max_durability
    end
  end
  return full > 0 and have / full or 1
end
M.wear = wear      -- what is left of what we wear, 0 .. 1

-- Whether a visit to a smith is due: worn gear, or bags nearly full.
function M.needs(obs)
  if slots_short(obs) and goods(obs) ~= nil then return true end
  local at = memory.traded
  if at and obs.tick >= at and obs.tick - at < 2400 then return false end
  if wear(obs) < 0.7 then return true end
  -- One at nothing gives nothing, however whole the rest.
  local ours = stays_worn(obs)
  for _, item in ipairs(holdings(obs)) do
    if not item.worn and (item.max_durability or 0) > 0 and (item.durability or 1) <= 0 and ours(item) then return true end
  end
  -- Bags: under eight free, and a smith could make room: as many stacks he
  -- buys as we lack to eight, three at most (one, with a slot or none left). One stack to sell among bags
  -- of water we keep is no errand (dgh 2026-12-25 03:16:00: the mage at
  -- three free with 96 conjured waters, mended forty minutes before, and a
  -- town was asked for at the dungeon's door).
  if M.places and room_short(obs) then return true end   -- before a run: a place for each boss
  if type(obs.free_slots) ~= "number" or obs.free_slots >= 8 then return false end
  if M.keep_all then return false end   -- nothing to sell: no errand for room
  local sell = #for_sale(obs)
  -- With one slot or none any stack sold is room for loot.
  return sell >= (obs.free_slots < 2 and 1 or math.min(3, 8 - obs.free_slots))
end

-- With a smith at hand who also buys: sell, then mend. True while at it.
local SMITH = 4096
function M.trade(obs)
  if obs.in_combat then return false end
  -- No visit due, but gear under 95% and no trade in the last ten minutes:
  -- a smith within 30 yards, where we stand anyway, mends it. A visit is
  -- only made under 70%, and one not used leaves the tank going in worn
  -- (dgh Orgrimmar 2026-12-24 17:36-17:39: Ragdan at 80% with 18 gold, by
  -- the smith four times, "done trading", never mended; Thrall).
  local due = M.needs(obs) or memory.trading
  if not due then
    local at = memory.traded
    if (at and obs.tick >= at and obs.tick - at < 2400) or wear(obs) >= 0.95 then return false end
  end
  if not memory.smiths or obs.tick % 40 == 0 or memory.smiths.map ~= obs.map then
    memory.smiths = { map = obs.map }
    for _, p in ipairs(wb.services and wb.services(SMITH, 0, 6) or {}) do memory.smiths[p.entry] = true end
  end
  -- One we did not reach is set aside ten minutes (dg4h above the Wailing
  -- Caverns 2026-12-25 00:00-00:07: four members with full bags walking to
  -- Kalldan Felmoon, 53 yards off and 16 above on the hill, asked every
  -- tick, never moving, "sold 0, not mended" every two minutes and begun
  -- again; the leader waiting on them, the party standing).
  local aside = type(memory.trade_aside) == "table" and memory.trade_aside or {}
  memory.trade_aside = aside
  local function set_aside(unit)
    local at = aside[unit.guid]
    return type(at) == "number" and obs.tick >= at and obs.tick - at < 2400
  end
  local smith
  for _, unit in ipairs(obs.units) do
    if memory.smiths[unit.entry] and not unit.hostile and not unit.dead and unit.distance < 30 and not set_aside(unit) and
       (not smith or unit.distance < smith.distance) then smith = unit end
  end
  -- Bags full and no smith in reach: what is sold goes to any vendor in
  -- sight, whatever the phase; nothing mended there (Thrall, 2026-12-24
  -- 12:20: Degmir, 73 items and no free slot, a goods vendor 7 yards off).
  -- Up to 60 yards (Thrall, 12:30: Kharanos's nearest vendors stood 33-44
  -- yards from where the party waited, just outside 30).
  if not due and not smith then return false end
  local sell_only = false
  if not smith and type(obs.free_slots) == "number" and obs.free_slots < 2 and goods(obs) ~= nil then
    for _, unit in ipairs(obs.units) do
      local f = tonumber(unit.npc_flags) or 0
      if not unit.hostile and not unit.dead and not unit.is_player and unit.distance < 60 and math.floor(f / 128) % 2 == 1 and
         not set_aside(unit) and (not smith or unit.distance < smith.distance) then smith, sell_only = unit, true end
    end
  end
  if not smith then memory.trading = nil return false end
  local t = memory.trading or { tick = obs.tick }
  memory.trading = t
  local function done()
    -- Only sold: the smith is still wanted for mending, not held off ten minutes.
    memory.trading, memory.traded = nil, (not sell_only) and obs.tick or memory.traded
    wb.log(string.format("DG traded: sold %d, %s, %d free, %dc", math.max((t.sold or 1) - 1, 0),
      t.mended and "mended" or "not mended", obs.free_slots, obs.money or 0))
  end
  -- Only the ticks we were at it count, not a fight that came between. (Degmir and
  -- Degzan at Jazzrik in the Badlands, 2026-12-27: Anathemus fought from about 03:21:25,
  -- and the first look after it, 03:22:21, set the smith aside: she left with no free slot.)
  t.looks = (type(t.looks) == "number" and t.looks or 0) + 1
  if t.looks > 480 or obs.tick < t.tick then done() return false end
  if smith.distance > 4 then
    -- Forty seconds and no nearer it than when we set out, standing: no way
    -- there that we know. Set aside, and the tick is not held.
    if t.guid ~= smith.guid or type(t.best) ~= "number" or type(t.since) ~= "number" or t.since > t.looks then t.guid, t.best, t.since = smith.guid, smith.distance, t.looks end
    if smith.distance < t.best - 2 then t.best, t.since = smith.distance, t.looks end
    if t.looks - t.since > 160 and not obs.moving then
      aside[smith.guid] = obs.tick
      wb.log(string.format("DG no way to %s to trade, %.0f yards off after forty seconds: set aside ten minutes", smith.name or "the vendor", smith.distance))
      memory.trading = nil
      return false
    end
    if not obs.moving then wb.approach(smith.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  for _, e in ipairs(obs.errands) do if e.stage == "sent" and e.age < 5 then return true end end
  if t.mended then done() return false end
  local list = wb.vendor_items()
  if not t.closed and (not list or list.npc ~= smith.guid) then
    t.asked = (t.asked or 0) + 1
    if t.asked > 3 then t.closed = true else wb.vendor(smith.guid) end   -- some only mend
    return true
  end
  local item = not t.closed and goods(obs)
  t.sold = (t.sold or 0) + 1
  if item and t.sold < 60 then wb.sell(item.guid) return true end
  t.mended = true
  if not sell_only then wb.repair(smith.guid) end
  return true
end

-- A pet that taunts takes the enemies off the tank: it is told not to.
local TAUNTS = { Growl = true, Torment = true, Suffering = true }
function M.heel(obs)
  if obs.tick % 40 ~= 7 or not wb.pet_spells or not wb.pet or not wb.pet() then return end
  for _, s in ipairs(wb.pet_spells() or {}) do
    if s.autocast and TAUNTS[s.name] then return wb.pet_autocast(s.id, false) end
  end
end

-- What we buy on the way, best first by the level it asks for: water for
-- those who live on mana, arrows or shot for a hunter's bow or gun.
local DRINKS = { { 45, 8766 }, { 35, 1645 }, { 25, 1708 }, { 15, 1205 }, { 5, 1179 }, { 1, 159 } }
-- Up to what Outland's sellers keep: theirs sell none of the level 25 kind
-- (dg5a, Honor Hold, 2026-12-25 12:13: Oulsyn, 61, asked for arrows, the
-- list ended at 25, no seller of those was found in the town and the round
-- went to the smith alone; the hunter stood at the Ramparts' door with an
-- empty quiver). The best the level may use is looked for first.
local ARROWS = { { 65, 28056 }, { 55, 28053 }, { 40, 11285 }, { 25, 3030 }, { 10, 2515 }, { 1, 2512 } }
-- What a run's worth of the best drink costs one of that level; nil where the price is not known.
local PACK = 5   -- drinks for one price: all six are sold so (item data, BuyCount)
function M.drink_cost(level)
  for _, d in ipairs(DRINKS) do
    if type(level) == "number" and d[1] <= level then
      local f = wb.item and wb.item(d[2])
      local price = type(f) == "table" and tonumber(f.buy_price) or 0
      return price > 0 and math.ceil((M.run_drinks or 40) / PACK) * price or nil
    end
  end
end
-- How far from the smith a seller still belongs to the same town. Measured on
-- the published spawns of the three continents: of 349 smiths with a seller of
-- something to throw of their own faction within 2,000 yards, 320 have one
-- within 600, 319 of them within 500, and no hundred yards beyond that holds
-- more than five. For drink the same: 359 within 600, then two to seven a
-- hundred.
M.TOWN = 600
local SHOT = { { 65, 28061 }, { 55, 28060 }, { 40, 11284 }, { 25, 3033 }, { 10, 2519 }, { 1, 2516 } }

-- The kind of ammunition the ranged weapon we wear takes, if any.
local function ammo_kind(obs)
  for _, item in ipairs(holdings(obs)) do
    if item.worn and item.slot == 17 then
      local f = wb.item(item.entry)
      if f and f.class == 2 and (f.subclass == 2 or f.subclass == 18) then return 2, ARROWS end
      if f and f.class == 2 and f.subclass == 3 then return 3, SHOT end
    end
  end
end

M.ammo_kind = ammo_kind   -- ammo_home.lua

local function ammo_left(obs, sub)
  local n = 0
  for _, item in ipairs(holdings(obs)) do
    local f = not item.worn and wb.item(item.entry)
    if f and f.class == 6 and f.subclass == sub then n = n + item.count end
  end
  return n
end

-- Not fit to pull: a ranged weapon worn with no ammunition for it ("a"), or
-- a worn piece broken (durability 0: it gives nothing, "b"). "-" when fit.
-- dgh BFD 2026-12-24 08:48: Ragsyn with no arrows and the gear unmended
-- since the 06:53 spirit healer, and the party pulled on and wiped (Thrall:
-- no pull while the hunter has no ammunition or any worn piece is broken).
function M.unfit(obs)
  local s = ""
  local sub = ammo_kind(obs)
  if sub and ammo_left(obs, sub) == 0 then s = s .. "a" end
  for _, item in ipairs(holdings(obs)) do
    if item.worn and (item.max_durability or 0) > 0 and (item.durability or 1) <= 0 then s = s .. "b" break end
  end
  return s == "" and "-" or s
end

-- A hunter begins with 1,000 rounds (a run takes 1,700; Durtok had 495 before
-- Gnomeregan, 2026-12-26); once seen with them, 900 will do, over a restart
-- too, so that a few shots on the way do not turn us back. The others, who
-- only draw with a bow or gun, need 400.
local function too_few(obs, n)
  if obs.class ~= 3 then return n < 400 end
  local k = wb.kept and wb.kept()
  local full = memory.quiver_full
  if type(full) ~= "boolean" then full = type(k) == "table" and k.quiver_full == true end
  local now = n >= 1000 or full and n >= 900
  if now ~= full and wb.keep then
    k = type(k) == "table" and k or {}
    k.quiver_full = now or nil
    wb.keep(k)
  end
  memory.quiver_full = now
  return not now
end

-- What we lack to begin a run (Thrall, 2026-12-25 01:02, after two fives
-- went in unshopped behind a restart and one came out again for arrows):
-- "a" a ranged weapon worn and too little ammunition for it (`too_few`); "b" a
-- worn piece under a fifth of its durability; "r" fewer free slots than bosses (`room_short`);
-- "t" a level past our last training; "v" no spell to raise the dead, of a class that has one; "h" a hunter with no pet (not shopped
-- for, see below). "-" with none. Said in "hi"; the
-- leader makes a shop round of it before going in, once a run.
function M.start_lacks(obs)
  local s = ""
  local sub = ammo_kind(obs)
  if sub and too_few(obs, ammo_left(obs, sub)) then s = s .. "a" end
  local ours = stays_worn(obs)
  for _, item in ipairs(holdings(obs)) do
    if (item.max_durability or 0) > 0 and ours(item) and (item.durability or item.max_durability) < item.max_durability * 0.2 then s = s .. "b" break end
  end
  if room_short(obs) then s = s .. "r" end
  if M.untrained and M.untrained(obs) then s = s .. "t" end
  if M.no_raise and M.no_raise(obs) then s = s .. "v" end   -- a round for this alone, and that stop first
  -- "h": a hunter with no pet out. Not shopped for: the leader gives it a
  -- minute by the door to begin taming one (dgh 2026-12-25: Ragsyn petless
  -- through a whole filmed Kraul run, every run begun by a placement at the
  -- door and the order to enter at once).
  -- Only one that knows Tame Beast: without it there is nothing to wait for
  -- (Oulsyn, level 61, 2026-12-25 07:05 to 07:18: made at its level, the
  -- hunter's level 10 quests never done, so no Call Pet, no Tame Beast; a
  -- trip to the beasts and two waits, and it could not begin).
  if obs.class == 3 and rawget(wb, "pet") ~= nil and wb.pet() == nil and M.known("Tame Beast") then s = s .. "h" end
  return s == "" and "-" or s
end

-- Mana potions, best first by the level each asks for, bought for the
-- party's healer (M.potions: how many to carry, set by the party). dga's
-- Degmir ran dry three times on 2026-12-23 with "no mana potion to drink";
-- the party earns its own, so it buys them on the way like water.
local MANA_POTIONS = { { 55, 22832 }, { 49, 13444 }, { 41, 13443 }, { 31, 6149 }, { 22, 3827 }, { 14, 3385 }, { 5, 2455 } }
M.MANA_POTIONS = MANA_POTIONS
local function potions(obs, list)
  local n = 0
  for _, item in ipairs(holdings(obs)) do
    local info = item.use_spell and (item.required_level or 0) <= obs.level and wb.item(item.entry)
    if info and info.class == 0 and info.subclass == 1 then
      local f = wb.spell(item.use_spell)
      for i = 1, 3 do if f and f.effects and f.effects[i] == 30 then
        n = n + (item.count or 1)
        if list then list[#list + 1] = { guid = item.guid, count = item.count or 1, level = item.required_level or 0 } end
        break
      end end
    end
  end
  return n
end
M.potion_count = potions
function M.potion_list(obs) local list = {} potions(obs, list) return list end

-- Copper water leaves in the purse: 5000 while we want mana potions and have
-- none, or have a level to train; else nil.
function M.purse_keep(obs)
  local want = type(M.potions) == "number" and M.potions or 0
  if want > 0 and obs.power_type == 0 and potions(obs) < want then return 5000 end
  if M.untrained and M.untrained(obs) then return 5000 end
  return nil
end

-- Drink bought leaves five slots for loot, once we hold enough: a run's worth;
-- for a raider two stacks, since nobody makes room in those bags (keep_all).
-- (Hoxtok, 2026-12-25 23:40:47: 241 bought for Stratholme, ten free slots
-- before and none after.)
local ROOM = 5
local function no_room(obs, held)
  return type(obs.free_slots) == "number" and obs.free_slots <= ROOM and held >= (M.keep_all and 40 or M.run_drinks or 40)
end

-- What a rogue's Vanish uses up (item_template: from level 20, twenty to a stack).
local FLASH = 5140
local POWDER = { { 20, FLASH } }

-- Whether something to throw ("w") or Flash Powder ("f") is sold in the town we
-- are in: asked again only once we have walked a tenth of a town.
local asked_of = {}
local function sold_here(obs, kind)
  local asked = asked_of[kind] or {}
  if asked.map ~= obs.map or asked.level ~= obs.level or (asked.x - obs.x) ^ 2 + (asked.y - obs.y) ^ 2 > (M.TOWN / 10) ^ 2 then
    asked = { map = obs.map, level = obs.level, x = obs.x, y = obs.y, sold = M.shop_for(obs, obs, M.TOWN, kind) ~= nil }
    asked_of[kind] = asked
  end
  return asked.sold
end

-- Of what this seller really offers, the best to throw: by the item's own data
-- a thrown weapon our level may use, for money we need for nothing else.
local function best_thrown(obs, offers)
  local best, need, dps
  local purse = (obs.money or 0) - (M.purse_keep(obs) or 0)
  for _, o in ipairs(offers or {}) do
    local f = o.entry and wb.item(o.entry)
    if f and f.inventory_type == 25 and not o.special and (f.required_level or 0) <= obs.level and (o.price or 0) <= purse and
       (not best or f.required_level > need or f.required_level == need and (f.dps or 0) > dps) then
      best, need, dps = o.entry, f.required_level or 0, f.dps or 0
    end
  end
  return best
end

-- What we are short of: { kind, list, have, want }, those below their low mark.
-- any_purse: as if the purse bore it (what we lack, for the party's
-- funding: a member who cannot pay says so all the same).
function M.short(obs, any_purse)
  local list = {}
  local money = any_purse and math.huge or (obs.money or 0)
  if obs.power_type == 0 and money > 500 then
    local n = stock(obs, 85)
    -- A healer drank 40 in one Wailing Caverns run. A run's worth scales with
    -- the dungeon (M.run_drinks, set by the party): below it, buy up to twice it.
    local run = M.run_drinks or 40
    -- With potions or a lesson still to buy, water stops at a run's worth once
    -- the purse is down to 50 silver, and leaves that for them (dga 18:47,
    -- 2026-12-23: Degmir bought 90 Sweet Nectar, 11962c down to 562c, at the
    -- water seller before the potion seller; then dry with no potion twice).
    local keep = M.purse_keep(obs)
    if n < run and not no_room(obs, n) then list[#list + 1] = { kind = "d", list = DRINKS, have = function(o) return (stock(o, 85)) end, want = run * 2,
                                        keep = keep, enough = run } end
  end
  local sub, kinds = nil, nil
  if obs.class == 3 then sub, kinds = ammo_kind(obs) end
  -- A run takes about 1700 (dgh Gnomeregan 2026-12-24: Ragsyn's 1615 gone
  -- in 105 minutes, before the last boss; Thrall: 3000). Asked below 2000.
  -- Two whole runs of it since 2026-12-28, not in the raid's fives: 3,011 bought
  -- on 2026-12-27 19:00 were gone at 23:59, in the second Kraul run after an Armory run.
  if sub and money > 300 and ammo_left(obs, sub) < 2000 then
    list[#list + 1] = { kind = "a", list = kinds, have = function(o) return ammo_left(o, sub) end, want = M.keep_all and 3000 or 2 * 1700 }
  end
  -- A warrior with nothing to throw or shoot: a throwing weapon, to pull with
  -- (throw.lua): never used up, one is enough. Only where one is sold in the
  -- town we are in: else a round for nothing.
  if obs.class == 1 and not M.keep_all and money > 1000 then
    local function has(o)
      for _, item in ipairs(holdings(o)) do
        local kind = item.inventory_type
        if kind == 25 or item.worn and (kind == 15 or kind == 26) then return 1 end
      end
      return 0
    end
    if has(obs) == 0 and sold_here(obs, "w") then list[#list + 1] = { kind = "w", list = include("thrown"), have = has, want = 1 } end
  end
  -- A rogue with Vanish and none left of what it uses up: a stack, where it is
  -- sold in the town we are in. (The owner, 2026-12-27: Vanish is what a Sap that
  -- is seen needs; none of the raid's five rogues had any, nor had dgh's and dga's.)
  if obs.class == 4 and money > 1000 and M.known("Vanish") then
    local function has(o)
      local n = 0
      for _, item in ipairs(holdings(o)) do if item.entry == FLASH then n = n + (item.count or 1) end end
      return n
    end
    if has(obs) == 0 and sold_here(obs, "f") then list[#list + 1] = { kind = "f", list = POWDER, have = has, want = 20 } end
  end
  -- Below M.potions, up to it; only with a purse that bears it (a potion
  -- costs a few silver). Below one was too late: Degmir set out for
  -- Gnomeregan with three minor ones (Thrall, 2026-12-24 14:30: under five
  -- usable, the potion stop).
  local want = type(M.potions) == "number" and M.potions or 0
  -- A healer's potions are a need of their own, not behind training (Thrall,
  -- 2026-12-24: Degmir with none since 01:49, a trainer in reach first).
  -- Only where someone sells them within 2000 yards: else a trip, or a
  -- gift of gold, buys nothing (dgh Orgrimmar 2026-12-24 15:17-15:22: four
  -- trips to the smith for Ragmir's "p", no seller of a mana potion there).
  local sold = false
  if want > 0 and obs.power_type == 0 then
    for _, d in ipairs(MANA_POTIONS) do
      if d[1] <= obs.level and not sold then
        for _, p in ipairs(wb.sellers and wb.sellers(d[2], 6) or {}) do
          if type(p.x) == "number" and (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 < 4000000 then sold = true end
        end
      end
    end
  end
  if want > 0 and obs.power_type == 0 and money > 5000 and sold and potions(obs) < want then
    list[#list + 1] = { kind = "p", list = MANA_POTIONS, have = potions, want = want }
  end
  return list
end

-- What a run needs that we lack, whatever the purse: water, ammunition,
-- mana potions (the healer), repairs or room ("b"). Said to the party, so
-- that the richest can pay (Thrall, 2026-12-24 15:20).
function M.lacks(obs)
  local s = ""
  for _, need in ipairs(M.short(obs, true)) do s = s .. need.kind end
  if M.needs(obs) then s = s .. "b" end
  return s == "" and "-" or s
end

-- Whether we are short of anything we buy, and may go for it now.
function M.thirsty(obs)
  local at = memory.drew
  if at and obs.tick >= at and obs.tick - at < 2400 then return false end
  return #M.short(obs) > 0
end

-- A mana user with no water at all in the bags: not waited for before a big
-- pull, since resting would take the whole wait. Not a mage with room for it: it
-- makes its own at the next rest. (Gardan's five, the gate of Stratholme, 27 Dec
-- 2026, 06:32:39: "not going in dry: garsyn; to the shops", a mage at full mana,
-- and the five went home by the stone.)
function M.dry(obs)
  if obs.class == MAGE and (obs.free_slots or 0) > 2 and M.known("Conjure Water") then return false end
  return obs.power_type == 0 and obs.max_power > 0 and (stock(obs, 85)) == 0
end

-- Training. The dungeon loop never met a trainer: Degmir and Ragmir, the
-- parties' priests, learned nothing after level 18 (no Renew 3, Heal 2 or
-- Flash Heal at 25; Ragmir no Heal at all), and ran dry (Jaina, 2026-12-23).
-- The level last trained at is kept, so a restart does not send us again.
local TRAINER = 0x20
local function trained_level()
  if type(memory.trained_at) == "number" then return memory.trained_at end
  if memory.trained_checked then return end   -- the store was asked already this session and had no trained; only a training writes one, and that sets trained_at itself
  memory.trained_checked = true
  local k = wb.kept and wb.kept()
  if type(k) == "table" and type(k.trained) == "number" then memory.trained_at = k.trained return k.trained end
end
-- Trainers who teach six spells at most: the beginners' in the starting
-- places, and the mages' who teach only a portal and a teleport (published
-- data: creature_default_trainer, trainer_spell; the others teach over eighty).
-- (dg4h, 2026-12-26 02:14:40 and 02:33:23: Baxbel, a priest of 26, twice at
-- Ken'jai in the Valley of Trials, "nothing new", and still no Resurrection.)
local FEW = {}
for _, e in ipairs({ 911, 912, 2119, 3059, 3153, 3593, 16503,   -- warrior
                     925, 926, 15280, 16501,                    -- paladin
                     895, 3061, 3154, 3596, 15513, 16499,       -- hunter
                     915, 916, 2122, 3155, 3594, 15285,         -- rogue
                     375, 837, 2123, 3595, 3707, 15284,         -- priest
                     3062, 3157, 17089,                         -- shaman
                     198, 944, 2124, 5884, 15279, 16500,        -- mage
                     2485, 2489, 2492, 4165, 5957, 5958, 16755, 16654, 20791, 19340, 27705, 27703, 29156,   -- mage, portals
                     459, 460, 2126, 3156, 15283,               -- warlock
                     3060, 3597 }) do FEW[e] = true end         -- druid
-- Our class's trainers on this map (entries), nearest first.
local function class_trainers(obs, cls)
  local list = {}
  for _, p in ipairs(wb.services and wb.services(TRAINER, cls or obs.class, 20) or {}) do
    if not FEW[p.entry] and #list < 6 then list[#list + 1] = p end
  end
  return list
end
-- Of a class that raises the dead, old enough, and without the spell: to be
-- learnt first, whatever level we last trained at. (Druids have only Rebirth,
-- for the fight.) Not where no trainer of ours is on this map or the purse
-- has not the three silver; ten minutes' rest after a trainer that did not teach it.
local RAISE = { [2] = { "Redemption", 12 }, [5] = { "Resurrection", 10 }, [7] = { "Ancestral Spirit", 12 } }
function M.no_raise(obs)
  local r = RAISE[obs.class]
  if not r or (obs.level or 0) < r[2] or (obs.money or 0) < 300 or (wb.spell_count() or 0) == 0 or M.known(r[1]) then return false end
  local w = memory.raise_tried
  if type(w) == "number" and obs.tick >= w and obs.tick - w < 2400 then return false end
  return #class_trainers(obs) > 0
end
-- A level gained since we last trained, a trainer of our class on this map, a purse.
function M.untrained(obs)
  if M.no_raise(obs) then return true end
  local t = trained_level()
  -- Some left for want of money: asked again on a later trip, not this one.
  local w = memory.train_wait
  if type(w) == "number" and obs.tick >= w and obs.tick - w < 2400 then return false end
  return (t == nil or obs.level > t) and (obs.money or 0) >= 1000 and #class_trainers(obs) > 0
end
-- The nearest trainer of a class within `yards` of a place.
function M.trainer_for(obs, cls, place, yards)
  for _, p in ipairs(class_trainers(obs, cls)) do
    if (p.x - place.x) ^ 2 + (p.y - place.y) ^ 2 < yards * yards then return p end
  end
end
-- A trainer of our class within 40 yards: learn what the purse bears, in the
-- shared order (training_order.lua). True while at it.
function M.train(obs)
  if obs.in_combat or not (memory.training or M.untrained(obs)) then return false end
  local t = memory.training
  if type(t) ~= "table" then
    local mine = {}
    for _, p in ipairs(class_trainers(obs)) do mine[p.entry] = true end
    local at
    for _, unit in ipairs(obs.units) do
      if unit.trainer and mine[unit.entry] and not unit.dead and unit.distance < 40 and (not at or unit.distance < at.distance) then at = unit end
    end
    if not at then return false end
    t = { tick = obs.tick, guid = at.guid, asked = 0 }
    memory.training = t
  end
  local function done(what, left)
    memory.training = nil
    if RAISE[obs.class] and not M.known(RAISE[obs.class][1]) then memory.raise_tried = obs.tick end
    if left then
      memory.train_wait = obs.tick
    else
      memory.trained_at = obs.level
      local k = wb.kept and wb.kept()
      if type(k) ~= "table" then k = {} end
      k.trained = obs.level
      if wb.keep then wb.keep(k) end
    end
    wb.log(string.format("DG trained at level %d: %s, %dc before the last lessons are paid", obs.level, what, obs.money or 0))
    return false
  end
  if obs.tick - t.tick > 480 or obs.tick < t.tick then return done("gave up") end
  local unit
  for _, u in ipairs(obs.units) do if u.guid == t.guid then unit = u end end
  if not unit then return done("trainer gone") end
  if unit.distance > 4 then
    if not obs.moving then wb.approach(unit.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  for _, e in ipairs(obs.errands) do if e.stage == "sent" and e.age < 5 then return true end end
  local list = wb.trainer_spells and wb.trainer_spells()
  if not list or list.npc ~= unit.guid then
    t.asked = t.asked + 1
    if t.asked > 3 then return done("no list") end
    wb.trainer(unit.guid)
    return true
  end
  -- What to buy first: the shared order (training_order.lua: the leads'
  -- lists by name, then Muradin's merit, ties the cheapest), each bought from
  -- the money above its floor (level^2 copper, five times that for an
  -- unlisted spell that neither hurts, heals nor gets us away). Lesser Heal
  -- is not bought once Heal is known.
  local order = include("training_order")
  local open = {}
  for _, s in ipairs(list.spells or {}) do
    if s.state == "available" and not order.skip(obs.class, s.name, M.known) then
      s.key = order.key(obs.class, s)
      open[#open + 1] = s
    end
  end
  table.sort(open, function(a, b)
    if a.key ~= b.key then return a.key < b.key end
    return (a.cost or 0) < (b.cost or 0)
  end)
  local money, names, left = obs.money or 0, {}, 0
  for _, s in ipairs(open) do
    if (s.cost or 0) <= money - order.floor(obs.class, s, obs.level) then
      wb.learn(s.spell)
      money = money - (s.cost or 0)
      names[#names + 1] = s.name or tostring(s.spell)
    else
      left = left + 1
    end
  end
  return done((#names > 0 and table.concat(names, ", ") or "nothing new") .. (left > 0 and string.format("; %d left for want of money", left) or ""),
              left > 0)
end

-- Letters for what we are short of ("d" water, "a" ammunition, "p" mana potions, "w" something to throw, "f" Flash Powder,
-- "t" training), "-" for nothing.
function M.short_kinds(obs)
  local s = ""
  if M.thirsty(obs) then
    for _, need in ipairs(M.short(obs)) do s = s .. need.kind end
  end
  if M.untrained(obs) then s = s .. "t" end
  -- Gear worn or broken, or the bags full: said, so that the leader can tell
  -- it from potions and training (a trip is made for it, not for those).
  if M.needs(obs) then s = s .. "b" end
  return s == "" and "-" or s
end

-- Who sells the best of a list for our level within `yards` of a place.
local function seller_of(obs, list, place, yards)
  for _, d in ipairs(list) do
    if d[1] <= obs.level then
      for _, p in ipairs(wb.sellers and wb.sellers(d[2], 6) or {}) do
        if (p.x - place.x) ^ 2 + (p.y - place.y) ^ 2 < yards * yards then return p, d[2] end
      end
    end
  end
end

-- Where water ("d") or ammunition ("a") is sold within `yards` of a place.
function M.well(obs, place, yards, kind)
  local list = kind == "a" and ARROWS or DRINKS
  if kind == "a" then
    local _, kinds = ammo_kind(obs)
    list = kinds or ARROWS
  end
  return seller_of(obs, list, place, yards)
end
function M.shop_for(obs, place, yards, kind)   -- for the leader, whose own weapon says nothing
  return seller_of(obs, kind == "a" and (ARROWS) or kind == "w" and include("thrown") or kind == "f" and POWDER or DRINKS, place, yards)
end
function M.shop_for_shot(obs, place, yards) return seller_of(obs, SHOT, place, yards) end
function M.shop_for_potions(obs, place, yards) return seller_of(obs, MANA_POTIONS, place, yards) end

-- Buys what we are short of from who sells it here. True while at it.
function M.draw(obs)
  if obs.in_combat or not (M.thirsty(obs) or memory.drawing) then return false end
  local t = memory.drawing
  if not t then
    for _, need in ipairs(M.short(obs)) do
      local place, item = seller_of(obs, need.list, obs, 40)
      if place then t = { tick = obs.tick, n = 0, place = place, item = item, need = need } break end
    end
    if not t then return false end
  end
  memory.drawing = t
  local function done()
    memory.drawing = nil
    if #M.short(obs) == 0 or t.failed then memory.drew = obs.tick end
    wb.log(string.format("DG bought %s: %d of %d%s, %d free, %dc", wb.item_name(t.item) or tostring(t.item),
      t.need.have(obs), t.need.want, t.failed and " (gave up)" or "", obs.free_slots, obs.money or 0))
    return false
  end
  if obs.tick - t.tick > 320 or obs.tick < t.tick then t.failed = true return done() end
  local seller
  for _, unit in ipairs(obs.units) do if unit.entry == t.place.entry and not unit.dead then seller = unit end end
  if not seller then
    if not obs.moving then wb.move_to(t.place.x, t.place.y, t.place.z) end
    return true
  end
  if seller.distance > 4 then
    if not obs.moving then wb.approach(seller.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  for _, e in ipairs(obs.errands) do if e.stage == "sent" and e.age < 5 then return true end end
  local list = wb.vendor_items()
  if not list or list.npc ~= seller.guid then
    t.asked = (t.asked or 0) + 1
    if t.asked > 3 then t.failed = true return done() end
    wb.vendor(seller.guid)
    return true
  end
  t.n = t.n + 1
  if t.need.kind == "w" then t.item = best_thrown(obs, list.items) or t.item end
  -- Another dungeon named while we buy: water for that one. (Maltok,
  -- 2026-12-26 02:34: 262 bought for Blackrock Depths, bound for Stratholme.)
  if t.need.kind == "d" and M.run_drinks then t.need.want = math.min(t.need.want, M.run_drinks * 2) end
  -- No free slot: ammunition goes into the quiver or onto a stack begun all
  -- the same, and what the seller refuses ends below. For the rest it is over,
  -- and not asked again at once. (Durtok, 2026-12-26 03:01: full bags, 481
  -- arrows on a stack of a thousand; "bought: 495 of 3000" four times a second.)
  local full = obs.free_slots == 0 and t.need.kind ~= "a"
  if full and t.n == 1 then t.failed = true end
  if t.n > 24 + (M.run_drinks or 40) or full or (obs.money or 0) < 200 or t.need.have(obs) >= t.need.want then return done() end
  if t.need.kind == "d" and no_room(obs, t.need.have(obs)) then return done() end
  if t.need.keep and (obs.money or 0) < t.need.keep and t.need.have(obs) >= (t.need.enough or 0) then return done() end
  -- Six buys that add nothing: the seller refuses us (Paxdan's five, 09:26 to
  -- 09:43: a drink dearer than their purse, asked for again without end).
  local have = t.need.have(obs)
  if have ~= t.held then t.held, t.vain = have, 0 end
  t.vain = t.vain + 1
  if t.vain > 6 then t.failed = true return done() end
  wb.buy(t.item, 1)
  return true
end

-- A lock the leader cannot open, picked by the party's rogue as a player does:
-- the leader tells us "pick <object entry> <x> <y> <z> <skill needed>"; we read
-- our own Lockpicking, say if it falls short, else walk to the lock and use it
-- (wb.use_object casts the known spell that opens that kind of lock: Pick Lock).
local LOCKPICKING = 633
function M.lockpicking()
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if s.id == LOCKPICKING then return s.value or 0, s.max or 0 end
  end
  return 0, 0
end

-- From on_message: true when it was a request to pick a lock.
function M.heard(peer, text)
  local entry, x, y, z, need = string.match(text or "", "^pick (%d+) (%S+) (%S+) (%S+) (%d+)$")
  if not entry then return false end
  memory.pick = { from = string.lower(peer), entry = tonumber(entry), x = tonumber(x), y = tonumber(y), z = tonumber(z), need = tonumber(need) }
  return true
end

-- True while at it. Fights first: nothing here in combat.
function M.pick(obs)
  local p = memory.pick
  if not p then return false end
  if obs.dead or obs.ghost or not p.x then memory.pick = nil return false end
  if obs.in_combat then return false end
  local function done(word, text)
    wb.tell(p.from, string.format("lock %d %s", p.entry, word))
    wb.log("lock: " .. text)
    memory.pick = nil
    return false
  end
  if not p.since or obs.tick < p.since then p.since = obs.tick end
  if not p.checked then
    p.checked = true
    local value, max = M.lockpicking()
    wb.log(string.format("lock: %s asks us to pick %d; Lockpicking %d (of %d), it needs %d", p.from, p.entry, value, max, p.need))
    if value < p.need then return done(string.format("short %d %d", value, p.need), "our Lockpicking is too low for it") end
  end
  if obs.tick - p.since > 720 then return done("gave up", "three minutes and the lock is not picked; giving up") end
  local lock
  for _, o in ipairs(obs.objects or {}) do if o.entry == p.entry then lock = o end end
  if lock and p.tries and not lock.ready then return done("open", "picked " .. (lock.name or tostring(p.entry))) end
  if not lock or lock.distance > 4 then
    if not obs.moving then
      if lock then wb.approach(lock.guid, 3) else wb.move_to(p.x, p.y, p.z) end
    end
    return true
  end
  if obs.moving then wb.stop() return true end
  if p.wait and obs.tick >= p.wait and obs.tick - p.wait < 28 then return true end   -- Pick Lock takes five seconds
  if (p.tries or 0) >= 3 then return done("tried 3", "three tries and the lock holds") end
  if not M.may_use(obs, lock) then return done(string.format("short %d %d", M.lockpicking(), p.need), "we may not open it") end
  p.tries, p.wait = (p.tries or 0) + 1, obs.tick
  wb.log(string.format("lock: picking %s, try %d", lock.name or tostring(p.entry), p.tries))
  wb.use_object(lock.guid)
  return true
end

-- An item an encounter wants used on an object (a torch for a brazier):
-- whoever holds it uses it on one within reach, up to three tries each.
-- The encounters are those of the instance named for our map (instances.lua).
function M.carry(obs)
  if obs.in_combat or not include then return false end
  local ok, data = pcall(include, "instances")
  if not ok or type(data) ~= "table" then return false end
  for _, inst in pairs(data.instances or {}) do
    if inst.map == obs.map then
      for _, e in pairs(inst.encounters or {}) do
        if e.item and e.uses then
          local held = false
          for _, item in ipairs(M.holdings(obs)) do if item.entry == e.item then held = true end end
          for _, o in ipairs(held and obs.objects or {}) do
            for _, u in ipairs(e.uses) do
              memory.carried = memory.carried or {}
              local c = memory.carried[o.guid] or { n = 0, at = -99 }
              if o.entry == u.entry and o.ready and o.distance < 45 and c.n < 3 then
                if o.distance > 4 then
                  if not obs.moving then wb.approach(o.guid, 3) end
                  return true
                end
                if obs.moving then wb.stop() return true end
                if obs.tick >= c.at and obs.tick - c.at < 24 then return true end
                c.n, c.at = c.n + 1, obs.tick
                memory.carried[o.guid] = c
                wb.log(string.format("encounter: using %s with the %s, try %d", o.name or tostring(o.entry), e.item_name or tostring(e.item), c.n))
                wb.use_object(o.guid)
                return true
              end
            end
          end
        end
      end
    end
  end
  return false
end

-- Whether we may use an object as a player could: one whose lock wants a key
-- or Lockpicking (locked.lua) only when we hold one of its keys or our own
-- Lockpicking reaches it. The server would open a locked door on a plain use
-- without asking (22:30 and 22:43 in Blackrock Depths it did, the Bar Door and
-- the Lyceum, keyless): the real client refuses that click, and so do we.
-- Returns true, or false and what the lock wants.
-- A "quick open" lock (type 10, the Opening every character knows) is a
-- player's click unless the object itself is flagged locked (flag 2): The
-- Final Chamber in Gnomeregan (142207, lock 86, flags 32) opens to a click;
-- the Lyceum and the Workshop Door (flags 34) do not (Thrall, from
-- AzerothCore's files, 2026-12-24: dga run 1 stood at its door 08:21:38,
-- "what a script does (lock 86)", and left Thermaplugg). Until the objects
-- we see carry their flags, those known to be unflagged by name.
-- "Open Tinkering" (type 12) is the same: every character knows the Opening
-- for it (6477), and a wall's torch or lever has it. The Torch by the Secret
-- Door in the Cathedral (97701, lock 93, not flagged) was refused as a
-- script's, and Fairbanks behind it left (dga, 2026-12-26 05:12:38).
local QUICK_OPEN = { [142207] = true, [97701] = true }   -- The Final Chamber; the Cathedral's Torch
local function quick_open(object)
  if type(object.flags) == "number" then return object.flags % 4 < 2 end
  return QUICK_OPEN[object.entry] == true
end

-- An "open" lock (type 5, the Opening every character knows, or type 13,
-- the kneeling Open: a chest's lock) is a player's click on a chest that is
-- not flagged locked. Doan's Strongbox in the Library (103821, lock 43, one
-- way of type 13: Thrall, from the lock table the client loads) holds the
-- Scarlet Key and was refused as "what a script does (lock 43)" (dga,
-- 2026-12-25 04:45:12). A
-- door with such a lock is not a chest and stays a script's unless its
-- flags are seen and say otherwise.
local function plain_open(object)
  if type(object.flags) == "number" then return object.flags % 4 < 2 end
  return object.type == 3
end

function M.may_use(obs, object)
  -- The server's own answer, where this build has it (wb.lock): any object in
  -- view, in any instance. Keys and Lockpicking are the ways a player has;
  -- other lock types (10, 11, 16 on the Lyceum) are a script's, and a lock
  -- with no way a player has opens for nobody by hand.
  local l = wb.lock and object and object.entry and wb.lock(object.entry)
  if l then
    if (l.id or 0) == 0 then return true end
    local held = {}
    for _, item in ipairs(M.holdings(obs)) do held[item.entry] = true end
    local wants = {}
    for _, w in ipairs(l.ways or {}) do
      if w.item then
        if held[w.item] then return true end
        wants[#wants + 1] = "item " .. w.item
      elseif w.lock_type == 1 then
        if M.lockpicking() >= (w.skill or 0) then return true end
        wants[#wants + 1] = "Lockpicking " .. (w.skill or 0)
      elseif (w.lock_type == 10 or w.lock_type == 12) and quick_open(object) then
        return true
      -- 14: struck open by the Attacking every character knows (spell 8386 of the client's own
      -- table; the Larva Spewer in Maraudon, lock 99, 29 December 2026).
      elseif (w.lock_type == 5 or w.lock_type == 13 or w.lock_type == 14) and plain_open(object) then
        return true
      end
    end
    if #wants == 0 then return false, string.format("what a script does (lock %d)", l.id) end
    return false, table.concat(wants, " or ")
  end
  if not include then return true end
  local ok, locked = pcall(include, "locked")
  local lock = ok and type(locked) == "table" and object and locked[object.entry]
  if not lock then return true end
  local held = {}
  for _, item in ipairs(M.holdings(obs)) do held[item.entry] = true end
  local wants = {}
  for _, e in ipairs(lock.items or {}) do
    if held[e] then return true end
    wants[#wants + 1] = "item " .. e
  end
  if lock.pick then
    if M.lockpicking() >= lock.pick then return true end
    wants[#wants + 1] = "Lockpicking " .. lock.pick
  end
  return false, table.concat(wants, " or ")
end

function M.busy(obs) return pending(obs) end

return M
