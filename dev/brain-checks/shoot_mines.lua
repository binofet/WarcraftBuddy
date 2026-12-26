-- The Agents' mines are shot before they arm, nobody steps off one just laid
-- while one of us shoots, and the Agent dies first (dungeon/mines.lua; dg4a,
-- Gnomeregan, 2026-12-26 01:48 and 02:07).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local said, went, aimed = {}, 0, {}
local function has(t) for i, s in ipairs(said) do if string.find(s, t, 1, true) then return i end end end
local function all() return table.concat(said, " | ") end
local MINE, AGENT, GUARD = "f130001f63000001", "f130001844000002", "f130001858000003"
local CLASS = { Guxdan = 1, Nusbel = 5, Delzin = 8, Joxfay = 4, Bexhil = 3 }
-- opt: name, seconds, d (yards to the mine), shooters (false: none), lives (seconds the mine lives), lead
local function run(opt)
  said, went, aimed = {}, 0, {}
  for k in pairs(inc) do inc[k] = nil end
  local function aim(g) aimed[#aimed + 1] = g return true end
  wb = setmetatable({ name = opt.name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, keep = function() return true end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    sight = function() return true end, attack = aim, shoot = aim, approach = aim, cast = function(_, g) return aim(g) end, spell = function() return nil end, uses = function() return {} end,
    move_to = function() went = went + 1 return true end, path = function() return { length = 10, partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("combat").fight = function(_, e) aim(e.guid) end
  on_input("instance gnomer")
  memory.woke, memory.inside, memory.shop = "used", true, false
  local first
  for tick = 1, 12 + opt.seconds * 4 do
    local t = 8000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 90, x = -700, y = 550, z = -280, facing = 0, health = 900, max_health = 900, power = 900, max_power = 900,
                power_type = opt.name == "Guxdan" and 1 or 0, base_mana = 300, level = 27, race = 1, class = CLASS[opt.name], money = 1000, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
                presses = {}, auras = {}, objects = {}, bar = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    local function foe(g, e, n, d) o.units[#o.units + 1] = { guid = g, entry = e, name = n, hostile = true, dead = false, health = e == 8035 and 160 or 1000, max_health = e == 8035 and 160 or 1000, level = 27,
      x = -700 + d, y = 550, z = -280, distance = d, target = opt.name == "Guxdan" and o.guid or "0000000000000401", targeting_me = opt.name == "Guxdan", power = 0, max_power = 0, power_type = 1, moving = false, facing = 0, reach = 1.5, unit_flags = 0x80000 } end
    local i = 0
    for _, m in ipairs({ "Guxdan", "Nusbel", "Delzin", "Joxfay", "Bexhil" }) do
      i = i + 1
      if m ~= opt.name then
        local g = string.format("%016x", 0x400 + i)
        o.units[#o.units + 1] = { guid = g, name = m, class = opt.shooters == false and (CLASS[m] == 8 or CLASS[m] == 3) and 4 or CLASS[m], is_player = true, hostile = false, dead = false, distance = 3, x = -702, y = 551, z = -280,
                                  health = 900, max_health = 900, target = AGENT }
        o.party[#o.party + 1] = { name = m, guid = g, unit = #o.units, in_view = true, online = true, distance = 3, x = -702, y = 551, z = -280, health = 900, max_health = 900, power = 900, max_power = 900,
                                  power_type = 0, level = 27, dead = false }
        on_message(m, string.format("hi 90 %s 0 0 0 1 0 0 - 0", m == "Nusbel" and "healer" or m == "Guxdan" and "tank" or "dps"))
      end
    end
    if opt.lead then foe(GUARD, 6233, "Mechanized Guardian", 4) end
    if not opt.alone or tick <= 12 then foe(AGENT, 6212, "Dark Iron Agent", 9) end
    if tick > 12 and (not opt.lives or tick - 12 <= opt.lives * 4) then foe(MINE, 8035, "Dark Iron Land Mine", opt.d or 5) end
    if opt.lead and tick == 1 then memory.target = GUARD end
    if opt.name ~= "Guxdan" then memory.orders = { time = memory.now, phase = "fight", map = 90, x = -702, y = 551, z = -280, target = AGENT } end
    decide(o)
    if not first and has("off Dark Iron Land Mine") then first = (tick - 12) / 4 end
  end
  return first
end
local function shot() for _, g in ipairs(aimed) do if g == MINE then return true end end return false end
local first = run({ name = "Bexhil", seconds = 4, d = 7 })
expect(has("shooting Dark Iron Land Mine") and shot() and not first, "the hunter shoots a mine just laid and does not step off it", tostring(first) .. all())
first = run({ name = "Delzin", seconds = 4 })
expect(has("shooting Dark Iron Land Mine") and shot() and not first, "the mage too", tostring(first) .. all())
first = run({ name = "Delzin", seconds = 9 })
expect(first and first >= 5 and first < 6, "alive after five seconds: off it, before it arms", tostring(first) .. all())
first = run({ name = "Delzin", seconds = 3, d = 20 })
expect(shot() and not first, "one twenty yards off is shot too", all())
first = run({ name = "Joxfay", seconds = 4 })
expect(not first and not shot(), "who does not shoot fights on where they stand", tostring(first) .. all())
first = run({ name = "Nusbel", seconds = 9 })
expect(first and first >= 5, "the healer steps off after five seconds, and shoots nothing", tostring(first) .. all())
first = run({ name = "Joxfay", seconds = 4, shooters = false })
expect(first and first < 1, "nobody to shoot it: off at once, as before", tostring(first) .. all())
first = run({ name = "Guxdan", seconds = 4, lead = true })
expect(not first and memory.target == AGENT and has("kill order: Dark Iron Agent now"), "the tank stands, and the Agent dies first", tostring(first) .. " " .. tostring(memory.target) .. all())
-- The Agent dead, only a mine left "in the fight" (dg4a, 03:59:16).
run({ name = "Guxdan", seconds = 4, d = 26, alone = true })
expect(not shot() and memory.target ~= MINE and not has("joined: Dark Iron Land Mine"), "only a mine left: no fight for the tank", tostring(memory.target) .. all())
run({ name = "Bexhil", seconds = 4, d = 33, alone = true })
expect(not shot() and not has("shoots at us"), "nor for a shooter 33 yards from it", all())
run({ name = "Bexhil", seconds = 4, d = 15, alone = true })
expect(shot(), "fifteen yards off it is shot", all())
if bad > 0 then error("failed: " .. bad) end
