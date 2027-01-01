-- One wait for a patrol before a pull, not one after another. Two rules make us
-- wait, each with a clock of its own: `round` (rounds.lua: one that has passed
-- comes round again, ninety seconds) and `near` (party.lua: one stands by the pack
-- or walks through it, forty seconds, two minutes where the pull would be four or
-- more). One often begins when the other has done. (43 whole runs, 2026-12-27: 370 s
-- a run in these waits, 185 of the 313 pulls after one had more than one of its
-- lines.) A trial: with the parties whose row has `one_wait_trial`, at every other
-- pull where a second rule would begin, it is left out. The line says which, and
-- names both.
local M = {}

local SAID = 40     -- ticks: a wait of less is none; when `near` says itself (party.lua)
local SAME = 15     -- yards: the same pack (rounds.lua)
local KEEP = 480    -- ticks: what is older is another pull (rounds.lua)

local function whole(w)
  return type(w) == "table" and type(w.x) == "number" and type(w.y) == "number" and type(w.tick) == "number" and type(w.n) == "table"
end

-- `kind` would wait this tick before pulling `first`. True: it may not.
function M.bars(obs, first, kind, trial, say)
  if not trial or type(first) ~= "table" or type(first.x) ~= "number" then return false end
  local run = type(memory.run) == "table" and memory.run or {}
  local w = memory.one_wait
  if not whole(w) or w.pulls ~= run.pulls or obs.tick < w.tick or obs.tick - w.tick > KEEP or (w.x - first.x) ^ 2 + (w.y - first.y) ^ 2 > SAME * SAME then
    w = { n = {}, pulls = run.pulls }
    memory.one_wait = w
  end
  w.x, w.y, w.tick = first.x, first.y, obs.tick
  if w.first and w.first ~= kind then
    if w.out == nil then
      run.second_waits = (type(run.second_waits) == "number" and run.second_waits or 0) + 1
      w.out = run.second_waits % 2 == 1
      say(obs, string.format("a second wait for one pull, no. %d of this run: %s after %s, %s", run.second_waits, kind, w.first, w.out and "left out" or "waited as before"))
    end
    return w.out
  end
  w.n[kind] = (type(w.n[kind]) == "number" and w.n[kind] or 0) + 1
  if not w.first and w.n[kind] >= SAID then w.first = kind end
  return false
end

-- Waited to the end with the patrol still by the pack: where we stood. No wait again from there
-- before the next fight, for any pack. (Sevdan's five, Scholomance, 28 Dec 2026, 02:35:07 to 02:41: two
-- minutes for a Necrofiend among 39, the pull begun and broken off for one beside the way, and
-- the two minutes anew, again and again. Uther's finding. For all, no trial.)
local HERE = 15     -- yards: as SAME above
function M.spent(obs)
  local run = type(memory.run) == "table" and memory.run or {}
  memory.waited_out = { x = obs.x, y = obs.y, map = obs.map, pulls = run.pulls }
end

function M.over(obs)
  local run, w = type(memory.run) == "table" and memory.run or {}, memory.waited_out
  return type(w) == "table" and type(w.x) == "number" and type(w.y) == "number" and w.map == obs.map and w.pulls == run.pulls and
         (w.x - obs.x) ^ 2 + (w.y - obs.y) ^ 2 <= HERE * HERE
end

return M
