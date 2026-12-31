-- Fishing: the lesson, the pole, a place at quiet water, and the line in it. One file for every policy.
--
--   local fishing = include("fishing")
--   fishing.guard(obs)        -- every tick, first of all: the weapon back in hand when a fight begins or the fishing is over
--
-- A hobby, for anybody with time to pass: near the inn, before a boat, while a group gathers. Nobody has to be
-- switched on, and it ends by itself.
--
--   if fishing.may(obs, o) and fishing.hobby(obs, o) then return end
--   fishing.stop(obs)         -- something better to do: the line is left, the weapon comes back
--   fishing.lesson(obs, o)    -- beforehand, on the way through a town: true while it fetches the first lesson and the pole,
--                                whichever is lacking and to be had within o.near; no fishing, and no ten minutes begun
--
-- o, all of it optional: near (yards, 60: how far to walk for the water, and for a teacher or a seller of poles),
-- left (seconds until we must be off), keep (copper not to be spent), safe(place) (false: not there). may is true once
-- water to fish in is known and the pole and the lesson are had or to be had near by; it looks a few points a tick,
-- so ask it every tick while the time is free. Ten minutes at a time (M.SPELL), then none for fifty (M.PAUSE).
-- Not to be asked where one is no guest: in a dungeon, a battleground, on the enemy's ground.
-- For a place known beforehand (world/docks.lua): spot ({ x, y, z, map, face, key }: straight to it, nothing is looked for),
-- calm (true: the town's own guards keep the peace, so nobody of the other side near by ends it; a blow does).
--
-- The fishermen, who are switched on, and that is kept over a restart:
--
--   fishing.input(text)       -- "fish on", "fish off", "fish now" (half an hour from this moment, whatever the clock says),
--                             -- and for anybody "fish look": looks round where it stands and logs the place or the water found
--   fishing.time(obs)         -- its hour? then the seconds left of it as well: every other hour, which one goes by the name
--   fishing.step(obs, o)      -- true when it used the tick. o.left: seconds left; o.keep: copper not to be spent; o.safe(p)
--   fishing.busy(obs)         -- the line is out, or the catch is being taken: nothing else may take the tick
--
-- What the server does (its public source): a fish bites at a moment of its own while the line lies, and is off again
-- some seconds later. Each one pulled in may teach, a lost one too, and up to a skill of 115 it always does. At the
-- water's own skill plus 95 none gets away any more: 25 in the first lands of each people, 75 in the towns and the
-- lands after, 150 in Hillsbrad and Redridge. Below that it is junk, the more the lower the skill. So one learns as
-- fast in a town as anywhere, and there nobody of the other side comes by.
local work = include("artisan_work")
local M = {}

local SKILL, POLES = 356, 20                            -- the skill line; the kind of weapon
local POLE, POLE_COST = 6256, 23
local FAR = 3500                                         -- yards to a teacher or a seller
local AROUND = 48                                        -- yards about such a one in which a place is looked for
local LESSONS = { [0] = { 0, 100 }, [75] = { 50, 500 }, [150] = { 125, 10000 } }     -- by the cap: from which skill, and the price
local FAILS = 3                                          -- refusals before a place is given up
local HAND, OFF = 15, 16
M.SPELL, M.PAUSE = 600, 3000                             -- seconds: a hobby lasts so long, and then not for so long
local NEAR = 60                                          -- yards one goes for a hobby
local CLEAR = 30                                         -- yards about us without an enemy

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function say(text) wb.log("fishing: " .. text) end

local function store()
  local s = memory.fishing
  if type(s) ~= "table" then
    s = {}
    memory.fishing = s
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.fishing) == "table" and k.fishing or {}
    s.on, s.hand, s.off, s.held, s.bought = k.on or nil, k.hand, k.off, k.held, k.bought
  end
  s.bad, s.later = s.bad or {}, s.later or {}            -- an older store may lack them
  s.stat = s.stat or { casts = 0, bites = 0, things = 0 }
  s.went, s.experience = s.went or {}, s.experience or {}   -- where this one has fished, and what it pulled in there
  return s
end
local function keep(s)
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  k.fishing = { on = s.on, bought = s.bought, hand = s.hand, off = s.off, held = s.held }
  if wb.keep then wb.keep(k) end
end

function M.on() return store().on == true end

function M.input(text)
  local to = type(text) == "string" and string.match(text, "^fish (%a+)$")
  if to ~= "on" and to ~= "off" and to ~= "now" and to ~= "look" then return false end
  local s = store()
  if to == "look" then s.survey = {} return true end
  s.on, s.now = to ~= "off" or nil, to == "now" or nil
  if to ~= "off" then s.bought, s.lost = nil, nil end
  if to == "off" then s.job, s.spot, s.till = nil, nil, nil end
  keep(s)
  say(to)
  return true
end

-- Announced, and no camera has had it yet: the trip is not broken off for the clock or for a lesson. A camera has had
-- it once a catch was landed from a line that was watched from the cast on (wb.watched, for a client that has it).
-- s.unseen: we waited in vain once; no more of that until a camera has come again.
local function awaited(s)
  return s.shown ~= nil and not s.seen and not s.unseen and rawget(wb, "watched") ~= nil
