-- Calls a round of world/pit.lua, keeps the count and names the winner. One character is the referee and stands outside.
--
--   local referee = include("world/referee")
--   referee.call(obs, { id = "steel", names = { ... }, wait = 60 })      -- the bell in sixty seconds
--   referee.call(obs, { ..., wait = 180, early = 10 })     -- ten seconds after the last of them is ready, at the latest after wait
--                                                         -- or QUIET seconds after the last one who got ready, if some never do
--   referee.step(obs)          -- every tick while there is a round; "called" | "running" | "over" | nil
--   referee.result()           -- after "over": { id, winner = name or nil, of =, lasted = seconds, falls = { { name, by, after }, ... } }
--   referee.stop()             -- the word to stop: the round is over for all
--
-- It believes the fighters' own notes (the board "pitmen"). Out by its word is who was not at the bell, and whose client has
-- been silent for GONE seconds. Every fall is one line of the log with its second, so the count can be held against what the
-- server told each of them.
local pit = include("world/pit")
local M = {}

local GONE = 20           -- seconds: as long as the server itself keeps one who logs out in the world (WorldSession, logout timer)

local QUIET = 73          -- seconds: the longest anybody was waited for who still came (72.4 s between two "ready" of one round; seven
                          -- rounds of 27 December 2026, else 27 s at the most)

local function low(name) return string.lower(name or "") end
local function round() return type(memory.referee) == "table" and memory.referee or nil end
local function put(r) wb.post("pit", { id = r.id, names = r.names, bell = r.bell, gone = r.gone }) end

function M.call(obs, what)
  memory.referee = { id = what.id, names = what.names, bell = obs.time + what.wait, early = what.early, gone = {}, falls = {}, fell = {}, state = "called" }
  put(memory.referee)
  wb.log(string.format("referee: %s: %d called, the bell in %d s", what.id, #what.names, what.wait))
end

function M.stop()
  local r = round()
  if r and r.state ~= "over" then wb.log("referee: " .. r.id .. ": stopped") end
  memory.referee = nil
  wb.post("pit", nil)
end

function M.result()
  local r = round()
  return r and r.state == "over" and { id = r.id, winner = r.winner, of = #r.names, lasted = r.lasted, falls = r.falls } or nil
end

local function fall(r, name, by, after)
  r.fell[low(name)] = true
  r.falls[#r.falls + 1] = { name = name, by = by, after = after }
  wb.log(string.format("referee: %s: %s out%s after %.0f s, %d left", r.id, name, by and " by " .. by or "", after, #r.names - #r.falls))
end

function M.step(obs)
  local r = round()
  if not r then return nil end
  if r.state == "over" or obs.tick % 4 ~= 0 then return r.state end
  if obs.time < r.bell then
    if r.early and r.bell - obs.time > r.early then
      local ready = 0
      for _, name in ipairs(r.names) do
        local n = wb.posted("pitmen", low(name))
        if type(n) == "table" and n.round == r.id and n.state == "ready" then ready = ready + 1 end
      end
      if ready ~= r.ready then r.ready, r.ready_at = ready, obs.time end
      if ready < #r.names and (ready < 2 or obs.time - (r.ready_at or obs.time) < QUIET) then return r.state end
      r.bell = obs.time + r.early
      wb.log(string.format("referee: %s: %s %d ready, the bell in %d s", r.id, ready == #r.names and "all" or ready .. " of", #r.names, r.early))
      put(r)
    end
    return r.state
  end
  local first = r.state == "called"
  r.state = "running"
  local told = false
  for _, name in ipairs(r.names) do
    if not r.fell[low(name)] then
      local n = wb.posted("pitmen", low(name))
      local ours = type(n) == "table" and n.round == r.id
      if ours and n.state == "out" then fall(r, name, n.by, math.max(0, (n.at or obs.time) - r.bell))
      elseif first and not ours or ours and obs.time - (n.seen or 0) > GONE and n.state ~= "won" then
        r.gone[#r.gone + 1] = name
        told = true
        fall(r, name, first and not ours and "not being there" or "silence", obs.time - r.bell)
      end
    end
  end
  if told then put(r) end
  local left = pit.standing({ id = r.id, names = r.names, gone = r.gone })
  if #left <= 1 then
    r.state, r.lasted = "over", obs.time - r.bell
    for _, name in ipairs(r.names) do if low(name) == left[1] then r.winner = name end end
    wb.log(string.format("referee: %s: over after %.0f s, %s", r.id, r.lasted, r.winner and "won by " .. r.winner or "nobody left"))
  end
  return r.state
end

return M
