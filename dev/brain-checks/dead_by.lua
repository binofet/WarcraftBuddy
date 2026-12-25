-- Dead outside within 60 yards of a living creature far above us: no raiser
-- can come there. After twenty seconds the spirit is released, said, and
-- takes the spirit healer; the body is not walked back to. (The Alliance
-- five's tank in the Bulwark by High Executor Derrington, level 61,
-- 2026-12-25 08:08:13: "waiting to be raised, a raiser lives" for seven
-- minutes, the priest 140 yards off.) With nothing such near, the owner's
-- rule as ever: no release while a raiser lives.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, released, asked, moved = {}, 0, 0, 0
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function scene(opt)
  said, released, asked, moved = {}, 0, 0, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end,
    release = function() released = released + 1 end, spirit_healer = function() asked = asked + 1 end,
    move_to = function() moved = moved + 1 return true end, approach = function() moved = moved + 1 return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return { { x = 1900, y = -700, z = 50 } } end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smarm")
  memory.woke = "used"
  if opt.shape then memory.died = { tick = 1, by = "x" } end
  for tick = 1, opt.ticks or 120 do
    local ghost = opt.ghost_from and tick >= opt.ghost_from
    memory.now = tick / 4
    memory.heard = memory.heard or {}
    memory.heard["degmir"] = { time = tick / 4, map = 0, role = "healer", close = false }
    local o = { tick = tick, time = tick / 4, guid = "000000000000015B", map = 0, x = 1701, y = -679, z = 48, facing = 0, health = 0,
                max_health = 1249, power = 0, max_power = 100, power_type = 1, level = 32, class = 1, money = 1000, free_slots = 20,
                items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0,
                dead = true, ghost = ghost or false,
                party = { { name = "Degmir", guid = "000000000000015C", online = true, in_view = false, health = 883, max_health = 883, power = 900,
                            max_power = 900, power_type = 0, dead = false, distance = 140, level = 32 } } }
    if opt.level then
      o.units[1] = { guid = "F130002A1B000001", entry = 10837, name = "High Executor Derrington", hostile = true, dead = false, is_player = false, health = 3000,
                     max_health = 3000, level = opt.level, distance = opt.distance or 20, x = 1690, y = -679, z = 48, unit_flags = 0 }
    end
    decide(o)
  end
end
scene({ level = 61 })
expect(released > 0 and has("dead by High Executor Derrington (level 61), far above our 32"), "dead by one 29 levels over us, a raiser alive far off: released after twenty seconds, said",
       released .. " | " .. table.concat(said, " | "))
scene({ level = 61, ticks = 60 })
expect(released == 0, "under twenty seconds: not yet", released)
scene({ level = 35 })
expect(released == 0 and has("waiting to be raised, a raiser lives"), "dead by one three levels over us: the raiser is waited for as ever", released .. " | " .. table.concat(said, " | "))
scene({ level = 61, distance = 90 })
expect(released == 0, "it stands 90 yards from the body: the raiser is waited for", released)
scene({})
expect(released == 0, "nothing near: the raiser is waited for", released)
scene({ level = 61, ghost_from = 100, ticks = 130 })
expect(released > 0 and moved > 0, "a ghost after it: to the spirit healer, not to the body", released .. " moved " .. moved)
do
  local ok, err = pcall(scene, { level = 61, shape = true })
  expect(ok, "a death mark of another shape: no error", tostring(err))
end
if bad > 0 then error("failed: " .. bad) end
