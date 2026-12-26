-- Running on the spot is ended (world/travel.lua): of two goals asked in turn the
-- nearer is kept, and for one goal with two ways the list of enemies is held.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, xp, routes, told, travel, me
local function setup(old)
  inc, memory, said, xp, routes, told, me = {}, { travel = old }, {}, 0, {}, 0, { x = -4865, y = -1113 }
  wb = setmetatable({ name = "Soxtok", log = function(l) said[#said + 1] = l end, xp = function() return xp, 1000 end,
    path = function(x, y, z) return { points = { { x, y, z } } } end, ground_levels = function() return 5, 5 end,
    avoid = function() told = told + 1 end,
    move_to = function(x, y) routes[#routes + 1] = math.floor(x + 0.5) return true, 1 end, cooldown = function() return 999 end },
    { __index = function() return function() end end })
  travel = include("travel")
end
local function obs(t, fight) return { tick = t, map = 0, x = me.x, y = me.y, z = 502, level = 23, race = 3, guid = "0000000000000279", moving = true, move_remaining = 700,
  units = {}, objects = {}, items = {}, errands = {}, auras = {}, health = 100, max_health = 100, money = 0, in_combat = fight or false } end
local function has(w) for _, l in ipairs(said) do if l:find(w, 1, true) then return l end end end
local NEAR, FAR = { map = 0, x = -4822, y = -1155, z = 502 }, { map = 0, x = -3828, y = -832, z = 502 }
-- Four ticks the one, four the other; the far one's caller goes to the near one when refused, as life.lua goes on.
local function pace(from, ticks, fight, each)
  local near, far, no = 0, 0, 0
  for t = from, from + ticks do
    if each then each(t) end
    local first = math.floor(t / 4) % 2 == 0 and NEAR or FAR
    me.x = me.x + (first == NEAR and 0.5 or -0.5)
    local how = travel.to(obs(t, fight), first, 5)
    if how == "stuck" then no = no + 1 travel.to(obs(t, fight), NEAR, 5) near = near + 1 elseif first == NEAR then near = near + 1 else far = far + 1 end
  end
  return near, far, no
end
setup()
pace(1000, 100)
expect(not has("two goals in turn"), "under half a minute: nothing yet", said[1])
pace(1101, 60)
expect(has("two goals in turn, -4822 -1155 and -3828 -832: the nearer kept"), "then the nearer is kept, and it is said", said[#said])
expect(memory.travel.losses == 1 and memory.travel.lost >= 30 and memory.travel.lost <= 41, "the time it cost is kept for the life's record", memory.travel.lost)
local n = #routes
local near, far, no = pace(1162, 200)
expect(far == 0 and no > 80, "the other is refused", far .. " " .. no)
expect(#routes - n < 12, "and the ways asked for are few again", #routes - n)
pace(1363, 800)
near, far = pace(2400, 60)
expect(far > 0, "after five minutes it may be gone to again", far)

setup()
pace(1000, 1000, false, function(t) if t % 90 == 0 then xp = xp + 40 end end)
expect(not has("two goals"), "with experience gained: hunting, left alone", said[#said])
expect(memory.travel.lost == nil, "and no time counted as lost", memory.travel.lost)
setup()
pace(1000, 400, true)
expect(not has("two goals"), "in a fight: left alone", said[#said])

-- One goal, and another list of enemies every two seconds: asked anew each time.
local function flip(from, ticks, r)
  local before = #routes
  for t = from, from + ticks do
    me.x = me.x + (math.floor(t / 8) % 2 == 0 and 0.5 or -0.5)      -- to and fro, as they ran
    local o = obs(t)
    if t % 8 == 0 then travel.beware(o, { { -4845, -1113, r }, { -4865 + 13 * (math.floor(t / 8) % 5), -1080, r } }) end
    travel.to(o, FAR, 5)
  end
  return #routes - before
end
setup()
local first = flip(1000, 160, 18)
expect(has("a new way to -3828 -832"), "two ways to one goal: said", first .. " " .. tostring(said[#said]))
local start = 1161
expect(flip(start, 160, 18) <= 5, "and the list held: few new ways in the next forty seconds", #routes)
setup()
flip(1000, 160, 18)
local calls = told
flip(1161, 80, 25)
expect(told > calls, "one three levels over us is told of all the same", told - calls)
-- The list moves on after the minute.
setup()
flip(1000, 160, 18)
calls = told
travel.beware(obs(1700), { { me.x + 60, me.y + 60, 18 } })
expect(told > calls, "after the minute the list is told as before", told - calls)
-- The hold did not help, or cannot: the goal itself is refused.
setup()
flip(1000, 160, 18)
expect(not has("not there for five minutes"), "held first, not refused")
flip(1161, 700, 18)
expect(has("still a new way to -3828 -832"), "pacing on after the minute: said", said[#said])
local whole = 860 / 4
expect(memory.travel.losses >= 2 and memory.travel.lost >= 60 and memory.travel.lost <= whole - 60, "both times are counted, the minute's hold is not", memory.travel.lost)
setup()
flip(1000, 125, 25)
expect(has("not there for five minutes") and not has("held for a minute"), "one three levels over us on the list: refused at once", said[#said])
expect(travel.to(obs(1130), FAR, 5) == "stuck", "and its caller is told")
expect(travel.to(obs(1130), NEAR, 5) == "going", "another goal is not")
expect(travel.to(obs(2400), FAR, 5) == "going", "after five minutes it may be gone to again")
setup()
FAR = { map = 0, x = -4865, y = -1073, z = 502 }
flip(1000, 900, 25)
expect(#routes > 60 and not has("not there for five minutes"), "a goal 40 yd off, maybe the step away from it: never refused", #routes .. " " .. tostring(said[#said]))
-- A ghost keeps off nothing: Urksyn, sent round the place it had died at.
setup()
local list
wb.avoid = function(l) list = l end
memory.quest = { falls = { { map = 0, x = -4840, y = -1113, level = 23, times = 1 }, { map = 0, x = -4800, y = -1113, level = 23, times = 2 } } }
travel.beware(obs(1000), { { -4845, -1100, 25 } })
expect(list and #list == 4, "alive: round two places of death, an enemy, and the slope under Stormwind", list and #list)
local o = obs(1008) o.ghost = true
travel.beware(o, nil)
expect(list and #list == 1 and list[1][1] == -7168, "a ghost: round that slope only", list and #list)
travel.beware(obs(1016), nil)
expect(list and #list >= 3, "up again: as before", list and #list)
-- Of another shape.
setup({ yield = 5, same_list = "x", pace = { map = 0, x = -4865, y = -1113, at = 990, xp = 0, n = 3, goals = {} } })
expect(pcall(pace, 1000, 300), "memory of another shape: no fault")
setup({ yield = { 3, { x = 1 }, { map = 0, x = -3828, y = -832, till = 9e9 } } })
expect(travel.to(obs(1000), FAR, 5) == "going", "a refusal without a true end is none")
if bad > 0 then error(bad .. " wrong") end