end

local turn
-- Two of them seldom fish at the same time, so somebody nearly always does. Waiting for a camera it may take the hour
-- that follows too, never more: then its own begins again.
function M.time(obs)
  local s = store()
  local mine, left = turn(obs, s)
  if mine and left >= 60 then s.wait = nil return mine, left end
  if not s.on or not obs.time or not awaited(s) then return mine, left end
  if not s.wait or obs.time < s.wait then s.wait = obs.time say("the time is over, but no camera has been here yet: on with it") end
  local waited = obs.time - s.wait
  if waited < 3600 - 60 then return true, 3600 - waited end
  s.unseen, s.wait = true, nil
  say(string.format("no camera came in %.0f s: not waited for again until one does", waited))
  return mine, left
end

turn = function(obs, s)
  if not s.on or not obs.time then return false end
  if s.now then s.till, s.now = obs.time + 1800, nil end
  if s.till and (obs.time >= s.till or s.till - obs.time > 1800) then s.till = nil end
  if s.till then return true, s.till - obs.time end
  local sum = 0
  for _, byte in ipairs({ string.byte(string.lower(wb.name or ""), 1, -1) }) do sum = sum + byte end
  return (math.floor(obs.time / 3600) + sum) % 2 == 0, 3600 - obs.time % 3600
end

-- The stream's camera is told (wb.show, for a client that has it) once a line lies in the water, and again each minute
-- while they go out from that place; taken back when the place is given up or it is over. Not on the way: a camera came
-- for Voknus, saw nothing but refused casts and was gone when the first line held, 40 s later (26 Dec).
local function show(obs, s)
  if not s.shown then s.seen = nil end
  if s.shown and obs.tick >= s.shown and obs.tick - s.shown < 240 then return end
  s.shown = obs.tick
  local f = rawget(wb, "show")
  if f then f("fishing", 120) end
end
local function hide(s)
  if not s.shown then return end
  s.shown = nil
  local f = rawget(wb, "show")
  if f then f() end
end

local function later(s, obs, key, minutes, why)
  s.later[key] = obs.tick + minutes * 240
  if why then say(key .. " put off for " .. minutes .. " minutes: " .. why) end
end
local function waits(s, obs, key)
  local at = s.later[key]
  return at ~= nil and obs.tick < at and at - obs.tick <= 240 * 240
end

local function level()
  for _, k in ipairs(wb.skills and wb.skills() or {}) do if k.id == SKILL then return k.value or 0, k.max or 75 end end
  return nil, 0
end

-- The spell of the rank we have. Read at every cast: a new rank takes the place of the old one, so the number of
-- spells known stays the same, and the server does not answer a cast of the old one.
local function fishing_spell()
  for _, sp in ipairs(wb.spellbook() or {}) do if sp.name == "Fishing" and not sp.passive then return sp.id end end
end

local function is_pole(item)
  local f = wb.item and wb.item(item.entry)
  return f ~= nil and f.class == 2 and f.subclass == POLES
end
local function hands(obs)
  local main, off, pole
  for _, i in ipairs(work.holdings(obs)) do
    if i.worn and i.slot == HAND then main = i elseif i.worn and i.slot == OFF then off = i end
    if not pole and is_pole(i) then pole = i end
  end
  return main, off, pole
end

-- ---------------------------------------------------------- pole and weapon

local survey
-- s.held: the pole took the weapon's place, and which that was is kept over a restart.
function M.guard(obs)
  local s = store()
  if s.survey then survey(obs, s) end
  local idle = not s.asked or obs.tick < s.asked or obs.tick - s.asked > 12
  if idle or obs.dead or obs.in_combat then hide(s) end
  if not s.held or obs.dead or obs.ghost then return end
  if not idle and not obs.in_combat then return end
  if s.back and obs.tick >= s.back and obs.tick - s.back < 8 then return end
  s.back = obs.tick
  local main, off = hands(obs)
  local held = {}
  for _, i in ipairs(work.holdings(obs)) do held[i.guid] = i end
  if s.hand and held[s.hand] and not (main and main.guid == s.hand) then wb.equip(s.hand, HAND) return end
  if s.off and held[s.off] and not (off and off.guid == s.off) then wb.equip(s.off, OFF) return end
  s.hand, s.off, s.held, s.back = nil, nil, nil, nil
  keep(s)
  say("the pole is put away, the weapon in hand")
end

-- True once the pole is in hand; nil while it is being taken up; false when it cannot be.
local function take_up(obs, s, main, off, pole)
  if main and main.guid == pole.guid then s.tries = nil return true end
  if s.up and obs.tick >= s.up and obs.tick - s.up < 8 then return nil end
  if off and obs.free_slots < 1 then return false end    -- the other hand's goes into the bags
  s.tries = (s.tries or 0) + 1
  if s.tries > 4 then s.tries = nil return false end
  if not s.held then
    s.hand, s.off, s.held = main and main.guid or nil, off and off.guid or nil, true
    keep(s)
  end
  s.up = obs.tick
  say("taking up the pole")
  wb.equip(pole.guid, HAND)
  return nil
