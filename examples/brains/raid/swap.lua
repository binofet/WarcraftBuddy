-- A drake whose mark on his tank heals him, and whose breath takes all before him.
--
--   swap.taunt(obs, boss, act)   every other tank, each tick: his tank marked, the next one takes him with a taunt
--   swap.side(obs, boss, act)    his tank: true where it stands well or no place is better, else the next step round him
--                                (act.round: how far from him the tank goes round; five yards without)
--
-- act: me, tanks, living(name) -> guid, aura(guid, name), known(name), press(obs, name, guid), tank(name) -> is it one
-- Shadow of Ebonroc (23340): eight seconds, and each blow at who has it heals him 25,000. One tank had him all along
-- and he was healed 1,437,500 in seven minutes, of 1,237,000 we did to him (30 Dec 21:57:44 to 22:04:26). The guides
-- take him over with a taunt at every mark; the public creature data gives him no guard against one.
local allies = include("allies")
local M = {}
local MARK = "Shadow of Ebonroc"
local TAUNT = { "Taunt", "Growl", "Hand of Reckoning" }

function M.taunt(obs, boss, act)
  if not boss.target or boss.target == obs.guid then memory.swap = nil return false end
  local his
  for _, name in ipairs(act.tanks) do if act.living(name) == boss.target then his = name end end
  if his and not act.aura(boss.target, MARK) then memory.swap = nil return false end
  local s = memory.swap
  if type(s) ~= "table" or s.at ~= boss.target or obs.tick < s.since then s = { at = boss.target, since = obs.tick } memory.swap = s end
  local free = {}
  for _, name in ipairs(act.tanks) do
    local guid = act.living(name)
    if guid and guid ~= boss.target and not act.aura(guid, MARK) then
      local u = guid == obs.guid and obs or allies.find(obs, guid)
      if u and u.x and (u.x - boss.x) ^ 2 + (u.y - boss.y) ^ 2 < 15 ^ 2 then free[#free + 1] = name end
    end
  end
  -- One a second, so that a taunt that misses or is not ready is followed by the next tank's.
  local n = #free > 0 and math.floor((obs.tick - s.since) / 4) or 0
  if free[n % math.max(#free, 1) + 1] ~= act.me or s.mine == n then return false end
  s.mine = n
  for _, name in ipairs(TAUNT) do
    if act.known(name) and act.press(obs, name, boss.guid) then
      wb.log(string.format("SWAP: %s, %s is %s", name, his or "one who is no tank", his and "marked" or "at his mercy"))
      return true
    end
  end
  return false
end

-- Who throws his tank about turns with it: thrown into the corner and walking back past him, it stood between him and
-- us, and one breath struck twenty (21:58:24), another seventeen (22:01:05). So it is not a place it keeps but a side.
local WIDE = 50      -- degrees to each side of his gaze: the farthest struck of those two breaths stood 51 and 41 off it
local function ahead(obs, boss, act, dir)
  local n = 0
  for _, m in ipairs(allies.list(obs, 80)) do
    if m.x and not m.dead and not act.tank(string.lower(m.name or "")) then
      local off = math.abs(math.deg(math.atan2(m.y - boss.y, m.x - boss.x) - dir)) % 360
      if off > 180 then off = 360 - off end
      if off < WIDE then n = n + 1 end
    end
  end
  return n
end
function M.side(obs, boss, act)
  local now = math.atan2(obs.y - boss.y, obs.x - boss.x)
  local cur = ahead(obs, boss, act, now)
  if cur == 0 then return true end
  -- Round him by small steps, and by no way on which more of us come before him than now: sent straight to a place five
  -- yards off for the sake of two, the tank was led about his other side while he drew his breath, and all 43 of us
  -- and our pets were struck by it (Flamegor, 30 Dec 22:16:53).
  local best, least, most, turn
  local round = act.round or 5
  for way = -1, 1, 2 do
    local first, worst = nil, 0
    for i = 1, 15 do
      local dir = now + way * i * math.pi / 8
      local x, y, z = boss.x + round * math.cos(dir), boss.y + round * math.sin(dir), obs.z
      if rawget(wb, "walkable") then
        local wx, wy, wz = wb.walkable(x, y, z, 4)
        if not wx or (wx - x) ^ 2 + (wy - y) ^ 2 >= 1.5 ^ 2 then break end      -- a wall: no way on round here
        x, y, z = wx, wy, wz
      end
      first = first or { x = x, y = y, z = z }
      local n = ahead(obs, boss, act, dir)
      worst = math.max(worst, n)
      if worst > cur then break end
      if n < cur and (not least or n < least or n == least and (worst < most or worst == most and i < turn)) then
        best, least, most, turn = first, n, worst, i
      end
    end
  end
  if not best then return true end      -- none better: it stays, no walk past him
  return best, cur, least
end

return M
