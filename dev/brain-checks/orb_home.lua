-- A blood elf's way to its riding trainer from the other lands (world/mount.lua):
-- the orb above the Undercity, and from Kalimdor the zeppelin first.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, W, M
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function world(over)
  inc, memory, said = {}, { life = {}, quest = {}, stats = { stuck = 0 } }, {}
  W = { t = 1000, map = 0, x = 2254, y = 318, uses = 0, orb = true, works = true, goals = {} }
  for k, v in pairs(over or {}) do W[k] = v end
  wb = setmetatable({ log = function(t) said[#said + 1] = t end, skills = function() return {} end, spellbook = function() return {} end, spell_count = function() return 0 end,
    use_object = function(g) W.uses = W.uses + 1 if g == "ORB" and W.works then W.at = W.t + 8 end return true, 1 end, transports = function() return {} end },
    { __index = function() return function() end end })
  include("travel") include("trades").free = function() return true end
  local ride = include("ride")
  ride.side, ride.allow = "horde", true
  M = include("mount")
end
local function obs()
  return { tick = W.t, map = W.map, x = W.x, y = W.y, z = 70, level = 24, race = 10, class = 4, money = 90000, guid = "0x03", free_slots = 5, health = 100, max_health = 100, in_combat = false, moving = false,
           items = {}, party = {}, auras = {}, units = {}, errands = {}, objects = W.orb and W.map == 0 and { { entry = 184503, guid = "ORB", distance = 3 } } or {} }
end
local function go(_, p, within)
  W.goals[#W.goals + 1] = { map = W.map, x = p.x }
  if W.stuck then return "stuck" end
  local dx, dy = p.x - W.x, p.y - W.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d <= within then return "there" end
  W.x, W.y = W.x + dx / d * math.min(d, 5), W.y + dy / d * math.min(d, 5)
  return "going"
end
local function run(n)
  for _ = 1, n do
    W.t = W.t + 1
    if W.at and W.t >= W.at then W.at, W.map, W.x, W.y = nil, 530, 10021, -7014 end
    M.step(obs(), go)
  end
end

world()
run(200)
expect(W.uses == 1 and W.map == 530, "from Brill: to the orb, used once, in Silvermoon", W.uses .. " " .. W.map .. " " .. tostring(said[#said]))
expect(W.goals[#W.goals].x == 9269 and memory.mount.trip, "and on to the stable", W.goals[#W.goals].x)
expect(M.put_by(obs()) == 50000, "the money for it put by", M.put_by(obs()))

world({ map = 1, x = 1400, y = -4500 })
run(10)
expect(memory.life.ride and memory.life.ride.to.map == 0 and has("by the Undercity-Orgrimmar zeppelin"), "from Orgrimmar: the zeppelin first", said[#said])
memory.life.ride, W.map, W.x, W.y = nil, 0, 2064, 289
run(200)
expect(W.map == 530 and W.uses == 1, "then the orb", W.map)

world({ works = false })
run(400)
expect(W.uses == 1 and has("trip given up: the orb did nothing"), "an orb that does nothing: used once, the trip given up", W.uses .. " " .. tostring(said[#said]))
world({ orb = false })
run(400)
expect(has("trip given up: no orb here"), "no orb there: given up", said[#said])
world({ stuck = true })
run(1200)
expect(has("trip given up: no way to the orb"), "no way to it: given up", said[#said])
if bad > 0 then error(bad .. " wrong") end
