-- Back inside after a restart with nobody of ours: no pull in the ten minutes,
-- and none on the way out after them. (Jixdan, Zul'Farrak, 30 December 2026:
-- three of them thirty yards off, the door twenty-four.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ME = "0000000000000157"
local said, walked, struck
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
-- mate: one of ours beside us. on: the three are at us from this second on.
local function scene(seconds, mate, on)
  said, walked, struck = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Ragdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    uses = function() return {} end, auras = function() return {} end, sight = function() return true end, attack = function() struck = struck + 1 return true end,
    move_to = function(x, y) walked[#walked + 1] = { x, y } return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance zf")
  memory.woke, memory.inside, memory.shop, memory.on_map, memory.arrived = "used", true, false, 209, 0
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop = 1
  local pulled
  for t = 8000, 8000 + seconds * 4 do
    local o = { tick = t, time = t / 4, guid = ME, map = 209, x = 1233, y = 839, z = 9, facing = 0, health = 2900, max_health = 2900, power = 0, max_power = 1000, power_type = 1, base_mana = 0,
                level = 49, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = on and t >= on * 4 + 8000 or false,
                moving = false, move_remaining = 0, dead = false, ghost = false }
    if mate then
      o.party[1] = { name = "Ragbol", guid = "0000000000000404", in_view = true, online = true, distance = 3, x = 1230, y = 839, z = 9, health = 900, max_health = 900, power = 100, max_power = 100,
                     power_type = 3, level = 47, dead = false }
    end
    for i, p in ipairs({ { 1262, 845 }, { 1264, 838 }, { 1266, 842 } }) do
      o.units[i] = { guid = string.format("F1300016100000%02X", i), entry = 5648, name = "Sandfury Shadowcaster", hostile = true, dead = false, is_player = false, health = 3000, max_health = 3000, level = 44,
                     x = p[1], y = p[2], z = 9, distance = p[1] - 1233, unit_flags = o.in_combat and 0x80000 or 0, target = o.in_combat and ME or nil, targeting_me = o.in_combat, moving = false, faction = 37, facing = 0, bearing = 0 }
    end
    memory.now = o.time
    decide(o)
    if memory.phase == "pull" and not pulled then pulled = (t - 8000) / 4 end
  end
  return pulled
end
local pulled = scene(60, true)
expect(pulled, "one of ours beside us: the three are pulled (so the scene can pull)", table.concat(said, " | "))
pulled = scene(590)
expect(not pulled and has("no pull yet: nobody with us"), "alone: no pull in the ten minutes", tostring(pulled))
pulled = scene(700)
expect(has("no pull alone, we come out"), "ten minutes: we come out", said[#said])
expect(not pulled, "and nothing is pulled on the way", "pulled after " .. tostring(pulled) .. " s")
local last = walked[#walked]
expect(last and last[1] < 1233, "we walk to the door", last and last[1] .. " " .. last[2])
scene(640, false, 620)
expect(memory.fighting or struck > 0, "struck on the way out: fought", tostring(memory.phase))
if bad > 0 then error("failed: " .. bad) end
