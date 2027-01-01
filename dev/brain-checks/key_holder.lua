-- A door on our way whose key another of us holds: the leader asks, the holder opens it
-- (dungeon/key_holder.lua; Sevdan's and Hoxdan's fives, Scholomance, 2026-12-28 02:55:44, 02:59:24).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap", [355] = "Taunt", [1161] = "Challenging Shout",
                 [100] = "Charge", [1784] = "Stealth" }
local moved   -- the last place walked to
local function base(name, extra)
  said, kept, told, used, cast, moved = {}, nil, {}, {}, {}, nil
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() if KEPT_BEATS then kept = kept or {} kept.beats = KEPT_BEATS end return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end, approach = function(g) moved = { guid = g } return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance scholo")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 289, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local ME = "0000000000000300"


local DOOR, KEY = "F11002AC3F000022", 13873
local LOCK = { [175167] = { id = 1199, ways = { { item = KEY } } } }
-- `opt.who` in Scholomance before the Viewing Room Door; the key in its bag or not; the word at tick 14.
local asked_at   -- where the leader stood at the first word
local function scene(opt)
  asked_at = nil
  local used, went, open = 0, 0, false
  local who = opt.who or "Degbel"
  local mine = who == "Degdan" and ME or "0000000000000404"
  local x = opt.x or 189
  base(who, {
    uses = function() return {} end, on_mount = function() return false end, spell_count = function() return 1 end,
    lock = function(e) return LOCK[e] end, items = function() return opt.key and { { guid = "K", entry = KEY, count = 1, bag = 0, slot = 65 } } or {} end,
    path = function(px) return { length = math.abs(x - px), partial = false, points = { { x, 74, 105 }, { px, 74, 105 } } } end,
    path_from = function() return { length = 9, partial = false, points = { { 0, 0, 0 } } } end,
    approach = function(g) if g == DOOR then went = went + 1 x = math.max(177, x - 2) end return true end,
    use_object = function(g) if g == DOOR then used = used + 1 if not opt.stuck then open = true end end return true end,
  })
  memory.phase, memory.stop, memory.on_map, memory.arrived, memory.arrived_time = who == "Degdan" and "walk" or "ready", 3, 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  memory.unlock = opt.memory
  for t = 1, opt.ticks or 70 do
    local o = obs_of(50000 + t, mine, who == "Degdan" and 1 or 4, { x = x, y = 74, z = 105, power_type = who == "Degdan" and 1 or 3, power = 0, level = 60, in_combat = false, free_slots = 5 })
    o.objects = { { guid = DOOR, entry = 175167, name = "Viewing Room Door", type = 0, ready = not open, flags = 34, x = 174.4, y = 77.9, z = 105, distance = math.abs(x - 174.4) } }
    if opt.pack then
      o.units[1] = { guid = "F130002905000071", entry = 10495, name = "Diseased Ghoul", x = opt.pack, y = 74, z = 105, distance = math.abs(x - opt.pack), level = 60, health = 4000, max_health = 4000,
                     hostile = true, unit_flags = 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0, dead = opt.dies and t > opt.dies or false }
    end
    for i, n in ipairs({ "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }) do
      if n ~= who then
        o.party[#o.party + 1] = { name = n, guid = n == "Degdan" and ME or string.format("%016X", 0x3FF + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = o.x + 3, y = o.y, z = 105,
                       health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
      end
    end
    memory.now = o.time
    if who ~= "Degdan" then
      on_message("Degdan", "hi 289 tank 0 0 0 1 0 0 - 0")
      on_message("Degdan", "st ready 289 189.0 74.0 105.0 none 0 0 0 none 0 0 0")
      if t % 40 == 14 and not opt.quiet and not (opt.once and t > 14) then on_message(opt.from or "Degdan", "unlock " .. DOOR) end
    end
    decide(o)
    if who == "Degdan" and opt.walk and t > 14 then wb.move_to(103, 74, 105) end
    if not asked_at then for _, s in ipairs(told) do if string.find(s, "unlock", 1, true) then asked_at = x end end end
  end
  return used, went, open
end
local all = function() return table.concat(said, " | ") end
local function words() local n = {} for _, s in ipairs(told) do local to = string.match(s, "^(%a+): unlock " .. DOOR .. "$") if to then n[to] = (n[to] or 0) + 1 end end return n end

local used, went, open = scene({ key = true })
expect(used == 1 and went > 0 and open, "whoever has the key goes up and opens it, one click", used .. " " .. went .. " " .. all())
expect(has("Viewing Room Door: we can open it"), "and says so", all())
used, went = scene({ key = true, once = true, x = 340, ticks = 160 })
expect(used == 0 and went > 0 and went < 70 and has("asks for the door no more"), "the leader asks no more: we stay with the others", used .. " " .. went .. " " .. all())
-- Thrall's case: the holder beside the leader, a living one nearer to the door than both.
used, went = scene({ key = true, x = 200, pack = 180, ticks = 200 })
expect(used == 0 and went == 0 and has("Diseased Ghoul stands by Viewing Room Door"), "a living one by the door: not up to it", used .. " " .. went .. " " .. all())
used = scene({ key = true, x = 200, pack = 180, dies = 60, ticks = 200 })
expect(used == 1, "that one dead: up to it and opened", used .. " " .. all())
expect(scene({ key = true, x = 200, pack = 168, ticks = 200 }) == 1, "one behind the shut door: no matter", all())
used = scene({ key = true, x = 200, pack = 180, ticks = 800 })
expect(used == 1, "three minutes and it lives still: opened all the same", used .. " " .. all())
used, went = scene({})
expect(used == 0 and went == 0, "without the key: nothing", used .. " " .. went)
expect(scene({ key = true, quiet = true }) == 0, "not asked: nothing", all())
expect(scene({ key = true, from = "Degmir" }) == 0, "asked by another than the leader: nothing", all())
expect(scene({ key = true, stuck = true, ticks = 48 }) == 3, "it stays shut: three clicks for one word", all())
expect(scene({ key = true, memory = "x" }) == 1, "memory of another shape: no error", all())
used = scene({ who = "Degdan", walk = true, ticks = 70 })
local w = words()
expect(used == 0 and asked_at and asked_at <= 180.5, "the leader walks up to it first, and asks only there (Ventok, 03:10:39)", tostring(asked_at) .. " " .. all())
expect(used == 0 and w.degbel and w.degmir and w.degzan and w.degvar and w.degbel <= 2, "the leader before it: asks the party, every ten seconds", tostring(w.degbel) .. " " .. all())
expect(has("Viewing Room Door wants item 13873"), "and says what it wants", all())
used = scene({ who = "Degdan", walk = true, key = true })
expect(next(words()) == nil and used >= 1, "the leader has the key: opens it, asks nobody", used .. " " .. all())
if bad > 0 then error("failed: " .. bad) end
