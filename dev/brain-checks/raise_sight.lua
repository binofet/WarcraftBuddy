-- raid/raise.lua: a body near by but behind a wall is walked up to once the
-- spell was refused for want of sight, and raised from there.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local body = { guid = "b1", name = "Tank", online = true, in_view = true, dead = true, health = 0, max_health = 100, distance = 14, x = 0, y = 0, z = 0, class = 1 }
local pressed, walked = 0, nil
wb = setmetatable({ name = "Healer",
  spellbook = function() return { { id = 1, name = "Resurrection", level = 1 } } end, spell_count = function() return 1 end,
  spell = function() return { name = "Resurrection", cost = 0, cost_percent = 0, power_type = 0, cast_time = 10, range = 30 } end,
  auras = function() return {} end, cooldown = function() return 0 end, items = function() return {} end,
  cast = function() pressed = pressed + 1 return true end, approach = function(_, yards) walked = yards return true end,
  roster = function() return { raid = false, members = { body } } end }, { __index = function() return none end })
memory = {}
local raise = include("raid/raise")
local function look(tick, presses)
  return { tick = tick, time = tick / 4, guid = "h1", class = 5, level = 60, x = 0, y = 14, z = 0, map = 34, health = 100, max_health = 100, power = 900, max_power = 1000, power_type = 0,
    base_mana = 1000, units = {}, party = { body }, presses = presses or {}, items = {}, in_combat = false, moving = false, free_slots = 5 }
end
expect(raise.run(look(10)) and pressed == 1 and not walked, "a body fourteen yards off is raised from there", pressed)
raise.run(look(12, { { spell = 1, stage = "failed", reason = 47, age = 0.4 } }))
expect(walked == 4, "refused for want of sight: up to the body", walked)
body.distance = 4
raise.run(look(60, {}))
expect(pressed == 2, "and pressed again from beside it", pressed)
if bad > 0 then error("failed: " .. bad) end
