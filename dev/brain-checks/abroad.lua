-- abroad.lua: five of the Alliance meet at the Stormwind pier by company.lua, go to
-- Ratchet together, and come home when the run is done. Each has its own memory and modules.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local PIER = { x = -8650.2, y = 1331 }
local all, order, boards, t, clock = {}, {}, {}, 1000, 5000
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function copy(v) if type(v) ~= "table" then return v end local n = {} for k, x in pairs(v) do n[k] = copy(x) end return n end

local function enter(c)
  memory, wb = c.memory, c.wb
  include = function(n)
    if c.inc[n] == nil then c.inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return c.inc[n]
  end
end
local function fresh(c)                 -- a process begun: memory and modules are new, the kept file is not
  c.memory = { life = {} }
  c.inc = { errands = { sell = function() return false end, junk = function() return false end }, quest = { keep = function() return {} end }, water = { stock = function() return 40 end },
            ["dungeon/chance"] = { begin = function(names, key) c.began = key return true end, last = function() return c.last end },
            ["dungeon/instances"] = { instances = {} }, travel = { home = function() return false end, afresh = function() end } }
  enter(c)
  include("abroad").allow = c.allow ~= false
  include("ride").allow, include("ride").side = true, "alliance"
end
local function add(name, class, level, more)
  local c = { name = name, class = class, level = level, map = 0, x = -9000, y = 900, z = 60, said = {}, mail = {}, quests = {}, held = {} }
  c.wb = { name = name, log = function(l) c.said[#c.said + 1] = l end, stop = function() end,
    post = function(b, e) assert(#b <= 24 and not b:find("%W"), "wb.post: a board's name is letters and digits, at most 24: " .. b) boards[b] = boards[b] or {} boards[b][string.lower(name)] = copy(e) end,
    posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end table.sort(l) return l end,
    posted = function(b, n) return boards[b] and boards[b][n] or nil end,
    tell = function(n, text) if all[n] then all[n].mail[#all[n].mail + 1] = { string.lower(name), text } end end,
    invite = function() end, leave_party = function() end, spellbook = function() return { { id = 355 } } end,
    items = function() return c.shield == false and {} or { { entry = 2446, inventory_type = 14, worn = true } } end,
    transports = function() return {} end, board = function() end, alight = function() end, riding = function() return c.aboard end,
    -- Been in the dungeons once: only a quest calls here (company.lua, `unasked`).
    kept = function() local k = copy(c.file or {}) k.been = k.been or { wc = true, dm = true, stocks = true, smlib = true, rfk = true, gnomer = true, rfc = true } return k end, keep = function(k) c.file = copy(k) end }
  for k, v in pairs(more or {}) do c[k] = v end
  all[string.lower(name)] = c
  order[#order + 1] = c
  fresh(c)
  return c
end
local function look(c)
  return { tick = t, time = clock, map = c.map, x = c.x, y = c.y, z = c.z, level = c.level, class = c.class, race = 1, guid = c.name, health = 100, max_health = 100,
           power = 100, max_power = 100, power_type = 1, free_slots = 12, auras = {}, party = {}, units = {}, quests = c.quests, in_combat = false }
end
local HUBS = { { name = "Nijel's Point", map = 1, x = 256, y = 1254, z = 192, from = 30, to = 40 } }
local function go(c, p, within)
  local d = flat(c, p)
  if d <= within then return "there" end
  local s = math.min(d, c.pace or 60)
  c.x, c.y = c.x + (p.x - c.x) / d * s, c.y + (p.y - c.y) / d * s
  return "going"
end
-- life.lua's share: the ride, then the walk while `landed` is set, to the one town it is given.
local function live(c, obs)
  local L = memory.life
  if L.ride then
    local r = L.ride
    c.rode = c.rode or {}
    if go(c, r.from, 12) == "there" then
      c.map, c.x, c.y = r.to.map, r.to.x, r.to.y
      c.rode[#c.rode + 1] = r.name
      L.ride, L.landed = nil, obs.tick
    end
    return
  end
  if L.landed and c.hubs and c.hubs[1] and c.hubs[1].map == c.map then
    c.goals = c.goals or {}
    if c.goals[#c.goals] ~= c.hubs[1].name then c.goals[#c.goals + 1] = c.hubs[1].name end
    if c.wall then L.landed = nil return end
    c.longest = math.max(c.longest or 0, math.abs(c.hubs[1].x - c.x), math.abs(c.hubs[1].y - c.y))
    go(c, c.hubs[1], 25)
  end
end
local function tick(n, only)
  for _ = 1, n or 1 do
    t, clock = t + 1, clock + 0.25
    for _, c in ipairs(order) do
      if not only or c == only then
        enter(c)
        local M, A = include("company"), include("abroad")
        for _, l in ipairs(c.mail) do M.heard(l[1], l[2]) end
        c.mail = {}
        local obs = look(c)
        c.hubs = A.step(obs, HUBS)
        if not M.look(obs) and not M.go(obs, function(_, p, within) return go(c, p, within) end) then live(c, obs) end
      end
    end
  end
end
local function phase(c) local j = c.memory.abroad return type(j) == "table" and (j.done and "done" or j.phase) or "none" end
local function said(c, what) for _, l in ipairs(c.said) do if string.find(l, what, 1, true) then return l end end end

-- Four of the five kinds only: nobody goes.
local tank = add("Tank", 1, 21, { shield = false })
local priest = add("Priest", 5, 20)
local a, b = add("Rogue", 4, 22), add("Mage", 8, 20)
local druid = add("Druid", 11, 24)
local late = add("Highup", 3, 25)
local busy = add("Miner", 3, 21, { quests = { { id = 2040 } } })
local res = add("Resident", 3, 21, { allow = false })
tick(1200)
expect(phase(tank) == "none" and flat(tank, PIER) > 300, "a tank without a shield: nobody sets out", phase(tank))
tank.shield = true
tank.memory.company.unfit = nil
for _ = 1, 40 do tick(100) if phase(druid) ~= "none" then break end end
local five = { tank, priest, a, b, druid }
local out, near = 0, 0
for _, c in ipairs(five) do if phase(c) == "out" then out = out + 1 end if flat(c, PIER) < 60 or c.map == 1 then near = near + 1 end end
expect(out == 5 and near == 5, "five meet at the pier and set out as one", out .. " " .. near)
expect(phase(late) == "none" and phase(busy) == "none" and phase(res) == "none",
       "not one of 25, not one with the Deadmines to do, not a resident", phase(late) .. phase(busy) .. phase(res))
expect(not tank.began, "it is no dungeon run", tank.began)

-- Another five: not while this one is out.
busy.level = 30                      -- else it calls these for the Deadmines, as guests (company.lua)
local second = { add("Tanktwo", 1, 21), add("Priesttwo", 5, 21), add("Roguetwo", 4, 21), add("Magetwo", 8, 21), add("Druidtwo", 11, 21) }
tick(3000)
local n = 0
for _, c in ipairs(second) do if phase(c) ~= "none" then n = n + 1 end end
expect(n == 0, "one five at a time", n)

local arrived = 0
for _, c in ipairs(five) do if phase(c) == "there" then arrived = arrived + 1 end end
expect(arrived == 5, "all five come to Ratchet", arrived)
expect(tank.rode and #tank.rode == 1 and tank.rode[1] == "Auberdine-Stormwind boat", "by the boat to Auberdine, once", tank.rode and #tank.rode)
expect(tank.goals and #tank.goals == 11, "point by point, ten and the town", tank.goals and #tank.goals)
expect((tank.longest or 9999) < 3000, "no walk longer than the harness plans", tank.longest)
expect(tank.hubs and #tank.hubs == 1 and tank.hubs[1].name == "Ratchet" and not tank.memory.life.landed, "Ratchet is the town then, and the day is its own", tank.hubs and tank.hubs[1].name)
enter(tank)
expect(include("abroad").wanted(look(tank)) == false, "one there is not called again")

-- With a quest of the Caverns the five is called for the run itself.
priest.last = { done = false, why = "three wipes", bosses = 2 }
for _, c in ipairs({ tank, a, b, druid }) do c.last = { done = true, why = "the run is done", bosses = 7 } end
for _, c in ipairs(five) do c.quests = { { id = 959 } } end
for _ = 1, 40 do tick(100) if tank.began then break end end
local runs = 0
for _, c in ipairs(five) do if c.began == "wc" then runs = runs + 1 end end
expect(runs == 5, "with 959 in hand the run for the Caverns begins", runs)

-- Not done: we stay. Done: home, the same way, and a second five may go.
tick(4)
expect(phase(priest) == "there" and phase(tank) == "home", "a run not done: we stay; done: home", phase(priest) .. " " .. phase(tank))
priest.level = 26
tick(4)
expect(phase(priest) == "home", "over the Caverns' levels: home too", phase(priest))
tank.goals = {}
-- A restart on the way: the journey goes on.
tick(40)
local leg = tank.memory.abroad.leg
fresh(tank)
tick(1)
expect(phase(tank) == "home" and tank.memory.abroad.leg == leg and said(tank, "after a restart"), "a restart on the way: on from there", phase(tank))
-- Carried back by the stone: from the point nearest to us.
tick(60, a)
expect(phase(a) == "home" and a.memory.abroad.leg > 2, "well on the way home", phase(a))
a.x, a.y = -1050, -3664
tick(1, a)
expect(a.memory.abroad.leg == 1, "carried off: on from the nearest point", a.memory.abroad.leg)
-- No way on: said, and the walk rests ten minutes, as travel.lua's refusal does.
b.wall = true
tick(3, b)
expect(b.memory.abroad.refused == 1 and not b.memory.life.landed, "no way on: said, not asked at each tick", b.memory.abroad.refused)
tick(2000, b)
expect(b.memory.abroad.refused == 1, "nor before ten minutes are over", b.memory.abroad.refused)
b.wall = false
-- Broken gear: the mender first.
druid.memory.errands = { broken = true }
tick(2, druid)
expect(not druid.memory.life.landed, "broken gear: the mender before the walk", druid.memory.life.landed)
druid.memory.errands = nil
tick(5000)
local home = 0
for _, c in ipairs(five) do if phase(c) == "done" and c.map == 0 then home = home + 1 end end
expect(home == 5, "all five are home", home .. " " .. phase(tank) .. phase(priest) .. phase(a) .. phase(b) .. phase(druid))
expect(tank.rode[#tank.rode] == "Auberdine-Stormwind boat" and tank.file.abroad.done == "home", "by the same boat, and it is kept that they have been", tank.rode[#tank.rode])
tick(3000)
n = 0
for _, c in ipairs(second) do if phase(c) ~= "none" then n = n + 1 end end
expect(n == 5, "then the next five may go", n)

-- Aboard after a restart: the ride is taken up, not taken for a landing.
local s = second[1]
s.map, s.aboard, s.memory.abroad = 1, "ship", { to = "wc", phase = "out", leg = 1 }
s.x, s.y, s.memory.life = 6420, 823, {}
enter(s)
local got = include("abroad").step(look(s), HUBS)
expect(got == nil and s.memory.life.ride and s.memory.life.ride.to.map == 1 and not s.memory.abroad.over, "aboard after a restart: the ride goes on", s.memory.life.ride and s.memory.life.ride.to.map)
-- A town over there fits one of 30: it stays.
s.aboard, s.level, s.memory.abroad = nil, 30, { to = "wc", phase = "home", leg = 1, over = true }
got = include("abroad").step(look(s), HUBS)
expect(got == nil and s.memory.abroad.done, "one for whom a town there fits stays", phase(s))
-- 959 in the log is kept as a quest of the Caverns, not as the journey.
expect(include("company").keeps({ level = 25 }, 959) == true and include("company").keeps({ level = 19 }, 959) == false, "the quest itself is kept by the Caverns' levels")

-- One comes three hours late: the four in Ratchet do not begin without it, and no other five sets out.
all, order, boards = {}, {}, {}
local f = { add("Tank", 1, 21), add("Priest", 5, 21), add("Rogue", 4, 21), add("Mage", 8, 21), add("Druid", 11, 21) }
for _ = 1, 4000 do tick(1) if phase(f[5]) ~= "none" then break end end
local g = { add("Tanktwo", 1, 21), add("Priesttwo", 5, 21), add("Roguetwo", 4, 21), add("Magetwo", 8, 21), add("Druidtwo", 11, 21) }
local function came(l) local k = 0 for _, c in ipairs(l) do if c.map == 1 and phase(c) == "there" then k = k + 1 c.quests = { { id = 959 } } end end return k end
local function count(l, p) local k = 0 for _, c in ipairs(l) do if p(c) then k = k + 1 end end return k end
local function began(c) return c.began == "wc" end
f[5].pace = 0.12
tick(43200)
expect(came(f) == 4 and count(f, began) == 0, "one three hours late: four wait, no run without it", came(f) .. " " .. count(f, began))
expect(count(g, function(c) return phase(c) ~= "none" end) == 0, "and nobody else sets out for it", phase(g[1]))
f[5].pace = 60
for _ = 1, 60 do tick(100) came(f) if count(f, began) == 5 then break end end
expect(count(f, began) == 5, "it comes: the five begin", count(f, began))
expect(count(f, function(c) return said(c, "over for quest 962") ~= nil end) == 0, "with no call given up before", said(f[1], "over for quest 962"))

-- One is carried home before the run: the next five may set out, and one of them makes up the five.
all, order, boards = {}, {}, {}
f = { add("Tank", 1, 21), add("Priest", 5, 21), add("Rogue", 4, 21), add("Mage", 8, 21), add("Druid", 11, 21) }
for _ = 1, 40 do tick(100) if came(f) == 5 then break end end
for _, c in ipairs(f) do c.quests, c.began = {}, nil end
f[5].map, f[5].x, f[5].y = 0, -9000, 900
tick(2)
expect(phase(f[5]) == "none" and f[5].file.abroad == nil and count(f, function(c) return phase(c) == "there" end) == 4, "one carried home: its journey is over, the four stay", phase(f[5]))
fresh(f[1])
g = { add("Tanktwo", 1, 21), add("Priesttwo", 5, 21), add("Roguetwo", 4, 21), add("Magetwo", 8, 21), add("Druidtwo", 11, 21) }
local six = { g[1], g[2], g[3], g[4], g[5], f[5] }
for _ = 1, 60 do tick(100) if came(six) == 5 then break end end
expect(came(six) == 5, "the next five sets out and arrives, the one carried home may be of it", came(six))
came(f)
for _ = 1, 60 do tick(100) if count(f, began) == 4 then break end end
expect(count(f, began) + count(g, began) >= 5 and count(f, began) > 0, "and the run begins, with those who waited", count(f, began) .. " " .. count(g, began))

-- Driven off by players on the road: the leave that would end in the stone is taken back, and the walk goes on.
all, order, boards = {}, {}, {}
f = { add("Tank", 1, 21), add("Priest", 5, 21), add("Rogue", 4, 21), add("Mage", 8, 21), add("Druid", 11, 21) }
for _ = 1, 4000 do tick(1) local j = f[1].memory.abroad if j and f[1].map == 1 and j.leg == 7 then break end end
f[1].memory.life.leave = { driven = true, map = 1, to = false }
tick(1)
expect(f[1].memory.life.leave == nil and said(f[1], "driven off by players"), "driven off on the road: no leaving, and it is said", f[1].said[#f[1].said])
for _ = 1, 40 do tick(100) if phase(f[1]) == "there" then break end end
expect(phase(f[1]) == "there", "and it arrives", phase(f[1]))
f[1].memory.life.leave = { driven = true, map = 1, to = false }
tick(1)
expect(f[1].memory.life.leave == nil and phase(f[1]) == "there", "nor from Ratchet: it waits for the others", phase(f[1]))

-- Before this was known: a five without its names on the board, and its tank marked as having been.
all, order, boards = {}, {}, {}
f = { add("Tank", 1, 22, { file = { abroad = { done = true } } }), add("Priesttwo", 5, 21), add("Roguetwo", 4, 21), add("Magetwo", 8, 21), add("Druidtwo", 11, 21) }
f[1].memory.abroad = { done = true }                  -- memory lives on over a reload
local old = add("Druid", 11, 21, { file = { abroad = { to = "wc", phase = "there", leg = 1, over = true } }, map = 1, x = -935, y = -3722 })
for _ = 1, 60 do tick(100) if came(f) == 5 then break end end
expect(phase(old) == "there" and came(f) == 5, "the first five's lost tank goes again, with four others", phase(old) .. " " .. came(f))
f[1].memory.abroad.phase, f[1].map, f[1].x, f[1].y = "home", 0, PIER.x, PIER.y
tick(2)
fresh(f[1])
tick(2)
expect(phase(f[1]) == "done" and f[1].file.abroad.done == "home", "home again after the run: not once more, over a restart too", phase(f[1]))
if bad > 0 then error(bad .. " wrong") end
