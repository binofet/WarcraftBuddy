-- The hearthstone out of a place that keeps killing us (life.lua escape): again after half an hour, as the game has it
-- (Spell.dbc, 8690), not after an hour; and never while the client says it is not ready.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local used, wait
local function try(since, left)
  inc, used, wait = {}, 0, left or 0
  memory = { life = {}, stats = { deaths = 0, idle = 0 }, quest = { wrong = {} } }
  wb = setmetatable({ name = "Tolzin", use_item = function() used = used + 1 end, cooldown = function() return wait end,
    mounted = function() return false end, home = function() return 0, 5000, 5000 end, spawns = function() return {} end },
    { __index = function() return function() end end })
  local life = include("life")
  memory.life.falls = { 99500, 99700, 99900 }
  memory.life.hearth_at = since and 100000 - since
  local o = { tick = 100000, map = 0, x = 0, y = 0, z = 0, level = 37, race = 1, health = 60, max_health = 100, moving = false, errands = {},
              party = {}, objects = {}, units = {}, quests = {}, items = { { entry = 6948, guid = "h", count = 1 } } }
  life.escape(o)
  return used
end
expect(try(nil) == 1, "three deaths in ten minutes: the stone", used)
expect(try(7300) == 1, "used half an hour ago: again", used)
expect(try(7100) == 0, "used less than half an hour ago: not", used)
expect(try(7300, 60) == 0, "the client says not ready: not", used)
if bad > 0 then error(bad .. " wrong") end
