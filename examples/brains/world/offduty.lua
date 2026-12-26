-- For a team with nothing to do: it hangs out (hangout.lua) and answers what
-- others do near it (emotes.lua). It joins nothing, buys nothing, starts nothing.
--
--   wb ctl <name> brain use lua:/path/to/world/offduty.lua
--   wb ctl <name> brain input rest | go
memory = memory or {}
local hangout = include("world/hangout")
local emotes = include("emotes")

function decide(obs)
  emotes.tick(obs)
  if memory.resting then return end
  hangout.step(obs)
end

function on_message() end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop()
  elseif text == "go" then memory.resting = nil end
end
