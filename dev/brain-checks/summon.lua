-- A member risen far from the party is fetched by the warlock's portal
-- (dungeon/summon.lua): the stray asks and waits with an end to it, the
-- warlock answers and opens, those by it click; a fight ends all of it.
local inc
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local PARTY = { "tank", "healer", "mage", "lock", "rogue" }
local said, told, cast, used, moved, took, channel, offer, stopped, cool
local function say(_, s) said[#said + 1] = s end
local function has(list, text) local n = 0 for _, s in ipairs(list) do if string.find(s, text, 1, true) then n = n + 1 end end return n end
local function fresh()
  inc, memory = {}, {}
  said, told, cast, used, moved, took, channel, offer, stopped, cool = {}, {}, {}, {}, {}, 0, nil, nil, 0, 0
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 698, name = "Ritual of Summoning", level = 20 } } end,
    spell = function(i) return i == 698 and { name = "Ritual of Summoning", cost = 0, cost_percent = 12, power_type = 0, cooldown = 120, cast_time = 0 } or nil end,
    tell = function(to, s) told[#told + 1] = to .. ":" .. s end, cast = function(id, g) cast[#cast + 1] = id .. ":" .. tostring(g) end,
    use_object = function(g) used[#used + 1] = g end, move_to = function(x) moved[#moved + 1] = x end, stop = function() stopped = stopped + 1 end,
    channeling = function() return channel end, summon_offer = function() return offer end, accept_summon = function() took = took + 1 return true end,
    cooldown = function() return cool end, mounted = function() return false end, auras = function() return {} end, log = function() end,
  }, { __index = function() return function() end end })
  return include("summon")
end
local GUID = { tank = "01", healer = "02", mage = "03", lock = "04", rogue = "05" }
local CLASS = { tank = 1, healer = 5, mage = 8, lock = 9, rogue = 4 }
-- `me` sees the mage 2,058 yards off and the others beside it; as the mage, all of them far.
local function obs_of(me, sec, extra)
  local o = { tick = sec * 4, time = sec, guid = GUID[me], class = CLASS[me], map = 0, x = 0, y = 0, z = 0, power = 900, max_power = 900, power_type = 0,
              base_mana = 700, level = 33, in_combat = false, moving = false, dead = false, ghost = false, units = {}, objects = {}, auras = {}, presses = {},
              items = { { entry = 6265, count = 1 } }, party = {} }
  for _, n in ipairs(PARTY) do
    if n ~= me then
      local far = me == "mage" or n == "mage"
      o.party[#o.party + 1] = { name = string.upper(string.sub(n, 1, 1)) .. string.sub(n, 2), guid = GUID[n], online = true, dead = false, in_view = not far,
                                distance = far and 2058 or 5, x = 0, y = 0, z = 0 }
    end
  end
  for k, v in pairs(extra or {}) do o[k] = v end
  memory.now = sec
  return o
end

-- The stray: asks every five seconds, and unanswered gives up in twenty.
local M = fresh()
local last
for sec = 1, 40 do if M.ask(obs_of("mage", sec), PARTY, "mage", say) then last = sec end end
expect(last == 21 and has(told, "lock:sum") == 5, "unanswered: asks for twenty seconds, then on by itself", tostring(last) .. " " .. has(told, "lock:sum"))
expect(has(said, "nobody of ours can summon us") == 1, "said once", table.concat(said, " | "))
-- Answered, but no summons: three minutes at most.
M = fresh()
last = nil
for sec = 1, 300 do
  if sec % 5 == 0 then M.heard("lock", "sumyes", PARTY) end
  memory.now = sec
  if M.ask(obs_of("mage", sec), PARTY, "mage", say) then last = sec end
end
expect(last == 181, "answered and never summoned: three minutes at most", last)
-- Summoned by one of ours: taken; by a stranger, or in a fight: not.
M = fresh()
offer = "04"
expect(M.step(obs_of("mage", 5), PARTY, "mage", say) and took == 1, "a summons from our warlock: taken", took)
offer = "99"
M.step(obs_of("mage", 6), PARTY, "mage", say)
expect(took == 1, "a stranger's summons: not taken", took)
offer = "04"
M.step(obs_of("mage", 7, { in_combat = true }), PARTY, "mage", say)
expect(took == 1, "in a fight: not taken", took)

