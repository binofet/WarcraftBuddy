-- Eye of the Storm, played by every character on both sides: the policy that
-- does nothing but queue for it and play it. The match is in eots_play.lua,
-- which says how it is played.
--
--   wb ctl <name> brain use lua:/path/to/eots.lua
--   wb ctl <name> brain input rest | go | 1..4 (hold that tower) | 5 (the flag) | plan
--   wb ctl <name> brain input bench (leave the battle and the queue, until go)

memory = memory or {}

local combat = include("combat")
local eots = include("eots_play")
local honor = include("honor")

-- Benched, to free a place for somebody else: out of the battle and the queue.
local function sit_out(obs)
  if obs.time - (memory.left_at or -100) < 5 then return end
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" or field.status == "invited" or field.status == "queued" then
      wb.bg_leave(field.type)
      memory.left_at = obs.time
      return
    end
  end
end

function decide(obs)
  if memory.benched then return sit_out(obs) end
  if memory.resting then return end
  if honor.step(obs) then return end   -- between matches: what was earned is spent on gear
  -- A hunter with no pet gets one before the next match.
  local hold = obs.map ~= 566 and combat.pet_errand(obs)
  eots.queue(obs, hold)
  eots.play(obs)
end

function on_message(peer, text) eots.heard(peer, text) end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched, memory.left_at = true, nil wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting, memory.benched = false, false eots.input(text)
  else eots.input(text) end
end
