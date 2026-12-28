-- Thrown up onto something with no way down (down.lua; the Black Stalker's
-- Levitate, 2026-12-26 15:41): to the edge and over it, by clear air, to
-- ground that leads back to the fight. The world here: a floor at 0, a round
-- cap of twelve yards at 30, solid, walls nowhere.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local W
local function on_cap(x, y) return x * x + y * y <= 144 end
local function fresh(w)
  inc, memory = {}, {}
  W = { x = 0, y = 0, z = 0, t = 1000, hp = 100, said = {}, foe = { x = 3, y = 0, z = 0 }, combat = true, floor = true, jumps = 0 }
  for k, v in pairs(w or {}) do W[k] = v end
  local function level(z) return z > 15 and 30 or 0 end
  wb = setmetatable({ name = "Ann", log = function() end,
    walkable = function(x, y, z, r)
      r = r or 8
      if on_cap(x, y) and math.abs(z - 30) <= r then return x, y, 30 end
      if W.arch and math.abs(z - W.arch) <= r then return x, y, W.arch end
      if W.floor and math.abs(z) <= r then return x, y, 0 end
      return nil
    end,
    sight = function(a, b, c, x, y, z)
      if W.bank and x == a and y == b and c + 2 >= W.bank and z + 2 <= W.bank then return false end   -- rock the walking map leaves out
      if x == nil then return not (W.z > 15 and on_cap(W.foe.x, W.foe.y)) end
      -- through the cap's plate at 30, seen from two yards over the feet: blocked when the line passes it inside the round
      if (c > 15) == (z > 15) then return true end
      local h, l = c, z
      local f = (h + 2 - 30) / (h - l)
      return not on_cap(a + (x - a) * f, b + (y - b) * f)
    end,
    path = function(x, y, z) if W.hole then return { partial = z < 15, points = {} } end W.asked = (W.asked or 0) + 1 if W.asked % 2 == 1 then return nil, "planning" end return { partial = level(z) ~= level(W.z), points = {} } end,
    path_from = function(fx, fy, fz, x, y, z) if W.arch then return { partial = false, points = {} } end if W.hole then return { partial = true, points = {} } end return { partial = W.cut or level(fz) ~= level(z) or W.others == z, points = {} } end,
    auras = function() return W.hover and { { spell = 31719 } } or {} end,
    spell = function(i) return { auras = { i == 31719 and 201 or 0, 0, 0 } } end,
    step = function(x, y, z) W.steps = (W.steps or 0) + 1 W.sink = { x = x, y = y, z = z } return true end,
    jump = function(x, y, z)
      if W.rim and math.sqrt(W.x * W.x + W.y * W.y) < 11.2 then W.refused = (W.refused or 0) + 1 return nil, "in the way" end
      if W.rim and x < 0 then W.refused = (W.refused or 0) + 1 return nil, "in the way" end
      W.jumps = W.jumps + 1 W.air = { x = x, y = y, z = z, from = W.z } return true end,
  }, { __index = function() return function() end end })
