-- raid/hide.lua: out of a boss's sight while what he piles on us runs out, half of a trade at a time.
memory = {}
local bad, logs, went, stood, pile = 0, {}, nil, 0, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = { auras = function() return pile > 0 and { { spell = 23341, stacks = pile }, { spell = 1, stacks = 40 } } or { { spell = 1, stacks = 40 } } end }
local hide = assert(loadfile(BRAINS .. "/raid/hide.lua"))()
local stop = { hide = { x = 30, y = 0, z = 0, spell = 23341, at = 12 } }
local boss = { guid = "b" }
local function go(_, p) went = p end
local function stand() stood = stood + 1 end
local function say(_, t) logs[#logs + 1] = t end
local function run(tick, x, half, more)
  went = nil
  local o = { tick = tick, guid = "me", x = x, y = 0, z = 0, health = 3000, max_health = 4000 }
  for k, v in pairs(more or {}) do o[k] = v end
  return hide.run(o, (more or {}).no_boss == nil and boss or nil, (more or {}).no_boss == nil and stop or nil, half, go, stand, say)
end
pile = 11
expect(not run(1, 0, false) and not went, "eleven on me: I fight on")
pile = 12
expect(run(2, 0, false) and went and went.x == 30, "twelve: out of his sight")
expect(run(3, 15, false) and went, "on the way")
pile = 9
expect(run(4, 29, false, { moving = true }) and not went and stood == 1, "there: I stand")
expect(run(5, 29, false, { no_boss = true }), "he is off my list behind the wall: I stay")
pile = 0
expect(not run(6, 29, false) and memory.hiding == nil and #logs == 2, "all gone: back, said once each", #logs)
memory, logs = {}, {}
pile = 6
expect(run(10, 0, true) and went, "the other half goes at six the first time")
pile = 0 run(11, 29, true) pile = 6
expect(not run(12, 0, true), "and at twelve from then on")
pile = 12
expect(run(13, 0, true), "at twelve it goes")
expect(not run(14, 0, true, { dead = true }) and memory.hiding == nil, "dead: nothing")
memory = {}
expect(not hide.run({ tick = 1, guid = "me", x = 0, y = 0, health = 1, max_health = 1 }, boss, {}, false, go, stand, say), "a boss without such a place")
memory = { hiding = true, hide_n = 7, hid = 7 }
expect(run(20, 0, false), "memory of another shape: no error")
expect(memory.hid == 7, "the rogues' own number under that name is left alone", memory.hid)
memory = { hid = { guid = "b", n = 1 } }
run(21, 0, false)
expect(memory.hid == nil, "our old table under it is taken out")
assert(bad == 0, "failed: " .. bad)
