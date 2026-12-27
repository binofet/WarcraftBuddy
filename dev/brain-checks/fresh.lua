-- "fresh" to the leader, outside: the run under way ends, the party disbands
-- and forms again for a new copy (Thrall, 2026-12-24 14:20: dga's Gnomeregan
-- run wiped and no longer counted; the counting one needs a new copy).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, told, left, kept = {}, {}, 0, nil
local none = function() end
wb = setmetatable({
  name = "Degdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  tell = function(peer, text) told[#told + 1] = tostring(peer) .. ":" .. tostring(text) end,
  leave_party = function() left = left + 1 end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  approach = function() return true end, move_to = function() return true end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
on_input("instance gnomer")
memory.woke = "used"
memory.run = { n = 1, at = 100, stop = 2, down = {}, budget = {}, mana_by = {}, dry_by = { degsyn = 1208, degmir = 8 } }
memory.run.done = false
memory.stop = 3
on_input("fresh")
for tick = 1, 30 do
  decide({ tick = 1000 + tick, time = (1000 + tick) / 4, guid = "0000000000000401", map = 0, x = -4900, y = -950, z = 501, facing = 0,
           health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 29, class = 1, money = 10000, free_slots = 20,
           items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {},
           party = { { name = "Degmir", guid = "0000000000000402", unit = 0, in_view = false, online = true, distance = 6, x = -4905, y = -950, z = 501,
                       health = 900, max_health = 900, power = 100, max_power = 100, power_type = 0, level = 29, dead = false } },
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end end
expect(has("fresh start: the run ended") and memory.run.done and memory.run.at == nil and memory.stop == 1,
       "fresh: the run ended, back to stop 1, said", table.concat(said, " | "))
expect(left > 0 and memory.reset ~= nil, "fresh: the leader leaves the party, a new one formed after", "left " .. left)
expect(has("without water (who=seconds): degmir=2 degsyn=302"), "the run ends: whose the time without water was", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
