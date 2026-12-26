-- Arathi Basin and Warsong Gulch, both queues at once: whichever battle comes
-- first is played. For a character whose level bracket is thinly filled. The
-- matches are in arathi_play.lua and warsong_play.lua.
--
--   wb ctl <name> brain use lua:/path/to/arathi_warsong.lua
--   wb ctl <name> brain input rest | go
--   wb ctl <name> brain input bench (leave the battle and both queues, until go)

memory = memory or {}

local combat = include("combat")
local honor = include("honor")
local GAMES = { { type = 3, map = 529, play = include("arathi_play") },
                { type = 2, map = 489, play = include("warsong_play") } }

-- Entering a battle takes us out of the other queue without a word from the
-- realm, so its entry stays in our list, growing older. Nobody in a battle can
-- join a queue: a wait that began before we were last in one is such a leftover,
-- and so is an invitation that long ago ran out (it stands for 60 s).
local function leftover(obs, field)
  if field.status == "queued" then return obs.time - field.time < (memory.fought_at or -1e9) end
  return field.status == "invited" and field.time <= 0
end

-- What a module may see of the queues: its own only, or it would take the
-- other's place in the queue for its own and never join. No leftovers either.
local function only(obs, kind)
  local own = {}
  for _, field in ipairs(obs.battlefields) do
    if field.type == kind and not leftover(obs, field) then own[#own + 1] = field end
  end
  return setmetatable({ battlefields = own }, { __index = obs })
end

local function field_of(obs, status)
  for _, game in ipairs(GAMES) do
    for _, field in ipairs(obs.battlefields) do
      if field.type == game.type and field.status == status and not leftover(obs, field) then return game end
    end
  end
end

-- Out of the battle and every queue, one a second.
local function leave_all(obs)
  if obs.time - (memory.left_at or -100) < 1 then return end
  for _, field in ipairs(obs.battlefields) do
    if field.status ~= "none" and not leftover(obs, field) then
      wb.bg_leave(field.type)
      memory.left_at = obs.time
      return
    end
  end
end

function decide(obs)
  include("emotes").tick(obs)
  local game = field_of(obs, "in_progress")
  if game then memory.fought_at = obs.time end
  if memory.benched then return leave_all(obs) end
  if memory.resting then return end
  if game then
    game.play.queue(only(obs, game.type))
    game.play.play(obs)
    return
  end
  if honor.step(obs, leftover) then return end   -- what was earned is spent on gear
  local hold = combat.pet_errand(obs)
  game = field_of(obs, "invited")
  if game then return game.play.queue(only(obs, game.type), hold) end
  for _, g in ipairs(GAMES) do g.play.queue(only(obs, g.type), hold) end
end

function on_message(peer, text) for _, g in ipairs(GAMES) do g.play.heard(peer, text) end end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched, memory.left_at = true, nil wb.stop() wb.stop_attack()
  else
    if text == "go" then memory.resting, memory.benched = false, false end
    for _, g in ipairs(GAMES) do g.play.input(text) end
  end
end
