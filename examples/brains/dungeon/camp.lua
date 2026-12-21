-- Between fights: loot, eat and drink, mend each other, and come back from
-- the dead. Each function returns true when it used the tick.
local class = include("class")
local M = {}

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
  local at = memory.camp_at[id]
  if at and obs.tick >= at and obs.tick - at < 8 then return false end
  local f = wb.spell(id)
  local price = f.cost + f.cost_percent * obs.base_mana / 100
  if price > 0 and (f.power_type ~= obs.power_type or price > obs.power) then return false end
  if f.cast_time > 0 and obs.moving then wb.stop() return true end
  memory.camp_at[id] = obs.tick
  if guid then wb.cast(id, guid) else wb.cast(id) end
  return true
end

function M.aura(guid, name)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.name == name then return a end
  end
end

-- Whether a body lies where fetching it would wake somebody.
local function guarded(obs, body)
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and not unit.is_player and unit.health > 1 and
       (unit.x - body.x) ^ 2 + (unit.y - body.y) ^ 2 < 20 ^ 2 and math.abs(unit.z - body.z) < 10 then return true end
  end
  return false
end

function M.loot(obs)
  if obs.in_combat or obs.free_slots == 0 then return false end
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then return true end
  memory.looted = memory.looted or {}
  for _, unit in ipairs(obs.units) do
    local at = memory.looted[unit.guid]
    if unit.lootable and unit.dead and unit.distance < 30 and not (at and obs.tick >= at and obs.tick - at < 240) and not guarded(obs, unit) then
      if unit.distance > 4 then
        if not obs.moving then
          if not wb.approach(unit.guid, 2) then memory.looted[unit.guid] = obs.tick end
        end
      elseif obs.moving then
        wb.stop()
      else
        memory.looted[unit.guid] = obs.tick
        wb.loot(unit.guid)
      end
      return true
    end
  end
  return false
end

-- What a consumable restores, by the auras of its use: 84 health, 85 mana.
local function restores(item, aura)
  local info = item.use_spell and wb.item(item.entry)
  if not info or info.class ~= 0 or info.subclass ~= 5 then return false end
  local f = wb.spell(item.use_spell)
  return f ~= nil and (f.auras[1] == aura or f.auras[2] == aura)
end

local function stock(obs, aura)
  local n, one = 0, nil
  for _, item in ipairs(obs.items) do
    if (item.required_level or 0) <= obs.level and restores(item, aura) then n, one = n + item.count, item end
  end
  return n, one
end

-- Sits down to food or water when low; stays down until full or disturbed.
-- `full`: a hard fight is next, so top up what is only a little down.
function M.consume(obs, full)
  if obs.in_combat then return false end
  local mana = obs.power_type == 0 and obs.power / math.max(obs.max_power, 1) or 1
  local hp = obs.health / math.max(obs.max_health, 1)
  if M.aura(obs.guid, "Drink") and mana < 0.98 then return true end
  if M.aura(obs.guid, "Food") and hp < 0.98 then return true end
  if memory.ate and obs.tick >= memory.ate and obs.tick - memory.ate < 16 then return false end
  local _, item
  if mana < (full and 0.92 or 0.72) then _, item = stock(obs, 85) end
  if not item and hp < (full and 0.9 or 0.6) then _, item = stock(obs, 84) end
  if not item then return false end
  if obs.moving then wb.stop() return true end
  memory.ate = obs.tick
  wb.use_item(item.guid)
  return true
end

-- Buffs on the others, topping up the wounded, water for ourselves.
local GIFTS = { [5] = "Power Word: Fortitude", [8] = "Arcane Intellect", [11] = "Mark of the Wild" }
function M.care(obs, role)
  if obs.in_combat then return false end
  if role == "healer" and obs.power > obs.max_power * 0.25 then
    local worst, least = nil, 0.85
    if obs.health / obs.max_health < least then worst, least = obs, obs.health / obs.max_health end
    for _, m in ipairs(obs.party) do
      if m.in_view and not m.dead and m.max_health > 0 and m.distance < 35 and m.health / m.max_health < least then
        worst, least = m, m.health / m.max_health
      end
    end
    if worst then
      for _, name in ipairs({ "Heal", "Lesser Heal", "Holy Light" }) do
        if M.press(obs, name, worst.guid) then return true end
      end
    end
  end
  local gift = GIFTS[obs.class]
  if gift and M.known(gift) then
    memory.given = memory.given or {}
    for _, m in ipairs(obs.party) do
      local at = memory.given[m.guid]
      if m.in_view and not m.dead and m.distance < 28 and not (at and obs.tick >= at and obs.tick - at < 240) and
         not (gift == "Arcane Intellect" and m.power_type ~= 0) and not M.aura(m.guid, gift) and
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
  if obs.in_combat then return false end
  local sword, shield
  for _, item in ipairs(obs.items) do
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
  if obs.in_combat or obs.tick % 8 ~= 0 then return false end
  local on = {}
  for _, item in ipairs(obs.items) do if item.worn then on[item.slot] = item end end
  local two_hander = on[15] and on[15].inventory_type == 17
  memory.dressed = memory.dressed or {}
  for _, item in ipairs(obs.items) do
    local slots = not item.worn and WORN[item.inventory_type or 0]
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
  if obs.in_combat or obs.tick % 8 ~= 3 then return false end
  -- The room in a quiver is no room: with one on, only the backpack counts.
  local free, packed, quiver = obs.free_slots, 0, false
  for _, item in ipairs(obs.items) do
    if item.bag == 255 and item.slot >= 23 and item.slot <= 38 then packed = packed + 1 end
    if item.inventory_type == 18 and item.bag == 255 and item.slot < 23 then
      local info = wb.item(item.entry)
      if info and info.class == 11 then quiver = true end
    end
  end
  if quiver then free = math.min(free, 16 - packed) end
  memory.dressed = memory.dressed or {}
  for _, item in ipairs(obs.items) do
    local at = memory.dressed[item.guid]
    if not item.worn and not (at and obs.tick >= at and obs.tick - at < 240) then
      local kind = item.inventory_type or 0
      if kind == 18 and not (item.bag == 255 and item.slot < 23) then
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
-- Never food, water, bags, ammunition, quest things or what we cannot wear yet.
local SELLS = { [2] = true, [4] = true, [7] = true, [9] = true, [15] = true }
local function goods(obs)
  for _, item in ipairs(obs.items) do
    if not item.worn and (item.sell_price or 0) > 0 and (item.required_level or 0) <= obs.level and item.inventory_type ~= 18 then
      local info = wb.item(item.entry)
      if info and SELLS[info.class] then return item end
    end
  end
