-- What a boss with a breath before him does to where we stand, once a second, for one try to answer.
--
--   breath.trace(obs, boss, his, healer)   every tick, our leader only: how far he is from whom he looks at,
--                                          who of us is how many degrees off his heading, and whether that
--                                          one has a healer in reach. `healer(name)`: is that one a healer
--   breath.toward(obs, u)                  where `u` looks, in radians
--   breath.off(obs, u, x, y)               degrees between where `u` looks and the point x y
--
-- It measures and decides nothing. Asked before the first try at Firemaw's corner (27 Dec): where he
-- stops, how wide Shadow Flame is, and how long the tank is without a healer.
local allies = include("allies")
local M = {}
local HEAL = 40        -- yards: the range of the priests', druids' and paladins' heals (Spell.dbc)
local AHEAD = 90       -- degrees: whoever is not behind his shoulder is named

-- Standing he looks at his target, and no packet says that he turned to it; walking, his facing is his way.
local function heading(obs, u)
  if not u.moving and u.target then
    local t = u.target == obs.guid and obs or allies.find(obs, u.target)
    if t and t.x and (t.x ~= u.x or t.y ~= u.y) then return math.atan2(t.y - u.y, t.x - u.x) end
  end
  return u.facing or 0
end

M.toward = heading
function M.allies(obs) return allies.list(obs, 100) end

function M.off(obs, u, x, y)
  local d = math.abs(math.deg(heading(obs, u) - math.atan2(y - u.y, x - u.x))) % 360
  return d > 180 and 360 - d or d
end

function M.trace(obs, boss, his, healer)
  if not boss or not his or not his.breath or not boss.x then return end
  local cast = boss.casting_spell == his.breath
  local w = memory.breath_trace
  if not w or w.guid ~= boss.guid or obs.tick < w.last or obs.tick - w.last > 80 then
    w = { guid = boss.guid, last = obs.tick, alone = 0 }
    memory.breath_trace = w
  end
  local drawn = cast and not w.cast      -- the tick it begins, besides the second
  w.cast, w.last = cast, obs.tick
  if obs.tick % 4 ~= 0 and not drawn then return end
  local at, near, reach, ahead = nil, nil, 0, {}
  local function one(name, guid, x, y, dead)
    if guid == boss.target then at = { name = name, guid = guid, x = x, y = y } end
    if dead then return end
    local a, d = M.off(obs, boss, x, y), math.sqrt((x - boss.x) ^ 2 + (y - boss.y) ^ 2)
    if a <= AHEAD then ahead[#ahead + 1] = { a = a, text = string.format("%s %.0f/%.0f", name, a, d) } end
  end
  one(wb.name, obs.guid, obs.x, obs.y, obs.dead)
  local all = allies.list(obs, 150)
  for _, m in ipairs(all) do if m.x then one(string.lower(m.name or "?"), m.guid, m.x, m.y, m.dead) end end
  if at then
    for _, m in ipairs(all) do
      if m.x and not m.dead and m.guid ~= at.guid and healer(m.name) then
        local d = math.sqrt((m.x - at.x) ^ 2 + (m.y - at.y) ^ 2)
        if d <= HEAL then reach = reach + 1 end
        if not near or d < near then near = d end
      end
    end
  end
  if obs.tick % 4 == 0 then w.alone = at and reach == 0 and w.alone + 1 or 0 end
  table.sort(ahead, function(a, b) return a.a < b.a end)
  local names = {}
  for i, a in ipairs(ahead) do names[i] = a.text end
  wb.log(string.format("AHEAD%s he at %.0f %.0f looks %.0f; at %s %.1f yards; healers in reach %d, nearest %.0f, none for %d s; off him/yards: %s",
    cast and " BREATH" or "", boss.x, boss.y, math.deg(heading(obs, boss)) % 360, at and at.name or "nobody",
    at and math.sqrt((at.x - boss.x) ^ 2 + (at.y - boss.y) ^ 2) or -1, reach, near or -1, w.alone, #names > 0 and table.concat(names, ", ") or "nobody"))
end

return M
