-- A while in the city after the errand (world/city.lua with the real hangout.lua, asked as life.lua asks it), and the five
-- who wait at an inn and sit down there (company.lua, the real tavern.lua and hangout.lua, never out of the meeting place).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local UC = { map = 0, x = 1635.4, y = 223.3, z = -43 }           -- the inn: of the Undercity, below that of Orgrimmar
local inc, w
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function world(more)
  inc = {}
  w = { tick = 1000, x = UC.x - 60, y = UC.y, z = UC.z, said = {}, money = 5000, items = {}, objects = {}, emotes = 0 }
  for k, v in pairs(more or {}) do w[k] = v end
  memory = { life = {}, quest = {}, errands = {}, stats = { idle = 0, stuck = 0 } }
  inc["world/travel"] = { distance = flat, lifted = function() return false end, to = function(_, p, within) if w.no_way then return "stuck" end if flat(w, p) <= within then w.goal = nil return "there" end w.goal = p return "going" end }
  inc.travel = inc["world/travel"]
  inc.errands = { repair_estimate = function() return 0 end, sell = function() return false end, drink_floor = 0 }
  local board = {}
  wb = setmetatable({ name = "Me", log = function(t) w.said[#w.said + 1] = t end, tell = function() end,
    post = function(b, n) board[b] = n end, posters = function() return {} end, posted = function() return {} end,
    kept = function() return {} end, items = function() return w.items end,
    services = function(f) return f == 0x10000 and { { entry = 6741, x = w.inn and w.inn.x or UC.x, y = w.inn and w.inn.y or UC.y, z = UC.z, distance = flat(w, UC) } } or {} end,
    objects = function() return w.objects end,
    walkable = function(x, y, z) if not w.blind then return x, y, z end end, sight = function() return true end, outdoors = function() return false end, water = function() end,
    path = function(x, y) return { points = {}, length = flat(w, { x = x, y = y }), partial = false } end,
    move_to = function(x, y) w.goal = { x = x, y = y } return true end, stop = function() w.goal = nil end, approach = function() end,
    sit = function() w.sat = true end, stand = function() w.sat = nil w.stood = true end,
    use_object = function(g) for _, o in ipairs(w.objects) do if o.guid == g then w.x, w.y, w.sat = o.x, o.y, true end end end,
    emote = function() w.emotes = w.emotes + 1 return true end,
  }, { __index = function() return function() end end })
end
local function obs()
  return { tick = w.tick, time = w.tick / 4, guid = "00000000000000a7", map = UC.map, x = w.x, y = w.y, z = w.z, facing = 0, money = w.money, free_slots = 20, moving = w.goal ~= nil,
           class = 1, race = w.race or 5, level = 35, units = {}, items = {}, presses = {}, party = w.party or {}, quests = {}, auras = {}, health = 100, max_health = 100,
           power = 0, max_power = 100, in_combat = w.fight or false, dead = false, ghost = false }
end
local function pass()
  w.tick = w.tick + 1
  if w.goal then
    local d = flat(w, w.goal)
    if d < 2 then w.x, w.y, w.goal = w.goal.x, w.goal.y, nil else w.x, w.y = w.x + (w.goal.x - w.x) / d * 2, w.y + (w.goal.y - w.y) / d * 2 end
  end
end
local function log() return table.concat(w.said, "; ") end
local function chairs(d) local l = {} for i = 1, 4 do l[i] = { guid = "c" .. i, type = 7, name = "Chair", x = UC.x + d, y = UC.y + i * 2, z = UC.z } end return l end

-- ---------------------------------------------------------- after the errand
local life
local function live(n, stop)               -- the two places life.lua asks from
  local used = 0
  for _ = 1, n do
    pass()
    local o = obs()
    if life.in_city(o, memory.life) or life.in_city(o, memory.life, true) then used = used + 1 memory.life.doing = "town" else memory.life.doing = "quest" end
    if stop and stop() then break end
  end
  return used
end
local function begin(more) world(more) life = include("life") include("company").on = function() return w.company or false end end

begin()
expect(live(400) == 0 and inc["world/hangout"] == nil, "only passing through: on at once, and hangout.lua is not loaded", log())
memory.life.doing = "errand"
memory.life.xp_at = 0
local used = live(3000)
expect(used >= 2399 and used <= 2402, "an errand done: ten minutes in town, then on", used)
expect(string.find(log(), "at the inn", 1, true) and string.find(log(), "hangout: at a place", 1, true), "at the inn, and at a place there", log())
expect(memory.life.xp_at == used, "those minutes are no part of the forty without experience", memory.life.xp_at)
memory.life.doing = "errand"
expect(live(8000) == 0, "none in the rest of the hour, whatever else is done there", log())
live(3500)
memory.life.doing = "errand"
expect(live(100) > 0, "in the next hour again", log())
w.company = true
expect(live(3) == 0 and not include("world/city").on(), "a dungeon calls: gone at once", log())

for what, more in pairs({ ["the ruins above"] = { z = 60 }, ["the other side's city"] = { race = 1 }, ["a group"] = { party = { {} } } }) do
  begin(more)
  memory.life.doing = "errand"
  expect(live(100) == 0, "not in " .. what, log())
end
begin()
memory.life.doing, memory.errands.job = "errand", {}
expect(live(100) == 0, "not with an errand on hand", log())
memory.errands.job = nil
expect(live(100) > 0, "but when that is done", log())
w.fight = true
live(1)
expect(not include("world/city").on(), "a fight ends it", log())
begin({ no_way = true })
memory.life.doing = "errand"
expect(live(2600) >= 2399 and string.find(log(), "no way to the inn", 1, true), "no way to the inn: where it stands", log())

-- ---------------------------------------------------------- the five who wait
local function five(more, n)
  world(more)
  local company = include("company")
  inc.quest = { keep = function() return {} end, talk_to = function() return false end }
  local ok = { class = 1, level = 35, role = "tank", yes = true, here = false }
  memory.company = { recalled = true, co = { id = "x", quest = 1049, caller = "b", phase = "meet", at = 1000, till = 1000 + 9600, heard = 1000, by = false, sold = true, members = { me = ok, b = { class = 5, level = 35, role = "healer", yes = true, here = false },
    c = { class = 4, level = 35, role = "other", yes = true, here = true }, d = { class = 4, level = 35, role = "other", yes = true, here = true }, e = { class = 4, level = 35, role = "other", yes = true, here = true } } } }
  w.far = 0
  for _ = 1, n or 1600 do
    pass()
    local o = obs()
    if not company.look(o) then company.go(o, inc.travel.to) end
    if memory.company.co and memory.company.co.here then w.far = math.max(w.far, flat(w, UC)) end
  end
  return company
end
UC = { map = 1, x = 1633.9, y = -4439.4, z = 15.8 }
local company = five({ objects = chairs(4) })
do
  expect(memory.company.at_table and w.sat, "the wait is passed in it, on a chair or by the fire", log())
  expect(w.far <= 15, "never out of the meeting place", w.far)
  w.stood, memory.hangout.sits, w.fight = nil, true, true
  pass()
  company.look(obs())
  expect(w.stood and memory.company.at_table and memory.tavern.paused, "up for a fight, the visit goes on", log())
  w.fight = false
  pass()
  if not company.look(obs()) then company.go(obs(), inc.travel.to) end
  expect(not memory.tavern.paused, "and down again after it", log())
  w.stood, memory.hangout.sits = nil, true
  memory.company.co = nil
  pass()
  company.look(obs())
  expect(not memory.company.at_table and w.stood and memory.tavern == nil, "up when the wait is over", log())
  five({ objects = chairs(13) })
  expect(w.far <= 15 and not string.find(log(), "at a place, chair", 1, true), "a chair further off than the meeting place is none", w.far .. " " .. log())
  expect(memory.hangout.sits, "chairs, but none in the meeting place: on the floor", log())
  -- The Undercity: neither chair nor fire. By the innkeeper or anywhere else in the meeting place, all sit.
  five({}, 1600)
  expect(w.sat and memory.hangout.sits and w.far <= 15, "an inn with no chair: on the floor, in the meeting place", log())
  five({ blind = true }, 1600)
  expect(w.sat and string.find(log(), "at a place, floor", 1, true), "no ground known about: on the floor where it stands", log())
  w.stood, w.fight = nil, true
  pass()
  include("company").look(obs())
  expect(w.stood, "up from the floor for a fight", log())
  five({ objects = chairs(4), inn = { x = UC.x + 80, y = UC.y } })
  expect(not memory.company.at_table, "no inn where they meet: they stand as before", log())
end
if bad > 0 then error(bad .. " wrong") end
