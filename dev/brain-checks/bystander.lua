-- Quiet creatures beside a fight are not struck, nor is our ground beside
-- them (dungeon/bystander.lua; the Slave Pens, 2026-12-26 10:30:42).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local BOOK = { { id = 10230, name = "Frost Nova", level = 54 }, { id = 10, name = "Blizzard", level = 20 }, { id = 116, name = "Frostbolt", level = 4 } }
local RADIUS = { [10230] = 10, [10] = 8 }
wb = setmetatable({ spellbook = function() return BOOK end, spell_count = function() return #BOOK end, log = function() end,
                    spell = function(id) return { radius = RADIUS[id] or 0 } end }, { __index = function() return function() return nil end end })
memory = {}
local field = include("field")
local ok, by = pcall(include, "bystander")
if not ok then by = { calm = function() end, room = function() return 99 end } end
local function worker(x, y, o)
  local u = { guid = "f13000462c000003", entry = 17964, name = "Wastewalker Worker", hostile = false, dead = false, health = 5527, max_health = 5527, level = 62, unit_flags = 0, faction = 190,
              reach = 1.5, x = x, y = y, z = 38, distance = math.sqrt(x * x + y * y), target = "0" }
  for k, v in pairs(o or {}) do u[k] = v end
  return u
end
local function foe(x, y) return worker(x, y, { guid = "f130004599000025", entry = 17817, name = "Greater Bogstrok", hostile = true, faction = 74, unit_flags = 0x80000, target = "me" }) end
local function barred(units, foes)
  memory = {}
  by.calm({ tick = 100, guid = "me", x = 0, y = 0, z = 38, level = 64, party = {}, units = units }, foes or {})
  local s = memory.shy or {}
  return (s[10230] and "nova " or "") .. (s[10] and "blizzard " or "") .. (s[116] and "bolt" or "")
end
expect(barred({ worker(8, 0) }) == "nova ", "a Worker at rest eight yards off: no Frost Nova", barred({ worker(8, 0) }))
expect(barred({ worker(14, 0) }) == "", "fourteen yards off: as before", barred({ worker(14, 0) }))
expect(barred({ worker(25, 0) }, { foe(20, 0) }) == "blizzard ", "one beside whom we fight: no Blizzard there", barred({ worker(25, 0) }, { foe(20, 0) }))
expect(barred({ worker(8, 0, { unit_flags = 0x80000 }) }) == "", "one already in the fight: as before")
expect(barred({ worker(8, 0, { hostile = true }) }) == "", "an enemy: as before")
expect(barred({ worker(8, 0, { faction = 35 }) }) == "", "a friend: nothing strikes it")
expect(barred({ worker(8, 0, { level = 1, health = 42 }) }) == "", "a toad: as before")
expect(barred({ worker(8, 0, { unit_flags = 0x8 }) }) == "", "what a player leads: as before")
expect(barred({ worker(8, 0, { dead = true }) }) == "", "a dead one: as before")

-- The ground: back along the trail, past them. The first place 25 yards back is beside a Worker.
local function ground(units)
  memory = { trail = {} }
  for x = 60, 0, -4 do table.insert(memory.trail, { x = x, y = 0, z = 38 }) end
  local obs = { tick = 100, guid = "me", x = 0, y = 0, z = 38, level = 64, party = {}, units = units }
  local others = field.others(obs, {})
  return field.back_quiet(obs, others, 25)
end
local at = ground({})
expect(at and at.x == 28, "nobody there: the first place, as before", at and at.x)
at = ground({ worker(30, 2) })
expect(at and at.x >= 50, "a Worker beside it: farther back, twenty yards past", at and at.x)
at = ground({ worker(30, 2, { unit_flags = 0x80000 }) })
expect(at and at.x == 28, "one in the fight already: the first place", at and at.x)
if bad > 0 then error("failed: " .. bad) end
