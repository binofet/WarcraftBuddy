-- Two enemies who each have the other for a target and neither harms the other
-- do not stand there for ever (world/pvp.lua); and only our own side is walked
-- to off the board of those alone (world/band.lua).
local inc = {}
local fought = 0
function include(n)
  if n == "class" then return { avoided = function() return false end, fight = function() fought = fought + 1 return true end } end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Dungor", log = function() end }, { __index = function() return function() end end })
local pvp = include("pvp")
local at, foe
local function obs(t, over)
  local o = { tick = t, guid = "me", time = t / 4, map = 1, x = 0, y = 0, z = 0, level = 29, race = 6, health = 1000, max_health = 1000, in_combat = false, moving = false, party = {},
              units = { { guid = "L", is_player = true, hostile = true, dead = false, level = 29, health = foe or 900, max_health = 900, distance = at or 22, x = 22, y = 0,
                          targeting_me = true } } }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
local function run(from, to, over) local n = 0 for t = from, to do if pvp.step(obs(t, over), nil) then n = n + 1 end end return n end
local n = run(1, 1000)
expect(n >= 150 and n <= 340, "nobody hurt, it targets us: forty seconds at it, then two minutes left alone", n)
n = run(1001, 14400)
expect(n < 1600, "and for longer each time: an hour is not spent standing", n)
-- Struck: it counts at once.
memory = {}
run(1, 200)
expect(pvp.step(obs(201), nil) == false, "left alone")
expect(pvp.step(obs(202, { in_combat = true, health = 950 }), nil) == true, "it strikes: fought")
memory = {}
run(1, 200)
expect(pvp.step(obs(202, { health = 950 }), nil) == true, "hurt, the combat flag not yet told: fought")
memory = {}
run(1, 200, { health = 600 })
pvp.step(obs(201, { health = 1000 }), nil)
expect(pvp.step(obs(202, { health = 900 }), nil) == true, "healed meanwhile, then hurt: fought")
-- In combat all along: never given up on while it has us for its target, as before.
memory = {}
n = run(1, 600, { in_combat = true })
expect(n >= 595, "in combat with it: fought on", n)
-- We hurt it: no stand-off.
memory = {}
n = 0
for t = 1, 600 do foe = 900 - math.floor(t / 100) * 50 if pvp.step(obs(t), nil) then n = n + 1 end end
expect(n == 600, "its health goes down: fought on", n)
foe = nil
-- The board of those alone.
local board = { dorgor = { map = 1, x = 0, y = 0, z = 0, level = 29, time = 5000, side = "horde" } }
local went
wb.name = "Lontok"
wb.post = function(b, e) board.lontok = client.board(b, e) end
wb.posters = function() local out = {} for k in pairs(board) do out[#out + 1] = k end table.sort(out) return out end
wb.posted = function(_, k) return board[k] or {} end
local band = include("band")
local function meet(t, race, name)
  memory = { life = { sight_at = t } }
  went = nil
  band.meet({ tick = t, time = 5000, guid = "x", race = race, map = 1, x = 200, y = 0, z = 0, level = 29, party = {}, units = {} }, function(_, p) went = p return "going" end)
  return went ~= nil
end
expect(meet(8, 3) == false, "a dwarf: not to one of the Horde")
expect(board.lontok and board.lontok.side == "alliance", "and says its own side")
expect(meet(16, 2) == true, "an orc: to it")
board.dorgor.side = nil
expect(meet(24, 2) == false and meet(32, 3) == false, "one that does not say its side: nobody")
-- Ground where no player can be attacked (Moonglade): learned from the server's "bad target", and then none is begun.
local facts = { [5176] = { targets = { 6, 0, 0 } }, [774] = { targets = { 21, 0, 0 } } }
local spell = wb.spell
wb.spell = function(id) return facts[id] end
local function refusal(id, sp, reason) return { presses = { { id = id, spell = sp, stage = "failed", reason = reason } } } end
at, foe, memory = 20, 900, {}
expect(pvp.step(obs(1, refusal(7, 5176, 12)), nil) == true, "an old refusal, from before this one: begun")
expect(pvp.step(obs(2, refusal(8, 774, 12)), nil) == true, "a heal without its target: says nothing of the ground")
expect(pvp.step(obs(3, refusal(9, 5176, 97)), nil) == true, "refused for another reason: nor that")
expect(pvp.step(obs(4, refusal(10, 5176, 12)), nil) == false and pvp.protected(obs(4)), "bad target for a spell of harm: let be")
expect(pvp.step(obs(5), nil) == false and pvp.step(obs(400, { x = 60 }), nil) == false, "and every other player about, for as long as we are by it")
expect(pvp.step(obs(401, { x = 140 }), nil) == true, "out of sight of the place: as ever")
memory = {} pvp.step(obs(1), nil) pvp.step(obs(2, refusal(11, 5176, 12)), nil) pvp.step(obs(3), nil)
local hit = obs(4, { in_combat = true, health = 900 })
hit.units[1].unit_flags, hit.units[1].target = 0x80000, "me"          -- as the client shows one who strikes us
expect(pvp.step(hit, nil) == true and not pvp.protected(obs(4)), "one strikes us there: fought")
memory = { pvp = { avoid = {}, ground = { map = 1 } } }
expect(pcall(pvp.step, obs(5), nil), "a memory of another shape: no error")
wb.spell = spell
-- By a guard of both sides nobody begins it (Gadgetzan's inn, 26 Dec).
local function by(t, faction, over)
  local o = obs(t, over)
  if faction then o.units[2] = { guid = "G", entry = 9460, level = 57, faction = faction, hostile = false, dead = false, health = 9, max_health = 9, distance = 30, x = o.x, y = 30, z = 0 } end
  return o
end
at, foe, memory = 20, 900, {}
expect(pvp.step(by(1, 475), nil) == false, "a bruiser of Gadgetzan in sight: not begun")
expect(pvp.step(by(2), nil) == false, "hidden by the crowd a moment later: still not")
local hit = by(3, 475, { in_combat = true, health = 900 })
hit.units[1].unit_flags, hit.units[1].target = 0x80000, "me"
expect(pvp.step(hit, nil) == true, "struck there: we defend ourselves")
memory = {}
expect(pvp.step(by(1, 85), nil) == true, "a guard of one side: as ever")
memory = {} pvp.step(by(1, 475), nil)
expect(pvp.step(by(2, nil, { x = 150 }), nil) == true, "out of its sight: as ever")
memory = { pvp = { avoid = {}, guard = 5 } }
expect(pcall(pvp.step, by(1), nil), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
