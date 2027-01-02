-- A boss fight that has begun outranks every walking order.
local wrong = 0
local function expect(ok, what, got) if not ok then wrong = wrong + 1 end print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) end
local said, far = 0, {}
memory = {}
wb = { log = function() said = said + 1 end, foes = function() return far end }
local M = assert(loadfile(BRAINS .. "/raid/begun.lua"))()
local act = { is_boss = function(e) return e == 7 end, ours = function(g) return g == "t" end }
local function boss(more) local u = { guid = "b", entry = 7, name = "Firemaw", health = 9, in_combat = true, target = "t" } for k, v in pairs(more or {}) do u[k] = v end return u end
local function ask(phase, now, units, stop, more) memory.phase = now local o = { tick = 5, guid = "me", units = units } for k, v in pairs(more or {}) do o[k] = v end return M.holds(o, stop, phase, act) end
for _, p in ipairs({ "door", "walk", "enter" }) do expect(ask(p, "fight", { boss() }), "he is on our tank: no order \"" .. p .. "\"") end
expect(ask("door", "ready", { boss() }), "the leader believes all is quiet: the same")
expect(said == 1, "said once, not each tick", said)
far = { boss() }
expect(ask("door", "fight", {}), "out of the leader's sight he counts too")
far = {}
expect(not ask("ready", "fight", { boss() }) and not ask("lost", "fight", { boss() }), "ready and lost are no walk")
expect(not ask("walk", "pull", { boss() }), "a fetch may be called off")
expect(not ask("walk", "fight", { boss({ dead = true }) }) and not ask("walk", "fight", { boss({ health = 0 }) }), "dead: we go on")
expect(not ask("walk", "fight", { boss({ in_combat = false }) }), "gone home: we go on")
expect(not ask("walk", "fight", { boss({ target = "stranger" }) }), "on somebody else: not our fight")
expect(not ask("walk", "fight", { boss({ entry = 8 }) }), "no boss: the rules of the way decide")
expect(not ask("walk", "fight", { boss() }, { orb = true }), "the orb between two waves is its own rule")
expect(ask("walk", "fight", { boss() }, { march = {} }), "behind a hall we march through he holds us all the same")
expect(not ask("door", "fight", { boss() }, nil, { ghost = true }), "a dead leader calls it over")
if wrong > 0 then error(wrong .. " wrong") end
