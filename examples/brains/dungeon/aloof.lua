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

-- The one to keep off, and how far, among those in the fight; or nil. Of
-- several the one whose reach we are deepest in, or nearest to. (Two Vault
-- Warders, Uldaman, 2026-12-26 19:31:33 to 19:32:57: ten yards round each.)
-- `from`: where each strikes from.
function M.whom(here, foes, obs, from)
  local rows = type(here) == "table" and here.keep_off
  if type(rows) ~= "table" then return nil end
  local who, most
  for _, u in ipairs(foes or {}) do
    if type(rows[u.entry]) == "number" and not u.dead and placed(u) then
      local deep = obs and from and rows[u.entry] - gap(obs, from(u)) or 0
      if not who or deep > most then who, most = u, deep end
    end
  end
  return who, who and rows[who.entry]
end

-- A figure of stone (aura 10255, "Stoned"), or one nobody can strike: it notices
-- nobody. Archaedas's hall is lined with them, each with one aura in our
-- recordings until it is woken; counted as living they left no free place.
local STONED = 10255
local function figure(u)
  local f = type(u.unit_flags) == "number" and u.unit_flags or 0
  for _, bit in ipairs({ 0x2, 0x100, 0x2000000 }) do if f % (bit * 2) >= bit then return true end end
  local worn = rawget(wb, "auras") and wb.auras(u.guid)
  for _, a in ipairs(type(worn) == "table" and worn or {}) do if a.spell == STONED then return true end end
  return false
end

local function spot(obs, from, lead, foes, reach, clear)
  local ours, list = {}, {}
  for _, u in ipairs(foes) do ours[u.guid] = true end
  local front = math.atan2(lead.y - from.y, lead.x - from.x)
  local z = obs.z or lead.z
  -- Those not in the fight and near enough to matter; the auras are asked once.
  local strangers = {}
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not u.is_player and not ours[u.guid] and (u.health or 0) > 1 and placed(u) and
       gap(u, from) < reach + GO + QUIET and not figure(u) then strangers[#strangers + 1] = u end
  end
  for i = 0, 15 do
    local a = i * math.pi / 8
    local p = { x = from.x + (reach + GO) * math.cos(a), y = from.y + (reach + GO) * math.sin(a), z = z }
    local off = math.abs((a - front + math.pi) % (2 * math.pi) - math.pi)
    p.cost = gap(obs, p) + (gap(from, lead) > 0.5 and off < math.pi / 4 and 10 or 0)   -- what he spews goes the tank's way
    if gap(p, lead) <= MOST and clear(p) then
      local free = true
      for _, u in ipairs(strangers) do      -- the tank stands no farther from it, unnoticed: so may we
        if gap(u, p) < QUIET and gap(u, p) < gap(u, lead) then free = false end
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
  local function held_by(u) return u.target == lead.guid and gap(u, lead) <= 12 end
  local function source(u) return held_by(u) and u or lead end   -- on his way: he will be where the tank is
  local u, reach = M.whom(here, foes, obs, placed(lead) and source or nil)
  local m = memory.aloof
  if type(m) ~= "table" or not u or m.guid ~= u.guid and m.entry ~= u.entry then m = { back = 0 } end
  if not u or not placed(lead) then memory.aloof = nil return nil end
  m.guid, m.entry = u.guid, u.entry
  memory.aloof = m
  if u.targeting_me or m.back >= TRIES then return nil end
  local held = held_by(u)
  local from = source(u)
  -- Out of every one's reach, not only this one's.
  local function clear(p)
    for _, o in ipairs(foes) do
      local r = here.keep_off[o.entry]
      if type(r) == "number" and not o.dead and placed(o) and gap(p, source(o)) < r + MORE then return false end
    end
    return true
  end
  local d = gap(obs, from)
  if d >= reach + MORE then
    m.out, m.spot = true, nil
    -- Nobody waits for him while the tank has another on it: that one is shot.
    local busy
    for _, o in ipairs(foes) do if o.guid ~= u.guid and not o.dead and o.target == lead.guid then busy = true end end
    if not held and not busy and (u.health or 0) > (u.max_health or 0) * 0.95 then return "wait" end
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
  if type(m.spot) ~= "table" or type(m.tick) ~= "number" or obs.tick < m.tick or obs.tick - m.tick > KEEP or not clear(m.spot) then
    m.spot, m.tick = spot(obs, from, lead, foes, reach, clear), obs.tick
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
