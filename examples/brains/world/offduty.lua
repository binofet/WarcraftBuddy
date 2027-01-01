-- For a team with nothing to do: it hangs out (hangout.lua) and answers what
-- others do near it (emotes.lua). It joins nothing and starts nothing. Where
-- there are docks (docks.lua: Booty Bay) each fishes for ten minutes of the hour,
-- in turns; the lesson and the pole it pays for itself, with the price of one loaf
-- out of its own bags where the purse is empty.
--
--   wb ctl <name> brain use lua:/path/to/world/offduty.lua
--   wb ctl <name> brain input rest | go
memory = memory or {}
local hangout = include("world/hangout")
local docks = include("world/docks")
local emotes = include("emotes")

function decide(obs)
  emotes.tick(obs)
  if type(memory.fishing) == "table" then include("fishing").guard(obs) end      -- the pole is no weapon: away with it afterwards
  if memory.resting then
    if docks.on() then docks.leave(obs) end
    return
  end
  local was = docks.on()
  if docks.step(obs, { turns = true, sells = true }) then
    if not was then                              -- up from the chair, and out of a walk with others
      if type(memory.hangout) == "table" and memory.hangout.sits then
        memory.hangout.sits = nil
        wb.stand()
      end
      hangout.leave()
    end
    return
  end
  hangout.step(obs)
end

function on_message() end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop()
  elseif text == "go" then memory.resting = nil end
end
