-- The twenty-four units shown are the nearest: among a designer's markers
-- and the dead, a creature on one of ours farther off is not among them. It is
-- fought all the same; an idle one is not put in. (The Horde 22s, Shadowfang
-- Keep, 2026-12-25 22:31:31: "fight 5 over" with a worg on the hunter thirty
-- yards off, the hunter dead ten seconds later, "foes: none".)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, asked, last = {}, 0, nil
local function has(t) local n = 0 for _, s in ipairs(said) do if string.find(s, t, 1, true) then n = n + 1 end end return n > 0 and n or nil end
local ME, HUNTER, PET, WORG = "000000000000015B", "000000000000015C", "f14000039a000002", "f130000f1600003c"
-- As the client gives it (lua_brain.cpp, l_foes): no name, no flags, no auras.
local function foe(opt)
  return { guid = WORG, target = opt.target, entry = opt.entry or 3862, level = 32, health = opt.dead and 0 or 900, max_health = 900, casting_spell = opt.casting or 0,
           cast_remaining = 0, x = 1730, y = -679, z = 48, distance = 30, is_player = false, dead = opt.dead or false,
           in_combat = not opt.idle, on_group = opt.target == ME or opt.target == HUNTER, hostile = true }
end
local function scene(opt)
  said, asked = {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end,
    foes = opt.no_foes and none or function(range) asked = asked + 1 assert(range <= 60) return { foe(opt) } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, auras = function() return {} end, move_to = function() return true end,
    approach = function() return true end, combo_points = function() return 0 end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smarm")
  memory.woke = "used"
  if opt.shape then memory.crowd_names, memory.crowd_said, memory.was_on = "x", "x", "x" end
  for tick = 1, opt.ticks or 40 do
    memory.now = tick / 4
    memory.heard = memory.heard or {}
    memory.heard["bertok"] = { time = tick / 4, map = 189, role = "ranged", close = true }
    if opt.lately then memory.was_on = memory.was_on or {} memory.was_on[WORG] = tick / 4 - 5 end
    local units = {}
    if opt.named and tick == 1 then units[1] = { guid = "f130000f16000099", entry = 3862, name = "Slavering Worg", hostile = true, dead = true, is_player = false,
      health = 0, max_health = 900, level = 32, distance = 9, x = 1705, y = -671, z = 48, unit_flags = 0, target = "0000000000000000", auras = {} } end
    for i = #units + 1, opt.shown or 24 do
      units[i] = { guid = string.format("f130008eb20000%02x", i), entry = 36530, name = "[DND] Valentine Boss - Vial Bunny", hostile = true, dead = false,
        is_player = false, health = 13945, max_health = 13945, level = 83, distance = 3 + i, x = 1701, y = -676 + i, z = 48, unit_flags = 0,
        target = "0000000000000000", auras = {} }
    end
    if opt.pet then units[#units] = { guid = PET, entry = 922, name = "Scythemaw", hostile = false, dead = false, is_player = false, in_party = true, health = 900,
      max_health = 900, level = 32, distance = 28, x = 1729, y = -679, z = 48, unit_flags = 0x80008, target = WORG, auras = {} } end
    last = { tick = tick, time = tick / 4, guid = ME, map = 189, x = 1701, y = -679, z = 48, facing = 0, orientation = 0, health = 883, max_health = 883,
      power = 200, max_power = 1000, power_type = 1, level = 32, class = 1, money = 1000, free_slots = 20, items = {}, units = units, objects = {}, errands = {},
      presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false,
      party = { { name = "Bertok", guid = HUNTER, online = true, in_view = true, health = 500, max_health = 883, power = 900, max_power = 900, power_type = 0,
                  dead = false, distance = 31, x = 1732, y = -679, z = 48, level = 32 } } }
    decide(last)
  end
end
local function worgs() local n = 0 for _, u in ipairs(last.units) do if u.guid == WORG then n = n + 1 end end return n end

scene({ target = HUNTER, named = true })
expect(has(": fight 1 ") or has(" fight 1 size"), "a worg on the hunter, not among those shown: fought", table.concat(said, " | "))
expect(worgs() == 1, "put in once a tick", worgs())
expect(has("beyond the 24 shown, and on one of us: Slavering Worg, 30 yards off") == 1, "said once, by the name its kind was seen with", has("beyond the 24 shown"))
scene({ target = PET, pet = true })
expect(worgs() == 1, "a worg on the hunter's beast is put in too", worgs())
scene({ target = "0000000000000000", idle = true })
expect(worgs() == 0 and not has("fight 1 size"), "an idle one is not put in, and not pulled", worgs())
scene({ target = "00000000000009FF" })
expect(worgs() == 0, "one in a fight with others is not put in", worgs())
scene({ target = HUNTER, dead = true })
expect(worgs() == 0, "a dead one is not put in", worgs())
scene({ target = "0000000000000000", casting = 9632, lately = true })
expect(worgs() == 1, "one that was on us a moment ago and looks at nobody is put in", worgs())
scene({ target = HUNTER, shown = 10 })
expect(asked == 0 and worgs() == 0, "with room in the list wb.foes is not asked", asked)
scene({ target = HUNTER, no_foes = true })
expect(worgs() == 0, "a client that answers nothing: as before", worgs())
scene({ target = HUNTER, shape = true })
expect(worgs() == 1, "memory of another shape under these names: no fault", worgs())
-- A boss of the run dead among a crowd (Archaedas, dga, 2026-12-26 22:14:57).
local function down() return type(memory.run) == "table" and type(memory.run.down) == "table" and memory.run.down[3975] == true end
scene({ dead = true, idle = true, entry = 3975 })
expect(worgs() == 1 and down() and has("boss down"), "a dead boss of the run beyond the list: seen, and counted", worgs() .. " " .. table.concat(said, " | "))
scene({ dead = true, idle = true })
expect(worgs() == 0, "any other dead one: not put in", worgs())
scene({ idle = true, entry = 3975 })
expect(worgs() == 0 and not down(), "the boss alive and idle beyond the list: not put in", worgs())
if bad > 0 then error("failed: " .. bad) end
