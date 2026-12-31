-- No walk over a mine that lies armed. party.lua's off_planted steps off one
-- already within ten yards; nothing kept us from walking back onto it. (dg4a,
-- Gnomeregan, 2026-12-25 23:42:50 to 23:43:34: the Dark Iron Agents' mines
-- were stepped off, the party fell back round a corner, and twenty seconds
-- later ran in again after an Agent; four mines, 405 to 497 each on all
-- within ten yards, and healer, mage and tank were dead.)
-- A mine is what the row calls no foe (`not_foes`), or a trap among the
-- objects that is no hunter's. It bursts with one of us within six yards and
-- lies a minute: a walk whose straight way comes within eight is not begun
-- until it is gone, and after seventy-five seconds one is taken for a part of
-- the place. Where it was is kept while it is out of sight.
local M = { free = false }      -- free: the step off one, never held

-- A cloud on the ground (field.clouds) is minded the same way, from the
-- moment it is laid. (Broggok's, 2026-12-26 01:35.)

-- A bomb thrown (an object) bursts after five seconds, and its object stays
-- in the lists after that: eight seconds. A mine laid is not armed for ten:
-- until six there is time to be over it. The first evening of this rule cost
-- two parties their tank's place in a fight (2026-12-26 00:04 to 00:05: dg5a's
-- held from the summoner on its healer by a bomb eighteen seconds old; dg4a's
-- held while falling back, "stuck 23 yards from the anchor"). So the way
-- round is tried first, and a tank in a fight is never made to stand.
local NEAR, LIES, LOST = 8, 75, 3
local BOMB, ARMS = 8, 6

local function store()
  if type(memory.mines) ~= "table" then memory.mines = {} end
  return memory.mines
end

