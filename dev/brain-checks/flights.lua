-- Flight paths (flights.lua): a flight master of ours passed is asked once; a
-- flight only with a known node near a far goal, paid for, and nothing done in
-- the air; a refusal is not tried again from the spot for an hour.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, did, errands, board, go_stage, friendly = {}, {}, {}, nil, "done", true
local NODES = { { id = 1, name = "Here", map = 1, x = 0, y = 0, legs = 0, cost = 0 },
                { id = 2, name = "Far Post", map = 1, x = 9000, y = 0, legs = 2, cost = 300 },
                { id = 3, name = "Cut Off", map = 1, x = 0, y = 9000 } }
wb = setmetatable({
  log = function(t) said[#said + 1] = t end,
  approach = function(g) did[#did + 1] = "approach " .. g end,
  stop = function() did[#did + 1] = "stop" end,
  friendly = function() return friendly end,
  taxi_ask = function(g) did[#did + 1] = "ask " .. g errands = { { id = 1, kind = "taxi_ask", guid = g, stage = "done", arg = 1, count = 3, code = 0, age = 0 } } board = { here = 1, nodes = NODES } return true end,
  taxi_board = function() return board end,
  taxi = function(g, n) did[#did + 1] = "fly " .. n errands = { { id = 2, kind = "taxi_go", guid = g, stage = go_stage, arg = n, count = 0, code = go_stage == "failed" and 3 or 0, age = 0 } } return true end,
}, { __index = function() return nil end })
local flights = include("flights")
local function master(d, more)
  local u = { guid = "m1", entry = 700, name = "Devrak", is_player = false, dead = false, hostile = false, npc_flags = 0x2000 + 1, faction = 29, distance = d }
  for k, v in pairs(more or {}) do u[k] = v end
  return u
end
local function obs(tick, units, more)
  local o = { tick = tick, map = 1, x = 0, y = 0, level = 35, money = 5000, dead = false, ghost = false, in_combat = false, moving = false, units = units or {}, errands = errands }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function fresh() memory, said, did, errands, board, go_stage, friendly = {}, {}, {}, {}, nil, "done", true end
local function count(what) local n = 0 for _, d in ipairs(did) do if d:find(what, 1, true) then n = n + 1 end end return n end

-- Asked in passing, once.
fresh()
expect(flights.learn(obs(100, { master(30) })) == true and did[1] == "approach m1", "a flight master 30 yd off, not asked: walked up to", did[1])
expect(flights.learn(obs(104, { master(3) })) == true and count("ask") == 1, "beside him: asked", table.concat(did, ","))
expect(flights.learn(obs(108, { master(3) })) == false and (said[1] or ""):find("asked Devrak: Here, 3 nodes known", 1, true), "the answer read: his node and how many we know", said[1])
for t = 112, 400, 4 do flights.learn(obs(t, { master(3) })) end
expect(count("ask") == 1, "asked once, not again while we stand by him", count("ask"))
fresh()
expect(flights.learn(obs(100, { master(80) })) == false and #did == 0, "80 yd off: not gone to", did[1])
expect(flights.learn(obs(100, { master(30) }, { in_combat = true })) == false and #did == 0, "never in a fight", did[1])
expect(flights.learn(obs(100, { master(30) }, { ghost = true })) == false and #did == 0, "never as a ghost", did[1])
expect(flights.learn(obs(100, { master(30, { hostile = true }) })) == false and #did == 0, "not a hostile one", did[1])
friendly = false
expect(flights.learn(obs(100, { master(30) })) == false and #did == 0, "not the other side's", did[1])
expect(flights.learn(obs(100, { master(30, { npc_flags = 0x80 }) })) == false, "a vendor is no flight master")
-- A client without the calls: nothing, no error.
fresh()
local keep = wb.taxi_ask
rawset(wb, "taxi_ask", nil)
expect(flights.learn(obs(100, { master(30) })) == false and flights.to(obs(100, { master(3) }), { map = 1, x = 9100, y = 0 }) == nil and #did == 0, "an older client: nothing asked", did[1])
rawset(wb, "taxi_ask", keep)
-- No way to him in a minute: left for an hour.
fresh()
for t = 100, 400, 4 do flights.learn(obs(t, { master(30) })) end
expect(count("ask") == 0 and (said[1] or ""):find("not for an hour", 1, true), "not reached in a minute: said, and left", said[1])
local n = #did
for t = 404, 2000, 4 do flights.learn(obs(t, { master(30) })) end
expect(#did == n, "and not walked to again within the hour", #did - n)
expect(flights.learn(obs(100 + 14400 + 400, { master(30) })) == true, "after the hour: tried again")

-- A flight.
fresh()
local goal = { map = 1, x = 9100, y = 0, name = "Far Town" }
expect(flights.to(obs(100, {}), goal) == nil, "no flight master in sight: the caller walks")
expect(flights.to(obs(100, { master(3) }), { map = 1, x = 2000, y = 0 }) == nil and #did == 0, "a goal 2,000 yd off: walked", did[1])
expect(flights.to(obs(100, { master(3) }), { map = 0, x = 9100, y = 0 }) == nil and #did == 0, "a goal on another map: no flight", did[1])
expect(flights.to(obs(100, { master(3) }), goal) == "going" and count("ask") == 1 and count("fly") == 0, "a far goal: he is asked first", table.concat(did, ","))
expect(flights.to(obs(104, { master(3) }), goal) == "going" and did[#did] == "fly 2", "the node nearest the goal is taken", did[#did])
expect(flights.to(obs(108, { master(3) }), goal) == "flying" and (said[1] or ""):find("flying to Far Post, 2 legs, 300 copper, for Far Town", 1, true), "in the air: said with legs and cost", said[1])
expect(flights.flying(obs(200, {}, { x = 3000, y = 0 })) == true and flights.learn(obs(200, { master(30, { guid = "m2", entry = 701 }) }, { x = 3000 })) == false,
       "in the air nothing else is begun")
expect(flights.reaches(goal) and not flights.reaches({ map = 1, x = 5000, y = 5000 }), "the board is remembered: what it reaches")
for t = 204, 520, 4 do flights.flying(obs(t, {}, { x = 9000, y = 0 })) end
expect(flights.flying(obs(524, {}, { x = 9000, y = 0 })) == false and (said[2] or ""):find("set down 0 yd from Far Post", 1, true), "ten seconds still at the node: landed", said[2])
expect(memory.flights.air == nil and memory.flights.trip == nil, "and the trip is over")
-- No node near the goal; a node with no way to it; too poor; refused.
fresh()
expect((flights.to(obs(100, { master(3) }), { map = 1, x = 5000, y = 5000 }) == "going") and flights.to(obs(104, { master(3) }), { map = 1, x = 5000, y = 5000 }) == nil and
       count("fly") == 0 and (said[1] or ""):find("no node we know within 1500 yd", 1, true), "no known node near the goal: no flight, said", said[1])
n = #did
for t = 108, 2000, 4 do flights.to(obs(t, { master(3) }), { map = 1, x = 5000, y = 5000 }) end
expect(#did == n, "and he is not asked again from here within the hour", #did - n)
fresh()
flights.to(obs(100, { master(3) }), { map = 1, x = 0, y = 9100 })
expect(flights.to(obs(104, { master(3) }), { map = 1, x = 0, y = 9100 }) == nil and count("fly") == 0, "a known node no way leads to: no flight", table.concat(did, ","))
fresh()
flights.to(obs(100, { master(3) }, { money = 100 }), goal)
expect(flights.to(obs(104, { master(3) }, { money = 100 }), goal) == nil and count("fly") == 0 and (said[1] or ""):find("300 copper to Far Post and we have 100", 1, true), "300 copper and a purse of 100: no flight", said[1])
fresh()
go_stage = "failed"
flights.to(obs(100, { master(3) }), goal)
flights.to(obs(104, { master(3) }), goal)
expect(flights.to(obs(108, { master(3) }), goal) == nil and memory.flights.air == nil and (said[1] or ""):find("refused, code 3", 1, true), "the server refuses: not in the air, its code said", said[1])
-- Never taken off though the errand said done: twenty seconds still, then the policy goes on.
fresh()
flights.to(obs(100, { master(3) }), goal)
flights.to(obs(104, { master(3) }), goal)
flights.to(obs(108, { master(3) }), goal)
local up = true
for t = 112, 300, 4 do up = flights.flying(obs(t, {})) end
expect(up == false, "done but never moved: free again within a minute")
-- A memory of another shape after a reload: started afresh.
fresh()
memory.flights = 7
expect(flights.learn(obs(100, { master(30) })) == true, "memory.flights of another shape: started afresh")
memory.flights = { asked = "x", air = nil }
expect(flights.flying(obs(100, {})) == false and flights.learn(obs(104, { master(30) })) == true, "asked of another shape: started afresh")
if bad > 0 then error(bad .. " wrong") end
