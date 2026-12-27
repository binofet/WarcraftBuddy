-- Finished quests and where they are taken (world/quest.lua): not carried back to the giver when the taker stands over the
-- sea, and a thing far over or under us is no thing at hand. Quests and places as on 26 December.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local used, near = {}, {}
memory = {}
wb = setmetatable({ log = function() end, ground_levels = false, quest = function() return { level = 18, needs = {} } end,
  quest_givers = function() return {} end,       -- the client does not know who takes them
  spawns = function() return {} end,
  quests_of = function(entry, kind) return entry == 76 and kind == "object" and { { quest = 248, ender = true } } or {} end,
  use_object = function(g) used[#used + 1] = g return 1 end, dialog = function() end, approach = function(g) near[#near + 1] = g return true end },
  { __index = function() return function() end end })
local quest = include("quest")
local function obs(tick, o)
  local r = { tick = tick, map = 1, x = -900, y = 250, z = 130, level = 20, race = 6, class = 1, moving = false, units = {}, objects = {}, party = {}, presses = {}, errands = {}, items = {}, quests = {}, free_slots = 5 }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
local function done(id) return { id = id, objectives = {}, complete = true } end
local went
local function go(_, p) went = p return "going" end
quest.round(obs(1), go)
memory.quest.from[1065] = { map = 1, x = -521, y = -2641, z = 96 }
memory.quest.from[99999] = { map = 1, x = -521, y = -2641, z = 96 }
quest.round(obs(100, { x = -3500, y = -2641, quests = { done(1065) } }), go)
expect(went == nil, "1065, whose taker stands in Tarren Mill: not back to the Crossroads", went and went.x)
quest.round(obs(200, { x = -3500, y = -2641, quests = { done(99999) } }), go)
expect(went and went.x == -521, "one whose taker nobody knows: back to where it was given, as ever", went and went.x)

-- 248's looking glass on its tower, 25 yd over us; then beside it.
local function at(tick, z)
  quest.talk(obs(tick, { x = -9296, y = -2943, z = z, map = 0, race = 1, quests = { done(248) },
    objects = { { guid = "glass", entry = 76, type = 2, distance = 1, x = -9296.65, y = -2943.81, z = 164.84, name = "Looking Glass" } } }))
end
at(300, 140)
expect(#used == 0 and #near == 1, "25 yd over us: walked to, not pressed", #used .. " / " .. #near)
for t = 301, 480 do at(t, 140) end
local tried = #near
for t = 481, 700 do at(t, 140) end
expect(#used == 0 and tried > 0 and #near == tried, "no way up in forty seconds: let be for a while", tried .. " / " .. #near)
memory.quest.no_take, memory.quest.skip = nil, {}
at(800, 164)
expect(used[1] == "glass", "beside it: opened", #used)
if bad > 0 then error(bad .. " wrong") end
