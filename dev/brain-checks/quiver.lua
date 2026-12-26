-- quiver.lua: a hunter says what a match took, and once a match when what is
-- left would not last another; in Arathi and Eye of the Storm alike.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local ITEMS = { [1] = { class = 2, subclass = 2 }, [2] = { class = 2, subclass = 3 },          -- a bow, a gun
                [10] = { class = 6, subclass = 2, required_level = 1 }, [11] = { class = 6, subclass = 3, required_level = 1 },   -- arrows, bullets
                [12] = { class = 6, subclass = 2, required_level = 80 } }
local logs, ended = {}, nil
local function no() return false end
wb = setmetatable({ name = "me", item = function(e) return ITEMS[e] end, log = function(s) logs[#logs + 1] = s end, mounted = no,
                    match_ended = function() return ended end, world_state = function() return 0 end }, { __index = function() return no end })
local combat = setmetatable({}, { __index = function() return no end })
local inc
function include(n)
  if n == "combat" then return combat end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end

local tick, class, weapon
local function obs(bags, map, type)
  tick = tick + 240
  local items = { { entry = weapon, worn = true, slot = 17 } }
  for _, b in ipairs(bags) do items[#items + 1] = { entry = b[1], count = b[2] } end
  return { tick = tick, time = tick / 4, guid = "0000000000000101", race = 2, class = class, level = 70, map = map or 0, x = 0, y = 0, z = 0,
           health = 1, max_health = 1, power = 0, max_power = 1, items = items, units = {}, objects = {}, auras = {}, party = {},
           battlefields = type and { { status = "in_progress", type = type, map = map, time = 1 } } or {} }
end
local function said() local s = table.concat(logs, " | ") logs = {} return s end
local function fresh(c, w) inc, memory, logs, ended, tick, class, weapon = {}, {}, {}, nil, 0, c or 3, w or 1 return include("quiver") end

local q = fresh()
q.tick(obs({ { 10, 300 } }), memory) q.tick(obs({ { 10, 200 }, { 10, 40 } }), memory)
expect(said() == "", "240 left, 60 used so far: nothing to say", "said something")
q.over(obs({ { 10, 200 } }), memory)
local s = said() expect(s == "rounds: this match took 100, 200 left", "the end: what it took, over every stack", s)
q.away(memory) q.tick(obs({ { 10, 200 } }), memory) q.tick(obs({ { 10, 100 } }), memory)
s = said() expect(s == "", "exactly one match's worth left: not low", s)
q.tick(obs({ { 10, 99 } }), memory)
s = said() expect(s == "rounds low: 99 left, one match takes 101", "one under it: says so, by the most it has used", s)
q.tick(obs({ { 10, 60 } }), memory)
s = said() expect(s == "", "said once a match", s)
q.tick(obs({ { 10, 1060 } }), memory) q.tick(obs({ { 10, 1050 } }), memory)
s = said() expect(s == "", "a thousand brought in: not low", s)
q.over(obs({ { 10, 1050 } }), memory)
s = said() expect(s == "rounds: this match took 150, 1050 left", "what was brought in takes nothing from what was used", s)
q.away(memory) q.tick(obs({ { 10, 140 } }), memory)
s = said() expect(s == "rounds low: 140 left, one match takes 150", "the next match starts under one match's worth", s)

q = fresh() q.tick(obs({}), memory)
s = said() expect(s == "rounds low: 0 left, one match takes an unknown number", "none at all, nothing measured yet", s)
q = fresh(3, 2) q.tick(obs({ { 10, 500 } }), memory)
s = said() expect(s:find("^rounds low: 0 left"), "a gun and only arrows: none that fit", s)
q = fresh() q.tick(obs({ { 12, 500 } }), memory)
s = said() expect(s:find("^rounds low: 0 left"), "arrows above our level do not count", s)
q = fresh(1) q.tick(obs({}), memory) q.over(obs({}), memory)
s = said() expect(s == "", "a warrior says nothing", s)
q = fresh(3, 99) q.tick(obs({}), memory) q.over(obs({}), memory)
s = said() expect(s == "", "a weapon the item table does not know: nothing", s)
q = fresh() memory.quiver = 5 q.away(memory) q.tick(obs({ { 10, 50 } }), memory)
expect(type(memory.quiver) == "table", "an old value of another shape is replaced")

for _, g in ipairs({ { "arathi_play", 529, 3 }, { "eots_play", 566, 7 } }) do
  fresh() local play = include(g[1]).play
  pcall(play, obs({ { 10, 90 } }, g[2], g[3])) pcall(play, obs({ { 10, 30 } }, g[2], g[3]))
  s = said() expect(s:find("rounds low: 30 left, one match takes 60", 1, true), g[1] .. ": says it in the match", s)
  ended = "horde" play(obs({ { 10, 30 } }, g[2], g[3])) play(obs({ { 10, 30 } }, g[2], g[3]))
  s = said() expect(s == "match over: horde won | rounds: this match took 60, 30 left", g[1] .. ": and what it took, once, at the end", s)
end
if bad > 0 then error(bad .. " wrong") end
