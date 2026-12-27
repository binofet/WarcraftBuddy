-- A newcomer of the Horde given to a dungeon's five (world/horde.lua and
-- dungeon/chance.lua, both as they are): the tick, the words and the invitation
-- are the party's while it is on, its own memory and functions stay, and an
-- order to rest holds. As five_from_world.lua has it for the Alliance.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none, inc, said, told, store = function() end, {}, {}, {}, { bars = 1 }
local function load(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
    if not f then error("include: cannot read " .. n) end
    inc[n] = f() or true
  end
  return inc[n]
end
include = load
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
wb = setmetatable({ name = "Bob", log = function(t) said[#said + 1] = t end, tell = function(n, t) told[#told + 1] = n .. " " .. t end,
  kept = function() return copy(store) end, keep = function(k) store = copy(k) end, spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
  combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
  move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
local reads, count_kept = 0, wb.kept
wb.kept = function(...) reads = reads + 1 return count_kept(...) end
memory = {}
assert(loadfile(BRAINS .. "/world/horde.lua"))()
local d, m, i = decide, on_message, on_invite
local lived = 0
load("life").decide = function() lived = lived + 1 end
load("emotes").tick = none
load("rally").step = none
local function obs(t) return { tick = t, time = t / 4, guid = "0000000000000300", map = 1, x = -407, y = -2645, z = 96, facing = 0, health = 900, max_health = 900, power = 0, max_power = 1000,
  power_type = 1, base_mana = 300, level = 21, class = 1, race = 2, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, quests = {}, errands = {}, presses = {}, auras = {},
  objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false } end
decide(obs(1001))
expect(lived == 1, "alone: its own life", lived)
local freed = 0
wb.release = function() freed = freed + 1 end
local low = obs(1002) low.health = 1
decide(low)
expect(freed == 1 and lived == 2, "health 1 and alive by our client: a release asked for, and the tick goes on", freed .. " " .. lived)
decide(obs(1003))
expect(freed == 1 and memory.unreleased == nil, "well again: none asked", freed)
lived = 1
memory.travel = memory.travel or {}
memory.travel.homing = 1001
local cast = obs(1004) cast.casting_spell = 8690
decide(cast)
expect(lived == 1, "the hearthstone being cast: nothing else moves it", lived)
memory.travel.homing, lived = nil, 1
local chance = load("dungeon/chance")
decide(obs(1001))
reads = 0
for _ = 1, 200 do decide(obs(1001)) end
expect(reads <= 1, "with no run under way the kept file is not read every tick", reads .. " in 200 ticks")
lived = 1
local ok, why = chance.begin({ "bob", "ann", "cid", "dot", "eve" }, "wc")
expect(ok and chance.on(), "given to the Wailing Caverns' five", why)
memory.mark = 7
for t = 1002, 1040 do decide(obs(t)) end
expect(lived == 1, "the ticks are the party's", lived)
expect(chance.faults == nil or chance.faults == 0, "without a fault", chance.fault)
expect(memory.mark == 7 and memory.dungeon_memory and decide == d and on_message == m and on_invite == i, "its own memory and functions stand")
expect(store.bars == 1 and store.chance and store.chance.key == "wc", "kept for a restart, the rest of the store untouched")
local heard = 0
load("band").heard = function() heard = heard + 1 end
load("band").invited = function() heard = heard + 1 end
load("rally").heard = function() heard = heard + 1 end
on_message("ann", "world:hail") on_invite("Ann")
expect(heard == 0, "words and invitations are the party's too", heard)
memory.resting = true
local ticked = 0
local real = chance.tick
chance.tick = function(o) ticked = ticked + 1 return real(o) end
decide(obs(1041))
expect(ticked == 0 and lived == 1, "an order to rest holds", ticked .. " " .. lived)
memory.resting = nil
decide(obs(1042))
expect(ticked == 1, "and is over with 'go'", ticked)
-- A restart in the run: memory is empty, the party is on file and is found at the first asking. And with it gone from there, none.
memory = {}
expect(chance.on(), "after a restart the party is found in the kept file")
store.chance = nil
memory = {}
expect(not chance.on(), "and none when none is kept")
if bad > 0 then error(bad .. " wrong") end
