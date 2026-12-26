-- One of us alone on a third map: asks to be placed, and again every five
-- minutes (Ragtok, 2026-12-26 09:13 to 11:23: home by the stone to the other
-- continent, the four in the Monastery, and not a word for two hours).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moved = {}, 0
local none = function() end
local fit = true
local function base()
  said, moved, fit = {}, 0, true
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degzan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, move_to = function() moved = moved + 1 return true end, approach = function() moved = moved + 1 return true end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  not_fit = function() return not fit end
  on_input("instance smlib")
  memory.woke, memory.on_map, memory.arrived = "used", 1, 0
end
-- From second `from` to `to`, we on `map`, the leader on `his`.
local function stand(from, to, map, his)
  for t = from, to do
    local o = { tick = 10000 + t * 4, time = 2500 + t, guid = "000000000000015C", map = map, x = -618, y = -4251, z = 38, facing = 0, health = 800, max_health = 800,
                power = 2000, max_power = 2000, power_type = 0, base_mana = 700, level = 35, class = 8, money = 236795, free_slots = 9, items = {}, units = {},
                party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    on_message("Degdan", string.format("st ready %d 200.0 -400.0 18.0 none 200.0 -400.0 18.0 none 0 0 0", his))
    decide(o)
  end
end
local function asked() local n = 0 for _, t in ipairs(said) do if string.find(t, "PLACE US degzan smlib: alone on map 1", 1, true) then n = n + 1 end end return n end
base() stand(1, 290, 1, 189)
expect(asked() == 0, "he inside, we on the other continent, not yet five minutes: nothing asked", asked())
stand(291, 320, 1, 189)
expect(asked() == 1, "after five: asked, once", asked() .. " | " .. table.concat(said, " | "))
stand(321, 640, 1, 0)
expect(asked() == 2, "he before the door by now: asked again after five more", asked())
expect(moved == 0, "and no walk begun", moved)
base() fit = false stand(1, 400, 1, 189)
expect(asked() == 0, "not fit to go in: not yet", asked())
fit = true stand(401, 404, 1, 189)
expect(asked() == 1, "fit: at once", asked())
base() stand(1, 200, 1, 189) stand(201, 210, 0, 189) stand(211, 420, 1, 189)
expect(asked() == 0, "placed in between: the time begins anew", asked())
base() memory.adrift = "x"
expect(pcall(stand, 1, 3, 1, 189), "memory.adrift of another shape: no error", "")
if bad > 0 then error(bad .. " wrong") end
