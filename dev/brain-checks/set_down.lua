-- A ghost asks the spirit healer that sets it down where it lives (world/healers.lua, life.lua recover): the server puts it at
-- the graveyard nearest its body, of those of the zone the ghost stands in. The real table is asked, with the real deaths.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, up, asked, to = {}, false, nil, nil
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
wb = setmetatable({ name = "Urkdan", log = function(t) said[#said + 1] = t end, reclaim = function() up = true end, spirit_healer = function(g) asked = g end,
  move_to = function(x, y) to = { x = x, y = y } return true end, spawns = function() return { { x = 902, y = -1517, z = 55 } } end },
  { __index = function() return function() end end })
memory = { life = {}, stats = { deaths = 0, idle = 0 }, quest = {} }
local healers = include("healers")
local speed = 10         -- yards a second, a ghost (Sortok: 9 to 10)
local function at(x, y, level) return { map = 0, x = x, y = y, z = 0, level = level, run_speed = speed } end
local function pick(x, y, level, side) return healers.pick(at(x, y, level), side, { x = x, y = y }) end
-- Urkdan, 42, killed at 359 -1445: without a planner the lines are taken for the ways.
local h, first = pick(359, -1445, 42, "horde")
expect(first and first.x == 101 and first.y == -185 and first.foe == 61, "the nearest, at Chillwind, would set it down at the guards of 61", first and first.x)
expect(h and h.x == -20 and h.y == -996 and h.down.foe == 0, "so the one at Tarren Mill", h and h.x .. " " .. h.y)
h = pick(359, -1445, 42, "alliance")
expect(h and h.down.foe < 42, "the Alliance there: a place it lives at too", h and h.down.foe)
-- A body in the fields of Hillsbrad, the ghost by Southshore's healer: it would rise among the guards, or by the Footmen.
h, first = pick(-650, -300, 25, "horde")
expect(h and first.foe >= 25 and h.down.foe < 25, "Horde, 25, by Southshore: not there", h and h.x .. " " .. h.y .. " " .. first.foe)
h, first = pick(-100, -900, 30, "alliance")
expect(h and first.foe == 45 and h.down.foe < 30, "Alliance, 30, by Tarren Mill: not there", first and first.foe)
h, first = pick(-9400, 100, 8, "alliance")
expect(h and first == h.down, "Elwynn: the nearest", h and h.x)
expect(healers.pick({ map = 30, x = 0, y = 0, level = 60 }, "horde", { x = 0, y = 0 }) == nil, "a map without a table: nothing said")
local all = include("graveyards")
local real = all.healers[0]
all.healers[0] = { { 0, 0, 0, 1, 1, 50, 50 }, { 900, 0, 0, 1, 1, 50, 50 } }
all.horde[1] = {}
h, first = pick(10, 10, 20, "horde")
expect(h and h.x == 0 and first.foe == 50, "each among such as kill us: the nearest", h and h.x)
speed = nil
-- By the way, not by the line. One more death costs 114 s, 798 yd at seven a second.
local lengths, planned
local function by_way(near, other, third)
  all.healers[0] = { { 0, 0, 0, 1, 1, 50, 50 }, { 500, 0, 0, 2, 2, 0, 0 }, { 0, 700, 0, 3, 3, 0, 0 } }
  all.horde[1], all.horde[2], all.horde[3] = {}, {}, {}
  lengths, planned = { ["0 0"] = near, ["500 0"] = other, ["0 700"] = third }, 0
  wb.path = function(x, y)
    planned = planned + 1
    local n = lengths[string.format("%.0f %.0f", x, y)]
    if n == "planning" then return nil, "planning" end
    return n and { length = math.abs(n), partial = n < 0, points = {} } or nil, "no way"
  end
  return pick(-100, 0, 20, "horde")
end
h = by_way(100, 6800, 6800)
expect(h and h.x == 0, "the others 6,800 yd by the way: the nearest all the same", h and h.x)
h = by_way(100, 850, 6800)
expect(h and h.x == 500 and h.way == 850, "850: worth it", h and h.x)
h = by_way(100, 890, 800)
expect(h and h.x == 0 and h.y == 700, "of two the nearer by the way", h and h.x .. " " .. h.y)
h = by_way(100, 910, -300)
expect(h and h.x == 0 and h.y == 0, "past the cost of a death, and a way that breaks off: neither", h and h.x)
h, first = by_way(nil, 5000, 6800)
expect(h and h.x == 500 and first.foe == 0, "no way to the nearest: it does not count", h and h.x)
by_way(100, 620, 6800)
expect(planned == 2, "one farther by the line than the best is by the way is not planned", planned)
expect(by_way(100, "planning", 6800) == "planning", "asked again while it plans")
expect(by_way(nil, nil, nil) == nil, "no way to any: nothing said")
wb.path = nil
all.healers[0] = real
-- The ghost itself.
local life = include("life")
local C = { map = 0, x = 359, y = -1445, z = 37, distance = 540, same_map = true, wait = 0 }
local CHILL = { guid = "chill", spirit_healer = true, x = 902, y = -1517, z = 55, distance = 3 }
local function obs(t, x, y, over)
  local o = { guid = "0000000000000001", tick = t, map = 0, x = x, y = y, z = 0, level = 42, class = 1, race = 2, errands = {}, party = {}, units = {}, objects = {}, quests = {}, run_speed = 10, items = {}, presses = {}, auras = {},
              moving = false, health = 1, max_health = 100, in_combat = false, ghost = true, corpse = C }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
local function ghost(from, ticks, x, y, over, L)
  asked, to, said, up = nil, nil, {}, false
  if L then memory.life = L end
  for t = from, from + ticks do life.recover(obs(t, x, y, over)) end
end
ghost(2000, 8, 902, -1514, { units = { CHILL } }, { died = true, ghost_at = 100 })
expect(asked == nil and has("among creatures of level 61"), "beside the one at Chillwind: not asked", asked)
local n = 0
for _, l in ipairs(said) do if l:find("among creatures", 1, true) then n = n + 1 end end
expect(n == 1, "said once", n)
local to_it = memory.life.pick.spot
expect(to_it and to_it.down.foe < 42, "one chosen from there that sets it down in safety", to_it and to_it.x .. " " .. to_it.y .. " " .. to_it.down.foe)
ghost(2009, 40, to_it.x, to_it.y + 3, { units = { { guid = "chosen", spirit_healer = true, x = to_it.x, y = to_it.y, z = to_it.z, distance = 3 } } })
expect(asked == "chosen", "come to it: asked", asked)
print("     from Chillwind to", to_it.x, to_it.y, "set down at", to_it.down.x, to_it.down.y, to_it.down.foe)
all.healers[0] = { { 902, -1517, 55, 1, 1, 50, 50 } }
C.distance, C.x, C.y = 20, 902, -1500
ghost(2000, 200, 902, -1514, { units = { CHILL } }, { died = true, ghost_at = 100 })
expect(asked == "chill" and has("there all the same"), "no healer is better: the one we stand by", tostring(asked) .. " " .. tostring(up))
ghost(2000, 40, 902, -1514, { units = { CHILL } }, { died = true, ghost_at = 100, died_map = 33 })
expect(asked == "chill", "the body in a dungeon: the nearest, whatever stands there", asked)
all.healers[0] = real
-- While the way is planned the ghost stands; and it is not turned back to its body before the time its way takes.
C.distance, C.x, C.y = 540, 359, -1445
wb.path = function() return nil, "planning" end
ghost(2000, 8, 902, -1514, { units = { CHILL } }, { died = true, ghost_at = 100 })
expect(asked == nil and to == nil and not memory.life.pick, "planning: it stands and waits", asked)
wb.path = function(x) return { length = x == 902 and 3 or 700, partial = false, points = {} } end
ghost(2009, 4, 902, -1514, { units = {} })
expect(to and memory.life.pick.spot.way == 700, "planned: on its way", to and to.x)
local began = memory.life.seeking
to = nil
life.recover(obs(began + 1440 + 200, 700, -1300, { units = {} }))
expect(to and to.x ~= C.x, "after six minutes, 700 yd to walk: not turned back", to and to.x)
to = nil
life.recover(obs(began + 1440 + 300, 700, -1300, { units = {} }))
expect(to and to.x == C.x, "after the time of its way on top: to the body for a while", to and to.x)
-- Chosen by the files of before, no way named, and the files loaded anew under it: chosen again, once.
memory.life.pick = { key = memory.life.pick.key, spot = { x = 902, y = -1517, z = 55 } }
life.recover(obs(began + 2400 + 5, 700, -1300, { units = {} }))
local anew = memory.life.pick
expect(anew.spot and anew.spot.way == 700, "one without its way from before the load: chosen anew", anew.spot and anew.spot.way)
life.recover(obs(began + 2400 + 6, 700, -1300, { units = {} }))
expect(memory.life.pick == anew, "and then kept")
wb.path = nil
memory.life = { died = true, ghost_at = 100, pick = 7 }
expect(pcall(life.recover, obs(2000, 902, -1514)), "an odd thing in memory: no fault")
if bad > 0 then error(bad .. " wrong") end
