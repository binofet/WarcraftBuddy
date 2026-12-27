-- One of ours who drops back on the road and comes no nearer is gone to, not left (before the
-- Mana-Tombs, 2026-12-27 03:16:46 to 03:19:15: the healer fighting alone some 100 yards behind, the
-- leader a minute standing, then on to the door; dead 420 yards from him).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, told, used, moves, kept, skill = {}, {}, {}, {}, nil, 0
local none = function() end
local function fresh(name)
  said, told, used, moves = {}, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    log = function(t) said[#said + 1] = t end,
    tell = function(to, text) told[#told + 1] = to .. " " .. text end,
    use_object = function(guid) used[#used + 1] = guid return true end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
    approach = function(guid) moves[#moves + 1] = { guid = guid } return true end,
    skills = function() return { { id = 633, name = "Lockpicking", value = skill, max = 300 } } end,
    keep = function(t) kept = t return true end,
    kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  }, { __index = function() return none end })
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end

local LOCK = { guid = "F110000000003C67", entry = 161460, name = "The Shadowforge Lock", type = 10, ready = true, x = 615.6, y = -49.8, z = -60.1 }
local function body(tick, x, y, map)
  return { tick = tick, time = tick / 4, guid = "0000000000000300", map = map or 230, x = x, y = y, z = -60.1, facing = 0,
           health = 900, max_health = 900, power = 100, max_power = 100, power_type = 3, level = 56, class = 4,
           money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

local MEET = include("instances").instances.tombs.outside.meet
-- The leader 1,000 yards short of the door, walking; the healer stands `off` yards behind where he began.
-- The leader's body goes where it is told, 1.75 yards a tick. opt: busy, dead, ticks, stays.
local function scene(off, opt)
  opt = opt or {}
  fresh("Ourdan") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  local x0 = MEET.x - 1000
  local x, to, least = x0, nil, 999
  wb.move_to = function(tx, ty) to = tx moves[#moves + 1] = tx return true end
  wb.stop = function() to = nil return true end
  local far = 0
  for tick = 1, opt.ticks or 600 do
    if to then local d = to - x x = math.abs(d) < 1.75 and to or x + (d > 0 and 1.75 or -1.75) if x == to then to = nil end end
    local o = body(tick + 1000, x, MEET.y, 530)
    o.z, o.class, o.power_type, o.power, o.level, o.moving = MEET.z, 1, 1, 0, 63, to ~= nil
    memory.heard = memory.heard or {}
    for i, n in ipairs({ "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      local mx = n == "Ourmir" and x0 - off or x - 3
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), in_view = math.abs(mx - x) < 100, online = true, distance = math.abs(mx - x), x = mx, y = MEET.y, z = MEET.z,
                     health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 63, dead = opt.dead == true and i == 1 }
      memory.heard[string.lower(n)] = { time = o.time, map = 530, role = i == 1 and "healer" or "damage", z = MEET.z, busy = opt.busy and i == 1, dead = opt.dead == true and i == 1 }
    end
    decide(o)
    least, far = math.min(least, x - (x0 - off)), math.max(far, x - (x0 - off))
  end
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "going to them", 1, true) then n = n + 1 end end
  return least, far, n, x - x0
end
local least, far, n = scene(100)
expect(least < 31 and n == 1, "a hundred yards behind and no nearer: gone to, after twenty seconds", least .. " " .. n .. " " .. table.concat(said, " | "))
least, far, n = scene(100, { ticks = 3000 })
expect(n == 1 and far > 250, "stuck there: once, then on as before", n .. " far " .. far)
least, far, n = scene(100, { busy = true })
expect(n == 0, "drinking: not gone to", n)
least, far, n = scene(100, { dead = true })
expect(n == 0, "dead: as before", n)
least, far, n = scene(300)
-- Ourmir is the healer, nearer than the door: seek.lua goes to it (2026-12-27).
expect(n == 0 and least < 31, "our healer farther than 250 yards: gone to by the rule for that, not by this one", n .. " " .. least .. " " .. table.concat(said, " | "))
least, far, n = scene(10, { ticks = 40 })
expect(n == 0, "ten yards behind and standing: not gone to while within thirty", n)
if bad > 0 then error("failed: " .. bad) end
