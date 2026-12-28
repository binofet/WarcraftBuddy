-- The watch (world/watch.lua) and what rally.lua gives it: a rota of 20-minute
-- shifts per town, the keen ahead; posts toward the enemy; a patrol after five
-- quiet minutes; enemy players near fought; the hurt let go to eat; watchers'
-- offers counted first and past the five-minute rest.
local inc = {}
local fights, goes = {}, {}
inc.combat = { fight = function(obs, enemy) fights[#fights + 1] = enemy.guid end }
inc.travel = { to = function(obs, place) goes[#goes + 1] = place return "going" end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
wb = setmetatable({ name = "Gorgor", log = function(t) said[#said + 1] = t end }, { __index = function() return none end })
memory = {}
local watch = include("watch")

-- The rota: three of a town's six on watch each shift, the same three whoever ranks; it turns over.
local roster = {}
for i, n in ipairs({ "gorgor", "raktok", "zagdan", "fennus", "barzin", "tarsyn" }) do
  roster[i] = { name = n, town = "Innkeeper Shay", keen = i <= 2 }
end
roster[#roster + 1] = { name = "sordan", town = "Innkeeper Anderson", keen = true }
local function on(shift) local l = {} for _, r in ipairs(roster) do local k = watch.rank(roster, r.name, r.town, shift) if r.town == "Innkeeper Shay" and k <= 3 then l[#l + 1] = r.name end end return l end
expect(#on(100) == 3, "three of Tarren Mill's on watch in a shift", #on(100))
local sets, keen, plain = {}, 0, 0
for shift = 1, 200 do
  local l = on(shift)
  sets[table.concat(l, ",")] = true
  for _, n in ipairs(l) do if n == "gorgor" or n == "raktok" then keen = keen + 1 else plain = plain + 1 end end
end
local kinds = 0 for _ in pairs(sets) do kinds = kinds + 1 end
expect(kinds >= 5, "the watch turns over from shift to shift", kinds)
expect(keen / 2 > plain / 4, "soldiers and duelists stand more often than the others", keen .. " vs " .. plain)

-- The order is kept while roster, town and shift are the same, and made anew when one is not.
do
  local a = watch.order(roster, "Innkeeper Shay", 7)
  expect(watch.order(roster, "Innkeeper Shay", 7) == a, "the same roster, town and shift: the same order kept")
  expect(watch.order(roster, "Innkeeper Shay", 8) ~= a and #watch.order(roster, "Innkeeper Anderson", 8) == 1, "another shift, another town: made anew")
  local more = {}
  for i, r in ipairs(roster) do more[i] = r end
  expect(#watch.order(more, "Innkeeper Shay", 7) == 6, "another table: made anew")
  more[#more + 1] = { name = "newone", town = "Innkeeper Shay", keen = false }
  expect(#watch.order(more, "Innkeeper Shay", 7) == 7, "one more in it: made anew")
end

-- On watch: to the door post, toward the enemy town.
local INN = { name = "Innkeeper Shay", map = 0, x = -6, y = -942, z = 57 }
local rally = { watching = false, roster = function() return roster end }
local shift = 0
while watch.rank(roster, "gorgor", INN.name, shift) > 1 do shift = shift + 1 end
local function at(tick, x, y, extra)
  local o = { tick = tick, time = shift * 1200 + tick / 4, map = 0, race = 2, x = x, y = y, z = 57, level = 32, health = 1000, max_health = 1000,
              power = 100, max_power = 100, power_type = 1, units = {}, dead = false, ghost = false, in_combat = false, moving = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
expect(watch.step(at(1, 300, -800), INN, rally) == true and rally.watching, "the first on watch takes the tick and is marked watching", "")
local g = goes[#goes]
local d = math.sqrt((g.x - INN.x) ^ 2 + (g.y - INN.y) ^ 2)
expect(g and d > 14 and d < 16 and g.x < INN.x, "its post is the door, 15 yd from the innkeeper toward the enemy", g and string.format("%.0f %.0f", g.x, g.y))
expect(said[#said] == "watch: on at Innkeeper Shay, post 1", "and says so", said[#said])
-- At the post: it stands; after five quiet minutes it walks the roads round the inn.
goes = {}
expect(watch.step(at(2, g.x, g.y), INN, rally) == true and #goes == 0, "at its post it stands", #goes)
watch.step(at(1 + 1200 + 1, g.x, g.y), INN, rally)
local p = goes[#goes]
expect(p and math.sqrt((p.x - INN.x) ^ 2 + (p.y - INN.y) ^ 2) <= 150, "after five quiet minutes it walks the roads within 150 yd", p and p.x)
-- An enemy player near is fought; one far above it is not.
local raider = { guid = "r1", is_player = true, hostile = true, dead = false, distance = 20, level = 33 }
watch.step(at(1300, g.x, g.y, { units = { raider } }), INN, rally)
expect(fights[#fights] == "r1", "an enemy player within 30 yd is fought", fights[#fights])
local n = #fights
watch.step(at(1301, g.x, g.y, { units = { { guid = "r2", is_player = true, hostile = true, dead = false, distance = 20, level = 40 } } }), INN, rally)
expect(#fights == n, "one 3 or more levels above it is not", #fights)
expect(string.find(said[#said], "an enemy player of 40 near %(we are 32%): not ours to fight") ~= nil, "and it says so, once", said[#said])
-- Hurt: life.lua's to eat.
expect(watch.step(at(1302, g.x, g.y, { health = 500 }), INN, rally) == false, "hurt, it lets life.lua eat first", "")
-- A town with no watch, or a shift it is not ranked for: off, and says how long it stood.
expect(watch.step(at(1303, g.x, g.y), { name = "Innkeeper Adegwa", map = 0, x = 0, y = 0, z = 0 }, rally) == false and not rally.watching,
       "off watch: the day goes on", "")
expect(string.find(said[#said], "^watch: off at Innkeeper Shay, %d+ min, answered 0") ~= nil, "and the time on watch is logged", said[#said])

-- Dead on watch: the shift stays ours, no second "on" when it rises.
local ons = 0 for _, l in ipairs(said) do if string.find(l, "^watch: on at") then ons = ons + 1 end end
memory.watch = nil
watch.step(at(1500, g.x, g.y), INN, rally)
watch.step(at(1501, g.x, g.y, { dead = true }), INN, rally)
watch.step(at(1502, g.x, g.y, { ghost = true }), INN, rally)
watch.step(at(1503, g.x, g.y), INN, rally)
local ons2 = 0 for _, l in ipairs(said) do if string.find(l, "^watch: on at") then ons2 = ons2 + 1 end end
expect(ons2 == ons + 1 and memory.watch.on, "dead on watch and risen: one shift, one \"on\"", ons2 - ons)
-- The enemy's inn as home (an Alliance character whose inn is Tarren Mill's): no watch there.
memory.watch = nil
expect(watch.step(at(1600, g.x, g.y, { race = 1 }), INN, rally) == false, "no watch at the other side's inn", "")

-- An empty post: the fourth in rank steps up when only two ahead of it have been heard from in the last minute.
local four
for shift4 = 1, 400 do if watch.rank(roster, "gorgor", INN.name, shift4) == 4 then four = shift4 break end end
local function at4(t, extra) local o = at(t, g.x, g.y, extra) o.time = four * 1200 + t return o end
memory.watch = nil
local order = watch.order(roster, INN.name, four)
watch.step(at4(10), INN, rally)
expect(memory.watch.on == nil, "fourth in rank, nothing heard, but the shift's first 75 s: no stepping up yet", "")
watch.heard(order[2].name, "watch here " .. four .. " 2")
watch.heard(order[3].name, "watch here " .. four .. " 3")
local told4 = {}
local real_tell = wb.tell
wb.tell = function(p, t) told4[#told4 + 1] = p .. " " .. t return true end
watch.step(at4(100), INN, rally)
expect(memory.watch.on and string.find(said[#said], "stepping up for an empty post, rank 4", 1, true),
       "rank 1 unheard for a minute: the fourth steps up", said[#said])
expect(#told4 >= 1 and string.find(told4[1], "watch here " .. four .. " 4", 1, true), "and tells those after it that it is on watch", told4[1])
watch.heard(order[1].name, "watch here " .. four .. " 1")
watch.heard(order[2].name, "watch here " .. four .. " 2")
watch.heard(order[3].name, "watch here " .. four .. " 3")
watch.step(at4(110), INN, rally)
expect(memory.watch.on ~= nil, "rank 1 back: the fourth stays a minute first (no flapping)", "")
for t = 120, 160, 10 do
  for r = 1, 3 do watch.heard(order[r].name, "watch here " .. four .. " " .. r) end
  watch.step(at4(t), INN, rally)
end
expect(memory.watch.on ~= nil, "still within the minute", "")
for r = 1, 3 do watch.heard(order[r].name, "watch here " .. four .. " " .. r) end
watch.step(at4(175), INN, rally)
expect(memory.watch.on == nil, "a full minute with every place ahead filled: the fourth steps down", "")
-- A watcher eating or fighting still tells, from watch.tell on every tick.
memory.watch = { tell = { shift = four, rank = 2, to = { "a", "b" } }, told = four * 1200 }
told4 = {}
wb.tell = function(p, t) told4[#told4 + 1] = p .. " " .. t return true end
watch.tell(at4(31))
expect(#told4 == 2 and told4[1] == "a watch here " .. four .. " 2", "watch.tell sends every 30 s whatever the tick does", told4[1])
local dead = at4(70) dead.dead = true
told4 = {}
watch.tell(dead)
expect(#told4 == 0, "a dead watcher says nothing, so its post is filled", "")
wb.tell = real_tell

-- No roster read yet (just loaded): nobody stands on watch.
memory.watch = nil
local norally = { watching = false, roster = function() return nil end }
expect(watch.step(at(1400, g.x, g.y), INN, norally) == false and not norally.watching, "with no roster read yet, nobody is on watch", "")

-- rally.lua: a watcher offers past the five-minute rest, marked; the caller counts a watcher in time first.
memory = {}
local rmod = assert(loadfile(BRAINS .. "/world/rally.lua"))()
local told = {}
wb = setmetatable({ name = "Gorgor", log = function(t) said[#said + 1] = t end, tell = function(p, t) told[#told + 1] = t return true end,
                    kept_list = function() return {} end, kept = function() return {} end },
                  { __index = function() return none end })
local o = at(5000, 0, 0, { race = 2, map = 0 })
rmod.defends, rmod.watching = true, true
rmod.about = { town = "Innkeeper Shay", keen = true }
rmod.step(o)
expect(rmod.roster(o) == nil and memory.rally.read_at == 5000 - 2400 + 480,
       "just loaded: no roster until a pass two minutes on, once everyone has published a town", memory.rally.read_at)
memory.rally.answered_at = 4990
rmod.heard("victim", "rally help victim:9 0 50 0 1 30 30")
expect(told[#told] and string.find(told[#told], "^rally coming victim:9 50 32 %d+ w$"), "a watcher offers again at once, marked w", told[#told])
memory.rally = nil
rmod.watching = false
rmod.step(o)
memory.rally.call = { id = "me:1", sent = 4990, need = 1, foes = 1, total = 30, offers = {}, picking = true, arrived = 0 }
rmod.heard("near", "rally coming me:1 40 32 8")
rmod.heard("watcher", "rally coming me:1 90 32 15 w")
told = {}
rmod.step(at(5000, 0, 0, { race = 2, map = 0, level = 32 }))
expect(memory.rally.call.chosen and memory.rally.call.chosen[1] == "watcher", "the watcher in time is chosen before a nearer other", memory.rally.call.chosen and memory.rally.call.chosen[1])

-- A directory pass begun by the code before #208 (memory survives a reload) goes on without an error.
memory.rally.scan = { names = { "zagdan" }, i = 0, dir = {}, mine = "horde" }
wb = setmetatable({ name = "Gorgor", log = function() end, kept_list = function() return { "zagdan" } end,
                    kept = function() return { rally = { faction = "horde", town = "Innkeeper Shay", defends = true } } end },
                  { __index = function() return none end })
expect(pcall(rmod.step, at(6000, 0, 0, { race = 2 })), "a pass begun before #208 goes on without an error", "")

-- Only those at hand begin a watch: rally.refuge names the inn they would run to.
do
  local asked, nearest = 0, { name = "Innkeeper Shay" }
  local r = { watching = false, roster = function() return roster end, refuge = function() asked = asked + 1 return nearest end }
  local first = 0
  while watch.rank(roster, "gorgor", INN.name, first) > 1 do first = first + 1 end
  local function o(t, x) local v = at(t, x, -942) v.time = first * 1200 + t return v end
  memory.watch, nearest = nil, { name = "Innkeeper Adegwa" }
  expect(watch.step(o(10, 3000), INN, r) == false and not memory.watch.on and not r.watching and not memory.watch.tell, "another inn is nearer: no watch, and it tells nobody that it stands", "")
  for t = 11, 39 do watch.step(o(t, 3000), INN, r) end
  expect(asked == 1, "where it is, is asked once in 30 s", asked)
  nearest = { name = "Innkeeper Shay" }
  expect(watch.step(o(40, 50), INN, r) == true and memory.watch.on, "come home within the shift: it takes its post", "")
  nearest = { name = "Innkeeper Adegwa" }
  expect(watch.step(o(80, 3000), INN, r) == true and memory.watch.on, "a watch begun goes on wherever it is drawn", "")
  memory.watch, nearest = nil, nil
  r.refuge = function() return nil end
  expect(watch.step(o(90, 3000), INN, r) == false, "no inn known at all: no watch", "")
end

if bad > 0 then error(bad .. " wrong") end
