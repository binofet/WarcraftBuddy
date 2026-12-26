-- A chance five's quest item inside (dungeon/chance.lua, chance.inside): the
-- holder's own step, with its own things in place, between fights only.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local inc, said, told, left, store
local function plain(n)   -- as the client: beside the policy, then one up; `under` is the policy's folder
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/" .. UNDER .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
    if not f then error("include: cannot read " .. n) end
    inc[n] = f() or true
  end
  return inc[n]
end
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local function start(name, under)
  UNDER, inc, said, told, left = under, {}, {}, {}, 0
  include = plain
  decide, on_input, on_message, on_invite = nil, nil, nil, nil
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, tell = function(n, t) told[#told + 1] = n .. " " .. t end,
    kept = function() return copy(store) end, keep = function(k) store = copy(k) end, leave_party = function() left = left + 1 end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
end
local function obs_at(sec, map, mates)
  local o = { tick = sec * 4, time = sec, guid = "0000000000000300", map = map, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 0,
    max_power = 1000, power_type = 1, base_mana = 300, level = 24, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, quests = {},
    errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for i, n in ipairs(mates or {}) do
    o.party[i] = { name = n, guid = "000000000000040" .. i, in_view = false, online = true, distance = 99, health = 900, max_health = 900, power = 900,
      max_power = 1000, power_type = 0, level = 24, dead = false }
  end
  return o
end
local function walked(sec, map, mates, x) local o = obs_at(sec, map, mates) o.x = x return o end
local function heard(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return true end end return false end
local function word(text) for _, t in ipairs(told) do if string.find(t, text, 1, true) then return true end end return false end
local FIVE = "party Tanko Healo Mago Lokko Roga wc"
local party = function() assert(loadfile(BRAINS .. "/dungeon/party.lua"))() end


store = {}
local mine, chance, asked, answer, seen
local function hold(who, five)
  start(who, "world")
  mine = { quest = "theirs" }
  memory = mine
  decide, on_input, on_message, on_invite = function() end, function() end, function() end, function() end
  asked, answer, seen = 0, true, nil
  chance = include("dungeon/chance")
  store = {}
  chance.begin({ "tanko", "healo", "mago", "lokko", "roga" }, "wc")
  local d, walk = decide, wb.move_to
  chance.inside = function()
    asked = asked + 1
    seen = memory == mine and memory.quest == "theirs" and include == plain and decide == d and wb.move_to == walk
    if answer == "fault" then error("broken") end
    return answer
  end
end
local function ticks(from, to, phase, change)
  for t = from, to do
    local o = obs_at(0, 43, { "Tanko" }) o.tick, o.time = t, t / 4
    if change then change(o) end
    chance.message("tanko", "st " .. phase .. " 43 5.0 0.0 0.0 none 0.0 0.0 0.0 none 0 0 0")
    chance.tick(o)
  end
end
hold("Mago") ticks(4000, 4060, "ready")
expect(asked > 0 and seen, "asked between fights, with the holder's memory, include and walking", asked)
expect(memory == mine and include == plain and mine.quest == "theirs", "and all of it back after")
expect(not heard("chance five: "), "no fault", said[#said])
local busy = false
for _, t in ipairs(told) do if string.find(t, "tanko hi 43 damage 0 1 ", 1, true) then busy = true end end
expect(busy, "the party hears that we are busy")
ticks(4061, 4400, "ready")
local n = asked
expect(n >= 235 and n <= 245 and heard("a minute at a quest inside is over"), "a minute at most", n)
hold("Mago") answer = false ticks(4000, 4060, "ready")
expect(asked >= 4 and asked <= 8, "nothing there: a look every two seconds", asked)
hold("Mago") ticks(4000, 4060, "pull")
expect(asked == 0, "not while the tank pulls", asked)
hold("Mago") ticks(4000, 4060, "ready", function(o) o.in_combat = true end)
expect(asked == 0, "not in a fight", asked)
hold("Mago") ticks(4000, 4060, "ready", function(o) o.party[1].dead = true end)
expect(asked == 0, "not with one of ours dead", asked)
hold("Mago") ticks(4000, 4060, "ready", function(o) o.map = 1 end)
expect(asked == 0, "not outside", asked)
hold("Mago")
wb.auras = function() return { { spell = 430 } } end
wb.spell = function(id) return id == 430 and { name = "Drink" } or nil end
ticks(4000, 4060, "ready")
expect(asked == 0, "not up from our drink", asked)
hold("Mago") answer = "fault" ticks(4000, 4060, "ready")
expect(asked == 1 and heard("the quest step inside:") and memory == mine and include == plain, "a fault in it: said once, all back, the party goes on", asked)
hold("Mago") chance.inside = nil ticks(4000, 4040, "ready")
expect(not heard("chance five: "), "none given: nothing asked", said[#said])
hold("Mago") mine.dungeon_memory.quest_turn = { look = "x" } ticks(4000, 4040, "ready")
expect(asked > 0 and not heard("chance five: "), "memory of another shape: made anew", said[#said])
if bad > 0 then error(bad .. " wrong") end
