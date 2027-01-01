-- A planted thing that mends the enemy (the instance's row, `mends`, by its
-- entry): those of us who shoot kill it before anything else, and nobody
-- steps off it. (The Slave Pens, dg5h, 2026-12-26 04:51-04:53: Mennu's
-- Healing Ward, five health, gave him 17,498 of his 75,174 back in seven
-- beats; each of us walked away from it as from a mine, and the healer was
-- dry with a third of him left.)
-- A row may say another reason than mending ("burns us"): anything planted that falls to one shot and is better shot than
-- walked away from. (Zul'Farrak, six logs of 28 and 29 Dec 2026: 2,297 steps off Lava Spout Totems, and 487 times the
-- tank's place moved for one. Bardan, 29 Dec, 10:11:00: eighteen yards from where the fight was planned, toward the next
-- pack, which joined thirteen seconds later, and Velratha after it; a wipe.)
local M = {}
M.REACH = 30   -- yards

function M.is(here, u)
  return type(here) == "table" and type(here.mends) == "table" and type(u) == "table" and here.mends[u.entry or 0] and true or false
end

-- What we say of it.
function M.why(here, u)
  local w = here.mends[u.entry]
  return type(w) == "string" and w or "mends them"
end

-- The trolls' healing wards, in any dungeon: each only heals its own side, so nobody steps off one. Too much health to be
-- shot first. (By the client's Spell.dbc: what the spells named Healing Ward, 4971, 5605, 6274 and 11899, call. In the
-- same six logs 1,602 steps off them.)
M.WARDS = { [2992] = true, [3560] = true, [3844] = true, [8179] = true }

-- The nearest one standing in reach and in sight, or nil.
function M.first(obs, here)
  if type(here) ~= "table" or type(here.mends) ~= "table" then return nil end
  local best
  for _, u in ipairs(obs.units or {}) do
    if M.is(here, u) and u.hostile and not u.dead and (u.health or 0) > 0 and type(u.distance) == "number" and u.distance <= M.REACH and
       (not best or u.distance < best.distance) and not (rawget(wb, "sight") and wb.sight(u.guid) == false) then best = u end
  end
  return best
end

-- What roots one of ours, planted beside them: a totem of the enemy's within the
-- reach of the very root one of us bears. The nearest to us, or nil; and who is
-- held. (Mennu's Tainted Earthgrab Totem, the Slave Pens, 2026-12-26 12:43:15 to
-- 12:45:00, recording dg5a-slave-pk4: five health, up for as much as 28 seconds, the
-- root eight seconds long and laid anew all the while; the tank held 104 seconds,
-- no blow at any of the four. His Nova Totem beside it, five health too, bursts
-- after five and a half seconds for some 1,900 on the tank: as good a first shot.)
local ROOT, TOTEM = 26, 11   -- an aura that holds in place; the kind of creature (the game's own data)
local function root_reach(guid)
  local ok, list = pcall(wb.auras, guid)
  local reach
  for _, a in ipairs(ok and type(list) == "table" and list or {}) do
    local s = type(a) == "table" and type(a.spell) == "number" and wb.spell(a.spell)
    if type(s) == "table" and type(s.radius) == "number" and s.radius > 0 then
      for _, kind in ipairs(type(s.auras) == "table" and s.auras or {}) do
        if kind == ROOT then reach = math.max(reach or 0, s.radius) end
      end
    end
  end
  return reach
end

function M.holds(obs, here)
  local totems = {}
  local harmless = type(here) == "table" and type(here.planted) == "table" and here.planted or {}
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not u.is_player and (u.health or 0) > 0 and u.entry and harmless[u.entry] ~= 0 and type(u.x) == "number" and
       type(u.distance) == "number" and u.distance <= M.REACH then
      local fact = rawget(wb, "creature") and wb.creature(u.entry)
      if type(fact) == "table" and fact.type == TOTEM then totems[#totems + 1] = u end
    end
  end
  if #totems == 0 then return nil end
  table.sort(totems, function(a, b) return a.distance < b.distance end)
  local ours = { { guid = obs.guid, x = obs.x, y = obs.y, name = "us" } }
  for _, m in ipairs(obs.party or {}) do
    if m.guid and type(m.x) == "number" and type(m.y) == "number" and not m.dead and m.in_view ~= false then ours[#ours + 1] = m end
  end
  for _, m in ipairs(ours) do
    local reach = m.guid and root_reach(m.guid)
    for _, u in ipairs(reach and totems or {}) do
      if (m.x - u.x) ^ 2 + (m.y - u.y) ^ 2 <= reach ^ 2 and not (rawget(wb, "sight") and wb.sight(u.guid) == false) then return u, m.name end
    end
  end
end

return M
