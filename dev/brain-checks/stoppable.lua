-- An interrupt is not thrown again at a cast that ran on through one (stoppable.lua; 120 recordings,
-- 23 to 27 Dec 2026: of 2,257 that landed on a cast 356 went at such ones, Throw Dynamite first).
local inc
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local Z = { 0, 0, 0 }
local function fact(name, effects, auras, cast, range) return { name = name, effects = effects or Z, auras = auras or Z, points = Z, targets = { 6, 0, 0 }, triggers = Z, cost = 0, cost_percent = 0,
  power_type = 0, cooldown = 0, cast_time = cast or 0, range = range or 30, range_friend = 40, range_min = 0, duration = 0 } end
local FACTS = { [118] = fact("Polymorph", { 6, 0, 0 }, { 5, 0, 0 }), [1766] = fact("Kick", { 68, 0, 0 }, nil, 0, 5), [2139] = fact("Counterspell", { 68, 0, 0 }), [6064] = fact("Heal", { 10, 0, 0 }, nil, 3), [8362] = fact("Renew", { 6, 0, 0 }, { 8, 0, 0 }, 1), [9672] = fact("Frostbolt", { 2, 0, 0 }, nil, 3) }
FACTS[40062] = fact("Throw Dynamite", { 2, 0, 0 }, nil, 3)
FACTS[118].mechanic, FACTS[6064].cost_percent = 17, 32
local AURAS, CLS = {}, 8
local said, cast, kept
local function start(k)
  inc, memory, said, cast, kept = { bars = false }, {}, {}, {}, k
  wb = setmetatable({ name = "Ragtok", log = function(s) said[#said + 1] = s end, keep = function(t) kept = t return true end, kept = function() return kept end,
    spell_count = function() return 1 end, spellbook = function() return { CLS == 4 and { id = 1766, name = "Kick", level = 24, passive = false } or { id = 2139, name = "Counterspell", level = 24, passive = false } } end,
    spell = function(i) return FACTS[i] end, cooldown = function() return 0 end, auras = function(g) return AURAS[g] or {} end, mounted = function() return false end,
    combo_points = function() return 0 end, items = function() return {} end, sight = function() return true end,
    cast = function(i, g) cast[#cast + 1] = i .. "@" .. tostring(g) return true end }, { __index = function() return none end })
end
local ABBOT, WIZ = "f1300010cf000092", "f1300010cc00009a"
local function foe(guid, entry, name, d, spell)
  return { guid = guid, entry = entry, name = name, kind = "creature", hostile = true, attackable = true, is_player = false, dead = false, health = 3000, max_health = 3540, x = d, y = 0, z = 0, distance = d,
           level = 39, unit_flags = 0x80000, casting_spell = spell or 0, cast_remaining = spell and 2 or 0, power = 100, max_power = 100, power_type = 0, target = "me", in_combat = true }
end
local G = "f1300010cf000092"
-- One mage at one foe that begins `spell`, three seconds, over and over; `stops`: our interrupt
-- ends it; `miss`: what the server says of ours. The number of Counterspells in `casts` of them.
local function play(spell, casts, stops, miss, k)
  start(k)
  local n, presses, dead = 0, {}, false
  local class
  local real = wb.cast
  wb.cast = function(i, g)
    real(i, g)
    if i == 2139 then n = n + 1 presses = { { id = n, spell = i, stage = "launched", miss = miss } } if stops and not miss then dead = true end end
    return true
  end
  class = include("class")
  for tick = 1000, 1000 + casts * 40 - 1 do
    local at = (tick - 1000) % 40
    if at == 0 then dead = false end
    local u = foe(G, 4303, "Foe", 20, spell)
    u.cast_remaining = 3 - at / 4
    if at >= 12 or dead then u.casting_spell, u.cast_remaining = 0, 0 end
    local o = { guid = "me", class = CLS, tick = tick, time = tick / 4, level = 36, health = 1100, max_health = 1100, power = 2000, max_power = 2000, power_type = 0, base_mana = 1000, x = 0, y = 0, z = 0,
                in_combat = true, moving = false, units = { u }, party = {}, items = {}, auras = {}, presses = presses, facing = 0 }
    -- Its own cooldown, 24 seconds in the game: ready for each cast here.
    wb.cooldown = function() return at >= 1 and at < 12 and n > 0 and memory.cs == math.floor((tick - 1000) / 40) and 1 or 0 end
    local before = n
    class.fight(o, u)
    if n > before then memory.cs = math.floor((tick - 1000) / 40) end
  end
  return n
end
local n = play(40062, 5, false)
expect(n == 1 and #said == 1 and kept and kept.unstoppable and kept.unstoppable["40062"] == "Throw Dynamite", "ran on through ours: once, and never at that spell again, kept", n .. " " .. tostring(said[1]))
n = play(40062, 3, false, nil, { unstoppable = { ["40062"] = "Throw Dynamite" }, menders = { ["1"] = { name = "x", spell = 2 } } })
expect(n == 0 and kept.menders, "known from before: none", n)
n = play(9672, 5, true)
expect(n == 5 and #said == 0, "stopped: every time again", n)
n = play(9672, 5, false, "miss")
expect(n == 5 and #said == 0, "ours missed: nothing learned", n)
n = play(9672, 5, false, "immune")
expect(n == 1 and kept and kept.unstoppable and kept.unstoppable["9672"], "it is immune, and wears nothing that makes it so: once, and kept", n)
-- Inside an immunity that outlasts the cast: none; one that ends before the cast does: pressed.
FACTS[9438] = fact("Arcane Bubble", { 6, 6, 6 }, { 39, 25, 39 })
AURAS[G] = { { spell = 9438, remaining = 8 } }
n = play(9672, 2, true)
expect(n == 0 and #said == 0, "inside Arcane Bubble: no Counterspell", n)
AURAS[G] = { { spell = 9438, remaining = 1 } }
n = play(9672, 2, true)
expect(n == 2, "the bubble gone before the cast is done: pressed", n)
n = play(9672, 2, false, "immune")
expect(not (kept and kept.unstoppable), "immune by what it wears: nothing learned", said[1])
AURAS[G] = nil
FACTS[40062].prevention = 0
n = play(40062, 3, false)
expect(n == 0, "the client says it cannot be stopped: none", n)
FACTS[9672].prevention = 1
n = play(9672, 3, true)
expect(n == 3, "the client says it can: as ever", n)
FACTS[40062].prevention = nil
start({ unstoppable = "x" })
memory.unstoppable, memory.stopping = nil, "old"
expect(include("stoppable").can(9672) and (include("stoppable").watch({ tick = 1, units = {} }) or true), "other shapes in what is kept: no error")
if bad > 0 then error(bad .. " wrong") end
