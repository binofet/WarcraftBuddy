-- Risen after a death to creatures: off their ground before any rest (life.lua off_camp); and a spot where a single
-- creature beat us at full health is closed at once, not at the second death (quest.lua fell).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, went, camp, asked
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, went, asked = {}, { life = {}, quest = {}, stats = { deaths = 0, idle = 0, stuck = 0 } }, {}, nil, 0
  wb = setmetatable({ name = "Desfay", log = function(t) said[#said + 1] = t end,
    ground_levels = function(_, x, y) asked = asked + 1 for _, c in ipairs(camp) do if (x - c[1]) ^ 2 + (y - c[2]) ^ 2 < c[3] ^ 2 then return c[4], c[4] end end end,
    walkable = function(x, y, z) return x, y, z end }, { __index = function() return function() end end })
  inc.travel = { side = function() return "horde" end, to = function(_, p) went = p return "going" end, hot = function() return false end }
  local life = include("life")
  life.side = { hubs = { { name = "Town", map = 1, x = 900, y = 0 } } }
  return life, include("quest")
end
local function me(x, y, more)
  local o = { tick = 1000, map = 1, x = x, y = y, z = 0, level = 25, race = 2, class = 9, health = 60, max_health = 100, power = 1, max_power = 1, in_combat = false, units = {}, party = {}, auras = {}, errands = {}, items = {}, presses = {} }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function rose(life, x, y) memory.life.camp_rose = { at = 990, map = 1, x = x, y = y } return memory.life end

camp = { { 0, 0, 120, 27 } }
local life = setup()
local s = rose(life, -20, 0)
local n = 0
local o = me(0, 0)
while not went and n < 20 do n = n + 1 expect(life.off_camp(o, s) == true, "on their ground: no rest yet") o.tick = o.tick + 1 end
expect(went and went.x == 150 and math.abs(went.y) < 1 and has("up again on their ground: 150 yd off"), "to the nearest ground without them, away from the killer", went and went.x)
o.x, o.tick = 150, 1100
expect(life.off_camp(o, s) == false and s.camp_rose == nil and has("off their ground after 28 s"), "there: now to rest", said[#said])
expect(life.off_camp(o, s) == false, "and that was all")

-- Straight away from the killer lies another camp: round it.
camp = { { 0, 0, 70, 27 }, { 75, 0, 30, 26 } }
life = setup() s = rose(life, -20, 0) o = me(0, 0)
life.off_camp(o, s)
expect(went and math.abs(went.x - 53) < 1 and math.abs(math.abs(went.y) - 53) < 1, "another camp that way: aside", went and went.x .. " " .. went.y)

camp = { { 0, 0, 120, 12 } }
life = setup() s = rose(life, -20, 0)
expect(life.off_camp(me(0, 0), s) == false and not went, "creatures far below us: rest here")
camp = {}
life = setup() s = rose(life, -20, 0)
expect(life.off_camp(me(0, 0), s) == false and s.camp_rose == nil, "none live here: rest here")
camp = { { 0, 0, 5000, 27 } }
life = setup() s = rose(life, -20, 0) o = me(0, 0)
n = 0
while life.off_camp(o, s) and n < 100 do n = n + 1 o.tick = o.tick + 1 end
expect(n == 11 and asked <= 12 * 9 and has("no ground without them nearer than our town"), "their ground reaches to our town: rest here, and few questions", n .. " " .. asked)
camp = { { 0, 0, 120, 27 } }
life = setup() s = rose(life, -20, 0)
expect(life.off_camp(me(0, 0, { in_combat = true }), s) == false and s.camp_rose ~= nil, "in a fight: not now, but after it")
life = setup() s = rose(life, -20, 0)
inc.travel.to = function() return "stuck" end
o = me(0, 0)
life.off_camp(o, s)
local again = life.off_camp(o, s)
expect(again == false and has("no way off their ground"), "no way there: rest here", said[#said])
-- By the spirit healer: away from those who stand there, not from the one by our body.
life = setup() s = rose(life, -900, 0)
o = me(0, 0, { units = { { hostile = true, x = 14, y = 0, distance = 14, level = 26 } } })
n = 0
while not went and n < 9 do n = n + 1 life.off_camp(o, s) end
expect(went and went.x == -150, "at the healer: away from the Footman in sight", went and went.x)

-- Who takes that walk at all.
life = setup()
local hunts = false
include("company").hunting = function() return hunts end
local killed = { killers = { { x = -20, y = 0 } } }
expect((life.camp_rise(me(0, 0), killed) or {}).x == -20, "alone, up by the body: off their ground")
hunts = true
expect(life.camp_rise(me(0, 0), killed) == nil, "on a hunt, up by the body: with the companions")
killed.healer_up = { at = 1000, map = 1, x = 0, y = 0 }
expect(life.camp_rise(me(0, 0), killed) ~= nil, "on a hunt, by the spirit healer: off their ground")
killed.healer_up.at = 400
expect(life.camp_rise(me(0, 0), killed) == nil, "the healer was an earlier death's: with the companions")
hunts, killed.by_players = false, true
expect(life.camp_rise(me(0, 0), killed) == nil, "to players: not this walk")

-- One creature at full health: closed at once.
local quest
life, quest = setup()
quest.fell(me(500, 500), 1, false, true)
expect(has("beaten there by a single one at full health") and quest.fallen(me(500, 500), { map = 1, x = 520, y = 500 }), "beaten by one at full health: closed at once")
expect(not quest.fallen(me(500, 500), { map = 1, x = 700, y = 500 }), "200 yd off: open")
expect(not quest.fallen(me(500, 500, { level = 26 }), { map = 1, x = 520, y = 500 }), "a level later: open again")
life, quest = setup()
quest.fell(me(500, 500), 1, false, nil)
expect(not quest.fallen(me(500, 500), { map = 1, x = 520, y = 500 }), "half dead when it began: the first time is none")
quest.fell(me(510, 500), 1, false, nil)
expect(quest.fallen(me(500, 500), { map = 1, x = 520, y = 500 }), "the second closes it, as before")
life, quest = setup()
quest.fell(me(500, 500), 1, true, true)
expect(not quest.fallen(me(500, 500), { map = 1, x = 520, y = 500 }), "to players: no word on the ground")
if bad > 0 then error(bad .. " wrong") end
