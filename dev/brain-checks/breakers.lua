-- dungeon/breakers.lua: the healer out of reach of those who kick casts
-- (Skeletal Berserkers, Stratholme, 2026-12-27: eight Pummels, eight heals broken).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local SPELLS = {
  [12555] = { name = "Pummel", range = 5, radius = 0, duration = 5, effects = { 2, 68, 0 } },
  [11972] = { name = "Shield Bash", range = 5, radius = 0, duration = 6, effects = { 68, 2, 0 } },
  [11978] = { name = "Kick", range = 5, radius = 0, duration = 6, effects = { 2, 68, 0 } },
  [13728] = { name = "Earth Shock", range = 20, radius = 0, duration = 2, effects = { 2, 68, 0 } },
  [11976] = { name = "Strike", range = 5, radius = 0, duration = 0, effects = { 31, 0, 0 } },
}
local said, kept, blows, dest
local none = function() end
local TANK, ME, FOE, HURT = "0000000000000699", "000000000000069A", "F130002897000001", "000000000000069B"
local function base()
  said, blows, dest = {}, {}, nil
  inc = {}
  wb = setmetatable({ name = "Normir", log = function(t) said[#said + 1] = t end, spell = function(i) return SPELLS[i] end,
    keep = function(t) kept = t return true end, kept = function() return kept end, blows = function() return blows end,
    path = function() return { partial = false, length = 5, points = {} } end, sight = function() return true end, auras = function() return {} end,
    spell_count = function() return 0 end, spellbook = function() return {} end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, channeling = none,
    move_to = function(x, y) dest = { x = x, y = y } return true end, raw_move_to = function(x, y) dest = { x = x, y = y } return true end, approach = function() return true end,
  }, { __index = function() return none end })
  memory = {}
end
local function say(_, t) said[#said + 1] = t end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function foe(o)
  o = o or {}
  return { guid = FOE, entry = o.entry or 10391, name = o.name or "Skeletal Berserker", hostile = true, dead = false, is_player = false, health = 4000, max_health = 5000,
           x = 2, y = 0, z = 0, distance = 4, unit_flags = 0x80000, target = o.on or TANK, targeting_me = o.on == ME, moving = false, reach = 1.5, auras = {} }
end
local function obs_of(t, x, more)
  local o = { tick = t, time = t / 4, guid = ME, map = 329, x = x, y = 0, z = 0, presses = {}, party = { { guid = TANK, name = "Nordan" } }, units = {} }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local LEAD = { guid = TANK, x = 0, y = 0, z = 0, distance = 4 }

base()
local M = include("breakers")
expect(M.reach({ entry = 10391, reach = 1.5 }) == 8 and M.reach({ entry = 10418 }) == 8, "known from the recordings: five yards and both bodies", M.reach({ entry = 10391, reach = 1.5 }))
expect(M.reach({ entry = 4814 }) == nil and M.reach({ entry = 99999 }) == nil, "a kick cast from afar, or none seen: no matter")
local far
local function go(_, p) far = p end
expect(M.out(obs_of(1, 5), { foe() }, LEAD, go, say) and far and (far.x - 2) ^ 2 + far.y ^ 2 > 9 ^ 2 and has("Skeletal Berserker breaks casts within 8 yards"), "three yards from one on the tank: out", tostring(far) .. " " .. table.concat(said, " | "))
expect(not M.out(obs_of(2, 14), { foe() }, LEAD, go, say), "twelve yards off: no step")
expect(not M.out(obs_of(3, 5), { foe({ on = ME }) }, LEAD, go, say), "one on us: it would come along")
expect(not M.out(obs_of(4, 5, { casting_spell = 2060 }), { foe() }, LEAD, go, say), "in the middle of a heal: the heal first")
expect(not M.out(obs_of(5, 5), { foe({ entry = 7 }) }, LEAD, go, say), "another kind: nothing")

-- Learned in play, kept, and heard of again after a restart.
base() kept = { all_round = { ["1"] = 5 } }
M = include("breakers")
M.learn(obs_of(1, 5), { foe({ entry = 777, name = "Bully" }) }, say)
blows = { { by = FOE, to = TANK, kind = "spell", spell = 11976, landed = true } }
M.learn(obs_of(2, 5), { foe({ entry = 777, name = "Bully" }) }, say)
expect(M.reach({ entry = 777 }) == nil, "struck by a spell that breaks nothing: nothing learned")
blows = { { by = FOE, to = TANK, kind = "spell", spell = 11978, landed = true } }
M.learn(obs_of(3, 5), { foe({ entry = 777, name = "Bully" }) }, say)
expect(M.reach({ entry = 777 }) == 8 and has("learned: Bully breaks casts by hand (Kick)"), "a kick seen: learned", table.concat(said, " | "))
expect(type(kept.breakers) == "table" and kept.breakers["777"] == 11978 and kept.all_round["1"] == 5, "kept beside the rest")
memory = {}
expect(M.reach({ entry = 777 }) == 8, "after a restart: known still")
memory.breakers = "x"
expect(pcall(M.learn, obs_of(4, 5), { foe() }, say) and pcall(M.reach, { entry = 1 }), "memory of another shape: no error")

-- Our own heal broken: shut for as long as the kick lasts, unless something else went off since.
base() kept = nil
M = include("breakers")
M.learn(obs_of(1, 5), { foe() }, say)
blows = { { by = FOE, to = ME, kind = "spell", spell = 12555, landed = true } }
M.learn(obs_of(2, 5), { foe() }, say) blows = {}
local broken = { presses = { { id = 2, spell = 2060, stage = "failed", reason = 40, interrupted = true, age = 0.2 } } }
expect(M.shut(obs_of(3, 5, broken)), "our heal kicked: shut")
expect(not M.shut(obs_of(3, 5, { presses = { { id = 3, spell = 139, stage = "launched", age = 0.1 } } })), "another went off since: not shut")
expect(not M.shut(obs_of(2 + 4 * 6, 5, broken)), "six seconds later: open again")

-- The healer's own turn, in a whole fight.
local function fight(hurt, class_entry)
  base() kept = nil
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
  local healed = 0
  include("combat").support = function() if hurt then healed = healed + 1 return true end return false end
  include("combat").fight = none
  local x, y = 5, 0
  for t = 6001, 6040 do
    local u = foe({ entry = class_entry })
    local d = function(ax, ay) return math.sqrt((x - ax) ^ 2 + (y - ay) ^ 2) end
    u.distance = d(u.x, u.y)
    local o = { tick = t, time = t / 4, guid = ME, map = 329, x = x, y = y, z = 0, facing = 0, health = 3000, max_health = 3000, power = 3000, max_power = 4000, power_type = 0, base_mana = 1300,
                level = 60, class = 5, money = 10000, free_slots = 20, items = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0,
                dead = false, ghost = false, units = { u, { guid = TANK, name = "Nordan", class = 1, is_player = true, hostile = false, dead = false, x = 0, y = 0, z = 0, distance = d(0, 0),
                health = 5000, max_health = 5000, unit_flags = 0 } }, party = { { name = "Nordan", guid = TANK, unit = 2, in_view = true, online = true, distance = d(0, 0), x = 0, y = 0, z = 0,
                health = 5000, max_health = 5000, power = 300, max_power = 1000, power_type = 1, level = 60, dead = false } } }
    memory.now = o.time
    on_message("Nordan", string.format("st fight 329 0.0 0.0 0.0 %s 0.0 0.0 0.0 none 0 0", FOE))
    dest = nil
    decide(o)
    if dest then local g = d(dest.x, dest.y) if g > 0.1 then local s = math.min(1.75, g) / g x, y = x + (dest.x - x) * s, y + (dest.y - y) * s end end
  end
  return math.sqrt((x - 2) ^ 2 + y ^ 2), healed
end
local off = fight(false)
expect(off >= 9, "a whole fight, nobody hurt: the healer ends out of its reach", off .. " " .. table.concat(said, " | "))
local off2, healed = fight(true)
expect(off2 < 8 and healed > 20, "somebody hurt all the while: heals, and no walk", off2 .. " " .. healed)
expect(fight(false, 7) < 8, "one that kicks nobody: stays as before")
if bad > 0 then error("failed: " .. bad, 0) end
