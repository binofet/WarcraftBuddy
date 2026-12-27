-- A creature turned on us that can neither come nor be come to is no fight
-- (dungeon/field.lua; Blackfathom, Guxdan's five, 2026-12-26 10:02 to 10:30).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
function include(n) return assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
wb = setmetatable({ log = function(t) said[#said + 1] = t end }, { __index = function() return function() return nil end end })
memory = {}
local field = include("field")
local function look(t, o)
  o = o or {}
  local obs = { tick = t, time = 1000 + t / 4, guid = "me", class = o.class or 1, health = o.mine or 1000, power = o.power or 0, in_combat = o.combat or false, party = { { guid = "bex", name = "bexhil", health = o.his or 877 } },
    units = { { guid = "f1300012c70000c3", entry = 4807, name = "Blackfathom Myrmidon", hostile = true, dead = false, health = o.its or 2529, max_health = 2529, level = 22,
                unit_flags = 0x80000, target = o.on or "bex", distance = 4, x = o.at or 4, y = 0, z = 0 } } }
  return #field.engaged(obs, field.ours(obs)), obs
end
local function stand(from, to, o) local n for t = from, to do n = look(t, o) end return n end
local function anew() memory, said = {}, {} end
anew()
expect(stand(1, 86) == 1, "twenty-one seconds, as the longest real one: a fight")
expect(stand(87, 110) == 0, "longer, nobody hurt, out of combat: none", look(111))
expect(#said == 1 and string.find(said[1], "no fight: Blackfathom Myrmidon", 1, true), "said once", table.concat(said, " | "))
expect(look(112, { his = 816 }) == 1, "one of ours struck: a fight again")
anew() stand(1, 260)
expect(look(261, { combat = true }) == 1, "we in combat: a fight again")
anew() stand(1, 260)
expect(look(261, { its = 2398 }) == 1, "it loses health: a fight again")
anew()
expect(stand(1, 400, { combat = true }) == 1, "in combat all along (a long fight): a fight")
anew() for t = 1, 400 do look(t, { its = 90000 - t }) end
expect(look(401, { its = 89000 }) == 1, "its health falling all along: a fight")
anew() for t = 1, 400 do look(t, { his = 90000 - t }) end
expect(look(401, { his = 80000 }) == 1, "ours hurt all along: a fight")
anew() stand(1, 260) stand(400, 420)
expect(look(421) == 1, "not asked for a while (another road taken): counted anew")
-- Bloodrage once a minute (Guxdan, all the 28 minutes), Life Tap: our own doing.
anew() wb.auras = function(g) return g == "me" and { { spell = 29131 } } or {} end
local n = 0 for t = 1, 1000 do local f = look(t, { mine = t % 240 < 40 and 960 or 1013 }) if f == 0 then n = n + 1 end end
expect(n > 900, "Bloodrage's cost every minute: no fight all the same", n)
anew() wb.auras = nil
n = 0 for t = 1, 1000 do local f = look(t, { class = 9, mine = t % 80 < 40 and 654 or 854, power = t % 80 < 40 and 900 or 700 }) if f == 0 then n = n + 1 end end
expect(n > 900, "Life Tap: no fight all the same", n)
-- A client that tells the blows.
anew() local blows = {} wb.blows = function() return blows end
stand(1, 110) expect(look(111, { mine = 900 }) == 0, "health lost with no blow told: no fight")
blows = { { by = "me", to = "me", kind = "spell" }, { by = "bex", to = "f1300012c70000c3", kind = "heal" } }
expect(look(112) == 0, "our own blow on ourselves, a heal: no fight")
blows = { { by = "f1300012c70000c3", to = "bex", kind = "melee", landed = false } }
expect(look(113) == 1, "it strikes one of ours, missed or not: a fight")
-- One that mends itself whole while it is on us: it evades.
local function mend(o) o = o or {} anew() blows = {} look(1, { its = 1000, combat = true }) blows = o.blows or {}
  look(8, { its = 1700, combat = true }) return look(16, { its = 2529, combat = true }) end
expect(mend() == 0 and string.find(said[1] or "", "is whole again with nobody healing it", 1, true), "whole again and nobody healed it: no fight", table.concat(said, " | "))
blows = { { by = "f1300012c70000c3", to = "bex", kind = "melee", landed = true } }
expect(look(17, { combat = true }) == 0, "it bites on: still none, we go on")
expect(look(18, { combat = true, at = 12 }) == 1, "it has come out of there: a fight")
mend() expect(look(17, { its = 2400, combat = true }) == 1, "a blow of ours lands: a fight")
expect(mend({ blows = { { by = "friend", to = "f1300012c70000c3", kind = "heal" } } }) == 1, "healed whole by another: a fight")
anew() blows = {} look(1, { its = 1000, combat = true }) look(8, { its = 1700, combat = true })
expect(look(9, { its = 1500, combat = true }) == 1, "up a little and down again: a fight")
memory.mended_itself = { on = { f1300012c70000c3 = 1 }, out = { f1300012c70000c3 = true }, map = nil, tick = 9 }
expect(pcall(look, 10) and look(11) == 1, "kept insides of another shape: no error, a fight")
wb.blows = nil
memory = { no_fight = "x" }
expect(pcall(look, 1) and pcall(look, 2), "kept thing of another shape: no error")
memory = { no_fight = { tick = 1, foes = { f1300012c70000c3 = 7 }, health = 3 } }
expect(pcall(look, 2), "its insides of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