-- The warlock: asked, answers, tells all to hold, opens the portal on the stray.
M = fresh()
memory.now = 10
M.heard("mage", "sum", PARTY)
expect(M.step(obs_of("lock", 10), PARTY, "lock", say) and cast[1] == "698:03", "the warlock opens the portal for the one who asked", table.concat(cast, ","))
expect(has(told, "mage:sumyes") == 1 and has(told, "sumhold") == 4, "answers the stray and tells all to hold", table.concat(told, " "))
channel = 698
expect(M.step(obs_of("lock", 13), PARTY, "lock", say) and #cast == 1, "the portal open: it stands, no second cast", #cast)
channel, cool = nil, 100
expect(not M.step(obs_of("lock", 16), PARTY, "lock", say), "closed again, the cooldown on: its own work", "held")
-- The one who asked is on another map (Oulbel for Oulsyn, 2026-12-26 08:20:37): the press on it is broken off, the next names nobody.
M = fresh()
memory.now = 10
M.heard("mage", "sum", PARTY)
M.step(obs_of("lock", 10), PARTY, "lock", say)
local broken = { id = 7, age = 3, spell = 698, stage = "failed", reason = 40 }
M.step(obs_of("lock", 13, { presses = { broken } }), PARTY, "lock", say)
expect(cast[1] == "698:03" and cast[2] == "698:nil", "broken off as it began: pressed again without the name", table.concat(cast, ","))
memory.sum_for = { who = "mage", time = 13 }   -- as the rule before this one left it
M.step(obs_of("lock", 16, { presses = { broken } }), PARTY, "lock", say)
expect(cast[3] == "698:03", "what an older rule left: named first", table.concat(cast, ","))
M.heard("mage", "sum", PARTY)
M.step(obs_of("lock", 19, { presses = { broken, { id = 8, age = 1, spell = 20707, stage = "launched" } } }), PARTY, "lock", say)
expect(cast[4] == "698:03", "another one selected since: named again first", table.concat(cast, ","))
M.step(obs_of("lock", 22, { presses = { { id = 9, age = 3, spell = 698, stage = "failed", reason = 97 } } }), PARTY, "lock", say)
expect(cast[5] == "698:03", "refused for another reason: named as before", table.concat(cast, ","))
local function no(what, extra, me, alter)
  M = fresh()
  memory.now = 10
  M.heard("mage", "sum", PARTY)
  local o = obs_of(me or "lock", 10, extra)
  if alter then alter(o) end
  local mine = M.step(o, PARTY, me or "lock", say)
  expect(not mine and #cast == 0 and #told == 0, what, tostring(mine) .. " " .. #cast .. " " .. #told)
end
no("no soul shard: no portal, no promise", { items = {} })
no("in a fight: no portal", { in_combat = true })
no("one who is no warlock: nothing", nil, "rogue")
no("only one more of ours by it: three are needed", nil, nil, function(o) for _, m in ipairs(o.party) do if m.name ~= "Tank" then m.distance = 900 end end end)
no("the one who asked is dead: no portal", nil, nil, function(o) for _, m in ipairs(o.party) do if m.name == "Mage" then m.dead = true end end end)
no("the one who asked stands by us: no portal", nil, nil, function(o) for _, m in ipairs(o.party) do if m.name == "Mage" then m.distance = 20 end end end)

-- Those by it: stand, walk to the portal, click, hold still while they channel, and let go.
M = fresh()
memory.now = 10
M.heard("lock", "sumhold", PARTY)
local function at(gap) return { objects = { { entry = 194108, guid = "aa", x = 7, y = 0, z = 0, distance = gap } } } end
expect(M.step(obs_of("tank", 11, { moving = true }), PARTY, "tank", say) and stopped == 1, "told to hold: stands", stopped)
expect(M.step(obs_of("tank", 12, at(9)), PARTY, "tank", say) and moved[1] == 7 and #used == 0, "the portal nine yards off: walks to it", #used)
expect(M.step(obs_of("tank", 13, at(3)), PARTY, "tank", say) and used[1] == "aa", "by it: clicks", #used)
channel = 698
expect(M.step(obs_of("tank", 18, at(3)), PARTY, "tank", say) and #used == 1, "channelling: holds still, no second click", #used)
channel = nil
expect(not M.step(obs_of("tank", 20), PARTY, "tank", say), "the portal gone: on with its own", "held")
M = fresh()
memory.now = 10
M.heard("lock", "sumhold", PARTY)
last = nil
for sec = 11, 60 do if M.step(obs_of("tank", sec), PARTY, "tank", say) then last = sec end end
expect(last == 22, "no portal comes: twelve seconds, then on", last)
M.heard("lock", "sumhold", PARTY)
last = nil
for sec = 60, 120 do if M.step(obs_of("tank", sec, at(3)), PARTY, "tank", say) then last = sec end end
expect(last == 90, "a portal that never closes: thirty seconds at most", last)
memory.now = 200
M.heard("lock", "sumhold", PARTY)
expect(not M.step(obs_of("tank", 201, { in_combat = true }), PARTY, "tank", say), "struck while holding: free to fight", "held")
-- Words from a stranger, and memory of other shapes.
M = fresh()
memory.now = 10
expect(M.heard("bandit", "sumhold", PARTY) and memory.sum_hold == nil, "a stranger's word holds nobody", memory.sum_hold)
expect(not M.heard("lock", "hi 0 dps", PARTY), "other words are left to the rest", "taken")
for _, shape in ipairs({ 12, "x", {}, { time = "a", since = {}, who = 3 } }) do
  M = fresh()
  memory.sum_ask, memory.sum_hold, memory.sum_stray, memory.sum_told, memory.sum_cast = shape, shape, shape, shape, shape
  local ok, e = pcall(function()
    M.step(obs_of("lock", 10), PARTY, "lock", say) M.step(obs_of("tank", 11, at(3)), PARTY, "tank", say)
    M.heard("lock", "sumyes", PARTY) M.ask(obs_of("mage", 12), PARTY, "mage", say)
  end)
  expect(ok, "memory of another shape: no error", e)
end
-- What the ritual leaves is a doorway: the warlock clicks it for the one the
-- ritual was begun for, one more of ours clicks the portal that comes of it.
local function thing(entry, guid, gap) return { entry = entry, guid = guid, x = 7, y = 0, z = 0, distance = gap } end
M = fresh()
memory.now = 10
M.heard("mage", "sum", PARTY)
M.step(obs_of("lock", 10), PARTY, "lock", say)
cool = 100
M.heard("mage", "sum", PARTY)
M.step(obs_of("lock", 17, { objects = { thing(194097, "dd", 9) } }), PARTY, "lock", say)
expect(moved[1] == 7 and #used == 0, "the doorway nine yards off: the warlock walks to it", #used)
M.step(obs_of("lock", 18, { objects = { thing(194097, "dd", 3) } }), PARTY, "lock", say)
expect(used[1] == "dd" and #cast == 1, "by it: clicks, no second ritual", table.concat(used, ","))
expect(M.step(obs_of("lock", 20, { objects = { thing(194097, "dd", 3) } }), PARTY, "lock", say) and #used == 1, "clicked: it stands, no second click", #used)
M = fresh()
memory.now = 10
M.heard("mage", "sum", PARTY)
memory.sum_for = { who = "rogue", time = 5 }
cool = 100
M.step(obs_of("lock", 11, { objects = { thing(194097, "dd", 3) } }), PARTY, "lock", say)
expect(#used == 0, "a doorway begun for another: not clicked", #used)
M = fresh()
memory.now = 10
M.heard("lock", "sumhold", PARTY)
expect(M.step(obs_of("tank", 12, { objects = { thing(194097, "dd", 3) } }), PARTY, "tank", say) and #used == 0, "the doorway alone: stands by, no click", #used)
M.step(obs_of("tank", 14, { objects = { thing(194097, "dd", 3), thing(179944, "ee", 3) } }), PARTY, "tank", say)
expect(used[1] == "ee", "the last portal: clicks it", table.concat(used, ","))
expect(not M.step(obs_of("tank", 21, { objects = { thing(194097, "dd", 3) } }), PARTY, "tank", say), "it has closed: on with its own, the doorway still there", "held")

-- Dead on the way to the door, the party inside: one ask for each death.
local DOOR = { x = 174, y = 0, z = 0 }
local function out(sec, extra) return M.outside(obs_of("mage", sec, extra), PARTY, "mage", say, DOOR) end
M = fresh()
expect(not out(5) and #told == 0, "never dead out here: walks", #told)
M.step(obs_of("mage", 10, { dead = true }), PARTY, "mage", say)
last = nil
for sec = 11, 200 do if out(sec) then last = sec end end
expect(last == 71, "died out here: asks, a minute at most", last)
M.step(obs_of("mage", 210, { dead = true }), PARTY, "mage", say)
expect(out(211), "dead again: asks again", "walks")
expect(not out(212, { in_combat = true }), "struck: no standing", "stands")
expect(not out(213, { x = 150 }), "the door at hand: walks in", "stands")
M = fresh()
M.step(obs_of("mage", 10, { dead = true, map = 542 }), PARTY, "mage", say)
expect(not out(11), "died inside, not out here: walks", "stands")
memory.sum_fell, memory.sum_for = 7, "x"
expect(not out(12), "a value of another shape: no fault", "stands")
-- Cut off below the party, near by (Gardan's mage and hunter, Stratholme, 2026-12-27 10:43 to 10:49).
do
  local M
  local WAY
  local function below(sec, me, extra)
    local o = obs_of(me, sec, extra)
    for _, m in ipairs(o.party) do
      local low = m.name == "Mage" or m.name == "Rogue"
      m.in_view, m.x, m.y, m.z, m.distance = true, 5, 0, low and 85 or 135, 5
      if me == "mage" and not low or me ~= "mage" and low then m.distance = 50 end
    end
    o.z = (me == "mage" or me == "rogue") and 85 or 135
    return o
  end
  local function run(from, to, extra, change)
    local asked
    wb.path = function() return WAY, WAY == nil and "planning" or nil end
    for t = from * 4, to * 4 do
      local o = below(t / 4, "mage", extra) o.tick = t
      if change then change(o) end
      if M.cut_off(o, PARTY, "mage", say) and not asked then asked = t / 4 end
    end
    return asked
  end
  M, WAY = fresh(), { partial = true, points = { { x = 0, y = 0, z = 89 } } }
  local at = run(1, 14)
  expect(at and at >= 10 and at <= 13 and has(told, "lock:sum") >= 1 and has(said, "no way to the leader, 50 yards above us") == 1, "no way up to the leader: asked for after two looks", tostring(at) .. " " .. table.concat(said, " | "))
  M, WAY = fresh(), { partial = false, points = {} }
  expect(not run(1, 30), "a way round: walked, not asked")
  M, WAY = fresh(), { partial = true, points = { { x = 5, y = 2, z = 134 } } }
  expect(not run(1, 30), "a way cut short beside the leader: a way")
  M, WAY = fresh(), nil
  expect(not run(1, 30), "still planning: not asked")
  WAY = { partial = true, points = {} }
  M = fresh()
  expect(not run(1, 30, { in_combat = true }), "in a fight: not asked")
  M = fresh()
  expect(not run(1, 30, nil, function(o) for _, m in ipairs(o.party) do if m.name ~= "Tank" then m.z = 85 end end end), "the leader alone up there: a leap to come, not asked")
  M = fresh() memory.sum_cut = "x"
  expect(run(1, 14) ~= nil, "memory of another shape: no error")
  M = fresh()
  M.heard("mage", "sum", PARTY) memory.now = 1
  M.heard("mage", "sum", PARTY)
  M.step(below(2, "lock"), PARTY, "lock", say)
  expect(#cast == 1 and string.find(cast[1], "698", 1, true), "the warlock: fifty yards off but a floor below, the portal", #cast)
  M = fresh() memory.now = 1
  M.heard("mage", "sum", PARTY)
  local o = below(2, "lock") for _, m in ipairs(o.party) do m.z, m.distance = 135, 30 end
  M.step(o, PARTY, "lock", say)
  expect(#cast == 0, "one beside us on our floor: no portal", #cast)
end
if bad > 0 then error("failed: " .. bad) end
