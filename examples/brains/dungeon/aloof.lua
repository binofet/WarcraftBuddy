-- A boss whose spell strikes all of us within so many yards of him (the row's
-- `keep_off`, by his entry): healer and shooters stand beyond it, the tank and
-- the melee bear it. (Broggok, the Blood Furnace: Poison Bolt, about 1,650 to
-- each within 30 yards, every six to eleven seconds. dg5h, 2026-12-26
-- 02:42:32 to 02:43:03: healer, hunter and tank dead in half a minute; dg5a,
-- 02:54:27: the tank at 30% when he fell.)
local M = {}

local MORE = 1        -- yards: his strike is measured to our middle (published source)
local GO = 2          -- where we go: this much beyond; our spells reach 3.7 beyond theirs (class.lua, girth_of)
local KEEP = 40       -- ticks a spot stands
local MOST = 38       -- yards from the tank: a heal reaches 40
local TRIES = 3       -- called back in so often by a short range: as before
local QUIET = 20      -- yards round the spot free of any not in the fight

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function placed(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" end

-- The one to keep off, and how far, among those in the fight; or nil.
function M.whom(here, foes)
  local rows = type(here) == "table" and here.keep_off
  if type(rows) ~= "table" then return nil end
  for _, u in ipairs(foes or {}) do
    if type(rows[u.entry]) == "number" and not u.dead and placed(u) then return u, rows[u.entry] end
  end
end

local function spot(obs, from, lead, foes, reach)
  local ours, list = {}, {}
  for _, u in ipairs(foes) do ours[u.guid] = true end
  local front = math.atan2(lead.y - from.y, lead.x - from.x)
  local z = obs.z or lead.z
  for i = 0, 15 do
    local a = i * math.pi / 8
    local p = { x = from.x + (reach + GO) * math.cos(a), y = from.y + (reach + GO) * math.sin(a), z = z }
    local off = math.abs((a - front + math.pi) % (2 * math.pi) - math.pi)
    p.cost = gap(obs, p) + (gap(from, lead) > 0.5 and off < math.pi / 4 and 10 or 0)   -- what he spews goes the tank's way
    if gap(p, lead) <= MOST then
      local free = true
      for _, u in ipairs(obs.units or {}) do
        if u.hostile and not u.dead and not u.is_player and not ours[u.guid] and (u.health or 0) > 1 and placed(u) and gap(u, p) < QUIET then free = false end
      end
      if free then list[#list + 1] = p end
    end
  end
  table.sort(list, function(a, b) return a.cost < b.cost end)
  for i = 1, math.min(8, #list) do
    local p = list[i]
    local way = wb.path and wb.path(p.x, p.y, p.z)
    if type(way) == "table" and not way.partial and type(way.length) == "number" and way.length <= gap(obs, p) * 1.5 + 6 and
       not (wb.sight and (wb.sight(p.x, p.y, p.z, lead.x, lead.y, lead.z or z) == false or wb.sight(p.x, p.y, p.z, from.x, from.y, from.z or z) == false)) then
      return p
    end
  end
end

-- "go" while on the way out, "wait" out there with the tank not yet on him,
-- "out" when well placed, nil when it is not for us or there is no such spot.
function M.step(obs, here, foes, lead, go, say)
  local u, reach = M.whom(here, foes)
  local m = memory.aloof
  if type(m) ~= "table" or not u or m.guid ~= u.guid then m = { guid = u and u.guid, back = 0 } end
  if not u or not placed(lead) then memory.aloof = nil return nil end
  memory.aloof = m
  if u.targeting_me or m.back >= TRIES then return nil end
  local held = u.target == lead.guid and gap(u, lead) <= 12
  local from = held and u or lead      -- on his way: he will be where the tank is
  local d = gap(obs, from)
  if d >= reach + MORE then
    m.out, m.spot = true, nil
    if not held and (u.health or 0) > (u.max_health or 0) * 0.95 then return "wait" end
    return "out"
  end
  if m.out then      -- we had been out: he moved, or our own range drew us in
    m.out = nil
    if held and type(m.at) == "table" and gap(m.at, u) < 3 then
      m.back = m.back + 1
      if m.back >= TRIES then say(obs, string.format("%s: from beyond %.0f yards we cannot reach; nearer again", u.name or u.entry, reach)) return nil end
    end
  end
  m.at = { x = from.x, y = from.y }
  if type(m.spot) ~= "table" or type(m.tick) ~= "number" or obs.tick < m.tick or obs.tick - m.tick > KEEP or gap(m.spot, from) < reach + MORE then
    m.spot, m.tick = spot(obs, from, lead, foes, reach), obs.tick
    if m.spot and not m.said then
      m.said = true
      say(obs, string.format("%s strikes all within %.0f yards of him: out to %.0f %.0f, %.0f yards off", u.name or u.entry, reach, m.spot.x, m.spot.y, gap(m.spot, from)))
    elseif not m.spot and not m.none then
      m.none = true
      say(obs, string.format("%s strikes all within %.0f yards of him: no place beyond it", u.name or u.entry, reach))
    end
  end
  if not m.spot then return nil end
  if not obs.moving or obs.tick % 4 == 0 then go(obs, m.spot, "out of his reach") end
  return "go"
end

return M
