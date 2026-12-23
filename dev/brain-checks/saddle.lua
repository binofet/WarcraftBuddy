-- In the saddle nothing can be cast. A hunter standing mounted in town with
-- no pet, hurt, gets down and sees to it; the policy's food refused with
-- reason 64 (not while mounted) gets it down too (22 Dec, brawl).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local function world(pet)
  inc, memory = { bars = false }, {}
  local names = { [101] = "Call Pet", [102] = "Revive Pet", [103] = "Mend Pet", [104] = "Brown Wolf", [105] = "Auto Shot", [106] = "Tame Beast", [433] = "Food" }
  local book = {}
  for id = 101, 106 do book[#book + 1] = { id = id, name = names[id], level = 10 } end
  local log, mounted, sky = {}, true, nil   -- sky: wb.outdoors(); nil is a build or a realm that cannot tell
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = i == 104 and 1500 or 0,
                                              range = i == 105 and 35 or 0, range_friend = 40, range_min = 0,
                                              effects = { 0, 0, 0 }, points = { 0, i == 104 and 60 or 0, 0 }, auras = { i == 104 and 78 or 0, i == 104 and 32 or 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return mounted end, outdoors = function() return sky end, auras = function() return {} end, combo_points = function() return 0 end,
    pet = function() if pet == "stowed" then return (not mounted) and "wolf" or nil end return pet end, companion = function() return nil end, item = function() return nil end,
    dismount = function() log[#log + 1] = "dismount"; mounted = false end,
    cast = function(id) log[#log + 1] = names[id]; if names[id] == "Brown Wolf" then mounted = true end return #log end }, { __index = function() return none end })
  local class = include("class")
  local presses = {}
  local auras = {}
  local function o(t, hp)
    return { guid = "me", class = 3, tick = t, time = t / 4, level = 30, health = 1400 * hp, max_health = 1400, power = 1000, max_power = 1000, power_type = 0, base_mana = 500,
             x = 0, y = 0, z = 0, in_combat = false, moving = false, move_remaining = 200, units = {}, items = {}, auras = auras, presses = presses }
  end
  wb.auras = function() return auras end
  return class, o, log, presses, function(m) mounted = m end, auras, function(v) sky = v end
end

do
  local class, o, log = world(nil)
  for t = 1, 20 do class.rest(o(t, 0.4)) end
  local all = table.concat(log, ",")
  local d, call = all:find("dismount", 1, true), all:find("Call Pet", 1, true) or all:find("Revive Pet", 1, true)
  expect(d ~= nil and call ~= nil and d < call, "mounted, no pet, hurt: gets down, then calls its pet", all)
  expect(not all:find("Brown Wolf", 1, true), "and does not mount again while the pet is missing", all)
end
do
  local class, o, log = world(nil)
  for t = 1, 10 do class.pet_errand(o(t, 1)) end
  local all = table.concat(log, ",")
  expect(all:find("dismount", 1, true) == 1, "the pet errand gets a mounted hunter down first", all)
end
do
  local class, o, log, presses = world("wolf")
  class.rest(o(1, 1))
  presses[1] = { id = 7, spell = 999, stage = "failed", reason = 64, age = 0 }   -- the policy's Food
  class.rest(o(2, 1))
  local all = table.concat(log, ",")
  expect(all:find("dismount", 1, true) ~= nil, "food refused for the saddle (64): gets down", all)
end
do
  local class, o, log, _, set = world("wolf")
  set(false)
  for t = 1, 40 do class.rest(o(t, 1)) end
  local all = table.concat(log, ",")
  expect(all:find("Brown Wolf", 1, true) ~= nil, "with its pet and unhurt it still mounts to ride", all)
end
do
  -- Mounting stows the pet: in the saddle wb.pet() is nil. No getting down for that.
  local class, o, log, _, set = world("stowed")
  set(false)
  for t = 1, 400 do class.pet_errand(o(t, 1)) class.rest(o(t, 1)) end
  local all = table.concat(log, ",")
  local downs = select(2, all:gsub("dismount", ""))
  expect(all:find("Brown Wolf", 1, true) ~= nil and downs == 0, "a hunter whose pet is stowed by the mount stays mounted", all)
end
do
  local class, o, log, _, set, auras = world("wolf")
  set(false)
  auras[1] = { spell = 433, name = "Food", remaining = 20 }
  for t = 1, 40 do class.rest(o(t, 1)) end
  expect(not table.concat(log, ","):find("Brown Wolf", 1, true), "eating: no mounting until it is done", table.concat(log, ","))
end
do
  -- wb.outdoors is the server's own inside/outside rule: under a roof the mount is not pressed at
  -- all, so there is no refusal (93) to hear; out from under it the mount is pressed at once,
  -- with no 30 yards or five minutes to wait out.
  local class, o, log, _, set, _, weather = world("wolf")
  set(false)
  weather(false)
  for t = 1, 40 do class.rest(o(t, 1)) end
  expect(#log == 0, "under a roof by the server's word: the mount is not pressed", table.concat(log, ","))
  weather(true)
  class.rest(o(41, 1))
  class.rest(o(42, 1))
  expect(table.concat(log, ","):find("Brown Wolf", 1, true) ~= nil, "under the sky again: mounts at once", table.concat(log, ","))
end
do
  -- Where the server says sky and still refuses (93), the old memory holds: not asked again on the spot.
  local class, o, log, presses, set, _, weather = world("wolf")
  set(false)
  weather(true)
  class.rest(o(1, 1))
  class.rest(o(2, 1))
  local first = #log
  presses[1] = { id = first, spell = 104, stage = "failed", reason = 93, age = 0 }
  for t = 3, 60 do class.rest(o(t, 1)) end
  expect(first >= 1 and #log == first, "refused all the same (93): not pressed again where it stands", table.concat(log, ","))
end
if bad > 0 then error("failed: " .. bad) end
