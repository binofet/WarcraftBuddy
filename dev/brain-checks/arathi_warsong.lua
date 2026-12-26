-- arathi_warsong.lua: a character in both queues joins each beside the other,
-- enters the first that calls, and gives up the other queue once it plays.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local calls = {}
local none = function() return false end
wb = setmetatable({ name = "me", world_state = function() return 0 end, match_ended = none, mounted = none },
  { __index = function(_, k) return function(a) if k:find("^bg_") then calls[#calls + 1] = k .. " " .. tostring(a) end return true end end })
local combat = setmetatable({ pet_errand = none }, { __index = function() return none end })
local inc, played = {}, {}
function include(n)
  if n == "combat" then return combat end
  if n == "emotes" then return { tick = none } end
  if inc[n] == nil then
    local m = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))()
    m.play = function() played[#played + 1] = n return true end   -- The queues are what is tried here.
    inc[n] = m
  end
  return inc[n]
end
memory = {}
assert(loadfile(BRAINS .. "/arathi_warsong.lua"))()

local function f(kind, status, time) return { type = kind, status = status, map = kind == 3 and 529 or 489, time = time or 1 } end
local function run(time, map, ...)
  calls, played = {}, {}
  decide({ tick = 8, time = time, guid = "0000000000000101", race = 1, class = 1, map = map, x = 0, y = 0, z = 0,
           units = {}, objects = {}, auras = {}, party = {}, battlefields = { ... } })
  return table.concat(calls, ","), table.concat(played, ",")
end

local got = run(100, 0)
expect(got == "bg_join 3,bg_join 2", "in neither queue: joins both", got)
got = run(116, 0, f(3, "queued"))
expect(got == "bg_join 2", "waiting for Arathi: still joins Warsong", got)
got = run(140, 0, f(2, "queued"))
expect(got == "bg_join 3", "waiting for Warsong: still joins Arathi", got)
got = run(150, 0, f(3, "queued"), f(2, "queued"))
expect(got == "", "in both: waits", got)
got = run(160, 0, f(3, "queued"), f(2, "invited"))
expect(got == "bg_enter 2", "Warsong calls: enters it", got)
got = run(170, 0, f(3, "invited"), f(2, "queued"))
expect(got == "bg_enter 3", "Arathi calls: enters it", got)
local who
got, who = run(200, 489, f(3, "queued"), f(2, "in_progress"))
expect(got == "bg_leave 3" and who == "warsong_play", "in Warsong: plays it, gives up Arathi's queue", got .. " / " .. who)
got, who = run(300, 529, f(3, "in_progress"), f(2, "invited"))
expect(got == "bg_leave 2" and who == "arathi_play", "in Arathi, Warsong calls: turned down", got .. " / " .. who)
got = run(320, 529, f(3, "in_progress"))
expect(got == "", "one battle, no queue: nothing pressed for the queues", got)
on_input("bench")
got = run(400, 0, f(3, "queued"), f(2, "queued"))
expect(got == "bg_leave 3", "bench: out of the first queue", got)
got = run(402, 0, f(2, "queued"))
expect(got == "bg_leave 2", "and out of the second", got)
expect(run(500, 0) == "", "and joins neither")
on_input("go")
got = run(600, 0)
expect(got == "bg_join 3,bg_join 2", "go: joins both again", got)

if bad > 0 then error(bad .. " wrong") end
