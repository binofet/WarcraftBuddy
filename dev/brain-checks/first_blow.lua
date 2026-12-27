-- Who begins a fight between players (world/pvp.lua): the log says it, and one of a company on its
-- way to a dungeon never does.
local company, said, fights = false, {}, 0
local inc = { class = { avoided = function() return false end, fight = function() fights = fights + 1 return true end },
              company = { on = function() return company end } }
function include(n)
  if not inc[n] then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
wb = { log = function(t) said[#said + 1] = t end, stop_attack = function() end, move_to = function() return true end }
local pvp = assert(loadfile(BRAINS .. "/world/pvp.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local tick = 0
local FIGHTS = 0x80000
local function meet(on_us, level, health, wolf)       -- on us: selected, and both in combat
  tick = tick + 1
  return pvp.step({ tick = tick, x = 0, y = 0, z = 0, guid = "me", time = 100 + tick / 4, level = 20, health = health or 500, max_health = 500, in_combat = on_us, party = {},
    units = { wolf or { guid = "x", is_player = false, dead = true, health = 0, distance = 50 }, { guid = "p" .. (level or 20), is_player = true, hostile = true, dead = false, level = level or 20, health = 500, max_health = 500,
                distance = 20, x = 20, y = 0, targeting_me = on_us, target = on_us and "me" or "0", unit_flags = on_us and FIGHTS or 0 } } })
end
expect(meet(false) and fights == 1 and #said == 1 and said[1]:find("we begin", 1, true), "alone, of our own level: fought, and said that we begin", said[1])
meet(false)
expect(#said == 1, "said once", #said)
meet(true, 21)
expect(#said == 1 or not said[2]:find("it is on us", 1, true), "only selected, both in combat, nobody wounded: not said to be on us", said[2])
meet(true, 23, 450)
expect(said[#said]:find("it is on us", 1, true), "one that has struck us: said so", said[#said])
company, fights = true, 0
expect(meet(false, 19) == false and fights == 0, "in a company: not begun", fights)
expect(meet(true, 19) == false and fights == 0, "in a company, only selected: not fought", fights)
expect(meet(true, 19, 450) and fights == 1, "in a company, struck: fought", fights)
-- Fighting a creature, with a player who has us selected: struck only when health goes that no creature took.
local function wolf(target) return { guid = "w", is_player = false, hostile = true, dead = false, level = 20, health = 90, distance = 5, target = target, unit_flags = FIGHTS } end
fights = 0
meet(true, 18, 500, wolf("me"))
expect(meet(true, 18, 450, wolf("me")) == false and fights == 0, "in a company, the wolf's bite with a player looking on: no blow of theirs", fights)
meet(true, 18, 450, wolf("zz"))                       -- the wolf turned away: its last bite may still have come with this look
expect(meet(true, 18, 400, wolf("zz")) and fights == 1, "hurt with the wolf on another: the player's blow", fights)
company = false
meet(true, 22, 400, wolf("me"))
expect(said[#said]:find("level 22", 1, true) and said[#said]:find("we begin", 1, true), "alone, only selected while the wolf bites: the log says we begin", said[#said])
-- Not begun: one we would run from (life.lua, flee).
memory, fights, company = {}, 0, false
local function sees(level, more)
  tick = tick + 1
  local o = { tick = tick, guid = "me", time = 100 + tick / 4, x = 0, y = 0, z = 0, level = 25, health = 500, max_health = 500, power_type = 0, power = 900, max_power = 1000,
              in_combat = false, party = {}, units = { { guid = "f", is_player = true, hostile = false, dead = false, level = 40, health = 900, max_health = 900, distance = 10, x = 10, y = 0 },
              { guid = "q" .. level, is_player = true, hostile = true, dead = false, level = level, health = 500, max_health = 500, distance = 30, x = 30, y = 0, target = "0", unit_flags = 0 } } }
  for k, v in pairs(more or {}) do o[k] = v end
  return pvp.step(o)
end
expect(sees(34) == false and fights == 0, "nine levels over us, a strong friend beside us: not begun", fights)
expect(sees(29) == false and sees(28) == true and fights == 1, "four over: not begun; three: begun", fights)
expect(sees(26, { power = 220 }) == false and sees(27, { health = 200 }) == false, "low on mana or health: not begun")
sees(28)
expect(sees(28, { power = 220 }) == true, "one already taken on is not let go for that")
if bad > 0 then error(bad .. " wrong") end
