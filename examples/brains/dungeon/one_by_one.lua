-- Those that come one by one for ever. Something makes them, and the next comes
-- when the last is dead. To fall back before each, and back again to rest after
-- it, takes as long as the next needs to come, and the party never gains a yard.
-- (Ragdan's five, Maraudon, 29 December 2026: Spewed Larvae, one about every forty
-- seconds; three hours of them before Noxxion, 00:00 to 02:55, and again from
-- 05:33 to 08:20 and on. Gildan's five from 07:09; Toldan's, 30 of 44 fights.)
-- Known by our own fights in this run: the same kind twice running, each alone in
-- its fight, the second where the first was or beside it. From then on one of that
-- kind that is alone is met where it stands, if nobody else would notice us
-- there, no beat of its kind is waited out, and after it we go on without
-- falling back. Whoever needs mana or health is waited for as always.
local M = {}

local function of_run()
  local run = memory.run
  if type(run) ~= "table" then return nil end
  if type(run.one_by_one) ~= "table" or type(run.one_by_one.kinds) ~= "table" then run.one_by_one = { kinds = {} } end
  return run.one_by_one
end

-- As a fight begins: what came first, and where.
function M.began(foe, map)
  local t = of_run()
  if not t then return end
  t.now = foe and foe.entry and not foe.is_player and type(foe.x) == "number" and
          { entry = foe.entry, name = foe.name, map = map, x = math.floor(foe.x / 15), y = math.floor(foe.y / 15) } or nil   -- the squares of field.spot
end

-- As it ends, `most` at once in it. True when it was one of those that come one by one.
function M.over(most, say)
  local t = of_run()
  if not t then return false end
  local now, last = t.now, t.last
  t.now = nil
  t.last = most == 1 and now or nil
  if not t.last then return false end
  if not t.kinds[now.entry] and type(last) == "table" and last.entry == now.entry and last.map == now.map and
     math.abs(last.x - now.x) <= 1 and math.abs(last.y - now.y) <= 1 then
    t.kinds[now.entry] = true
    if say then say(string.format("%s come one by one: met where they stand from here on, and no falling back after each", tostring(now.name or now.entry))) end
  end
  return t.kinds[now.entry] == true
end

function M.is(unit)
  local t = of_run()
  return t ~= nil and unit ~= nil and t.kinds[unit.entry] == true
end

-- Where to fight this pull: where it stands, when it is one of them by itself and
-- nobody else would notice us there. Else nil: as any other pull.
function M.ground(obs, pack, others, near_by, to_spare)
  local u = pack[1]
  if #pack ~= 1 or near_by > 0 or not M.is(u) or to_spare(obs, others, u) <= 0 then return nil end
  return { x = u.x, y = u.y, z = u.z }
end

return M
