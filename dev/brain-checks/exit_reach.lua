-- No step out of the dungeon by the way (exit_reach.lua): a walk that would
-- end within the reach of a way out ends short of it, unless we are leaving.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local walks
local E = { x = 853.679, y = 1308.1, z = 19.6714 }   -- the Cathedral's exit, a ball of eight yards
local function from(p) return math.sqrt((p.x - E.x) ^ 2 + (p.y - E.y) ^ 2 + (p.z - E.z) ^ 2) end
local function load()
  for k in pairs(inc) do inc[k] = nil end
  walks = {}
  wb = setmetatable({ name = "Ragtok", log = none, kept = function() return {} end, mounted = function() return false end,
    move_to = function(x, y, z) walks[#walks + 1] = { x = x, y = y, z = z } return true end, approach = function() return true end,
    sight = function() return true end, spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end,
    sellers = function() return {} end, spawns = function() return {} end, items = function() return {} end, home = none }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smcath")
end
local function obs_at(tick, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = "0000000000000158", map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 900,
    max_power = 900, power_type = 0, base_mana = 900, level = 39, race = 5, class = 8, money = 1000, free_slots = 20, items = {}, units = {}, objects = {}, party = {},
    errands = {}, presses = {}, auras = {}, quests = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false, run_speed = 7 }
end
local function walk(o, x, y, z)
  memory.on_map, memory.arrived, memory.arrived_time = o.map, o.tick, o.time   -- just in: we stand
  decide(o)
  walks = {}
  return wb.move_to(x, y, z), walks[1]
end
load()
-- Where Ragtok stood and went, by its recording (2026-12-27 18:49:54).
local ok, w = walk(obs_at(4000, 189, 855.7, 1321.5, 18.7), 852.1, 1313.0, 18.7)
expect(ok and w and from(w) > 8 and from(w) < 11, "a place behind the tank within the exit's reach: short of it", w and from(w) or "no walk")
ok, w = walk(obs_at(4001, 189, 855.7, 1321.5, 18.7), 852.1, 1318.2, 18.7)
expect(w and w.x == 852.1 and w.y == 1318.2, "a place clear of it: as asked", w and w.x)
ok, w = walk(obs_at(4002, 189, 854.0, 1317.5, 18.7), 853.0, 1312.0, 18.7)
expect(ok and (not w or from(w) > 8), "we stand at its edge: no step nearer, and no refusal", w and from(w))
do   -- leaving
  local o = obs_at(4003, 189, 855.7, 1321.5, 18.7)
  walk(o, 852.1, 1318.2, 18.7)
  memory.out_at, walks = o.tick, {}
  wb.move_to(853.7, 1308.1, 18.7)
  expect(walks[1] and walks[1].y == 1308.1, "on our way out: into it", walks[1] and walks[1].y)
  memory.out_at, walks = "x", {}
  expect(pcall(wb.move_to, 853.7, 1308.1, 18.7), "memory of another shape: no error")
  memory.out_at = nil
end
ok, w = walk(obs_at(4010, 0, 2906, -814, 160), 2925.2, -820.5, 160.3)
expect(w and w.x == 2925.2, "outside: the way in as asked", w and w.x)
do
  local reach = include("exit_reach")
  local o = obs_at(1, 189, 855.7, 1321.5, 18.7) o.ghost = true
  expect(reach.short(o, 853.7, 1308.1, 18.7) == nil, "a ghost: as asked")
  -- A box, turned: the Ramparts' (8.2 by 11.8 yards, 4.15 round).
  local t = reach.OUT[543][1]
  o = obs_at(1, 543, t[1] + 12, t[2], t[3])
  local p = reach.short(o, t[1], t[2], t[3])
  expect(p and p.x > t[1] + 4 and p.x < t[1] + 12, "a box: short of its side", p and p.x - t[1])
  expect(reach.short(o, t[1] + 9, t[2], t[3]) == nil, "beside the box: as asked")
  -- The way really walked: a place asked for in the wall is walked to at the nearest
  -- ground, and that lay in the exit's reach (as where Ragtok went out, 2026-12-27
  -- 21:37:23; these ways are the map's own, by `wb route`).
  o = obs_at(1, 189, 859.8, 1321.9, 18.7)
  local ways = { { 859.8, 1321.9, 18.6 }, { 855.5, 1320.0, 18.8 }, { 855.4, 1315.1, 18.8 } }
  wb.path = function() return { points = ways } end
  p = reach.short(o, 860, 1315, 18.7)
  expect(p and from(p) > 9.7 and from(p) < 12, "a place in the wall, its way ends in the reach: short of it", p and from(p))
  ways = { { 859.8, 1321.9, 18.6 }, { 855.5, 1320.0, 18.8 }, { 851.2, 1309.1, 18.8 }, { 844.3, 1308.8, 18.8 }, { 844.0, 1311.7, 19.6 } }
  p = reach.short(o, 847, 1313, 18.7)
  expect(p and from(p) > 9.7, "a way that leads through the reach to beyond it: short of it", p and from(p))
  ways = { { 859.8, 1321.9, 18.6 }, { 855.5, 1320.0, 18.8 }, { 851.2, 1320.0, 18.8 } }
  expect(reach.short(o, 850, 1320, 18.7) == nil, "a way that keeps clear: as asked")
  local asked = 0
  wb.path = function() asked = asked + 1 return nil, "planning" end
  expect(reach.short(o, 860, 1315, 18.7) == nil and asked == 1, "the way not known yet: as asked", asked)
  expect(reach.short(obs_at(1, 189, 1000, 1400, 18), 1010, 1400, 18) == nil and asked == 1, "far from any exit: no way is worked out", asked)
  o = obs_at(1, 189, 855.4, 1316.6, 18.8)
  ways = { { 855.4, 1316.6, 18.8 }, { 855.5, 1330.0, 18.8 } }
  wb.path = function() return { points = ways } end
  expect(reach.short(o, 855.5, 1330, 18.8) == nil, "at its edge, and away from it: as asked")
  wb.path = nil
  -- Every row's own exit lies in the reach of one of its map's ways out, or within ten yards of it; no stop does.
  for key, row in pairs(include("instances").instances) do
    for i, s in ipairs(row.stops or {}) do
      if type(s.x) == "number" and not s.jump then
        local q = obs_at(1, row.map, s.x + 60, s.y, s.z)
        expect(not reach.short(q, s.x, s.y, s.z), key .. ": stop " .. i .. " lies clear of the ways out", s.name)
      end
    end
  end
end
if bad > 0 then error("failed: " .. bad) end
