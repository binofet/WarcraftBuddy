-- A learned spell that carries us near the goal is a way like any other (teleports.lua: which, and where to, by the
-- game's own data). Dunmir, 31, knew the druids' way to Moonglade and carried three finished quests for somebody who
-- stands there, 13,000 yd off on foot; nothing of ours ever cast it (26 Dec).
--   serves(obs, place)    -> the spell, when one we can cast now brings us nearer; nil
--   to(obs, place)        -> "going" while it is cast, nil when it is not the way (travel.to asks first)
--   back(obs, place)      -> true when no way leads on from where it set us down: a druid out of Moonglade by the ride (below), else the hearthstone has begun
-- Only for one who travels alone: a mage does not leave its four on the road to a dungeon. M.alone(obs) says who that
-- is, and only life.lua sets it; dungeon parties and artisans come by travel.lua too, and for them there is no spell.
-- Within one map: whoever goes to another continent asks ride.lua.
local M = { alone = nil }
-- (Included as "world/jump" from other folders, where "teleports" alone is not found. M.travel: set by travel.lua.)
local ok, TELEPORTS = pcall(include, "teleports")
if not ok or type(TELEPORTS) ~= "table" then TELEPORTS = include("world/teleports") end
local HOME_SPELL = 8690
local PACE = 7               -- yards a second: the game's running speed
local REST = 2400            -- ticks without a spell that did not carry us: as Darnassus's portal in travel.lua

local function store()
  if type(memory.jump) ~= "table" then memory.jump = {} end
  return memory.jump
end
local function flat(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- Out of Moonglade: one of each side in Nighthaven flies its druids home for a word ("I'd like to fly to ..."), no
-- fare and no quest asked (published script, menus and spawns). It keeps the hearthstone. `lands`: the flight master at
-- the far end. By the spell that set us down.
local RIDES = { [18960] = {
  alliance = { entry = 11800, name = "Silva Fil'naveth", x = 7795.4, y = -2400.3, z = 489.5, to = "Rut'theran Village", lands = { x = 8640.6, y = 841.1 } },
  horde = { entry = 11798, name = "Bunthen Plainswind", x = 7785.5, y = -2403.5, z = 489.6, to = "Thunder Bluff", lands = { x = -1196.8, y = 26.1 } } } }
local ANSWER, TRIES = 12, 3  -- ticks for an answer, and how often we ask: as dungeon/party.lua's talk
local NEVER_UP = 80          -- ticks to be off the ground: as travel.lua's flights
local asking = false         -- our own walk to them goes by travel.to, which asks us first

local function side_ride(obs, spell)
  local r = obs.class == 11 and RIDES[spell]
  return r and r[M.travel.side(obs)] or nil
end
local function anew()
  memory.travel = type(memory.travel) == "table" and memory.travel or {}
  memory.travel.x = nil                      -- the walk is planned anew from here, as after a flight
  M.travel.afresh()
end

-- One tick of it: true while it lasts.
local function ride_step(obs, s, r, b)
  local function fail(why)
    s.ride, s.no_ride = nil, obs.tick + REST
    wb.log("the ride to " .. b.to .. ": " .. why .. ", ten minutes without")
    if not M.travel.home(obs, "no ride out of Moonglade") then return false end      -- cooling: the landing is kept, and back() asks again
    s.landed = nil
    return true
  end
  if type(r.said) == "number" then
    if flat(obs.x, obs.y, b.lands.x, b.lands.y) < flat(obs.x, obs.y, b.x, b.y) then
      s.ride, s.landed = nil, nil
      wb.log(string.format("the ride to %s: there, at %.0f %.0f", b.to, obs.x, obs.y))
      anew()
      return false
    end
    if obs.tick - r.said < NEVER_UP then return true end
    return fail("we never left the ground")
  end
  local npc
  for _, u in ipairs(obs.units or {}) do if u.entry == b.entry and not u.dead then npc = u end end
  if not npc or (npc.distance or 99) > 5 then
    asking = true
    local ok, how = pcall(M.travel.to, obs, npc and { map = 1, x = npc.x, y = npc.y, z = npc.z } or { map = 1, x = b.x, y = b.y, z = b.z }, 4)
    asking = false
    if not ok then error(how, 0) end
    if how == "going" then return true end
    if not npc or how ~= "there" then return fail(how == "there" and "nobody there" or "no way to " .. b.name) end
  end
  if obs.moving then wb.stop() return true end
  if type(r.at) == "number" and obs.tick - r.at < ANSWER then
    local d = wb.dialog and wb.dialog()
    for _, o in ipairs(d and d.npc == npc.guid and not d.closed and d.options or {}) do
      if not o.coded and string.find(string.lower(o.text or ""), "fly to", 1, true) then
        wb.gossip_select(npc.guid, o.index)
        r.said = obs.tick
        wb.log(string.format("said to %s: %s", b.name, o.text))
        return true
      end
    end
    return true
  end
  r.n = (tonumber(r.n) or 0) + 1
  if r.n > TRIES then return fail("no such word from " .. b.name) end
  r.at = obs.tick
  if not M.travel.afoot(obs) then wb.quest_hello(npc.guid) end
  return true
end
local function riding(obs)
  local s = store()
  local r = type(s.ride) == "table" and s.ride or nil
  if not r or asking then return false end
  local b = side_ride(obs, r.spell)
  if not b or obs.map ~= 1 or obs.dead or obs.ghost or M.alone and not M.alone(obs) then s.ride = nil return false end
  if obs.in_combat then return false end
  if r.tick ~= obs.tick then
    r.tick = obs.tick
    r.held = ride_step(obs, s, r, b) and true or false
  end
  return r.held
end

-- What we know of them: read again when the spellbook has changed. Most know none, and that is the end of it.
-- The same look finds our fastest mount: a mount's first effect seats us (aura 78), its second is the speed (32), as class.lua has it.
local mine, book, saddle
local function known()
  local n = wb.spell_count and wb.spell_count() or 0
  if book ~= n then
    mine, book, saddle = {}, n, nil
    local all = n ~= 0 and wb.spellbook and wb.spellbook() or {}
    for _, s in ipairs(all) do if TELEPORTS[s.id] then mine[#mine + 1] = s.id end end
    table.sort(mine)
    for _, s in ipairs(#mine > 0 and wb.spell and all or {}) do
      local f = wb.spell(s.id)
      local a, p = f and f.auras, f and f.points
      if a and p and a[1] == 78 and a[2] == 32 and (not saddle or p[2] > saddle.more) then saddle = { more = p[2], cast = f.cast_time or 0 } end
    end
  end
  return mine
end

local function has(obs, entry)
  for _, item in ipairs(wb.items and wb.items() or obs.items or {}) do if item.entry == entry then return true end end
  return false
end

-- What was found for a goal, at this level.
local function judged(obs)
  local s = store()
  if type(s.judged) ~= "table" or s.level ~= obs.level then s.judged, s.level = {}, obs.level end
  return s.judged
end
local function key_of(place) return string.format("%.0f %.0f", place.x, place.y) end

-- Whether we can walk on from where it sets us down: no ground over us on the way, asked once a level for a goal.
local function walks_on(obs, id, t, place)
  local travel, seen = M.travel, judged(obs)
  local key = id .. " " .. key_of(place)
  if seen[key_of(place)] == false then return false end                -- been there, and no way on
  if seen[key] ~= nil then return seen[key] end
  if not place.z then return false end                                 -- no height: the way on cannot be judged
  if not (wb.path_from and wb.ground_levels and travel.hottest) then return true end
  local way, why = wb.path_from(t.x, t.y, t.z, place.x, place.y, place.z)
  if not way and type(why) == "string" and string.find(why, "planning", 1, true) then return nil end
  local ok = way ~= nil and not way.partial and not travel.hottest({ map = t.map, x = t.x, y = t.y, level = obs.level, race = obs.race }, way.points, place)
  seen[key] = ok
  wb.log(string.format("%s for %.0f %.0f: %s", t.name, place.x, place.y, ok and "a way" or "no way on from there for our level"))
  return ok
end

-- Seconds to go so many yards: afoot (or as fast as our form runs), or in the saddle and the time to get into it.
-- Dunmir, on its kodo, cast for ten seconds to save a ride of eleven (125 yd, 26 Dec 18:40).
local function seconds(obs, yards, up)
  local t = yards / math.max(PACE, not (wb.mounted and wb.mounted()) and obs.run_speed or 0)
  return saddle and math.min(t, (up and 0 or saddle.cast) + yards / (PACE * (1 + saddle.more / 100))) or t
end

function M.serves(obs, place)
  local list = known()
  if asking or #list == 0 or not (M.alone and M.alone(obs)) or obs.in_combat or obs.dead or obs.ghost or place.map and place.map ~= obs.map then return nil end
  local s, best, least = store(), nil, seconds(obs, flat(obs.x, obs.y, place.x, place.y), wb.mounted and wb.mounted())
  for _, id in ipairs(list) do
    local t = TELEPORTS[id]
    local rest = type(s.rest) == "table" and s.rest[id]
    if t.map == obs.map and not (type(rest) == "number" and obs.tick < rest and rest - obs.tick <= REST) then
      local facts = wb.spell and wb.spell(id)
      local d = seconds(obs, flat(t.x, t.y, place.x, place.y)) + (facts and facts.cast_time or 0)
      if d < least then best, least = id, d end
    end
  end
  if not best then return nil end
  local t = TELEPORTS[best]
  -- And home again: only with the hearthstone ready and a home to go to. Moonglade's one road out is not for thirty.
  if wb.cooldown(best) > 0 or wb.cooldown(HOME_SPELL) > 0 or not (wb.home and wb.home()) or not has(obs, 6948) then return nil end
  if t.uses and not has(obs, t.uses) then return nil end
  return walks_on(obs, best, t, place) and best or nil
end

-- Cast and not yet done with (travel.homing holds everybody still for it, as for the hearthstone).
function M.busy() return not asking and (type(store().cast) == "table" or type(store().ride) == "table") end
function M.casting(obs)
  if riding(obs) then return true end
  local c = store().cast
  if type(c) == "table" and c.map == obs.map and obs.casting_spell == c.spell then c.at = obs.tick end      -- (life.lua ends its tick on this: M.to is not asked meanwhile)
  return type(c) == "table" and c.map == obs.map and obs.tick >= c.at and not obs.in_combat and (obs.casting_spell == c.spell or obs.tick - c.at < 8)
end

function M.to(obs, place)
  if riding(obs) then return "going" end
  local s = store()
  local c = type(s.cast) == "table" and s.cast or nil
  if c then
    if c.map ~= obs.map or obs.tick < c.at or obs.dead or obs.ghost then s.cast = nil return nil end
    local t = TELEPORTS[c.spell]
    if t and flat(obs.x, obs.y, t.x, t.y) < flat(obs.x, obs.y, c.x, c.y) then
      s.cast, s.landed = nil, { map = t.map, x = t.x, y = t.y, to = c.to, spell = c.spell }
      wb.log(t.name .. ": there")
      anew()
      return nil
    end
    if obs.casting_spell == c.spell then c.at = obs.tick return "going" end
    if obs.tick - c.at < 8 and not obs.in_combat then return "going" end         -- pressed, or done and on the way
    s.cast = nil
    s.rest = type(s.rest) == "table" and s.rest or {}
    s.rest[c.spell] = obs.tick + REST
    wb.log((t and t.name or "a teleport") .. (obs.in_combat and ": struck while casting it" or ": it did not carry us") .. ", ten minutes without")
    return nil
  end
  local id = M.serves(obs, place)
  if not id then return nil end
  if obs.moving then wb.stop() return "going" end
  if M.travel.afoot(obs) then return "going" end
  wb.log(string.format("%s: %.0f yd to go, %.0f from where it sets us down", TELEPORTS[id].name, flat(obs.x, obs.y, place.x, place.y),
                       flat(TELEPORTS[id].x, TELEPORTS[id].y, place.x, place.y)))
  wb.cast(id)
  s.cast = { spell = id, at = obs.tick, map = obs.map, x = obs.x, y = obs.y, to = key_of(place) }
  return "going"
end

-- While we are nearer to where it set us down than to our home, a walk that finds no way is no reason to stand there.
function M.back(obs, place)
  local s = store()
  local l = type(s.landed) == "table" and s.landed or nil
  if not l or asking then return false end
  if l.to ~= key_of(place) and flat(obs.x, obs.y, place.x, place.y) <= M.travel.FLY_OVER then return false end      -- a trader round the corner is no reason to leave
  local map, x, y = wb.home and wb.home()
  if l.map ~= obs.map or map == obs.map and x and flat(x, y, obs.x, obs.y) <= flat(l.x, l.y, obs.x, obs.y) then s.landed = nil return false end
  local b = side_ride(obs, l.spell)
  if b and not obs.in_combat and not (type(s.no_ride) == "number" and obs.tick < s.no_ride and s.no_ride - obs.tick <= REST) then
    s.ride = { spell = l.spell }
    wb.log(string.format("no way on from where the teleport set us down: to %s, who flies us to %s", b.name, b.to))
  elseif M.travel.home(obs, "no way on from where the teleport set us down") then s.landed = nil
  else return false end
  judged(obs)[key_of(place)] = false
  return true
end

return M
