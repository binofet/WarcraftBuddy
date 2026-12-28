-- A curse left on one of ours is taken off when the fight is over, by the mage or druid of a
-- five (dungeon/uncurse.lua; Curse of the Firebrand, the Lower Spire, 2026-12-28 01:51:32).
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

local BURN = { name = "Curse of the Firebrand", dispel = 2, effects = { 6, 0, 0 }, auras = { 3, 0, 0 }, points = { 657, 0, 0 }, triggers = { 0, 0, 0 }, duration = 300, cost = 0, cost_percent = 0,
               power_type = 0, cooldown = 0, cast_time = 2, range = 30, range_min = 0, range_friend = 30, targets = { 6, 0, 0 } }
-- `opt.who` with the curse on `opt.on` for some seconds; `opt.works`: the press takes it off.
local function scene(opt)
  local pressed, stood, curse, hist = {}, 0, { left = 290 }, {}
  local who, class = opt.who or "Degzan", opt.class or 8
  local mine = who == "Degmir" and "0000000000000401" or "0000000000000402"
  local target = opt.on == "self" and mine or ME
  local sits = opt.sits
  local lift = { name = "Remove Curse", dispel = 0, effects = { 38, 0, 0 }, auras = { 0, 0, 0 }, points = { 1, 0, 0 }, triggers = { 0, 0, 0 }, cost = 0, cost_percent = 8, power_type = 0, cooldown = 0,
                 cast_time = 0, range = 40, range_min = 0, range_friend = 40, targets = { 21, 0, 0 } }
  local now
  base(who, {
    uses = function() return {} end, on_mount = function() return false end, mounted = function() return opt.mounted or false end,
    spellbook = function() return opt.no_spell and {} or { { id = 475, name = "Remove Curse", level = 18, passive = false } } end, spell_count = function() return 1 end,
    spell = function(id)
      if id == 475 then return lift end
      if id == 16071 then local c = {} for k, v in pairs(BURN) do c[k] = v end c.dispel = opt.kind or 2 if opt.weak then c.auras = { 22, 0, 0 } end return c end
      if id == 430 then return { name = "Drink", auras = { 85, 0, 0 }, effects = { 6, 0, 0 }, points = { 0, 0, 0 }, triggers = { 0, 0, 0 }, cost = 0, cost_percent = 0 } end
    end,
    auras = function(g)
      local l = {}
      if g == target and curse then l[1] = { spell = 16071, harmful = true, remaining = curse.left, stacks = 1 } end
      if g == mine and sits then l[#l + 1] = { spell = 430, harmful = false, remaining = 20 } end
      return l
    end,
    stand = function() stood, sits = stood + 1, nil end, sight = function() return not opt.hidden end,
    cast = function(id, g)
      if id ~= 475 then return end
      pressed[#pressed + 1] = { g = g, t = now }
      table.insert(hist, 1, { id = #pressed, spell = 475, tag = 0, age = 0, stage = #pressed <= (opt.refused or 0) and "failed" or "launched" })
      if opt.works ~= false and #pressed > (opt.refused or 0) then curse = nil end
    end,
  })
  memory.phase, memory.on_map, memory.arrived, memory.arrived_time = "ready", 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  memory.uncursed = opt.memory
  for t = 1, 80 do
    now = t
    for _, p in ipairs(hist) do p.age = p.age + 0.25 end
    if curse then curse.left = curse.left - 0.25 end
    local o = obs_of(50000 + t, mine, class, { x = 239, y = 184, z = 110, power_type = opt.form and 1 or 0, power = 1000, level = 60, in_combat = opt.fight or false, free_slots = 5, presses = hist })
    if opt.fight then
      o.units[1] = { guid = "F1300028EC000099", entry = 10476, name = "Scholomance Necrolyte", x = 236, y = 184, z = 110, distance = 3, level = 58, health = 4000, max_health = 4000, hostile = true,
                     target = ME, unit_flags = 0x80000, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    for i, n in ipairs({ "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }) do
      if n ~= who then
        o.party[#o.party + 1] = { name = n, guid = n == "Degdan" and ME or string.format("%016X", 0x3FF + i), unit = 100 + i, in_view = true, online = true, distance = opt.far or 4, x = o.x - 3, y = o.y, z = 110,
                       health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
      end
    end
    memory.now = o.time
    on_message("Degdan", "hi 289 tank 0 0 0 1 0 0 - 0")
    on_message("Degdan", "st ready 289 239.0 184.0 110.0 none 0 0 0 none 0 0 0")
    decide(o)
  end
  return #pressed, pressed[1] and pressed[1].g, stood, pressed[1] and pressed[1].t
end
local all = function() return table.concat(said, " | ") end

local n, g, stood, at = scene({})
expect(n == 1 and g == ME, "the mage takes it off the tank, once", tostring(n) .. " " .. tostring(g) .. " " .. all())
expect(at and at < 20, "at once, not after the drink", at)
expect(has("Curse of the Firebrand taken off Degdan"), "and said", all())
n, g = scene({ on = "self" })
expect(n == 1 and g == "0000000000000402", "off itself", tostring(n) .. " " .. tostring(g))
n = scene({ who = "Degmir", class = 11 })
expect(n == 1, "a druid the same", n)
expect(scene({ who = "Degmir", class = 11, form = true }) == 0, "a druid in its shape stays in it", all())
n, g, stood = scene({ sits = true })
expect(n == 1 and stood > 0, "sitting at the drink: up first", tostring(n) .. " " .. stood)
expect(scene({ works = false }) == 1, "it stays on after the press: not again", all())
expect(scene({ refused = 1 }) == 2, "refused: once more", all())
expect(scene({ kind = 1 }) == 0, "magic, not a curse: nothing", all())
expect(scene({ far = 60 }) == 0, "out of reach: nothing", all())
expect(scene({ hidden = true }) == 0, "out of sight: nothing", all())
expect(scene({ mounted = true }) == 0, "on a mount: nothing", all())
expect(scene({ no_spell = true }) == 0, "never learned: nothing", all())
expect(scene({ memory = "x" }) == 1, "memory of another shape: no error", all())
expect(scene({ memory = { [ME .. " 16071"] = 7 } }) == 1, "nor within it", all())
-- In a fight (Maldan, the Lower Spire, 2026-12-28 02:00:55): the mage only, and only what takes health.
n, g, stood, at = scene({ fight = true })
expect(n == 1 and g == ME and at < 20 and has("in the fight: Curse of the Firebrand taken off Degdan"), "in a fight the mage takes it off, once", tostring(n) .. " " .. all())
expect(scene({ fight = true, works = false }) == 1, "it stays on in the fight: not again", all())
expect(scene({ fight = true, weak = true }) == 0, "one that takes no health: not in a fight", all())
expect(scene({ weak = true }) == 1, "that one after the fight", all())
expect(scene({ who = "Degmir", class = 11, fight = true }) == 0, "a druid not in a fight", all())
if bad > 0 then error("failed: " .. bad) end
