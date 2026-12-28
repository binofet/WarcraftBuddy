-- The run done: home by the hearthstone, all five or none (home_after.lua). Uther's
-- wishes: "run N end" as before, and the last body opened first. (The Lower Spire,
-- 2026-12-28: 20 to 31 minutes and 24 to 30 fights on foot to the door.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, told, moves, used, cancelled, opened, thrown
local function all() return "used " .. tostring(used) .. " moves " .. moves .. " | " .. table.concat(said, " | ") end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function count(t) local n = 0 for _, s in ipairs(told) do if string.find(s, t, 1, true) then n = n + 1 end end return n end
local STONE = { entry = 6948, guid = "4000000000044429", count = 1 }
local FIVE = { "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }
local CAST = 40   -- ten seconds

-- `used`: the tick of the leader's own press. A member begins at the first "hs" and is
-- home when its cast ends, unless `breaks` names it (then its cast stops at once, always).
local function scene(opt)
  for k in pairs(inc) do inc[k] = nil end
  said, told, moves, used, cancelled, opened, thrown = {}, {}, 0, nil, 0, nil, 0
  local map, five = opt.map or 543, opt.five or FIVE
  local home = opt.home or { 530, 189, 2613 }
  local t0, leader_home = 0, false
  local began, gone = {}, {}
  wb = setmetatable({ name = five[1], log = function(s) said[#said + 1] = s end, kept = function() return {} end, keep = none,
    home = function() return home[1], home[2], home[3], 0 end, cooldown = function() return opt.cd or 0 end, mounted = function() return false end,
    tell = function(n, s) told[#told + 1] = n .. ": " .. s if s == "hs" then local k = string.lower(n) began[k] = began[k] or t0 end end,
    path = function(x, y, z) return { length = 200, points = { { x, y, z } }, partial = false } end,
    approach = function() return true end, move_to = function() if not leader_home then moves = moves + 1 end return true end, cancel = function() cancelled = cancelled + 1 used = nil end,
    use_item = function(g) if g == STONE.guid then used = used or t0 end return true end,
    item = opt.item or none,
    loot = function() opened = opened or t0 end, destroy = function() thrown = thrown + 1 end,
    items = function() return opt.bags and thrown == 0 and opt.bags or opt.no_stone and {} or { STONE } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, on_mount = function() return false end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (opt.key or "ramps"))
  local row = include("instances").instances[opt.key or "ramps"]
  local down, back, last = {}, {}, nil
  for i, s in ipairs(row.stops) do if s.boss then last = s if opt.up == "first" then opt.up = i end end end
  for i, s in ipairs(row.stops) do if s.boss and i ~= opt.up then down[s.boss] = true end back[i] = i ~= opt.up or opt.went_back or nil end
  memory.shop, memory.woke, memory.inside = false, "used", true
  memory.phase, memory.since, memory.stop, memory.on_map, memory.arrived, memory.arrived_time = "ready", 0, #row.stops + 1, map, 0, 0
  memory.run = { n = 7, at = 1, down = down, back = back, last_fight = 0, pulls = 9, stayed = true, deaths = 0, wipes = 0 }
  memory.home_after = opt.memory
  for t = 1, opt.ticks or 260 do
    t0 = t
    if used and t >= used + CAST and not opt.leader_fails then leader_home = true end
    local here = leader_home and home[1] or map
    local o = { tick = t, time = t / 4, guid = "0000000000000400", map = here, x = leader_home and home[2] or 900, y = leader_home and home[3] or 1350, z = opt.z or 30, facing = 0,
                health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = opt.level or 66, race = opt.home and opt.home[1] == 0 and 1 or 2, class = 1, money = 100000, free_slots = (opt.free or 20) + (opt.free and thrown or 0), quests = opt.quests,
                items = opt.bags and thrown == 0 and opt.bags or opt.no_stone and {} or { STONE }, units = {}, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, base_mana = 100, run_speed = 7,
                in_combat = opt.fight and t < opt.fight or false, moving = false, move_remaining = 0, dead = false, ghost = false,
                casting_spell = used and not leader_home and 8690 or 0 }
    memory.now = o.time
    for i = 2, 5 do
      local n, k = five[i], string.lower(five[i])
      local casting = began[k] and not gone[k] and not (opt.breaks == k and t > began[k] + 12)
      if casting and t >= began[k] + CAST then gone[k] = true casting = false end
      local near = not gone[k] and not leader_home
      local guid = string.format("%016X", 0x3FF + i)
      if near then
        o.units[#o.units + 1] = { guid = guid, name = n, entry = 0, is_player = true, hostile = false, x = 903, y = 1350, z = 30, distance = 3, level = 41, health = 900, max_health = 900,
                                  unit_flags = 0x8, in_view = true, reach = 1.5, facing = 0, moving = false, dead = opt.dead == k, casting_spell = casting and 8690 or 0 }
      end
      o.party[#o.party + 1] = { name = n, guid = guid, unit = near and #o.units or nil, online = true, in_view = near, distance = near and 3 or 999, x = 903, y = 1350, z = near and 30 or nil,
                                health = opt.dead == k and 0 or 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 41, dead = opt.dead == k }
      if t % 8 == 1 then on_message(n, string.format("hi %d %s %d 0 0 1 0 0 - 0", gone[k] and home[1] or map, i == 2 and "healer" or "damage", opt.dead == k and 1 or 0)) end
    end
    if opt.body and t < opt.body and not leader_home and not (opened and t > opened + 2) then
      o.units[#o.units + 1] = { guid = "F130000F6D000001", name = last.name, entry = last.boss, dead = true, lootable = true, hostile = true, x = 905, y = 1350, z = 30, distance = opt.by or 5,
                                level = 44, health = 0, max_health = 9000, unit_flags = 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    if count("homes") > 0 and t % 4 == 0 and not opt.silent then
      for i = 2, 5 do
        local k = string.lower(five[i])
        on_message(five[i], string.format("home %d %d %d %d", i == 3 and opt.apart or home[1], home[2], home[3], opt.cooling == k and 1200 or 0))
      end
    end
    decide(o)
  end
  return used, count(": hs")
end

local at, words = scene({})
expect(at and words >= 4 and has("the run is done: home by the hearthstone, all of us"), "all well: home by the stone, all five", all())
expect(has("run 7 end ramps"), "Uther: the run's end line as before", all())
expect(moves == 0, "and no walk to the door", all())
at = scene({ fight = 60, ticks = 320 })
expect(at and at > 60, "kept in a fight: only after it", tostring(at) .. " " .. all())
at = scene({ body = 36, ticks = 340 })
expect(at and at > 36, "Uther: the last body still to open: that first", tostring(at) .. " " .. all())
at, words = scene({ cooling = "ourtok" })
expect(not at and words == 0 and moves > 0 and has("ourtok's hearthstone is ready in 20 minutes"), "one stone not ready: on foot, all of us", all())
at, words = scene({ cd = 600 })
expect(not at and words == 0 and moves > 0, "our own not ready: the same", all())
at, words = scene({ dead = "oursyn" })
expect(not at and words == 0, "one dead: nobody by the stone", all())
at, words = scene({ apart = 1 })
expect(not at and words == 0 and has("lead apart"), "homes apart: on foot", all())
at, words = scene({ home = { 1, -618, -4251 } })
expect(not at and words == 0 and moves > 0 and has("not where we walk back from"), "home over the sea: on foot", all())
at, words = scene({ silent = true })
expect(not at and words == 0 and moves > 0, "no answers: on foot", all())
at, words = scene({ up = "first", ticks = 60 })
expect(not at and words == 0 and has("back for"), "one passed over: gone back for first", all())
at = scene({ up = "first", went_back = true })
expect(at, "gone back for once in vain: then the stone", all())
at = scene({ breaks = "ourbel", ticks = 520 })
expect(not at and moves > 0 and has("ourbel did not get away by the hearthstone: on foot"), "one whose cast breaks: the leader stays with that one", all())
at, words = scene({ key = "wc", map = 43, z = -80, home = { 1, -618, -2300 } })
expect(not at and words == 0, "a second visit to this copy still to do: on foot", all())
at = scene({ key = "lbrs", map = 229, level = 60, home = { 1, -6868, 730 }, five = { "Vendan", "Venmir", "Ventok", "Vensyn", "Venbel" } })
expect(at and has("run 7 end lbrs"), "the raid's five in the Spire, bound over the sea: by the stone", all())
at, words = scene({ key = "smcath", map = 189, level = 41, home = { 0, -857, -568 }, five = { "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" } })
expect(not at and words == 0 and has("not where we walk back from"), "home a long road from this door: on foot", all())
-- Overlord Wyrmthalak, Gardan's five, 2026-12-28 04:08:17: one or two places free, an item
-- quest open, his body three yards off, and all five went home from it.
local RAID, INN = { "Vendan", "Venmir", "Ventok", "Vensyn", "Venbel" }, { 1, -6868, 730 }
local WANTS = { { id = 1, objectives = { { kind = "item", id = 12345, have = 0, need = 1 } } } }
at = scene({ key = "lbrs", map = 229, level = 60, home = INN, five = RAID, body = 900, by = 3, free = 1, quests = WANTS, ticks = 340 })
expect(opened and at and at > opened, "a raid five's boss with the quest's places alone free: opened, then home", tostring(opened) .. " " .. all())
local function bags(quality) return { STONE, { guid = "junk", entry = 9308, name = "Grime", quality = quality, sell_price = 38, count = 2 } } end
local function full(quality)
  local kind = quality
  return scene({ key = "lbrs", map = 229, level = 60, home = INN, five = RAID, body = 900, by = 3, free = 0, quests = WANTS, bags = bags(quality), ticks = 340,
                 item = function(e) return e == 9308 and { class = 15, subclass = 0, quality = kind, inventory_type = 0 } or nil end })
end
at = full(0)
expect(thrown == 1 and opened and at and at > opened, "no place at all, a grey piece: that one goes, he is opened, then home", tostring(opened) .. " " .. thrown .. " " .. all())
at = full(1)
expect(at and not opened and thrown == 0 and has("nothing grey to throw away"), "a white piece only: stays, said, and home without waiting", tostring(opened) .. " " .. thrown .. " " .. all())
expect(scene({ memory = "x" }), "memory of another shape: no error", all())
if bad > 0 then error("failed: " .. bad) end
