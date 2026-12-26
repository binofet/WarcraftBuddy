-- A placement by the lead's hand in the middle of a standing intent: nothing
-- kept from before it may walk us back to where we stood. (Thrall,
-- 2026-12-25 10:55: four placements of the Alliance 33s in twenty minutes
-- came from three rules acting on a placement they did not know of: the
-- hearthstone, the fallen-at mark, the smith walk. "Write one check that
-- runs a placement in the middle of each standing intent and see what else
-- does not know of it.")
-- dungeon/party.lua against a stand-in for the harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, said, used = {}, {}, 0
local none = function() end
wb = setmetatable({
  name = "Ragdan",
  move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
  approach = function() return true end,
  use_item = function() used = used + 1 return true end,
  log = function(text) said[#said + 1] = text end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  home = function() return 1, -440, -2650, 96 end,
}, { __index = function() return none end })

-- The Wailing Caverns' meeting place, and a place 3,000 yards from it on the
-- same map where the lead sets us down.
local DOOR = { x = -740.1, y = -2214.2 }
local AWAY = { x = -740.1, y = 785.8 }
local function at(tick, p, names)
  local o = { tick = tick, time = tick / 4, guid = "0000000000000156", map = 1, x = p.x, y = p.y, z = 16.1, facing = 0,
              health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 20, class = 1,
              money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
              in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for i, n in ipairs(names or { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x157 + i), in_view = true, online = true, distance = 4, x = p.x - 2, y = p.y, z = 16.1,
                   health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, dead = false }
  end
  return o
end
local function fresh(mem)
  said, moves, used = {}, {}, 0
  memory = mem or {}
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragdan"
  wb.services = function() return {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
end
-- The moves aimed more than `yards` from where we stand.
local function far_moves(p, yards)
  local n, eg = 0, nil
  for _, m in ipairs(moves) do
    if (m.x - p.x) ^ 2 + (m.y - p.y) ^ 2 > yards * yards then n, eg = n + 1, eg or string.format("%.0f %.0f", m.x, m.y) end
  end
  return n, eg
end
local function tail() local t = {} for i = math.max(1, #said - 5), #said do t[#t + 1] = said[i] end return table.concat(t, " | ") end

-- 1. The trail of crumbs: none of the old ground is "the way we came".
do
  fresh()
  local field = include("field")
  for i = 0, 20 do field.crumb({ map = 1, x = DOOR.x + i * 5, y = DOOR.y, z = 16.1 }) end
  field.crumb({ map = 1, x = AWAY.x, y = AWAY.y, z = 16.1 })
  local b = field.back({ map = 1, x = AWAY.x + 2, y = AWAY.y, z = 16.1 }, 25)
  expect(b == nil or (b.x - AWAY.x) ^ 2 + (b.y - AWAY.y) ^ 2 < 100 * 100, "placed 3,000 yards off: the trail behind us is not the old ground",
         b and string.format("%.0f %.0f", b.x, b.y))
end

-- 2. A shop round begun, the smith 400 yards off; set down 3,000 yards away
-- (the smith now 3,000 yards and more): not walked back to.
do
  fresh()
  local smith = { entry = 1669, x = DOOR.x + 400, y = DOOR.y, z = 16.1 }
  local function services_from(p)
    wb.services = function() return { { entry = 1669, x = smith.x, y = smith.y, z = smith.z, distance = math.sqrt((smith.x - p.x) ^ 2 + (smith.y - p.y) ^ 2) } } end
  end
  wb.path = function(x, y, z) return { length = 3000, partial = false, points = { { x, y, z } } } end
  services_from(DOOR)
  for tick = 1, 60 do
    local o = at(tick, DOOR)
    memory.trained_at = o.level
    memory.heard = memory.heard or {}
    memory.heard.ragmir = { time = o.time, needs = true, short = "b", map = o.map }
    decide(o)
  end
  local begun
  for _, t in ipairs(said) do if string.find(t, "off to the smith", 1, true) then begun = true end end
  expect(begun and far_moves(DOOR, 300) > 0, "the scene: a shop round under way to a smith 400 yards off", tail())
  moves = {}
  services_from(AWAY)
  local ok, err = true, nil
  for tick = 61, 660 do
    local o = at(tick, AWAY)
    memory.heard.ragmir = { time = o.time, needs = true, short = "b", map = o.map }
    ok, err = pcall(decide, o)
    if not ok then break end
  end
  -- (The walk on to the dungeon's door from there is the party's own.)
  local n, eg = 0, nil
  for _, m in ipairs(moves) do
    if (m.x - smith.x) ^ 2 + (m.y - smith.y) ^ 2 < 300 * 300 then n, eg = n + 1, string.format("%.0f %.0f", m.x, m.y) end
  end
  expect(ok and n == 0 and used == 0, "placed 3,000 yards off in a shop round: the old smith is not walked to, no stone",
         tostring(err) .. " far moves " .. n .. " to " .. tostring(eg) .. " stone " .. used .. " | " .. tail())
  wb.path = nil
end

-- 3. Places kept from before the placement: none is walked to from the door.
do
  local OLD = { x = AWAY.x, y = AWAY.y, z = 16.1 }
  local seeds = {
    { "a camp", function() memory.camp = { x = OLD.x, y = OLD.y, z = OLD.z } end },
    { "an anchor held", function() memory.anchor, memory.plan = { x = OLD.x, y = OLD.y, z = OLD.z }, "hold" end },
    { "a pull's spot", function() memory.pull_spot = { x = OLD.x, y = OLD.y, z = OLD.z, map = 1 } end },
    { "a landing", function() memory.landing = { x = OLD.x, y = OLD.y, z = OLD.z, stop = 1, tick = 1, tries = 1 } end },
    { "a trip to the inn", function() memory.inn_go = { run = 1, since = 1 } end },
    { "a door walk found whole", function() memory.far_ask = { key = "x", since = 1, way = "whole" } end },
    { "a shop round's far way", function() memory.shop_far = { map = 1, x = OLD.x, y = OLD.y, since = 1, way = "whole" } end },
    { "a hearthstone begun", function() memory.home_by = { since = 1, map = 1, x = OLD.x, y = OLD.y, n = 1, at = 1 } end },
    { "a retreat", function() memory.retreat = true memory.anchor = { x = OLD.x, y = OLD.y, z = OLD.z } end },
    { "a going", function() memory.going, memory.gone = OLD.x, 1 end },
  }
  for _, s in ipairs(seeds) do
    fresh({ shop = false })
    for tick = 1, 8 do decide(at(tick, DOOR)) end
    s[2]()
    moves, used = {}, 0
    local ok, err = true, nil
    for tick = 9, 600 do
      ok, err = pcall(decide, at(tick, DOOR))
      if not ok then break end
    end
    local n, eg = far_moves(DOOR, 400)
    expect(ok and n == 0 and used == 0, s[1] .. " kept from 3,000 yards off: not walked to, no stone",
           tostring(err) .. " far moves " .. n .. " to " .. tostring(eg) .. " stone " .. used .. " | " .. tail())
  end
end

if bad > 0 then error("failed: " .. bad) end
