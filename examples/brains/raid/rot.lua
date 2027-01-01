-- One whose body poisons the ground where he fell (Lord Kri, Temple of Ahn'Qiraj; `rots` in raid/data.lua).
--
--   rot.note(obs, foes)    each look: where he lives, and where he fell
--   rot.from(obs)          the place we stand too near to (x, y, name) and how far to go, or nil. For everybody, tanks too
--   rot.near(obs)          does such a place burn within sight of us: nobody goes to his body yet
--
-- His body need not be seen: of a crowd the client tells us the nearest only. Gone from among his fellows he counts as
-- fallen where he last stood; seen alive again the place is struck out.
local data = include("raid/data")
local M = {}

local function known()
  if type(memory.rots) ~= "table" or type(memory.rots.at) ~= "table" or type(memory.rots.alive) ~= "table" then memory.rots = { at = {}, alive = {} } end
  return memory.rots
end

function M.note(obs, foes)
  if not data.rots then return end
  local r = known()
  local here = {}
  for _, list in ipairs({ foes or {}, obs.units or {} }) do
    for _, u in ipairs(list) do
      if data.rots[u.entry or 0] and u.x and not here[u.guid] then
        here[u.guid] = true
        if u.dead or u.health == 0 then
          r.alive[u.guid] = nil
          if not r.at[u.guid] then r.at[u.guid] = { x = u.x, y = u.y, tick = obs.tick, entry = u.entry, name = u.name } end
        else
          r.at[u.guid] = nil
          r.alive[u.guid] = { x = u.x, y = u.y, entry = u.entry, name = u.name, fights = u.target ~= nil and obs.in_combat or nil }
        end
      end
    end
  end
  for guid, a in pairs(r.alive) do
    if not here[guid] then
      r.alive[guid] = nil
      if a.fights then r.at[guid] = { x = a.x, y = a.y, tick = obs.tick, entry = a.entry, name = a.name } end
    end
  end
  for guid, p in pairs(r.at) do
    local d = data.rots[p.entry]
    if obs.tick < p.tick or not d or obs.tick - p.tick > d.ticks and not here[guid] then r.at[guid] = nil end
  end
end

local function burns(obs, p) return obs.tick - p.tick <= data.rots[p.entry].ticks end

function M.from(obs)
  if not data.rots then return nil end
  for _, p in pairs(known().at) do
    local yards = data.rots[p.entry].yards
    if burns(obs, p) and (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 < yards ^ 2 then
      return { x = p.x, y = p.y, name = "where " .. (p.name or "he") .. " fell" }, yards + 2
    end
  end
end

function M.near(obs)
  if not data.rots then return false end
  for _, p in pairs(known().at) do
    if burns(obs, p) and (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 < 60 ^ 2 then return true end
  end
  return false
end

return M
