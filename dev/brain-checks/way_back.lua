-- The ways of a fight go round the notice of those who are not in it
-- (shut.lua; the Cathedral, 2026-12-26 16:02:38), and a boss's shut doors
-- stay closed to them as before.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local rings, calls, said
memory = {}
wb = setmetatable({ avoid = function(l) rings, calls = l, (calls or 0) + 1 end }, { __index = function() return function() end end })
local function unit(guid, name, level, x, y, flags, z)
  return { guid = guid, name = name, hostile = true, dead = false, is_player = false, health = 3000, max_health = 3000, level = level, x = x, y = y, z = z or 30, unit_flags = flags or 0,
           distance = math.sqrt((x - 1124) ^ 2 + (y - 1394) ^ 2) }
end
local WIZ, MOG = unit("w", "Scarlet Wizard", 39, 1123, 1378, 0x80000), unit("m", "Scarlet Commander Mograine", 40, 1154, 1398)
local HERE = { map = 189 }
local function keep(foes, units, here, down)
  said = nil
  include("shut").keep({ guid = "me", map = 189, level = 36, run_speed = 7, x = 1124, y = 1394, z = 30, in_combat = foes ~= nil, units = units, party = {}, objects = {}, tick = 1000, time = 250 },
                       here or HERE, down, function(_, t) said = t end, foes)
end
local function ring(x, y) for _, r in ipairs(rings or {}) do if r[1] == x and r[2] == y then return r[3] end end end

keep(nil, { WIZ, MOG })
expect(not calls, "no fight: no ring", calls)
memory.fighting = 250
keep({ WIZ }, { WIZ, MOG })
expect(ring(1154, 1398) and ring(1154, 1398) > 24 and ring(1154, 1398) < 27, "a fight: round Mograine's notice, 24 yards at our 36", ring(1154, 1398))
expect(not ring(1123, 1378), "none round the one we fight", ring(1123, 1378))
expect(said and said:find("round the notice of 1", 1, true), "said", said)
local n = calls
keep({ WIZ }, { WIZ, MOG })
expect(calls == n, "nothing has changed: the planner is not told again", calls)
keep({ WIZ }, { WIZ, unit("m", "Scarlet Commander Mograine", 40, 1160, 1398) })
expect(ring(1160, 1398) and not said, "he has moved: told again, not said again", said)
keep({ WIZ }, { WIZ, MOG, unit("u", "One Above", 40, 1130, 1390, 0, 60), unit("f", "One In It", 39, 1130, 1380, 0x80000) })
expect(#rings == 1, "none round one a storey above, nor one in a fight already", #rings)
keep(nil, { MOG })
expect(#rings == 0 and not said, "the fight over: none left, and nothing said of doors", said)

local DOORS = { map = 189, shut = { { entry = 1, by = "Boss", x = 5, y = 6 } } }
keep(nil, {}, DOORS)
expect(ring(5, 6) == 12 and said and said:find("1 doors a boss keeps shut", 1, true), "a shut door: as before", said)
keep({ WIZ }, { WIZ, MOG }, DOORS)
expect(ring(5, 6) == 12 and ring(1154, 1398), "in a fight: both", #rings)
keep(nil, {}, DOORS)
expect(ring(5, 6) == 12 and #rings == 1 and not said, "after it: the door alone, not said again", said)
keep(nil, {}, DOORS, { Boss = true })
expect(#rings == 0 and said and said:find("no door is shut", 1, true), "its boss dead: open, said", said)
local many = {}
for i = 1, 40 do many[i] = unit("x" .. i, "One", 38, 1100 + i, 1300) end
many[41] = WIZ
keep({ WIZ }, many, DOORS)
expect(#rings == 32 and ring(5, 6) == 12, "more than the planner takes: the nearest, and the door always", #rings)
if bad > 0 then error("failed: " .. bad, 0) end
