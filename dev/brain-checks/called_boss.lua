-- A boss a gong has called, standing farther off than obs.units shows: he is
-- sought where he stands. (Tuldan's five, Zul'Farrak, 2026-12-30 11:07:01 to
-- 11:08:33; Gahz'rilla at 1697 1217, the leader by the gong, 63 yards off.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local GAHZ, said, went = 7273, {}, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(went, " | ") .. " " .. table.concat(said, " | ") end
local function toward() for _, w in ipairs(went) do if w == "1697 1217" then return true end end return false end

-- opt.at: the stop we are at; opt.foes: what wb.foes gives.
local function run(opt)
  said, went = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = function() return nil end, keep = function() return true end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, creature = function() return { type = 1, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, foes = function() return opt.foes end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance zf")
  memory.woke, memory.inside, memory.shop, memory.phase, memory.on_map, memory.arrived = "used", true, false, "ready", 209, 0
  local stops, gong = include("instances").instances.zf.stops
  for i, s in ipairs(stops) do if s.brings == GAHZ then gong = i end end
  memory.stop = gong + opt.at
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = {}, passed = {} }
  for _, s in ipairs(stops) do if s.boss and s.boss ~= GAHZ then memory.run.down[s.boss] = true end end
  for tick = 1, opt.ticks do
    local t = 30000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000156", map = 209, x = 1650.9, y = 1171.9, z = 10.9, facing = 0, health = 3000, max_health = 3000, power = 0, max_power = 1000,
                power_type = 1, base_mana = 300, level = 48, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = o.x - 2, y = o.y, z = o.z, health = 2000, max_health = 2000,
                     power = 3000, max_power = 3000, power_type = 0, level = 47, dead = false }
      on_message(n, string.format("hi 209 %s 0 0 0 1 0 0 - 0", i == 1 and "healer" or "dps"))
    end
    decide(o)
  end
  return memory.stop - gong
end
local function gahz(t)
  local u = { guid = "F130001C69000001", entry = GAHZ, name = "Gahz'rilla", hostile = true, dead = false, health = 20000, max_health = 20000, level = 46, x = 1697, y = 1217, z = 9, distance = 63,
              is_player = false, in_combat = false }
  for k, v in pairs(t or {}) do u[k] = v end
  return { u }
end

run({ at = 1, ticks = 120, foes = gahz() })
expect(has("it stands at 1697 1217, 63 yards off") and not has("at any of its places"), "called, 63 yards off: sought where he stands", all())
expect(toward(), "and walked to", all())
run({ at = 1, ticks = 120, foes = {} })
expect(has("0 places") and has("at any of its places") and not toward(), "nowhere to be seen: on, as before", all())
run({ at = 1, ticks = 120, foes = gahz({ dead = true, health = 0 }) })
expect(not toward(), "his body: not sought", all())
run({ at = 1, ticks = 120, foes = gahz({ entry = 7272 }) })
expect(not toward(), "another one there: not taken for him", all())
run({ at = 1, ticks = 120, foes = "x" })
expect(has("0 places"), "foes of another shape: as with none", all())
local n = run({ at = 2, ticks = 16, foes = gahz() })
expect(has("seen in passing") and n == 1, "seen in passing: to him, not to the gong again", n .. " " .. all())
expect(toward(), "and walked to at once", all())
if bad > 0 then error("failed: " .. bad) end
