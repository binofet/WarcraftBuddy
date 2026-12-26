-- One whose death takes the others along (ends_with.lua, from the game's
-- data): which of them is struck first. The Alliance 36s, Uldaman,
-- 2026-12-26 11:58:59 to 12:02:03, their second try at Archaedas: he fell to
-- 7,554 of 22,860. When he called his two Vault Warders (5,836 each) at 40% we
-- went to them, 6,524 of our damage; at his death they are gone. All five died.
--
-- How it is reckoned: we do the same damage whomever we strike. Helper first
-- costs the time it takes to kill, h, under the blows of all n; it saves its
-- own blows for the time he still takes, H. Each blow taken as heavy as the
-- next (what each deals is not known beforehand), it pays while h * n < H.
-- So the small ones first (an Earthen Custodian has 349), and him before the
-- great ones.
local M = {}

-- `foes`: those awake and on our ground; `now`: whom we are on. Whom to
-- strike and why, or nil where nothing here ends with another.
function M.first(foes, now, data)
  data = data or include("ends_with")
  local lord
  for _, u in ipairs(foes) do
    if not u.dead and type(data[u.entry or 0]) == "table" then lord = u end
  end
  if not lord then return nil end
  local with, n, all = data[lord.entry], 0, true
  for _, u in ipairs(foes) do
    if not u.dead then
      n = n + 1
      if u.guid ~= lord.guid and not with[u.entry or 0] then all = false end
    end
  end
  -- Another among them that stays when he is dead: the usual order.
  if n < 2 or not all then return nil end
  local best
  for _, u in ipairs(foes) do
    if not u.dead and u.guid ~= lord.guid and type(u.health) == "number" and u.health * n < lord.health then
      if now and u.guid == now.guid then return u end
      if not best or u.health < best.health then best = u end
    end
  end
  if best then return best, "soon dead, and " .. (lord.name or "?") .. " will last longer" end
  return lord, "at its death the others are gone"
end

return M