end

local function wear(obs)
  local have, full = 0, 0
  for _, item in ipairs(obs.items) do
    if item.worn and (item.max_durability or 0) > 0 then
      have, full = have + item.durability, full + item.max_durability
    end
  end
  return full > 0 and have / full or 1
end

-- Whether a visit to a smith is due: worn gear, or bags nearly full.
function M.needs(obs)
  local at = memory.traded
  if at and obs.tick >= at and obs.tick - at < 2400 then return false end
  return wear(obs) < 0.7 or (obs.free_slots < 5 and goods(obs) ~= nil)
end

-- With a smith at hand who also buys: sell, then mend. True while at it.
local SMITH = 4096
function M.trade(obs)
  if obs.in_combat or not M.needs(obs) and not memory.trading then return false end
  if not memory.smiths or obs.tick % 40 == 0 or memory.smiths.map ~= obs.map then
    memory.smiths = { map = obs.map }
    for _, p in ipairs(wb.services and wb.services(SMITH, 0, 6) or {}) do memory.smiths[p.entry] = true end
  end
  local smith
  for _, unit in ipairs(obs.units) do
    if memory.smiths[unit.entry] and not unit.hostile and not unit.dead and unit.distance < 30 and
       (not smith or unit.distance < smith.distance) then smith = unit end
  end
  if not smith then memory.trading = nil return false end
  local t = memory.trading or { tick = obs.tick }
  memory.trading = t
  local function done() memory.trading, memory.traded = nil, obs.tick end
  if obs.tick - t.tick > 480 or obs.tick < t.tick then done() return false end
  if smith.distance > 4 then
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
  wb.repair(smith.guid)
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

-- Drinks by the level they ask for, best first.
local DRINKS = { { 45, 8766 }, { 35, 1645 }, { 25, 1708 }, { 15, 1205 }, { 5, 1179 }, { 1, 159 } }

-- Whether we live on mana, have little to drink and the money for more.
function M.thirsty(obs)
  local at = memory.drew
  if at and obs.tick >= at and obs.tick - at < 2400 then return false end
  return obs.power_type == 0 and (obs.money or 0) > 500 and (stock(obs, 85)) < 20
end

-- The best drink for our level that somebody sells within `yards` of a place.
function M.well(obs, place, yards)
  for _, d in ipairs(DRINKS) do
    if d[1] <= obs.level then
      for _, p in ipairs(wb.sellers and wb.sellers(d[2], 6) or {}) do
        if (p.x - place.x) ^ 2 + (p.y - place.y) ^ 2 < yards * yards then return p, d[2] end
      end
    end
  end
end

-- Buys water from who sells it here, up to forty. True while at it.
function M.draw(obs)
  if obs.in_combat or not (M.thirsty(obs) or memory.drawing) then return false end
  local t = memory.drawing or { tick = obs.tick, n = 0 }
  local place, drink = t.place, t.drink
  if not place then place, drink = M.well(obs, obs, 40) t.place, t.drink = place, drink end
  if not place then return false end
  memory.drawing = t
  local function done() memory.drawing, memory.drew = nil, obs.tick return false end
  if obs.tick - t.tick > 320 or obs.tick < t.tick then return done() end
  local seller
  for _, unit in ipairs(obs.units) do if unit.entry == place.entry and not unit.dead then seller = unit end end
  if not seller then
    if not obs.moving then wb.move_to(place.x, place.y, place.z) end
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
    if t.asked > 3 then return done() end
    wb.vendor(seller.guid)
    return true
  end
  t.n = t.n + 1
  if t.n > 12 or obs.free_slots == 0 or (obs.money or 0) < 500 or (stock(obs, 85)) >= 40 then return done() end
  wb.buy(drink, 1)
  return true
end

function M.busy(obs) return pending(obs) end

return M
