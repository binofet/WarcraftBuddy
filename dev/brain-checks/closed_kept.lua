-- Ground closed for players and the leave from our town outlive a restart (world/closed_kept.lua): memory is
-- emptied, ticks begin again, the clock goes on. A reload, which keeps memory, puts nothing back twice.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function copy(v) if type(v) ~= "table" then return v end local t = {} for k, x in pairs(v) do t[k] = copy(x) end return t end
local file, writes, said = { resident = { inn = { entry = 2352 } }, other = 7 }, 0, {}
wb = setmetatable({ name = "Tolsyn", log = function(t) said[#said + 1] = t end, kept = function() return copy(file) end,
                    keep = function(k) file, writes = copy(k), writes + 1 return true end },
                  { __index = function() return function() end end })
memory = {}
local quest, closed = include("quest"), include("closed_kept")
local BASE = 1766600000
local boot = 0                                    -- clock at tick 0
local function obs(t) return { tick = t, time = BASE + boot + t / 4, map = 0, x = 0, y = 0, z = 0, level = 39 } end
local function run(a, b) for t = a, b do closed.step(obs(t)) end end
local HOME, FAR = { x = -857, y = -571 }, { x = 2000, y = -3000 }

run(100000, 100100)
expect(writes == 0, "nothing closed: nothing written", writes)

-- Closed, and on leave to Aerie Peak, arrived.
quest.contest(obs(100100), HOME.x, HOME.y, 1500, 14400)
quest.contest(obs(100100), -6, -942, 1000, 14400)
memory.life = { leave = { from = "Innkeeper Anderson", map = 0, level = 39, till = 114500, there = true, theirs = 114500, tries = 1,
                          to = { name = "Innkeeper Thulfram", entry = 7744, faction = 694, map = 0, x = 400, y = -2100, z = 120, from = 38, to = 50, via = { x = 410, y = -2000, z = 118 } } },
                hubs = { ["Innkeeper Anderson"] = 114500 }, left_towns = { ["Innkeeper Anderson"] = 100100 } }
memory.resident.shut = { [math.floor(obs(100100).time / 600)] = 7, [math.floor(obs(100100).time / 600) - 30] = 9 }
run(100101, 100160)
expect(writes == 1 and file.resident.closed and #file.resident.closed.ground == 2, "written once", writes)
expect(file.other == 7 and file.resident.inn.entry == 2352, "what else is kept stays")
run(100161, 101200)
expect(writes == 1, "nothing new: not written again", writes)

-- A reload: memory stays.
inc.closed_kept = nil
closed = include("closed_kept")
memory.resident.closed = nil
run(101201, 101300)
expect(#memory.quest.contested == 2, "a reload puts nothing back twice", #memory.quest.contested)

-- A restart twenty minutes after the closing.
boot, memory = (100100 + 4800) / 4, {}
inc = {}
quest, closed = include("quest"), include("closed_kept")
run(1, 1)
expect(quest.contested(obs(2), HOME) and quest.contested(obs(2), { x = -6, y = -942 }) and not quest.contested(obs(2), FAR), "after a restart the ground is closed still")
local L = memory.life.leave
expect(L and L.from == "Innkeeper Anderson" and math.abs(L.till - 9600) <= 8, "the leave has its forty minutes left", L and L.till)
expect(L and L.there == true and L.to.name == "Innkeeper Thulfram" and L.to.x == 400 and L.theirs == L.till, "and where it went")
expect(L and type(L.to.via) == "table" and L.to.via.y == -2000, "with the point that town is entered by")
expect(math.abs((memory.life.hubs["Innkeeper Anderson"] or 0) - 9600) <= 8 and math.abs(memory.life.left_towns["Innkeeper Anderson"] + 4800) <= 8, "the town still tired, and left twenty minutes ago")
local minutes = 0
for _, n in pairs(memory.resident.shut) do minutes = minutes + n end
expect(minutes == 7, "the minutes closed of the last three hours, no older ones", minutes)
expect(said[#said]:find("still closed after the restart: 2 grounds, away from Innkeeper Anderson for another 40 minutes", 1, true), "and it says so", said[#said])
expect(quest.contested(obs(9500), HOME) and not quest.contested(obs(9700), HOME), "open again when the hour is up")

-- The hour over before the restart.
boot, memory = (100100 + 15000) / 4, {}
inc = {}
quest, closed = include("quest"), include("closed_kept")
run(1, 60)
expect(not quest.contested(obs(61), HOME) and memory.life.leave == nil, "over in the meantime: open")

-- Closings gone: the file is cleared.
memory.life, memory.resident.shut, memory.quest.contested = {}, nil, {}
run(61, 200)
expect(file.resident.closed == nil and file.resident.inn ~= nil, "nothing closed any more: cleared", file.resident.closed)

-- A file from somewhere else, badly shaped, and a build without the calls.
file.resident.closed = { ground = { 5, { map = 0 } }, leave = { from = 3, till = "x" }, hubs = 4, left = { a = "b" }, shut = 1 }
memory, inc = {}, {}
quest, closed = include("quest"), include("closed_kept")
run(1, 60)
expect(memory.life.leave == nil, "a bad file: nothing put back")
wb.keep, wb.kept = nil, nil
setmetatable(wb, nil)
memory = {}
expect(pcall(closed.step, obs(1)), "a build that keeps nothing: no error")
if bad > 0 then error(bad .. " wrong") end
