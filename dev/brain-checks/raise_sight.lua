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
expect(walked == 1, "refused for want of sight: up to the body", walked)
body.distance = 1
raise.run(look(60, {}))
expect(pressed == 2, "and pressed again from beside it", pressed)
if bad > 0 then error("failed: " .. bad) end

-- Refused three times from on top of the body: said, and that body is tried no more.
do
  memory = {}
  body.distance = 1
  local n = pressed
  for i = 0, 2 do
    raise.run(look(400 + i * 80))
    raise.run(look(404 + i * 80, { { spell = 1, stage = "failed", reason = 47, age = 0.4 } }))
  end
  expect(raise.refused(body.guid), "refused three times on the body: given up", tostring(memory.raise_refused and memory.raise_refused[body.guid]))
  local before = pressed
  raise.run(look(900))
  expect(pressed == before, "and not pressed on that body again", pressed - before)
end

-- A body against a wall, 2.9 yards the nearest the ground lets us: given up as well, so that it
-- releases (Oulmir over Oulbel, 2026-12-26 22:35). While we do get nearer, nothing is counted.
do
  local function stand(moves)
    memory = {}
    body.distance = moves and 14 or 2.9
    local y, shown = body.distance, {}
    for tick = 2000, 2400 do
      local n = pressed
      local o = look(tick, shown)
      o.y = y
      raise.run(o)
      if raise.refused(body.guid) then return tick - 2000 end
      if moves and walked and y > 4 then y = y - 1.75 body.distance = y end
      walked = nil
      shown = pressed > n and { { spell = 1, stage = "failed", reason = 47, age = 0.2 } } or {}
    end
  end
  local after = stand(false)
  expect(after, "no nearer than 2.9 yards, refused each time: given up", after)
  memory = {} body.distance = 14
  raise.run(look(3000)) raise.run(look(3001, { { spell = 1, stage = "failed", reason = 47, age = 0.2 } }))
  for i = 1, 5 do local o = look(3001 + i * 4) o.y = 14 - i * 1.75 body.distance = o.y raise.run(o) end
  local n = memory.raise_near and memory.raise_near[body.guid]
  expect(not raise.refused(body.guid) and not (n and n.stuck), "on the way to it: not taken for as near as we get", tostring(n and n.stuck))
  body.dead = false
  raise.run(look(3100))
  expect(not (memory.raise_near and memory.raise_near[body.guid]), "up again: forgotten")
  memory = { raise_near = 5 } body.dead, body.distance = true, 2.9
  expect(pcall(stand, false), "another shape of it in the memory does no harm")
end
if bad > 0 then error("failed: " .. bad) end
