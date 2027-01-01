-- Some stand between us and nobody until they are struck, and must fall all the same: neither friend nor enemy by their
-- faction, they are no foe to any rule that asks `hostile`. A stop's `rouse` names their entries. While that stop is ours
-- they count as enemies, so the pull, its size and the place to fight are judged as for any other pack; before and after it
-- they are left alone, as is right for people who let us by. They notice nobody, so a way may lead past them (`roused`).
-- (The Viewing Room of Scholomance: some thirty students about two neutral masters. "Kill all the students first": who
-- strikes a master before that has every student on them. warcraft.wiki.gg/wiki/Marduk_Blackpool, read 29 Dec 2026.)
local M = {}

local function names(stop, entry)
  for _, e in ipairs(type(stop) == "table" and stop.rouse or {}) do if e == entry then return true end end
  return false
end
local function book()
  local run = memory.run
  if type(run) ~= "table" then return nil end
  if type(run.rouse) ~= "table" then run.rouse = {} end
  return run.rouse
end

-- Every tick, before all else. `stop`: the leader's own; nil for the others, who only learn from it that a master is dead.
function M.mark(obs, here, stop)
  local list = stop and stop.rouse and not obs.dead and not obs.ghost and book() or nil
  for _, u in ipairs(obs.units or {}) do
    if not u.is_player then
      local dead = u.dead or (u.health or 0) <= 0
      if dead then
        if list then list[u.guid] = nil end
        for _, s in ipairs(here.stops or {}) do if s.boss == u.entry and names(s, u.entry) then u.hostile = true end end
      elseif list and names(stop, u.entry) then
        u.hostile, u.roused = true, true
        local was = list[u.guid]
        if type(was) ~= "table" then was = {} list[u.guid] = was end
        if type(u.x) == "number" then was.x, was.y, was.z, was.entry = u.x, u.y, u.z, u.entry end
      end
    end
  end
end

-- Those seen and not seen dead: the nearest, to walk to. Each is walked to once; one still alive after that is left, and said.
function M.left(obs, stop, say)
  local list = book()
  if not list then return nil end
  local best, d2
  for _, w in pairs(list) do
    if type(w) == "table" and type(w.x) == "number" and names(stop, w.entry) and not w.visited then
      local d = (w.x - obs.x) ^ 2 + (w.y - obs.y) ^ 2 + (w.z - obs.z) ^ 2
      if d < 25 then w.visited = true
      elseif not d2 or d < d2 then best, d2 = w, d end
    end
  end
  if not best and not list.told then
    local n = 0
    for _, w in pairs(list) do if type(w) == "table" and names(stop, w.entry) then n = n + 1 end end
    list.told = true
    say(obs, string.format("%s: %s", stop.name or "those to be roused", n == 0 and "all of them dead that we saw" or n .. " not seen dead, going on"))
  end
  return best
end

return M
