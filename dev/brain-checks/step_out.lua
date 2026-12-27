-- Something of the fight on one of ours, round a corner: our taunt cannot go there,
-- the tank goes to where he sees it and the fight is there (step_out.lua). Vendan's
-- five, Stratholme, 2026-12-27 08:27:23. The fight is set up as in tank_homeward.lua.
SIGHT, COOL, DEAD = function() return true end, 0, false
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, cast, moved = {}, nil, {}, nil
local none = function() end
local SPELLS = { [355] = "Taunt", [72] = "Shield Bash", [9999] = "Summon Helper", [133] = "Fireball", [118] = "Polymorph" }
local EFFECTS = { [9999] = { 28, 0, 0 } }
local BOOK = { { id = 355, name = "Taunt", level = 10, passive = false }, { id = 72, name = "Shield Bash", level = 12, passive = false } }
local function base(extra)
  said, cast, moved = {}, {}, nil
  local t = {
    name = "Degdan",
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return BOOK end, spell_count = function() return #BOOK end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function(id) return id == 355 and COOL or 0 end, mounted = function() return false end,
    move_to = function(x, y) moved = { x = x, y = y } return true end, approach = function() return true end,
    tell = function() end, use_item = function() end,
    cast = function(id, g) cast[#cast + 1] = (SPELLS[id] or id) .. "@" .. tostring(g) end,
    path = function() return { length = 10, points = 2 } end, sight = function(g) return SIGHT(g) end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = id == 72 and 5 or 30, range_min = 0,
                              range_friend = 0, effects = EFFECTS[id] or { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local ME = "0000000000000300"
local function foe(guid, entry, name, x, y, extra)
  local u = { guid = guid, entry = entry, name = name, hostile = true, dead = false, health = 900, max_health = 900, x = x, y = y, z = 0,
              distance = math.sqrt(x * x + y * y), target = ME, in_combat = true, level = 28, unit_flags = 0, npc_flags = 0, dynamic_flags = 0,
              faction = 16, power = 0, max_power = 0, power_type = 1, moving = false, casting_spell = 0, cast_remaining = 0 }
  for k, v in pairs(extra or {}) do u[k] = v end
  -- As the client tells it: a flag, and no `in_combat` on a unit.
  u.unit_flags, u.in_combat = u.in_combat and 0x80000 or 0, nil
  return u
end
-- The leader in a fight under way `secs` seconds, at 0 0, the anchor beside him.
local function fight(units, secs, mem)
  memory.phase, memory.stop, memory.since = "fight", 1, 39000
  memory.on_map, memory.arrived = 90, 0
  memory.run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {} }
  memory.plan, memory.anchor, memory.expect = "hold", { x = 0, y = 0, z = 0 }, 2
  memory.fighting, memory.fought, memory.seen = 10000 - secs, {}, {}
  for _, u in ipairs(units) do
    if not (mem and mem.late == u.guid) then memory.fought[u.guid] = true end
    memory.seen[u.guid] = { x = u.x, y = u.y, z = 0, far = 0, tick = 39999 }
    memory.call_still = memory.call_still or {}
    memory.call_still[u.guid] = u.moving and 0 or 12
  end
  for k, v in pairs(mem or {}) do if k ~= "late" then memory[k] = v end end
  local o = { tick = 40000, time = 10000, guid = ME, map = 90, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 40, max_power = 100,
              power_type = 1, base_mana = 0, level = 28, class = 1, money = 10000, free_slots = 20, items = {}, units = units, party = {}, errands = {},
              presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 6,
                   x = -6, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 28, dead = false }
  end
  memory.now = o.time
  for _, m in ipairs(o.party) do m.x, m.y, m.distance = 0, 15, 15 end
  if DEAD then o.party[4].dead = true end
  decide(o)
  return o
end

local ONE, TWO, OTHER = "f1300028b8000021", "f1300028b5000022", "f1300028b5000099"
local ROGUE = string.format("%016x", 0x404)
local function has_cast(text) for _, c in ipairs(cast) do if c == text then return true end end return false end
local function scene(opt)
  opt = opt or {}
  COOL, DEAD = opt.cool or 0, opt.dead or false
  local seen = opt.seen or {}
  SIGHT = function(g) if type(g) == "string" and (g == ONE or g == TWO) then return seen[g] == true end return true end
  base(opt.auras and { auras = opt.auras } or nil)
  local units = { foe(ONE, 10424, "Crimson Gallant", 14, 12, { target = opt.target or ROGUE }), foe(TWO, 10421, "Crimson Defender", 16, 13, { target = opt.target or ROGUE }) }
  if opt.other then units[3] = foe(OTHER, 10421, "Crimson Defender", 22, 16, { target = "0000000000000000", in_combat = false }) end
  local mem = { leash = { ticks = 9999 }, target = ONE }
  for k, v in pairs(opt.mem or {}) do mem[k] = v end
  return fight(units, 8, mem)
end
local function all() return table.concat(said, " | ") .. " cast " .. table.concat(cast, " ") .. " moved " .. tostring(moved and moved.x) end

scene()
expect(has("on Degbel, 18 yards off and out of our sight: to where we see it") and moved and moved.x == 14 and not has_cast("Taunt@" .. ONE), "round a corner on the rogue: to where we see it", all())
expect(memory.anchor.x == 0 and memory.plan == "hold", "the place comes with us", memory.anchor.x)
scene({ mem = { step_out = { tick = 39990 }, going = 14 }, seen = { [TWO] = true } })
expect(has_cast("Taunt@" .. TWO) and not (moved and moved.x == 14 and moved.y == 12) and memory.step_out == nil, "one of them in sight: taunted, no farther", all())
scene({ seen = { [ONE] = true, [TWO] = true } })
expect(not has("out of our sight"), "in our sight: as before", all())
scene({ target = ME })
expect(not has("out of our sight"), "on us: as before", all())
scene({ cool = 5 })
expect(not has("out of our sight"), "the taunt not ready: not set out for", all())
scene({ cool = 5, mem = { step_out = { tick = 39990 } } })
expect(moved and moved.x == 14, "on the way already: on", all())
scene({ other = true })
expect(not has("out of our sight"), "others not in the fight stand there: no", all())
scene({ dead = true })
expect(not has("out of our sight"), "the one it was on is dead: no", all())
scene({ mem = { step_out = "x" } })
expect(has("out of our sight"), "memory of another shape: no fault", all())
if bad > 0 then error("failed: " .. bad) end
