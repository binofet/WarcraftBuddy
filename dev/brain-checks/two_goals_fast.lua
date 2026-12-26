-- Two parts of the policy asking for two places in turn, tick by tick: ended within seconds (world/travel.lua, end_pacing).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, body = {}, nil
wb = setmetatable({ log = function(t) said[#said + 1] = t end, cooldown = function() return 1 end, kept = function() return {} end, xp = function() return 5 end,
  stop = function() body.to = nil end, move_to = function(x, y) body.to = { x, y } return true end }, { __index = function() return function() end end })
-- goal(tick, stuck): where to; the tick from which it was one way for good, about-turns in all, and the seconds till it was said.
local function play(ticks, goal, pace)
  inc, said, memory = {}, {}, { travel = pace and { pace = pace } or nil }
  local travel = include("travel")
  body = { x = 0, y = 0 }
  local turns, heading, told = 0, nil, nil
  for t = 1000, 1000 + ticks do
    local o = { tick = t, time = t / 4, map = 0, x = body.x, y = body.y, z = 0, level = 26, race = 1, class = 1, health = 100, max_health = 100, moving = body.to ~= nil, in_combat = false,
                units = {}, objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {} }
    local g = goal(t, body)
    if g then travel.to(o, { map = 0, x = g[1], y = g[2], z = 0 }, 5) end
    if not told and #said > 0 then told = (t - 1000) / 4 end
    if body.to then
      local dx, dy = body.to[1] - body.x, body.to[2] - body.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then body.x, body.y, body.to = body.to[1], body.to[2], nil
      else
        local h = math.atan2(dy, dx)
        if heading and math.cos(h - heading) < -0.5 then turns = turns + 1 end
        heading = h
        body.x, body.y = body.x + dx / d * 1.75, body.y + dy / d * 1.75
      end
    end
  end
  return turns, told
end
-- Vunfay, 26 December, 16:32: -5180 -1740 and -4758 -1025 from -4916 -1475.
local A, B = { -264, -265 }, { 158, 450 }
local turns, told = play(240, function(t) return t % 2 == 0 and A or B end)
expect(turns <= 12, "two places in turn each tick: twelve about-turns at most in a minute", turns)
expect(told and told < 5 and said[1]:find("two goals in turn", 1, true), "and said", told)
expect(body.x < -200, "it goes to the nearer", body.x)
turns = play(240, function(t) return math.floor(t / 2) % 2 == 0 and A or B end)
expect(turns <= 12, "every two ticks: the same", turns)
turns, told = play(100, function(t) return math.floor(t / 20) % 2 == 0 and A or B end)
expect(not told, "a new mind every five seconds: nothing yet", tostring(said[1]))
turns, told = play(100, function() return A end)
expect(turns == 0 and not told, "one place: nothing", told)
turns, told = play(100, function(t) return { 900, t * 5 } end)
expect(not told, "one that moves on: nothing", tostring(said[1]))
expect(pcall(play, 60, function(t) return t % 2 == 0 and A or B end, { map = 0, x = 0, y = 0, at = 990, xp = 5, n = 3, goals = {}, turned = "x" }), "a memory of another shape: no error")
expect(pcall(play, 60, function(t) return t % 2 == 0 and A or B end, { map = 0, x = 0, y = 0, at = 990, xp = 5, n = 3, goals = {}, turned = { "x" } }), "nor of that")
if bad > 0 then error(bad .. " wrong") end
