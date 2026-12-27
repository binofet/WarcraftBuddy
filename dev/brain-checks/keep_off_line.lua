-- Keeping off a dreaded creature is no line to turn on: one retreat walked to its end, then on with the
-- work, its kind let be there for ten minutes (world/life.lua, shun). Characters turned about up to
-- forty times in ten seconds on the stream (26 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, goal, way = {}, nil, "going"
local function count(t) local n = 0 for _, l in ipairs(said) do if l:find(t, 1, true) then n = n + 1 end end return n end
wb = setmetatable({ log = function(t) said[#said + 1] = t end, cooldown = function() return 1 end }, { __index = function() return function() end end })
memory = { quest = {}, stats = { idle = 0, stuck = 0 }, life = {} }
local life = include("life")
local travel = include("travel")
travel.to = function(o, to) if (to.x - o.x) ^ 2 + (to.y - o.y) ^ 2 < 25 then return "there" end goal = to return way end
include("quest").dread = function() return { [3771] = { name = "Thistlefur Shaman", level = 23 }, [3772] = { name = "Another", level = 23 } } end
local function look(t, x, units, more)
  local o = { tick = t, map = 1, x = x, y = 0, z = 0, level = 19, health = 100, max_health = 100, moving = true, in_combat = false, units = {},
              objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {} }
  for i, u in ipairs(units) do
    if math.abs(x - u[2]) < 100 then
      o.units[#o.units + 1] = { guid = "s" .. i, entry = u[1], name = "Thistlefur Shaman", level = 23, distance = math.abs(x - u[2]), x = u[2], y = 0, z = 0, hostile = u[3] ~= false }
    end
  end
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
-- Our work lies beyond it, at -200: seven yards a second, a quarter of a second a tick. The most about-turns in ten seconds.
local function live(from, ticks, x, units)
  local turns, was, most = {}, nil, 0
  for t = from, from + ticks do
    goal = nil
    if not life.shun(look(t, x, units)) then goal = { x = -200 } end
    local dir = goal.x > x and 1 or -1
    if was and dir ~= was then turns[#turns + 1] = t end
    was = dir
    x = x + dir * 1.75
    local n = 0
    for _, at in ipairs(turns) do if at > t - 40 then n = n + 1 end end
    most = math.max(most, n)
    if x <= -200 then return most, #turns, t - from end
  end
  return most, #turns, nil
end
local most, all, took = live(1000, 2400, 60, { { 3771, 0 } })
expect(most <= 2 and all == 2, "one there: away once and back once, no more", most .. " in ten seconds, " .. all .. " in all")
expect(took and took < 300, "and past it to our work", took)
expect(count("keeping off Thistlefur Shaman (23)") == 1, "said once", count("keeping off"))
memory.life = {}
most, all = live(5000, 2400, 60, { { 3771, 0 }, { 3771, 10 }, { 3772, -10 } })
expect(most <= 4 and all <= 4, "a camp of them: once for each kind", most .. " in ten seconds, " .. all .. " in all")

-- What does not attack at sight is walked by.
memory.life = {}
expect(life.shun(look(9000, 40, { { 3771, 0, false } })) == false, "neutral to us: walked by")
-- The retreat goes on when it is out of sight, and ends when something else had the turn.
memory.life = {}
expect(life.shun(look(9000, 40, { { 3771, 0 } })) == true and goal.x == 90, "met: fifty yards off", goal and goal.x)
expect(life.shun(look(9001, 50, {})) == true, "out of sight: walked on to its end")
expect(life.shun(look(9002, 88, {})) == false, "there: on with our work")
memory.life = {}
life.shun(look(9000, 40, { { 3771, 0 } }))
expect(life.shun(look(9030, 60, {})) == false, "a fight between: not taken up again")
-- No way off.
memory.life, way = {}, "stuck"
local held = 0
for t = 9000, 9040 do if life.shun(look(t, 40, { { 3771, 0 } })) then held = held + 1 end end
expect(held == 0 and count("no way off, on with our work") == 1, "no way off, to any place: on with our work, said once", held .. " " .. count("no way off"))
way = "going"
-- Let be on that ground only, and for ten minutes.
local one = { { 3771, 0 } }
memory.life = { shun_kind = { [3771] = { at = 8000, map = 1, x = 40, y = 0 } } }
expect(life.shun(look(9000, 40, one)) == false, "let be here")
memory.life = { shun_kind = { [3771] = { at = 8000, map = 1, x = 400, y = 0 } } }
expect(life.shun(look(9000, 40, one)) == true, "on other ground: out of its way")
memory.life = { shun_kind = { [3771] = { at = 9000 - 2401, map = 1, x = 40, y = 0 } } }
expect(life.shun(look(9000, 40, one)) == true, "ten minutes on: out of its way again")
memory.life = { shun_on = "s1", shun_from = 5, shun_sum = { last = 3 }, off_to = "x", shun_kind = 7 }
expect(pcall(life.shun, look(9000, 40, one)), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
