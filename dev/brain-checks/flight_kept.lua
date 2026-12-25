-- The flight points a character knows, over a restart: memory is lost, the kept file is not (travel.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function copy(v) if type(v) ~= "table" then return v end local c = {} for k, x in pairs(v) do c[k] = copy(x) end return c end
local file, writes, errands, asks, travel, t
local BOARD = { here = 2, nodes = { { id = 2, name = "Stormwind", map = 0, x = 0, y = 0, z = 9, legs = 0 },
                                    { id = 6, name = "Ironforge", map = 0, x = 5000, y = 0, z = 9, legs = 1, cost = 110 } } }
local function start(old)            -- a fresh process, with a file or none; `old`: a memory carried over a reload
  inc, memory, errands, asks, writes, t = {}, old or {}, {}, 0, 0, 1000
  wb = setmetatable({ log = function() end, name = "Elnzin", cooldown = function() return 999 end,
    kept = function() return copy(file) or {} end, keep = function(k) file = copy(k) writes = writes + 1 end,
    path = function(a, b, c) return { points = { { a, b, c } } } end, ground_levels = function() return 5, 5 end,
    move_to = function() return true, 1 end, taxi_nodes = function() return {} end, taxi_board = function() return BOARD end,
    taxi_ask = function(g) asks = asks + 1 table.insert(errands, 1, { id = #errands + 1, kind = "taxi_ask", stage = "sent", guid = g, age = 0, code = 0 }) end },
    { __index = function() return function() end end })
  travel = include("travel")
end
local function o(x)
  t = t + 1
  return { map = 0, x = x, y = 0, z = 9, tick = t, level = 17, race = 1, money = 9000, objects = {}, items = {}, errands = errands, auras = {},
           units = x < 80 and { { guid = "f130000b3a000001", x = 0, y = 0, z = 9, distance = x, npc_flags = 0x2001 } } or {} }
end
local THERE = { map = 0, x = 5050, y = 100, z = 9 }
local function known() local n = 0 for _ in pairs(memory.travel and memory.travel.air and memory.travel.air.known or {}) do n = n + 1 end return n end

file = { travel = { walls = { ["0:1:2"] = 77 } }, quest = { falls = 3 } }
start() travel.beware(o(900))
expect(known() == 0 and writes == 0, "nothing known, nothing kept: nothing written", writes)
for _ = 1, 12 do travel.to(o(2), THERE, 5) if errands[1] then errands[1].stage = "done" end end
expect(asks >= 1 and known() == 2, "asked at Stormwind", asks .. " asked, " .. known())
expect(file.travel.air and file.travel.air.known[6] and file.travel.air.known[6].x == 5000 and file.travel.air.fares["2>6"] == 110, "and written down with the fare", writes)
expect(file.travel.walls["0:1:2"] == 77 and file.quest.falls == 3, "beside what the others keep")
expect(writes == asks, "once for each answer", writes)

start() travel.beware(o(900))
expect(known() == 2 and memory.travel.air.fares["2>6"] == 110, "after a restart: known from the first look round", known())
expect(travel.reaches(o(900), THERE) == true, "and Ironforge can be flown to")
expect(writes == 0, "nothing new: not written again", writes)

file = {}
start({ travel = { air = { known = { [6] = { map = 0, x = 5000, y = 0, z = 9, name = "Ironforge" } } } } }) travel.beware(o(900))
expect(file.travel and file.travel.air and file.travel.air.known[6] and writes == 1, "known since before this was kept: written once", writes)

file = { travel = { air = { known = { [6] = "Ironforge", [2] = { map = 0, x = 0 } }, fares = 5 } } }
start() travel.beware(o(900))
expect(known() == 0 and travel.reaches(o(900), THERE) == false, "a spoilt file: as if none", known())
if bad > 0 then error(bad .. " wrong") end
