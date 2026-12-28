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

-- Whether that enemy is ours by the server's own threat list, whomever it looks at: for
-- the length of a cast it turns to whom the spell is for, and stays ours. (Varian, 111
-- recordings of our warriors, 25 to 27 Dec 2026: 615 Taunts went at one already ours, and
-- in 613 the list named the tank; in none of the 4,378 that turned one.) No list: false.
function M.holds(obs, guid)
  local t = wb.threat and wb.threat(guid)
  return type(t) == "table" and type(t.holder) == "string" and obs.guid ~= nil and string.lower(t.holder) == string.lower(obs.guid)
end

-- Which of two that are on others the tank takes first: a boss of this dungeon before any
-- other, then the nearer. (Nordan's five, Upper Spire, 2026-12-28, from Normir's recording:
-- 11.3 s after the pull General Drakkisath turned to Nortok and an Elite Guard did too. The
-- one Growl went to the nearer, the Guard. Drakkisath was on the healer a second later and
-- set the healer on fire at 15.9; the healer and then the tank died, and it was a wipe.)
function M.first(stops, a, b)
  if not b then return true end
  local function boss(u)
    for _, s in ipairs(type(stops) == "table" and stops or {}) do if u.entry and s.boss == u.entry then return true end end
    return false
  end
  local x, y = boss(a), boss(b)
  if x ~= y then return x end
  return a.distance < b.distance
end

-- One that has healed itself whole with nobody healing it (field.lua, mended_itself) and
-- to which no whole way leads us is not taunted: it cannot come to us either, evades and is
-- whole again, and he of us who stood on its ground and fought it begins anew. (Kuldan's
-- five, the Deadmines, from the recording of 2026-12-27, 12:48 to 12:58: a Defias Pirate
-- below the deck, Kuldan on it. 43 Taunts, 42 times whole, each within 20 s after a
-- Taunt, 31 within 7.2; Voxsyn, who stood by it and struck it, died. It fell when it
-- had come to where Kuldan could step to it.) A way there: taunted as any other.
function M.vain(obs, guid)
  local n = memory.mended_itself
  if guid == nil or type(n) ~= "table" or type(n.whole) ~= "table" or not n.whole[guid] or n.map ~= obs.map then return false end
  local u
  for _, v in ipairs(obs.units or {}) do if v.guid == guid then u = v end end
  if not u or type(u.x) ~= "number" or not rawget(wb, "path") then return false end
  local way = wb.path(u.x, u.y, u.z)
  if type(way) == "table" and not way.partial then return false end
  if n.whole[guid] ~= "said" then
    n.whole[guid] = "said"
    wb.log(string.format("DG %.1f no Taunt on %s, %.0f yards off: it has healed itself whole, and no whole way leads us to it",
                         obs.time or 0, u.name or tostring(u.entry), u.distance or 0))
  end
  return true
end

return M
