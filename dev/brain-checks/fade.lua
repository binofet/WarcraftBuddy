-- A party's priest with creatures on it presses Fade first when one of ours is
-- near to take them back; not alone, not from a player, not with nothing on it,
-- and not before the heal of another who is nearly dead.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function first(o)
  inc, memory = { bars = false }, {}
  wb = {}
  local priest = include("classes/priest")
  local units = { { guid = "mob", hostile = true, is_player = o.player or false, health = 500, max_health = 500, distance = 3, target = o.on or "me" } }
  if o.friend then
    units[2] = { guid = "pal", is_player = true, in_party = o.friend.party ~= false, hostile = false, dead = o.friend.dead or false, health = o.friend.health or 900, max_health = 1000,
                 distance = o.friend.d or 6, class = o.friend.class or 1, power_type = o.friend.power or 1 }
  end
  local pressed
  local no = function() return false end
  local c = setmetatable({ enemy = units[1], dist = 3, hp = o.hp or 0.9, mana = 0.8, obs = { guid = "me", tick = 5, level = 24, in_combat = true, units = units, presses = {} },
    only_looks = function(u) return o.looks == true and u.guid == "mob" end,
    ready = function() return true end, known = function() return true end, favour = function() return 0 end,
    cast = function(n) if o.spent == n then return false end pressed = pressed or n return true end },
    { __index = function() return no end })
  priest.support(c)
  return pressed
end
local function case(want, what, o) local got = first(o) expect(got == want, what, got) end
local WARRIOR = {}
case("Fade", "a creature on us, our warrior six yards off", { friend = WARRIOR })
expect(first({ friend = WARRIOR, looks = true }) ~= "Fade", "it only looks at us and is the warrior's: no Fade")
case("Fade", "our paladin the one near", { friend = { class = 2, power = 0 } })
case("Power Word: Shield", "Fade cooling: the shield", { friend = WARRIOR, spent = "Fade" })
case("Power Word: Shield", "alone: the shield", {})
case("Power Word: Shield", "only a mage of ours near: the shield", { friend = { class = 8, power = 0 } })
case("Power Word: Shield", "the warrior dead: the shield", { friend = { dead = true } })
case("Power Word: Shield", "the warrior forty yards off: the shield", { friend = { d = 40 } })
case("Power Word: Shield", "a warrior not of our party: the shield", { friend = { party = false } })
case("Power Word: Shield", "a player on us: the shield", { friend = WARRIOR, player = true })
expect(first({ friend = { health = 600 }, on = "pal" }) ~= "Fade", "the creature on the warrior, not on us: no Fade")
expect(first({ friend = { health = 200 }, hp = 1 }) ~= "Fade", "the warrior at a fifth of its health: its heal first")
if bad > 0 then error("failed: " .. bad) end
