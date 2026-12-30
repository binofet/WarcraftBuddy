-- Cloth and hides for an artisan with no herbs or ore to pick: creatures far
-- below us are killed for what they carry or wear. Only grey ones, which give
-- no experience at all, so a companion does not outgrow its party.
--
--   local hunt = include("artisan_hunt")
--   hunt.step(obs, s, go)   -- true while it hunts; `s` is artisan.lua's store, go(obs, place, within) walks
--   hunt.step(obs, s, go, { want = { item, ... }, open = function(obs, place) })   -- only what leads to those, only there
--   hunt.grey(level)        -- the highest level that gives no experience at `level`
--
-- A tailor goes for humanoids, a skinner with a knife for beasts. Where they
-- stand is reference data: humanoids by the cloth they drop, beasts by their
-- meat (what has meat has a hide).
local M = {}

local combat = include("combat")
local work = include("artisan_work")
local gather = include("world/gather")

local TICKS = 4
local BEAST, HUMANOID = 1, 7
local TAILORING, SKINNING = 197, 393
local CLOTH = { 2589, 2592, 4306, 4338 }                    -- Linen, Wool, Silk, Mageweave
local HIDES = { 2934, 2318, 2319, 4234, 4304 }              -- Ruined Scraps, Light, Medium, Heavy, Thick Leather
local MEAT = { 2672, 769, 3173, 729, 723 }                  -- Stringy Wolf, Boar, Bear, Vulture, Goretusk Liver
local ROAM = 3000                                           -- yards from where free time began
local AGAIN = 600 * TICKS                                   -- a place found empty rests ten minutes
local SEEN = 60                                             -- yards
local TAPPED, OURS = 4, 8                                   -- dynamic flags: somebody's, and that somebody is us
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

function M.grey(level)
  if level < 6 then return 0 end
  if level < 40 then return level - 5 - math.floor(level / 10) end
  if level < 60 then return level - 1 - math.floor(level / 5) end
  return level - 9
end

local function flag(n, bit) return math.floor((n or 0) / bit) % 2 == 1 end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function held(counts, list)
  local n = 0
  for _, item in ipairs(list) do n = n + (counts[item] or 0) end
  return n
end

