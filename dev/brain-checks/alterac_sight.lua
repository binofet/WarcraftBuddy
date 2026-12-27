-- alterac.lua in a push: our own raid fills the twenty-four units shown, and
-- the general twenty yards off is not among them. wb.foes() puts him back,
-- with whoever fights one of ours, but not an idle guard (who would be pulled).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local foes_asked, fought = 0, nil
local none = function() return false end
local GENERAL = { guid = "F130002EAA0000CD", entry = 11946, level = 83, health = 500000, max_health = 522938, x = -1372, y = -221,
                  z = 98, distance = 18, is_player = false, dead = false, in_combat = false, on_group = false, hostile = true,
                  casting_spell = 0, cast_remaining = 0, target = "0000000000000000" }
local GUARD = { guid = "F130002EAB0000CE", entry = 14772, level = 80, health = 9000, max_health = 9000, x = -1380, y = -230,
                z = 98, distance = 30, is_player = false, dead = false, in_combat = false, on_group = false, hostile = true,
                casting_spell = 0, cast_remaining = 0, target = "0000000000000000" }
local function foes()
  foes_asked = foes_asked + 1
  local list = {}
  for _, f in ipairs({ GENERAL, GUARD }) do
    local c = {}
    for k, v in pairs(f) do c[k] = v end
    list[#list + 1] = c
  end
  return list
end
wb = setmetatable({ name = "me", world_state = function() return 0 end, match_ended = none, mounted = none, foes = foes },
  { __index = function() return function() return true end end })
local combat = setmetatable({ pet_errand = none, fight = function(_, e) fought = e end }, { __index = function() return none end })
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
assert(loadfile(BRAINS .. "/alterac.lua"))()

local function push(time, crowd)
  local units = {}
  for i = 1, crowd do
    units[i] = { guid = string.format("00000000000001%02x", i), name = "friend", is_player = true, hostile = false, dead = false,
                 health = 15000, max_health = 15000, x = -1355 + i * 0.1, y = -210, z = 98, distance = 3 + i * 0.1, level = 80 }
  end
  local o = { tick = 9, time = time, guid = "0000000000000101", race = 1, class = 1, level = 80, map = 30,
              x = -1356, y = -208, z = 98, orientation = 0, units = units, objects = {}, auras = {}, party = {}, bar = {},
              battlefields = { { status = "in_progress", type = 1, map = 30, alliance = true, time = 900 } } }
  memory.order = { key = "general", task = "general", at = time }
  fought, foes_asked = nil, 0
  decide(o)
  return o
end

local o = push(1000, 24)
expect(fought and fought.entry == 11946, "the list full of our own: the general is fought", fought and fought.entry)
local guard = false
for _, u in ipairs(o.units) do if u.entry == 14772 then guard = true end end
expect(not guard, "an idle guard is not put in", guard)
push(1001, 10)
expect(foes_asked == 0, "with room in the list, wb.foes is not asked", foes_asked)
GUARD.on_group, GUARD.in_combat = true, true
o = push(1002, 24)
guard = false
for _, u in ipairs(o.units) do if u.entry == 14772 then guard = true end end
expect(guard, "a guard fighting one of ours is put in", guard)
-- The one whose death ends the match (class.lua, memory.decider): the general, and only while he is fought.
push(1003, 24)
expect(memory.decider == GENERAL.guid, "the general is fought: his guid", memory.decider)
GENERAL.x, GENERAL.distance = -1300, 80 push(1004, 24)
expect(memory.decider == nil, "the general not being fought: none", memory.decider)
GENERAL.x, GENERAL.distance = -1372, 18 push(1005, 24)
expect(memory.decider == GENERAL.guid, "fought again: his guid", memory.decider)
if bad > 0 then error("failed: " .. bad) end
