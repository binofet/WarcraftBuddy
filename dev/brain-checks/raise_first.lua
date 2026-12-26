-- One of a class that raises the dead and has no such spell learns it before
-- all else: a shop round for that alone, the trainer its first stop (Nusbel, a priest of 27, one death and
-- no way back; Gnomeregan, 2026-12-26 01:48).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local said, learned, book, list, trainer = {}, {}, {}, nil, nil
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(said, " | ") end
local SMITH = { x = 40, y = 0, z = 0, entry = 1, name = "Smith" }
local function base(name)
  said, learned = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return { trained = 60 } end, keep = function() return true end,
    tell = function() return true end, spellbook = function() return book end, spell_count = function() return #book end,
    services = function(flag) if flag == 0x20 then return trainer and { trainer } or {} end return { SMITH } end, sellers = function() return {} end,
    spawns = function() return {} end, items = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, home = function() return 1, 0, 0 end, move_to = function() return true end,
    approach = function() return true end, uses = function() return {} end, trainer_spells = function() return list end, learn = function(id) learned[#learned + 1] = id end,
    spell = function(id) return { name = "x", effects = { 113 }, auras = {} } end,
    path = function(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end }, { __index = function() return none end })
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke, memory.run = "used", { n = 1, at = 1, done = true, down = {}, back = {} }
end
local SMITE, RAISE = { id = 585, name = "Smite", level = 1 }, { id = 2006, name = "Resurrection", level = 10 }
local function obs(t, class, money, units)
  local o = { tick = t, time = t / 4, guid = "0000000000000156", map = 0, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 100, max_power = 100,
              power_type = class == 1 and 1 or 0, base_mana = 0, level = 27, race = 1, class = class, money = money, free_slots = 20,
              items = { { entry = 6948, count = 1, name = "Hearthstone" } }, units = units or {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
              in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  memory.now = o.time
  return o
end
-- The healer itself.
trainer, book = { x = 200, y = 0, z = 0, entry = 376, name = "Trainer" }, { SMITE }
base("Nusbel")
local camp = include("camp")
expect(string.find(camp.start_lacks(obs(100, 5, 3098)), "v", 1, true), "a priest of 27 without Resurrection, trained at this level: said", camp.start_lacks(obs(100, 5, 3098)))
expect(not string.find(camp.start_lacks(obs(100, 5, 200)), "v", 1, true), "not with two silver", camp.start_lacks(obs(100, 5, 200)))
expect(not string.find(camp.start_lacks(obs(100, 8, 3098)), "v", 1, true), "not a mage", camp.start_lacks(obs(100, 8, 3098)))
local TR = "F130000000000099"
local at = { { guid = TR, entry = 376, trainer = true, dead = false, distance = 2, x = 2, y = 0, z = 0 } }
list = { npc = TR, spells = { { spell = 2061, name = "Flash Heal", state = "available", cost = 3000 }, { spell = 2006, name = "Resurrection", state = "available", cost = 300 } } }
camp.train(obs(101, 5, 3098, at)) camp.train(obs(102, 5, 3098, at))
expect(learned[1] == 2006 and #learned == 1, "30 silver: Resurrection first, below the money kept back", table.concat(learned, " "))
expect(not camp.no_raise(obs(103, 5, 3098, at)), "not again at once if it was not taught", all())
book = { SMITE, RAISE } base("Nusbel") camp = include("camp")
expect(not string.find(camp.start_lacks(obs(100, 5, 3098)), "v", 1, true), "known: nothing lacking", camp.start_lacks(obs(100, 5, 3098)))
-- The leader's round.
local function round(later)
  if not later then book = { SMITE } base("Guxdan") end
  for t = later and 40101 or 40001, later and 40104 or 40100 do
    local o = obs(t, 1, 10000)
    o.x = later or 0
    for i, n in ipairs({ "Nusbel", "Delzin", "Joxfay", "Bexhil" }) do
      local c = ({ 5, 8, 4, 3 })[i]
      o.units[i] = { guid = string.format("%016X", 0x400 + i), name = n, class = c, is_player = true, hostile = false, dead = false, distance = 3, x = 2, y = 0, z = 0, health = 9, max_health = 9 }
      o.party[i] = { name = n, guid = o.units[i].guid, unit = i, in_view = true, online = true, distance = 3, x = 2, y = 0, z = 0, health = 900, max_health = 900, power = 100,
                     max_power = 100, power_type = 1, level = 27, dead = false }
      memory.heard[string.lower(n)] = { time = o.time, map = 0, role = i == 1 and "healer" or "dps", close = true, start = i == 1 and "tv" or "-", short = i == 1 and "t" or "-", needs = i == 1 }
    end
    decide(o)
  end
end
round()
local sh = memory.shop
expect(type(sh) == "table" and sh.x == 200 and type(sh.after) == "table" and sh.after.x == 40 and type(sh.after.smith) == "table",
       "a round for it alone, the trainer before the smith", tostring(type(sh) == "table" and sh.x) .. " " .. tostring(memory.phase) .. all())
local near = { x = 20, y = 0, z = 0, entry = 3707, name = "Ken'jai" }
trainer = near
round()
expect(type(memory.shop) ~= "table" or memory.shop.x ~= 20, "a beginners' trainer teaches no such thing: not gone to", all())
trainer = { x = -900, y = 0, z = 0, entry = 376, name = "Trainer" }
round() round(-430)
expect(not string.find(all(), "made elsewhere", 1, true) and type(memory.shop) == "table" and memory.shop.x == -900, "half way to a trainer 900 yards off, the smith behind us: the list is kept", all())
if bad > 0 then error("failed: " .. bad) end
