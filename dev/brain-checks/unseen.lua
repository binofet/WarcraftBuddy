-- A ghost put back on the spirit healer's own place is not shown the healer until it has moved (dungeon/unseen.lua): it goes some
-- steps off, sees it and is raised. Played with party.lua's own ghost rule, on a server that shows the healer only so.
-- (Seldan's, Zoldan's and Deldan's fives, Burning Steppes, 28 and 29 Dec 2026: ghosts there for fifteen hours and more.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local HX, HY = -7919, -1354
local function scene(o)
  for k in pairs(inc) do inc[k] = nil end
  local x, y, to, looked, raised, said = o.x or HX, o.y or HY, nil, nil, nil, {}
  looked = { x = x, y = y }
  local seen = o.seen or false
  wb = setmetatable({ name = o.who or "Degdan", log = function(s) said[#said + 1] = s end,
    spirit_healer = function() raised = true end, tell = none,
    move_to = function(a, b) if o.refuse and o.refuse(a, b) then return false, "no path: the destination is not on walkable ground" end to = { x = a, y = b } return true end,
    approach = function() to = { x = HX + 2, y = HY } return true end,
    walkable = function(a, b, c) if o.floor and not o.floor(a, b) then return nil end return a, b, c end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    spawns = function() return { { x = HX, y = HY, z = 134 } } end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke = "used"
  memory.died = { tick = 1, map = 0, at = { x = HX + 20, y = HY, z = 134 }, by = true, told = "x", aside = o.aside }
  local ticks = 0
  for tick = 2, o.ticks or 240 do
    memory.now = tick / 4
    local moving = to ~= nil
    if to then   -- a ghost's three yards in a tick
      local d = math.sqrt((to.x - x) ^ 2 + (to.y - y) ^ 2)
      if d <= 3 then x, y, to = to.x, to.y, nil else x, y = x + (to.x - x) * 3 / d, y + (to.y - y) * 3 / d end
    end
    if (x - looked.x) ^ 2 + (y - looked.y) ^ 2 >= 20 then seen, looked = true, { x = x, y = y } end
    local hd = math.sqrt((x - HX) ^ 2 + (y - HY) ^ 2)
    decide({ tick = tick, time = tick / 4, guid = "000000000000015B", map = 0, x = x, y = y, z = 134, facing = 0, health = 1, max_health = 729, power = 0, max_power = 100,
             power_type = 1, level = 27, class = 1, race = 1, money = 1000, free_slots = 20, items = {}, objects = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
             moving = moving and to ~= nil, move_remaining = 0, dead = false, ghost = true, corpse = { x = HX + 20, y = HY, z = 134, same_map = true, distance = 20, wait = 0 },
             units = seen and { { guid = "h", entry = 6491, name = "Spirit Healer", spirit_healer = true, x = HX, y = HY, z = 134, distance = hd, level = 60, health = 1, max_health = 1 } } or {},
             party = {} })
    ticks = tick
    if raised then break end
  end
  local n = 0
  for _, s in ipairs(said) do if string.find(s, "none in view", 1, true) then n = n + 1 end end
  return raised, n, ticks
end
local up, n, t = scene({})
expect(up, "put back on the healer's place: some steps, and raised", t)
expect(n == 1, "said once", n)
up, n = scene({ seen = true })
expect(up and n == 0, "the healer in view: raised as ever, no steps", tostring(up) .. " " .. n)
up, n = scene({ x = HX + 60 })
expect(up and n == 0, "coming from afar: walked there and raised, no steps", tostring(up) .. " " .. n)
up = scene({ floor = function(a) return a < HX - 5 end })
expect(up, "ground on one side only: that side")
up = scene({ floor = function() return false end, refuse = function(a) return a > HX - 5 end })
expect(up, "no ground known and ways refused: round until one is there")
up = scene({ aside = "x" })
expect(up, "a record of another shape is no error")
if bad > 0 then error("failed: " .. bad) end