end

-- ---------------------------------------------------------- teacher, seller

local function titled(entry)
  local c = wb.creature and wb.creature(entry)
  return c and string.find(c.subname or "", "Fishing", 1, true) ~= nil
end

-- any: a pole is a pole, whoever sells it; a lesson only from who teaches this.
local function nearest(obs, s, list, o, any)
  for _, p in ipairs(list or {}) do                      -- nearest first
    if (p.distance or 0) > (o.near or FAR) then return nil end
    if (any or titled(p.entry)) and not waits(s, obs, "trader " .. p.entry) and o.safe(p) then return p end
  end
end

-- One errand: { kind = "learn" | "buy", entry =, at = }. True while on it.
local function errand(obs, s, o)
  local job = s.job
  local unit
  for _, u in ipairs(obs.units or {}) do if u.entry == job.entry and not u.dead then unit = u break end end
  local function over(minutes, why) later(s, obs, "trader " .. job.entry, minutes, why) s.job = nil return true end
  if job.at.map ~= obs.map then s.job = nil return true end
  if obs.tick - job.since > 4800 or obs.tick < job.since then return over(60, "too long on the way") end
  if not unit or unit.distance > 4.5 then
    local how = work.go(obs, s, unit or job.at, unit and 4 or 6)
    if how == "stuck" then return over(60, "cannot get there") end
    if how == "there" and not unit then return over(30, "nobody there") end
    if how == "there" then wb.approach(unit.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if job.done then
    if obs.tick - job.done > 12 then s.job = nil end     -- what is lacking still is looked at anew
    return true
  end
  local list
  if job.kind == "learn" then list = wb.trainer_spells() else list = wb.vendor_items() end
  -- The client still has the list from the last time: what we may learn has changed since, so it is asked for anew.
  if not list or list.npc ~= unit.guid or not job.asked or obs.tick - job.asked < 6 then
    if not job.asked or obs.tick - job.asked > 24 then
      job.asks, job.asked = (job.asks or 0) + 1, obs.tick
      if job.asks > 3 then return over(60, "nothing shown") end
      if job.kind == "learn" then wb.trainer(unit.guid) else wb.vendor(unit.guid) end
    end
    return true
  end
  if job.kind == "learn" then
    for _, sp in ipairs(list.spells or {}) do
      if sp.state == "available" and (sp.cost or 0) <= (obs.money or 0) then
        say(string.format("learning %s for %dc", sp.name or sp.spell, sp.cost or 0))
        wb.learn(sp.spell)
        job.done = obs.tick
        return true
      end
    end
    return over(60, "no lesson for us")
  end
  for _, i in ipairs(list.items or {}) do
    if i.entry == POLE and (i.price or 0) <= (obs.money or 0) then
      say(string.format("buying a pole for %dc", i.price or 0))
      wb.buy(POLE, 1)
      s.bought = true
      keep(s)
      job.done = obs.tick
      return true
    end
  end
  return over(60, "no pole for us")
end

local function send(obs, s, kind, p, why)
  s.job = { kind = kind, entry = p.entry, at = { x = p.x, y = p.y, z = p.z, map = obs.map }, since = obs.tick }
  s.spot, s.water = nil, nil                             -- afterwards the water nearest to there
  say(string.format("%s: off to %s, %.0f yd", why, wb.creature_name and wb.creature_name(p.entry) or p.entry, p.distance or apart(obs, p)))
  return true
end

-- ---------------------------------------------------------- the place

-- How many of nine lines from p looking towards `a` would lie in water. They fall twelve to twenty-two yards ahead (what
-- the log said of 416 of them, 26 Dec; the server adds our own reach to its ten to twenty), up to 17 degrees aside. A
-- spot we do not see (the wall of a canal hides the water at its foot) the server swaps for one that we do, and that is
-- on the quay: "not here", 25 times of 32 in the Undercity.
local LINES = 9
local function lines(p, a)
  local n = 0
  local function lands(d, t)
    local x, y = p.x + math.cos(a + t) * d, p.y + math.sin(a + t) * d
    -- Water is only told for a point in it or at most a yard above, so it is felt for downwards, as far as the line
    -- goes out. The server asks for 0.75 yards of it and does not mind how far below us it lies.
    for down = 1, 20, 2.5 do
      local depth, top = wb.water(x, y, p.z - down)
      if type(depth) == "number" and depth > 0.75 and top <= p.z + 0.5 then
        return not wb.sight or wb.sight(p.x, p.y, p.z, x, y, top - 1) ~= false
      end
    end
    return false
  end
  if not lands(17, 0) then return 0 end                  -- most places are nowhere near water: one look is enough
  for _, d in ipairs({ 12, 17, 22 }) do
    for _, t in ipairs({ -0.3, 0, 0.3 }) do if lands(d, t) then n = n + 1 end end
  end
  return n
end

-- What a water is known by: its key (a place found by looking round, or read from the board), else the entry of its
-- pool, else where it lies. Never nil: a water with a key and no entry stopped the whole tick here, again and again
-- (Drahil, 28 and 29 Dec 2026: "attempt to concatenate a nil value", 29,910 times, standing still).
local function wkey(w) return tostring(w.key or w.entry or string.format("%.0f %.0f", w.x or 0, w.y or 0)) end

-- A few points a tick, from the middle outward: the first place from where every line would lie in water, else the best
-- of all. The place; nil while looking; false when there is none.
local function look(obs, s, water)
  local l = s.look
  local wk = wkey(water)
  if not l or l.entry ~= wk then l = { entry = wk, i = 0 } s.look = l end
  for _ = 1, 3 do
    local ring, turn = math.floor(l.i / 16) + 1, l.i % 16
    if ring * 4 > (water.around or AROUND) then s.look = nil return l.best or false end
    l.i = l.i + 1
    local x, y = water.x + math.cos(turn * math.pi / 8) * ring * 4, water.y + math.sin(turn * math.pi / 8) * ring * 4
    local px, py, pz = wb.walkable(x, y, water.z, 4)
    local p = px and { x = px, y = py, z = pz, map = obs.map }
    local key = p and string.format("%d:%d", math.floor(px / 3), math.floor(py / 3))
    if p and not waits(s, obs, "place " .. key) and not wb.water(px, py, pz) then
      for j = 0, 7 do
        local a = j * math.pi / 4
        local n = lines(p, a)
        if n > 0 and (not l.best or n > l.best.lines) then
          l.best = { x = px, y = py, z = pz, map = obs.map, face = a, key = key, fails = 0, lines = n }
          if n == LINES then s.look = nil return l.best end
        end
      end
    end
  end
  return nil
end

-- "fish look": the search as it is made at a water, from where we stand, and what water the client knows round about.
-- A few points a tick; walking on does not disturb it. The answer goes to the log.
survey = function(obs, s)
  local v = s.survey
  if not (wb.water and wb.walkable) or v.at and v.at.map ~= obs.map then s.survey = nil say("looked round: broken off") return end
  v.at = v.at or { entry = "look", x = obs.x, y = obs.y, z = obs.z, map = obs.map }
  v.eye = v.eye or { later = {} }
  v.ring, v.n, v.wet = v.ring or 1, v.n or 0, v.wet or 0
  if v.place == nil then v.place = look(obs, v.eye, v.at) end
  if v.ring * 4 <= AROUND + 20 then                      -- as far as a line from the last place would fall
    for turn = 0, 15 do
      v.n = v.n + 1
      local x, y = v.at.x + math.cos(turn * math.pi / 8) * v.ring * 4, v.at.y + math.sin(turn * math.pi / 8) * v.ring * 4
      for down = -5, 20, 2.5 do
        local depth, top = wb.water(x, y, v.at.z - down)
        if type(depth) == "number" then
          v.wet = v.wet + 1
          v.near = v.near or { far = v.ring * 4, x = x, y = y, depth = depth, down = v.at.z - top }
          break
        end
      end
    end
    v.ring = v.ring + 1
    return
  end
  if v.place == nil then return end
  s.survey = nil
  local p, w = v.place, v.near
  say(string.format("looked round from %.0f %.0f %.0f: %s; %s", v.at.x, v.at.y, v.at.z,
    p and string.format("a place %.0f yd off at %.0f %.0f %.0f", apart(v.at, p), p.x, p.y, p.z) or "no place to fish from",
    w and string.format("the nearest water %d yd off at %.0f %.0f, %.1f yd deep, %.1f yd below; water at %d of %d points", w.far, w.x, w.y, w.depth, w.down, v.wet, v.n)
      or string.format("no water the client knows within %d yd", AROUND + 20)))
end

local BOARD = "fishing"

-- Lower is better: a water another is standing at now, then one too hard for me yet, then one I have been to, then the
-- nearest. The board tells where the others have been; this one's own memory tells where it has been and what it pulled.
local function rank_less(a, b)
  for i = 1, 4 do if a[i] ~= b[i] then return a[i] < b[i] end end
  return false
end

-- What was caught, and where, goes on a board all the fishermen can read, so the
-- next one need not search: it takes a water already known to hold fish.
local function known_water(obs, s, o)
  if not wb.posters then return nil end
  local limit = o.near or FAR
  local skill = level() or 0
  local best, best_rank
  for _, name in ipairs(wb.posters(BOARD) or {}) do
    local note = {}
    if wb.posted then note = wb.posted(BOARD, name) or {} end
    local w = note.water
    if type(w) == "table" and w.key and w.map == obs.map      -- a note water of the old shape, without a key, is not taken: the round looks for one
      and not waits(s, obs, "water " .. (w.key or ""))
      and not (o.safe and not o.safe(w)) then
      local d = apart(obs, w)
      if d <= limit then
        local wk = w.key or ""
        local ex = s.experience[wk] and s.experience[wk][skill]
        local rank = {
          (name ~= (wb.name or "") and note.at and obs.time - note.at < M.SPELL) and 1 or 0,   -- another is standing there now
          (ex and ex.fish + ex.junk > 0 and ex.junk >= ex.fish) and 1 or 0,                    -- too hard for me here yet
          s.went[wk] and 1 or 0,                                                               -- this one has been here
          d,
        }
        if not best_rank or rank_less(rank, best_rank) then best, best_rank = w, rank end
      end
    end
  end
  return best
end

-- Water is found by the client's own sight of it, not by a list of creatures who stand beside it: wb.water tells for a
-- point in the water or at most a yard above it, felt for downwards from where one stands. A few points a tick as
-- `look` and `survey` do, the rings growing from where one is until water is found; where one moves, the search begins
-- anew. A water that is no good -- one waited out, or ground that is not safe -- is passed by and the search goes on.
-- Any water will do: a lake, a river, the sea, a harbour.
local function find_water(obs, s, o)
  if not (wb.water and wb.walkable) then return nil end
  local ws = s.wsearch
  if ws and ws.map ~= obs.map then ws = nil end
  if not ws or (ws.x - obs.x) ^ 2 + (ws.y - obs.y) ^ 2 > 400 then      -- moved more than 20 yd: look round anew
    ws = { map = obs.map, x = obs.x, y = obs.y, z = obs.z, i = 0 } s.wsearch = ws
  end
  if ws.found and not ws.found.key then ws.found = nil end              -- a water kept from before keys: dropped, and looked for anew (Voktok, 29 Dec: memory survives a reload)
  if ws.found and (waits(s, obs, "water " .. ws.found.key) or o.safe and not o.safe(ws.found)) then ws.found = nil end
  if ws.found then return ws.found end
  local known = known_water(obs, s, o)
  if known then ws.found = known return known end
  local limit = o.near or FAR
  for _ = 1, 3 do
    local ring, turn = math.floor(ws.i / 16) + 1, ws.i % 16
    if ring * 4 > limit then
      later(s, obs, "water", 20, "no water within " .. limit .. " yd")
      return nil
    end
    ws.i = ws.i + 1
    local x, y = ws.x + math.cos(turn * math.pi / 8) * ring * 4, ws.y + math.sin(turn * math.pi / 8) * ring * 4
    for down = 0, 20, 2.5 do
      local depth, top = wb.water(x, y, ws.z - down)
      if type(depth) == "number" then
        local key = string.format("%.0f %.0f", x, y)
        if not waits(s, obs, "water " .. key) then        -- a water waited out is passed by, as known_water passes it
          ws.found = { x = x, y = y, z = top or ws.z - down, map = obs.map, far = ring * 4, key = key }
          say(string.format("water %d yd off at %.0f %.0f, found by looking round", ring * 4, x, y))
          return ws.found
        end
        break
      end
    end
  end
  return nil
end

-- ---------------------------------------------------------- the line

local function taking(obs) return obs.loot ~= nil and (obs.loot.stage == "opening" or obs.loot.stage == "taking") end

function M.busy(obs)
  local s = memory.fishing
  if type(s) ~= "table" or not s.asked or obs.tick < s.asked or obs.tick - s.asked > 12 then return false end
  return (wb.bobber ~= nil and wb.bobber() ~= nil) or s.cast_at ~= nil or s.pulled ~= nil
end

-- What the bags have gained since the line went out.
local function gained(obs, s)
  local list = {}
  for entry, n in pairs(work.counts(obs)) do
    local more = n - ((s.had or {})[entry] or 0)
    if more > 0 then
      list[#list + 1] = more .. " " .. (wb.item_name and wb.item_name(entry) or entry)
      s.stat.things = s.stat.things + more
    end
  end
  table.sort(list)
  return #list > 0 and table.concat(list, ", ") or "nothing"
end

local function give_up(obs, s, why)
  later(s, obs, "place " .. s.spot.key, 60)
  say("another place: " .. why)
  s.spot = nil
  hide(s)
end

-- True while a line is out or its end is being seen to.
local function line(obs, s)
  local b = wb.bobber()
  if b then
    s.doing = "fishing"
    s.cast_at = nil
    if s.line ~= b.guid then
      s.line, s.out = b.guid, obs.tick
      if s.spot then s.spot.fails, s.spot.held = 0, true end
      if s.water then s.went[s.water.key or ""] = obs.tick end   -- this one has been to this water
      show(obs, s)
      say(string.format("the line is out, %.0f yd off", apart(obs, b)))
    end
    if b.bite and not s.pulled then
      s.stat.bites = s.stat.bites + 1
      s.pulled = obs.tick
      say(string.format("a bite after %.1f s, seen %.1f s late: pulled in", (obs.tick - s.out) / 4, b.bite_ago or 0))
      wb.use_object(b.guid)
    end
    return true
  end
  if s.pulled then
    if taking(obs) and obs.tick - s.pulled < 40 or obs.tick - s.pulled < 6 then return true end
    local skill, most = level()
    local caught = gained(obs, s)
    say(string.format("caught %s; skill %d of %d, line %d", caught, skill or 0, most, s.stat.casts))
    if s.water then
      local wk = s.water.key or ""
      local ex = s.experience
      local e = ex[wk]
      if not e then e = {} ex[wk] = e end
      local sk = skill or 0
      local rec = e[sk]
      if not rec then rec = { fish = 0, junk = 0 } e[sk] = rec end
      if caught == "nothing" then                     -- a fish that got away, or nothing at all: too hard for me here yet
        rec.junk = rec.junk + 1
        -- And this water is left alone for a while; not a listed place (docks.lua, whose water has the place's own key).
        if not (s.spot and s.spot.key == wk) then later(s, obs, "water " .. wk, 60, "nothing caught there") end
      else
        rec.fish = rec.fish + 1
      end
      if wb.post then                                 -- this water and its catch go on the board for the next fisherman
        wb.post(BOARD, { water = { x = s.water.x, y = s.water.y, z = s.water.z, map = s.water.map, key = s.water.key }, caught = caught, at = obs.time })
      end
    end
    s.pulled, s.line = nil, nil
    if s.watched then
      if not s.seen then say(string.format("a camera has had it%s", s.wait and string.format(", %.0f s over the time", (obs.time or s.wait) - s.wait) or "")) end
      s.seen, s.unseen = true, nil
    end
    return false
  end
  if s.line then
    s.line = nil
    say("the line came in without a bite")
    return false
  end
  if s.cast_at then
    if obs.tick - s.cast_at < 8 and obs.tick >= s.cast_at then return true end
    local why = "no line in the water"
    for _, p in ipairs(obs.presses or {}) do
      if p.spell == s.cast and p.stage == "failed" and (p.age or 0) < 4 then
        why = p.reason_name
        if not why or why == "" then why = "reason " .. tostring(p.reason) end       -- one the client has no name for
      end
    end
    s.cast_at = nil
    if s.spot then
      s.spot.fails = s.spot.fails + 1
      say(string.format("cast %d refused: %s", s.spot.fails, why))
      if s.spot.fails >= FAILS then give_up(obs, s, why) end
    end
  end
  return false
end

-- calm: nobody is counted, a blow ends it. In a neutral town every one of the other side is "hostile" (31 Dec: 55 of each
-- side in Booty Bay), and so are their pets, which are no players: a warlock's hound by the teacher sent them off again.
local function enemy(obs, calm)
  if calm then return nil end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile == true and not u.dead and (u.distance or 99) <= CLEAR and (u.is_player or (u.level or 0) < 0 or (u.level or 0) > (obs.level or 1) - 10) then return u end
  end
end

local function work_line(obs, s, o)
  if obs.dead or obs.ghost or obs.in_combat then return false end
  if not (wb.bobber and wb.water and wb.walkable and wb.sellers and wb.services) then return false end
  o = o or {}
  o.safe = o.safe or function() return true end
  -- From the one kind of fishing to the other: another water.
  if (s.hobbies or false) ~= (o.near ~= nil) then s.hobbies, s.job, s.spot, s.water, s.look = o.near ~= nil or nil, nil, nil, nil, nil end
  local gap = s.asked and obs.tick - s.asked
  if gap and (gap > 12 or gap < 0) then s.cast_at, s.pulled, s.line, s.look = nil, nil, nil, nil end   -- something else came between
  s.asked = obs.tick
  if line(obs, s) then return true end
  local function done() s.asked = nil return false end     -- nothing for us now: the weapon comes back
  if (o.left or 3600) < 60 or enemy(obs, o.calm) then return done() end
  if s.job then s.doing = "errand" return errand(obs, s, o) end

  -- The lesson, then the pole.
  local spare = (obs.money or 0) - (o.keep or 0)
  local skill, most = level()
  local main, off, pole = hands(obs)
  -- Nothing is paid for where there is no water to fish in: Merbel learnt it in Ironforge, with none in reach.
  if (not skill or not pole) and not o.water and (waits(s, obs, "water") or not find_water(obs, s, o)) then return done() end
  local lesson = LESSONS[most]
  if lesson and (skill or 0) >= lesson[1] and (not skill or skill >= most) and not waits(s, obs, "a lesson") and not awaited(s) then
    -- The first one is next to nothing: savings do not hold it up.
    local p = (skill and spare or obs.money or 0) >= lesson[2] and nearest(obs, s, wb.services(0x40, 0, 60), o)
    if p then return send(obs, s, "learn", p, skill and "the next rank" or "the first lesson") end
    later(s, obs, "a lesson", 20)
  end
  if not skill then return done() end
  if not pole then
    if waits(s, obs, "a pole") then return done() end
    -- Never sold (keep.lua), so one that is gone is a fault: no other is bought until a person says "fish on" or "fish now".
    if s.bought then
      if not s.lost then s.lost = true say("the one pole we bought is gone: no other is bought until 'fish on' or 'fish now' is said") end
      return done()
    end
    local p = (obs.money or 0) >= POLE_COST and obs.free_slots > 0 and nearest(obs, s, wb.sellers(POLE, 30), o, true)
    if p then return send(obs, s, "buy", p, "a pole") end
    later(s, obs, "a pole", 20, "no seller near, no money or no room")
    return done()
  end
  -- A walk to a trader is finished first (errands.lua gives one up by itself). With the bags full it is waited for:
  -- the trader took one thing, a slot was free, and we were back at the lake for one more fish (Voktok, 26 Dec, six
  -- times in twenty minutes).
  local errand_on = type(memory.errands) == "table" and memory.errands.job ~= nil
  if errand_on then
    if s.full then s.full = "selling" end
    return done()
  end
  if obs.free_slots < 1 and not waits(s, obs, "the catch") then
    later(s, obs, "the catch", 20, "the bags are full")
    s.full = "full"
  end
  if s.full == "full" and waits(s, obs, "the catch") then return done() end
  s.full = nil
  if obs.free_slots < 1 then return done() end

  -- The water, then a place at it.
  local spot = s.spot
  if spot and spot.map ~= obs.map then s.spot, spot = nil, nil end       -- a place that takes the line is kept
  if not spot then
    if s.water and (s.water.map ~= obs.map or waits(s, obs, "water " .. wkey(s.water))) then s.water = nil end
    if not s.water and o.water then
      if waits(s, obs, "water " .. wkey(o.water)) then return done() end      -- looked all round already
      s.water = o.water
    elseif not s.water then
      if waits(s, obs, "water") then return done() end
      s.water = find_water(obs, s, o)
      if not s.water then return done() end
      say(string.format("to the water %.0f yd off at %.0f %.0f, found by looking round", apart(obs, s.water), s.water.x, s.water.y))
    end
    s.doing = "to the water"
    if apart(obs, s.water) > AROUND then
      if work.go(obs, s, s.water, 8) == "stuck" then later(s, obs, "water " .. wkey(s.water), 60, "cannot get there") s.water = nil end
      return true
    end
    if obs.moving then wb.stop() return true end
    local p = o.spot
    if p and waits(s, obs, "place " .. p.key) then p = nil end
    p = p or look(obs, s, s.water)
    if p == false then later(s, obs, "water " .. wkey(s.water), 60, "no place to fish from") s.water = nil return true end
    if not p then return true end
    s.spot = p
    say(string.format("a place %.0f yd off at %.0f %.0f %.0f, %d of %d lines would lie in water", apart(obs, p), p.x, p.y, p.z, p.lines or LINES, LINES))
    return true
  end
  s.doing = "to the place"
  if apart(obs, spot) > 1.5 then
    local how = work.go(obs, s, spot, 1.2)
    if how == "stuck" then give_up(obs, s, "cannot get there") return true end
    if how ~= "there" then return true end
  end
  if obs.moving then wb.stop() return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if work.in_form(obs, s) then return true end           -- no cat holds a pole (Fonmir, 26 Dec: 21 casts, all refused)
  local up = take_up(obs, s, main, off, pole)
  if up == false then later(s, obs, "a pole", 20, "it cannot be taken up") return done() end
  if not up then return true end
  if waits(s, obs, "a pole") then return done() end
  local turn = math.abs((obs.facing or 0) - spot.face) % (2 * math.pi)
  if math.min(turn, 2 * math.pi - turn) > 0.1 and spot.turned ~= obs.tick - 1 then
    spot.turned = obs.tick
    wb.face(spot.face)
    return true
  end
  s.cast = fishing_spell()
  if not s.cast then return done() end
  if spot.held then show(obs, s) end
  local watched = rawget(wb, "watched")
  s.watched = watched ~= nil and watched() ~= nil or nil
  s.had, s.cast_at = work.counts(obs), obs.tick
  s.stat.casts = s.stat.casts + 1
  s.doing = "fishing"
  if s.stat.casts == 1 or s.stat.casts % 20 == 0 then
    say(string.format("cast %d, skill %d: %d bites, %d things so far", s.stat.casts, skill, s.stat.bites, s.stat.things))
  end
  wb.cast(s.cast)
  return true
end

-- For a fisherman: true when it used the tick.
function M.step(obs, o)
  local s = store()
  if not s.on then return false end
  o = o or {}
  o.near = nil
  return work_line(obs, s, o)
end

-- ---------------------------------------------------------- a hobby

local function hobby_store(obs)
  local s = store()
  local h = type(s.hobby) == "table" and s.hobby or {}
  s.hobby = h
  if h.at and (h.at.map ~= obs.map or obs.tick < (h.tick or 0)) then h.at, h.spot, h.none = nil, nil, nil end
  h.tick = obs.tick
  return s, h
end

-- Copper for what is lacking of the lesson and the pole; 0 with both.
function M.cost(obs)
  local _, _, pole = hands(obs)
  return (level() and 0 or LESSONS[0][2]) + (pole and 0 or POLE_COST)
end
-- The pause after a hobby: still on? And begun now, for one whose hour came to nothing.
function M.pausing(obs)
  local _, h = hobby_store(obs)
  return h.rest ~= nil and obs.time < h.rest and h.rest - obs.time <= M.PAUSE
end
function M.pause(obs)
  local _, h = hobby_store(obs)
  if not M.pausing(obs) then h.rest = obs.time + M.PAUSE end
end
-- A place given up a while ago (three casts refused, or no way to it).
function M.shut(obs, key)
  local s = store()
  return waits(s, obs, "place " .. key) or waits(s, obs, "water " .. key)
end
M.POLE = POLE

-- Whether there is water to fish in within o.near, and pole and lesson had or to be had there.
function M.may(obs, o)
  o = o or {}
  if obs.dead or obs.ghost or obs.in_combat or not obs.time then return false end
  if not (wb.bobber and wb.water and wb.walkable and wb.sellers and wb.services) then return false end
  local s, h = hobby_store(obs)
  local near = o.near or NEAR
  if M.pausing(obs) then return false end
  if h.till and (obs.time >= h.till or h.till - obs.time > M.SPELL) then
    h.till, h.at, h.spot, h.rest = nil, nil, nil, obs.time + M.PAUSE
    say("enough for now")
    return false
  end
  if (o.left or 3600) < 60 or obs.free_slots < 2 or enemy(obs, o.calm) then return false end
  if h.till then return true end                         -- at it
  if o.spot and not (h.spot and h.spot.key == o.spot.key) then
    h.at, h.spot, h.none, h.able = { key = o.spot.key, x = o.spot.x, y = o.spot.y, z = o.spot.z, map = o.spot.map }, o.spot, nil, nil
  end
  if h.at and apart(obs, h.at) > near then h.at, h.spot, h.none = nil, nil, nil end          -- moved on: looked at anew
  if h.none then return false end
  if not h.spot then
    if obs.moving then return false end                  -- about where one stands idle, not on the way through
    h.at = h.at or { entry = "here", x = obs.x, y = obs.y, z = obs.z, map = obs.map, around = near }
    local p = look(obs, s, h.at)
    if p == false then h.none = true say(string.format("no place to fish from within %d yd of here", near)) return false end
    if not p or o.safe and not o.safe(p) then return false end
    h.spot = p
  end
  -- The rest once in ten seconds: it goes through lists.
  if h.able == nil or h.asked == nil or obs.tick - h.asked >= 40 or obs.tick < h.asked then
    h.asked = obs.tick
    local reach = { near = near, safe = o.safe or function() return true end }
    local _, _, pole = hands(obs)
    local skill = level()
    local money, cost = obs.money or 0, M.cost(obs)
    h.able = (cost == 0 or money - (o.keep or 0) >= cost) and
             (skill ~= nil or nearest(obs, s, wb.services(0x40, 0, 60), reach) ~= nil) and
             (pole ~= nil or nearest(obs, s, wb.sellers(POLE, 30), reach, true) ~= nil)
  end
  return h.able
end

-- True when it used the tick. After may() has said yes.
function M.hobby(obs, o)
  local s, h = hobby_store(obs)
  if not h.at or not obs.time then return false end
  o = o or {}
  if not h.till then
    h.till = obs.time + M.SPELL
    say("some fishing to pass the time")
  end
  -- What is not had by now is not had: no going round and round for it.
  local used = work_line(obs, s, { near = o.near or NEAR, left = math.min(o.left or 3600, h.till - obs.time + 60), keep = o.keep, safe = o.safe, calm = o.calm, water = h.at, spot = h.spot })
  if not used and not obs.in_combat then h.till, h.at, h.spot, h.able, h.rest = nil, nil, nil, nil, obs.time + M.PAUSE end
  return used
end

function M.stop(obs)
  local s = memory.fishing
  if type(s) ~= "table" then return end
  if s.hobbies then s.job, s.spot, s.water, s.hobbies = nil, nil, nil, nil end
  s.asked, s.cast_at, s.pulled, s.line = nil, nil, nil, nil
  if type(s.hobby) == "table" then s.hobby.till, s.hobby.spot, s.hobby.at = nil, nil, nil end
end

-- The first lesson and the pole for one who will have time to fish where neither is to be had (a meeting place on a
-- pier). Each by itself: a teacher may stand here and the seller where the waiting is done. Of a purse with `keep` taken off.
function M.lesson(obs, o)
  if obs.dead or obs.ghost or obs.in_combat then return false end
  if not (wb.bobber and wb.sellers and wb.services) or wb.bobber() then return false end
  local s = store()
  if s.on then return false end                          -- a fisherman sees to its own
  o = o or {}
  local reach = { near = o.near or NEAR, safe = o.safe or function() return true end }
  if s.job and s.hobbies then return errand(obs, s, reach) end
  local _, _, pole = hands(obs)
  local skill = level()
  if skill and pole then return false end
  -- The search once in ten seconds: it goes through lists.
  if s.fetch and obs.tick >= s.fetch and obs.tick - s.fetch < 40 then return false end
  local spare = (obs.money or 0) - (o.keep or 0)
  local kind, p, why
  if not skill and spare >= LESSONS[0][2] then
    kind, why, p = "learn", "the first lesson", nearest(obs, s, wb.services(0x40, 0, 60), reach)
  end
  if not p and not pole and not s.bought and spare >= POLE_COST and obs.free_slots > 0 then
    kind, why, p = "buy", "a pole", nearest(obs, s, wb.sellers(POLE, 30), reach, true)
  end
  if not p then s.fetch = obs.tick return false end
  s.fetch, s.hobbies = nil, true
  return send(obs, s, kind, p, why)
end

return M
