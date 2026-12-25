-- A leader sent to and fro: one rule orders it to one place, another back, and
-- each undoes the other on arrival. It walks, so it does not stand still, and
-- only the ten-minute alarm ended it. (Shadowfang Keep, before Razorclaw, five
-- runs of two parties on 2026-12-23 to 25: dg4h from 14:25 to 14:35:17 between
-- -181 2233 and -188 2220, a turn every four seconds.) What it is asked for is
-- in memory.asked; the same few asked for again and again on the same ground,
-- with nothing else come of it, is this.
local M = {}

local LONG = 75      -- seconds of it
local BACKS = 10     -- times gone back to a place asked for before
local GROUND = 45    -- yards: the ground it all happens on, corner to corner
local TIMES = 3      -- at one stop; after that the ten-minute alarm has it

-- What was asked, without where a walking creature is by now, or who asked.
local function key(asked)
  local who = string.match(asked, "^approach (.-), ")
  return who and "approach " .. who or (string.gsub(asked, ", by .*$", ""))
end

local function fresh(obs, sig, was)
  return { sig = sig, time = obs.time, tick = obs.tick, x1 = obs.x, x2 = obs.x, y1 = obs.y, y2 = obs.y, asks = {}, n = 0, backs = 0,
           times = type(was) == "table" and was.sig == sig and tonumber(was.times) or 0 }
end

-- `sig`: what progress is told by; another one is a fresh start. Returns what
-- it goes between and for how long, once, or nil.
function M.seen(obs, sig)
  local w = memory.shuttle
  if type(w) ~= "table" or w.sig ~= sig or type(w.asks) ~= "table" or type(w.time) ~= "number" or type(w.tick) ~= "number" or type(w.x1) ~= "number" or
     type(w.backs) ~= "number" or type(w.n) ~= "number" or obs.tick < w.tick or obs.tick - w.tick > 20 or obs.in_combat or
     -- A wait, or something done with our own things, is not this.
     type(memory.waited) == "number" and memory.waited >= obs.tick - 2 and memory.waited <= obs.tick or
     type(memory.busy_at) == "number" and memory.busy_at >= obs.tick - 2 and memory.busy_at <= obs.tick then
    memory.shuttle = fresh(obs, sig, w)
    return nil
  end
  w.tick = obs.tick
  w.x1, w.x2, w.y1, w.y2 = math.min(w.x1, obs.x), math.max(w.x2, obs.x), math.min(w.y1, obs.y), math.max(w.y2, obs.y)
  if (w.x2 - w.x1) ^ 2 + (w.y2 - w.y1) ^ 2 > GROUND * GROUND then memory.shuttle = fresh(obs, sig, w) return nil end
  if type(memory.asked) ~= "string" then return nil end
  local k = key(memory.asked)
  if k ~= w.last then
    if w.asks[k] then w.backs = w.backs + 1
    elseif w.n < 12 then w.n = w.n + 1 w.asks[k] = 0 end
    if w.asks[k] then w.asks[k] = w.asks[k] + 1 end
    w.last = k
  end
  if obs.time - w.time < LONG or w.backs < BACKS or w.times >= TIMES then return nil end
  local list = {}
  for name, n in pairs(w.asks) do list[#list + 1] = { name = name, n = n } end
  table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
  local where = {}
  for _, e in ipairs(list) do
    for _, u in ipairs(obs.units or {}) do if u.name and e.name == "approach " .. tostring(u.guid) then e.name = "approach " .. u.name end end
  end
  for i = 1, math.min(3, #list) do where[i] = string.format("%s (%d times)", list[i].name, list[i].n) end
  local out = { time = obs.time - w.time, where = table.concat(where, ", ") }
  memory.shuttle = fresh(obs, sig, w)
  memory.shuttle.times = w.times + 1
  return out
end

return M
