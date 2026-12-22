-- Companions to a player who leads by hand (dungeon/escort.lua): his
-- invitation only; they never start a fight, join the one he is in, keep up
-- with him, and out of his party stand still. Against a stand-in harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local acts, said = {}, {}
local function did(what) return function(...) acts[#acts + 1] = { what, ... } return true end end
local none = function() end
wb = setmetatable({
  name = "Mira",
  accept_invite = did("accept"), decline_invite = did("decline"),
  move_to = did("move"), approach = did("approach"), attack = did("attack"), cast = did("cast"),
  log = function(text) said[#said + 1] = text end,
  -- A mage's one spell: Frostbolt.
  spellbook = function() return { { id = 116, name = "Frostbolt", level = 60 } } end, spell_count = function() return 1 end,
  spell = function(i) return i == 116 and { name = "Frostbolt", cost = 50, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30,
                                             range_min = 0, range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
  cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end, uses = function() return {} end,
  auras = function() return {} end, channeling = function() return false end, item = function() return nil end,
}, { __index = function(_, k) return function(...) if FIGHTING then acts[#acts + 1] = { k } end end end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()

local function count(what)
  local n = 0
  for _, a in ipairs(acts) do if a[1] == what then n = n + 1 end end
  return n
end

-- Invitations: none taken before the leader is named; then his only.
on_invite("Somebody")
expect(count("accept") == 0, "with no leader named, no invitation is taken", count("accept"))
on_input("leader Stonehoof")
on_invite("Somebody")
on_invite("Stonehoof")
expect(count("accept") == 1 and count("decline") == 2, "then only the leader's", count("accept") .. "/" .. count("decline"))

local LEAD, MOB = "0000000000000a01", "f130000000000b01"
local function obs(tick, units, party)
  return { tick = tick, time = tick / 4, guid = "0000000000000a02", map = 229, x = 0, y = 0, z = 0, facing = 0, class = 8,
           health = 4000, max_health = 4000, power = 6000, max_power = 6000, power_type = 0, level = 60, base_mana = 1500, attack_target = nil,
           money = 0, free_slots = 20, items = {}, units = units, party = party, errands = {}, presses = {}, auras = {}, bar = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function lead_unit(x, moving, target)
  return { guid = LEAD, name = "Stonehoof", is_player = true, hostile = false, class = 1, x = x, y = 0, z = 0, distance = math.abs(x),
           health = 9000, max_health = 9000, moving = moving, target = target, unit_flags = 0, auras = {} }
end
local function mob(target, health)
  return { guid = MOB, entry = 9200, hostile = true, x = 25, y = 0, z = 0, distance = 25, bearing = 0, health = health or 5000,
           max_health = 5000, target = target, unit_flags = 0, power_type = 0, max_power = 0, auras = {} }
end
local party = { { guid = LEAD, name = "Stonehoof", is_leader = true, in_view = true, x = 6, y = 0, distance = 6, health = 9000, max_health = 9000 } }

-- A creature that is not fighting anyone, beside him: left alone.
acts = {}
for t = 1, 20 do decide(obs(t, { lead_unit(6, false), mob(nil) }, party)) end
expect(count("attack") + count("cast") + count("approach") == 0, "a creature nobody is fighting is left alone",
       count("attack") .. " " .. count("cast") .. " " .. count("approach"))

-- He is fighting it: we join in.
acts = {}
FIGHTING = true
for t = 21, 40 do
  local o = obs(t, { lead_unit(6, false, MOB), mob(LEAD, 4000) }, party)
  o.in_combat = true
  decide(o)
end
FIGHTING = false
local names = {}
for _, a in ipairs(acts) do names[a[1]] = true end
local list = {}
for k in pairs(names) do list[#list + 1] = k end
expect(count("attack") + count("cast") + count("approach") + count("move") > 0, "one he is fighting is fought", table.concat(list, ","))

-- He walks off 30 yards: we follow.
acts = {}
for t = 41, 50 do decide(obs(t, { lead_unit(30, true) }, { { guid = LEAD, name = "Stonehoof", is_leader = true, in_view = true, x = 30, y = 0, distance = 30, health = 9000, max_health = 9000 } })) end
expect(count("move") > 0, "and when he walks off, we keep up", count("move"))

-- In a party led by someone else: standing by, no moving.
acts = {}
for t = 51, 70 do decide(obs(t, { lead_unit(30, true) }, { { guid = "0000000000000a09", name = "Other", is_leader = true, in_view = true, x = 30, y = 0, distance = 30 } })) end
expect(count("move") + count("approach") == 0, "in another's party it stands by", #acts)

if bad > 0 then error("failed: " .. bad) end
