-- The casters' way out on the run (class.lua M.escape calls cls.escape(c,
-- chaser, why) while the flight is slowed, dazed or rooted): one press a call,
-- nothing that needs us to face what is behind us, a single target only when
-- one alone is on us, and false (the flight goes on) when there is nothing.
-- (Tirion, 23 Dec: 131 of 206 deaths in flight were slowed runners, caught
-- within 24-28 yd.)
function include(n) return {} end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({}, { __index = function() return function() end end })

-- Every spell an escape presses is in the class's M.escapes, which training
-- (world/errands.lua) reads to buy them first.
local seen = {}
local function load(name)
  local m = assert(loadfile(BRAINS .. "/classes/" .. name .. ".lua"))()
  seen[#seen + 1] = { name = name, m = m, pressed = {} }
  return m
end

-- A stand-in for class.lua's c: knows `kit`, presses by name, counts foes.
local function fake(kit, opts)
  opts = opts or {}
  local c = { pressed = {}, free = true, hp = opts.hp or 0.5, mana = 0.8 }
  c.obs = { tick = opts.tick or 1000, guid = "me", units = opts.units or {}, moving = opts.moving ~= false, presses = {} }
  local knows = {} for _, n in ipairs(kit) do knows[n] = true end
  local auras = opts.auras or {}
  function c.known(n) return knows[n] and 1 or nil end
  function c.ready(n) return knows[n] == true end
  function c.aura(u, n) return auras[n] and { spell = 1 } or nil end
  function c.has(n) return auras[n] ~= nil end
  function c.indoors() return opts.indoors or false end
  function c.outclassed() return opts.big, opts.big and (opts.n or 1) or 0 end
  function c.enemies(y)
    local k = 0
    for _, u in ipairs(c.obs.units) do if u.hostile and u.distance <= y then k = k + 1 end end
    return k
  end
  function c.cast(n, target)
    if not knows[n] then return false end
    -- As class.lua: at a unit behind us, on the run, nothing is pressed.
    if type(target) == "table" and target.hostile and c.obs.moving and math.abs(target.bearing or 0) > 1.4 then return false end
    c.pressed[#c.pressed + 1] = n
    seen[#seen].pressed[n] = true
    memory.pressed_at = c.obs.tick
    return true
  end
  return c
end
local function foe(d, bearing) return { guid = "f" .. d, hostile = true, is_player = true, distance = d, bearing = bearing or 3.1 } end
local SLOWED = { slowed = true, foes = 1 }
local DAZED = { slowed = true, dazed = true, foes = 1 }
local ROOTED = { rooted = true, foes = 1 }

-- Mage: Frost Nova with a foe within 10 yd, else Blink.
do
  local m = load("mage")
  memory = {}
  local c = fake({ "Frost Nova", "Blink" }, { units = { foe(6) } })
  expect(m.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Frost Nova" and #c.pressed == 1, "mage, foe at 6 yd: Frost Nova, one press", c.pressed[1])
  c = fake({ "Frost Nova", "Blink" }, { units = { foe(18) } })
  expect(m.escape(c, c.obs.units[1], DAZED) and c.pressed[1] == "Blink", "mage, foe at 18 yd: Blink", c.pressed[1])
  c = fake({ "Frostbolt" }, { units = { foe(6) } })
  expect(m.escape(c, c.obs.units[1], SLOWED) == false and #c.pressed == 0, "mage with neither: nothing, run on", #c.pressed)
  -- The run's first tick: standing, facing the one who struck us.
  c = fake({ "Frost Nova", "Blink" }, { units = { foe(18, 0.2) }, moving = false })
  expect(m.escape(c, c.obs.units[1], { struck = true, foes = 1 }) == false and #c.pressed == 0, "mage struck, facing it at 18 yd: no Blink towards it", c.pressed[1])
  c = fake({ "Frost Nova", "Blink" }, { units = { foe(18, 2.8) }, moving = false })
  expect(m.escape(c, c.obs.units[1], ROOTED) and c.pressed[1] == "Blink", "mage rooted, it behind us: Blink", c.pressed[1])
end

-- Priest: Psychic Scream within 8 yd; else a shield, not under Weakened Soul.
do
  local p = load("priest")
  memory = {}
  local c = fake({ "Psychic Scream", "Power Word: Shield" }, { units = { foe(5) } })
  expect(p.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Psychic Scream", "priest, foe at 5 yd: Psychic Scream", c.pressed[1])
  c = fake({ "Psychic Scream", "Power Word: Shield" }, { units = { foe(15) } })
  expect(p.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Power Word: Shield", "priest, foe at 15 yd: shield", c.pressed[1])
  c = fake({ "Psychic Scream", "Power Word: Shield" }, { units = { foe(15) }, auras = { ["Weakened Soul"] = true } })
  expect(p.escape(c, c.obs.units[1], SLOWED) == false, "priest under Weakened Soul, foe at 15: run on", c.pressed[1])
end

-- Shaman: Earthbind as we pass; Frost Shock only rooted, one foe alone.
do
  local s = load("shaman")
  memory = {}
  local c = fake({ "Earthbind Totem", "Frost Shock" }, { units = { foe(10) } })
  expect(s.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Earthbind Totem", "shaman, foe at 10: Earthbind Totem", c.pressed[1])
  memory = {}
  c = fake({ "Frost Shock" }, { units = { foe(10) } })
  expect(s.escape(c, c.obs.units[1], SLOWED) == false, "shaman slowed on the run: no Frost Shock behind us", c.pressed[1])
  c = fake({ "Frost Shock" }, { units = { foe(10, 0.2) }, moving = false })
  expect(s.escape(c, c.obs.units[1], ROOTED) and c.pressed[1] == "Frost Shock", "shaman rooted, one on us: Frost Shock", c.pressed[1])
  memory = {}
  c = fake({ "Frost Shock" }, { units = { foe(10, 0.2), foe(12, 0.2) }, moving = false })
  expect(s.escape(c, c.obs.units[1], { rooted = true, foes = 2 }) == false, "shaman rooted, two on us: no single target", c.pressed[1])
  -- Ghost Wolf, when nothing faster stops the chaser.
  memory = {}
  c = fake({ "Ghost Wolf" }, { units = { foe(10) } })
  expect(s.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Ghost Wolf", "shaman slowed, no totem: Ghost Wolf", c.pressed[1])
  expect(s.escape(c, c.obs.units[1], SLOWED) == false and #c.pressed == 1, "shaman: no second Ghost Wolf within six seconds", c.pressed[2])
  memory = {}
  c = fake({ "Ghost Wolf" }, { units = { foe(4) } })
  expect(s.escape(c, c.obs.units[1], { struck = true, foes = 1 }) and c.pressed[1] == "Ghost Wolf", "shaman struck by a player, not slowed: Ghost Wolf", c.pressed[1])
  memory = {}
  c = fake({ "Earthbind Totem", "Ghost Wolf" }, { units = { foe(10) } })
  expect(s.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Earthbind Totem", "shaman with a totem: Earthbind before Ghost Wolf", c.pressed[1])
  memory = {}
  c = fake({ "Ghost Wolf" }, { units = { foe(3) } })
  expect(s.escape(c, c.obs.units[1], DAZED) == false, "shaman dazed: no two seconds standing for Ghost Wolf", c.pressed[1])
  c = fake({ "Ghost Wolf" }, { units = { foe(10) }, indoors = true })
  expect(s.escape(c, c.obs.units[1], SLOWED) == false, "shaman indoors: no Ghost Wolf", c.pressed[1])
  c = fake({ "Earthbind Totem", "Ghost Wolf" }, { units = { foe(10) }, auras = { ["Ghost Wolf"] = true } })
  expect(s.escape(c, c.obs.units[1], SLOWED) == false, "shaman already a wolf: nothing pressed, the run goes on", c.pressed[1])
end

-- Warlock: Fear only rooted, one alone on us within 10 yd.
do
  local w = load("warlock")
  memory = {}
  local c = fake({ "Fear" }, { units = { foe(6, 0.2) }, moving = false })
  expect(w.escape(c, c.obs.units[1], ROOTED) and c.pressed[1] == "Fear", "warlock rooted, one at 6 yd: Fear", c.pressed[1])
  memory = {}
  c = fake({ "Fear" }, { units = { foe(6) } })
  expect(w.escape(c, c.obs.units[1], SLOWED) == false and #c.pressed == 0, "warlock slowed on the run: no stop for Fear", c.pressed[1])
  c = fake({ "Fear" }, { units = { foe(6, 0.2), foe(7, 0.2) }, moving = false })
  expect(w.escape(c, c.obs.units[1], { rooted = true, foes = 2 }) == false, "warlock rooted, two on us: no Fear", c.pressed[1])
end

-- Druid: a shift sheds roots and slows; not for a daze alone, not twice in 6 s.
do
  local d = load("druid")
  memory = {}
  local c = fake({ "Travel Form", "Cat Form" }, { units = { foe(10) } })
  expect(d.escape(c, c.obs.units[1], ROOTED) and c.pressed[1] == "Travel Form", "druid rooted outdoors: Travel Form", c.pressed[1])
  c = fake({ "Travel Form", "Cat Form" }, { units = { foe(10) }, tick = 1010 })
  expect(d.escape(c, c.obs.units[1], ROOTED) == false, "druid: not again within six seconds", c.pressed[1])
  memory = {}
  c = fake({ "Travel Form", "Cat Form" }, { units = { foe(10) }, indoors = true })
  expect(d.escape(c, c.obs.units[1], SLOWED) and c.pressed[1] == "Cat Form", "druid slowed under a roof: Cat Form", c.pressed[1])
  memory = {}
  c = fake({ "Travel Form", "Cat Form" }, { units = { foe(10) } })
  expect(d.escape(c, c.obs.units[1], DAZED) == false, "druid dazed only: no shift", c.pressed[1])
end

-- Evade: a player far above us on us (c.outclassed), at the first hit, before
-- any slow (Tirion, 23 Dec: 80 resident deaths in a median 17 s). Nothing
-- when no such player is on us.
do
  memory = {}
  local m = load("mage")
  local big = foe(6, 0.1)
  local c = fake({ "Frost Nova", "Blink", "Ice Block" }, { units = { big }, big = big, moving = false })
  expect(m.evade(c) and c.pressed[1] == "Frost Nova", "mage outclassed, it at 6 yd: Frost Nova", c.pressed[1])
  c = fake({ "Frost Nova", "Blink", "Ice Block" }, { units = { big }, big = big, moving = false, hp = 0.2 })
  expect(m.evade(c) and c.pressed[1] == "Ice Block", "mage outclassed, nearly dead: Ice Block", c.pressed[1])
  c = fake({ "Frost Nova", "Blink" }, { units = { foe(25, 0.1) }, big = foe(25, 0.1), moving = false })
  expect(m.evade(c) == false and #c.pressed == 0, "mage outclassed, it at 25 yd: no Blink towards it", c.pressed[1])
  c = fake({ "Frost Nova" }, { units = { big }, moving = false })
  expect(m.evade(c) == false, "mage, an equal on us: no evade", c.pressed[1])

  local p = load("priest")
  c = fake({ "Psychic Scream", "Power Word: Shield" }, { units = { big }, big = big, moving = false })
  expect(p.evade(c) and c.pressed[1] == "Power Word: Shield", "priest outclassed: shield first", c.pressed[1])
  c = fake({ "Psychic Scream", "Power Word: Shield" }, { units = { big }, big = big, moving = false, auras = { ["Weakened Soul"] = true } })
  expect(p.evade(c) and c.pressed[1] == "Psychic Scream", "priest outclassed, shielded lately, it at 6 yd: Psychic Scream", c.pressed[1])

  memory = {}
  local s = load("shaman")
  c = fake({ "Earthbind Totem", "Frost Shock" }, { units = { big }, big = big, moving = false })
  expect(s.evade(c) and c.pressed[1] == "Earthbind Totem", "shaman outclassed: Earthbind", c.pressed[1])
  c = fake({ "Frost Shock" }, { units = { big }, big = big, moving = false })
  expect(s.evade(c) and c.pressed[1] == "Frost Shock", "shaman outclassed, no Earthbind: Frost Shock at it", c.pressed[1])
  memory = {}
  c = fake({ "Frost Shock" }, { units = { big }, big = big, n = 2, moving = false })
  expect(s.evade(c) == false, "shaman, two far above on us: no single target", c.pressed[1])

  memory = {}
  local w = load("warlock")
  c = fake({ "Fear", "Death Coil", "Howl of Terror" }, { units = { big }, big = big, moving = false })
  expect(w.evade(c) and c.pressed[1] == "Death Coil", "warlock outclassed: Death Coil", c.pressed[1])
  c = fake({ "Fear" }, { units = { big }, big = big, moving = false })
  expect(w.evade(c) and c.pressed[1] == "Fear", "warlock outclassed at level 30: Fear", c.pressed[1])
  memory = {}
  c = fake({ "Fear", "Death Coil" }, { units = { foe(6) } })
  expect(w.escape(c, c.obs.units[1], SLOWED) == false, "warlock slowed, Death Coil at a chaser behind us: not pressed", c.pressed[1])

  local d = load("druid")
  c = fake({ "Barkskin", "Entangling Roots" }, { units = { big }, big = big, moving = false })
  expect(d.evade(c) and c.pressed[1] == "Barkskin", "druid outclassed: Barkskin", c.pressed[1])
  c = fake({ "Entangling Roots" }, { units = { big }, big = big, moving = false })
  expect(d.evade(c) and c.pressed[1] == "Entangling Roots", "druid outclassed, no Barkskin: Roots on it", c.pressed[1])
  memory = {}
  c = fake({ "Travel Form", "Cat Form" }, { units = { foe(10) } })
  expect(d.escape(c, c.obs.units[1], { outclassed = true, foes = 1 }) and c.pressed[1] == "Travel Form", "druid in flight from one far above, not slowed: Travel Form", c.pressed[1])
  memory = {}
  c = fake({ "Travel Form", "Cat Form" }, { units = { foe(10) } })
  expect(d.escape(c, c.obs.units[1], { struck = true, foes = 1 }) and c.pressed[1] == "Travel Form", "druid in flight, struck by a player, not slowed: Travel Form", c.pressed[1])
end

for _, k in ipairs(seen) do
  local list = {}
  for _, n in ipairs(k.m.escapes or {}) do list[n] = true end
  for n in pairs(k.pressed) do expect(list[n], k.name .. ": " .. n .. " is in M.escapes", "missing") end
end

if bad > 0 then error(bad .. " wrong") end
