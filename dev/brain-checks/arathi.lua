-- arathi.lua and arathi_play.lua against a stand-in for the harness: the queue
-- (a hunter getting a pet holds it), the bench, and the module used from
-- another policy, which keeps its own globals and finds all of Arathi's state
-- in memory.arathi.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local calls, errand = {}, false
local none = function() return false end
wb = setmetatable({ name = "me", world_state = function() return 0 end, match_ended = none, mounted = none },
  { __index = function(_, k) return function() calls[#calls + 1] = k return true end end })
local combat = setmetatable({ pet_errand = function() return errand end }, { __index = function() return none end })
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end

local function obs(t)
  local o = { tick = 8, time = 0, guid = "0000000000000101", race = 2, class = 3, map = 1, x = 700, y = 700, z = 0,
              units = {}, objects = {}, auras = {}, party = {}, battlefields = {} }
  for k, v in pairs(t) do o[k] = v end
  return o
end
local function field(status) return { { status = status, type = 3, map = 529, time = 1 } } end
local function bg_calls(o)
  calls = {}
  decide(o)
  local seen = {}
  for _, c in ipairs(calls) do if c:find("^bg_") then seen[#seen + 1] = c end end
  return table.concat(seen, ",")
end

-- The ab policy.
memory = {}
assert(loadfile(BRAINS .. "/arathi.lua"))()
errand = true
expect(bg_calls(obs{ time = 100 }) == "", "a hunter getting a pet does not join")
expect(bg_calls(obs{ time = 101, battlefields = field("invited") }) == "", "nor enter")
errand = false
expect(bg_calls(obs{ time = 200 }) == "bg_join", "joins once it has one")
expect(bg_calls(obs{ time = 201, battlefields = field("invited") }) == "bg_enter", "and enters")
on_input("bench")
local got = bg_calls(obs{ time = 300, map = 529, battlefields = field("in_progress") })
expect(got == "bg_leave", "bench leaves a running match", got)
expect(bg_calls(obs{ time = 301, map = 529, battlefields = field("in_progress") }) == "", "once, not every tick")
expect(bg_calls(obs{ time = 310, battlefields = field("queued") }) == "bg_leave", "bench leaves the queue")
expect(bg_calls(obs{ time = 400 }) == "", "and never joins")
on_input("go")
expect(bg_calls(obs{ time = 500 }) == "bg_join", "go joins again")

-- The module, from somebody else's policy.
memory = { resident = { x = 1 } }
inc = {}
function decide() return "theirs" end
function on_message() return "theirs" end
function on_input() return "theirs" end
local arathi = include("arathi_play")
expect(arathi.play(obs{}) == false, "play: false out of a match")
expect(arathi.play(obs{ battlefields = field("in_progress") }) == false, "play: false before the port lands")
expect(arathi.play(obs{ map = 529, battlefields = field("in_progress") }) == true, "play: true in the match")
arathi.heard("peer", "go 2 3")
expect(memory.arathi.order and memory.arathi.order.node == 2, "heard: the captain's order kept")
expect(arathi.input("4") and memory.arathi.fixed == 4, "input: holds a base")
expect(decide() == "theirs" and on_message() == "theirs" and on_input() == "theirs", "the caller's globals untouched")
local stray
for k in pairs(memory) do if k ~= "resident" and k ~= "arathi" and k ~= "goal" and k ~= "focus" then stray = k end end
expect(not stray and memory.resident.x == 1, "state only in memory.arathi", stray)

if bad > 0 then error(bad .. " wrong") end
