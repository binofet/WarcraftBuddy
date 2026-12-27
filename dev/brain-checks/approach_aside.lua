-- A thing whose way there is far longer than the straight line, or that two
-- approaches bring no nearer, is set aside for the run (dgh SFK courtyard,
-- 2026-12-23 21:21-23:32, Thrall's client trace: every six seconds a bare
-- approach from the foot of the steps to something on the walkway 28 yards
-- off and 58 by the way back up, then our walk back down).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local raw, said, way = {}, {}, 58
local none = function() end
wb = setmetatable({ name = "Ragdan", approach = function(g) raw[#raw + 1] = g return true end, move_to = function() return true end,
  log = function(s) said[#said + 1] = s end, path = function(x, y, z) return { length = way, partial = false } end,
  spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
  spawns = function() return {} end }, { __index = function() return none end })
memory = { instance = "sfk" }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local function body(g, d) return { guid = g, entry = 3851, name = "Shadowfang Whitescalp", dead = true, lootable = true, hostile = true, is_player = false,
                                   x = -209.4, y = 2242.4, z = 79.8, distance = d } end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end

-- 1. 28 yards off, 58 by the way there: refused, set aside, said.
local B = body("F130000F0B000001", 28)
memory.seen_units = { B }
local r = wb.approach(B.guid, 2)
expect(r == false and #raw == 0 and has("set aside for the run: Shadowfang Whitescalp"), "58 yards by the way to one 28 off: set aside",
       tostring(r) .. " " .. #raw .. " | " .. table.concat(said, " | "))
r = wb.approach(B.guid, 2)
expect(r == false and #raw == 0, "and again refused, for the run", tostring(r))
-- 1b. Nearer to it than then: asked again. Still a long way: refused, said once.
-- A short one: approached (the lever of Ashcrombe's cell, Degdan's five, 2026-12-27 09:18:12).
B.distance, way = 20, 50
expect(wb.approach(B.guid, 2) == false and #raw == 0, "nearer, and the way still long: refused")
way = 12
expect(wb.approach(B.guid, 2) == false and #raw == 0, "a short way, but no nearer than when last asked: refused, no turning back for it")
B.distance = 9
expect(wb.approach(B.guid, 2) and #raw == 1 and has("no longer set aside: Shadowfang Whitescalp, 9 yards off, 12 by the way there"), "nearer, and a short way: approached",
       table.concat(said, " | "))
memory.aside[B.guid] = true
expect(wb.approach(B.guid, 2) and #raw == 2, "set aside by an older version: asked again too", #raw)
raw = {}
-- 2. A short way: approached; two more approaches no nearer, then refused.
way = 30
local C = body("F130000F0B000002", 26)
memory.seen_units = { C }
local a1, a2, a3 = wb.approach(C.guid, 2), wb.approach(C.guid, 2), wb.approach(C.guid, 2)
expect(a1 and a2 and a3 == false and #raw == 2 and has("no nearer after two approaches"), "two approaches that bring it no nearer: then set aside",
       tostring(a1) .. tostring(a2) .. tostring(a3) .. " " .. #raw)
local D = body("F130000F0B000003", 26)
memory.seen_units = { D }
raw = {}
way = 30 wb.approach(D.guid, 2) D.distance, way = 20, 24 wb.approach(D.guid, 2) D.distance, way = 14, 17 wb.approach(D.guid, 2)
expect(#raw == 3, "nearer each time: approached each time", #raw)
-- 3. A player, and the leader, are never set aside.
way, raw = 200, {}
local P = { guid = "0000000000000157", is_player = true, x = 0, y = 0, z = 0, distance = 30 }
memory.seen_units = { P }
wb.approach(P.guid, 4)
expect(#raw == 1, "a player: approached whatever the way", #raw)
-- 3b. A smith (npc flags) 38 yards off and 135 by the way, a town's
--     ramps: approached (dgh Orgrimmar 14:51, Urtharo set aside by four).
way, raw = 135, {}
local U = { guid = "F130000D35000001", entry = 3355, name = "Urtharo", npc_flags = 4224, hostile = false, is_player = false,
            x = 1634, y = -4348, z = 5, distance = 38 }
memory.seen_units = { U }
wb.approach(U.guid, 3)
expect(#raw == 1 and not has("set aside for the run: Urtharo"), "a smith a long way round: approached, not set aside", #raw)
-- 4. Through the loot: the body is marked and not walked to again.
way, raw = 58, {}
memory.aside, memory.looted = nil, nil
local E = body("F130000F0B000004", 28)
local o = { tick = 1000, time = 250, map = 33, x = 0, y = 0, z = 79.8, in_combat = false, free_slots = 9, units = { E }, moving = false }
memory.seen_units = { E }
include("camp").loot(o)
o.tick = 1024
include("camp").loot(o)
expect(#raw == 0 and memory.looted and memory.looted[E.guid], "the loot: refused, the body marked, not walked to", #raw)
-- 5. A run start clears what was set aside: an old shape there is no error.
memory.aside = "x"
local ok, err = pcall(function() memory.seen_units = { B } return wb.approach(B.guid, 2) end)
expect(ok, "an old shape of memory.aside: no error", tostring(err))
-- 6. The spirit healer, 26 yards off at each death: never set aside, and one
--    set aside before is gone to (dg5a 2026-12-25 17:46:51: two ghosts stood).
way, raw, memory.aside = 26, {}, {}
local H = { guid = "F130001975000001", entry = 6491, name = "Spirit Healer", npc_flags = 16385, spirit_healer = true, hostile = false, is_player = false,
            x = -816, y = 2725, z = 112, distance = 26 }
memory.seen_units = { H }
for i = 1, 5 do memory.now = 10000 + 1200 * i wb.approach(H.guid, 3) end
expect(#raw == 5, "the spirit healer at the fifth death: approached", #raw)
memory.aside = { [H.guid] = true }
wb.approach(H.guid, 3)
expect(#raw == 6, "set aside before this rule: approached", #raw)
-- 7. Approaches twenty minutes apart are not two in a row.
raw, memory.aside = {}, {}
local F = body("F130000F0B000005", 26)
memory.seen_units = { F }
for i = 1, 4 do memory.now = 20000 + 1200 * i wb.approach(F.guid, 2) end
expect(#raw == 4, "four approaches twenty minutes apart: approached each time", #raw)
memory.aside = { [F.guid] = { d = 26, n = 1 } }
expect(wb.approach(F.guid, 2) ~= false, "a count of the old shape: counted afresh, no error")
-- 8. Asked for on tick after tick with no step yet: one approach, still beginning
--    (Degdan's five, Uldaman, 2026-12-27 06:15:25: the Keystone, 13 yards off).
raw, memory.aside, memory.now, way = {}, {}, 30000, 14
local K = { guid = "F11001E5D3000026", entry = 124371, name = "Keystone", type = 10, x = -234.7, y = 239.6, z = -49.9, distance = 13 }
memory.seen_units, memory.seen_objects = {}, { K }
for i = 1, 8 do memory.last_tick, memory.now = 5000 + i, 30000 + i / 4 wb.approach(K.guid, 3) end
expect(#raw == 8, "eight ticks in a row before the first step: one approach, not set aside", #raw)
for i = 9, 320 do memory.last_tick, memory.now = 5000 + i, 30000 + i / 4 wb.approach(K.guid, 3) end
expect(memory.aside[K.guid] == "still" and #raw < 300, "and for ever without a step: set aside in the end", #raw)
raw, memory.aside = {}, {}
for i = 1, 3 do memory.last_tick, memory.now = 6000 + 24 * i, 40000 + 6 * i wb.approach(K.guid, 3) end
expect(#raw == 2 and memory.aside[K.guid] == "still", "three, six seconds apart, no nearer: set aside as before", #raw)
-- 9. Broken off twice within two seconds by a walk of ours elsewhere: no approach
--    yet (Degdan's five, Shadowfang Keep, 2026-12-27 15:47:39: Ashcrombe, 12 yards).
local A = { guid = "F130000F0A00000F", entry = 3850, name = "Sorcerer Ashcrombe", x = -240.9, y = 2122.5, z = 81.3, distance = 12 }
raw, memory.aside, memory.seen_objects, memory.seen_units, way = {}, {}, {}, { A }, 12
local function tries(gap)
  for i = 1, 6 do
    memory.last_tick, memory.now = 7000 + gap * i, 50000 + gap * i / 4
    wb.approach(A.guid, 3)
    wb.move_to(-243, 2129, 81)
  end
end
tries(3)
expect(#raw == 6, "broken off every time before the way could be walked: not set aside", #raw)
raw, memory.aside = {}, {}
tries(24)
expect(#raw < 6 and memory.aside[A.guid] == "still", "broken off after time enough and no nearer: set aside as before", #raw)
memory.last_tick, memory.seen_objects = nil, {}
if bad > 0 then error("failed: " .. bad) end
