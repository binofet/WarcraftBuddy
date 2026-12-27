-- Who came with a boss though nobody pulled them: remembered from the fight we
-- lost to him, and killed first on the next try, where they stood. No row and
-- no number of yards names them. (Pandemonius, the Mana-Tombs, 2026-12-26:
-- three wipes of one five, 22:31, 22:36 and 22:41, the same Sorcerer and the
-- same Scavenger with him each time, from 26 to 34 and from 46 to 51 yards
-- off, each roaming a few yards about its own place.)
-- All of it lies in memory.run.came, for this run: `idle` where each was last
-- seen out of a fight; `now` the fight with a boss; `owed` by the boss's guid.
local field = include("field")
local M = {}

local THERE = 10   -- yards from the place: they roam about it by 8 (that recording)

local function book()
  local run = memory.run
  if type(run) ~= "table" then return nil end
  local b = run.came
  if type(b) ~= "table" or type(b.idle) ~= "table" or type(b.owed) ~= "table" then b = { idle = {}, owed = {} } run.came = b end
  return b
end
local function any(t) return next(t) ~= nil end

-- Every look of the leader's out of a fight: where they stand, and who of those owed is dead.
function M.seen(obs)
  local b = book()
  if not b then return end
  b.now = nil   -- up and out of a fight: it was no wipe, or that is told already
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.is_player and u.guid then
      if u.dead or (u.health or 0) <= 0 then
        for _, o in pairs(b.owed) do o.with[u.guid] = nil end
      elseif type(u.x) == "number" and not field.in_fight(u) then
        b.idle[u.guid] = { x = u.x, y = u.y, z = u.z, name = u.name or tostring(u.entry) }
      end
    end
  end
end

-- In a fight: a boss of the row in it, and who is in it with him.
function M.fight(obs, foes, stops, say)
  local b = book()
  if not b then return end
  local n = b.now
  if type(n) ~= "table" then
    for _, u in ipairs(foes) do
      for _, s in ipairs(stops) do if s.boss and s.boss == u.entry and not u.dead then n = { guid = u.guid, entry = u.entry, name = u.name or s.name, with = {} } end end
    end
    if not n then return end
    b.now = n
    -- We went for one of those owed, and he came all the same: they are one pull.
    local o = b.owed[n.guid]
    if o and type(memory.pulling) == "string" and o.with[memory.pulling] then
      o.with, o.tied = {}, true
      say(obs, string.format("%s comes with those we would kill first: one pull, whatever we do", n.name))
    end
  end
  local at = b.idle[n.guid]
  for _, u in ipairs(foes) do
    local was = b.idle[u.guid]
    -- Within assist reach of him it is his own guard: it comes whatever we do.
    -- One never seen before the fight was called up in it.
    if u.guid ~= n.guid and was and at and u.guid ~= memory.pulling and field.gap(was, at) > field.ASSIST then n.with[u.guid] = was end
  end
end

-- All five down.
function M.wiped(obs, say)
  local b = book()
  local n = b and b.now
  if type(n) ~= "table" then return end
  b.now = nil
  local o = b.owed[n.guid]
  if o and o.tied or not any(n.with) then return end
  if not o then o = { name = n.name, entry = n.entry, with = {} } b.owed[n.guid] = o end
  local names = {}
  for g, w in pairs(n.with) do
    o.with[g] = w
    names[#names + 1] = string.format("%s at %.0f %.0f", w.name, w.x, w.y)
  end
  table.sort(names)
  say(obs, string.format("came with %s unpulled: %s: those first, next time", n.name, table.concat(names, ", ")))
end

-- Not him yet.
function M.holds(unit)
  local b = book()
  local o = b and b.owed[unit.guid]
  return o ~= nil and any(o.with)
end

-- Nobody to pull from here and he is our next stop: to the nearest of them.
-- The place to go to, "wait" while the way is planned, or nil.
function M.next(obs, boss, say)
  local b = book()
  for _, o in pairs(b and b.owed or {}) do
    if o.entry == boss then
      while any(o.with) do
        local best, far
        for g, w in pairs(o.with) do
          local d = field.gap(obs, w)
          if not far or d < far then best, far = g, d end
        end
        local w = o.with[best]
        local way, why
        if far > THERE then
          way, why = wb.path(w.x, w.y, w.z)
          if way == nil and why == "planning" then return "wait" end
          if type(way) == "table" and not way.partial then return w end
        end
        o.with[best] = nil
        say(obs, string.format("%s, who came with %s: %s; without it", w.name, o.name, far > THERE and "no way to its place" or "not to be had at its place"))
      end
    end
  end
end

return M
