-- A party's way to a door on the other side's land, over the sea: the zeppelin,
-- then on foot, undressed where we cannot win. (The owner, 2026-12-26: the Horde
-- do the Deadmines too.) What one character does on the ground is
-- enemy_ground.lua's, the ride world/ride.lua's; here is what the five do together.
--
-- The row (instances.lua): across = { <side> = { by = { x, y, z },      -- where the ride sets us down
--   bare = { x, y, z }, dress = { x, y, z },          -- undressed there, dressed again there
--   hearth_out = { above = -1000 } } }                -- home by the stone, as for other rows
-- No sea between (the Alliance to Ragefire Chasm: from Ratchet on foot, through
-- Orgrimmar): neither `by` nor `dress`, only `bare`. The party walks there
-- together, as to any door; there the word is given, each goes on undressed to
-- the door and through it, and dresses inside.
-- A sea and then the other side's guards up to the door (the Horde to the
-- Stockade: Grom'gol, then Stormwind): `by` and `bare`, no `dress`. First the
-- ship, as above, and a party again on the far side; then as by land. When the
-- five stand on the door's land already, but farther from it than where the
-- ship sets down, they go home by the stone and take the ship.
--
-- A sea and then our own land (the Horde to the Scarlet Monastery: the tower in
-- Tirisfal): only `by`. The ship alone, and on the far side a party as anywhere.
--
-- The leader's word, said again every five seconds, and each tells the leader
-- where it is as often:
--   go    each to the ship and over, by itself; waits on the far side
--   on    all are over: undressed, on to where we dress, released at once when
--         dead (the leader's word for the whole stretch, and only for it)
--   over  all are there: a party on foot again, as anywhere
--   home  somebody's way ended before its end, or the ship is the nearer way: each home by the stone
-- The leader waits for whoever is missing, however long, and says for whom
-- (no time is measured yet: AGENTS.md, "Numbers come from data").
-- Kept over a restart. step() is false when the tick is the party's: a fight, a death.
local ground = include("enemy_ground")
local field = include("field")
local ride = include("world/ride")
local M = {}

local SAY = 20            -- ticks between two words: five seconds
local AT = 6              -- yards: "there", as party.lua says it of a door's meeting place
local FRESH = 15          -- seconds a word counts: party.lua's, for all it hears
local CAST = 60           -- ticks for the hearthstone's cast: party.lua's hearth_out
local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local WORDS = { go = true, on = true, over = true, home = true }

local function side(obs) return HORDE[obs.race] and "horde" or "alliance" end
local function place(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" end

function M.way(obs, row)
  local w = type(row) == "table" and type(row.across) == "table" and row.across[side(obs)]
  return type(w) == "table" and (place(w.by) and (place(w.dress) or w.bare == nil and w.dress == nil) or (w.by == nil or place(w.by)) and w.dress == nil and place(w.bare)) and w or nil
end

-- Undressed up to the door and through it: by land the whole way, or after the ship.
local function by_land(way) return way.dress == nil end
-- Nothing to undress for: the ship, and our own land beyond it.
local function ship_only(way) return way.by ~= nil and way.bare == nil and way.dress == nil end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The sea, where the row has one, lies behind us.
local function over_sea(obs, row, way)
  -- (The rows' doors carry no map of their own, so the last line below never sees another land on the door's map. The
  -- ways through the other side's guards are built on that: from Uldaman they go home by the stone first.)
  if ship_only(way) and obs.map == row.outside.map then
    local d = row.outside.door
    return not ride.other_land(obs, { map = row.outside.map, x = d.x, y = d.y })
  end
  return way.by == nil or obs.map == row.map or obs.map == row.outside.map and not ride.other_land(obs, row.outside.door)
end

-- Where the party walks together before the word is given: nil for any other row.
function M.first(obs, row)
  local w = M.way(obs, row)
  return w and by_land(w) and obs.map == row.outside.map and over_sea(obs, row, w) and not M.beyond(obs, row) and w.bare or nil   -- (the ship alone: none)
end

-- On the door's side of the sea.
function M.beyond(obs, row)
  local w = M.way(obs, row)
  if w and ship_only(w) then return obs.map == row.map end   -- outside, on our own land: traders and all, as at home
  if w and by_land(w) then   -- past where we undress, or inside
    return obs.map == row.map or obs.map == row.outside.map and gap(obs, row.outside.door) < gap(w.bare, row.outside.door)
  end
  return w ~= nil and obs.map == row.outside.map and over_sea(obs, row, w)
end

-- Set down by the ship, and not yet where we undress: enemy land from here to
-- the door, and what we lack is had in this town or not at all.
function M.marching(obs, row)
  local w = M.way(obs, row)
  return w ~= nil and w.by ~= nil and by_land(w) and not ship_only(w) and obs.map == row.outside.map and over_sea(obs, row, w) and not M.beyond(obs, row)
end

-- Where only the stone, or the same way back, takes us home from.
local function away(obs, row)
  local w = M.way(obs, row)
  if w and ship_only(w) then return false end   -- our own land: nobody is brought home from it
  if w and w.by and by_land(w) then return over_sea(obs, row, w) end
  return M.beyond(obs, row)
end

-- Of that side, the row has us leave by the stone and buy nothing out there.
function M.fit(obs, row)
  local w = M.way(obs, row)
  if w and row.hearth_out == nil and type(w.hearth_out) == "table" then row.hearth_out = w.hearth_out end
end

local function kept() local k = wb.kept and wb.kept() return type(k) == "table" and k or {} end
local function keep(c)
  if not (wb.keep and wb.kept) then return end
  local k = kept()
  k.crossing = c and { key = c.key, word = c.word, crossed = c.crossed, started = c.started, failed = c.failed, route = c.route, sea = c.sea } or nil
  wb.keep(k)
end
local function sound(c, rows)
  return type(c) == "table" and type(c.key) == "string" and rows[c.key] and WORDS[c.word] and c or nil
end

local read_for
local function state(rows)
  local c = sound(memory.crossing, rows)
  if not c and read_for ~= memory then
    read_for = memory
    c = sound(kept().crossing, rows)
    if c then wb.log("DG crossing: taken up again after a restart, at \"" .. c.word .. "\"") end
  end
  if c and type(c.at) ~= "table" then c.at = {} end
  memory.crossing = c
  return c
end

local function set(c, word, obs, say, text)
  c.word, c.said, c.since = word, nil, obs.tick
  keep(c)
  say(obs, "crossing: " .. text)
end

-- The leader, about to walk to a door: over the sea instead? True: begun.
function M.begin(obs, key, row, say)
  local off = type(memory.cross_off) == "table" and memory.cross_off[key]
  if off or not M.way(obs, row) or M.beyond(obs, row) or memory.crossing then return false end
  local way, first = M.way(obs, row), M.first(obs, row)
  if first and way.by and memory.sailed ~= key and gap(obs, first) > gap(way.by, first) then
    local home = rawget(wb, "home") and wb.home() or nil   -- the map the stone takes us to
    if type(home) == "number" and home ~= obs.map then
      memory.crossing = { key = key, at = {} }
      set(memory.crossing, "home", obs, say, string.format("%s is %.0f yards off, %.0f from where the ship sets down: home by the stone, and over with it",
                                                          row.name or key, gap(obs, first), gap(way.by, first)))
      return true
    end
  end
  if first then   -- there, all five in one place (party.lua waits for stragglers on the walk)
    if gap(obs, first) > AT then return false end
    local c = { key = key, at = {} }
    memory.crossing, memory.sailed = c, nil
    set(c, "go", obs, say, string.format("to %s through the other side's guards: undressed from here", row.name or key))
    return true
  end
  if way.by == nil or ship_only(way) and over_sea(obs, row, way) then return false end
  ride.side, ride.allow = side(obs), true
  local by = way.by
  local route = ride.route(obs, { map = row.outside.map, x = by.x, y = by.y })
  if not route then return false end
  local c = { key = key, at = {}, sea = by_land(way) or nil }   -- `sea`: the ship alone; the guards are a way of their own after it
  memory.crossing = c
  set(c, "go", obs, say, string.format("to %s by the %s, each to the ship; we wait for one another on the far side", row.name or key, route.name))
  return true
end

-- What we hear. True: it was for this.
function M.heard(peer, text, leader, rows)
  local key, word = string.match(text, "^cross (%S+) (%l+)$")
  if key then
    if peer == leader and rows[key] and WORDS[word] then memory.cross_word = { key = key, word = word, time = memory.now or 0 } end
    return true
  end
  local k, at = string.match(text, "^crossat (%S+) (%l+)$")
  if k then
    local c = memory.crossing
    if type(c) == "table" and c.key == k and type(c.at) == "table" then c.at[peer] = { s = at, time = memory.now or 0 } end
    return true
  end
  return false
end

-- To the ship, by the planner's way: what ride.lua asks for.
local function walk(obs, p, near)
  if math.sqrt((obs.x - p.x) ^ 2 + (obs.y - p.y) ^ 2) <= near then return "there" end
  if obs.moving then return "going" end
  local c = memory.crossing
  if type(c.walked) == "number" and obs.tick >= c.walked and obs.tick - c.walked < 4 then return "going" end
  c.walked = obs.tick
  local ok, why = wb.move_to(p.x, p.y, p.z)
  if ok or string.find(tostring(why), "planning", 1, true) then c.refused = 0 return "going" end
  c.refused = (c.refused or 0) + 1
  return c.refused < 3 and "going" or "none"   -- three refusals, as party.lua's go
end

local function over(obs, c, say, text)
  memory.crossing, memory.cross_word = nil, nil
  keep(nil)
  if text then say(obs, "crossing: " .. text) end
end

-- The five part (chance.lua): nothing of the way is left, or the next five of
-- ours takes it up again.
function M.drop()
  memory.crossing, memory.cross_word = nil, nil
  if kept().crossing ~= nil then keep(nil) end
end

-- A creature that fights one of ours, in view. (Husdan's five, 2026-12-26
-- 09:30:32: one came over with a basilisk behind, two casters fought it, and
-- the tank and the hunter, over and dressed, stood 27 yards off for a minute.)
local function on_ours(obs)
  local ours = field.ours(obs)
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and u.target and ours[u.target] and field.in_fight(u) then return true end
  end
  return false
end

-- One tick. `t`: rows, key (the leader's, or nil), leading, leader, names (all five), tell, say, rest (drink, heal, raise; true while at it).
function M.step(obs, t)
  local c = state(t.rows)
  if c and type(c.since) ~= "number" then c.since = obs.tick end   -- taken up after a restart: ticks are not kept
  if not t.leading then
    local w = memory.cross_word
    local fresh = type(w) == "table" and type(w.time) == "number" and (memory.now or 0) - w.time < FRESH and (memory.now or 0) >= w.time
    if fresh and not c and w.word ~= "over" then
      c = { key = w.key, at = {} }
      memory.crossing = c
    end
    if not c then return false end
    if fresh and w.key == c.key then
      if w.word == "over" then
        if not ground.on() then over(obs, c) return false end
      elseif w.word ~= c.word then set(c, w.word, obs, t.say, "the leader's word: " .. w.word) end
    elseif not fresh and t.key ~= nil and t.key ~= c.key and c.word ~= "home" and not ground.on() and not (rawget(wb, "riding") and wb.riding()) then
      -- Another dungeon is the leader's now, and nothing more is said of this
      -- way: dropped, as the leader did; from the far side home by the stone.
      -- (Husdan's five, 2026-12-26 08:40:36: dropped by the leader alone, and
      -- the four took the ship to Grom'gol.)
      if not (t.rows[c.key] and M.way(obs, t.rows[c.key]) and away(obs, t.rows[c.key])) then
        over(obs, c, t.say, "given up, another dungeon is the leader's now")
        return false
      end
      c.route = nil
      set(c, "home", obs, t.say, "given up, another dungeon is the leader's now: home by the stone")
    elseif not fresh and c.crossed and not ground.on() then   -- the leader says nothing more of it: a party again
      over(obs, c)
      return false
    end
  elseif not c then return false
  elseif t.key ~= c.key and not ground.on() and not (rawget(wb, "riding") and wb.riding()) then
    over(obs, c, t.say, "given up, another dungeon is ours now")
    return false
  end
  if not c.word then return false end
  local row = t.rows[c.key]
  local way = M.way(obs, row)
  if not way then over(obs, c) return false end
  ride.side, ride.allow = side(obs), true
  local aboard = rawget(wb, "riding") and wb.riding()
  local land = by_land(way)

  -- Where we are, for the leader.
  local at = "coming"
  if c.failed then at = "failed"
  elseif c.crossed then at = (obs.dead or obs.ghost) and "coming" or "crossed"
  elseif not aboard and not obs.dead and not obs.ghost and obs.map == row.outside.map and over_sea(obs, row, way) then at = "here" end
  if not c.said or obs.tick < c.said or obs.tick - c.said >= SAY then
    c.said = obs.tick
    if t.leading then
      for _, n in ipairs(t.names) do if n ~= t.leader then t.tell(n, "cross " .. c.key .. " " .. c.word) end end
    else t.tell(t.leader, "crossat " .. c.key .. " " .. at) end
  end

  -- One group from the inn on, not five who walk alone: whoever says where it
  -- is on this way is asked in, one at a time and every five seconds, as
  -- party.lua's form() does, which hears nobody on it. (The first Horde five
  -- from the world, 2026-12-26 15:22 to 15:39: a group only at the far end.)
  if t.leading and obs.tick % 20 == 0 and type(obs.party) == "table" then
    local with = {}
    for _, m in ipairs(obs.party) do with[string.lower(m.name or "")] = true end
    for _, n in ipairs(t.names) do
      local h = c.at[n]
      if n ~= t.leader and not with[n] and type(h) == "table" and (memory.now or 0) - (h.time or 0) < FRESH then
        wb.invite((string.gsub(n, "^%l", string.upper)))
        break
      end
    end
  end

  if t.leading then
    local missing, failed = {}, at == "failed" and t.leader or nil
    local want = c.word == "go" and "here" or "crossed"
    for _, n in ipairs(t.names) do
      local h = n == t.leader and { s = at, time = memory.now or 0 } or c.at[n]
      local s = type(h) == "table" and (memory.now or 0) - (h.time or 0) < FRESH and h.s or nil
      if s == "failed" then failed = n end
      if s ~= want then missing[#missing + 1] = n end
    end
    if (c.word == "on") and failed then
      set(c, "home", obs, t.say, failed .. "'s way ended before its end: all home by the stone")
    elseif c.word == "go" and #missing == 0 and c.sea then
      for _, n in ipairs(t.names) do if n ~= t.leader then t.tell(n, "cross " .. c.key .. " over") end end
      memory.sailed = c.key   -- so that a step away from the landing does not send us home again
      over(obs, c, t.say, "all five are over: on together " .. (ship_only(way) and "to the door" or "to where the guards begin"))
      return false
    elseif c.word == "go" and #missing == 0 then
      set(c, "on", obs, t.say, (land and "all are here" or "all are over") .. ": undressed from here on, released at once when dead, till we dress")
    elseif c.word == "on" and #missing == 0 then
      for _, n in ipairs(t.names) do if n ~= t.leader then t.tell(n, "cross " .. c.key .. " over") end end
      over(obs, c, t.say, land and "all five are inside and dressed" or "all five are over and dressed: on to the door together")
      return false
    elseif (c.word == "go" or c.word == "on") and at == want and (obs.tick - (c.since or obs.tick)) % 240 == 0 then   -- once a minute, as at a door
      t.say(obs, string.format("crossing: waiting for %s, %d minutes since \"%s\"", table.concat(missing, ", "), math.floor((obs.tick - c.since) / 240), c.word))
    end
  end
  memory.waited = obs.tick

  -- The stretch on the ground first: dead or alive the tick is its own.
  if ground.on() then
    if c.word == "home" and not c.stopped then c.stopped = true ground.stop("the leader's word: home") end
    if ground.step(obs) then return true end
    if ground.on() then return false end
  end
  if c.started and not c.crossed and not c.failed then
    local l = ground.last()
    if l then
      if l.done then c.crossed = true else c.failed = true t.say(obs, "crossing: the way ended, " .. tostring(l.why)) end
      keep(c)
    end
  end
  if aboard or c.route and not (obs.in_combat or obs.dead or obs.ghost) then
    local route = c.route
    if not route then return true end   -- aboard, and no route known: held till we are set down
    local got = ride.step(obs, route, walk)
    if got == "there" or got == "failed" then c.route = nil keep(c) end   -- failed: ride.lua rests half an hour, then again
    return true
  end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if on_ours(obs) then return false end   -- dressed, wherever we wait: the fight is ours too
  if t.rest(obs) then return true end

  if c.word == "home" then
    -- Home ourselves, and one of ours still over there: the word stands until
    -- all are home. (Ragdan's five, 2026-12-27 07:07:59: the leader home and
    -- three seconds later "go"; the mage, its cast not begun, stayed in
    -- Kargath, on the door's land, and would have been counted as over.)
    if t.leading and not away(obs, row) and obs.map ~= row.outside.map then
      for _, n in ipairs(t.names) do
        local h = n ~= t.leader and type(memory.heard) == "table" and memory.heard[n]
        if type(h) == "table" and type(h.time) == "number" and (memory.now or 0) - h.time < FRESH and (h.map == row.outside.map or h.map == row.map) then
          if (obs.tick - (c.since or obs.tick)) % 240 == 0 then t.say(obs, string.format("crossing: waiting for %s to come home, %d minutes", n, math.floor((obs.tick - c.since) / 240))) end
          return true
        end
      end
    end
    if not away(obs, row) then
      if t.leading and not land then   -- by land the only other way is the same one, dressed, into the guards: tried again after the shops
        if type(memory.cross_off) ~= "table" then memory.cross_off = {} end
        memory.cross_off[c.key] = true
      end
      over(obs, c, t.say, "home again")
      return false
    end
    if type(c.stone) == "number" and obs.tick >= c.stone and obs.tick - c.stone < CAST then return true end
    if obs.moving then wb.stop() return true end
    if rawget(wb, "mounted") and wb.mounted() then wb.dismount() return true end
    for _, i in ipairs(wb.items and wb.items() or obs.items or {}) do
      if i.entry == 6948 then c.stone = obs.tick wb.use_item(i.guid) return true end
    end
    return true
  end
  if not over_sea(obs, row, way) then
    if not c.route and not ride.resting(obs) then
      c.route = ride.route(obs, { map = row.outside.map, x = way.by.x, y = way.by.y })
      if c.route then keep(c) t.say(obs, "crossing: to the " .. c.route.name)
      elseif not c.no_ship then c.no_ship = true t.say(obs, string.format("crossing: no ship from here, map %d at %.0f %.0f", obs.map, obs.x, obs.y)) end
    end
    return true
  end
  if c.word == "on" and not c.crossed and not c.failed and not c.started then
    local d = land and row.outside.door or way.dress
    local ok, why = ground.start({ map = row.outside.map, x = d.x, y = d.y, z = d.z, bare = way.bare, into = land and row.map or nil,
                                   back = land and row.outside.meet or nil })
    if ok then c.started = true keep(c) else c.failed = true t.say(obs, "crossing: cannot set out, " .. tostring(why)) end
    return true
  end
  if obs.moving then wb.stop() end
  return true
end

return M
