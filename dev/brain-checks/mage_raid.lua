-- A mage, in a raid, a party or alone: Frostbolt at one foe however near it is;
-- Arcane Explosion and Cone of Cold only for three and more, but for the foe
-- at our feet within two blasts of dead with Fire Blast cooling (Arcane
-- Explosion), and the one hitting us with Frost Nova spent (one Cone, a step).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local cone, burst, bolt = "Cone of Cold", "Arcane Explosion", "Frostbolt"
local function first(unpressed, near, o)
  o = o or {}
  inc, memory = { bars = false }, {}
  local mage = include("classes/mage")
  local cast
  local e = { guid = "e", hostile = true, health = o.health or 1000, max_health = 1000, distance = 6, targeting_me = o.on_us }
  local units = { e }
  for i = 2, near do units[i] = { guid = "e" .. i, hostile = true, health = 1000, max_health = 1000, distance = 6, unit_flags = o.idle and 0 or 0x80000 } end
  if o.pal then units[#units + 1] = { guid = "pal", is_player = true, in_party = true, hostile = false, dead = false, distance = 6 } end
  if unpressed then memory.unpressed = 5 end
  wb = {}
  local no = function() return false end
  local stepped
  local c = setmetatable({ enemy = e, dist = 6, hp = 1, mana = 1, obs = { tick = 5, level = 38, in_combat = true, moving = false, units = units, presses = {} },
    ready = function(n) return not (o.spent and o.spent[n]) end,
    pressed_by_melee = function() return o.on_us and e or nil end,
    aura = function(u, n) return o.coned and n == cone or o.frozen and n == "Frost Nova" or false end,
    back_off = function() stepped = true cast = cast or "step" return true end,
    known = function() return true end, cast = function(n) cast = cast or n return n == cone or n == burst or n == bolt end },
    { __index = function() return no end })
  mage.ranged(c)
  c.cast = function(n)
    if o.spent and o.spent[n] then return false end
    if n == cone or n == burst or n == bolt or (o.fire and n == "Fire Blast") then cast = cast or n return true end
    return false
  end
  mage.fight(c)
  return cast
end
local function case(want, what, ...) local got = first(...) expect(got == want, what, got) end
case(bolt, "raid, one boss near: Frostbolt", true, 1)
case(bolt, "raid, two near: Frostbolt", true, 2)
case(cone, "raid, three near: all of them", true, 3)
case(bolt, "party or alone, one foe near: Frostbolt", false, 1)
case(bolt, "party or alone, two near: Frostbolt", false, 2)
case(cone, "party or alone, three near: Cone of Cold", false, 3)
case(bolt, "three near, two of them not in the fight: Frostbolt", false, 3, { idle = true })
case(burst, "three near, Cone of Cold cooling: Arcane Explosion", false, 3, { spent = { [cone] = true } })
-- One blast at 38 is about 147: two are 294.
case(burst, "one foe at 250 health, Fire Blast cooling: Arcane Explosion to finish", false, 1, { health = 250, spent = { ["Fire Blast"] = true } })
case("Fire Blast", "one foe at 150 health, Fire Blast ready: Fire Blast, no Arcane Explosion", false, 1, { health = 150, fire = true })
case(bolt, "one foe at 400 health, Fire Blast cooling: more than two blasts, Frostbolt", false, 1, { health = 400, spent = { ["Fire Blast"] = true } })
case(bolt, "one foe hitting us, Frost Nova ready: no Cone of Cold of ours (the Nova's turn)", false, 1, { on_us = true })
case(cone, "one foe hitting us, Frost Nova spent: one Cone of Cold to slow it", false, 1, { on_us = true, spent = { ["Frost Nova"] = true } })
case("step", "the one hitting us slowed by the Cone: a step away, no second Cone", false, 1, { on_us = true, coned = true, spent = { ["Frost Nova"] = true } })
case(cone, "three frozen at our feet, one of our party by: the Cone, no step out of the knot", false, 3, { on_us = true, frozen = true, pal = true })
case("step", "three frozen and we are alone: a step away", false, 3, { on_us = true, frozen = true })
case("step", "one frozen, one of our party by: a step away, as before", false, 1, { on_us = true, frozen = true, pal = true })
if bad > 0 then error("failed: " .. bad) end
