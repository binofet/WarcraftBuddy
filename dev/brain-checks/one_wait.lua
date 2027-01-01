-- One wait for a patrol before a pull, not one after another (dungeon/one_wait.lua):
-- the trial's every other second wait is left out, and rounds.lua asks first.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/one_wait.lua"))()
local said
local function say(_, s) said[#said + 1] = s end
local pack = { x = 10, y = 10 }
-- `first` waits for `n` ticks, then the other asks for ten: how often it was barred.
local function pull(t, first, second, n, trial, at)
  said = {}
  for i = 1, n do if M.bars({ tick = t + i }, at or pack, first, trial, say) then return "the first barred" end end
  local barred = 0
  for i = 1, 10 do if M.bars({ tick = t + n + i }, at or pack, second, trial, say) then barred = barred + 1 end end
  return barred
end
memory = { run = { pulls = 1 } }
local got = pull(0, "round", "near", 60, true)
expect(got == 10 and #said == 1 and said[1] == "a second wait for one pull, no. 1 of this run: near after round, left out", "the first second wait: left out, both named, said once", tostring(got) .. " " .. table.concat(said, "|"))
memory.run.pulls = 2
got = pull(200, "near", "round", 60, true)
expect(got == 0 and #said == 1 and string.find(said[1], "round after near, waited as before", 1, true), "the next: waited as before", tostring(got) .. " " .. table.concat(said, "|"))
memory.run.pulls = 3
got = pull(400, "round", "near", 60, true)
expect(got == 10 and string.find(said[1] or "", "no. 3", 1, true), "the third: left out", got)
memory.run.pulls = 4
got = pull(600, "round", "near", 5, true)
expect(got == 0 and #said == 0, "a first wait of a second is none: the other waits", got)
memory.run.pulls = 5
got = pull(800, "near", "near", 300, true)
expect(got == 0 and #said == 0, "one rule alone keeps its whole clock", got)
memory = { run = { pulls = 1 } }
got = pull(0, "round", "near", 60, nil)
expect(got == 0 and #said == 0 and memory.one_wait == nil, "a party not in the trial: as before, nothing kept", got)
memory = { run = { pulls = 1 } }
pull(0, "round", "round", 60, true)
got = 0
for i = 1, 10 do if M.bars({ tick = 80 + i }, { x = 60, y = 10 }, "near", true, say) then got = got + 1 end end
expect(got == 0, "another pack: its own first wait", got)
memory = { run = { pulls = 1, second_waits = "x" }, one_wait = { x = 10, y = 10, tick = 0, n = 5 } }
expect(pull(0, "round", "near", 60, true) == 10, "memory of another shape: no error")
memory = { one_wait = "x" }
expect(pull(0, "round", "near", 60, true) == 10, "no run in memory: no error")

-- rounds.lua: asked only when it would wait, and obeyed.
local R = assert(loadfile(BRAINS .. "/dungeon/rounds.lua"))()
local function rounds(near_at, bars)
  memory = {}
  local two = { { guid = "p", x = 0, y = 0, name = "Pack" }, { guid = "q", x = 1, y = 0 } }
  for t = 1, 20 do
    local o = { tick = 8 * t, units = {} }
    for i = 1, 3 do o.units[i] = { guid = "g" .. i, x = t < 5 and near_at or 90, y = i, hostile = true, name = "Warden" } end
    R.track(o, function() return true end)
  end
  return R.wait({ tick = 161 }, two, function() end, bars)
end
local asked = 0
expect(rounds(20) == true, "a round is due: waited for")
expect(rounds(20, function() asked = asked + 1 return true end) == false and asked == 1, "barred: not waited for", asked)
expect(rounds(20, function() return false end) == true, "asked and allowed: waited for")
asked = 0
expect(rounds(80, function() asked = asked + 1 return true end) == false and asked == 0, "no round due: not even asked", asked)

-- One wait for a patrol: the five watched parties and the raid team's eight. Without the twenty
-- seconds after a rest: the five alone.
function include(n) return assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
local waits, rests = {}, {}
for _, p in ipairs(include("instances").parties) do
  if p.one_wait_trial then waits[#waits + 1] = p[1] end
  if p.rest_at_once then rests[#rests + 1] = p[1] end
end
table.sort(waits) table.sort(rests)
expect(table.concat(rests, " ") == "degdan guxdan ouldan ourdan ragdan", "no twenty seconds after a rest: five parties and no others", table.concat(rests, " "))
expect(table.concat(waits, " ") == "degdan gardan guxdan hoxdan maldan nordan ouldan ourdan paxdan ragdan sevdan tibdan vendan", "one wait: those and the raid's eight", table.concat(waits, " "))
if bad > 0 then error("failed: " .. bad) end
