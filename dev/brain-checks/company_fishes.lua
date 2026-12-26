-- The caller of a journey passes the wait at the pier with fishing (company.lua, with the real fishing.lua): the
-- lesson and the pole on the way, only while another is on the way too; the line at the meeting place; the weapon
-- back in hand when they set out, in a dungeon too (alliance.lua).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local PIER = { x = -8650.2, y = 1331 }
local TOWN = { x = PIER.x, y = PIER.y - 500 }              -- the teacher and the seller
local POLE = 6256
local inc, w
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function off(p) return { x = p.x, y = p.y, z = 5, map = 0, distance = flat(w, p) } end
local function with(t, entry) t.entry = entry return t end
local function find(guid) for _, i in ipairs(w.items) do if i.guid == guid then return i end end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local M
local function world(more)
  inc = {}
  w = { tick = 1000, x = PIER.x, y = PIER.y - 800, money = 5000, facing = 0, said = {}, told = {}, casts = 0, pulls = 0, buffs = 0,
        items = { { guid = "staff", entry = 1, count = 1, worn = true, slot = 15, quality = 2 } } }
  for k, v in pairs(more or {}) do w[k] = v end
  memory = { life = {}, company = { recalled = true, co = { id = "x", quest = w.quest or 959, caller = w.caller or "b", phase = "meet", at = 1000, till = 1000 + 9600, heard = 1000, by = false, sold = true,
    members = { b = { class = 5, level = 21, role = "healer", yes = true, here = false }, c = { class = 1, level = 21, role = "tank", yes = true, here = w.there or false },
                d = { class = 4, level = 21, role = "other", yes = true, here = true }, e = { class = 4, level = 21, role = "other", yes = true, here = true },
                f = { class = 4, level = 21, role = "other", yes = true, here = true } } } } }
  inc.errands = { drink_floor = w.floor, sell = function() return false end }
  inc.quest = { keep = function() return {} end }
  inc["world/travel"] = { distance = flat, to = function(ob, p, within) if flat(ob, p) <= within then w.goal = nil return "there" end w.goal = p return "going" end }
  inc.travel = inc["world/travel"]
  inc.abroad = { begin = function() w.began = w.tick return true end, wanted = function() return true end, taken = function() end, sign = function() end }
  wb = setmetatable({ name = "B", log = function(t) w.said[#w.said + 1] = t end, tell = function(n, t) w.told[#w.told + 1] = t end,
    post = function() end, posters = function() return {} end, posted = function() return {} end,
    kept = function() return w.file or {} end, keep = function(k) w.file = k return true end,
    items = function() return w.items end, item_name = function(e) return "thing " .. e end,
    item = function(e) return e == POLE and { class = 2, subclass = 20 } or { class = 2, subclass = 10 } end,
    skills = function() return w.skill and { { id = 356, value = w.skill, max = 75 } } or {} end, spell_count = function() return w.skill and 2 or 1 end,
    spellbook = function() return w.skill and { { id = 7620, name = "Fishing" } } or {} end,
    creature = function(e) return { subname = e == 5493 and "Fishing Trainer" or "Fishing Supplies" } end,
    services = function() return { with(off(TOWN), 5493) } end, sellers = function() return { with(off(TOWN), 5494) } end, spawns = function() return {} end,
    trainer = function() w.shown = { npc = "t", spells = { { spell = 7733, state = "available", cost = 100 } } } end, trainer_spells = function() return w.shown end,
    learn = function() w.skill, w.money = 1, w.money - 100 end,
    vendor = function() w.sold = { npc = "s", items = { { entry = POLE, price = 23 } } } end, vendor_items = function() return w.sold end,
    buy = function() w.items[#w.items + 1] = { guid = "pole", entry = POLE, count = 1, quality = 1 } end,
    walkable = function(x, y) return x, y, 5 end, water = function(x, y, z) if z < 1 then return 50, 0, -50 end end,
    face = function(a) w.facing = a end, stop = function() w.goal = nil end, approach = function() end,
    equip = function(guid, slot) for _, i in ipairs(w.items) do if i.worn and i.slot == slot then i.worn, i.slot = nil, nil end end local i = find(guid) i.worn, i.slot = true, slot end,
    cast = function() w.casts = w.casts + 1 if find("pole") and find("pole").worn then w.line = { guid = "f" .. w.casts, at = w.tick } end end,
    bobber = function() if w.line then return { guid = w.line.guid, x = w.x + 15, y = w.y, z = 0, bite = w.tick - w.line.at >= 40, bite_ago = 0.1 } end end,
    use_object = function() w.pulls, w.line = w.pulls + 1, nil end,
  }, { __index = function() return function() end end })
  M = include("company")
end
local function obs()
  local d = flat(w, TOWN)
  return { tick = w.tick, time = w.tick / 4, map = 0, x = w.x, y = w.y, z = 5, facing = w.facing, money = w.money, free_slots = 20, moving = w.goal ~= nil, class = 5, race = 1, level = 21,
           units = d < 60 and { { guid = "t", entry = 5493, x = TOWN.x, y = TOWN.y, z = 5, distance = d }, { guid = "s", entry = 5494, x = TOWN.x, y = TOWN.y, z = 5, distance = d } } or {},
           items = {}, presses = {}, party = {}, quests = { { id = 959 }, { id = 256 } }, auras = {}, health = 100, max_health = 100, in_combat = w.fight or false, dead = false, ghost = false }
end
local function run(n, stop)
  for _ = 1, n do
    w.tick = w.tick + 1
    if w.goal then
      local d = flat(w, w.goal)
      if d < 2 then w.x, w.y = w.goal.x, w.goal.y else w.x, w.y = w.x + (w.goal.x - w.x) / d * 2, w.y + (w.goal.y - w.y) / d * 2 end
      if w.line then w.torn, w.line = true, nil end
    end
    if w.line and w.tick - w.line.at > 80 then w.line = nil end
    local o = obs()
    if memory.fishing then include("fishing").guard(o) end                      -- as alliance.lua does
    if not M.look(o) then
      if w.line then w.buffs = w.buffs + 1 end                                    -- here life.lua would buff, or loot
      M.go(o, function(ob, p, within) if flat(ob, p) <= within then w.goal = nil return "there" end w.goal = p return "going" end)
    end
    w.far = math.max(w.far or 0, memory.company.co and memory.company.co.here and flat(w, PIER) or 0)
    if stop and stop() then return end
  end
end
local function log() return table.concat(w.said, "; ") end

world()
run(2000)
expect(w.skill and find("pole"), "the caller on its way to the pier, another too: the lesson and the pole first", log())
expect(memory.company.co and memory.company.co.here, "then to the meeting place", w.x .. " " .. w.y)
expect(w.casts >= 3 and w.pulls >= 2 and not w.torn, "there it fishes", w.casts .. " " .. w.pulls .. " " .. log())
expect(w.far <= 15, "and stays at the meeting place", w.far)
expect(w.buffs == 0, "with the line out nothing else has the tick", w.buffs)
local told = 0
for _, t in ipairs(w.told) do if t:find("still", 1, true) then told = told + 1 end end
expect(told > 100, "the others are told all the while that it stands", told)
expect(find("pole") and find("pole").worn, "the pole in hand")
memory.company.co.members.c.here = true
run(40)
expect(w.began and not memory.company.co, "the last one comes: they set out, whatever the line does", log())
expect(find("staff").worn and find("pole") and not find("pole").worn, "with the weapon in hand", log())
local casts = w.casts
run(400)
expect(w.casts == casts, "and no line more", w.casts - casts)

world({ there = true })
run(600)
expect(not w.skill and w.began and not log():find("fishing", 1, true), "all the others are there: no lesson, nobody waits for it", log())

world()
run(3000, function() return w.x == TOWN.x or flat(w, TOWN) < 120 end)
memory.company.co.members.c.here = true
run(600)
expect(not w.skill and w.began, "the last of them comes while it is on the way to the teacher: straight to the pier", log())

world({ floor = 4990 })
run(1500)
expect(not w.skill and not find("pole") and memory.company.co.here, "the money for its water is not spent on it", log())

world({ caller = "c" })
run(1500)
expect(not w.skill and w.casts == 0 and memory.company.co.here, "not the caller: it waits as before", log())

world({ skill = 5, x = -4804, y = -3700, quest = 256, items = { { guid = "staff", entry = 1, count = 1, worn = true, slot = 15, quality = 2 }, { guid = "pole", entry = POLE, count = 1, quality = 1 } } })
run(1500)
expect(w.casts == 0 and memory.company.co and memory.company.co.here, "another meeting than the pier's: it waits as before", log())

world({ skill = 5, x = PIER.x, y = PIER.y, items = { { guid = "staff", entry = 1, count = 1, worn = true, slot = 15, quality = 2 }, { guid = "pole", entry = POLE, count = 1, quality = 1 } } })
run(200)
expect(w.casts > 0 and find("pole").worn, "one who has both fishes at once", log())
w.fight = true
run(12)
expect(find("staff").worn, "a fight: the weapon", log())

-- alliance.lua: the weapon back before the dungeon party has the tick; the file loaded only for one who has fished.
for _, case in ipairs({ { "a pole in hand, kept over a restart", { fishing = { held = true } }, 1 }, { "one who never fished", {}, 0 } }) do
  local guards, order = 0, {}
  local quiet = { __index = function() return function() end end }
  local mods = { fishing = { guard = function() guards = guards + 1 order[#order + 1] = "guard" end }, ["dungeon/chance"] = { on = function() return true end, tick = function() order[#order + 1] = "party" end } }
  include = function(n) if n == "fishing" then order[#order + 1] = "loaded" end mods[n] = mods[n] or setmetatable({}, quiet) return mods[n] end
  memory, wb = {}, setmetatable({ name = "B", log = function() end, kept = function() return case[2] end }, quiet)
  assert(loadfile(BRAINS .. "/world/alliance.lua"))()
  decide({ tick = 1, map = 36, x = 0, y = 0, z = 0, level = 21, units = {}, auras = {}, objects = {} })
  expect(guards == case[3] and order[#order] == "party" and (case[3] == 1 or #order == 1), "in a dungeon, " .. case[1] .. (case[3] == 1 and ": the weapon first" or ": not loaded"), table.concat(order, " "))
end
if bad > 0 then error(bad .. " wrong") end
