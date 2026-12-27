-- Some creatures notice from farther than twenty yards (dungeon/notice_far.lua,
-- the game's data): seen so by the pull, the place to fight and the wait for a
-- patrol. (Two Underbog Lords at once, 2026-12-26 18:57:21: the second's round
-- passed thirty yards from where the first was fought.)
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
wb = setmetatable({ name = "Ouldan", auras = function() return {} end, kept = function() end, path = function(x, y) return { length = 1, partial = false, points = {} } end },
                  { __index = function() return none end })
memory = {}
local field = include("field")
local LORD, BEAST = 17734, 17731
local function unit(guid, entry, x, y, more)
  local u = { guid = guid, entry = entry, name = guid, hostile = true, is_player = false, dead = false, health = 9, max_health = 9, level = 64, x = x, y = y, z = 0,
              distance = math.sqrt(x * x + y * y), unit_flags = 0, moving = false }
  for k, v in pairs(more or {}) do u[k] = v end
  return u
end
local function obs(units) return { tick = 1000, time = 250, guid = "me", level = 63, map = 546, x = 0, y = 0, z = 0, units = units, party = {} } end
local function never() return false end

expect(field.notice({ entry = LORD, level = 64 }, 63) == 36, "an Underbog Lord notices one a level below him from 36 yards", field.notice({ entry = LORD, level = 64 }, 63))
expect(field.notice({ entry = BEAST, level = 64 }, 63) == 21, "any other from 21, as before", field.notice({ entry = BEAST, level = 64 }, 63))
expect(field.notice({ entry = 15348, level = 63 }, 60) == 45, "none from more than 45", field.notice({ entry = 15348, level = 63 }, 60))
expect(field.notice({ level = 70 }, 63) == 27, "one whose kind is not known: twenty and the levels", field.notice({ level = 70 }, 63))
expect(field.notice({ entry = 20465, level = 62 }, 62) == 20, "a fish that never leaves the water: no farther on land", field.notice({ entry = 20465, level = 62 }, 62))

local o = obs({ unit("lord", LORD, 40, 0) })
expect(field.pack(o, 30, never, true) ~= nil, "a Lord forty yards off is one to pull", "none")
expect(field.pack(o, 30, never) == nil, "not where it is not asked for (the raid)", "pulled")
expect(field.pack(obs({ unit("beast", BEAST, 40, 0) }), 30, never, true) == nil, "any other forty yards off: not yet", "pulled")
expect(field.pack(obs({ unit("lord", LORD, 46, 0) }), 30, never, true) == nil, "nor a Lord beyond his notice and the ten yards we give all", "pulled")

-- The first Lord at 26 yards, the second's round thirty from where we fight.
local first, second = unit("first", LORD, 0, 26), unit("second", LORD, 0, -30, { moving = true })
memory.seen = { second = { x = 0, y = -30, z = 0, far = 40, tick = 1000 } }
expect(field.patrol_near({ first }, { second }, { x = 0, y = 0 }, 63) == second, "another Lord's round thirty yards from our place: waited for", "not seen")
expect(field.patrol_near({ first }, { unit("second", BEAST, 0, -30, { moving = true }) }, { x = 0, y = 0 }, 63) == nil, "any other's thirty yards off: not", "waited")
expect(field.patrol_near({ first }, { second }, { x = 0, y = 0 }) == nil, "without our level: as before (the raid)", "waited")
if bad > 0 then error("failed: " .. bad) end
