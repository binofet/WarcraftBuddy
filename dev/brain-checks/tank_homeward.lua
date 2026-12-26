-- The tank far forward of where we fight and one of ours struck far behind
-- him: he turns round for it (home.lua). Two wipes of 2026-12-25: the
-- Alliance 25s in Gnomeregan, 21:47:18, and the Horde 62s in the Blood
-- Furnace, 22:22:36. The fight is set up as in callers.lua.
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
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y) moved = { x = x, y = y } return true end, approach = function() return true end,
    tell = function() end, use_item = function() end,
    cast = function(id, g) cast[#cast + 1] = (SPELLS[id] or id) .. "@" .. tostring(g) end,
    path = function() return { length = 10, points = 2 } end, sight = function() return true end,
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
  decide(o)
  return o
end

local ON, FAR = "f1300007ac000021", "f1300007ac000022"
local HUNTER = string.format("%016x", 0x401)
-- We stand at 0 0, the place 25 yards behind us, the party 31 yards behind;
-- ahead of us one on us, by the party one on the first of them.
local party_x = -31
local real_fight = fight
local function scene(opt)
  opt = opt or {}
  party_x = opt.party_x or -31
  base(opt.asleep and { auras = function(g) return g == FAR and { { spell = 118 } } or {} end } or nil)
  local decide_was = decide
  decide = function(o)
    for _, m in ipairs(o.party) do m.x, m.distance = party_x, math.abs(party_x) end
    o.party[1].dead = opt.dead or false
    o.tick, o.time = o.tick + (opt.later or 0), o.time + (opt.later or 0) / 4
    decide_was(o)
  end
  local mem = { anchor = { x = opt.anchor or -25, y = 0, z = 0 }, plan = "hold", leash = { ticks = 9999 }, target = ON }
  for k, v in pairs(opt.mem or {}) do mem[k] = v end
  real_fight({ foe(ON, 6223, "Dark Iron Agent", 3, 0), foe(FAR, 6234, "Mechanized Guardian", party_x + 2, 0, { target = opt.target or HUNTER }) }, 10, mem)
  decide = decide_was
end
local SAID = "Mechanized Guardian on Degmir, 31 yards behind us, we 25 forward of the place: back to it"
scene()
expect(has(SAID) and moved and moved.x == -29, "one of ours struck 31 yards behind, we 25 forward: back to it", tostring(moved and moved.x) .. " | " .. table.concat(said, " | "))
expect(memory.target == FAR, "and it is the target", memory.target)
scene({ anchor = -10 })
expect(not has("back to it"), "we stand by the place: as before", table.concat(said, " | "))
scene({ party_x = -15 })
expect(not has("back to it"), "the one struck within our reach: as before", table.concat(said, " | "))
scene({ target = ME })
expect(not has("back to it"), "both on us: as before", table.concat(said, " | "))
scene({ target = "f14000039a000002" })
expect(not has("back to it"), "on a beast of ours: as before", table.concat(said, " | "))
scene({ dead = true })
expect(not has("back to it"), "the one struck is dead: as before", table.concat(said, " | "))
scene({ mem = { sleeper = FAR } })
expect(has(SAID), "marked for sleep and striking yet: back to it", table.concat(said, " | "))
scene({ asleep = true })
expect(not has("back to it"), "asleep in truth: as before", table.concat(said, " | "))
scene({ mem = { homeward = { at = { [FAR] = 39900 } } } })
expect(moved == nil or moved.x ~= -29, "twenty-five seconds after it in vain: let be", tostring(moved and moved.x))
scene({ mem = { homeward = { at = { [FAR] = 39000 } } } })
expect(has(SAID), "and a minute later again", table.concat(said, " | "))
scene({ mem = { homeward = "x" } })
expect(has(SAID), "memory of another shape: no fault", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
