-- Warsong Gulch, played by every character on both sides from this one file:
-- queue, play the match (warsong_play.lua), queue again. Between two matches
-- it hangs out in a town (world/hangout.lua), never in a starting place.
--
-- Everyone tells the team where it is, how hurt it is and whether it holds
-- the flag, and passes on where it sees the enemy's carrier or a flag on the
-- ground. From that, the state of the two flags (world states) and the
-- classes present, each character works out its own duty, the same way:
--
--   carry   holds the enemy's flag: run it home, wait there if ours is gone
--   escort  stays with our carrier, heals it and fights whoever is on it
--   hunt    goes for the enemy's carrier until our flag is back
--   guard   keeps our flag room
--   attack  goes for the enemy's flag
--
-- A flag on the ground comes before any of these for whoever is near it.
--
--   wb ctl <name> brain use lua:/path/to/warsong.lua
--   wb ctl <name> brain input rest | bench | bench now | go
--
-- `bench` makes room for a human player: play a running match to its end, then
-- stay out of the queue until `go`. `bench now` leaves a running match too,
-- which the server answers with Deserter: no queueing for a quarter of an hour.
-- `rest` stands still where it is.

memory = memory or {}

local warsong = include("warsong_play")
local combat = include("combat")
local hangout = include("world/hangout")

-- A match calls or begins: the hangout is left at once, and nothing more is asked
-- of it while the match runs.
local function leave_hangout()
  local s = memory.hangout
  if s and (s.job or s.walk) then hangout.leave() end
end

function decide(obs)
  include("emotes").tick(obs)   -- a salute now and then; never takes the tick, never presses a spell
  local called, playing = false, false
  for _, field in ipairs(obs.battlefields) do
    if field.status == "invited" or field.status == "in_progress" then called = true end
    if field.status == "in_progress" then playing = true end
  end
  if memory.benched then
    if memory.benched == "now" or not playing then
      warsong.leave(obs)
      if called then leave_hangout() elseif not playing then hangout.step(obs) end
      return
    end
  end
  if memory.resting then return end
  -- A hunter with no pet tames one before the next match.
  local hold = obs.map ~= 489 and combat.pet_errand(obs)
  warsong.queue(obs, hold)
  warsong.play(obs)
  if called then leave_hangout() elseif not hold then hangout.step(obs) end
end

function on_message(peer, text) warsong.heard(peer, text) end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched = "after"
  elseif text == "bench now" then memory.benched = "now" wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting, memory.benched = false, false
  else warsong.input(text) end
end