-- However much we hold: what is over a hundred of a kind is sold (artisan_work.lua), and nobody stands idle.
-- What we hunt: { [creature type] = the highest level worth killing }, and the items that lead there.
local function game(obs, want)
  local kinds, leads = {}, {}
  local top = M.grey(obs.level)
  local function wanted(list)
    if not want then return list end
    local out = {}
    for _, item in ipairs(list) do for _, w in ipairs(want) do if w == item then out[#out + 1] = item end end end
    return out
  end
  local cloth = wanted(CLOTH)
  if work.skill(TAILORING) and #cloth > 0 then
    kinds[HUMANOID] = top
    for _, item in ipairs(cloth) do leads[#leads + 1] = item end
  end
  local skin = work.skill(SKINNING)
  if skin and #wanted(HIDES) > 0 and work.has_knife(obs) then
    -- To level 20 a hide asks ten points a level past ten, above it five a level.
    kinds[BEAST] = math.min(top, skin < 100 and 10 + math.floor(skin / 10) or math.floor(skin / 5))
    for _, item in ipairs(MEAT) do leads[#leads + 1] = item end
  end
  return next(kinds) and kinds or nil, leads
end

-- One in sight we may kill: grey, not somebody's, nobody else near it.
local function prey(obs, h, kinds)
  local best
  for _, u in ipairs(obs.units or {}) do
    local tried = h.tried[u.guid]
    if not u.is_player and not u.dead and u.distance <= SEEN and math.abs(u.z - obs.z) < 15 and (u.npc_flags or 0) == 0 and
       not (tried and obs.tick < tried) and (not flag(u.dynamic_flags, TAPPED) or flag(u.dynamic_flags, OURS)) and
       not (best and best.distance <= u.distance) then
      local c = wb.creature(u.entry)
      local top = c and c.rank == 0 and kinds[c.type]
      -- A humanoid must be an enemy: farmers and guards are not. A beast only no friend's.
      local fair = top and u.level <= top and u.level > 1 and (u.hostile or c.type == BEAST and not (wb.friendly and wb.friendly(u.faction)))
      if fair then
        for _, o in ipairs(obs.units) do
          if o.is_player and o.guid ~= obs.guid and not o.in_party and not o.dead and apart(o, u) < 30 then fair = false break end
        end
      end
      if fair then best = u end
    end
  end
  return best
end

local function key_of(map, p) return string.format("%d:%d:%d", map, math.floor(p.x), math.floor(p.y)) end

-- The nearest place where such a creature stands, all about it grey too.
local function ground(obs, s, h, leads, open)
  local best, least = nil, math.huge
  local side, seen = ALLIANCE[obs.race] and "alliance" or "horde", {}
  for _, item in ipairs(leads) do
    for _, src in ipairs(wb.item_sources and wb.item_sources(item) or {}) do
      if src.kind == "creature" and not seen[src.entry] then
        seen[src.entry] = true
        for _, p in ipairs(wb.spawns(src.entry, 24) or {}) do
          local d = apart(obs, p)
          local rests = h.empty[key_of(obs.map, p)]
          if d < least and not (rests and obs.tick < rests) and (not s.origin or apart(s.origin, p) <= ROAM) then
            local _, highest = nil, nil
            if wb.ground_levels then _, highest = wb.ground_levels(obs.map, p.x, p.y, side) end
            if (not highest or highest <= M.grey(obs.level)) and (not open or open(obs, { map = obs.map, x = p.x, y = p.y, z = p.z })) then best, least = { x = p.x, y = p.y, z = p.z, map = obs.map, entry = src.entry }, d end
          end
        end
      end
    end
  end
  return best
end

local function empty(obs, h, place, leads)
  h.empty[key_of(place.map, place)] = obs.tick + AGAIN
  for _, item in ipairs(leads) do
    for _, src in ipairs(wb.item_sources(item) or {}) do
      if src.kind == "creature" then
        for _, p in ipairs(wb.spawns(src.entry, 24) or {}) do
          if apart(obs, p) < 45 then h.empty[key_of(obs.map, p)] = obs.tick + AGAIN end
        end
      end
    end
  end
end

-- What a kill left: its purse and cloth, then its hide.
local function corpse(obs, h)
  for _, u in ipairs(obs.units or {}) do
    if u.dead and u.lootable and u.distance < 30 and (h.looted[u.guid] or 0) < 4 then
      if u.distance > 4 then
        if not obs.moving then h.looted[u.guid] = (h.looted[u.guid] or 0) + 0.5 wb.approach(u.guid, 3) end
      elseif obs.moving then wb.stop()
      elseif not (h.asked and obs.tick >= h.asked and obs.tick - h.asked < TICKS) then
        h.asked, h.looted[u.guid] = obs.tick, (h.looted[u.guid] or 0) + 1
        wb.loot(u.guid)
      end
      return true
    end
  end
  if work.skill(SKINNING) and work.has_knife(obs) then
    memory.trades = memory.trades or {}
    memory.trades.want = memory.trades.want or {}
    memory.trades.want[SKINNING] = true
    return gather.step(obs)
  end
  return false
end

function M.step(obs, s, go, o)
  o = o or {}
  local h = s.hunt
  if not h then h = {} s.hunt = h end
  h.tried, h.looted, h.empty, h.kills = h.tried or {}, h.looted or {}, h.empty or {}, h.kills or 0     -- one from an earlier version too
  if obs.free_slots <= 2 then return false end
  local now = 0
  if wb.xp then local have, need = wb.xp() now = obs.level + ((need or 0) > 0 and (have or 0) / need or 0) end
  -- The last one is down: counted, with what experience it gave (none, or something is wrong).
  local last = h.prey
  if last then
    for _, u in ipairs(obs.units or {}) do
      if u.guid == last.guid and u.dead then
        h.kills, h.prey = h.kills + 1, nil
        s.stat.kills = (s.stat.kills or 0) + 1
        if now > last.level + 1e-6 then wb.log(string.format("artisan: %s, level %d, gave %.4f of a level", tostring(u.name), u.level, now - last.level)) end
        if h.kills % 10 == 1 then
          local c = work.counts(obs)
          wb.log(string.format("artisan: hunted %d, holding %d cloth, %d hides", h.kills, held(c, CLOTH), held(c, HIDES)))
        end
      end
    end
  end
  if not obs.in_combat and corpse(obs, h) then s.doing = "taking cloth and hides" return true end
  local kinds, leads = game(obs, o.want)
  if not kinds then return false end
  if not obs.in_combat and (obs.health < obs.max_health * 0.5 or obs.power_type == 0 and obs.power < obs.max_power * 0.3) and combat.upkeep and combat.upkeep(obs) then
    s.doing = "resting" return true
  end
  local u = prey(obs, h, kinds)
  if u then
    s.doing = "hunting " .. tostring(u.name)
    if not h.prey or h.prey.guid ~= u.guid then h.prey = { guid = u.guid, level = now, at = obs.tick } end
    if obs.tick - h.prey.at > 40 * TICKS then h.tried[u.guid], h.prey = obs.tick + AGAIN, nil return true end
    if wb.mounted and wb.mounted() then wb.dismount() return true end
    combat.fight(obs, u)
    return true
  end
  if obs.in_combat then return true end               -- it is over in a moment
  local place = h.place
  if place and place.map ~= obs.map then place = nil end
  if place and apart(obs, place) < 25 then empty(obs, h, place, leads) place = nil end
  if not place and not (h.at and obs.tick >= h.at and obs.tick - h.at < 5 * TICKS) then
    place = ground(obs, s, h, leads, o.open)
    if not place then h.at = obs.tick end
  end
  h.place = place
  if not place then return false end
  s.doing = "to a hunting ground"
  if go(obs, place, 20) == "stuck" then h.empty[key_of(place.map, place)], h.place = obs.tick + 4 * AGAIN, nil end
  return true
end

return M
