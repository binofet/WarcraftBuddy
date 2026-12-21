-- What a character does to keep going: bags, what to keep, sell or wear,
-- vendors, repair, class trainers, food, drink, ammunition and bags to buy.
--
--   local errands = include("errands")
--   errands.see(obs)          -- every tick: remembers who sells, mends and teaches where
--   errands.rest(obs)         -- between fights: eats and drinks; true while it does
--   errands.step(obs, keep)   -- true while on an errand; keep = set of item entries not to sell
--   errands.score(entry, obs) -- worth of an item to us; above its sell price means an upgrade
--
-- NPCs are known by having been seen, never by a list. What an errand needs
-- is judged from the bags and the purse; a need the purse cannot meet, or
-- that failed, is left alone for a while.

local travel = include("travel")
local class = include("class")
local M = {}

-- The server shows the trainer flag only on a trainer who will teach us;
-- the class trainer flag it shows on every class trainer.
local TRAINER, CLASS_TRAINER, REPAIRS, VENDOR = 0x10, 0x20, 0x1000, 0x80
local USES_MANA = { [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }
local CASTER = { [5] = true, [8] = true, [9] = true }

local WEAPON_SKILL = { [0] = "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces",
  "Polearms", "One-Handed Swords", "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers",
  [16] = "Thrown", [18] = "Crossbows", [19] = "Wands" }
local ARMOR_SKILL = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate Mail", [6] = "Shield" }
-- Worn slots by inventory type.
local SLOTS = { [1] = { 0 }, [2] = { 1 }, [3] = { 2 }, [5] = { 4 }, [20] = { 4 }, [6] = { 5 }, [7] = { 6 }, [8] = { 7 },
  [9] = { 8 }, [10] = { 9 }, [16] = { 14 }, [11] = { 10, 11 }, [12] = { 12, 13 }, [13] = { 15, 16 }, [17] = { 15 },
  [21] = { 15 }, [14] = { 16 }, [22] = { 16 }, [23] = { 16 }, [15] = { 17 }, [25] = { 17 }, [26] = { 17 } }

local function state()
  local m = memory.errands or {}
  memory.errands = m
  m.npcs, m.cool, m.bad, m.tried = m.npcs or {}, m.cool or {}, m.bad or {}, m.tried or {}
  return m
end

local function bit(value, mask) return math.floor((value or 0) / mask) % 2 == 1 end

local function cooling(obs, key)
  local till = state().cool[key]
  return till ~= nil and obs.tick < till
end

-- An errand the server has not answered: wait rather than ask twice.
local function waiting(obs)
  local e = obs.errands[1]
  return e ~= nil and e.stage == "sent" and e.age < 6
end

-- ---------------------------------------------------------------- items

local skills, skill_count = {}, -1
local function skilled(name)
  if wb.spell_count() ~= skill_count then
    skill_count, skills = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do skills[s.name] = true end
  end
  return skills[name] or false
end

-- "food", "drink" or nil, from what using the item does.
local eats = {}
local function provision(entry)
  local known = eats[entry]
  if known ~= nil then return known or nil end
  local facts = wb.item(entry)
  if not facts or not facts.sell_price then return nil end
  local kind = false
  if facts.class == 0 and facts.use_spell then
    local spell = wb.spell(facts.use_spell)
    for _, aura in ipairs(spell and spell.auras or {}) do
      if aura == 84 then kind = "food" elseif aura == 85 and not kind then kind = "drink" end
    end
  end
  eats[entry] = kind
  return kind or nil
end

local function worn_in(obs, slot)
  for _, item in ipairs(obs.items) do
    if item.worn and item.slot == slot then return item end
  end
end

-- Can this character use it at all, now?
local function usable(obs, facts)
  if (facts.required_level or 0) > obs.level then return false end
  local need
  if facts.class == 2 then need = WEAPON_SKILL[facts.subclass] or "-"
  elseif facts.class == 4 then need = ARMOR_SKILL[facts.subclass] end
  return need == nil or skilled(need)
end

-- How good a piece is in its slot. Stats are not shown to us; item level
-- and quality stand in for them.
local function value(obs, facts)
  local base = (facts.item_level or 0) * 2 + (facts.quality or 0) * 6
  if facts.class == 2 then
    local ranged = facts.inventory_type == 15 or facts.inventory_type == 26 or facts.inventory_type == 25
    if CASTER[obs.class] and not (ranged and facts.subclass == 19) then return base + (facts.dps or 0) end
    if obs.class == 3 and not ranged then return base + (facts.dps or 0) end
    return base * 0.2 + (facts.dps or 0) * 10
  end
  return base + (facts.armor or 0) * (CASTER[obs.class] and 0.3 or 0.6)
end

-- The slot a piece would improve and by how much, or nil.
local function improves(obs, entry)
  local facts = wb.item(entry)
  local slots = facts and SLOTS[facts.inventory_type or 0]
  if not slots or (facts.class ~= 2 and facts.class ~= 4) or not usable(obs, facts) then return nil end
  local mine, best, gain = value(obs, facts), nil, 0.5
  local main = worn_in(obs, 15)
  local two_handed = main and main.inventory_type == 17
  for _, slot in ipairs(slots) do
    local allowed = true
    if slot == 16 then
      allowed = not two_handed and (facts.class == 4 or skilled("Dual Wield"))
    end
    if allowed then
      local other = worn_in(obs, slot)
      local theirs = other and wb.item(other.entry)
      local have = theirs and value(obs, theirs) or 0
      if other and not theirs then have = math.huge end
      if facts.inventory_type == 17 then
        local off = worn_in(obs, 16)
        local f = off and wb.item(off.entry)
        have = have + (f and value(obs, f) or 0)
      end
      if mine - have > gain then best, gain = slot, mine - have end
    end
  end
  return best, gain
end

function M.score(entry, obs)
  local facts = wb.item(entry)
  if not facts then return 0 end
  local slot, gain = improves(obs, entry)
  local price = facts.sell_price or 0
  return slot and price + 100000 + gain * 100 or price
end

-- The backpack reports bag 255 too: below slot 23 it is on the character.
local function carried(item) return not item.worn and not (item.bag == 255 and item.slot < 23) end

local function bag_room(obs)
  local n = 4
  for _, item in ipairs(obs.items) do
    if item.bag == 255 and item.slot >= 19 and item.slot <= 22 then n = n - 1 end
  end
  return n
end

-- What the worn bow or gun shoots: the subclass of its ammunition.
local function ammunition(obs)
  local w = worn_in(obs, 17)
  local f = obs.class == 3 and w and wb.item(w.entry)
  if not f then return nil end
  return f.subclass == 3 and 3 or (f.subclass == 2 or f.subclass == 18) and 2 or nil
end

local function stock(obs, kind)
  local n = 0
  for _, item in ipairs(obs.items) do
    if carried(item) and provision(item.entry) == kind and (item.required_level or 0) <= obs.level then n = n + item.count end
  end
  return n
end

local function shots(obs)
  local sub, n = ammunition(obs), 0
  if not sub then return nil end
  for _, item in ipairs(obs.items) do
    local f = carried(item) and wb.item(item.entry)
    if f and f.class == 6 and f.subclass == sub then n = n + item.count end
  end
  return n
end

local function junk(obs, item, keep)
  if not carried(item) or (item.sell_price or 0) == 0 or (keep and keep[item.entry]) then return false end
  local f = wb.item(item.entry)
  if not f or not f.sell_price or f.class == 12 or f.class == 13 or item.quality >= 3 then return false end
  if item.quality == 0 then return true end
  if f.class == 0 then
    local kind = provision(item.entry)
    if not kind then return false end
    return (kind == "drink" and not USES_MANA[obs.class]) or stock(obs, kind) - item.count >= 20
  elseif f.class == 1 then return bag_room(obs) == 0
  elseif f.class == 6 then return f.subclass ~= ammunition(obs)
  elseif f.class == 2 or f.class == 4 then
    -- Kept while we will grow into it within a couple of levels.
    if (f.required_level or 0) > obs.level and (f.required_level or 0) <= obs.level + 2 then return false end
    return improves(obs, item.entry) == nil
  end
  return true
end

local function junk_item(obs, keep)
  for _, item in ipairs(obs.items) do
    if junk(obs, item, keep) then return item end
  end
end

-- Puts on what is better and hangs up spare bags, one piece a call.
local function wear(obs)
  local m = state()
  for _, item in ipairs(obs.items) do
    local at = m.tried[item.guid]
    if carried(item) and not (at and obs.tick >= at and obs.tick - at < 1200) then
      local f = wb.item(item.entry)
      local slot
      if f and f.class == 1 and f.subclass == 0 and bag_room(obs) > 0 then slot = -1
      else slot = improves(obs, item.entry) end
      if slot then
        m.tried[item.guid] = obs.tick
        wb.log("wearing " .. (item.name or item.entry))
        if slot < 0 then wb.equip(item.guid) else wb.equip(item.guid, slot) end
        return true
      end
    end
  end
  return false
end

-- ---------------------------------------------------------------- who is where

function M.see(obs)
  local m = state()
  for _, u in ipairs(obs.units) do
    if u.entry ~= 0 and not u.hostile and not u.dead and not u.is_player then
      local teaches, mends, sells = bit(u.npc_flags, CLASS_TRAINER) and bit(u.npc_flags, TRAINER), bit(u.npc_flags, REPAIRS), bit(u.npc_flags, VENDOR)
      if teaches or mends or sells then
        local n = m.npcs[u.entry]
        if not n then
          n = { entry = u.entry }
          m.npcs[u.entry] = n
          wb.log(string.format("seen %d %d %d %.1f %.1f %.1f %s", u.entry, u.npc_flags, obs.map, u.x, u.y, u.z, u.name or "?"))
        end
        n.map, n.x, n.y, n.z = obs.map, u.x, u.y, u.z
        n.teaches, n.mends, n.sells = teaches, mends, sells
      end
    end
  end
end

-- ---------------------------------------------------------------- what is needed

-- The next even level brings spells. The purse has to cover at least the
-- cheapest one seen on the last visit, or a guess before the first.
local function lessons_due(obs, m)
  local due = math.floor(obs.level / 2) * 2
  if due < 2 and m.trained then return false end
  if due <= (m.trained or -1) and not m.owed then return false end
  return obs.money >= (due > (m.trained or -1) and obs.level * obs.level * 3 or m.owed)
end

local function needs(obs, keep)
  local m, n = state(), {}
  local first = junk_item(obs, keep)
  if first then n.sell = obs.free_slots <= 3 and "strong" or "weak" end
  for _, item in ipairs(obs.items) do
    if item.worn and item.damaged then n.repair = "weak" end
  end
  if n.repair and (m.deaths or 0) >= 2 then n.repair = "strong" end
  if lessons_due(obs, m) then n.train = "strong" end
  if obs.money >= 30 then
    if stock(obs, "food") < 4 then n.food = "weak" end
    if USES_MANA[obs.class] and stock(obs, "drink") < 4 then n.drink = "weak" end
    if obs.money >= 150 then n.food, n.drink = n.food and "strong", n.drink and "strong" end
  end
  local left = shots(obs)
  if left and left < 300 and obs.money >= 10 then n.ammo = left < 100 and "strong" or "weak" end
  if bag_room(obs) > 0 and obs.money >= 700 then n.bag = "weak" end
  for key in pairs(n) do if cooling(obs, key) then n[key] = nil end end
  return n
end

local function serves(npc, need)
  if need == "train" then return npc.teaches end
  if need == "repair" then return npc.mends end
  if need == "sell" then return npc.sells or npc.mends end
  if not npc.sells then return false end
  return not npc.stock or npc.stock[need] or false
end

local REACH = { strong = 900, weak = 45 }

local function choose(obs, wanted)
  local m, best, score = state(), nil, nil
  for entry, npc in pairs(m.npcs) do
    if npc.map == obs.map and not cooling(obs, entry) and not (m.bad[entry] and npc.teaches and not npc.sells) then
      local far, use = travel.distance(obs, npc), 0
      for need, how in pairs(wanted) do
        if serves(npc, need) and far <= REACH[how] and not (need == "train" and m.bad[entry]) then
          use = use + (how == "strong" and 100 or 10)
        end
      end
      if use > 0 and (not best or far - use < score) then best, score = npc, far - use end
    end
  end
  return best
end

-- ---------------------------------------------------------------- at the counter

local function finish(obs, job, rest_ticks)
  local m = state()
  m.cool[job.entry] = obs.tick + (rest_ticks or 480)
  m.job = nil
  return true
end

local function give_up(obs, job, why)
  wb.log("errand to " .. (job.name or job.entry) .. " given up: " .. why)
  for need in pairs(job.wanted) do state().cool[need] = obs.tick + 720 end
  finish(obs, job, 2400)
  return false
end

local function take_lesson(obs, job, unit)
  local m = state()
  local list = wb.trainer_spells()
  if not job.asked then
    job.asked = obs.tick
    wb.trainer(unit.guid)
    return true
  end
  if not list or list.npc ~= unit.guid or #list.spells == 0 then
    if obs.tick - job.asked < 20 then return true end
    -- No answer: this one teaches some other class.
    m.bad[job.entry] = true
    job.wanted.train = nil
    return true
  end
  local purse, owed = obs.money, nil
  for _, s in ipairs(list.spells) do
    if s.state == "available" and not (job.learned and job.learned[s.spell]) then
      if s.cost <= purse then
        job.learned = job.learned or {}
        job.learned[s.spell] = true
        wb.log("learning " .. (s.name or s.spell))
        wb.learn(s.spell)
        job.asked = nil         -- One lesson may open the next: look again.
        return true
      elseif not owed or s.cost < owed then owed = s.cost end
    end
  end
  m.trained, m.owed = math.floor(obs.level / 2) * 2, owed
  job.wanted.train = nil
  return true
end

local function take_stock(obs, npc, list)
  local sub, s = ammunition(obs), {}
  for _, item in ipairs(list.items) do
    local f = wb.item(item.entry)
    if f and (f.required_level or 0) <= obs.level then
      local kind = provision(item.entry)
      if f.class == 6 and f.subclass == sub then kind = "ammo" end
      if f.class == 1 and f.subclass == 0 then kind = "bag" end
      -- The best we can use; of bags, the cheapest.
      if kind then
        local have = s[kind]
        local better = not have or (kind == "bag" and item.price < have.price)
                       or (kind ~= "bag" and (f.item_level or 0) > have.level)
        if better then s[kind] = { entry = item.entry, price = item.price, level = f.item_level or 0, name = f.name } end
      end
    end
  end
  npc.stock = s
end

local function buy(obs, job, npc)
  local m = state()
  local want = { ammo = function() return (shots(obs) or 9999) < 600 end,
                 food = function() return stock(obs, "food") < 10 end,
                 drink = function() return USES_MANA[obs.class] and stock(obs, "drink") < 15 end,
                 bag = function() return bag_room(obs) > 0 end }
  for _, kind in ipairs({ "ammo", "food", "drink", "bag" }) do
    local item = npc.stock[kind]
    job.bought = job.bought or {}
    local times = job.bought[kind] or 0
    -- Food and drink may take a third of the purse, ammunition most of it.
    local share = kind == "ammo" and 0.9 or kind == "bag" and 0.7 or 0.34
    if item and times < (kind == "bag" and 1 or 3) and obs.free_slots > 0 and want[kind]() and item.price <= obs.money * share then
      job.bought[kind] = times + 1
      wb.log("buying " .. item.name .. " for " .. item.price)
      wb.buy(item.entry, 1)
      return true
    end
  end
  return false
end

local function trade(obs, job, npc, unit, keep)
  if npc.mends and not job.mended then
    job.mended = true
    for _, item in ipairs(obs.items) do
      if item.damaged then
        wb.repair(unit.guid)
        state().deaths = 0
        return true
      end
    end
  end
  local list = wb.vendor_items()
  if not list or list.npc ~= unit.guid or not job.listed then
    if not job.listed then
      job.listed = obs.tick
      wb.vendor(unit.guid)
    elseif obs.tick - job.listed > 24 then
      npc.stock = {}
      return false
    end
    return true
  end
  -- The names and facts of the goods arrive a moment after the list.
  if obs.tick - job.listed < 6 then return true end
  local item = junk_item(obs, keep)
  if item and (job.sold or 0) < 60 then
    if job.selling == item.guid then
      job.again = (job.again or 0) + 1
      if job.again > 8 then return false end
      if job.again % 4 ~= 0 then return true end
    else job.again = 0 end
    job.selling, job.sold = item.guid, (job.sold or 0) + 1
    wb.sell(item.guid)
    return true
  end
  take_stock(obs, npc, list)
  return buy(obs, job, npc)
end

function M.step(obs, keep)
  local m = state()
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if waiting(obs) then return m.job ~= nil end
  if wear(obs) then return true end
  local job = m.job
  if not job then
    if obs.tick % 4 ~= 0 then return false end
    local wanted = needs(obs, keep)
    if not next(wanted) then return false end
    local npc = choose(obs, wanted)
    if not npc then return false end
    local why = {}
    for need, how in pairs(wanted) do
      if serves(npc, need) then why[#why + 1] = need else wanted[need] = nil end
    end
    job = { entry = npc.entry, since = obs.tick, wanted = wanted, name = wb.creature_name(npc.entry) }
    m.job = job
    wb.log("errand: " .. table.concat(why, ", ") .. " at " .. (job.name or npc.entry))
  end
  local npc = m.npcs[job.entry]
  if not npc or npc.map ~= obs.map then m.job = nil return false end
  if obs.tick - job.since > 1600 then return give_up(obs, job, "took too long") end
  local unit
  for _, u in ipairs(obs.units) do
    if u.entry == job.entry and not u.dead then unit = u break end
  end
  if not unit or unit.distance > 4.5 then
    local how = travel.to(obs, unit or npc, unit and 4 or 6)
    if how == "stuck" then return give_up(obs, job, "cannot get there") end
    if how == "there" and not unit then return give_up(obs, job, "nobody there") end
    if how == "there" then wb.approach(unit.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if npc.teaches and job.wanted.train then return take_lesson(obs, job, unit) end
  if (npc.sells or npc.mends) and trade(obs, job, npc, unit, keep) then return true end
  -- Done here. What this one could not give is not asked for again at once.
  for need in pairs(job.wanted) do
    if need ~= "sell" and need ~= "repair" then m.cool[need] = obs.tick + 480 end
  end
  return finish(obs, job)
end

-- ---------------------------------------------------------------- eating and drinking

local function consuming(obs, wanted)
  for _, a in ipairs(obs.auras) do
    local s = not a.harmful and wb.spell(a.spell)
    for _, aura in ipairs(s and s.auras or {}) do
      if aura == wanted and (a.remaining or 0) > 0 and a.remaining <= 40 then return true end
    end
  end
  return false
end

function M.rest(obs)
  local m = state()
  if obs.in_combat or obs.dead or obs.ghost then m.resting = nil return false end
  local hp = obs.health / math.max(obs.max_health, 1)
  local mana = USES_MANA[obs.class] and obs.power_type == 0 and obs.power / math.max(obs.max_power, 1) or 1
  local r = m.resting
  if not r then
    if hp >= 0.6 and mana >= 0.35 then return false end
    r = { since = obs.tick }
    m.resting = r
  end
  if (hp >= 0.9 and mana >= 0.8) or obs.tick - r.since > 160 then m.resting = nil return false end
  if obs.moving then wb.stop() return true end
  if hp < 0.7 and mana > 0.4 and class.rest(obs) then return true end   -- a healer mends itself
  if obs.casting_spell then return true end
  for _, want in ipairs({ { "food", 84, hp < 0.9 }, { "drink", 85, mana < 0.8 } }) do
    local kind, aura, wanted = want[1], want[2], want[3]
    if wanted and not consuming(obs, aura) and not (r[kind] and obs.tick - r[kind] < 12) then
      for _, item in ipairs(obs.items) do
        if carried(item) and provision(item.entry) == kind and (item.required_level or 0) <= obs.level then
          r[kind], r.ate = obs.tick, true
          wb.use_item(item.guid)
          return true
        end
      end
    end
  end
  -- Nothing to eat: sit out only what makes the next fight unsafe.
  if not r.ate and hp >= 0.7 and mana >= 0.5 then m.resting = nil return false end
  return true
end

return M
