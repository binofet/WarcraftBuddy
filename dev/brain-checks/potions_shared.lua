-- Mana potions to the healer who has none (dungeon/share.lua; the Alliance
-- 62s, the Blood Furnace, 2026-12-25 23:12:06: the healer dry with none, six
-- Major Mana Potions in the tank's bags). Both sides run against one trade.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local TANK, PRIEST = "0000000000000300", "0000000000000301"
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
    item = function(e) return e == PAW and { class = 12, subclass = 0, quality = 1 } or e == GOO and { class = 15, subclass = 0, quality = 1 } or e == CLOTH and { class = 7, subclass = 5 } or (e == MAJOR or e == MINOR) and { class = 0, subclass = 1, use_spell = 17531, required_level = 49 } or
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
  for _, i in ipairs(s.bags) do o.items[#o.items + 1] = i end
  for g, other in pairs(sides) do
    if g ~= s.guid then
      o.party[#o.party + 1] = { name = other.name, guid = g, unit = 255, in_view = true, online = true, distance = opt.away or 5, x = opt.away or 5, y = 0, z = 0, health = 5000,
                                max_health = 5000, power = 6000, max_power = 6000, power_type = other.class == 1 and 1 or 0, level = 62, dead = false, is_leader = other.class == 1 }
    end
  end
  return o
end
local function count(s, entry) local n = 0 for _, i in ipairs(s.bags) do if i.entry == entry then n = n + i.count end end return n end
local function has(s, t) for _, l in ipairs(s.said) do if string.find(l, t, 1, true) then return true end end return false end
-- opt: tank, priest (potions held, as stacks), away, combat, ticks
local function scene(opt)
  world = {}
  local tank, priest = side("Ouldan", TANK, 1), side("Oulmir", PRIEST, 5)
  sides = { [TANK] = tank, [PRIEST] = priest }
  for i, n in ipairs(opt.tank or {}) do tank.bags[i] = { guid = "40000000000000a" .. i, entry = MAJOR, count = n, required_level = 49, use_spell = 17531 } end
  for i, n in ipairs(opt.priest or {}) do priest.bags[i] = { guid = "40000000000000b" .. i, entry = MAJOR, count = n, required_level = 49, use_spell = 17531 } end
  for i, n in ipairs(opt.minor or {}) do priest.bags[#priest.bags + 1] = { guid = "40000000000000d" .. i, entry = MINOR, count = n, required_level = 5, use_spell = 17531 } end
  for i, n in ipairs(opt.tank_minor or {}) do tank.bags[#tank.bags + 1] = { guid = "40000000000000e" .. i, entry = MINOR, count = n, required_level = 5, use_spell = 17531 } end
  priest.free = opt.free
  for i, e in ipairs(opt.carries or {}) do
    priest.bags[#priest.bags + 1] = { guid = "40000000000000c" .. i, entry = e, count = 5, quality = 1, sell_price = 92, inventory_type = 0, bag = 19, slot = i, name = e == PAW and "Small Furry Paw" or e == GOO and "Gelatinous Goo" or "Wool Cloth" }
  end
  load_side(tank) load_side(priest)
  if opt.memory then for k, v in pairs(opt.memory) do tank.memory[k] = v end end
  for tick = 5000, 5000 + (opt.ticks or 200) do
    for _, s in ipairs({ priest, tank }) do
      as(s, function() decide(obs_for(s, tick, opt)) end)
      local to = s == priest and tank or priest
      local told = s.told
      s.told = {}
      as(to, function() for _, text in ipairs(told) do if string.find(text, "^mp ") or string.find(text, "^hi ") then on_message(s.name, text) end end end)
    end
    local t = world.trade
    local come, go = 0, 0
    for _, i in ipairs(t and t.items or {}) do if i.from == TANK then come = come + 1 else go = go + 1 end end
    if t and t.yes[TANK] and t.yes[PRIEST] and come > (priest.free or 20) + go then   -- as the server: no room, the window shut
      world.trade, world.last, world.full = nil, "cancelled", (world.full or 0) + 1
    elseif t and t.yes[TANK] and t.yes[PRIEST] then
      for _, i in ipairs(t.items) do
        for n, h in ipairs(sides[i.from].bags) do
          if h.guid == i.guid then table.remove(sides[i.from].bags, n) table.insert(sides[i.from == TANK and PRIEST or TANK].bags, h) break end
        end
      end
      world.trade, world.last = nil, "complete"
    end
  end
  return tank, priest
end
local t, p = scene({ tank = { 6 } })
expect(count(p, MAJOR) == 6 and count(t, MAJOR) == 0 and t.asks == 1, "the healer has none, the tank six: handed over in one trade", count(p, MAJOR) .. " " .. t.asks .. " " .. table.concat(t.said, " | "))
expect(has(t, "6 mana potions to oulmir, who has 0") and has(t, "mana potions to oulmir: given"), "said, and said when given", table.concat(t.said, " | "))
expect(p.memory.water_got == nil, "no water came: the healer may ask the mage for that", p.memory.water_got)
t, p = scene({ tank = { 2, 2, 2, 2 } })
expect(count(p, MAJOR) == 6 and count(t, MAJOR) == 2, "stacks of two: three of them, and no more than she needs", count(p, MAJOR))
t, p = scene({ tank = { 6 }, priest = { 5 } })
expect(count(p, MAJOR) == 5 and t.asks == 0, "she has five: nothing", count(p, MAJOR))
t, p = scene({ tank = { 6 }, combat = true })
expect(t.asks == 0, "in a fight: nothing", t.asks)
t, p = scene({ tank = { 6 }, away = 20 })
expect(t.asks == 0, "twenty yards off: nobody walks for it", t.asks)
t, p = scene({})
expect(t.asks == 0, "none to give: nothing", t.asks)
t, p = scene({ tank = { 6 }, memory = { potion_gift = "x", potion_ask = 7 } })
expect(count(p, MAJOR) == 6, "memory of another shape: as fresh", count(p, MAJOR))
-- Full bags (dg4h's priest, 2026-12-26 01:03:33): a thing for the vendor goes back for each stack.
t, p = scene({ tank = { 2, 2 }, free = 1, carries = { CLOTH, PAW, GOO } })
expect(count(p, MAJOR) == 4 and count(t, GOO) == 5 and count(p, CLOTH) == 5 and count(p, PAW) == 5 and not world.full, "one slot free, two stacks: the goo handed back, both given, the quest thing kept",
       count(p, MAJOR) .. " " .. count(t, GOO) .. " full " .. tostring(world.full) .. " " .. table.concat(p.said, " | "))
t, p = scene({ tank = { 2, 2 }, free = 1, carries = { CLOTH } })
expect(count(p, MAJOR) == 2 and count(p, CLOTH) == 5 and not world.full, "nothing to hand back: as many stacks as there is room for", count(p, MAJOR) .. " full " .. tostring(world.full))
t, p = scene({ tank = { 2, 2 }, free = 1, carries = { GOO }, quests = { { id = 1, objectives = { { kind = "item", id = GOO, have = 5, need = 8 } } } } })
expect(count(p, MAJOR) == 2 and count(p, GOO) == 5 and not world.full, "a quest in the log collects it: not handed back", count(p, MAJOR) .. " " .. count(p, GOO))
t, p = scene({ tank = { 6 }, free = 0, carries = { CLOTH } })
expect(t.asks == 0 and has(t, "no mana potions to oulmir: no room"), "no room at all: no trade begun, and said", t.asks .. " " .. table.concat(t.said, " | "))
t, p = scene({ tank = { 6 }, free = 5, carries = { GOO } })
expect(count(p, MAJOR) == 6 and count(p, GOO) == 5, "room enough: nothing handed back", count(p, GOO))
-- Sixteen of the poorest kind (dga's Degmir, 2026-12-27 02:58:34).
t, p = scene({ tank = { 6 }, minor = { 16 } })
expect(count(p, MAJOR) == 6 and count(p, MINOR) == 16 and t.asks == 1, "sixteen Minor ones: better ones are given all the same, once", count(p, MAJOR) .. " asks " .. t.asks)
expect(has(t, "who has 16, but none so good"), "said", table.concat(t.said, " | "))
t, p = scene({ tank_minor = { 6 }, minor = { 16 }, ticks = 1000 })
expect(count(p, MINOR) == 16 and t.asks == 0, "the other has none better: nothing", count(p, MINOR))
t, p = scene({ tank = { 6 }, priest = { 2 }, minor = { 16 } })
expect(count(p, MAJOR) == 8, "two good ones and sixteen Minor: she gets more of the good", count(p, MAJOR))
t, p = scene({ tank = { 6 }, tank_minor = { 6 } })
expect(count(p, MAJOR) == 6 and count(p, MINOR) == 0, "the good ones first", count(p, MAJOR) .. " " .. count(p, MINOR))
REFUSE = true
t, p = scene({ tank = { 6 }, ticks = 1500 })
expect(t.asks == 4, "no window opens: four offers, then ten minutes without", t.asks)
REFUSE = nil
if bad > 0 then error("failed: " .. bad) end
