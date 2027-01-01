-- One who has moved house takes traders, new quests and hunting grounds of the ground it left only when there is
-- no other (world/resident.lua sets errands.last and quest.last). Nobody else chooses otherwise than before.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, spots = {}, {}
memory = { life = {}, stats = {} }
wb = setmetatable({ name = "Rakhil", log = function(t) said[#said + 1] = t end, spawns = function(entry) return spots[entry] or {} end },
                  { __index = function() return function() end end })
assert(loadfile(BRAINS .. "/world/resident.lua"))()
local errands, quest = include("errands"), include("quest")
local function obs(t, x, y)
  return { tick = t, time = t / 4, map = 0, x = x, y = y, z = 0, level = 38, class = 1, race = 2, money = 10000, health = 100, max_health = 100, power = 100, max_power = 100,
           units = {}, objects = {}, quests = {}, party = {}, items = {}, presses = {}, auras = {}, errands = {}, free_slots = 10 }
end
local ADEGWA = { entry = 9501, map = 0, x = -912, y = -3525, z = 73, name = "Innkeeper Adegwa", moved = 1000 }
local HELBREK = { entry = 7744, map = 0, x = -3828, y = -832, z = 10, name = "Innkeeper Helbrek", moved = 1000 }
local SHAY = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay", moved = 1000 }
local function home(inn) memory.resident = { inn = inn } end

-- Which ground.
local function is(inn, x, y, map) home(inn) return errands.last(obs(1, 0, 0), { map = map or 0, x = x, y = y }) and true or false end
expect(is(ADEGWA, -857, -571) and is(ADEGWA, -6, -942), "moved to Hammerfall: both inns of Hillsbrad last")
expect(is(ADEGWA, -1300, -2600), "and the ground by Refuge Pointe")
expect(not is(ADEGWA, -912, -3300), "not its own side of Arathi")
expect(is(HELBREK, -857, -571) and not is(HELBREK, -1300, -2600), "moved elsewhere: Hillsbrad only")
expect(not is(ADEGWA, -857, -571, 1), "another map: no")
expect(not is(SHAY, -6, -942) and not is(SHAY, -857, -571), "moved back to Tarren Mill: home again")
local first = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay" }
expect(not is(first, -857, -571), "never moved: no")
expect(not is(nil, -857, -571), "no town yet: no")

-- Traders. One in Hillsbrad 100 yd off, one outside it 500 yd off.
local function trader(name, x, y) return { name = name, map = 0, x = x, y = y, z = 0, sells = true, grocer = true, mends = true, stock = {} } end
local AT = { 1300, -1500 }                                -- 1,420 yd from Tarren Mill
local function choose(inn, wanted, far)
  home(inn)
  memory.errands = nil
  errands.needs(obs(5000, AT[1], AT[2]), {})               -- its store made
  memory.errands.npcs = { [1] = trader("old", AT[1] - 100, AT[2]), [2] = far and trader("new", AT[1] + 500, AT[2]) or nil }
  local best = errands.choose(obs(5000, AT[1], AT[2]), wanted)
  return best and best.name
end
expect(choose(first, { sell = true }, true) == "old", "never moved: the nearest, as before", choose(first, { sell = true }, true))
expect(choose(HELBREK, { sell = true }, true) == "new", "moved: the one farther off goes before the old town's", choose(HELBREK, { sell = true }, true))
expect(choose(HELBREK, { sell = true }) == "old", "alone in reach: still taken", choose(HELBREK, { sell = true }))
expect(choose(HELBREK, { repair = "urgent" }, true) == "old", "an urgent repair: the nearest", choose(HELBREK, { repair = "urgent" }, true))
local keep = errands.last
errands.last = nil
expect(choose(HELBREK, { sell = true }, true) == "old", "a policy without the rule: as before", choose(HELBREK, { sell = true }, true))
errands.last = keep

-- New quests: the giver nearer by in the old ground, another farther off outside it.
local function giver(inn, other, out)
  home(inn)
  memory.quest = nil
  quest.contest(obs(6000, AT[1], AT[2]), 0, 0, 0, 0)     -- its store made
  local q = memory.quest
  q.givers = { [1] = { name = "old", mark = "offer", map = 0, x = AT[1] - 100, y = AT[2], z = 0 },
               [2] = other and { name = "new", mark = "offer", map = 0, x = AT[1] + 400, y = AT[2], z = 0 } or nil }
  if out then q.offer_out = { entry = out, tick = 5999, asked = 5999 } end
  local went
  quest.offered(obs(6000, AT[1], AT[2]), function(_, p) went = p.name return "going" end)
  return went
end
expect(giver(first, true) == "old", "never moved: the nearest giver", giver(first, true))
expect(giver(HELBREK, true) == "new", "moved: the giver outside first", giver(HELBREK, true))
expect(giver(HELBREK) == "old", "no other: the old town's giver", giver(HELBREK))
expect(giver(HELBREK, true, 1) == "old", "already on the way to one: seen through", giver(HELBREK, true, 1))

-- Hunting grounds.
local function hunt(inn, other, x, y)            -- other: how much farther off the ground outside lies
  home(inn)
  memory.quest = nil
  x, y = x or AT[1], y or AT[2]
  quest.contest(obs(7000, x, y), 0, 0, 0, 0)
  memory.quest.spots = { [77] = { level = 38, wild = true } }
  spots[77] = { { x = x - 100, y = y, z = 0 }, other and { x = x + 100 + other, y = y, z = 0 } or nil }
  local to
  quest.graze(obs(7000, x, y), function(_, p) to = p.x - x return "going" end)
  return to
end
expect(hunt(first, 800) == -100, "never moved: the nearest ground", hunt(first, 800))
expect(hunt(HELBREK, 800) == 900, "moved: the ground outside first", hunt(HELBREK, 800))
expect(hunt(HELBREK, 2100) == -100, "the other more than 2,000 yd further: the near one", hunt(HELBREK, 2100))
expect(hunt(HELBREK) == -100, "no other: the old ground", hunt(HELBREK))
expect(hunt(ADEGWA, nil, -1240, -2514) == -100, "only ground by Refuge Pointe left: still chosen", hunt(ADEGWA, nil, -1240, -2514))
expect(hunt(ADEGWA, 900, -1240, -2514) == 1000, "ground away from Refuge Pointe first", hunt(ADEGWA, 900, -1240, -2514))
if bad > 0 then error(bad .. " wrong") end
