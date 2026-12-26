-- Dead with a soulstone laid on us (dungeon/soulstone.lua): never released
-- while it is of use, the party told, up when it is safe; the other dead wait
-- for one who can raise them.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }
local CLASS = { 1, 5, 8, 9, 4 }
local function guid(i) return string.format("%016x", 0x15a + i) end
local said, told, up, released
-- i: who we are, dead. alive: the set of those standing. foes: { distance, level, fights, moving }.
local function scene(i, o2)
  said, told, up, released = {}, {}, nil, nil
  for k in pairs(inc) do inc[k] = nil end
  local tick
  wb = setmetatable({ name = NAMES[i], log = function(t) said[#said + 1] = t end, tell = function(p, t) told[#told + 1] = p .. ": " .. t end,
    release = function() released = released or tick end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, kept = function() return {} end },
    { __index = function() return none end })
  if not o2.old_client then
    wb.self_raise = function() return o2.stone and 20758 or nil end
    wb.raise_self = function() up = up or tick end
  end
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smarm")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 189, 0
  if o2.shape then memory.stones = "x" end
  for t = 1, o2.ticks or 60 do
    tick = 1000 + t
    local alive = o2.alive or {}
    local o = { tick = tick, time = tick / 4, guid = guid(i), map = 189, x = 1700, y = -300, z = 18, facing = 0, health = 0, max_health = 1000, power = 0, max_power = 1000,
      power_type = i == 1 and 1 or 0, base_mana = 900, level = 36, class = CLASS[i], race = 1, money = 1000, free_slots = 20, items = {}, units = {}, objects = {}, errands = {},
      presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = true, ghost = false, party = {} }
    memory.now = o.time
    for k = 1, 5 do
      if k ~= i then
        o.units[#o.units + 1] = { guid = guid(k), name = NAMES[k], class = CLASS[k], is_player = true, hostile = false, dead = not alive[k], x = 1705, y = -300, z = 18, distance = 5,
          health = alive[k] and 900 or 0, max_health = 1000, level = 36, unit_flags = 0 }
        o.party[#o.party + 1] = { name = NAMES[k], guid = guid(k), unit = #o.units, online = true, in_view = true, dead = not alive[k], health = alive[k] and 900 or 0, max_health = 1000,
          x = 1705, y = -300, z = 18, distance = 5, power = 500, max_power = 1000, power_type = 0, level = 36 }
      end
    end
    for n, f in ipairs(o2.foes or {}) do
      if not (o2.gone_at and t >= o2.gone_at) then
        o.units[#o.units + 1] = { guid = "f1300010ce00000" .. n, entry = 4302, name = "Scarlet Champion", hostile = true, dead = false, health = 1500, max_health = 1500,
          x = 1700 + f[1], y = -300, z = 18, distance = f[1], level = f[2], faction = 67, unit_flags = f[3] and 0x80000 or 0, moving = f[4] or false, target = f[3] and guid(1) or nil,
          power = 0, max_power = 0, npc_flags = 0, dynamic_flags = 0 }
      end
    end
    if o2.word and t >= (o2.word_from or 1) and t % 8 == 1 then on_message(o2.word[1], o2.word[2]) end
    decide(o)
  end
end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function tells(t) for _, s in ipairs(told) do if s == t then return true end end return false end
local function all() return string.format("up %s, released %s | %s | %s", tostring(up), tostring(released), table.concat(told, "; "), table.concat(said, " | ")) end

scene(2, { stone = true })
expect(up and not released and has("nothing near"), "the healer, all dead, nothing near: up by the stone, not released", all())
expect(tells("degdan: stone") and tells("degbel: stone") and not tells("degmir: stone"), "the party is told", all())
scene(2, {})
expect(not up and released and not tells("degdan: stone"), "without a stone: released, as before", all())
scene(2, { old_client = true })
expect(released, "a client that does not know the call: as before", all())
scene(2, { stone = true, foes = { { 12, 37 } }, gone_at = 40 })
expect(up and up >= 1040 and not released, "one that would see us stands near: not before it is gone", all())
scene(2, { stone = true, foes = { { 30, 37 } } })
expect(up, "one 30 yards off, a level over us: it does not see us, up", all())
scene(2, { stone = true, foes = { { 30, 50 } }, ticks = 60 })
expect(not up and not released, "one 30 yards off, 14 levels over us: it would; we lie still", all())
scene(2, { stone = true, alive = { [1] = true }, foes = { { 8, 37, true } } })
expect(up and up <= 1003 and has("the tank still stands"), "the healer dead in a fight, the tank standing: up at once", all())
-- More of them than of ours standing: a lost fight, the stone kept for after it (Ourmir, 2026-12-26 08:35:12).
local four = { [1] = true, [3] = true, [4] = true, [5] = true }
local five_on = { { 6, 37, true }, { 7, 37, true }, { 8, 37, true }, { 9, 37, true }, { 10, 37, true } }
scene(2, { stone = true, alive = four, foes = five_on, ticks = 100, gone_at = 60 })
expect(up and up >= 1060 and not released, "five on four of ours, the tank standing: up when it is over, not before", all())
scene(2, { stone = true, alive = four, foes = { five_on[1], five_on[2], five_on[3], five_on[4] } })
expect(up and up <= 1003, "four on four of ours: up at once", all())
scene(2, { stone = true, alive = { [5] = true }, foes = { { 8, 37, true } } })
expect(not up and not released, "the fight goes on without the tank: not into it", all())
scene(2, { stone = true, foes = { { 12, 37 } }, ticks = 400 })
expect(not up and released and released > 1240 and tells("degdan: nostone") and has("no use here"), "one stands there for good: the party told, released after the minute", all())
scene(2, { stone = true, foes = { { 12, 37 } }, word = { "degdan", "release" }, word_from = 20, ticks = 60 })
expect(not up and released and tells("degdan: nostone"), "told to release beside such a one: the word holds", all())
scene(2, { stone = true, word = { "degdan", "release" }, ticks = 20 })
expect(up and not released, "told to release with nothing near: up instead", all())
-- The others.
scene(1, { word = { "degmir", "stone" }, ticks = 300 })
expect(not released and has("a raiser lives"), "the tank, the healer dead with a stone: waits", all())
scene(1, { ticks = 60 })
expect(released, "the healer dead without one: released, as before", all())
scene(1, { word = { "degzan", "stone" }, ticks = 60 })
expect(released, "the mage has a stone, who can raise nobody: released, as before", all())
scene(1, { word = { "degmir", "nostone" }, ticks = 60 })
expect(released, "the healer's stone is no use: released", all())
scene(1, { shape = true, ticks = 60 })
expect(released, "a kept value of another shape: no error", all())
if bad > 0 then error("failed: " .. bad) end
