-- A press beside the class's own (dungeon/camp.lua, press) waits for the global cooldown, and is not put
-- to rest for it. (Degvar at Archaedas, 27 Dec 2026, 05:24:17: Banish refused five times in the global
-- cooldown of his own Life Tap or Corruption, the Warder never banished.)
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
-- The class presses whenever it is free; Banish is asked for first, each tick. The tick at which it is taken.
local function run(gcd, class_from)
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  local now, taken, refused = 0, nil, 0
  local book = { { id = 710, name = "Banish", level = 60, passive = false } }
  wb = setmetatable({ name = "Degvar", spellbook = function() return book end, spell_count = function() return 1 end,
    spell = function() return { name = "Banish", cost = 0, cost_percent = 0, power_type = 0, cast_time = 1.5, gcd = gcd } end,
    cast = function() if gcd ~= 0 and memory.pressed and now - memory.pressed < 6 then refused = refused + 1 else taken = taken or now end end,
  }, { __index = function() return function() return nil end end })
  local camp = include("camp")
  memory.pressed = class_from
  for tick = 1, 60 do
    now = tick
    local obs = { tick = tick, class = 9, power = 100, max_power = 100, power_type = 0, base_mana = 100, presses = {}, units = {}, guid = "me" }
    if not camp.press(obs, "Banish", "w") and (tick - (memory.pressed or -9)) >= 6 then memory.pressed = tick end
    if taken then break end
  end
  return taken or 99, refused
end
local t, n = run(1.5, 0)
expect(t == 6 and n == 0, "in the global cooldown: pressed when it ends, not refused once", t .. ", refused " .. n)
t, n = run(0, 0)
expect(t == 1 and n == 0, "a spell that costs none: pressed at once", t .. ", refused " .. n)
t, n = run(nil, 0)
expect(n >= 1, "a client that does not say: as before", t .. ", refused " .. n)
t, n = run(1.5, nil)
expect(t == 1, "nothing pressed yet: at once", t)
if bad > 0 then error(bad .. " wrong") end
