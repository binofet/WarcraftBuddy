-- Nobody turns about on the spot (world/life.lua: away, shun). The body as the client has it: seven yards a second toward
-- the last place asked for; an about-turn is a new heading more than 120 degrees off the last. The cameras show
-- nobody who does it 20 times in ten seconds; in normal play it is 8 at most (the coordinator, 26 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, body, wall = {}, nil, nil
wb = setmetatable({ log = function(t) said[#said + 1] = t end, cooldown = function() return 1 end, kept = function() return {} end, sit = function() end,
  stop = function() body.to = nil end,
  move_to = function(x, y)
    if wall and wall(x, y) then return false, "no path" end
    body.to = { x, y }
    return true
  end }, { __index = function() return function() end end })
local life, travel
-- units: { x, y, level, entry }; work: where our work lies, if any. The most about-turns in any ten seconds, and the body.
local function play(units, ticks, work, sick, mem)
  inc, said = {}, {}
  memory = { quest = {}, stats = { idle = 0, stuck = 0 }, life = mem or {} }
  life, travel = include("life"), include("travel")
  include("quest").dread = function() return { [99] = { name = "Dreaded", level = 40 } } end
  body = { x = 0, y = 0 }
  local turns, most, heading, near, held = {}, 0, nil, math.huge, 0
  for t = 1000, 1000 + ticks do
    local list = {}
    for i, u in ipairs(units) do
      local d = math.sqrt((u[1] - body.x) ^ 2 + (u[2] - body.y) ^ 2)
      near = math.min(near, d)
      if d < 100 then list[#list + 1] = { guid = "u" .. i, entry = u[4] or 5, name = "Dreaded", level = u[3], x = u[1], y = u[2], z = 0, distance = d, hostile = true, health = 100, max_health = 100 } end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    local o = { tick = t, time = t / 4, map = 0, x = body.x, y = body.y, z = 0, level = 20, race = 1, class = 1, health = 100, max_health = 100, moving = body.to ~= nil, in_combat = false,
                units = list, objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = sick and { { spell = 15007 } } or {} }
    if sick then life.sit_out(o, memory.life)
    elseif life.shun(o) then held = held + 1
    elseif work then travel.to(o, { map = 0, x = work[1], y = work[2], z = 0 }, 5) end
    if body.to then
      local dx, dy = body.to[1] - body.x, body.to[2] - body.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then body.x, body.y, body.to = body.to[1], body.to[2], nil
      else
        local h = math.atan2(dy, dx)
        if heading and math.cos(h - heading) < -0.5 then turns[#turns + 1] = t end
        heading = h
        body.x, body.y = body.x + dx / d * 1.75, body.y + dy / d * 1.75
      end
    end
    local n = 0
    for _, at in ipairs(turns) do if t - at < 40 then n = n + 1 end end
    most = math.max(most, n)
  end
  return most, near, held
end
-- Sick between two Blackrock Sentries, as at -9464 -3053.
local most = play({ { 36.6, 0, 22 }, { -36.9, 0, 22 } }, 1200, nil, true)
local clear = math.min(math.sqrt((body.x - 36.6) ^ 2 + body.y ^ 2), math.sqrt((body.x + 36.9) ^ 2 + body.y ^ 2))
expect(most <= 2, "sick between two: no turning about", most)
expect(clear > 40 and not body.to, "and off to where it is clear of both, and sat down", clear)
most = play({ { 30, 0, 22 }, { -30, 0, 22 }, { 0, 30, 22 }, { 0, -30, 22 }, { 70, 0, 22 }, { -70, 0, 22 }, { 0, 70, 22 }, { 0, -70, 22 }, { 45, 45, 22 }, { -45, 45, 22 }, { 45, -45, 22 }, { -45, -45, 22 } }, 1200, nil, true)
expect(most <= 2 and body.x == 0 and body.y == 0, "all round and nowhere clearer: it stays", most .. " " .. body.x .. " " .. body.y)
most = play({ { 20, 0, 22 } }, 400, nil, true)
expect(body.x <= -20 and most == 0, "one alone: straight off from it, as before", body.x)
wall = function(x) return x < -10 end
most = play({ { 20, 0, 22 } }, 400, nil, true)
expect(most <= 2 and math.sqrt((body.x - 20) ^ 2 + body.y ^ 2) > 40, "no way straight off: the next best place", body.x .. " " .. body.y)
wall = nil
-- One it dreads stands between it and its work.
local near, held
most, near, held = play({ { 60, 0, 40, 99 } }, 1200, { 300, 0 })
expect(most <= 4, "a dreaded one on the way to work: no turning about at 45 yards", most)
expect(held > 20, "it does keep off, the fifty yards", held)
most = play({ { 60, 5, 40, 99 }, { 62, -6, 40, 99 }, { -45, 0, 24 } }, 1200, { 300, 0 })
expect(most <= 4, "two dreaded ones ahead, a hostile behind: no turning about either", most)
expect(pcall(play, { { 30, 0, 40, 99 } }, 40, { 300, 0 }, false, { off_to = "x", off_try = {}, shun_on = "u1", shun_from = 1, shun_seen = 1, shun_dist = 1 }), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
