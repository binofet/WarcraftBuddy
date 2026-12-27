-- What the last boss leaves lies in a chest (instances.lua, `chest`): gone to and
-- opened before the way out. (Nazan, Hellfire Ramparts, 2026-12-27 08:03:06 to 08:05:37.)
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none, said = function() end, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(said, " | ") end
local BODY, sent, opened, used, stops, at, thrown = "f130002cff000083", {}, {}, 0, 0, 0, 0
-- All four bosses down, the leader eighteen yards from the chest.
local W, tick_now
local function run(who, ticks, o)
  W, tick_now = nil, 0
  said, sent, opened, used, stops, thrown = {}, {}, {}, 0, 0, 0
  local out, near_it = o.walking, false   -- on a walk begun before: a yard and three quarters a tick, away from the body
  for k in pairs(inc) do inc[k] = nil end
  local leads, x = who == "Ourdan", -1412
  wb = setmetatable({ name = who, log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    tell = function(n, t) if t == "atbody" then sent[#sent + 1] = n end return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, move_to = function() return true end, approach = function() x = x - 1.75 return true end,
    stop = function() stops = stops + 1 out, near_it = false, false end, destroy = function() thrown = thrown + 1 end,
    loot = function(g) opened[#opened + 1] = g end, use_item = function() used = used + 1 end, use_object = function(g) opened[#opened + 1] = g if not o.shut then W = tick_now end end,
    lock = function() return { id = 1634, ways = { { lock_type = 5, skill = 0 } } } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ramps")
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 5, at = 0, last_fight = 0, pulls = 35, kills = 30, boss_at = o.boss_at, taken_at = o.odd,
    down = { [17306] = true, [17308] = true, [17537] = true, [17536] = true } }
  memory.stop, memory.on_map, memory.arrived = 5, 543, 0
  for tick = 1, ticks do
    local t = 30000 + tick
    if out then x = x - 1.75 elseif near_it then x = x + 1.75 end
    local ob = { tick = t, time = t / 4, guid = "0000000000000156", map = 543, x = x, y = 1760, z = 82, facing = 0, health = 7000, max_health = 7000, power = 3000, max_power = 3000,
                 power_type = leads and 1 or 0, base_mana = 300, level = 65, class = leads and 1 or 5, money = 10000, free_slots = o.full and thrown == 0 and 0 or 20,
                 items = { { guid = "stone", entry = 6948, count = 1 }, o.junk and { guid = "junk", entry = 9308, name = "Grime", quality = 0, sell_price = 38, count = 2 } or nil }, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, quests = {},
                 in_combat = false, moving = (out or near_it) and true or false, move_remaining = 0, dead = false, ghost = false }
    memory.now = ob.time
    tick_now = tick
    if not o.none and not (W and tick > W + 2) then
      ob.objects[1] = { guid = "chest", entry = 185168, name = "Reinforced Fel Iron Chest", type = 3, flags = 0, ready = true, x = -1429.6, y = 1773.1, z = 82.1,
                        distance = math.sqrt((x + 1429.6) ^ 2 + 13.1 ^ 2) - (x < -1424 and 10 or 0) }
    end
    local n = 0
    for i, name in ipairs({ "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      if name ~= who then
        n = n + 1
        ob.party[n] = { name = name, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = x - 2, y = 1760, z = 82, health = 4000, max_health = 4000,
                        power = 3000, max_power = 3000, power_type = 0, level = 65, dead = false }
        on_message(name, string.format("hi 543 %s 0 0 0 1 0 0 - 0", i == 2 and "healer" or "dps"))
      end
    end
    if leads and o.word and tick <= o.word and tick % 4 == 1 then on_message("Ourmir", "atbody") end
    decide(ob)
  end
end

run("Ourdan", 100, {})
expect(#opened == 1 and has("done: the Reinforced Fel Iron Chest, opened"), "all bosses down: to the chest, opened once", #opened .. " " .. all())
expect(memory.phase ~= "leave", "and a last look round before the way out", tostring(memory.phase) .. " " .. all())
run("Ourdan", 400, {})
expect(memory.phase == "leave", "then out", tostring(memory.phase) .. " " .. all())
run("Ourdan", 400, { shut = true })
expect(#opened == 2 and memory.phase == "leave", "it stays after two openings: out", #opened .. " " .. tostring(memory.phase) .. " " .. all())
run("Ourdan", 200, { none = true })
expect(#opened == 0 and memory.phase == "leave", "no chest there: out", #opened .. " " .. tostring(memory.phase) .. " " .. all())
if bad > 0 then error("failed: " .. bad) end
