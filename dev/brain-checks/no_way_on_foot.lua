-- No way on foot (Thrall, 2026-12-24 09:36): dga walked a partial path from
-- Ironforge to its end on the hill 139 yards above Gnomeregan's door and
-- stood there. Outside, the leader does not walk a path that ends more than
-- 30 yards from its goal, height counted, nor between a door marked cut off
-- and anywhere 200 yards from it; says so at once and asks to be placed.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moved = {}, 0
local none = function() end
local function base(name, path)
  said, moved = {}, 0
  local t = {
    name = name, log = function(s) said[#said + 1] = s end,
    keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    items = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() moved = moved + 1 return true end, approach = function() return true end,
    path = path,
  }
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  -- (Its own row has no such mark any more: by the lift, by_lift.lua. The rule is for the doors that have.)
  include("instances").instances.gnomer.outside.cut_off = "the door is under the hill, its lift not on the walking map"
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function run(name, instance, at, ticks, keep, each)
  if not keep then on_input("instance " .. instance) end
  memory.woke = "used"
  for tick = 1, ticks do
    if each then each(at, tick) end
    local o = { tick = 40000 + tick, time = (40000 + tick) / 4, guid = "0000000000000156", map = at.map, x = at.x, y = at.y, z = at.z, facing = 0,
                health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, base_mana = 0, level = 28, class = 1, money = 10000,
                free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false,
                moving = false, move_remaining = 0, dead = false, ghost = false }
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = at.x + 2, y = at.y, z = at.z, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 28, dead = false }
    end
    decide(o)
  end
end

-- 1. The way to Shadowfang's door ends 140 yards short of it, up a hill: not walked, said, asked.
base("Ragdan", function(x, y, z) return { points = { { -300, 1500, 60 }, { -230, 1576, 217 } }, length = 200, partial = true } end)
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 40)
expect(has("no way on foot to") and has("yards short of it; not walking it: place us there, please") and moved == 0,
       "a partial path ending 140 yards short of the door: not walked, asked to be placed", moved .. " | " .. table.concat(said, " | "))
-- 2. A whole path: walked.
base("Ragdan", function(x, y, z) return { points = { { -300, 1500, 60 }, { x, y, z } }, length = 200, partial = false } end)
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 40)
expect(not has("no way on foot") and moved > 0, "a whole path: walked", moved .. " | " .. table.concat(said, " | "))
-- 3. Partial, but ending 10 yards short: walked.
base("Ragdan", function(x, y, z) return { points = { { x + 10, y, z } }, length = 200, partial = true } end)
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 40)
expect(not has("no way on foot") and moved > 0, "a partial path ending 10 yards short: walked", moved .. " | " .. table.concat(said, " | "))
-- 4. Still planning: walked meanwhile, asked again.
local asked = 0
base("Ragdan", function() asked = asked + 1 return nil, "planning" end)
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 40)
expect(not has("no way on foot") and moved > 0 and asked > 1, "still planning: walked meanwhile, asked again", moved .. " " .. asked)
-- 5. Gnomeregan's door is cut off: from 600 yards off, not walked even on a whole path; said why.
base("Degdan", function(x, y, z) return { points = { { x, y, z } }, length = 700, partial = false } end)
run("Degdan", "gnomer", { map = 0, x = -5163, y = 330, z = 400 }, 40)
expect(has("under the hill, its lift not on the walking map") and moved == 0, "Gnomeregan's door, cut off: not walked from 600 yards, said why",
       moved .. " | " .. table.concat(said, " | "))
