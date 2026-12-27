-- Rounds in the pit (world/pit.lua) and nothing else: for trying them with a few. Between rounds it stands where it is:
-- there is no inn near the arena, and hangout.lua would walk to one.
--
--   wb ctl <name> brain use lua:/path/to/world/pit_fight.lua
--   wb ctl <name> brain input round first 60 Saldor Salhal Surzel Surmar     -- to one of them: the bell in sixty seconds
--   wb ctl <name> brain input stop                                          -- to the same one: over for all
memory = memory or {}
local pit = include("world/pit")
local referee = include("world/referee")
local emotes = include("emotes")
local now

function decide(obs)
  now = obs
  referee.step(obs)
  if not (pit.step(obs) or pit.rise(obs)) then emotes.tick(obs) end
end

function on_message() end

function on_input(text)
  local id, wait, list = string.match(text, "^round (%S+) (%d+) (.+)$")
  if id and now then
    local names = {}
    for name in string.gmatch(list, "%S+") do names[#names + 1] = name end
    referee.call(now, { id = id, names = names, wait = tonumber(wait) })
  elseif text == "stop" then referee.stop() end
end
