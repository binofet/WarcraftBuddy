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
local function play(units, ticks, work, sick, mem, tired)
  inc, said = {}, {}
  memory = { quest = {}, stats = { idle = 0, stuck = 0 }, life = mem or {} }
  life, travel = include("life"), include("travel")
  include("quest").dread = function() return { [99] = { name = "Dreaded", level = 40 } } end
  body = { x = 0, y = 0 }
  local turns, most, heading, near, held = {}, 0, nil, math.huge, 0
  for t = 1000, 1000 + ticks do
    local list = {}
    if units.look then units.look() end
    for i, u in ipairs(units) do
      local d = math.sqrt((u[1] - body.x) ^ 2 + (u[2] - body.y) ^ 2)
      near = math.min(near, d)
      if d < 100 then list[#list + 1] = { guid = "u" .. i, entry = u[4] or 5, name = "Dreaded", level = u[3], x = u[1], y = u[2], z = 0, distance = d, hostile = true, is_player = u[5], health = 100, max_health = 100 } end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    local o = { tick = t, time = t / 4, map = 0, x = body.x, y = body.y, z = 0, level = 20, race = 1, class = 1, health = 100, max_health = 100, moving = body.to ~= nil, in_combat = false,
                units = list, objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = sick and { { spell = 15007 } } or {} }
    if tired then o.health = 50 end
    if sick then life.sit_out(o, memory.life)
    elseif tired and life.rest_off(o, memory.life) then held = held + 1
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
-- A camp ahead of the walk off, in sight at 45 yards only.
do
  local camp, least = { -52, 0 }, math.huge
  local units = { { 40, 0, 40, 99 } }
  local seen
  units.look = function()
    local d = math.sqrt((body.x - camp[1]) ^ 2 + (body.y - camp[2]) ^ 2)
    least = math.min(least, d)
    if d <= 45 and not seen then seen = true units[2] = { camp[1], camp[2], 24 } end
  end
  play(units, 200, { 0, 60 })
  expect(seen and least > 35, "a camp come in sight ahead: not walked up to", least)
end
-- Tired, an enemy player at 30 yards, and a rest that would step back toward it.
most, near, held = play({ { 30, 0, 20, 5, true } }, 400, { 60, 0 }, false, nil, true)
expect(most <= 4 and held > 20, "off from an enemy player to rest: the whole way, no turning at 40 yards", most .. " " .. held)
-- With wolves on the other three sides, each nearer to the place chosen than to us: off from the player all the same.
most = play({ { 30, 0, 20, 5, true }, { -60, 0, 20 }, { 0, 90, 20 }, { 0, -90, 20 } }, 80, nil, false, nil, true)
local off = math.sqrt((body.x - 30) ^ 2 + body.y ^ 2)
expect(most <= 2 and off > 40, "an enemy player on one side, wolves on the others: off from the player", most .. " " .. off)
if bad > 0 then error(bad .. " wrong") end
