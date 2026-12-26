-- Tank and healer gone, the rest alive inside: back to dry ground with nothing
-- near, not where the fight ended (dungeon/refuge.lua; dg3h, Blackfathom
-- Deeps, 2026-12-26 03:35:44).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local HERE = { map = 48 }
local went, said
wb = setmetatable({ log = function() end, water = function(x) if x > 50 then return 2, -31.8, -34 end end }, { __index = function() return function() end end })
local R = include("refuge")
local function one(name, x, over) local m = { name = name, dead = false, in_view = true, distance = x, health = 500, max_health = 500 } for k, v in pairs(over or {}) do m[k] = v end return m end
local function foe(x, dead) return { guid = "f1300012db000023", entry = 4827, name = "Deep Pool Threshfin", hostile = true, is_player = false, dead = dead or false, health = dead and 0 or 900, max_health = 900, unit_flags = 0, x = x, y = 0, z = -31, distance = 5 } end
local function obs(tick, x, party, units)
  return { tick = tick, time = tick / 4, map = 48, x = x, y = 0, z = -31, dead = false, ghost = false, in_combat = false, party = party, units = units or {}, guid = "3a8" }
end
local function step(o, foes) went = nil return R.step(o, HERE, "husdan", "berbel", foes or {}, function(p) went = p end, function(_, s) said[#said + 1] = s end) end
local BOTH, GONE = { one("Husdan", 5), one("Berbel", 8) }, { one("Husdan", 5, { dead = true }), one("Berbel", 640, { in_view = false }) }
-- We walk in from 0 to 60, dry up to 50, all together.
local function walk() memory, said = {}, {} for i = 0, 60 do step(obs(100 + i, i, BOTH)) end end

walk()
expect(not went and #said == 0, "all together: nothing of this")
expect(step(obs(200, 60, GONE)) and went and went.x <= 50 and went.x > 40 and #said == 1, "in the water, tank and healer gone: back to the last dry ground, said once", went and went.x)
expect(step(obs(201, 55, GONE)) and #said == 1, "on the way: held, not said again")
expect(not step(obs(210, went.x, GONE)), "there: rest and care go on")
expect(not step(obs(300, 48, GONE)), "and nothing near: we stay")
walk()
expect(step(obs(200, 60, GONE, { foe(58) })) and went and went.x <= 58 - 42, "something alive in the water: out of its reach", went and went.x)
walk()
expect(step(obs(200, 40, GONE, { foe(60) })) and went and went.x <= 18, "dry, but something alive 20 yards off: back as well", went and went.x)
walk()
expect(not step(obs(200, 60, GONE, { foe(58) }), { foe(58) }), "something on us: we fight")
walk()
expect(not step(obs(200, 60, { one("Husdan", 5, { dead = true }), one("Berbel", 8) })), "the healer with us: not ours")
expect(not step(obs(201, 60, { one("Husdan", 5), one("Berbel", 8, { dead = true }) })), "the tank with us: not ours")
walk()
memory.heard = { husdan = { map = 48, dead = false, time = 49 } }
expect(not step(obs(200, 60, { one("Husdan", 640, { in_view = false }), one("Berbel", 640, { in_view = false }) })), "the tank back in at the door: we go to him, not back")
walk()
memory.dry_trail.at = {}
expect(not step(obs(200, 60, GONE)), "nowhere known: as before")
walk()
memory.refuge, memory.dry_trail = 7, "x"
expect(pcall(step, obs(200, 60, GONE)), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
