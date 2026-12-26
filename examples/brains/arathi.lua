-- Arathi Basin, played by every character on both sides: the policy that
-- does nothing but queue for Arathi and play it. The match is in
-- arathi_play.lua, which says how it is played.
--
--   wb ctl <name> brain use lua:/path/to/arathi.lua
--   wb ctl <name> brain input rest | go | 1..5 (hold that base) | plan
--   wb ctl <name> brain input bench (leave the battle and the queue, until go)

memory = memory or {}

local combat = include("combat")
local arathi = include("arathi_play")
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
  include("emotes").tick(obs)   -- a salute now and then; never takes the tick, never presses a spell
  if memory.benched then return sit_out(obs) end
  if memory.resting then return end
  if honor.step(obs) then return end   -- between matches: what was earned is spent on gear
  -- A hunter with no pet gets one before the next match.
  local hold = obs.map ~= 529 and combat.pet_errand(obs)
  arathi.queue(obs, hold)
  arathi.play(obs)
end

function on_message(peer, text) arathi.heard(peer, text) end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched, memory.left_at = true, nil wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting, memory.benched = false, false arathi.input(text)
  else arathi.input(text) end
end
