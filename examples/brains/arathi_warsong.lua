-- Arathi Basin and Warsong Gulch, both queues at once: whichever battle comes
-- first is played. For a character whose level bracket is thinly filled. The
-- matches are in arathi_play.lua and warsong_play.lua.
--
--   wb ctl <name> brain use lua:/path/to/arathi_warsong.lua
--   wb ctl <name> brain input rest | go
--   wb ctl <name> brain input bench (leave the battle and both queues, until go)

memory = memory or {}

local combat = include("combat")
local GAMES = { { type = 3, map = 529, play = include("arathi_play") },
                { type = 2, map = 489, play = include("warsong_play") } }

-- What a module may see of the queues: its own only, or it would take the
-- other's place in the queue for its own and never join.
local function only(obs, kind)
  local own = {}
  for _, field in ipairs(obs.battlefields) do if field.type == kind then own[#own + 1] = field end end
  return setmetatable({ battlefields = own }, { __index = obs })
end

local function field_of(obs, status)
  for _, game in ipairs(GAMES) do
    for _, field in ipairs(obs.battlefields) do
      if field.type == game.type and field.status == status then return game end
    end
  end
end

-- Out of every queue but `keep`'s, one a second.
local function drop(obs, keep)
  if obs.time - (memory.left_at or -100) < 1 then return end
  for _, field in ipairs(obs.battlefields) do
    if field.type ~= keep and field.status ~= "none" then
      wb.bg_leave(field.type)
      memory.left_at = obs.time
      return
    end
  end
end

function decide(obs)
  include("emotes").tick(obs)
  if memory.benched then return drop(obs) end
  if memory.resting then return end
  local game = field_of(obs, "in_progress")
  if game then                -- One battle at a time: an invitation to the other would hold a seat we do not take.
    drop(obs, game.type)
    game.play.queue(only(obs, game.type))
    game.play.play(obs)
    return
  end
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
