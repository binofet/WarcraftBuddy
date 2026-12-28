-- The server sets one risen by any spirit healer down at the graveyard nearest
-- its body: the nearest healer is taken, and none where that graveyard is what
-- kills us (world/life.lua, recover).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, up, healer, to, cool = {}, false, false, nil, 0
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
wb = setmetatable({ log = function(t) said[#said + 1] = t end, reclaim = function() up = true end, spirit_healer = function() healer = true end,
  cooldown = function() return cool end, move_to = function(x, y) to = { x = x, y = y } return true end,
  spawns = function(e) return { { map = 0, x = 60, y = 0, z = 0 }, { map = 0, x = 700, y = 0, z = 0 } } end },
  { __index = function() return function() end end })
memory = { life = {}, stats = { deaths = 0, idle = 0 }, quest = {} }
inc.graveyards = {}            -- a made-up land: the nearest by wb.spawns (the real one: set_down.lua)
local life = include("life")
local HEALER = { guid = "h", spirit_healer = true, x = 60, y = 0, z = 0, distance = 3, level = 60 }
local function obs(t, x, over)
  local o = { tick = t, map = 0, x = x, y = 0, z = 0, level = 31, class = 2, race = 10, errands = {}, party = {}, units = {}, objects = {}, quests = {}, items = {}, presses = {}, auras = {},
              moving = false, health = 1, max_health = 100, in_combat = false }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
-- Three deaths in ten minutes, 30 yd from the healer: that one, no walk to the far one.
local L = memory.life
L.falls = { 800, 900 } L.spots = { { x = 30, y = 0, map = 0, at = 900 } }
life.recover(obs(1000, 30, { dead = true }))
expect(L.again3 == true and #L.falls == 3, "a third death here")
local corpse = { x = 30, y = 0, z = 0, distance = 30, same_map = true, wait = 0 }
for t = 1001, 1040 do life.recover(obs(t, 57, { ghost = true, corpse = corpse, units = { HEALER } })) end
expect(healer and not has("dying here again and again"), "the healer at hand is taken, no walk to another", said[#said])
-- Set down there and killed, twice: up by the body.
local function set_down(t) L.healer_up = { map = 0, x = 60, y = 0, at = t } end
memory.life = {} L = memory.life
set_down(2000) life.recover(obs(2030, 70, { dead = true }))
expect(L.healer_fell and not L.healer_bad, "killed once where it set us down: not yet")
L.died, L.ghost_at = nil, nil
set_down(2400) L.hearth_at, L.hearth_again = 2410, true
life.recover(obs(2430, 75, { dead = true }))
expect(type(L.healer_bad) == "table", "twice: that graveyard is bad")
expect(L.hearth_at == nil, "a hearthstone broken off is free again", L.hearth_at)
healer, up, said = false, false, {}
corpse = { x = 75, y = 0, z = 0, distance = 20, same_map = true, wait = 0 }
local MOB = { guid = "m", hostile = true, level = 56, x = 80, y = 0, z = 0, distance = 20 }
for t = 2431, 2600 do life.recover(obs(t, 57, { ghost = true, corpse = corpse, units = { HEALER, MOB } })) end
expect(not healer and up and has("graveyard here is what kills us"), "up by the body, not by the healer", tostring(healer) .. " " .. tostring(up))
expect(to and to.x < 60, "on the side away from what killed us", to and to.x)
-- Elsewhere the healer serves as before; a hearthstone really spent stays so.
memory.life = { healer_bad = { map = 0, x = 5000, y = 0, at = 2400 }, again3 = true, died = true, ghost_at = 2500 } L = memory.life
healer = false
for t = 2501, 2540 do life.recover(obs(t, 57, { ghost = true, corpse = corpse, units = { HEALER } })) end
expect(healer, "a bad graveyard far off says nothing here")
memory.life = { hearth_at = 2400 } cool = 900
life.recover(obs(2600, 0, { dead = true }))
expect(memory.life.hearth_at == 2400, "a hearthstone spent stays spent")
if bad > 0 then error(bad .. " wrong") end
