-- A quest's creature that stands nowhere and comes when a thing is used (quest_callers.lua): the thing is walked to and
-- used on foot; and a class chain counts as under way only while its spell is wanted and not known (class_trip.lua).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
    inc[n] = assert(f, n)()
  end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, book, riding, used, refused
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, book, riding, used, refused = {}, {}, {}, {}, false, 0, 0
  wb = setmetatable({ name = "Zagdan", log = function(t) said[#said + 1] = t end,
    spellbook = function() return book end,
    quest = function(id) return { id = id, level = -1, next = ({ [1818] = 1819, [1718] = 1719, [1505] = 1498 })[id] or 0, objectives = "" } end,
    spawns = function(e) return e == 2131 and { { x = 2250, y = 300, z = 35 } } or {} end,         -- Ulag, 6390, stands nowhere
    object_spawns = function(e) return e == 104593 and { { x = 2376, y = 360, z = 38 } } or {} end,
    ground_levels = function() return 5, 10 end,
    mounted = function() return riding end, dismount = function() riding = false end,
    use_object = function() if riding then refused = refused + 1 else used = used + 1 end return true end },   -- as the server: 64 from the saddle
    { __index = function() return function() end end })
  return include("class_trip"), include("quest")
end
local ulag = { id = 1819, complete = false, objectives = { { kind = "creature", id = 6390, have = 0, need = 1, done = false } } }
local islander = { id = 1718, complete = true, objectives = {} }
local function obs(tick, x, quests, objects)
  return { tick = tick, map = 0, x = x, y = 360, z = 38, level = 49, class = 1, race = 2, health = 100, max_health = 100, power = 0, max_power = 100, free_slots = 10,
           in_combat = false, moving = false, quests = quests, units = {}, objects = objects or {}, party = {}, presses = {}, items = {}, auras = {}, errands = {}, guid = "me" }
end
local where = "going"
local function go() return where end
local trigger = { guid = "T", entry = 104593, name = "Mausoleum Trigger", type = 10, marked = true, ready = true, x = 2376, y = 360, z = 38, distance = 2 }

local ct = setup()
where = "going"
expect(ct.step(obs(1000, 1000, { ulag }), go) == true and has("class trip set out for the work of quest 1819: thing 104593 at 2376 360"), "Ulag stands nowhere: to the thing that calls him", said[#said])
where, riding = "there", true
ct.step(obs(1001, 2375, { ulag }, { trigger }), go)
for t = 1002, 1012 do ct.step(obs(t, 2375, { ulag }, { trigger }), go) end
expect(used == 1 and refused == 0, "used once, and on foot", used .. " used, " .. refused .. " refused")
expect(memory.class_trip.trip ~= nil, "waits there for him")
ct.step(obs(1030, 2375, { { id = 1819, complete = true, objectives = {} } }), go)
expect(memory.class_trip.trip == nil and has("class trip: quest 1819 done"), "killed: the trip is over", said[#said])

ct = setup()
where = "going" ct.step(obs(1000, 1000, { ulag }), go)
where = "there"
for t = 1001, 1130 do ct.step(obs(t, 2375, { ulag }, {}), go) end
expect(has("used, and nobody to fight came") and memory.class_trip.trip == nil, "nobody came in half a minute: left", said[#said])
said = {}
ct.step(obs(1500, 2375, { ulag }), go)
expect(not has("set out"), "and not again within the hour", said[#said])
ct.step(obs(16000, 2375, { ulag }), go)
expect(has("set out for the work of quest 1819"), "after it: again", said[#said])

ct = setup()
book = { { id = 71, name = "Defensive Stance" } }
ct.step(obs(1000, 1000, { ulag }), go)
expect(not has("set out"), "who knows the stance does not go", said[#said])

ct = setup()
where = "going"
expect(ct.step(obs(1000, 1000, { islander }), go) == true and has("class trip set out for quest 1818 (spell 8121)"), "another chain's quest in the log: sent for the stance all the same", said[#said])
ct = setup()
ct.step(obs(1000, 1000, { { id = 1818, complete = false, objectives = {} } }), go)
expect(has("a class chain under way"), "a step of the wanted chain in the log: carried on, no second one", said[#said])

-- quest.lua by itself: the place is known, so nobody searches; and any marked thing is used on foot.
local _, quest = setup()
riding = true
quest.step(obs(10, 2375, { ulag }, { trigger }), function() return "going" end)
quest.step(obs(11, 2375, { ulag }, { trigger }), function() return "going" end)
expect(used == 1 and refused == 0, "a marked thing: down from the saddle first", used .. " used, " .. refused .. " refused")
_, quest = setup()
local to
quest.step(obs(2000, 1500, { ulag }), function(_, p) to = p return "going" end)
expect(to and to.x == 2376 and not has("searching for quest 1819"), "within a walk: straight there, no search", said[#said])
if bad > 0 then error(bad .. " wrong") end
