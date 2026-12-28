-- A warlock's Healthstone to the healer, then the tank (dungeon/share.lua; General Drakkisath, 2026-12-28
-- 01:22:17: the priest's one potion of the fight went on health). All sides run against one trade.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local TANK, PRIEST, LOCK = "0000000000000300", "0000000000000301", "0000000000000302"
local STONE, SHARD = 9421, 6265
local MAJOR, WATER, MINOR = 13444, 8079, 2455
local PAW, CLOTH, GOO = 5134, 2592, 3669
local world, sides   -- the open trade; what each holds

local function side(name, guid, class)
  local s = { name = name, guid = guid, class = class, said = {}, inc = {}, bags = {}, asks = 0, told = {} }
  s.include = function(n)
    if s.inc[n] == nil then s.inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return s.inc[n]
  end
  local function drop() world.trade = nil world.last = "cancelled" end
  s.wb = setmetatable({ name = name, log = function(t) s.said[#s.said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, uses = function() return {} end, services = function() return {} end,
    sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
    move_to = function() return true end, approach = function() return true end, path = function() return { length = 10, points = 2 } end,
    items = function() return s.bags end, item_name = function(e) return e == MAJOR and "Major Mana Potion" or e == MINOR and "Minor Mana Potion" or "Conjured Crystal Water" end,
    item = function(e) return e == STONE and { class = 0, subclass = 8, name = "Major Healthstone", use_spell = 11732, required_level = 48 } or e == PAW and { class = 12, subclass = 0, quality = 1 } or e == GOO and { class = 15, subclass = 0, quality = 1 } or e == CLOTH and { class = 7, subclass = 5 } or (e == MAJOR or e == MINOR) and { class = 0, subclass = 1, use_spell = 17531, required_level = 49 } or
                              e == WATER and { class = 0, subclass = 5, use_spell = 22734, required_level = 55 } or nil end,
    spell = function(id)
      return id == 17531 and { name = "Restore Mana", effects = { 30, 0, 0 }, points = { 1800, 0, 0 }, auras = { 0, 0, 0 } } or
             id == 22734 and { name = "Drink", effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { 85, 0, 0 } } or nil end,
    tell = function(to, text) s.told[#s.told + 1] = text end,
    trade_ask = function(g) s.asks = s.asks + 1 if REFUSE then return true end world.trade = { by = s.guid, to = g, stage = "asked", items = {}, yes = {} } return true end,
    trade_agree = function() world.trade.stage = "open" return true end,
    trade_put = function(g) table.insert(world.trade.items, { guid = g, from = s.guid }) world.trade.yes = {} return true end,   -- a change takes both words back
    trade_accept = function() world.trade.yes[s.guid] = true return true end,
    trade_cancel = drop, trade_last = function() return world.last end,
    trade = function()
      local t = world.trade
      if not t or (t.by ~= s.guid and t.to ~= s.guid) then return nil end
      local other = t.by == s.guid and t.to or t.by
      local r = { with = other, stage = t.stage == "open" and "open" or t.by == s.guid and "asking" or "asked", they_accepted = t.yes[other] == true,
                  we_accepted = t.yes[s.guid] == true, their_items = {}, our_items = {} }
      for _, i in ipairs(t.items) do
        for _, h in ipairs(sides[i.from].bags) do
          if h.guid == i.guid then table.insert(i.from == s.guid and r.our_items or r.their_items, { entry = h.entry, count = h.count, slot = 0, enchant = 0 }) end
        end
      end
      return r
    end }, { __index = function() return none end })
  return s
end
local function as(s, f)
  include, wb, memory = s.include, s.wb, s.memory or {}
  if s.funcs then decide, on_message = s.funcs[1], s.funcs[2] end
  local r = f()
  s.memory = memory
  return r
end
local function load_side(s)
  as(s, function()
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    on_input("instance bf")
    memory.woke, memory.inside, memory.on_map, memory.arrived, memory.phase = "used", true, 542, 0, "ready"
    s.funcs = { decide, on_message }
  end)
end
local function obs_for(s, tick, opt)
  local o = { tick = tick, time = tick / 4, guid = s.guid, map = 542, x = 0, y = 0, z = 0, facing = 0, health = 5000, max_health = 5000, power = s.class == 1 and 0 or 6000,
              max_power = s.class == 1 and 1000 or 6000, power_type = s.class == 1 and 1 or 0, base_mana = 1300, level = 62, class = s.class, money = 900000, free_slots = s.free or 20,
              items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = opt.combat == true, moving = false, move_remaining = 0,
              dead = false, ghost = false, quests = opt.quests }
  for n, i in ipairs(s.bags) do if n <= 64 then o.items[n] = i end end   -- as the client: 64 and no more
  for _, g in ipairs({ TANK, PRIEST, LOCK }) do
    local other = sides[g]
    if g ~= s.guid then
      o.units[#o.units + 1] = { guid = g, name = other.name, class = other.class, is_player = true, hostile = false, distance = 5, x = 5, y = 0, z = 0, health = 5000, max_health = 5000, level = 62 }
      o.party[#o.party + 1] = { name = other.name, guid = g, unit = #o.units, in_view = true, online = true, distance = opt.away or 5, x = opt.away or 5, y = 0, z = 0, health = 5000,
                                max_health = 5000, power = 6000, max_power = 6000, power_type = other.class == 1 and 1 or 0, level = s.level_of and s.level_of[g] or 62, dead = false, is_leader = other.class == 1 }
    end
  end
  return o
end
local function count(s, entry) local n = 0 for _, i in ipairs(s.bags) do if i.entry == entry then n = n + i.count end end return n end
local function has(s, t) for _, l in ipairs(s.said) do if string.find(l, t, 1, true) then return true end end return false end
-- opt: stones and shards of the warlock, priest_stone, tank_stone, away, combat, level (of both others)
local function scene(opt)
  world = {}
  local tank, priest, lock = side((opt.five or "Oul") .. "dan", TANK, 1), side((opt.five or "Oul") .. "mir", PRIEST, 5), side((opt.five or "Oul") .. "bel", LOCK, 9)
  sides = { [TANK] = tank, [PRIEST] = priest, [LOCK] = lock }
  local function put(s, entry, n) for i = 1, n or 0 do s.bags[#s.bags + 1] = { guid = string.format("4%s%07x%03x", string.sub(s.guid, -3), entry, i), entry = entry, count = 1, required_level = entry == MAJOR and 49 or nil, use_spell = entry == MAJOR and 17531 or nil, bag = 19, slot = #s.bags } end end
  put(lock, 2592, opt.full) put(lock, 13444, opt.lock_potions)
  put(lock, STONE, opt.stones or 1) put(lock, SHARD, opt.shards or 0) put(priest, STONE, opt.priest_stone) put(tank, STONE, opt.tank_stone)
  priest.free = opt.free
  if opt.level then lock.level_of = { [TANK] = opt.level, [PRIEST] = opt.level } end
  local all = { priest, tank, lock }
  for _, s in ipairs(all) do load_side(s) end
  if opt.memory then for k, v in pairs(opt.memory) do lock.memory[k] = v end end
  for tick = 5000, 5000 + (opt.ticks or 200) do
    for _, s in ipairs(all) do
      as(s, function() decide(obs_for(s, tick, opt)) end)
      local told = s.told
      s.told = {}
      for _, to in ipairs(all) do
        if to ~= s then as(to, function() for _, text in ipairs(told) do if string.find(text, "^stone ") or string.find(text, "^mp ") or string.find(text, "^hi ") then on_message(s.name, text) end end end) end
      end
    end
    local t = world.trade
    if t and t.yes[t.by] and t.yes[t.to] then
      for _, i in ipairs(t.items) do
        for n, h in ipairs(sides[i.from].bags) do
          if h.guid == i.guid then table.remove(sides[i.from].bags, n) table.insert(sides[i.from == t.by and t.to or t.by].bags, h) break end
        end
      end
      world.trade, world.last = nil, "complete"
      if opt.again then put(lock, STONE, 1) end
    end
  end
  return tank, priest, lock
end
local t, p, l = scene({ shards = 2 })
expect(count(p, STONE) == 1 and count(t, STONE) == 0 and count(l, STONE) == 0 and l.asks == 1, "one stone: the healer has it", count(p, STONE) .. " " .. count(t, STONE) .. " asks " .. l.asks .. " " .. table.concat(l.said, " | "))
expect(has(l, "a Healthstone to oulmir, the healer") and has(l, "a Healthstone to oulmir: given"), "said, and said when given", table.concat(l.said, " | "))
expect(p.memory.water_got == nil, "no water came: the healer may ask the mage for that", p.memory.water_got)
t, p, l = scene({ shards = 2, again = true, ticks = 600 })
expect(count(p, STONE) == 1 and count(t, STONE) == 1 and count(l, STONE) == 1 and l.asks == 2, "the next made: the tank has it, and the third stays", count(p, STONE) .. " " .. count(t, STONE) .. " asks " .. l.asks)
t, p, l = scene({ priest_stone = 1, shards = 1 })
expect(count(p, STONE) == 1 and count(t, STONE) == 1, "the healer has one: the tank", count(t, STONE))
t, p, l = scene({ priest_stone = 1 })
expect(count(t, STONE) == 0 and l.asks == 0, "no shard for the next: not to the tank", l.asks)
t, p, l = scene({})
expect(count(p, STONE) == 1, "no shard for the next: to the healer all the same", count(p, STONE))
t, p, l = scene({ stones = 0, shards = 2 })
expect(l.asks == 0, "none to give: nothing", l.asks)
t, p, l = scene({ shards = 2, combat = true })
expect(l.asks == 0, "in a fight: nothing", l.asks)
t, p, l = scene({ shards = 2, away = 20 })
expect(l.asks == 0, "twenty yards off: nobody walks for it", l.asks)
t, p, l = scene({ shards = 2, level = 40 })
expect(l.asks == 0, "too low for that stone: nothing", l.asks)
t, p, l = scene({ shards = 2, free = 0, priest_stone = 0, tank_stone = 1 })
expect(l.asks == 0, "no room for it: not asked for", l.asks)
t, p, l = scene({ shards = 2, memory = { stone_ask = 7, potion_gift = "x" } })
expect(count(p, STONE) == 1, "memory of another shape: as fresh", count(p, STONE))
-- One of the raid's fives (`raid = true` in instances.lua), Vendan's own.
t, p, l = scene({ five = "Ven", shards = 2, again = true, ticks = 600 })
expect(count(p, STONE) == 1 and count(t, STONE) == 1, "a raid's five: healer and tank have theirs too", count(p, STONE) .. " " .. count(t, STONE) .. " asks " .. l.asks)
t, p, l = scene({ stones = 0, lock_potions = 3 })
expect(count(p, 13444) == 3, "another five: the warlock's mana potions are handed over, as before", count(p, 13444))
t, p, l = scene({ five = "Ven", stones = 0, lock_potions = 3 })
expect(l.asks == 0 and count(p, 13444) == 0, "a raid's five: no mana potions are handed over", l.asks)
t, p, l = scene({ five = "Ven", shards = 2, free = 0, tank_stone = 1 })
expect(l.asks == 0, "a raid's five, no slot free: not asked for", l.asks)
t, p, l = scene({ priest_stone = 1, full = 70, shards = 1 })
expect(count(t, STONE) == 1, "stone and shard behind the 64th thing held: found", count(t, STONE))
if bad > 0 then error("failed: " .. bad) end