-- What a boss lays on the ground, from his own cast (the row's `clouds`: by the
-- spell, { name }): it lies where he stood, for as long as the spell's own data
-- say (Broggok's: 60 seconds; the longest seen by us 33, then he was dead). The list of units holds the
-- nearest 24, and with more about us the dead of the fight come before what
-- nobody can select: a cloud is then in no list. (dg5h, the Blood Furnace,
-- 2026-12-26 03:48:47 to 03:49:16: fourteen orcs dead about the tank, thirty
-- units near, and he stood in two of Broggok's clouds to his death, 1,100 a
-- second at the end; the four farther off saw them.)
-- And any other, known by the spell's own data: it leaves an area on the ground (effect 27) that takes
-- health from who stands in it, and is cast without a range, so it lies where its caster stands or fell.
-- What it takes from one who stands in it to its end, else nil. (Scholomance, 28 Dec 2026, 01:32:29 to
-- 01:33:08, from the healer's recording: a Diseased Ghoul leaves a Cloud of Disease as it dies, 350 a second
-- within five yards for twenty seconds. Two lay about the place where Hoxdan's five went to rest; all
-- stood in them, the healer spent all its mana against it, and two died with nobody fighting them.)
local GROUND, HURTS = 27, { [3] = true, [53] = true }   -- damage by and by, a leech
local ground = {}   -- by spell: false, or { takes }
local function ground_of(spell)
  if ground[spell] == nil then
    ground[spell] = false
    local ok, f = pcall(wb.spell, spell)
    if ok and type(f) == "table" and f.range == 0 and type(f.duration) == "number" and f.duration > 0 and type(f.effects) == "table" and type(f.auras) == "table" then
      for i = 1, 3 do
        if f.effects[i] == GROUND and HURTS[f.auras[i] or 0] and type(f.points) == "table" and type(f.points[i]) == "number" and f.points[i] > 0 then
          local every = type(f.periods) == "table" and type(f.periods[i]) == "number" and f.periods[i] > 0 and f.periods[i] or 1
          ground[spell] = { takes = f.points[i] * f.duration / every, name = f.name }
        end
      end
    end
  end
  return ground[spell]
end

local function lay(obs, here)
  local rows = here and type(here.clouds) == "table" and obs.map == here.map and here.clouds
  local list = type(memory.laid) == "table" and memory.laid or {}
  for i = #list, 1, -1 do
    local c = list[i]
    if type(c) ~= "table" or type(c.x) ~= "number" or type(c.y) ~= "number" or type(c.at) ~= "number" or type(c.till) ~= "number" or
       not rows and not c.takes or c.map and c.map ~= obs.map or obs.time < c.at or obs.time >= c.till then table.remove(list, i) end
  end
  if rows and rawget(wb, "casts") then
    for _, u in ipairs(obs.units or {}) do
      if u.hostile and not u.dead and not u.is_player and type(u.x) == "number" and type(u.y) == "number" then
        for _, c in ipairs(wb.casts(u.guid, 2) or {}) do
          local row = c.went and rows[c.spell]
          local f = type(row) == "table" and wb.spell and wb.spell(c.spell)
          local lasts = type(f) == "table" and f.duration or 0
          if lasts > 0 then
            local at, known = obs.time - (c.ago or 0), false
            for _, k in ipairs(list) do if k.by == u.guid and k.spell == c.spell and math.abs(k.at - at) < 3 then known = true end end
            if not known then
              list[#list + 1] = { guid = string.format("laid:%s:%.0f", u.guid, at), by = u.guid, spell = c.spell, name = row.name, x = u.x, y = u.y, z = u.z,
                                  at = at, till = at + lasts }
            end
          end
        end
      end
    end
  end
  if rawget(wb, "casts") and rawget(wb, "spell") then
    for _, u in ipairs(obs.units or {}) do
      if not u.is_player and not u.in_party and (u.hostile or u.dead) and type(u.x) == "number" and type(u.y) == "number" then
        for _, c in ipairs(wb.casts(u.guid, 2) or {}) do
          local g = c.went and type(c.spell) == "number" and not (rows and rows[c.spell]) and ground_of(c.spell)
          if g then
            local at, known = obs.time - (c.ago or 0), false
            for _, k in ipairs(list) do if k.by == u.guid and k.spell == c.spell and math.abs(k.at - at) < 3 then known = true end end
            if not known then
              list[#list + 1] = { guid = string.format("laid:%s:%.0f", u.guid, at), by = u.guid, spell = c.spell, name = (u.name or "?") .. "'s " .. (g.name or c.spell),
                                  x = u.x, y = u.y, z = u.z, map = obs.map, takes = g.takes, at = at, till = at + wb.spell(c.spell).duration }
            end
          end
        end
      end
    end
  end
  memory.laid = #list > 0 and list or nil
end

-- Those laid that no cloud in the list of units stands for, with how far off.
function M.laid(obs, clouds)
  local out = {}
  for _, c in ipairs(type(memory.laid) == "table" and memory.laid or {}) do
    if type(c) == "table" and type(c.x) == "number" and type(c.y) == "number" then
      -- In a fight only what would take all the health we have left (field.clouds); out of one there is no reason to stand in any.
      local seen = type(c.takes) == "number" and obs.in_combat and #(include("field").engaged(obs, include("field").ours(obs))) > 0 and c.takes < (obs.health or 0)
      for _, u in ipairs(clouds or {}) do if (u.x - c.x) ^ 2 + (u.y - c.y) ^ 2 < 25 then seen = true end end
      if not seen then
        out[#out + 1] = { guid = c.guid, name = c.name, x = c.x, y = c.y, z = c.z, distance = math.sqrt((obs.x - c.x) ^ 2 + (obs.y - c.y) ^ 2) }
      end
    end
  end
  return out
end

local function put(obs, u, bomb, cloud)
  local s = store()
  local m = s[u.guid]
  if type(m) ~= "table" or type(m.first) ~= "number" or obs.time < m.first then m = { first = obs.time } s[u.guid] = m end
  m.x, m.y, m.seen, m.map, m.name, m.bomb = u.x, u.y, obs.time, obs.map, u.name, bomb
  m.cloud = cloud
end

-- An object of the place whose row says that it reaches nobody (`planted`, 0). The Spire's rookery lies full of
-- eggs, traps by their type: each was a bomb just thrown for eight seconds, and one a moment out of sight was
-- new again. Vendan's five walked to and fro among them for five minutes, "not reached in 25 s" (27 Dec 22:23 to 22:28).
function M.harmless(here, g)
  return here and type(here.planted) == "table" and here.planted[g.entry or 0] == 0
end

function M.note(obs, here)
  local s, nf = store(), here and type(here.not_foes) == "table" and here.not_foes or {}
  local function mark(u, bomb, cloud) put(obs, u, bomb, cloud) end
  for _, u in ipairs(obs.units or {}) do
    if nf[u.entry] and u.hostile and not u.dead and type(u.x) == "number" then mark(u) end
  end
  lay(obs, here)
  local clouds = include("field").clouds(obs)
  for _, u in ipairs(clouds) do mark(u, nil, true) end
  for _, u in ipairs(M.laid(obs, clouds)) do mark(u, nil, true) end
  for _, g in ipairs(obs.objects or {}) do
    if g.type == 6 and type(g.x) == "number" and not string.find(g.name or "", "Trap", 1, true) and not M.harmless(here, g) then mark(g, true) end
  end
  for guid, m in pairs(s) do
    local gone = type(m) ~= "table" or type(m.x) ~= "number" or type(m.seen) ~= "number" or m.map ~= obs.map or obs.time < m.seen
    -- One of a place's own is known by its age while it is in sight; one gone
    -- from close by has burst.
    if gone or obs.time - m.seen > LIES or
       (obs.time - m.seen > LOST and (m.x - obs.x) ^ 2 + (m.y - obs.y) ^ 2 < 900) then s[guid] = nil end
  end
  M.at = { x = obs.x, y = obs.y, z = obs.z, time = obs.time, moving = obs.moving }
end

-- A mine of the row's has very little health (published data: a fifth of a
-- common creature's, 160 at level 27; four chance hits took one to 28%) and
-- arms in ten seconds. So those of us who shoot kill it, from the moment it
-- lies there, and for the first five seconds nobody steps off it. (dg4a,
-- Gnomeregan, 2026-12-26 01:47 to 01:48 and 02:06 to 02:07: an Agent lays one
-- every fifteen seconds, all five stepped away each time, nobody struck the
-- Agents, and after a minute four mines at 450 each lay about us.)
local YOUNG = 5
local SHOOTS = { [3] = true, [8] = true, [9] = true }

local function row_mine(here, u)
  return here and type(here.not_foes) == "table" and here.not_foes[u.entry] and u.hostile and not u.dead and (u.health or 0) > 0 and type(u.distance) == "number"
end

-- One just laid that one of us is about to shoot: no step off it yet.
-- `planted`: seen to come into being beside us, so its age is known.
function M.leave(obs, here, u, planted)
  if not planted or not row_mine(here, u) then return false end
  local m = store()[u.guid]
  if type(m) ~= "table" or type(m.first) ~= "number" or obs.time - m.first >= YOUNG then return false end
  if SHOOTS[obs.class] then return true end
  for _, p in ipairs(obs.party or {}) do
    local seen = p.unit and obs.units[p.unit]
    if not p.dead and p.in_view ~= false and seen and SHOOTS[seen.class or 0] then return true end
  end
  return false
end

-- One of us who shoots, and it within reach.
function M.shoots(obs, u)
  return SHOOTS[obs.class] == true and type(u.distance) == "number" and u.distance <= 28
end

-- Which one a shooter shoots now: the nearest it may reach from where it stands.
function M.shoot(obs, here)
  if not SHOOTS[obs.class] then return nil end
  local best
  for _, u in ipairs(obs.units or {}) do
    if row_mine(here, u) and M.shoots(obs, u) and (obs.class ~= 3 or u.distance >= 6) and (not best or u.distance < best.distance) and
       not (rawget(wb, "sight") and wb.sight(u.guid) == false) then best = u end
  end
  if best and memory.mine_shot ~= best.guid then
    memory.mine_shot = best.guid
    wb.log(string.format("DG %.1f shooting %s, %.0f yards off, before it bursts", obs.time, best.name or "a mine", best.distance))
  end
  return best
end

-- Seconds until one is nothing to mind any more; nil when it is not to be minded now.
local function minds(m, now)
  local age = now - m.first
  if m.bomb then return age < BOMB and BOMB - age or nil end
  if m.cloud then return age < LIES and LIES - age or nil end   -- it hurts from the first second
  return age >= ARMS and age < LIES and LIES - age or nil
end

-- One the fight left lying (party.lua, planted_near): no walk over it from now
-- on. False once it is taken for a part of the place.
-- `since`: when we first saw it. The note here goes when it is out of sight, and one we came back to was new again
-- for another seventy-five seconds. (Zul'Farrak, Gerdan's five, 31 Dec 2026, 14:19:30 to 14:20:45: Weegli's Armed
-- Barrel, by the End Door since 14:14:31. The only way out goes past it; all five stepped off it and walked back to it in turn.)
function M.mind(obs, u, since)
  put(obs, u, nil, true)
  local m = store()[u.guid]
  if type(since) == "number" and since < m.first then m.first = since end
  return minds(m, obs.time) ~= nil
end

-- The mine a straight walk from where we are to x, y would come upon, or nil.
-- One we stand by already holds no step that takes us no nearer to it.
function M.over(x, y, from)
  local a = M.at and { x = (from or M.at).x, y = (from or M.at).y, time = M.at.time }
  if M.free or not a or type(x) ~= "number" or type(y) ~= "number" or type(memory.mines) ~= "table" then return nil end
  local dx, dy = x - a.x, y - a.y
  local len = dx * dx + dy * dy
  for _, m in pairs(memory.mines) do
    if minds(m, a.time) then
      local t = len > 0 and math.max(0, math.min(1, ((m.x - a.x) * dx + (m.y - a.y) * dy) / len)) or 0
      local d = math.sqrt((a.x + t * dx - m.x) ^ 2 + (a.y + t * dy - m.y) ^ 2)
      if d < NEAR and d < math.sqrt((a.x - m.x) ^ 2 + (a.y - m.y) ^ 2) - 0.5 then return m end
    end
  end
  return nil
end

-- A step beside the mine, ten yards from it, from which the rest of the way is
-- free; the side nearer to where we go first.
local function round(m, x, y, walk)
  local a = M.at
  local dx, dy = x - a.x, y - a.y
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1 or type(a.z) ~= "number" then return false end
  local best = {}
  for _, side in ipairs({ 1, -1 }) do
    local p = { x = m.x - dy / len * 10 * side, y = m.y + dx / len * 10 * side }
    p.d = math.sqrt((p.x - a.x) ^ 2 + (p.y - a.y) ^ 2) + math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
    if p.d < len + 20 and not M.over(p.x, p.y) and not M.over(x, y, p) then best[#best + 1] = p end
  end
  table.sort(best, function(p, q) return p.d < q.d end)
  for _, p in ipairs(best) do if walk(p.x, p.y, a.z) then return true end end
  return false
end

-- True when the walk is not to be begun as asked: by the way round, or else we
-- stand, said once a mine. `walk`: the bare walk. `must`: a tank in a fight.
function M.hold(x, y, walk, must)
  local m = M.over(x, y)
  if not m then return false end
  if walk then
    -- One step round at a time: asked again each tick, it would start anew.
    local r = memory.round_mine
    if type(r) == "table" and r.x == x and r.y == y and type(r.at) == "number" and M.at.moving and M.at.time >= r.at and M.at.time - r.at < 2 then return true end
    if round(m, x, y, walk) then memory.round_mine = { x = x, y = y, at = M.at.time } return true end
  end
  if must then return false end
  if not m.said then
    m.said = true
    wb.log(string.format("DG %.1f %s lies in the way at %.0f %.0f: not over it, %.0f s at most", M.at.time, m.name or "a mine", m.x, m.y, minds(m, M.at.time) or 0))
  end
  if M.at.moving and wb.stop then wb.stop() end
  memory.waited = memory.last_tick
  return true
end

return M
