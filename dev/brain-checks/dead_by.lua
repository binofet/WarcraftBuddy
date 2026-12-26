-- Dead outside within 60 yards of a living creature far above us: no raiser
-- can come there. After twenty seconds the spirit is released, said, and
-- takes the spirit healer; the body is not walked back to. (The Alliance
-- five's tank in the Bulwark by High Executor Derrington, level 61,
-- 2026-12-25 08:08:13: "waiting to be raised, a raiser lives" for seven
-- minutes, the priest 140 yards off.) With nothing such near, the owner's
-- rule as ever: no release while a raiser lives.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, released, asked, moved, told = {}, 0, 0, 0, {}
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function told_has(t) for _, s in ipairs(told) do if string.find(s, t, 1, true) then return s end end end
local function scene(opt)
  said, released, asked, moved, told = {}, 0, 0, 0, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = opt.who or "Degdan", log = function(s) said[#said + 1] = s end,
    release = function() released = released + 1 end, spirit_healer = function() asked = asked + 1 end,
    tell = function(peer, text) told[#told + 1] = peer .. ": " .. text end,
    move_to = function() moved = moved + 1 return true end, approach = function() moved = moved + 1 return true end,
    spellbook = function() return {} end, spell_count = function() return opt.book or 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return { { x = 1900, y = -700, z = 50 } } end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  -- The priest knows Resurrection unless the case says not.
  do
    local camp = include("camp")
    local known = camp.known
    camp.known = function(name) if name == "Resurrection" then return not opt.no_spell and 2006 or nil end return known(name) end
  end
  on_input("instance smarm")
  memory.woke = "used"
  if opt.refused then memory.raise_refused = { ["000000000000015B"] = opt.refused } end
  if opt.shape then memory.refused_word = "x" end
  if opt.shape then memory.no_raise = "x" end
  if opt.shape then memory.died, memory.lies_by, memory.apart = { tick = 1, by = "x" }, "x", { degdan = { since = "x" } } end
  for tick = 1, opt.ticks or 120 do
    local ghost = opt.ghost_from and tick >= opt.ghost_from
    memory.now = tick / 4
    memory.heard = memory.heard or {}
    if not opt.healer then
      memory.heard["degmir"] = { time = tick / 4, map = 0, role = "healer", close = false, dead = opt.healer_dead or nil }
      if opt.word_at and tick == opt.word_at then on_message("degmir", "release") end
      if opt.cannot_at and tick == opt.cannot_at then on_message("degmir", "cannot raise") end
    else
      memory.heard["degdan"] = { time = tick / 4, map = opt.map or 0, role = "tank", close = false, dead = true }
      if opt.by_at and tick >= opt.by_at and tick % 40 == 0 then on_message("degdan", "by 61 High Executor Derrington") end
    end
    local dead = not opt.healer
    local o = { tick = tick, time = tick / 4, guid = opt.healer and "000000000000015C" or "000000000000015B", map = opt.map or 0, x = opt.healer and 1840 or 1701,
                y = opt.healer and -742 or -679, z = 48, facing = 0, health = dead and 0 or 883,
                max_health = dead and 1249 or 883, power = dead and 0 or 900, max_power = dead and 100 or 900, power_type = dead and 1 or 0, level = 32,
                class = opt.healer and 5 or 1, money = 1000, free_slots = 20,
                items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {}, in_combat = opt.fight or false, moving = false, move_remaining = 0,
                dead = dead, ghost = ghost or false,
                party = { opt.healer and { name = "Degdan", guid = "000000000000015B", online = true, in_view = false, health = 0, max_health = 1249, power = 0,
                                           max_power = 100, power_type = 1, dead = true, distance = opt.off or 140, level = 32 }
                          or { name = "Degmir", guid = "000000000000015C", online = true, in_view = false, health = opt.healer_dead and 0 or 883, max_health = 883,
                               power = 900, max_power = 900, power_type = 0, dead = opt.healer_dead or false, distance = 140, level = 32 } } }
    if opt.level then
      o.units[1] = { guid = "F130002A1B000001", entry = 10837, name = "High Executor Derrington", hostile = true, dead = false, is_player = false, health = 3000,
                     max_health = 3000, level = opt.level, distance = opt.distance or 20, x = 1690, y = -679, z = 48, unit_flags = 0 }
    end
    decide(o)
  end
end
-- The dead tank: it tells the party who it lies by, and does not release by itself while the healer lives.
scene({ level = 61 })
do
  -- The line of the death names what was on us (the Horde 61s' hunter died
  -- eight times on 2026-12-25 and its lines said only "died").
  local line
  for _, l in ipairs(said) do if string.find(l, " died: by ", 1, true) then line = l end end
  expect(line and string.find(line, "level 61", 1, true), "the death is said with what killed us and its level", table.concat(said, " | "))
end
expect(released == 0 and told_has("degmir: by 61 High Executor Derrington") and has("dead by High Executor Derrington (level 61), far above our 32"),
       "dead by one 29 levels over us, the healer alive: the party told, no release of its own", released .. " | " .. table.concat(told, " | "))
scene({ level = 61, ticks = 60 })
expect(not told_has(": by "), "under twenty seconds: nothing told yet", table.concat(told, " | "))
scene({ level = 35 })
expect(released == 0 and not told_has(": by ") and has("waiting to be raised, a raiser lives"), "dead by one three levels over us: the raiser is waited for as ever", table.concat(told, " | "))
scene({ level = 61, distance = 90 })
expect(released == 0 and not told_has(": by "), "it stands 90 yards from the body: the raiser is waited for", table.concat(told, " | "))
-- The healer's word comes: released, and the ghost takes the spirit healer, not the walk to the body.
scene({ level = 61, word_at = 100, ghost_from = 110, ticks = 140 })
expect(released > 0 and moved > 0, "the healer's word: released, then to the spirit healer", released .. " moved " .. moved)
-- One counted as a raiser by its class who never learned the spell says so,
-- and is not waited for (Jeldan's five, the Deadmines, 2026-12-26 04:47:01 to
-- 05:02:12: the priest dead, a druid of 21 with no Revive alive, fifteen
-- minutes of "a raiser lives").
scene({ cannot_at = 100, ticks = 98 })
expect(released == 0 and has("a raiser lives"), "nothing said by it yet: waited for as ever", released)
scene({ cannot_at = 100, ticks = 140 })
expect(released > 0 and has("degmir knows no spell to raise us: not waited for"), "it says it cannot: released, said", released .. " | " .. table.concat(said, " | "))
scene({ healer = true, who = "Degmir", no_spell = true, book = 5, ticks = 60 })
expect(told_has("degdan: cannot raise"), "of a class that raises, with no such spell: the dead one is told", table.concat(told, " | "))
scene({ healer = true, who = "Degmir", book = 5, ticks = 60 })
expect(not told_has("cannot raise"), "with the spell: nothing of the kind", table.concat(told, " | "))
scene({ healer = true, who = "Degmir", no_spell = true, ticks = 60 })
expect(not told_has("cannot raise"), "its spellbook not read yet: nothing said", table.concat(told, " | "))
-- The healer dead too, the leader the one lying there: the leader's own word, as the rule has it.
scene({ level = 61, healer_dead = true })
expect(released > 0, "no healer alive and the leader the dead one: released on its own word", released)
-- The healer, hearing "by": tells the dead one to release, once, and says why.
scene({ healer = true, who = "Degmir", by_at = 40, ticks = 200 })
local n = 0
for _, t in ipairs(told) do if t == "degdan: release" then n = n + 1 end end
expect(n == 1 and has("release, degdan: your body lies by High Executor Derrington (level 61), far above us, I cannot come"),
       "the healer hears who the tank lies by: the word to release, once, said why", n .. " | " .. table.concat(said, " | "))
scene({ healer = true, who = "Degmir", ticks = 200 })
expect(not told_has("degdan: release"), "the healer, nothing heard of a creature: no word", table.concat(told, " | "))
-- One dead 1,435 yards from the healer on its own map, four minutes: the word to release, once; at 140 yards none.
scene({ healer = true, who = "Degmir", off = 1435, ticks = 1100 })
n = 0
for _, t in ipairs(told) do if t == "degdan: release" then n = n + 1 end end
expect(n == 1 and has("degdan dead 1435 yards off for four minutes, too far to come to: told to release"), "dead 1,435 yards off for four minutes: told to release, once",
       n .. " | " .. table.concat(said, " | "))
scene({ healer = true, who = "Degmir", off = 1435, ticks = 900 })
expect(not told_has("degdan: release"), "under four minutes of it: no word", table.concat(told, " | "))
scene({ healer = true, who = "Degmir", off = 140, ticks = 1100 })
expect(not told_has("degdan: release"), "dead 140 yards off: no word, the raiser goes", table.concat(told, " | "))
local IN = include("instances").instances.smarm.map
-- Inside, just beyond the sixty yards the raise looks (dg4h, Blackfathom, 2026-12-26 07:27:59: 71 yards, more than five minutes).
scene({ healer = true, who = "Degmir", map = IN, off = 71, ticks = 300 })
expect(told_has("degdan: release"), "inside, dead 71 yards off, a minute: told to release", table.concat(said, " | "))
scene({ healer = true, who = "Degmir", map = IN, off = 50, ticks = 300 })
expect(not told_has("degdan: release"), "inside, dead 50 yards off: the raise's own, no word", table.concat(told, " | "))
-- The same inside the dungeon (dg5h, the Blood Furnace, 2026-12-25 18:52:44: 457 yards in, four well at the door).
scene({ healer = true, who = "Degmir", map = IN, off = 457, ticks = 300 })
n = 0
for _, t in ipairs(told) do if t == "degdan: release" then n = n + 1 end end
expect(n == 1 and has("degdan dead 457 yards off for a minute, where it lies is not known: told to release"), "inside, dead 457 yards off for a minute: told to release, once",
       n .. " | " .. table.concat(said, " | "))
scene({ healer = true, who = "Degmir", map = IN, off = 457, ticks = 200 })
expect(not told_has("degdan: release"), "inside, under a minute of it: no word", table.concat(told, " | "))
-- And at 646 yards the same minute, not four (dg3h, Blackfathom, 2026-12-26 03:39:25).
scene({ healer = true, who = "Degmir", map = IN, off = 646, ticks = 300 })
expect(told_has("degdan: release") and has("degdan dead 646 yards off for a minute"), "inside, dead 646 yards off: a minute as well", table.concat(said, " | "))
scene({ healer = true, who = "Degmir", map = IN, off = 60, ticks = 600 })
expect(not told_has("degdan: release"), "inside, sixty yards off: the raiser goes", table.concat(told, " | "))
scene({ healer = true, who = "Degmir", map = IN, off = 457, ticks = 600, fight = true })
expect(not told_has("degdan: release"), "inside, we in a fight: not yet", table.concat(told, " | "))
-- The body refused the raise three times from on top of it (a chance five's tank in a doorway, 2026-12-25 19:57:19).
do
  local function words(opt)
    opt.healer, opt.who, opt.off, opt.ticks = true, "Degmir", 1, 60
    scene(opt)
    local k = 0
    for _, t in ipairs(told) do if t == "degdan: release" then k = k + 1 end end
    return k
  end
  local k = words({ refused = 3 })
  expect(k == 2 and has("refused our raise three times: told to release"), "refused three times: the word at once, again after ten seconds", k)
  k = words({ refused = 2 })
  expect(k == 0, "refused twice: not yet", k)
  k = words({ refused = 3, fight = true })
  expect(k == 0, "in a fight: not yet", k)
  k = words({ refused = 3, shape = true })
  expect(k == 2, "a mark of another shape: no error, the word", k)
end
-- A priest who knows no Resurrection: the dead one beside it is told to release at once, once, and why.
scene({ healer = true, who = "Degmir", no_spell = true, ticks = 60 })
n = 0
for _, t in ipairs(told) do if t == "degdan: release" then n = n + 1 end end
expect(n == 1 and has("release, degdan: we know no Resurrection to raise you with"), "a priest with no Resurrection: the word at once, once, said why",
       n .. " | " .. table.concat(said, " | "))
do
  local ok, err = pcall(scene, { healer = true, who = "Degmir", no_spell = true, ticks = 60, shape = true })
  expect(ok, "the same with marks of another shape: no error", tostring(err))
end
do
  local ok, err = pcall(scene, { level = 61, shape = true })
  expect(ok, "marks of another shape: no error", tostring(err))
  ok, err = pcall(scene, { healer = true, who = "Degmir", by_at = 40, ticks = 100, shape = true })
  expect(ok, "the healer with marks of another shape: no error", tostring(err))
end
if bad > 0 then error("failed: " .. bad) end
