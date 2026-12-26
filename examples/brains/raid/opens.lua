-- A raid's door is shut to us until the server makes the place anew. Going in
-- earlier leads into the copy we are still saved to: on 26 Dec 2026 both halves
-- were still saved to Zul'Gurub of the 24th, all its bosses dead, until 21:01.
-- The server says how long each of us is saved (wb ctl <name> lockouts); a policy
-- cannot read that yet, so dev/raid-opens.py reads it and tells each of us:
--   opens <key> <seconds>      key as in data.lua; 0: open
-- Kept over a reload, not over a new login: told again after one.
local M = {}

function M.order(text)
  local key, left = string.match(text, "^opens (%a+) (%d+)$")
  if not key then return false end
  if type(memory.opens) ~= "table" then memory.opens = {} end
  memory.opens[key] = { left = tonumber(left) }      -- counted from the next tick
  return true
end

-- Once a tick: an order just given begins to count.
function M.tick(obs)
  if type(memory.opens) ~= "table" then return end
  for key, o in pairs(memory.opens) do
    if type(o) == "table" and type(o.left) == "number" then
      o.at, o.left = obs.time + o.left, nil
      wb.log(string.format("OPENS %s in %.0f s: nobody of us goes in before", key, o.at - obs.time))
    end
  end
end

-- Is `key`'s door still shut to us? How many seconds yet, else nil.
function M.shut(obs, key)
  local o = type(memory.opens) == "table" and memory.opens[key]
  if type(o) ~= "table" then return nil end
  if type(o.left) == "number" then return o.left end
  if type(o.at) ~= "number" or obs.time >= o.at then
    memory.opens[key] = nil
    wb.log("OPENS " .. key .. ": open")
    return nil
  end
  return o.at - obs.time
end

return M
