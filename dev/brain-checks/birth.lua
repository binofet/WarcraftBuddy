-- A child's first two minutes (world/birth.lua): a notice, two minutes standing, the
-- moment as it sets out, once in its life; for one without parents nothing at all.
function include(n) return assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local told, waved, shown, writes = {}, 0, {}, true
local function client(with)
  local w = { name = "Newborn", log = function() end, played = function() return 720 end, emote = function() waved = waved + 1 end, show = function(what, s) shown[#shown + 1] = what .. " " .. s end }
  if with then w.life_event = function(e)
    if e.event ~= "birth" or (e.stage ~= "notice" and e.stage ~= "moment") then error("life_event: no such") end
    if writes then told[#told + 1] = e end
    return writes
  end end
  wb = setmetatable(w, { __index = function() return function() end end })
end
client(true)
local birth = include("birth")
local function obs(t, over)
  local o = { tick = t, guid = "00000000000001ff", race = 2, class = 3, level = 1, in_combat = false, dead = false, ghost = false }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
local function child() return { life = { name = "Newborn", faction = "horde", generation = 1, parents = { { guid = "a", name = "Ann" }, { guid = "b", name = "Bob" } } }, record = {} } end
memory = { lineage = {} }
for t = 1, 2000 do if birth.step(obs(t), { life = { generation = 0 }, record = {} }) then bad = bad + 1 end end
expect(#told == 0 and memory.birth == nil and not birth.step(obs(1), nil), "no parents, or no record: nothing, never held")
local rec, stood, first = child(), 0, nil
for t = 1000, 3000 do if birth.step(obs(t), rec) then stood = stood + 1 elseif not first then first = t end end
expect(stood == 480 and first == 1480, "stands two minutes, then sets out", stood)
expect(#told == 2 and told[1].stage == "notice" and told[1].moment_in == 120 and told[2].stage == "moment", "a notice and one moment", #told)
local m = told[2]
expect(m.id == told[1].id and m.name == "Newborn" and m.race == "orc" and m.class == "hunter" and m.faction == "horde" and m.level == 1 and m.hours == 0.2 and m.generation == 1 and
       m.parents[2].name == "Bob" and m.parents[1].guid == "a", "with who it is and whose child", m.race)
expect(waved == 1 and shown[1] == "birth 135" and #shown == 1, "waves once; the camera told once", waved)
expect(rec.life.welcomed and memory.lineage.urgent, "kept in its record, written at once")
memory = {} told = {}
for t = 1, 1000 do birth.step(obs(t), rec) end
expect(#told == 0, "after a restart: not born again", #told)
-- Attacked: it is free to fight at once, and the clock goes on.
rec, memory = child(), {}
expect(birth.step(obs(1), rec) and not birth.step(obs(2, { in_combat = true }), rec) and birth.step(obs(40), rec) and not birth.step(obs(481), rec), "attacked: free to fight; the two minutes run on")
rec, memory = child(), {}
local stops = 0
wb.stop = function() stops = stops + 1 end
birth.step(obs(1), rec) birth.step(obs(2, { moving = true, in_combat = true }), rec)
expect(stops == 0, "walking in a fight: not stopped", stops)
birth.step(obs(3, { moving = true }), rec)
expect(stops == 1, "still walking after it: stopped", stops)
-- The file cannot be written: it lives on, and the birth is told later.
rec, memory, told, writes, stood = child(), {}, {}, false, 0
for t = 1, 2000 do if birth.step(obs(t), rec) then stood = stood + 1 end end
expect(stood == 480 and #told == 0 and not rec.life.welcomed, "nothing can be written: it stands no longer for that", stood)
writes = true
for t = 2001, 2400 do birth.step(obs(t), rec) end
expect(#told == 1 and told[1].stage == "moment" and rec.life.welcomed, "and is counted once it can", #told)
client(false)
rec, memory = child(), {}
expect(not birth.step(obs(1), rec) and memory.birth == nil, "an older client: nothing yet")
if bad > 0 then error(bad .. " wrong") end
