-- The party does not leave while one of us is on the way to open the last boss's
-- body. (Bazzalan, Ragefire Chasm, 2026-12-26 21:42:40 to 21:42:51: the priest
-- 19 yards from it when the stone took all five home; never looted.)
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
-- `who` stands there; o.word: ticks in which the priest says it is at the body.
local function run(who, ticks, o)
  said, sent, opened, used, stops, thrown = {}, {}, {}, 0, 0, 0
  local out, near_it = o.walking, false   -- on a walk begun before: a yard and three quarters a tick, away from the body
  for k in pairs(inc) do inc[k] = nil end
  local leads, x = who == "Ourdan", 143
  wb = setmetatable({ name = who, log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    tell = function(n, t) if t == "atbody" then sent[#sent + 1] = n end return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, move_to = function() return true end, approach = function() if o.no_way then return false, "no way" end if o.walking then near_it = true else x = x + 1.75 end return true end,
    stop = function() stops = stops + 1 out, near_it = false, false end, destroy = function() thrown = thrown + 1 end,
    loot = function(g) opened[#opened + 1] = g end, use_item = function() used = used + 1 end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ubog")
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 5, at = 0, last_fight = 0, pulls = 35, kills = 30, boss_at = o.boss_at, taken_at = o.odd,
    down = { [17770] = true, [18105] = true, [17826] = true, [17882] = true } }
  memory.stop, memory.on_map, memory.arrived = 7, 546, 0
  for tick = 1, ticks do
    local t = 30000 + tick
    if out then x = x - 1.75 elseif near_it then x = x + 1.75 end
    local ob = { tick = t, time = t / 4, guid = "0000000000000156", map = 546, x = x, y = 9, z = 27, facing = 0, health = 7000, max_health = 7000, power = 3000, max_power = 3000,
                 power_type = leads and 1 or 0, base_mana = 300, level = 65, class = leads and 1 or 5, money = 10000, free_slots = o.full and thrown == 0 and 0 or 20,
                 items = { { guid = "stone", entry = 6948, count = 1 }, o.junk and { guid = "junk", entry = 9308, name = "Grime", quality = 0, sell_price = 38, count = 2 } or nil }, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, quests = {},
                 in_combat = false, moving = (out or near_it) and true or false, move_remaining = 0, dead = false, ghost = false }
    memory.now = ob.time
    ob.units[1] = { guid = BODY, entry = 17882, name = "The Black Stalker", hostile = true, dead = true, is_player = false, health = 0, max_health = 100000, level = 65,
                    x = 143 + (o.far or 19), y = 9, z = 27, distance = 143 + (o.far or 19) - x, unit_flags = 0, moving = false, facing = 0, lootable = o.ours and #opened == 0 or false }
    local n = 0
    for i, name in ipairs({ "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      if name ~= who then
        n = n + 1
        ob.party[n] = { name = name, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = 141, y = 9, z = 27, health = 4000, max_health = 4000,
                        power = 3000, max_power = 3000, power_type = 0, level = 65, dead = false }
        on_message(name, string.format("hi 546 %s 0 0 0 1 0 0 - 0", i == 2 and "healer" or "dps"))
      end
    end
    if leads and o.word and tick <= o.word and tick % 4 == 1 then on_message("Ourmir", "atbody") end
    decide(ob)
  end
end

run("Ourdan", 40, { word = 40 })
expect(memory.phase ~= "leave" and used == 0 and has("one of us is opening the last body"), "the priest is on the way to it: not out", tostring(memory.phase) .. " " .. used .. " " .. all())
run("Ourdan", 80, { word = 20 })
expect(memory.phase == "ready" and used == 0 and has("we stay half a minute"), "its word has ended: stays, for the film's end", tostring(memory.phase) .. " " .. all())
run("Ourdan", 160, { word = 20 })
expect(memory.phase == "leave", "half a minute after that: out", tostring(memory.phase) .. " " .. all())
run("Ourdan", 40, {})
expect(memory.phase == "leave" and not has("opening the last body"), "nobody at it: out at once, as before", tostring(memory.phase) .. " " .. all())
run("Ourdan", 6, { ours = true })
expect(memory.phase ~= "leave" and used == 0, "the leader's own to open: gone to first", tostring(memory.phase) .. " " .. all())
run("Ourdan", 12, { ours = true, far = 3 })
expect(#opened == 1, "and opened", all())
run("Ourdan", 200, { ours = true, no_way = true })
expect(memory.phase == "leave", "no way to it: given up, and out", tostring(memory.phase) .. " " .. all())
run("Ourdan", 40, { ours = true, full = true })
expect(memory.phase == "leave", "no place in the bags: not waited for", tostring(memory.phase) .. " " .. all())
run("Ourmir", 12, { ours = true })
expect(#sent >= 2 and sent[1]:lower() == "ourdan", "the priest whose turn it is tells the leader, each second", #sent .. " " .. all() .. tostring(memory.looted and memory.looted[BODY]))
run("Ourmir", 1, { ours = true })
expect(#sent == 1, "at once: the leader decides within a second of the death", #sent)
run("Ourmir", 12, {})
expect(#sent == 0, "not its turn: no word", #sent)
-- On the way out already when the body is seen to be ours (Archaedas, 22:07:32).
run("Ourmir", 60, { ours = true, far = 7, walking = true })
expect(stops > 0 and #opened == 1, "the priest walks out already: stops, goes to it and opens it", stops .. " stops, opened " .. #opened)
run("Ourdan", 12, { word = 12, walking = true })
expect(stops > 0, "the leader walks out already and hears the word: stands", stops)
run("Ourmir", 1, { ours = true, full = true, junk = true })
expect(#sent == 1, "bags full, and room can be made: told", #sent)
run("Ourmir", 1, { ours = true, full = true })
expect(#sent == 0, "bags full and nothing that may go: not told", #sent)
run("Ourdan", 100, { boss_at = 7500 })
expect(memory.phase == "ready" and used == 0, "he fell a moment ago and left nothing: stays all the same", tostring(memory.phase) .. " " .. all())
run("Ourdan", 130, { boss_at = 7500 })
expect(memory.phase == "leave", "half a minute after he fell: out", tostring(memory.phase) .. " " .. all())
run("Ourdan", 40, { boss_at = 7000 })
expect(memory.phase == "leave" and not has("half a minute"), "he fell long ago: out at once", tostring(memory.phase) .. " " .. all())
run("Ourdan", 40, { boss_at = 9000000, odd = "x" })
expect(memory.phase == "leave", "a time from before a restart, and an odd shape: out, no error", tostring(memory.phase) .. " " .. all())
if bad > 0 then error("failed: " .. bad) end
