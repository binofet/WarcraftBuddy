-- dungeon/camp.lua, water from the party's mage: a trade that ended with the
-- mage's water put and accepted, and none come, found no room in our bags.
-- Not asked again until more slots are free, or ten minutes (dg4h before the
-- Wailing Caverns 2026-12-25 00:09-00:14: seven asks, each "trade ended:
-- status 12, inventory result 4", one or two slots free).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local asks, said, TRADE, LAST = 0, {}, nil, nil
wb = setmetatable({
  log = function(s) said[#said + 1] = s end,
  items = function() return {} end, item = function() return nil end, spell = function() return nil end, spellbook = function() return {} end,
  spell_count = function() return 0 end, cooldown = function() return 0 end,
  trade = function() return TRADE end, trade_last = function() return LAST end,
  trade_ask = function() asks = asks + 1 return true end, trade_accept = function() return true end,
}, { __index = function() return none end })
memory = {}
local camp = include("camp")
local MAGE, ME = "0000000000000402", "0000000000000401"
local function obs(tick, free)
  return { tick = tick, time = tick / 4, guid = ME, map = 1, x = 0, y = 0, z = 0, level = 21, class = 5, power_type = 0, power = 300, max_power = 1000,
           health = 500, max_health = 500, in_combat = false, moving = false, dead = false, ghost = false, free_slots = free, money = 196,
           items = {}, auras = {}, objects = {}, presses = {},
           units = { { guid = MAGE, class = 8, level = 21, distance = 5, x = 5, y = 0, z = 0, hostile = false, dead = false } },
           party = { { guid = MAGE, name = "Bonzin", unit = 1, in_view = true, online = true, dead = false, distance = 5, level = 21 } } }
end
-- 1. Dry, a mage beside us, room for it: asked.
for t = 1, 80 do camp.consume(obs(1000 + t, 2)) end
expect(asks >= 1, "dry with a mage beside us: asked", asks)
-- 2. The window open, the mage accepted; then it ended, not complete.
TRADE = { with = MAGE, stage = "open", they_accepted = true, we_accepted = false }
camp.hand(obs(1100, 2))
TRADE, LAST = nil, "cancelled"
camp.hand(obs(1101, 2))
local line
for _, s in ipairs(said) do if string.find(s, "no room for water, 2 free slots", 1, true) then line = s end end
expect(line and type(memory.water_full) == "table" and memory.water_full.free == 2, "ended after the mage accepted, no water: no room, said", table.concat(said, " | "))
-- 3. The same free slots: not asked again, for ten minutes.
asks, memory.water_tries = 0, nil
for t = 1, 2000 do camp.consume(obs(1101 + t, 2)) end
expect(asks == 0, "the same free slots: not asked again", asks)
-- 4. More room: asked again.
for t = 1, 80 do camp.consume(obs(3200 + t, 4)) end
expect(asks >= 1, "more free slots: asked again", asks)
-- 5. Or ten minutes on with the same room.
asks, memory.water_tries = 0, nil
memory.water_full = { free = 2, at = 4000 }
for t = 1, 80 do camp.consume(obs(4000 + 2400 + t, 2)) end
expect(asks >= 1, "ten minutes on: asked again", asks)
-- 6. A value of another shape (memory outlives a reload): no error, asked.
asks, memory.water_tries, memory.water_full = 0, nil, true
local ok, err = pcall(function() for t = 1, 80 do camp.consume(obs(7000 + t, 2)) end end)
expect(ok and asks >= 1, "water_full of another shape: no error, asked", tostring(err) .. " " .. asks)
-- 7. A trade that completed: no "no room".
memory.water_full = nil
TRADE = { with = MAGE, stage = "open", they_accepted = true, we_accepted = true }
camp.hand(obs(7200, 2))
TRADE, LAST = nil, "complete"
camp.hand(obs(7201, 2))
expect(memory.water_full == nil and memory.water_got == 7201, "a trade that completed: water came, nothing about room", tostring(memory.water_full))
if bad > 0 then error("failed: " .. bad) end