end
local function tick(n)
  for _ = 1, n do
    W.t = W.t + 1
    if W.go then
      local d = math.sqrt((W.go.x - W.x) ^ 2 + (W.go.y - W.y) ^ 2)
      if d <= 1.75 then W.x, W.y, W.go = W.go.x, W.go.y, nil else W.x, W.y = W.x + (W.go.x - W.x) / d * 1.75, W.y + (W.go.y - W.y) / d * 1.75 end
    end
    if W.sink then
      W.z = math.max(W.sink.z, W.z - 1)
      if W.z <= W.sink.z then W.x, W.y, W.sink = W.sink.x, W.sink.y, nil end
    end
    if W.air then
      W.z = W.z - 6
      if W.z <= W.air.z then W.x, W.y, W.z, W.air = W.air.x, W.air.y, W.air.z, nil end
    end
    local foe = { guid = "F", name = "The Black Stalker", hostile = true, dead = false, unit_flags = 0x80000, x = W.foe.x, y = W.foe.y, z = W.foe.z }
    W.held = include("down").step({ guid = "me", tick = W.t, time = W.t / 4, map = 546, x = W.x, y = W.y, z = W.z, health = W.hp, max_health = 100, run_speed = 7,
      in_combat = W.combat, moving = W.go ~= nil or W.air ~= nil or W.sink ~= nil, units = W.combat and { foe } or {}, party = { { guid = "D", name = "Dee", in_view = true, x = 80, y = 5, z = W.others or 0 }, { guid = "L", name = "Lee", in_view = true, x = 5, y = 5, z = 0 } }, auras = {} },
      { say = function(_, t) W.said[#W.said + 1] = t end, go = function(_, p) W.go = { x = p.x, y = p.y } end, hands = W.hands })
  end
end
local function lines() return table.concat(W.said, " | ") end

fresh() tick(8) W.z = 30 tick(400)
expect(W.jumps == 1 and W.z == 0 and not on_cap(W.x, W.y), "thrown up on the cap: over its edge, once, down beside it", W.jumps .. " z " .. W.z .. " " .. lines())
expect(memory.perched == nil and lines():find("down again", 1, true), "and nothing of it is left", lines())

fresh() W.z = 30 tick(400)
expect(W.jumps == 0, "up there by its own walk: stays", W.jumps)
include("down").told() tick(400)
expect(W.jumps == 1, "told that it was thrown: down", W.jumps)

fresh() tick(8) W.foe = { x = 30, y = 0, z = 0 } W.z = 30 tick(400)
expect(W.jumps == 0, "a caster that sees the enemy from up there: stays and shoots", W.jumps)
W.combat = false tick(400)
expect(W.jumps == 1, "the fight over: down to the others", W.jumps .. " " .. lines())
fresh({ hands = true }) tick(8) W.foe = { x = 30, y = 0, z = 0 } W.z = 30 tick(400)
expect(W.jumps == 1, "one that fights hand to hand: down, seen or not", W.jumps)

fresh({ others = -30 }) tick(8) W.foe = { x = 30, y = 0, z = 0 } W.z = 30 tick(20) W.combat = false tick(600)
expect(W.jumps == 1 and W.z == 0, "over, one of us at the door a storey lower with no way there: down to where we stood", W.jumps .. " " .. lines())
fresh({ others = -30 }) W.foe = { x = 30, y = 0, z = 0 } W.z = 30 tick(8) include("down").told() W.combat = false tick(600)
expect(W.jumps == 1 and W.z == 0 and lines():find("no way down to Lee", 1, true), "where we stood not known: down to the nearest of us", W.jumps .. " " .. lines())

-- Left in the air beside the cap (Ourdan, 16:16:00): down before any walk.
fresh({ hover = true }) W.x = 20 tick(8) W.z = 52 W.go = { x = 0, y = 0 } tick(1)
expect(W.held and W.sink and W.jumps == 0, "in the air, hovering: straight down at once, though a walk was under way", lines())
W.go = nil tick(80)
expect(W.z == 0 and W.jumps == 0 and not W.held and #W.said == 1, "on the floor, by steps of 25 yards at most, no fall, said once", W.z .. " steps " .. tostring(W.steps) .. " " .. lines())
fresh() W.x = 20 tick(8) W.z = 25 tick(40)
expect(W.z == 0 and W.jumps == 1, "in the air without the spell's flight: a fall", W.z .. " " .. lines())
-- On rock that the walking map leaves out (Oulmir, 2026-12-26 17:10:20, the bank of a pool).
fresh({ bank = 25 }) W.x = 20 tick(8) W.z = 25 tick(40)
expect(W.jumps == 0 and not W.held and not lines():find("left in the air", 1, true), "on a bank with no walking map: not in the air, no jump", W.jumps .. " " .. lines())
fresh({ bank = 25, hover = true }) W.x = 20 tick(8) W.z = 52 tick(1)
expect(W.held, "in the air well above such a bank: down", lines())
-- A hole in the map's floor, not in the ground's (Gardan's mage, Stratholme, 2026-12-27 10:43:00): a way from here, none from below.
fresh({ hole = true }) W.x = 20 W.z = 30 tick(8) W.z = 27 tick(40)
expect(W.jumps == 0 and W.z == 27 and lines():find("we stand", 1, true) and #W.said == 1, "a hole in the map where a way leads on, none back from the floor below: no jump, said once", W.jumps .. " " .. lines())
expect(memory.perched == nil, "and forgotten", tostring(memory.perched))
fresh({ hp = 5 }) W.x = 20 tick(8) W.z = 40 tick(40)
expect(W.jumps == 0, "a fall that would kill: not taken", lines())

fresh({ hp = 20 }) tick(8) W.z = 30 tick(400)
expect(W.jumps == 0 and lines():find("healed first", 1, true), "too weak for the fall: not yet, said", lines())
W.hp = 90 tick(100)
expect(W.jumps == 1, "healed: down", W.jumps)

-- The client refuses a jump my own look found clear: the next one, till one is taken.
fresh({ rim = true }) tick(8) W.z = 30 tick(1500)
expect(W.jumps == 1 and W.z == 0, "refused at one place or one way: another is tried", W.jumps .. " refused " .. tostring(W.refused) .. " " .. lines())

fresh({ cut = true }) tick(8) W.z = 30 tick(600)
expect(W.jumps == 0, "no landing that leads to the fight: no jump", W.jumps)
fresh({ floor = false }) tick(8) W.z = 30 tick(600)
expect(W.jumps == 0 and lines():find("no place to jump from", 1, true) and #W.said == 1, "no ground below: said once, no jump", lines())

fresh() tick(8) W.z = 3 tick(4) W.z = 0 tick(40)
expect(W.jumps == 0 and not W.held, "knocked up and down again on the floor: nothing", lines())
fresh() memory.perched = { goal = 3 } memory.height = "x" tick(8)
expect(memory.perched == nil, "kept of another shape: no error", "")
fresh() tick(8) W.z = 30 tick(8) W.combat, W.z, W.x = false, 0, 40 tick(40)
expect(W.jumps == 0 and memory.perched == nil, "on the floor by other means: forgotten", lines())
-- Razorfen Kraul's bridge, 2026-12-28 04:05:31: 34 yards over the floor, the bridge's crown 3.7 over the feet; from below a way leads up again (958 yards).
fresh({ x = 30, z = 38, arch = 37.7 }) tick(8) W.z = 34 tick(40)
expect(W.z == 34 and not W.steps and W.jumps == 0 and not W.held and lines():find("on an arch, we stand", 1, true) and #W.said == 1, "under the crown of an arch: not let down, said once", W.z .. " " .. lines())
fresh({ x = 30, z = 12, arch = 37.7 }) memory.perched = "thrown" tick(1)
expect(W.held, "a ledge farther over us than the floor below: in the air, down", lines())
fresh({ x = 30, z = 38, arch = 37.7, hover = true }) tick(8) W.z = 34 tick(4)
expect(not lines():find("on an arch", 1, true), "held up by a spell under such a ledge: as before", lines())
if bad > 0 then error("failed: " .. bad, 0) end
