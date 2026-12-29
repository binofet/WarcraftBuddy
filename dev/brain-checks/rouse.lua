-- Who lets us by until struck and must fall all the same: Scholomance's Viewing Room (dungeon/rouse.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ME, MARDUK, VECTUS, STUDENT = "0000000000000001", 10433, 10432, 10475
local said, moves, struck, told = {}, {}, {}, {}
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return l end end end

local function load(name)
  for k in pairs(inc) do inc[k] = nil end
  said, moves, struck, told = {}, {}, {}, {}
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end,
    tell = function(to, t) told[#told + 1] = to .. " " .. t end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
    approach = function(g) moves[#moves + 1] = { guid = g } return true end,
    attack = function(g) struck[#struck + 1] = g return true end,
    friendly = function(f) return f ~= 15 end,
    skills = function() return {} end, spellbook = function() return {} end, spell_count = function() return 0 end, items = function() return {} end,
    services = function() return {} end, sellers = function() return {} end, cooldown = function() return 0 end, spawns = function() return {} end,
    uses = function() return {} end, on_mount = function() return false end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance scholo")
  local at = {}
  for i, s in ipairs(include("instances").instances.scholo.stops) do at[s.boss or "students"] = i end
  memory.shop, memory.woke, memory.inside, memory.phase, memory.since = false, "used", true, "walk", 0
  memory.on_map, memory.arrived, memory.arrived_time = 289, 0, 0
  memory.run = { n = 1, at = 1, down = {}, back = {}, pulls = 5, last_fight = 0 }
  return at
end
local function unit(guid, entry, x, y, more)
  local u = { guid = guid, name = "u" .. entry, entry = entry, x = x, y = y, z = 101.4, level = 59, health = 9000, max_health = 9000, hostile = false, faction = 15, dead = false,
              is_player = false, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
  for k, v in pairs(more or {}) do u[k] = v end
  return u
end
local function look(t, units, x, y)
  local o = { tick = t, time = t / 4, guid = ME, map = 289, x = x or 121, y = y or 92, z = 101.4, facing = 0, health = 6000, max_health = 6000, power = 100, max_power = 100, power_type = 1, level = 60,
              race = 1, class = 1, money = 100000, free_slots = 20, items = {}, units = units, objects = {}, party = {}, errands = {}, presses = {}, auras = {}, base_mana = 100, run_speed = 7,
              in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false, casting_spell = 0 }
  for _, u in ipairs(units) do u.distance = math.sqrt((u.x - o.x) ^ 2 + (u.y - o.y) ^ 2) end
  return o
end
local function three() return { unit("a", STUDENT, 135, 97), unit("b", STUDENT, 137, 97), unit("c", STUDENT, 136, 99), unit("v", VECTUS, 143, 99), unit("m", MARDUK, 150, 116) } end

-- The mark itself.
local at = load("Degdan")
local mod, here = include("rouse"), include("instances").instances.scholo
local n = 0 for _, s in ipairs(here.stops) do if s.boss then n = n + 1 end end
expect(n == 12 and here.without == nil, "twelve bosses, and nobody left out", n)
expect(at.students < at[MARDUK] and at[MARDUK] < at[VECTUS] and at[11622] < at.students, "the key's bearer, the students, Marduk, Vectus")
local o = look(1, three())
mod.mark(o, here, here.stops[at.students])
expect(o.units[1].hostile and o.units[3].roused and not o.units[4].hostile and not o.units[5].hostile, "at the students' stop: they alone are enemies")
expect(include("field").notice(o.units[1], 60) == 5 and include("field").notice(unit("z", STUDENT, 0, 0), 60) == 19, "they notice nobody", include("field").notice(o.units[1], 60))
o = look(1, three()) mod.mark(o, here, here.stops[at[MARDUK]])
expect(o.units[5].hostile and not o.units[4].hostile, "at Marduk's: he and not Vectus")
o = look(1, three()) mod.mark(o, here, here.stops[at[10508]])
expect(not o.units[1].hostile and not o.units[5].hostile, "at another's stop: let be")
o = look(1, { unit("m", MARDUK, 1, 1, { dead = true, health = 0 }) }) mod.mark(o, here, nil)
expect(o.units[1].hostile, "a dead master counts for those who only see him lie")

-- Walked to once each, then on.
memory.run.rouse = nil
o = look(1, three()) mod.mark(o, here, here.stops[at.students])
local stop = here.stops[at.students]
local w = mod.left(o, stop, none)
expect(w and w.x == 135, "the nearest of them is walked to", w and w.x)
o = look(2, { unit("a", STUDENT, 135, 97, { dead = true, health = 0 }), unit("b", STUDENT, 137, 97, { dead = true, health = 0 }) }) mod.mark(o, here, stop)
w = mod.left(o, stop, none)
expect(w and w.x == 136, "one out of the list of units is not forgotten", w and w.x)
local word
expect(mod.left(look(3, {}, 136, 98), stop, function(_, t) word = t end) == nil and word and word:find("1 not seen dead", 1, true), "stood beside: once, then on, and said", word)
memory.run.rouse = "x"
expect(pcall(mod.mark, look(4, three()), here, stop) and pcall(mod.left, look(4, three()), stop, none), "memory of another shape: no error")

-- The whole policy: a pull of them at their stop, none at another.
local function scene(which, name)
  local places = load(name or "Degdan")
  memory.stop = places[which]
  local pulled
  local x, y = 121, 92
  wb.move_to = function(mx, my) local d = math.sqrt((mx - x) ^ 2 + (my - y) ^ 2) if d > 0.1 then local s = math.min(1.7, d) x, y = x + (mx - x) * s / d, y + (my - y) * s / d end return true end
  wb.path = function(px, py, pz) return { points = { { x, y, 101 }, { px, py, pz } }, length = math.sqrt((px - x) ^ 2 + (py - y) ^ 2), partial = false } end
  wb.sight = function() return true end
  for t = 50001, 50300 do
    local units = three()
    local o = look(t, units, x, y)
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = x - 2, y = y - 2, z = 101,
                     health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 289 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage"))
    end
    decide(o)
    if memory.pulling then pulled = memory.pulling break end
  end
  return pulled
end
local p = scene("students")
expect(p == "a" or p == "b" or p == "c", "the leader pulls a student at their stop", tostring(p) .. " " .. table.concat(said, " / "):sub(-600))
expect(#struck == 0 or struck[1] ~= "v", "and no master")
expect(scene(10508) == nil, "on the way through to Ras Frostwhisper nobody of them is pulled", table.concat(said, " / "):sub(-300))
if bad > 0 then error(bad .. " wrong") end
