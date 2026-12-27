-- The taunts a tank may have, by class. Warrior, paladin, druid, death knight:
-- the party's rules knew the warrior's alone, and a paladin tank pressed
-- nothing for a rogue with three on him (Paxdan, Stratholme, 2026-12-26
-- 06:02:10: "pressed in the fight's 2 s: nothing").
local camp = include("camp")
local M = {}

local ONE = { "Taunt", "Hand of Reckoning", "Growl", "Dark Command" }
M.names = {}
for _, name in ipairs(ONE) do M.names[name] = true end

-- Our taunt on one enemy: its name, spell and range (the spell's own), or nil.
function M.ours()
  for _, name in ipairs(ONE) do
    local id = camp.known(name)
    local f = id and wb.spell(id)
    if f then return name, id, (f.range or 0) > 0 and f.range or 30 end   -- 30: the range of all four in Spell.dbc
  end
end

-- Whether a taunt can go to it: refused where we do not see it (47), and the next is
-- pressed again two seconds later. (Vendan, Stratholme, 2026-12-27 08:27:23 to
-- 08:27:31, round a corner: four of five refused so, all at the nearest, none at
-- the two others on the rogue; the rogue dead.)
function M.seen(unit) return not (rawget(wb, "sight") and wb.sight(unit.guid) == false) end

-- What is on one of ours, all at once: the shout or roar with two of them
-- within its ten yards of us, or the paladin's, which takes up to three off a
-- friend. Its name when pressed.
function M.many(obs, friend, close, on)
  for _, name in ipairs({ "Challenging Shout", "Challenging Roar" }) do
    local id = camp.known(name)
    if close >= 2 and id and wb.cooldown(id) == 0 and camp.press(obs, name) then return name end
  end
  local id = camp.known("Righteous Defense")
  local f = id and wb.spell(id)
  local reach = f and math.max(f.range or 0, f.range_friend or 0) or 0
  if on >= 2 and id and friend.distance <= (reach > 0 and reach or 40) and wb.cooldown(id) == 0 and camp.press(obs, "Righteous Defense", friend.guid) then
    return "Righteous Defense"
  end
end

return M
