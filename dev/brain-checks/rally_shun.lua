-- Away from a town for the hour (rally.shun, set by resident.lua): a call is
-- answered only when the caller is nearer to us than that town's inn is.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc = { combat = { fight = function() end }, travel = { to = function() return "going" end } }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local told = {}
local none = function() end
memory = {}
wb = setmetatable({ name = "def", log = none, tell = function(peer, text) told[#told + 1] = text return true end,
                    kept = function() return {} end, kept_shared = function() return {} end, kept_list = function() return {} end },
                  { __index = function() return none end })
local rally = assert(loadfile(BRAINS .. "/world/rally.lua"))()
rally.defends = true
local function obs(tick) return { tick = tick, guid = "def", race = 1, level = 32, map = 0, x = 100, y = 0, z = 0, health = 1000, max_health = 1000,
                                  dead = false, ghost = false, in_combat = false, units = {}, party = {}, auras = {} } end
local function offers() local n = 0 for _, t in ipairs(told) do if string.find(t, "^rally coming ") then n = n + 1 end end return n end
local INN = { map = 0, x = 400, y = 0, z = 0 }                 -- 300 yd from us, at 100, 0
local n = 0
local function call(x, y)
  n = n + 1
  told, memory.rally = {}, nil
  rally.step(obs(1000 + n * 5000))
  rally.heard("caller", string.format("rally help caller:%d 0 %d %d 1 32 32", n, x, y))
  return offers()
end
expect(call(380, 0) == 1, "no town to stay away from: a call by it is offered on")
rally.shun = INN
expect(call(420, 0) == 0 and memory.rally.offer == nil, "the caller beyond that inn: no offer")
expect(call(400, 0) == 0, "the caller at that inn: no offer")
expect(call(100, 250) == 1, "the caller 250 yd off, the inn 300: offered")
expect(call(-250, 0) == 0, "the caller 350 yd off, the inn 300: no offer, whichever way it lies")
-- Offered, then asked to meet at a refuge: not when that is the inn we left.
call(100, 250)
rally.heard("caller", string.format("rally meet caller:%d 0 400 0", n))
expect(memory.rally.answer == nil and memory.rally.offer == nil, "asked to meet at the inn we left: not gone to")
call(100, 250)
rally.heard("caller", string.format("rally meet caller:%d 0 100 200", n))
expect(memory.rally.answer ~= nil and memory.rally.answer.y == 200, "a refuge nearer than that inn: gone to")
-- On the way: the caller runs for that inn, or the leave begins; beside the caller already, we stay.
local function chosen(x, y)
  call(x, y)
  rally.heard("caller", string.format("rally you caller:%d", n))
  told = {}
  return memory.rally.answer
end
local function done() for _, t in ipairs(told) do if string.find(t, "^rally done caller:%d+ left") then return true end end return false end
local function on(more) rally.step(obs(1000 + n * 5000 + more)) end
expect(chosen(100, 250) ~= nil, "a caller 250 yd off: answered")
on(4)
expect(memory.rally.answer ~= nil and not done(), "and ridden to")
rally.heard("caller", string.format("rally where caller:%d 0 390 0", n))
on(8)
expect(memory.rally.answer ~= nil, "it ran 290 yd off, the inn 300: still ridden to")
rally.heard("caller", string.format("rally where caller:%d 0 410 0", n))
on(12)
expect(memory.rally.answer == nil and done(), "it ran to that inn: left, and told so", table.concat(told, " | "))
rally.shun = nil
chosen(420, 0)
rally.shun = INN
on(4)
expect(memory.rally.answer == nil and done(), "the leave begins on the way to a caller by that inn: left", table.concat(told, " | "))
rally.shun = nil
chosen(110, 0)
memory.rally.answer.arrived = 1000 + n * 5000
rally.shun = { map = 0, x = 105, y = 0 }
on(4)
expect(memory.rally.answer ~= nil and not done(), "beside the caller when the leave begins: we stay with it", table.concat(told, " | "))
-- Out of the closed 1,500 yd: no call from within them, however near to us.
rally.shun = { map = 0, x = 1700, y = 0 }
expect(call(300, 0) == 0, "1,600 yd from that inn, a caller 200 yd off but 1,400 from it: no offer")
expect(call(100, 200) == 1, "a caller outside the 1,500 yd: offered")
rally.shun = { map = 0, x = 1500, y = 0 }
expect(call(300, 0) == 1, "still within the 1,500 yd ourselves: a caller nearer than the inn is offered to")
rally.shun = { map = 1, x = 100, y = 0 }
expect(call(420, 0) == 1, "that town on another map: offered as before")
if bad > 0 then error(bad .. " wrong") end
