-- A follower in the lake, the leader beyond a wall in it: party.lua's own swim
-- asks dungeon/dive.lua, and the dive holds the tick (Blackfathom Deeps).
SWIM, MOVED, BREATH, WATER, SWAM, SWIM_NO = false, nil, nil, true, nil, nil
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function base(name, path)
  said = {}
  local t = {
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() APPROACHED = true return true end,
    path = path or function() return { length = 10, points = 2 } end,
    water = WATER and function(x, y, z) if x < -300 then return 9, -56, -65 end end or nil,
    swim_to = WATER and function(x, y, z) if SWIM_NO or (WALL_BELOW and z < -58) then return false, SWIM_NO or "a wall is in the way" end SWAM = { x = x, y = y, z = z } return true end or nil, swimming = function() return SWIM end, breath = function() if BREATH and SWIM then return BREATH[1], BREATH[2] end end,
    move_to = function(x, y, z) MOVED = { x = x, y = y, z = z } return true end, sight = function() return true end, spell = function() return nil end,
  }
  if not WATER then t.water, t.swim_to = nil, nil end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = guid, map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end


-- Surface -56, bed -76; a wall at x = -340 down to -64.
local at, to = { x = -346, y = 220, z = -57 }, nil
local function blocked(ax, az, bx, bz)
  if az < -77 or bz < -77 then return true end
  if (ax < -340) == (bx < -340) then return false end
  return az + (bz - az) * ((-340 - ax) / (bx - ax)) > -64
end
base("Ragsyn", function() return { length = 40, partial = true, points = { { -346, 220, -57 } } } end)
wb.water = function(_, _, z) if z < -55 then return 20, -56, -76 end end
wb.sight = function(a, _, c, d, _, f) if not d then return true end return not blocked(a, c + 2, d, f + 2) end
wb.swimming = function() return true end
wb.swim_to = function(x, y, z)
  if blocked(at.x, at.z + 1, x, math.min(z + 1, -56)) then return false, "not swimming: a wall is in the way" end
  to = { x = x, y = y, z = z } return true
end
memory.woke, memory.on_map, memory.arrived = "used", 48, 0
on_input("instance bfd")
local low, through = 0, nil
for t = 1, 200 do
  local d = to and math.sqrt((to.x - at.x) ^ 2 + (to.y - at.y) ^ 2 + (to.z - at.z) ^ 2) or 0
  if d > 0.1 then local k = math.min(1, 1.2 / d) at = { x = at.x + (to.x - at.x) * k, y = at.y + (to.y - at.y) * k, z = at.z + (to.z - at.z) * k } end
  local o = obs_of(40000 + t, "0000000000000158", 48, at.x, at.y, at.z)
  o.moving = d > 0.1
  o.party[1] = { name = "Ragdan", guid = "0000000000000156", unit = 255, in_view = true, online = true, distance = 325 - math.abs(at.x) + 0, x = -325, y = 220, z = -57,
                 health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 26, dead = false, is_leader = true }
  o.party[1].distance = math.abs(at.x + 325)
  o.party_leader = "0000000000000156"
  memory.now = o.time
  on_message("Ragdan", "st walk 48 -325.0 220.0 -57.0 none -325.0 220.0 -57.0 none 0 0 0")
  decide(o)
  low = math.min(low, at.z)
  if at.x > -338 then through = through or t end
end
expect(has("dive: under it") and through and low < -63, "under the wall to the leader", table.concat(said, " | "))
expect(through and through < 100, "in under twenty-five seconds", through)
expect(math.abs(at.x + 325) < 9, "and by him at the end", at.x)

-- Short of air behind that wall, the place we breathed at beyond it: under it
-- in time (Joxfay and Delzin, dg4a, 2026-12-26 13:58:28 to 14:00:06: the search
-- begun and never gone on with, both drowned).
local function airless(airs, first)
  at, to = { x = -346, y = 220, z = -60 }, nil
  local swim = wb.swim_to
  base("Ragsyn", function() return { length = 40, partial = true, points = { { -346, 220, -57 } } } end)
  wb.water = function(_, _, z) if z < -55 then return 20, -56, -76 end end
  wb.sight = function(a, _, c, d, _, f) if not d then return true end return not blocked(a, c + 2, d, f + 2) end
  wb.swimming, wb.swim_to = function() return true end, swim
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  memory.airs = airs
  if first then memory.dive_no = first end
  local left = 89
  for t = 1, 356 do
    local d = to and math.sqrt((to.x - at.x) ^ 2 + (to.y - at.y) ^ 2 + (to.z - at.z) ^ 2) or 0
    if d > 0.1 then local k = math.min(1, 1.2 / d) at = { x = at.x + (to.x - at.x) * k, y = at.y + (to.y - at.y) * k, z = at.z + (to.z - at.z) * k } end
    left = 89 - t / 4
    if at.x > -338 then return left end
    wb.breath = function() return left, 180 end
    local o = obs_of(50000 + t, "0000000000000158", 48, at.x, at.y, at.z)
    o.moving = d > 0.1
    memory.now = o.time
    decide(o)
  end
  return nil
end
local spare = airless({ { x = -330, y = 220, z = -57, map = 48 } })
expect(spare and spare > 45, "short of air, a wall before it: under it with breath to spare", tostring(spare) .. " " .. table.concat(said, " | "))
spare = airless({ { x = -330, y = 220, z = -57, map = 48 }, { x = -330, y = 245, z = -57, map = 48 } },
                { to = { x = -330, y = 245, z = -57 }, at = { x = -346, y = 220, z = -60 }, tick = 50000 })
expect(spare and spare > 45, "no way to the last such place: to the one before", tostring(spare) .. " " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
