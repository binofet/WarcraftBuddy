-- Rounds in the pit (world/pit.lua) and nothing else: for trying them with a few. Between rounds it hangs out.
--
--   wb ctl <name> brain use lua:/path/to/world/pit_fight.lua
--   wb ctl <name> brain input round first 60 Saldor Salhal Surzel Surmar     -- to one of them: the bell in sixty seconds
--   wb ctl <name> brain input stop                                          -- to the same one: over for all
memory = memory or {}
local pit = include("world/pit")
local hangout = include("world/hangout")
local emotes = include("emotes")
local clock

function decide(obs)
  clock = obs.time
  if pit.step(obs) then hangout.leave() return end
  emotes.tick(obs)
  hangout.step(obs)
end

function on_message() end

function on_input(text)
  local id, wait, list = string.match(text, "^round (%S+) (%d+) (.+)$")
  if id and clock then
    local names = {}
    for name in string.gmatch(list, "%S+") do names[#names + 1] = name end
    wb.post("pit", { id = id, names = names, bell = clock + tonumber(wait) })
    wb.log("pit: called " .. id .. " for " .. #names)
  elseif text == "stop" then wb.post("pit", nil) end
end
