-- A Horde five over the sea to the Deadmines (crossing.lua): each by the ship,
-- all wait for the last, undressed over the stretch, together again; one whose
-- way ends early, and all go home by the stone. Five members, each with its
-- own memory and modules, their words passed on; the ride and the walk on the
-- ground are stubs that say what the real ones say.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NAMES = { "husdan", "berbel", "berzin", "desfay", "bertok" }
local rows = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances
local real_ride = assert(loadfile(BRAINS .. "/world/ride.lua"))
local five, mail, clock
local function member(name)
  local m = { name = name, memory = {}, said = {}, kept = {}, stones = 0, got = "waiting", way = nil, combat = false, race = 2,
              pos = { map = 1, x = 1300, y = -4600, z = 20 } }
  local inc = {}
  local function load(m2)
    inc = {}
    local function mod(n)
      if inc[n] then return inc[n] end
      if n == "enemy_ground" then
        inc[n] = { on = function() return m2.way ~= nil end, start = function(w) if m2.way then return false, "on" end m2.way = w m2.last = nil return true end,
                   stop = function(why) if m2.way then m2.ending = why end end, last = function() return m2.last end,
                   step = function() if m2.ending then m2.last = { done = m2.ending == "done", why = m2.ending } m2.way, m2.ending = nil, nil return false end return true end }
      elseif n == "world/ride" then
        inc[n] = real_ride()
        inc[n].step = function() if m2.got == "there" then m2.pos = { map = 0, x = -12441, y = 215, z = 31 } m2.got = "waiting" return "there" end return m2.got end
      elseif n == "field" then inc[n] = assert(loadfile(BRAINS .. "/dungeon/field.lua"))()
      else error("include " .. n) end
      return inc[n]
    end
    include = mod
    m2.C = assert(loadfile(BRAINS .. "/dungeon/crossing.lua"))()
  end
  m.load = load
  function m.as(f, ...)
    local was_memory, was_wb = memory, wb   -- a word passed on inside another's tick
    memory = m.memory
    memory.now = clock / 4
    wb = { home = function() return HOME end, name = m.name, log = function() end, invite = function(n) m.invited = m.invited or {} m.invited[#m.invited + 1] = n end, transports = function() return {} end, board = 1, alight = 1, riding = function() return nil end,
           keep = function(k) m.kept = k end, kept = function() return m.kept end, stop = function() end, move_to = function() return true end,
           use_item = function() m.stones = m.stones + 1 m.pos = { map = 1, x = -409, y = -2645, z = 96 } end, items = function() return { { entry = 6948, guid = "stone" } } end }
    local r, why = f(...)
    memory, wb = was_memory or memory, was_wb or wb
    return r, why
  end
  m.as(load, m)
  return m
end
local function ours() local l = {} for i, n in ipairs(NAMES) do l[i] = { guid = "G" .. i, name = n } end return l end
local function obs(m) return { guid = "me", party = m.party or ours(), units = m.units or {}, tick = clock, time = clock / 4, map = m.pos.map, x = m.pos.x, y = m.pos.y, z = m.pos.z, race = m.race, moving = false, in_combat = m.combat, dead = m.dead or false, ghost = false } end
local function round(n)
  for _ = 1, n do
    clock = clock + 1
    for i, m in ipairs(five) do
      if not m.off then
      m.held = m.as(m.C.step, obs(m), { rows = rows, key = KEY or "dm", leading = i == 1, leader = NAMES[1], names = NAMES, rest = function() return false end,
        say = function(_, t) m.said[#m.said + 1] = t end,
        tell = function(to, text) for _, o in ipairs(five) do if o.name == to and not o.off then o.as(o.C.heard, m.name, text, NAMES[1], rows) end end end })
      end
    end
  end
end
local function word(i) local c = five[i or 1].memory.crossing return c and c.word end
local function fresh() clock, five = 1000, {} for i, n in ipairs(NAMES) do five[i] = member(n) end end
local function begin() local m = five[1] return m.as(m.C.begin, obs(m), "dm", rows.dm, function(_, t) m.said[#m.said + 1] = t end) end

fresh()
five[1].race = 1
expect(begin() == false, "an Alliance leader: no ship for this door", "")
fresh()
expect(begin() == true and word() == "go", "a Horde leader in Orgrimmar: begun", word())
round(25)
expect(word(5) == "go" and five[5].held, "the word reaches all, each to the ship", word(5))
expect(not five[1].invited, "a group already: nobody is asked in", table.concat(five[1].invited or {}, " "))
-- No group at the inn: each heard on the way is asked in, one at a time, and one who is silent is not.
do
  fresh() begin()
  five[1].party, five[4].off = {}, true
  round(45)
  expect(table.concat(five[1].invited or {}, " ") == "Berbel Berbel", "no group yet: the first one heard is asked in, every five seconds", table.concat(five[1].invited or {}, " "))
  five[1].invited, five[1].party = nil, { { guid = "G2", name = "Berbel" }, { guid = "G3", name = "Berzin" } }
  round(40)
  expect(table.concat(five[1].invited or {}, " ") == "Bertok Bertok", "then the next; the silent one is passed over", table.concat(five[1].invited or {}, " "))
  expect(not five[2].invited, "only the leader asks", "")
  fresh() begin() round(25)
end
for i = 1, 4 do five[i].got = "there" end
round(2000)
expect(word() == "go" and not five[1].way, "one still on the way: the four wait on the far side, eight minutes and more", word())
expect(string.find(table.concat(five[1].said, "|"), "waiting for bertok", 1, true), "and the leader says for whom", table.concat(five[1].said, "|"))
five[5].got = "there"
round(60)
local all = true for _, m in ipairs(five) do all = all and m.way ~= nil and m.way.bare ~= nil and m.way.map == 0 end
expect(word() == "on" and all, "the last one over: all set out undressed", word())
-- A restart of one in the middle: its way is kept by enemy_ground, the rest here.
five[3].memory = {} five[3].as(five[3].load, five[3])
round(30)
expect(word(3) == "on" and five[3].way ~= nil, "one restarted on the way: still on it", word(3))
for i = 1, 5 do if i ~= 2 then five[i].ending = "done" five[i].pos = { map = 0, x = -11196, y = 258, z = 31 } end end
round(100)
expect(word() == "on" and five[1].held and not five[1].way, "four there, one not: they wait where they dressed", word())
five[2].ending = "done"
round(60)
local out = true for _, m in ipairs(five) do out = out and m.memory.crossing == nil and m.held == false end
expect(out, "all there: a party on foot again, the tick is its own", tostring(word()) .. " " .. tostring(word(2)))
expect(begin() == false, "on the far side already: no second ship", "")

fresh() begin() round(25) for _, m in ipairs(five) do m.got = "there" end round(60)
five[4].ending = "Robe broke"
round(60)
for _, m in ipairs(five) do if m.stones == 0 then out = false end end
local home = true for _, m in ipairs(five) do home = home and m.stones == 1 and m.memory.crossing == nil end
expect(home, "one whose way ends early: all dress and go home by the stone, once each", five[1].stones .. five[4].stones .. " " .. tostring(word(4)))
expect(begin() == false, "and the leader does not set out for it again", "")

fresh() begin() round(25)
five[2].combat = true round(1)
expect(five[2].held == false, "struck on the way to the ship: the tick is the party's", "")
five[2].combat, five[2].dead = false, true round(1)
expect(five[2].held == false, "dead there: the party's too", "")

local row = { across = rows.dm.across, outside = rows.dm.outside }
five[1].as(five[1].C.fit, { race = 1 }, row)
expect(row.hearth_out == nil, "the Alliance leaves the Deadmines on foot, as before", "")
five[1].as(five[1].C.fit, { race = 2 }, row)
expect(type(row.hearth_out) == "table" and row.hearth_out.above == -1000, "the Horde by the stone", "")
-- The leader is given another dungeon (Husdan's five, 2026-12-26 08:40:36): dropped by all, not by the leader alone.
fresh() begin() round(25) KEY = "gnomer" round(400)
local none = true for _, m in ipairs(five) do none = none and m.memory.crossing == nil and m.held == false and m.stones == 0 end
expect(none, "another dungeon before the ship: all five drop the way", tostring(word(1)) .. " " .. tostring(word(2)))
KEY = nil
fresh() begin() round(25) five[2].got = "there" round(60) KEY = "gnomer" round(400)
expect(five[2].stones == 1 and five[2].memory.crossing == nil and five[3].stones == 0 and five[3].memory.crossing == nil,
       "one over already: home by the stone, the others where they are", tostring(five[2].stones) .. " " .. tostring(word(2)) .. " " .. tostring(word(3)))
KEY = nil
fresh() begin() round(25)
-- One over with a creature behind (Husdan's five, 2026-12-26 09:30:32): those who are over and dressed fight it too.
fresh() begin() round(25) for _, m in ipairs(five) do m.got = "there" end round(60)
for i = 1, 4 do five[i].ending = "done" end
round(100)
expect(five[1].held and five[4].held and five[5].way ~= nil, "four over, one still on the way: they wait", tostring(five[1].held))
five[1].units = { { guid = "B", hostile = true, unit_flags = 0x80000, target = "G5", health = 100, distance = 27, x = 0, y = 0, z = 0 } }
round(1)
expect(five[1].held == false and five[2].held, "it bites the last of us within the leader's view: the leader's tick is a fighter's; who sees nothing waits", tostring(five[1].held) .. " " .. tostring(five[2].held))
five[1].units[1].target = "SOMEBODY" round(1)
expect(five[1].held, "on somebody else: none of ours", tostring(five[1].held))
five[1].units[1].target, five[1].units[1].unit_flags = "G5", 0 round(1)
expect(five[1].held, "only looking: none of ours", tostring(five[1].held))
five[1].units = nil
five[1].memory = {} five[1].as(five[1].load, five[1])
local went, err = pcall(round, 300)
expect(went and word() == "on" and five[1].held, "the leader restarted while waiting on the far side: it waits on, no error", tostring(err))
five[1].memory.crossing = "x"
expect(pcall(round, 1), "memory.crossing of another shape: no error", "")

-- By land (the Alliance to Ragefire Chasm): no ship; together to where we undress, on to the door and through it, dressed inside.
do
  local bare = rows.rfc.across.alliance.bare
  local function at(m, p) m.pos = p end
  local function begin_rfc() local m = five[1] return m.as(m.C.begin, obs(m), "rfc", rows.rfc, function(_, t) m.said[#m.said + 1] = t end) end
  local function first() local m = five[1] return m.as(m.C.first, obs(m), rows.rfc) end
  KEY = "rfc"
  fresh() for _, m in ipairs(five) do m.race = 1 at(m, { map = 1, x = -956, y = -3754, z = 5 }) end
  expect(begin_rfc() == false and first() == bare, "in Ratchet: not begun, the party walks to where we undress", tostring(word()))
  expect(five[1].as(five[1].C.beyond, obs(five[1]), rows.rfc) == false, "in Ratchet: the shops are open", "")
  five[1].race = 2
  expect(begin_rfc() == false and first() == nil, "a Horde leader: walks to its own city's door as before", "")
  five[1].race = 1
  for i, m in ipairs(five) do at(m, { map = 1, x = bare.x - i, y = bare.y, z = bare.z }) end
  expect(begin_rfc() == true and word() == "go", "there: the word is given", word())
  round(60)
  local all = true
  for _, m in ipairs(five) do all = all and m.way ~= nil and m.way.into == 389 and m.way.x == 1818 and m.way.map == 1 and m.way.bare == bare and m.way.back ~= nil end
  expect(word() == "on" and all, "all five set out undressed for the door and through it", tostring(word()))
  for i = 1, 4 do five[i].ending = "done" at(five[i], { map = 389, x = 2, y = 0, z = -16 }) end
  round(100)
  expect(word() == "on" and five[1].held, "four inside: they wait there for the fifth", tostring(word()))
  five[5].ending = "done" at(five[5], { map = 389, x = 2, y = 0, z = -16 })
  round(60)
  local out = true for _, m in ipairs(five) do out = out and m.memory.crossing == nil and m.held == false and m.stones == 0 end
  expect(out, "all five inside: a party again, and nobody went home", tostring(word()))
  local row = { across = rows.rfc.across, outside = rows.rfc.outside }
  five[1].as(five[1].C.fit, { race = 1 }, row)
  expect(type(row.hearth_out) == "table", "the Alliance leaves by the stone", "")
  -- One whose way ends early: all home, and the leader may set out again after the shops.
  fresh() for i, m in ipairs(five) do m.race = 1 at(m, { map = 1, x = bare.x - i, y = bare.y, z = bare.z }) end
  begin_rfc() round(60)
  for i, m in ipairs(five) do at(m, { map = 1, x = 1500, y = -4390, z = 20 }) end
  five[4].ending = "Robe broke"
  round(120)
  local home = true for _, m in ipairs(five) do home = home and m.stones == 1 and m.memory.crossing == nil end
  expect(home and first() == bare, "one whose way ends early: all home by the stone, and it is tried again from there", five[1].stones .. five[4].stones .. " " .. tostring(word()))
  KEY = nil
end
-- A sea, then guards up to the door (the Horde to the Stockade): the ship, a party again on foot, then undressed and through the door.
do
  local way = rows.stocks.across.horde
  local bare = way.bare
  local function m1(f, ...) return five[1].as(five[1].C[f], ...) end
  local function begin_st() local m = five[1] return m.as(m.C.begin, obs(m), "stocks", rows.stocks, function(_, t) m.said[#m.said + 1] = t end) end
  local function all(f) for _, m in ipairs(five) do if not f(m) then return false end end return true end
  local function put(p) for i, m in ipairs(five) do m.pos = { map = p.map, x = p.x - i, y = p.y, z = p.z } end end
  local function gone(m) return m.memory.crossing == nil and m.held == false end
  KEY = "stocks"
  fresh() five[1].race = 1
  expect(begin_st() == false and m1("first", obs(five[1]), rows.stocks) == nil, "the Alliance: to its own city's door as before", tostring(word()))
  fresh()
  expect(m1("first", obs(five[1]), rows.stocks) == nil and begin_st() == true and word() == "go", "in Orgrimmar: to the ship", tostring(word()))
  round(60)
  expect(word() == "go" and all(function(m) return m.memory.crossing and m.memory.crossing.route and not m.way end), "each to the ship, dressed", tostring(word()))
  for i = 1, 4 do five[i].got = "there" end
  round(100)
  expect(word() == "go" and not five[1].way, "one still on this side: they wait", tostring(word()))
  five[5].got = "there"
  round(60)
  expect(all(gone) and all(function(m) return m.way == nil and m.stones == 0 end), "all over: a party again, dressed, nobody sent home", tostring(word()) .. " " .. tostring(word(3)))
  expect(begin_st() == false and m1("first", obs(five[1]), rows.stocks) == bare, "and together on foot to where the guards begin", tostring(word()))
  five[1].pos.x = five[1].pos.x - 80   -- round Grom'gol's tower: farther from it than the landing
  expect(begin_st() == false, "a step away from the landing: no stone", tostring(word()))
  put({ map = 0, x = bare.x, y = bare.y, z = bare.z })
  expect(begin_st() == true and word() == "go", "there: the word is given", tostring(word()))
  round(60)
  expect(word() == "on" and all(function(m) return m.way and m.way.into == 34 and m.way.map == 0 and m.way.bare == bare end), "all five undressed, for the door and through it", tostring(word()))
  put({ map = 34, x = 50, y = 1, z = -20 }) for _, m in ipairs(five) do m.ending = "done" end
  round(60)
  expect(all(gone) and all(function(m) return m.stones == 0 end), "all inside: a party again", tostring(word()))
  -- One whose way ends early: home by the stone, and from there with the ship again.
  fresh() put({ map = 0, x = bare.x, y = bare.y, z = bare.z }) begin_st() round(60)
  five[4].ending = "Robe broke"
  round(120)
  expect(all(function(m) return m.stones == 1 and m.memory.crossing == nil end), "one whose way ends early: all home by the stone, once each", five[1].stones .. five[4].stones .. " " .. tostring(word(4)))
  expect(begin_st() == true and word() == "go" and five[1].memory.crossing.sea, "and it is tried again, by the ship", tostring(word()))
  -- On the door's land by another way, farther off than the ship's landing (Uldaman).
  fresh() put({ map = 0, x = -6151, y = -2966, z = 210 })
  expect(begin_st() == false, "Uldaman, and nothing known of where the stone takes us: on foot", tostring(word()))
  HOME = 1
  expect(begin_st() == true and word() == "home", "Uldaman, at home over the sea: home by the stone first", tostring(word()))
  round(120)
  expect(all(function(m) return m.stones == 1 and m.memory.crossing == nil end), "all five, once each", five[1].stones .. five[5].stones .. " " .. tostring(word(5)))
  expect(begin_st() == true and word() == "go", "and from there to the ship", tostring(word()))
  -- One whose stone has not begun when the leader is home: the word stands for it (Ragtok in Kargath, 2026-12-27 07:07:59).
  fresh() put({ map = 0, x = -6655, y = -2549, z = 245 }) begin_st()
  local function hear() for _, m in ipairs(five) do five[1].memory.heard = five[1].memory.heard or {} five[1].memory.heard[m.name] = { map = m.pos.map, time = clock / 4 } end end
  five[3].combat = true   -- it fights
  for _ = 1, 60 do hear() round(1) end
  expect(five[1].stones == 1 and five[3].stones == 0 and word() == "home" and word(3) == "home", "one still fights over there: the leader, home, says home on", tostring(word()) .. " " .. tostring(word(3)))
  five[3].combat = false
  for _ = 1, 60 do hear() round(1) end
  expect(five[3].stones == 1 and word() == nil and begin_st() == true and word() == "go", "it is home too: to the ship", five[3].stones .. " " .. tostring(word()))
  fresh() put({ map = 0, x = -10000, y = 200, z = 37 })
  expect(begin_st() == false, "nearer than the landing: on foot from where we are", tostring(word()))
  HOME, KEY = nil, nil
end
-- Our own land over there (the Horde to the Scarlet Library): the ship alone, then a party as anywhere.
do
  local row = rows.smlib
  local function put(p) for _, m in ipairs(five) do m.pos = { map = p.map, x = p.x, y = p.y, z = p.z } end end
  local function all(f) for _, m in ipairs(five) do if not f(m) then return false end end return true end
  local function start() local m = five[1] return m.as(m.C.begin, obs(m), "smlib", row, function(_, t) m.said[#m.said + 1] = t end) end
  local function ask(f) local m = five[1] return m.as(m.C[f], obs(m), row) end
  local TOWER = { map = 0, x = 2066.8, y = 290.2, z = 97.0 }
  fresh() KEY, HOME = "smlib", 1
  five[1].race = 1
  expect(start() == false, "the Alliance: on foot from Southshore as before", tostring(word()))
  fresh()
  expect(start() == true and word() == "go" and string.find(five[1].said[#five[1].said], "by the Undercity-Orgrimmar zeppelin", 1, true), "the Library from Orgrimmar: by the zeppelin to Tirisfal", five[1].said[#five[1].said])
  round(25)
  put(TOWER) five[5].pos = { map = 1, x = 1340, y = -4640, z = 53 }
  round(100)
  expect(word() == "go", "one still in Orgrimmar: they wait at the tower", tostring(word()))
  five[5].pos = { map = 0, x = TOWER.x, y = TOWER.y, z = TOWER.z }
  round(60)
  expect(all(function(m) return m.memory.crossing == nil and m.way == nil and m.stones == 0 end), "all over: a party again, nobody undressed or sent home", tostring(word()) .. " " .. tostring(word(5)))
  expect(string.find(five[1].said[#five[1].said], "on together to the door", 1, true), "and so it is said", five[1].said[#five[1].said])
  expect(start() == false and ask("first") == nil and not ask("beyond") and not ask("marching"), "from there on foot, and the traders sell to us", tostring(word()))
  put({ map = 0, x = 2700, y = -600, z = 100 })
  expect(start() == false, "on the way to the door: no ship", tostring(word()))
  put({ map = 189, x = 255, y = -209, z = 18 })
  expect(start() == false and ask("beyond"), "inside: no ship", tostring(word()))
  put({ map = 0, x = -12441, y = 215, z = 31 })
  expect(start() == true and word() == "go" and string.find(five[1].said[#five[1].said], "by the Undercity-Grom'gol zeppelin", 1, true), "from Grom'gol: by the ship from there", tostring(word()))
  -- Another dungeon is ordered while they wait over there: dropped, and nobody takes the stone.
  fresh() start() round(25) put(TOWER) five[5].pos = { map = 1, x = 1340, y = -4640, z = 53 } round(30)
  KEY = "sfk" round(80)
  expect(all(function(m) return m.memory.crossing == nil and m.stones == 0 end), "another dungeon is ours now: dropped, no stone", tostring(word()) .. " " .. five[2].stones)
  HOME, KEY = nil, nil
end
-- Maraudon: over from the Eastern Kingdoms by each side's ship; on Kalimdor already, on foot.
for _, w in ipairs({ { 2, { map = 0, x = 2269, y = 244, z = 34 }, "Undercity-Orgrimmar zeppelin" }, { 1, { map = 0, x = -8867, y = 673, z = 98 }, "Auberdine-Stormwind boat" } }) do
  local row = rows.mara
  fresh() KEY = "mara"
  local m = five[1]
  m.race, m.pos = w[1], w[2]
  local function start() return m.as(m.C.begin, obs(m), "mara", row, function(_, t) m.said[#m.said + 1] = t end) end
  expect(start() == true and string.find(m.said[#m.said], w[3], 1, true), "Maraudon by the " .. w[3], tostring(m.said[#m.said]))
  fresh() m = five[1] m.race, m.pos = w[1], { map = 1, x = -7149, y = -3765, z = 9 }
  expect(start() == false, "from Tanaris: no ship", tostring(word()))
  KEY = nil
end
if bad > 0 then error("failed: " .. bad) end
