-- A roll is answered after a time of its own, as by one who reads the item
-- first. For looks and life, not for play: all five at once had the window up
-- for 0.2 to 0.4 seconds (dgh, Razorfen Kraul, 2026-12-26: offered at 4913.5 s
-- of the film, won at 4913.8). Asked for by the owner that day.
-- The seconds are a choice, measured nowhere: no log holds a person's rolls.
-- Only GIVEN is the server's (Group.h, LOOT_ROLL_TIMEOUT).
local M = {}

local SECOND = 4      -- ticks
local FIRST = 3       -- seconds before the first of us answers
local APART = 2       -- between one of us and the next
local MORE = 2        -- for each further item on the table
local GIVEN = 60      -- the server's: then silence is a pass
local EARLY = 5       -- so long before that it is answered, fight or none
local SEEN = 2        -- the winner stands on the screen so long before we leave

local function list(name) return type(memory[name]) == "table" and memory[name] or {} end

-- Each tick, before the rolls are answered: what is not yet read, or comes in a
-- fight, is kept out of memory.rolls. Nobody stands still for it.
function M.hold(obs)
  local new, later = list("rolls"), list("rolls_later")
  if #new == 0 and #later == 0 then return end
  local now, go, held = obs.tick, {}, {}
  local place = (tonumber(string.sub(tostring(obs.guid or ""), -2), 16) or 0) % 5   -- the five of a party have numbers in a row
  local count = #new
  for _, r in ipairs(later) do new[#new + 1] = r end
  for i, r in ipairs(new) do
    if not r.free then
      if type(r.seen) ~= "number" or type(r.due) ~= "number" or now < r.seen then
        local more = MORE * (#later + math.min(i, count + 1) - 1)
        r.seen = now
        r.turn = #later > 0 and tonumber(later[1].turn) or tonumber(new[1].item) or 0   -- not the same one of us first each time
        r.due = now + SECOND * (FIRST + APART * ((place + r.turn) % 5) + more)
        local all = now + SECOND * (FIRST + APART * 4 + more + SEEN)
        if type(memory.rolls_until) ~= "number" or memory.rolls_until < all then memory.rolls_until = all end
      end
      if now >= r.seen + SECOND * (GIVEN - EARLY) or now >= r.due and not obs.in_combat then
        r.free, r.at = true, r.seen     -- the wait for its facts counts from the offer
      end
    end
    if r.free then go[#go + 1] = r else held[#held + 1] = r end
  end
  memory.rolls = go
  memory.rolls_later = #held > 0 and held or nil
end

-- True while a winner is not known yet, by the leader's own offers: the party
-- does not leave before. It ends by itself, at the server's sixty seconds at the latest.
function M.open(obs)
  if #list("rolls") > 0 or #list("rolls_later") > 0 then return true end
  local till = memory.rolls_until
  if type(till) ~= "number" then return false end
  if obs.tick >= till or till - obs.tick > SECOND * GIVEN then memory.rolls_until = nil return false end
  return true
end

-- True for thirty seconds after the last boss's loot is taken, or after his death
-- when nothing was. For looks, not for play: the film of a run needs an end. (The
-- Wailing Caverns, Guxdan, 2026-12-27: Verdan's cape was won 12.5 seconds before they
-- were gone, too tight for an ending; the video lead asked for about thirty.)
local STAY = 30       -- seconds: that wish, measured nowhere
function M.stay(obs, run)
  if type(run) ~= "table" then return false end
  for _, at in ipairs({ tonumber(run.boss_at) or -1, tonumber(run.taken_at) or -1 }) do
    if at >= 0 and obs.time >= at and obs.time - at < STAY then return true end
  end
  return false
end

return M
