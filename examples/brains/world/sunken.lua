-- A finished quest taken by a thing that lies under water: swum down to, handed in, and up again. 280's charge lies 11 yd
-- under the lake at Loch Modan's dam: 1,207 hand-in trips ended at the surface over it (to 27 Dec), not one handed in.
--
--   local sunken = include("sunken")
--   sunken.depth(thing)          -- yards of water over a thing we could not wade to; nil for any other, or without the client's water calls
--   sunken.down(obs, thing)      -- "going", "there" (in reach of it), "no" (the client refuses the way) or "far" (not over it yet)
--   sunken.up(obs, wanted)       -- every tick, before all else of the living: true while on the way up. wanted: still something to hand in down there
--
-- Down only from the water over it; up when it is handed in or given up, or when half the breath is gone, a fight or not.
local M = {}
local WADE = 1.5                 -- yards: as artisan_dive.lua
local OVER = 12                  -- yards aside of it at which it is ours to see to: the trip ends within 6 of it (quest.lua), from() lies 8 off at most
local REACH = 4                  -- as quest.lua's talk
local NO = 12                    -- ticks of no before we believe it: as artisan_dive.lua

local function store() return type(memory.quest) == "table" and memory.quest or {} end

function M.depth(thing)
  if not (thing.x and thing.y and thing.z and wb.water and wb.swim_to and wb.breath and wb.swimming) then return nil end
  local depth, top = wb.water(thing.x, thing.y, thing.z)
  if type(depth) ~= "number" or type(top) ~= "number" or top - thing.z <= WADE then return nil end
  return top - thing.z, top
end

-- Where to go down from: 280's charge lies under a ledge of the dam, and 19 of the first 29 dives (27 Dec, 01:09 to 02:13)
-- were refused for the wall. Where we are, or the nearest of 24 places round it with a clear line; nil: none.
local function from(obs, thing, top)
  local function clear(x, y) return wb.sight(x, y, top - 0.2, thing.x, thing.y, thing.z + 2) ~= false end      -- (heights as the client's swim_to asks)
  if not wb.sight or clear(obs.x, obs.y) then return { x = obs.x, y = obs.y } end
  local best, least
  for _, r in ipairs({ 4, 6, 8 }) do
    for i = 0, 7 do
      local x, y = thing.x + r * math.cos(i * math.pi / 4), thing.y + r * math.sin(i * math.pi / 4)
      local off = math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2)
      if (not least or off < least) and clear(x, y) and wb.sight(obs.x, obs.y, top - 0.2, x, y, top - 0.2) ~= false then best, least = { x = x, y = y }, off end
    end
  end
  return best
end

function M.down(obs, thing)
  local under, top = M.depth(thing)
  if not under then return "no" end
  local flat = math.sqrt((thing.x - obs.x) ^ 2 + (thing.y - obs.y) ^ 2)
  if math.sqrt(flat ^ 2 + (thing.z - obs.z) ^ 2) <= REACH then
    if obs.moving then wb.stop() return "going" end
    return "there"
  end
  if not wb.swimming() or flat > OVER then return "far" end
  local q = store()
  local d = q.sunk
  if type(d) ~= "table" or d.guid ~= thing.guid or d.map ~= obs.map then
    d = { guid = thing.guid, map = obs.map, top = top, no = 0, from = from(obs, thing, top) }
    q.sunk = d
    wb.log(string.format("diving for %s, %.0f yd down", thing.name or "who takes a quest", under))
  end
  if obs.moving and d.swims then return "going" end
  -- First along the surface to where the line down is clear.
  local at = type(d.from) == "table" and d.from
  if at and math.sqrt((at.x - obs.x) ^ 2 + (at.y - obs.y) ^ 2) <= 1 then d.from, at = nil, nil end
  local ok, why
  if at then ok, why = wb.swim_to(at.x, at.y, top - 1.2) else ok, why = wb.swim_to(thing.x, thing.y, thing.z + 1) end
  d.swims = ok ~= nil and ok ~= false
  if d.swims then d.no = 0 return "going" end
  d.no = d.no + 1
  if d.no < NO then return "going" end
  wb.log("no way down: " .. tostring(why))
  d.over = true
  return "no"
end

function M.up(obs, wanted)
  local q = store()
  local d = q.sunk
  if d == nil then return false end
  if type(d) ~= "table" or type(d.top) ~= "number" or d.map ~= obs.map or obs.dead or obs.ghost or not (wb.swimming and wb.swimming()) then
    q.sunk = nil
    return false
  end
  local left, full = wb.breath()
  if type(left) == "number" and type(full) == "number" and left < full / 2 and not d.over then
    d.over = true
    q.no_take = q.no_take or {}
    q.no_take[d.guid] = obs.tick + 1200                -- as one we find no way to (quest.lua)
    wb.log("half the breath gone: up")
  end
  if not wanted then d.over = true end
  if not d.over then return false end
  if obs.z >= d.top - 2 then q.sunk = nil return false end
  if not (obs.moving and d.rising) then
    local ok = wb.swim_to(obs.x, obs.y, d.top - 1.2)
    d.rising = ok ~= nil and ok ~= false
  end
  return true
end

return M
