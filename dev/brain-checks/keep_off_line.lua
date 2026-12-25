-- Keeping off a dreaded creature is no line to pace on: two minutes of it on
-- one ground, and its kind is let be (world/life.lua, shun).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, move_to = function() return true end, cooldown = function() return 1 end },
                  { __index = function() return function() end end })
memory = { quest = {}, stats = { idle = 0 }, life = {} }
local life = include("life")
include("quest").dread = function() return { [3771] = { name = "Thistlefur Shaman", level = 23 } } end
-- One step a tick, seven yards a second: off it when shun says so, to our work
-- (toward it) when not. Two seconds and a half of work before we turn.
local function live(ticks, from, x, guid)
  local kept, near = 0, 99
  local on = 0
  for t = from, from + ticks do
    local o = { tick = t, map = 1, x = x, y = 0, z = 0, level = 19, health = 100, max_health = 100, moving = true, in_combat = false,
                units = { { guid = guid or "s1", entry = 3771, name = "Thistlefur Shaman", level = 23, distance = math.abs(x), x = 0, y = 0, z = 0, hostile = true } },
                objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {} }
    if on > 0 then x, on = x + 1.75, on - 1               -- a walk begun carries on
    elseif life.shun(o) then kept = kept + 1 x = x + 1.75 if x > 45 then on = 5 end
    else x = x - 1.75 end
    near = math.min(near, x)
  end
  return kept, near, x
end
local _, near = live(2400, 1000, 60)
expect(near < 0, "ten minutes: past it, not on its line all the while", near)
local n = 0
for _, t in ipairs(said) do if t:find("turned back by Thistlefur Shaman for two minutes", 1, true) then n = n + 1 end end
expect(n == 1, "said once", n)
-- Seen once in passing: kept off as before.
memory.life = {}
local one = { tick = 9000, map = 1, x = 40, y = 0, z = 0, level = 19, health = 100, max_health = 100, moving = true, in_combat = false,
              units = { { guid = "s2", entry = 3771, name = "Thistlefur Shaman", level = 23, distance = 40, x = 0, y = 0, z = 0, hostile = true } },
              objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {} }
expect(life.shun(one) == true, "met afresh: out of its way")
-- Let be on that ground only, and for ten minutes.
memory.life = { shun_kind = { [3771] = { at = 8000, map = 1, x = 40, y = 0 } } }
expect(life.shun(one) == false, "let be here")
memory.life.shun_kind[3771].x = 400
expect(life.shun(one) == true, "on other ground: out of its way")
memory.life = { shun_kind = { [3771] = { at = 9000 - 2401, map = 1, x = 40, y = 0 } } }
expect(life.shun(one) == true, "ten minutes on: out of its way again")
if bad > 0 then error(bad .. " wrong") end
