-- The look back at the camera (world/glance.lua): only when filmed, walking and at ease; one stop, one turn, then on.
-- The stand-in stops a tick after it is told to. That the picture shows a face, it does not prove: that is the camera's part.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local me, kept, said, films, turns, stops
memory = {}
wb = { kept = function() return kept end, keep = function(k) kept = k end, log = function(t) said[#said + 1] = t end, watched = function() return films end,
       stop = function() stops = stops + 1 me.halt = true end, face = function(f) assert(not me.moving, "turned while walking") turns = turns + 1 me.facing = f end,
       riding = function() return me.riding end }
local glance = assert(loadfile(BRAINS .. "/world/glance.lua"))()
math.randomseed(7)
local function begin() me = { moving = true, facing = 1, map = 0, units = {}, time = 100 } kept, said, films, turns, stops, memory = {}, {}, 1, 0, 0, {} end
local function tick(n, change)
  local held = 0
  for _ = 1, n do
    me.time = me.time + 0.25
    if me.halt then me.moving, me.halt = false, nil end
    for k, v in pairs(change or {}) do me[k] = v end
    if glance.step(me) then held = held + 1 elseif not me.still then me.moving = true end
  end
  return held
end

begin()
glance.input("glance now")
local held = tick(60)
expect(turns == 1 and stops == 1 and #said == 1 and said[1]:find("glance: looks at the camera", 1, true), "asked for: one stop, one turn, one line", turns .. " " .. stops)
expect(math.abs(me.facing - (1 + math.pi)) < 0.01, "turned about", me.facing)
expect(held >= 20 and held <= 21, "five seconds, then on", held / 4)

begin()
tick(4 * 3600 * 50)
expect(turns == 0, "by itself never, however long it is filmed: the talk asks", turns)
begin() glance.input("glance 30") tick(4 * 3600 * 50)
expect(turns > 60 and turns < 140, "told once in thirty minutes: about a hundred times in fifty hours", turns)
begin() glance.input("glance 30") films = nil tick(4 * 3600 * 5)
expect(turns == 0, "nobody films: never", turns)
begin() glance.input("glance off") tick(4 * 3600 * 5)
glance.input("glance now") tick(40)
expect(turns == 0, "off: never, not even when asked", turns)
begin() glance.input("glance now") tick(76, { in_combat = true }) me.in_combat = false
expect(tick(8) > 0, "asked in a fight that ends within twenty seconds: then")
begin() glance.input("glance now") tick(84, { in_combat = true }) me.in_combat = false
expect(tick(400) == 0, "a fight longer than that: not at all, for nobody speaks any more")
begin() glance.input("glance now") tick(84, { in_combat = true }) me.in_combat = false glance.input("glance now")
expect(tick(8) > 0, "asked anew: counted anew")
begin() glance.input("glance 5") tick(4 * 3600 * 10)
expect(turns > 80 and turns < 160 and kept.glance.every == 5, "set to five minutes: about 120 in ten hours", turns)
begin() glance.input("glance hold 10") glance.input("glance now")
expect(tick(60) >= 40, "ten seconds when told so")

for what, change in pairs({ ["in a fight"] = { in_combat = true }, ["dead"] = { dead = true }, ["a ghost"] = { ghost = true }, ["casting"] = { casting_spell = 5 },
    ["in a battleground"] = { map = 489 }, ["on a boat"] = { riding = true }, ["standing"] = { moving = false, still = true },
    ["a creature that would come"] = { units = { { hostile = true, distance = 30 } } }, ["an enemy player in sight"] = { units = { { hostile = true, is_player = true, distance = 80 } } } }) do
  begin() glance.input("glance now")
  expect(tick(40, change) == 0 and stops == 0, "not when: " .. what, stops)
end
begin() glance.input("glance now") tick(4)
expect(tick(1, { in_combat = true }) == 0 and not memory.glance.till, "attacked while looking: over at once")
begin() memory.rally = { run = true } glance.input("glance now")
expect(tick(40) == 0, "not on the way to help somebody")

if bad > 0 then error(bad .. " wrong") end
