-- One test for every enemy count: a designer's marker ("[DND]" names) or a
-- unit that cannot be selected or hit is no enemy (dgh SFK runs 2 and 3,
-- 2026-12-23: eight "[DND] Valentine Boss - Vial Bunny", level 83, hostile,
-- at the courtyard mouth; the walk held in a six-yard box, bosses given up).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ log = function() end }, { __index = function() return function() end end })
memory = {}
local field = include("field")
local function unit(name, flags, extra)
  local u = { guid = "f130008eb20000b9", entry = 36530, name = name, hostile = true, dead = false, is_player = false, health = 13945,
              max_health = 13945, unit_flags = flags or 0, x = 0, y = 0, z = 0, distance = 2 }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
expect(field.real and not field.real(unit("[DND] Valentine Boss - Vial Bunny")), "a [DND] marker: no enemy", "")
expect(field.real and not field.real(unit("Trigger", 0x2000000)), "not selectable: no enemy", "")
expect(field.real and not field.real(unit("Trigger", 0x2)), "not attackable: no enemy", "")
expect(field.real and field.real(unit("Shadowfang Moonwalker")), "a hostile creature: an enemy", "")
expect(field.real and not field.real(unit("Shadowfang Moonwalker", 0, { dead = true })), "a dead one: no enemy", "")
expect(field.real and not field.real(unit("Deathstalker Adamant", 0, { hostile = false })), "a friendly one: no enemy", "")

-- A foe behind bars (dgh SFK 22:47, the caged Sorcerer Ashcrombe): targeting
-- none of us and no full way to it, it is no part of the pack; once it turns
-- on us, it is.
local ME = "0000000000000300"
local cell = unit("Sorcerer Ashcrombe", 0x8040, { guid = "F130000F0A000001", entry = 3850, x = 21, y = 0, distance = 21 })
local worg = unit("Shadowfang Whitescalp", 0, { guid = "F130000F0A000002", entry = 3851, x = 15, y = 3, distance = 15 })
local o = { tick = 100, time = 25, guid = ME, map = 33, x = 0, y = 0, z = 0, party = {}, units = { cell, worg } }
wb.path = function(x, y, z)
  if x == 21 then return { length = 60, partial = true } end
  return { length = math.sqrt(x * x + y * y), partial = false }
end
local pack, rest = field.pack(o, 40, function() return false end)
local caged_in = false
for _, u in ipairs(pack or {}) do if u.entry == 3850 then caged_in = true end end
for _, u in ipairs(rest or {}) do if u.entry == 3850 then caged_in = true end end
expect(pack and pack[1].entry == 3851 and not caged_in, "behind bars, on none of us: no part of the pack or what comes", pack and #pack)
cell.target = ME
o.tick = 104
pack, rest = field.pack(o, 40, function() return false end)
caged_in = false
for _, u in ipairs(pack or {}) do if u.entry == 3850 then caged_in = true end end
expect(caged_in, "once it turns on us: in the pack", pack and #pack)
if bad > 0 then error("failed: " .. bad) end