-- 6. A member (not the leader) is not held by it.
base("Ragmir", function(x, y, z) return { points = { { -230, 1576, 217 } }, length = 200, partial = true } end)
run("Ragmir", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 40)
expect(not has("no way on foot"), "a member: not held", table.concat(said, " | "))
-- 7. Blackfathom's door, cut off too (Thrall 09:47): not walked from the shore 400 yards off.
base("Ragdan", function(x, y, z) return { points = { { x, y, z } }, length = 500, partial = false } end)
run("Ragdan", "bfd", { map = 1, x = 4000, y = 450, z = 10 }, 40)
expect(has("the cliff above it") and moved == 0, "Blackfathom's door, cut off: not walked from 400 yards, said why", moved .. " | " .. table.concat(said, " | "))
-- 8. "noshop" on a supply trip: the trip is over.
base("Ragdan", function(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance sfk")
memory.resupply, memory.shop = true, { x = 1, y = 1, z = 1 }
on_input("noshop")
expect(memory.resupply == nil and memory.shop == false and has("the supply trip over"), "noshop on a supply trip: the trip over", tostring(memory.resupply))
-- 9. The ask starts with a fixed head (Thrall): "PLACE US <leader> <instance>: ".
base("Ragdan", function(x, y, z) return { points = { { -300, 1500, 60 }, { -230, 1576, 217 } }, length = 200, partial = true } end)
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 40)
expect(has("PLACE US ragdan sfk: no way on foot"), "the ask to be placed starts PLACE US ragdan sfk", table.concat(said, " | "))
-- 10. A shopping list made in another town, its stop 1,900 yards off (dga
--     09:44, placed at Gnomeregan's door with an Ironforge stop open): dropped.
base("Degdan", function(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance gnomer")
memory.resupply = true
memory.shop = { x = -4969, y = -1285, z = 510, map = 0, made_gap = 40, after = nil }
run("Degdan", "gnomer", { map = 0, x = -5163, y = 635, z = 248 }, 40, true)
expect(not has("PLACE US"), "on the door's level 293 yards off: walked in, not asked to be placed", table.concat(said, " | "))
expect(has("the shopping list made elsewhere dropped") and (type(memory.shop) ~= "table" or memory.shop.x ~= -4969),
       "a list from another town: dropped", table.concat(said, " | "))
-- 11. On the way to the town it was made for (nearer than when made): kept.
base("Ragdan", function(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance sfk")
memory.resupply = true
memory.shop = { x = -600, y = 1500, z = 60, map = 0, made_gap = 1400, after = nil }
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 10, true)
expect(not has("made elsewhere dropped") and type(memory.shop) == "table" and memory.shop.x == -600, "on the way to its town: kept", table.concat(said, " | "))
-- 11b. A smith across Blackfathom's cliff from its door (dgh 11:46): the
--      ask names the smith, not the dungeon.
base("Ragdan", function(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance bfd")
memory.resupply = true
memory.shop = { x = 5096, y = -360, z = 357, map = 1, made_gap = 1445, after = nil, smith = { x = 5096, y = -360, map = 1 } }
run("Ragdan", "bfd", { map = 1, x = 4249, y = 748, z = -24 }, 40, true)
expect(has("PLACE US ragdan the smith at 5096 -360 map 1 (shopping): no way on foot to the smith"),
       "a smith across the cliff: the ask names the smith", table.concat(said, " | "))
-- 11c. A stop after the smith nobody can walk to (dg4a 2026-12-25 13:49:48,
--      Stormwind's mage trainer behind a portal): left out, no ask; on to the
--      next stop, or the round is done, a supply trip with it.
local function short_of(x, y, z) return { points = { { x + 24, y, z + 31 } }, length = 500, partial = true } end
base("Ragdan", function(x, y, z) if x == -900 then return short_of(x, y, z) end return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance sfk")
memory.shop = { x = -900, y = 1500, z = 30, map = 0, made_gap = 900, after = { x = -600, y = 1500, z = 60, map = 0, made_gap = 900 } }
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 20, true)
expect(has("no way on foot to a shop stop at -900") and has("on to the next") and not has("PLACE US") and type(memory.shop) == "table" and memory.shop.x == -600 and moved > 0,
       "a trainer nobody can walk to: left out, on to the next stop", moved .. " | " .. table.concat(said, " | "))
base("Ragdan", function(x, y, z) if x == -900 then return short_of(x, y, z) end return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance sfk")
memory.resupply = true
memory.shop = { x = -900, y = 1500, z = 30, map = 0, made_gap = 900 }
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 20, true)
expect(has("the round is done") and has("resupplied: back in") and not has("PLACE US") and memory.shop == false and memory.resupply == nil,
       "the last stop such a one: the round is done", tostring(memory.shop) .. " | " .. table.concat(said, " | "))
-- 12. An old-shape list (no map, no made_gap): kept as before.
base("Ragdan", function(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end)
on_input("instance sfk")
memory.resupply = true
memory.shop = { x = -600, y = 1500, z = 60 }
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 10, true)
expect(not has("made elsewhere dropped") and type(memory.shop) == "table", "an old-shape list: kept", table.concat(said, " | "))
-- 13. The "no" given far off, then placed by the door (Degdan 10:00, placed
--     14 yards from Gnomeregan's portal, stood on the answer from Kharanos):
--     asked again there, and walked in.
base("Degdan", function(x, y, z) return { points = { { x, y, z } }, length = 700, partial = false } end)
run("Degdan", "gnomer", { map = 0, x = -5163, y = 330, z = 400 }, 20)
local before = moved
said = {}
run("Degdan", "gnomer", { map = 0, x = -5163, y = 915, z = 257 }, 20, true)
expect(has("PLACE US") == nil and moved > before, "the no given 600 yards off, then placed by the door: walked in", moved .. " " .. before .. " | " .. table.concat(said, " | "))
-- 14. The road to the stop winds away from it for 600 yards (dg4a before
-- Razorfen Kraul, 2026-12-27 22:38:52, 22:40:54, 22:43:01): the list is kept.
local function whole(x, y, z) return { points = { { x, y, z } }, length = 50, partial = false } end
base("Ragdan", whole)
on_input("instance sfk")
memory.shop = { x = -900, y = 1500, z = 60, map = 0, made_gap = 500 }
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 120, true, function(at) at.x = at.x + 5 end)
expect(not has("made elsewhere dropped") and type(memory.shop) == "table" and memory.shop.x == -900, "a road that winds away from the stop: the list is kept", table.concat(said, " | "))
-- 15. Placed 600 yards farther off in one go, on the same map: dropped, as ever.
base("Ragdan", whole)
on_input("instance sfk")
memory.shop = { x = -900, y = 1500, z = 60, map = 0, made_gap = 500 }
run("Ragdan", "sfk", { map = 0, x = -400, y = 1500, z = 60 }, 80, true, function(at, tick) if tick == 60 then at.x = 200 end end)
expect(has("made elsewhere dropped"), "placed 600 yards farther off in one go: dropped", table.concat(said, " | "))
-- 16. A last look of another shape: no error, judged by the list's making.
base("Ragdan", whole)
on_input("instance sfk")
memory.shop = { x = -900, y = 1500, z = 60, map = 0, made_gap = 500, last_gap = "x" }
run("Ragdan", "sfk", { map = 0, x = 200, y = 1500, z = 60 }, 40, true)
expect(has("made elsewhere dropped"), "a last look of another shape: judged by the list's making", table.concat(said, " | "))
if bad > 0 then error(bad .. " wrong") end
