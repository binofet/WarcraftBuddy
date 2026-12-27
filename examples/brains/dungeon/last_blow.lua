-- One who wakes others for as long as he lives (`last_blow` in the row of
-- instances.lua, each with its source): whom to strike first. The Alliance 36s, Uldaman, 2026-12-26 11:58:59 to 12:02:03, their
-- second try at Archaedas: he fell to 7,554 of 22,860. When two Vault Warders
-- (5,836 each) came we went to them, 6,524 of our damage. All five died.
--
-- How it is reckoned: we do the same damage whomever we strike. Helper first
-- costs the time it takes to kill, h, under the blows of all n; it saves its
-- own blows for the time he still takes, H. Each blow taken as heavy as the
-- next (what each deals is not known beforehand), it pays while h * n < H.
-- So the small ones first (an Earthen Custodian has 349), and him before the
-- great ones.
-- (That was reckoned as if all fell with him, as the guides say. One already
-- up does not: he fell 12:24:22 on the first try so played, after four
-- losses, and the Warder killed our tank 36 seconds later. What is saved for
-- certain is the next one, every ten seconds. One fight is not a measure:
-- count the next ones.)
local M = {}

-- `foes`: those awake and on our ground; `now`: whom we are on; `lords`: the
-- row's. Whom to strike and why, or nil where nothing here ends with another.
function M.first(foes, now, lords)
  if type(lords) ~= "table" then return nil end
  local lord
  for _, u in ipairs(foes) do
    if not u.dead and lords[u.entry or 0] then lord = u end
  end
  if not lord then return nil end
  local n = 0
  for _, u in ipairs(foes) do if not u.dead then n = n + 1 end end
  if n < 2 then return nil end
  local best
  for _, u in ipairs(foes) do
    if not u.dead and u.guid ~= lord.guid and type(u.health) == "number" and u.health * n < lord.health then
      if now and u.guid == now.guid then return u end
      if not best or u.health < best.health then best = u end
    end
  end
  if best then return best, "soon dead, and " .. (lord.name or "?") .. " will last longer" end
  return lord, "at its death no more are woken"
end

-- For one of us whose blow is a cast of seconds: him, not the small one the others
-- are on, which is dead before the cast is done. (The Horde 37s at Archaedas,
-- 2026-12-27 04:21:51 to 04:23:55, their mage's own list of presses: 17 Frostbolts of
-- 2.8 seconds at helpers, 4 hit, 7 had no target left at the end; he had 19% left, 4,340
-- health, when the tank died. One fight.) `target`: whom the leader named; nil: as named.
function M.for_casters(foes, target, lords, reach)
  if type(lords) ~= "table" or not target or lords[target.entry or 0] then return nil end
  for _, u in ipairs(foes) do
    if not u.dead and lords[u.entry or 0] and type(u.distance) == "number" and u.distance <= reach and
       type(u.health) == "number" and type(target.health) == "number" and target.health < u.health then return u end
  end
end

return M
