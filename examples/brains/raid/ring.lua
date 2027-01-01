-- At a boss who poisons one of us and all about that one (Princess Huhuran, Temple of Ahn'Qiraj; `apart` in
-- raid/data.lua): whoever heals or strikes from afar stands on a ring round him, each at its own angle, the healers on
-- the inner one. First try, 1 Jan 2027: nobody had moved from where the pull left us, her Noxious Poison did 252,000 to
-- us, more than her last rage, and it silences.
--
--   ring.spot(all, me, boss, apart)   the place of `me`: `all` is { { name =, healer = } }, in the same order for everybody
--   ring.go(obs, boss, apart, all, me)   where to walk now, or nil: there, or waiting. Keeps memory.apart_ring
--
-- A wall where the place should be: after a walk that did not get there the place is drawn in by a quarter.
local M = {}

-- Who stands on the rings, in the order of `members`: `people` as the roster gives them, with a capital letter where our
-- lists have none (second try, 1 Jan 2027: each found itself alone on the ring and all 25 stood on its first place).
function M.list(people, me, class, members, role, melee)
  local of, all = { [me] = class }, {}
  for _, m in ipairs(people) do if m.name then of[string.lower(m.name)] = m.class end end
  for _, name in ipairs(members) do
    local r, k = role[name], of[name]
    if k and (r == "healer" or r ~= "tank" and not melee[k] and k ~= 2) then all[#all + 1] = { name = name, healer = r == "healer" } end
  end
  return all
end

function M.spot(all, me, boss, apart, part)
  local healer
  for _, m in ipairs(all) do if m.name == me then healer = m.healer and true or false end end
  if healer == nil then return nil end
  local n, i = 0, 0
  for _, m in ipairs(all) do
    if (m.healer and true or false) == healer then n = n + 1 if m.name == me then i = n end end
  end
  local a = 2 * math.pi * (i - 1) / n
  local r = (healer and apart.healers or apart.others) * (part or 1)
  return { x = boss.x + r * math.cos(a), y = boss.y + r * math.sin(a), z = boss.z }
end

local function gap(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end

function M.go(obs, boss, apart, all, me)
  local r = memory.apart_ring
  if type(r) ~= "table" or r.guid ~= boss.guid or obs.tick < (r.seen or 0) or obs.tick - r.seen > 40 then
    r = { guid = boss.guid, part = 1 }
  end
  memory.apart_ring = r
  r.seen = obs.tick
  -- Dragged off by more than the healers have in hand (40 yards of reach, 20 of ring): a new ring.
  if not r.at or gap(r.at, boss) > 15 then
    r.at, r.part, r.since = { x = boss.x, y = boss.y }, 1, nil
    r.to = M.spot(all, me, boss, apart)
    if r.to then wb.log(string.format("RING about %s: my place is %.0f %.0f, %.0f yards from me", boss.name or "the boss", r.to.x, r.to.y, gap(r.to, obs))) end
  end
  if not r.to then return nil end
  -- Once there, a step or two for a spell is ours: back only when it has become five yards.
  if gap(r.to, obs) <= (r.there and 5 or 3) then r.since, r.there = nil, true return nil end
  r.there = nil
  r.since = r.since or obs.tick
  -- At seven yards a second the longest way there, 64 yards across both rings, is 37 looks.
  if obs.tick - r.since > 40 then
    if r.part <= 0.5 then return nil end
    r.part, r.since = r.part - 0.25, obs.tick
    r.to = M.spot(all, me, { x = r.at.x, y = r.at.y, z = boss.z }, apart, r.part)
  end
  return r.to
end
return M
