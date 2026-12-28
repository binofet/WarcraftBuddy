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
local function at(x, y, level) return { map = 0, x = x, y = y, z = 0, level = level } end
local function pick(x, y, level, side) return healers.pick(at(x, y, level), side, { x = x, y = y }) end
-- Urkdan, 42, killed at 359 -1445.
local h, first = pick(359, -1445, 42, "horde")
expect(h and h.first.x == 101 and h.first.y == -185 and h.first.foe == 61, "the nearest, at Chillwind, would set it down at the guards of 61", h and h.first.x)
expect(h and h.x == -20 and h.y == -996 and h.down.foe == 0, "so the one at Tarren Mill", h and h.x .. " " .. h.y)
h = pick(359, -1445, 42, "alliance")
expect(h and h.down.foe < 42, "the Alliance there: a place it lives at too", h and h.down.foe)
-- A body in the fields of Hillsbrad, the ghost by Southshore's healer: it would rise among the guards, or by the Footmen.
h = pick(-650, -300, 25, "horde")
expect(h and h.first.foe >= 25 and h.down.foe < 25, "Horde, 25, by Southshore: not there", h and h.x .. " " .. h.y .. " " .. h.first.foe)
h = pick(-100, -900, 30, "alliance")
expect(h and h.first.foe == 45 and h.down.foe < 30, "Alliance, 30, by Tarren Mill: not there", h and h.first.foe)
h = pick(-9400, 100, 8, "alliance")
expect(h and h.first == h.down, "Elwynn: the nearest", h and h.x)
expect(healers.pick({ map = 30, x = 0, y = 0, level = 60 }, "horde", { x = 0, y = 0 }) == nil, "a map without a table: nothing said")
local all = include("graveyards")
local real = all.healers[0]
all.healers[0] = { { 0, 0, 0, 1, 1, 50, 50 }, { 900, 0, 0, 1, 1, 50, 50 } }
all.horde[1] = {}
h, first = pick(10, 10, 20, "horde")
expect(h == false and first.foe == 50, "each among such as kill us: none", h)
all.healers[0] = real
-- The ghost itself.
local life = include("life")
local C = { map = 0, x = 359, y = -1445, z = 37, distance = 540, same_map = true, wait = 0 }
local CHILL = { guid = "chill", spirit_healer = true, x = 902, y = -1517, z = 55, distance = 3 }
local function obs(t, x, y, over)
  local o = { guid = "0000000000000001", tick = t, map = 0, x = x, y = y, z = 0, level = 42, class = 1, race = 2, errands = {}, party = {}, units = {}, objects = {}, quests = {}, items = {}, presses = {}, auras = {},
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
expect(asked == nil and up and has("up by the body"), "no healer is better: up by the body", tostring(asked) .. " " .. tostring(up))
ghost(2000, 40, 902, -1514, { units = { CHILL } }, { died = true, ghost_at = 100, died_map = 33 })
expect(asked == "chill", "the body in a dungeon: the nearest, whatever stands there", asked)
all.healers[0] = real
memory.life = { died = true, ghost_at = 100, pick = 7 }
expect(pcall(life.recover, obs(2000, 902, -1514)), "an odd thing in memory: no fault")
if bad > 0 then error(bad .. " wrong") end
