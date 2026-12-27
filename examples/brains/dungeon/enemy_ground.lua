-- A way on foot over ground where we cannot win: the other side's guards, or
-- creatures far above us. The gear comes off into the bags, we walk on until
-- we are killed, run back as a ghost, stand up at the far end of the reach
-- and go on; there we dress. (The owner, 2026-12-26: both sides do the
-- Deadmines and Ragefire; "take off all your gear and just corpse walk
-- yourself up to the entrance".) A death by a creature costs each worn piece
-- a tenth of its durability, a piece in a bag nothing.
--
-- One character and a way, no party and no dungeon in it. The caller:
--   local ground = include("dungeon/enemy_ground")      -- or include("enemy_ground") beside party.lua
--   ground.start({ map =, x =, y =, z =,                -- where to
--                  bare = { x =, y =, z = },            -- walked to first, dressed; undressed there. nil: at once
--                  dress = { x =, y =, z = },           -- dressed there, and the way is done. nil: at its end
--                  into = map, back = { x =, y =, z = } }) -- the end is a door: through it, and dressed on that map; `back`: where to
--                                                       -- step back to when it does not take us
--   if ground.on() and ground.step(obs) then return end -- before anything else, alive, dead and as a ghost
--   ground.stop("why")                                  -- given up by the caller; it still dresses first
--   ground.last()                                       -- of the last way: done, why, dead, deaths, seconds (undressed), won (yards, one for each
--                                                       -- death), wear (what the most worn piece lost, as a share), broken (a piece's name)
-- step() is false while the tick is the caller's: a fight while dressed, a
-- player on us, or a ghost whose body is not known. It never heals nor strikes. Dead on such a way it releases at
-- once, for a healer near too: in a party that is the leader's word, given
-- once for the whole stretch.
--
-- It sets itself no limit of deaths, time or yards: none is measured yet
-- (AGENTS.md, "Numbers come from data"). Each death is logged with the yards
-- won, the seconds and the wear, for the first walks to show what a limit
-- would be. It ends when a piece we wear breaks (but not one of the cheap ones
-- left on because the bags were full), when the planner knows no way, or on the
-- caller's word.
--
-- memory.enemy_ground is a table while on such a way and for as long as we
-- are dead on it: no death then is one to learn a place or a creature from.
-- The way, the stage and what is in the bags are kept over a restart.
local M = {}

-- The game's: 7 yards a second on foot, four looks a second; two looks' walk is as near as we can say.
local STEP = 7 / 4 * 2
-- The server's: a body is taken back from 39 yards (CORPSE_RECLAIM_RADIUS); a step less, to be inside it.
local REACH = 39 - STEP

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function gap3(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2) end
local function place(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" end
local function say(s) wb.log("enemy ground: " .. s) end

-- The server's notice (Creature::GetAggroRange): 20 yards at our level,
-- one more for each level it is above us, one less for each below; 5 at the
-- least, 45 at the most.
local function notice(u, level)
  return math.max(5, math.min(45, 20 + (u.level or level) - level))
end

local function sound(g)
  if type(g) ~= "table" or not place(g.to) or type(g.map) ~= "number" or type(g.deaths) ~= "number" then return nil end
  if g.stage ~= "dressed" and g.stage ~= "bare" and g.stage ~= "last" then return nil end
  for _, k in ipairs({ "off", "won", "was" }) do if type(g[k]) ~= "table" then g[k] = {} end end
  if type(g.spent) ~= "number" then g.spent = 0 end
  if g.bare ~= nil and not place(g.bare) then g.bare = nil end
  if g.dress ~= nil and not place(g.dress) then g.dress = nil end
  if type(g.into) ~= "number" then g.into = nil end
  if g.back ~= nil and not place(g.back) then g.back = nil end
  return g
end

-- What a restart must not lose, and nothing else.
local function keep(g)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  k = type(k) == "table" and k or {}
  k.enemy_ground = g and { to = g.to, map = g.map, into = g.into, back = g.back, bare = g.bare, dress = g.dress, stage = g.stage, off = g.off, deaths = g.deaths, left = g.left,
                           won = g.won, was = g.was, spent = g.spent, why = g.why, done = g.done, broken = g.broken } or nil
  wb.keep(k)
end

local read_for   -- the memory the kept file was read for: once, not every tick
local function state()
  local g = sound(memory.enemy_ground)
  if g then return g end
  if read_for ~= memory then
    read_for = memory
    local k = wb.kept and wb.kept()
    g = sound(type(k) == "table" and k.enemy_ground or nil)
    memory.enemy_ground = g
    if g then say(string.format("taken up again after a restart: %s, %d pieces in the bags", g.stage, #g.off)) end
    return g
  end
  memory.enemy_ground = nil
  return nil
end

function M.on() return state() ~= nil end

function M.start(way)
  if type(way) ~= "table" or type(way.map) ~= "number" or not place(way) then return false, "no such way" end
  if state() then return false, "on such a way already" end
  local function at(p) return place(p) and { x = p.x, y = p.y, z = p.z } or nil end
  memory.enemy_ground = { to = at(way), map = way.map, into = type(way.into) == "number" and way.into or nil, back = at(way.back), bare = at(way.bare), dress = at(way.dress), stage = "dressed", off = {}, deaths = 0, won = {}, was = {}, spent = 0 }
  memory.enemy_ground_last = nil
  keep(memory.enemy_ground)
  return true
end

local function items(obs) return wb.items and wb.items() or obs.items or {} end

-- What the most worn piece has lost since we set out, as a share; and the name of one that broke on the way.
local function wear(obs, g)
  local most, broken = 0, nil
  for _, i in ipairs(items(obs)) do
    local was = g.was[i.guid]
    if type(was) == "number" and (i.max_durability or 0) > 0 and i.durability then
      most = math.max(most, (was - i.durability) / i.max_durability)
      if i.durability <= 0 and was > 0 then broken = i.name or "a piece" end
    end
  end
  return most, broken
end

local function close(obs, g, why, done)
  if g.why then return end
  g.why, g.done, g.stage, g.points, g.go, g.no = why, done or false, "last", nil, nil, nil
  keep(g)
  local yards = 0
  for _, w in ipairs(g.won) do yards = yards + w end
  say(string.format("%s (%s): %d deaths, %.0f yards won by them, %.0f s undressed, the most worn piece lost %.0f%%", done and "there" or "given up", why,
                    g.deaths, yards, g.spent, 100 * (obs and wear(obs, g) or 0)))
end

function M.stop(why)
  local g = state()
  if g then close(nil, g, tostring(why or "stopped"), false) end
end

function M.last()
  local l = memory.enemy_ground_last
  return type(l) == "table" and l or nil
end

local function over(obs, g)
  memory.enemy_ground_last = { done = g.done == true, why = g.why, deaths = g.deaths, dead = (obs.dead or obs.ghost) and true or false, bare = #g.off,
                               seconds = g.spent, won = g.won, wear = (wear(obs, g)), broken = g.broken }
  memory.enemy_ground = nil
  keep(nil)
end

-- Our last errand of a kind, for one thing or any.
local function errand(obs, kind, guid)
  local e
  for _, x in ipairs(obs.errands or {}) do
    if x.kind == kind and (not guid or x.guid == guid) and (not e or x.id > e.id) then e = x end
  end
  return e
end
local function under_way(e) return e ~= nil and (e.stage == "sent" or e.stage == "not_sent") end

-- One change of a piece, asked for and waited for by the server's answer. A
-- refusal in a fight is asked again out of it; any other stands, and is said.
-- True: may be asked for now.
local function may_ask(obs, g, kind, i)
  if type(g.no) ~= "table" then g.no = {} end
  local e = errand(obs, kind, i.guid)
  if e and e.stage == "failed" and g.no[i.guid] ~= e.id and not (type(g.no_fight) == "table" and g.no_fight[i.guid] == e.id) then
    if obs.in_combat then
      if type(g.no_fight) ~= "table" then g.no_fight = {} end
      g.no_fight[i.guid] = e.id
    else
      g.no[i.guid] = e.id
      say(string.format("%s: %s refused, code %s: left as it is", i.name or "a piece", kind, tostring(e.code)))
    end
  end
  if g.no[i.guid] then return false end
  return not obs.in_combat or not (type(g.no_fight) == "table" and g.no_fight[i.guid])
end

local function in_hand(slot) return slot == 15 or slot == 16 or slot == 17 end   -- all that a fight lets us change

-- A slot for a piece: the conjured drink or food of the lowest level goes, the
-- smaller stack first. A mage makes it again for nothing; a piece left on may
-- break, and then the way is over. (Husdan's five, 2026-12-26 09:17, before
-- their walk: two slots free with the healer, seven stacks of such water in
-- the bags, eleven with the mage.) One stack at a time, each asked once.
local function make_room(obs, g)
  if type(g.threw) ~= "table" then g.threw = {} end
  local worst
  for _, i in ipairs(items(obs)) do
    if not i.worn and not g.threw[i.guid] and string.find(i.name or "", "^Conjured") then
      local a, b = i.required_level or 0, worst and (worst.required_level or 0)
      if not worst or a < b or a == b and (i.count or 1) < (worst.count or 1) then worst = i end
    end
  end
  if not worst or not rawget(wb, "destroy") then return false end
  g.threw[worst.guid] = obs.tick
  say(string.format("no slot for a piece: %d %s thrown away", worst.count or 1, worst.name))
  wb.destroy(worst.guid)
  return true
end
-- One thrown away and still in the bags: the server has not answered yet. Four
-- looks, a second, as water.lua waits between two throws.
local function throwing(obs, g)
  for _, i in ipairs(items(obs)) do
    local at = type(g.threw) == "table" and g.threw[i.guid]
    if type(at) == "number" and obs.tick >= at and obs.tick - at < 4 then return true end
  end
  return false
end

-- The pieces off, one after another, the dearest first: with too few slots
-- the cheap ones are left on. (Peshil and Sirgor, 2026-12-26 15:26:41, seven
-- slots free and nine pieces: weapon and shield stayed on, the last by their
-- slots, and lost 9% a death, 37% in four.) True while at it.
local function undress(obs, g)
  if g.bared then return false end
  local take_off = rawget(wb, "unequip")
  if not take_off then
    g.bared = true
    say("this client cannot take gear off: on as we are")
    return false
  end
  if under_way(errand(obs, "unequip")) or g.asked_at == obs.tick - 1 then return not obs.in_combat end
  local written, more, later = {}, nil, false
  for _, p in ipairs(g.off) do written[p.g] = true end
  for _, i in ipairs(items(obs)) do
    if i.worn and (i.max_durability or 0) > 0 then
      if obs.in_combat and not in_hand(i.slot) then later = true
      elseif may_ask(obs, g, "unequip", i) then
        if not more or (i.sell_price or 0) > (more.sell_price or 0) then more = i end
      elseif not g.no[i.guid] then later = true end
    end
  end
  if more and (obs.free_slots or 0) < 1 and (throwing(obs, g) or make_room(obs, g)) then return not obs.in_combat end
  if more and (obs.free_slots or 0) < 1 then
    g.bared = true
    say("the bags are full: the rest stays on")
    return false
  end
  if not more then
    if not later then
      g.bared = true
      say(string.format("%d pieces in the bags", #g.off))
    end
    return false
  end
  -- Written down before it is off: a restart between the two loses nothing.
  if not written[more.guid] then
    g.off[#g.off + 1] = { g = more.guid, s = more.slot }
    keep(g)
  end
  if obs.moving and not obs.in_combat then wb.stop() end
  g.asked_at = obs.tick
  take_off(more.guid)
  return true
end

-- The pieces on again. True while at it; `hands`: only what a fight allows.
local function dress(obs, g, hands)
  if #g.off == 0 then return false end
  if under_way(errand(obs, "equip")) or g.asked_at == obs.tick - 1 then return not hands end
  local held, left, todo = {}, {}, nil
  for _, i in ipairs(items(obs)) do held[i.guid] = i end
  for _, p in ipairs(g.off) do
    local i = held[p.g]
    if i and not i.worn then
      local may = may_ask(obs, g, "equip", i)
      if may or not g.no[p.g] then left[#left + 1] = p end
      if may and not todo and (not hands or in_hand(p.s)) then todo = p end
    end
  end
  if #left ~= #g.off then
    g.off = left
    keep(g)
  end
  if not todo then return false end
  if obs.moving and not hands then wb.stop() end
  g.asked_at = obs.tick
  wb.equip(todo.g, todo.s)
  -- In hand against a player, and off again once he is gone. (Guxdan and Delzin in
  -- Orgrimmar, 2026-12-26 21:55:19: a player struck them once; sword, shield and
  -- staff stayed on from there, a tenth lost in each of ten deaths, till they broke.)
  g.bared = nil
  return true
end

-- A player on us: never left undefended. In a fight, that is, both of us (unit
-- flag 0x80000): one who only looks at us is no attacker. (The Alliance five to
-- Ragefire, 2026-12-26 20:18-20:20: one of the Horde had Bexhil for a target,
-- the tick went to the caller, and seven of ten pieces were on again.)
local function player_on(obs)
  if not obs.in_combat then return end
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead and (u.targeting_me or u.target == obs.guid) and
       (type(u.unit_flags) ~= "number" or math.floor(u.unit_flags / 0x80000) % 2 == 1) then return u end
  end
end

-- The way from `from` on, in places a step apart, and how long it is. `within`: only those it says yes to are listed.
local function ahead(from, points, within)
  local out, walked, at = {}, 0, from
  for _, p in ipairs(points) do
    local b = { x = p[1], y = p[2], z = p[3] }
    local l = gap(at, b)
    for i = 1, within and math.ceil(l / STEP) or 0 do
      local t = math.min(1, i * STEP / l)
      local q = { x = at.x + (b.x - at.x) * t, y = at.y + (b.y - at.y) * t, z = at.z + (b.z - at.z) * t, on = walked + l * t }
      if within(q) then out[#out + 1] = q end
    end
    walked, at = walked + l, b
  end
  return out, walked
end

-- Of the way as last planned, what lies ahead of the place on it nearest to `p`.
local function rest_of(g, p)
  local pts = g.points
  if type(pts) ~= "table" or #pts < 2 then return nil end
  local best, near, from
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and math.max(0, math.min(1, ((p.x - a[1]) * dx + (p.y - a[2]) * dy) / l2)) or 0
    local at = { x = a[1] + t * dx, y = a[2] + t * dy, z = a[3] + t * (b[3] - a[3]) }
    local d = gap3(at, p)
    if not near or d < near then best, near, from = i, d, at end
  end
  local out = {}
  for i = best, #pts do out[#out + 1] = pts[i] end
  return out, from
end

-- Where to stand up: the farthest along the way within reach of the body,
-- noticed there or not; once given up, the place with the most room. (Not the
-- farthest unnoticed, nor the roomiest where all is noticed: that was the body
-- itself, or behind it, beside the guard who had just killed us. The Alliance
-- five to Ragefire, 2026-12-26 20:11:29: Guxdan up at the body, dead 5 yards
-- on, with 784 to go; those who stood up ahead won 43 to 79 a death. A place
-- further back that nobody notices leads through the same notice later.)
local function rise_at(obs, g, body)
  local function within(p) return gap3(p, body) <= REACH end
  local pts, from = rest_of(g, body)
  local places = pts and ahead(from, pts, within) or {}
  places[#places + 1] = { x = body.x, y = body.y, z = body.z, on = 0 }
  if g.stage == "last" then
    for i = 0, 7 do
      places[#places + 1] = { x = body.x + REACH * math.cos(i * math.pi / 4), y = body.y + REACH * math.sin(i * math.pi / 4), z = body.z, on = 0 }
    end
  end
  local far, roomy
  for _, p in ipairs(places) do
    if not far or p.on > far.on then far = p end
    p.room = math.huge
    for _, u in ipairs(obs.units or {}) do
      if u.hostile and not u.dead and not u.is_player and u.x then p.room = math.min(p.room, gap(u, p) - notice(u, obs.level or 1)) end
    end
    if not roomy or p.room > roomy.room then roomy = p end
  end
  return g.stage ~= "last" and far or roomy
end

-- To a place by the planner's way. "there", "going", or "none" and why.
local function walk(obs, g, to)
  if gap3(obs, to) <= STEP then return "there" end
  local go = g.go
  if type(go) ~= "table" or go.x ~= to.x or go.y ~= to.y then go = { x = to.x, y = to.y } g.go = go end
  if obs.moving then go.ends = nil return "going" end
  -- One order a second while we stand: each plans the way anew, and a long one takes the planner 200 ms and more.
  if type(go.at) == "number" and obs.tick >= go.at and obs.tick - go.at < 4 then return "going" end
  -- The last order, a second old, did not move us at all: this is as near as the ground
  -- lets us. (To Ragefire, 2026-12-26 22:33: a place taken at the body's height, Guxdan
  -- 5 yards under it, Delzin on a roof 15 above it, ordered there again every second.)
  if obs.ghost and type(go.at) == "number" and obs.tick >= go.at and type(go.from) == "table" and gap3(obs, go.from) == 0 then return "none", "no step nearer" end
  local way, no = wb.path(to.x, to.y, to.z)
  if type(way) ~= "table" then
    if no and string.find(no, "planning", 1, true) then return "going" end
    return "none", tostring(no or "no way")
  end
  local pts = { { obs.x, obs.y, obs.z } }
  for _, p in ipairs(way.points or {}) do if type(p[3]) == "number" then pts[#pts + 1] = p end end
  local last = pts[#pts]
  -- Short of the place, and we stand at that end already.
  if way.partial and #pts > 1 and gap3(obs, { x = last[1], y = last[2], z = last[3] }) <= STEP then return "none", "the way ends here, short of it" end
  go.at, go.from = obs.tick, nil
  if not obs.ghost then g.points = pts end   -- the way of the living, for where to stand up
  local sent = wb.move_to(to.x, to.y, to.z)
  if not sent and way.partial then sent = wb.move_to(last[1], last[2], last[3]) end
  if sent == true then go.from = { x = obs.x, y = obs.y, z = obs.z } end
  return "going"
end

-- Dead: released, back to the body, up at the far end of the reach.
local function dead(obs, g)
  -- Up and killed again between two looks of ours: a body after a ghost is a
  -- new death, though we never saw ourselves alive. (To Ragefire, 2026-12-26
  -- 20:22 to 20:29: Joxfay, Nusbel and Delzin up at the same place again and
  -- again, dead on it at once, no yard won and no death counted.)
  if obs.ghost then g.ghosted = true
  elseif g.ghosted then g.fell, g.rise, g.looked, g.go, g.no_body, g.ghosted = nil, nil, nil, nil, nil, nil end
  if not g.fell then
    g.fell = obs.tick
    g.deaths = g.deaths + 1
    local lost, broken = wear(obs, g)
    if g.stage ~= "last" then
      local pts, from = rest_of(g, obs)
      local left = pts and select(2, ahead(from, pts)) or gap(obs, g.dress or g.to)
      local won = type(g.left) == "number" and g.left - left or 0
      if type(g.left) == "number" then g.won[#g.won + 1] = won end
      g.left = left
      say(string.format("death %d at %.0f %.0f: %.0f yards since the last, %.0f to go, %.0f s undressed, the most worn piece lost %.0f%%, %d in the bags",
                        g.deaths, obs.x, obs.y, won, left, g.spent, 100 * lost, #g.off))
    end
    if broken and g.bared and #g.off > 0 then
      -- Some are in the bags, the dearest first, and this one stayed on for want
      -- of a slot: a cheap one, which a smith makes whole again. We go on.
      -- (Ragmir, 2026-12-27 07:48:22, on the way through Stormwind to the Stockade:
      -- no slot free at the start, five pieces worth 14 to 24 silver on, half gone
      -- in five deaths, 345 yards to go at 68 a death.)
      if type(g.cheap) ~= "table" then g.cheap = {} end
      if not g.cheap[broken] then
        g.cheap[broken] = true
        say(broken .. " broke, one left on for want of a slot: on all the same")
      end
    elseif broken then
      g.broken = broken
      close(obs, g, broken .. " broke", false)
    end
    keep(g)
  end
  if not obs.ghost then
    if not under_way(errand(obs, "release")) and g.asked_at ~= obs.tick - 1 then
      g.asked_at = obs.tick
      wb.release()
    end
    return
  end
  local body = obs.corpse
  if body and not body.same_map then
    close(obs, g, "our body is on another map", false)
    over(obs, g)
    return false
  end
  -- None shown to us: the server has not said yet where it lies, or there is
  -- none. Said once a death, and the tick is the caller's until it is shown.
  if not body then
    if not g.no_body then
      g.no_body = true
      say("a ghost, and no body known: the caller's until there is one")
    end
    return false
  end
  -- Chosen once there: from the graveyard nothing about the body is shown to
  -- us. And looked at once more when the wait is over.
  if not g.rise and gap3(obs, body) <= REACH or g.rise and body.wait <= 0 and not g.looked then
    g.looked = body.wait <= 0
    g.rise = rise_at(obs, g, body)
  end
  local got, why = walk(obs, g, g.rise or body)
  if got == "none" and g.rise and gap3(obs, body) <= REACH then got = "there" end   -- no way to the chosen place: from here, then
  if got == "none" and g.rise and (g.rise.x ~= body.x or g.rise.y ~= body.y) then   -- nor within reach from here: to the body itself
    g.rise = { x = body.x, y = body.y, z = body.z }
    return
  end
  if got == "none" then
    close(obs, g, "no way back to the body: " .. why, false)
    over(obs, g)
    return
  end
  if got ~= "there" or not g.rise then return end
  if obs.moving then return wb.stop() end
  if body.wait <= 0 and not under_way(errand(obs, "reclaim")) and g.asked_at ~= obs.tick - 1 then
    g.asked_at = obs.tick
    wb.reclaim()
  end
end

function M.step(obs)
  local g = state()
  if not g then return false end
  if type(g.time) == "number" and obs.time > g.time and g.stage == "bare" then g.spent = g.spent + obs.time - g.time end
  g.time = obs.time
  if not next(g.was) then
    for _, i in ipairs(items(obs)) do if i.worn and (i.max_durability or 0) > 0 then g.was[i.guid] = i.durability or 0 end end
    if next(g.was) then keep(g) end
  end
  if obs.dead or obs.ghost then return dead(obs, g) ~= false end
  if g.fell then g.fell, g.rise, g.looked, g.go, g.no_body, g.ghosted = nil, nil, nil, nil, nil, nil end
  if player_on(obs) then
    dress(obs, g, true)
    return false
  end
  if not obs.in_combat then g.no_fight = nil end
  if g.stage == "last" then
    if obs.in_combat and #g.off > 0 then   -- struck while we dress: what a fight allows, and the caller fights
      dress(obs, g, true)
      return false
    end
    if dress(obs, g) then return true end
    over(obs, g)
    return false
  end
  if g.into and obs.map == g.into then close(obs, g, "through the door", true) return true end
  if obs.map ~= g.map then close(obs, g, "on another map", false) return true end
  if g.stage == "dressed" then
    if obs.in_combat then return false end
    local got, why = "there", nil
    if g.bare then got, why = walk(obs, g, g.bare) end
    if got == "none" then close(obs, g, "no way to where we undress: " .. why, false) end
    if got ~= "there" then return true end
    g.stage, g.go = "bare", nil
    keep(g)
    say("gear off, and on without a fight")
  end
  if undress(obs, g) then return true end
  if g.knock and g.back then
    -- Eight yards from the door at least, as party.lua's through(): one who stands
    -- between the two is "there" at both. (Ragdan, Ragtok and Ragbol before the
    -- Stockade, 2026-12-27 08:15 to 08:20: 2.9 yards from the door, outside what
    -- the server takes for its crossing, 0.9 from the place to go back to; no step
    -- was ordered, and nothing said.)
    local far, back = gap3(g.back, g.to), g.back
    if far > 0 and far < 8 then
      back = { x = g.to.x + (g.back.x - g.to.x) * 8 / far, y = g.to.y + (g.back.y - g.to.y) * 8 / far, z = g.back.z }
    end
    if walk(obs, g, back) == "going" then return true end
    g.knock, g.pushed = nil, nil
  end
  local got, why = walk(obs, g, g.dress or g.to)
  if got == "there" and g.into then
    -- At a door that has not taken us: back the way we came, and at it again
    -- (the server takes the crossing, not the standing in it).
    if obs.moving then return true end
    if g.back and g.pushed then
      g.knock = true
      if not g.knocked then g.knocked = true say("at the door, and it has not taken us: back, and at it again") end
    else
      g.pushed = true
      wb.move_to(g.to.x, g.to.y, g.to.z)   -- the last steps, onto the very place
    end
  elseif got == "there" then close(obs, g, g.dress and "where we dress" or "the end of the way", true)
  elseif got == "none" then close(obs, g, "no way on: " .. why, false) end
  return true
end

return M
