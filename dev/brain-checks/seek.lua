-- One of ours in a fight far behind on the land is gone to before anything else is set out for
-- (seek.lua; Ouldan's five, 2026-12-27 06:28:47: the healer in a fight 607 yards behind, the four home
-- by the stone to shop and on to the door; it died alone, 2,259 yards from them).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, told, used, moves, kept, skill = {}, {}, {}, {}, nil, 0
local none = function() end
local function fresh(name)
  said, told, used, moves = {}, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    log = function(t) said[#said + 1] = t end,
    tell = function(to, text) told[#told + 1] = to .. " " .. text end,
    use_object = function(guid) used[#used + 1] = guid return true end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
    approach = function(guid) moves[#moves + 1] = { guid = guid } return true end,
    skills = function() return { { id = 633, name = "Lockpicking", value = skill, max = 300 } } end,
    keep = function(t) kept = t return true end,
    kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  }, { __index = function() return none end })
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end

local LOCK = { guid = "F110000000003C67", entry = 161460, name = "The Shadowforge Lock", type = 10, ready = true, x = 615.6, y = -49.8, z = -60.1 }
local function body(tick, x, y, map)
  return { tick = tick, time = tick / 4, guid = "0000000000000300", map = map or 230, x = x, y = y, z = -60.1, facing = 0,
           health = 900, max_health = 900, power = 100, max_power = 100, power_type = 3, level = 56, class = 4,
           money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

local MEET = include("instances").instances.tombs.outside.meet
-- The leader 1,000 yards short of the door, walking; the healer stands `off` yards behind where he began.
-- The leader's body goes where it is told, 1.75 yards a tick. opt: busy, dead, ticks, stays.
local function scene(off, opt)
  opt = opt or {}
  fresh("Ourdan") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  local x0 = MEET.x - 1000
  local x, to, least = x0, nil, 999
  local refused = not opt.refuse
  wb.move_to = function(tx, ty)
    if not refused and math.abs(tx - (x0 - off)) < 1 and opt.refuse == "late" then refused = true return true end      -- taken, and no way found later: nothing changes
    if not refused and math.abs(tx - (x0 - off)) < 1 then refused = true return false, "no path: the destination is not on walkable ground" end
    to = tx moves[#moves + 1] = tx return true
  end
  wb.stop = function() to = nil return true end
  local far = 0
  local at = x0 - off
  for tick = 1, opt.ticks or 600 do
    local dead = opt.dies and tick > opt.dies and (not opt.up or tick < opt.up)
    if opt.comes then at = at + 1.75 end
    if opt.word ~= false and not dead and tick % 12 == 0 and (not opt.till or tick < opt.till) and tick > (opt.from or 0) then memory.now = (tick + 1000) / 4 on_message("Ourmir", "struck " .. (opt.map or 530)) end
    if to then local d = to - x x = math.abs(d) < 1.75 and to or x + (d > 0 and 1.75 or -1.75) if x == to then to = nil end end
    local o = body(tick + 1000, x, MEET.y, 530)
    o.z, o.class, o.power_type, o.power, o.level, o.moving = MEET.z, 1, 1, 0, 63, to ~= nil
    memory.heard = memory.heard or {}
    for i, n in ipairs({ "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      local mx = n == "Ourmir" and at or x - 3
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), in_view = math.abs(mx - x) < 100, online = true, distance = math.abs(mx - x), x = mx, y = MEET.y, z = MEET.z,
                     health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 63, dead = dead and i == 1 or false }
      memory.heard[string.lower(n)] = { time = o.time, map = 530, role = i == 1 and (opt.role or "healer") or "damage", z = MEET.z, busy = opt.busy and i == 1, dead = dead and i == 1 or false }
    end
    decide(o)
    least, far = math.min(least, x - at), math.max(far, x - at)
    if opt.see then opt.see(tick, x - x0) end
  end
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "going to them", 1, true) then n = n + 1 end end
  return least, far, n, x - x0
end

local function heard_hs() for _, t in ipairs(told) do if string.find(t, " hs$") then return true end end return false end
local least, far, n, moved = scene(600, { ticks = 2000 })
expect(least < 31 and said_has("ourmir fights alone, 600 yards off: to it first, all of us"), "600 yards behind and in a fight: gone to at once", least .. " " .. table.concat(said, " | "))
expect(said_has("ourmir is with us again"), "together: on as before", table.concat(said, " | "))
expect(not heard_hs(), "nobody is sent home by the stone meanwhile", "")
local first
scene(600, { ticks = 40, see = function(t, d) if d < 0 and not first then first = t end end })
expect(first and first < 20, "within its first words, no twenty seconds stood", first)
least = scene(600, { word = false, ticks = 2000 })
expect(least < 31 and said_has("our healer ourmir is 600 yards off: to it first"), "no fight, but our healer, nearer than the door: gone to as well", least .. " " .. table.concat(said, " | "))
least, far, n, moved = scene(1200, { word = false, ticks = 200 })
expect(not said_has("to it first") and moved > 0, "our healer farther off than the door: on to the door, as before", moved)
least, far, n, moved = scene(600, { word = false, role = "damage", ticks = 200 })
expect(not said_has("to it first") and moved > 0, "one who is not our healer, no fight: as before", moved)
least = scene(1200, { ticks = 60, map = 571 })
expect(not said_has("fights alone"), "a fight on another land: not on foot", table.concat(said, " | "))
-- On a long road already when the word comes: out of it at once (Ragdan rode three minutes on, away from Ragmir, 1 Jan 2027, 13:20:16).
local at_word, later
least = scene(400, { ticks = 300, from = 200, role = "damage", see = function(t, d) if t == 216 then at_word = d elseif t == 280 then later = d end end })
expect(at_word > 100 and later < at_word - 60, "on the road when the word comes: turned about at once", tostring(at_word) .. " " .. tostring(later))
-- The first order refused, and we walk on meanwhile: asked again (Uther's reading of PR 2127).
at_word, later = nil, nil
least = scene(400, { ticks = 300, from = 200, role = "damage", refuse = true, see = function(t, d) if t == 216 then at_word = d elseif t == 290 then later = d end end })
expect(at_word > 100 and later < at_word - 60, "the first order refused: given again", tostring(at_word) .. " " .. tostring(later))
-- Taken, and no way found a moment later, which nobody tells us: the old walk is over all the same (Uther's reading of PR 2128).
at_word, later = nil, nil
least = scene(400, { ticks = 300, from = 200, role = "damage", refuse = "late", see = function(t, d) if t == 216 then at_word = d elseif t == 290 then later = d end end })
expect(at_word > 100 and later < at_word - 60, "the first order taken and no way found later: given again", tostring(at_word) .. " " .. tostring(later))
-- Dead on our way to it: we stand, for its frame is the ghost's; up again, to it.
local at_death, at_up
least = scene(600, { ticks = 2400, dies = 200, up = 600, till = 200, see = function(t, d) if t == 210 then at_death = d elseif t == 590 then at_up = d end end })
expect(at_death and math.abs(at_death - at_up) < 5, "dead on our way: we stand where we are", tostring(at_death) .. " " .. tostring(at_up))
expect(least < 31, "up again, though not struck yet: to it all the same", least)
least = scene(4000, { ticks = 5400, dies = 100 })
expect(said_has("fifteen minutes and ourmir is still"), "never up again: fifteen minutes, said, and on", table.concat(said, " | "))
-- The member's side.
for _, c in ipairs({ { true, false, 1 }, { false, false, 0 }, { true, true, 0 } }) do
  fresh("Ourmir") kept, memory = {}, {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local seek, n = include("seek"), 0
  for t = 1, 12 do seek.tell({ tick = t, map = 530, in_combat = c[1], dead = c[2] }, "ourdan") end
  for _, t in ipairs(told) do if t == "ourdan struck 530" then n = n + 1 end end
  expect(n == c[3], "in a fight " .. tostring(c[1]) .. ", dead " .. tostring(c[2]) .. ": the word " .. c[3] .. " time(s) in three seconds", n)
end
-- A member far from the leader goes to him or to the door, whichever is nearer (Oulbel, 07:21:19).
do
  local function member(mine, his, opt)
    opt = opt or {}
    fresh("Ourbel") kept, memory = {}, {}
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    on_input("instance tombs")
    if opt.odd then memory.to_him = 7 end
    local last
    wb.move_to = function(tx) last = tx if opt.no_way and math.abs(tx - (MEET.x + his)) < 1 then return false, "no path: x" end return true end
    for tick = 1001, 1000 + (opt.ticks or 40) do
      memory.now = tick / 4
      local lx = MEET.x + his + (opt.walks and (tick - 1000) * opt.walks or 0)
      on_message("Ourdan", string.format("st travel 530 %.1f %.1f %.1f - 0 0 0 - 0 0 0", lx, MEET.y, MEET.z))
      local o = body(tick, MEET.x + mine, MEET.y, 530)
      o.z, o.class, o.power_type, o.level = MEET.z, 9, 0, 63
      o.party[1] = { name = "Ourdan", guid = "0000000000000400", in_view = false, online = true, distance = math.abs(mine - his), x = lx, y = MEET.y, z = MEET.z, health = 900,
                     max_health = 900, power = 0, max_power = 100, power_type = 1, level = 63, dead = false }
      decide(o)
    end
    return last and last - MEET.x or nil
  end
  local at = member(-1500, -1900)
  expect(at and math.abs(at + 1900) < 1, "the leader 400 yards off, the door 1,500: to the leader", at)
  at = member(-300, -1900)
  expect(at and math.abs(at) < 6, "the door nearer than the leader: to the door, as before", at)
  at = member(-1500, -1900, { walks = 1, ticks = 150 })
  expect(at and math.abs(at + 1900) < 20, "he walks on: the same place kept while he is within 200 yards of it", at)
  at = member(-1500, -1900, { no_way = true, ticks = 80 })
  expect(at and math.abs(at) < 6, "no way to him: to the door", at)
  at = member(-1500, -1900, { odd = true })
  expect(at and math.abs(at + 1900) < 1, "memory of another shape: no error", at)
end
memory.struck_far, memory.sought = "x", "x"
expect(include("seek").heard("ourmir", "struck 530") and not include("seek").heard("ourmir", "struck by"), "memory of another shape: no error; other words are not taken", "")
-- Gone in by the door a moment ago and struck in there, its last word from outside: not
-- sought on the land. (Guxdan's five at the Armory, 2026-12-27 17:04:05: 1,375 yards off.)
do
  local seek = include("seek")
  local function look(time, x, y, word)
    memory.now = time
    memory.struck_far, memory.heard = { bexhil = { map = 0, time = time - 1 } }, { bexhil = { time = word, map = 0, role = "damage" } }
    return seek.who({ time = time, map = 0, x = 2883.2, y = -837.3, party = { { name = "Bexhil", online = true, x = x, y = y, distance = math.sqrt((x - 2883.2) ^ 2 + (y + 837.3) ^ 2) } } },
                    function(_, t) said[#said + 1] = t end, { map = 0, x = 2885, y = -822 })
  end
  said, memory = {}, {}
  look(1000, 2882, -836, 999)
  expect(look(1000.25, 1610.8, -323.4, 999) == nil and look(1002, 1611, -323, 999) == nil and #said == 0, "two steps inside, its word from before the door: not sought", said[1])
  expect(look(1003, 1611, -323, 1002.5) == "bexhil", "a word from after the leap says it is on our land: gone to", tostring(said[1]))
  said, memory = {}, {}
  expect(look(1000, 2300, -837, 999) == "bexhil", "nobody leapt, 580 yards off: gone to", tostring(said[1]))
  said, memory = {}, { seek_at = { bexhil = 3 } }
  expect(pcall(look, 1000, 2300, -837, 999), "memory of another shape: no error")
end
if bad > 0 then error("failed: " .. bad) end
