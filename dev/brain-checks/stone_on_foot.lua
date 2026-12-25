-- Off the mount before the hearthstone: on one it is refused, reason 64
-- (world/life.lua, escape).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local up, used, off = true, nil, 0
wb = setmetatable({ log = function() end, cooldown = function() return 0 end, items = function() return { { entry = 6948, guid = "hs" } } end,
  mounted = function() return up end, dismount = function() off = off + 1 up = false return true end,
  use_item = function(g) used = g end }, { __index = function() return function() end end })
memory = { quest = {}, stats = { idle = 0 } }
local life = include("life")
local o = { tick = 1000, map = 530, x = 7587, y = -7134, z = 272, items = { { entry = 6948, guid = "hs" } }, in_combat = false, moving = false,
            units = {}, objects = {}, quests = {}, party = {}, errands = {}, presses = {}, auras = {}, level = 22, class = 2, health = 100, max_health = 100 }
life.escape(o)
o.tick, memory.stats.idle = 1000 + 2401, 2000
expect(life.escape(o) == true and off == 1 and not used, "stranded on a mount: off it, the stone not yet", tostring(used))
o.tick = o.tick + 1
expect(life.escape(o) == true and used == "hs" and off == 1, "on foot: the hearthstone", used)
if bad > 0 then error(bad .. " wrong") end
