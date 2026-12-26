-- A leader set down at the door before the others stays there; it does not walk
-- thousands of yards to them (dg5h before the Slave Pens, 2026-12-26 04:27:16:
-- off to one 4,186 yards away and through the Underbog's portal).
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


fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()

local MEET = { x = 719.5, y = 6999.3, z = -73.1 }
local function scene(off)
  fresh("Ourdan") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance slave")
  for tick = 1, 200 do
    local o = body(tick + 1000, MEET.x, MEET.y, 530)
    o.z, o.class, o.power_type, o.power, o.level = MEET.z, 1, 1, 0, 63
    for i, n in ipairs({ "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      local x = MEET.x - (n == "Ourmir" and off or 3)
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = n ~= "Ourmir" and i or nil, in_view = n ~= "Ourmir", online = true,
                     distance = MEET.x - x, x = x, y = MEET.y, z = n ~= "Ourmir" and MEET.z or nil, health = 900, max_health = 900,
                     power = 900, max_power = 900, power_type = 0, level = 63, dead = false }
    end
    memory.heard = memory.heard or {}
    for i, n in ipairs({ "ourmir", "ourtok", "oursyn", "ourbel" }) do
      memory.heard[n] = { time = o.time, map = 530, role = i == 1 and "healer" or "damage", z = i == 1 and -73.1 or nil }
    end
    decide(o)
  end
  local far = 0
  for _, m in ipairs(moves) do if m.x and math.abs(m.x - (MEET.x - off)) < 5 then far = far + 1 end end
  return far
end
local far = scene(4186)
expect(far == 0 and said_has("we are at the door: we stay here") and not said_has("going to them"), "one of ours 4,186 yards off: the leader stays at the door",
       far .. " | " .. table.concat(said, " | "))
far = scene(300)
expect(far > 0 and said_has("going to them"), "one 300 yards off: gone to, as before", far .. " | " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
