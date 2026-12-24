-- Training on the way, like water: a level past the last training and a
-- trainer of our class on the map, we learn what the purse bears, cheapest
-- first, keeping 20 silver; the level is kept (Degmir and Ragmir, the
-- parties' priests, learned nothing after level 18; Jaina, 2026-12-23).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local TR = "F130000AAA000001"
local learned
local function priest(level, money, trained, list, trainer_at)
  learned = {}
  base("Degmir", {
    services = function(flags, cls) return flags == 0x20 and cls == 5 and { { entry = 376, x = 30, y = 0, z = 0, distance = 30 } } or {} end,
    trainer_spells = function() return list end,
    learn = function(id) learned[#learned + 1] = id end,
  })
  if trained then kept = { trained = trained } end
  local camp = include("camp")
  memory.trained_at = nil
  local o = obs_of(50000, "0000000000000401", 5, { level = level, money = money, in_combat = false })
  if trainer_at then
    o.units[1] = { guid = TR, entry = 376, name = "High Priestess Laurena", hostile = false, dead = false, is_player = false, trainer = true,
                   x = trainer_at, y = 0, z = 0, distance = trainer_at, health = 100, max_health = 100 }
  end
  return camp, o
end
local LIST = { npc = TR, spells = { { spell = 2055, cost = 3000, state = "available", name = "Heal" },
                                    { spell = 6075, cost = 1500, state = "available", name = "Renew" },
                                    { spell = 2061, cost = 2500, state = "available", name = "Flash Heal" },
                                    { spell = 9999, cost = 100, state = "known", name = "Old" } } }

-- 1. Level 25, last trained at 18, the trainer beside us: learns what the purse bears, cheapest first, keeping 20 s.
local camp, o = priest(25, 6100, 18, LIST, 3)
expect(camp.untrained(o) and string.find(camp.short_kinds(o), "t", 1, true), "a level past the last training: short of it", camp.short_kinds(o))
local busy = camp.train(o)
expect(not busy and #learned == 2 and learned[1] == 6075 and learned[2] == 2061, "Renew and Flash Heal learned, cheapest first, Heal left for the reserve",
       table.concat(learned, ","))
expect(type(kept) == "table" and kept.trained == 18 and has("1 left for want of money") and not camp.untrained(o),
       "one left for want of money: not kept as trained, not asked again this trip", kept and tostring(kept.trained))
-- 1b. A purse for all of it: everything learned and the level kept.
camp, o = priest(25, 9100, 18, LIST, 3)
camp.train(o)
expect(#learned == 3 and type(kept) == "table" and kept.trained == 25 and has("trained at level 25"), "all learned: the level kept and said",
       kept and tostring(kept.trained))
-- 2. Trained at this level: not again.
camp, o = priest(25, 6100, 25, LIST, 3)
expect(not camp.untrained(o) and not string.find(camp.short_kinds(o), "t", 1, true) and not camp.train(o), "trained at this level: nothing",
       camp.short_kinds(o))
-- 3. The trainer 20 yards off: walked to first.
camp, o = priest(25, 6100, 18, LIST, 20)
expect(camp.train(o) == true and #learned == 0, "the trainer 20 yards off: going there", #learned)
-- 4. No trainer of our class in view: nothing here, still short for the trip.
camp, o = priest(25, 6100, 18, LIST, nil)
expect(not camp.train(o) and string.find(camp.short_kinds(o), "t", 1, true), "no trainer here: short, nothing done", camp.short_kinds(o))
-- 5. The trainer for the trip: within the yards from the smith.
expect(camp.trainer_for(o, 5, { x = 0, y = 0 }, 100) and not camp.trainer_for(o, 5, { x = 500, y = 0 }, 100), "the trainer near the smith found", "-")
-- 6. The party's healer: heals first, then shields, then the rest, each cheapest first (Jaina).
local HEALS = { [2055] = { effects = { 10, 0, 0 }, auras = { 0, 0, 0 } }, [6075] = { effects = { 6, 0, 0 }, auras = { 8, 0, 0 } },
                [600] = { effects = { 6, 0, 0 }, auras = { 69, 0, 0 } }, [8102] = { effects = { 2, 0, 0 }, auras = { 0, 0, 0 } },
                [7128] = { effects = { 6, 0, 0 }, auras = { 22, 0, 0 } } }
local HLIST = { npc = TR, spells = { { spell = 8102, cost = 600, state = "available", name = "Mind Blast" },
                                     { spell = 7128, cost = 700, state = "available", name = "Inner Fire" },
                                     { spell = 2055, cost = 1500, state = "available", name = "Heal" },
                                     { spell = 6075, cost = 1200, state = "available", name = "Renew" },
                                     { spell = 600, cost = 1000, state = "available", name = "Power Word: Shield" } } }
camp, o = priest(27, 5800, 18, HLIST, 3)
wb.spell = function(id) local h = HEALS[id] return h and { name = "x", effects = h.effects, points = { 0, 0, 0 }, auras = h.auras } or nil end
camp.role = "healer"
camp.train(o)
expect(table.concat(learned, ",") == "6075,2055,600", "the healer: Renew, Heal, then the shield; Mind Blast and Inner Fire left", table.concat(learned, ","))
camp, o = priest(27, 5800, 18, HLIST, 3)
wb.spell = function(id) local h = HEALS[id] return h and { name = "x", effects = h.effects, points = { 0, 0, 0 }, auras = h.auras } or nil end
camp.role = "damage"
camp.train(o)
expect(learned[1] == 8102 and learned[2] == 7128, "not the healer: cheapest first", table.concat(learned, ","))

-- 7. A kept value of another shape: trained once.
camp, o = priest(25, 6100, nil, LIST, 3)
kept = { trained = "x" }
expect(camp.untrained(o), "a kept value of another shape: trains", "-")
if bad > 0 then error("failed: " .. bad) end
