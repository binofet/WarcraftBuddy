-- A target behind a wall (wsg at 60, 24 Dec: a warlock stood in the base for
-- twelve minutes casting at one player, 439 presses refused for line of
-- sight, 47). The caster presses at most a few times, walks in, and then
-- leaves that one to the policy's next pick (class.avoided). Whether the
-- server refuses each press or wb.sight says so beforehand, and when the
-- policy keeps naming it.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [686] = { "Shadow Bolt", 30, 2500 }, [172] = { "Corruption", 30, 0 } }
local function stall(sight, ticks, keep)
  inc, memory = { bars = false }, {}
  local pressed, walked, presses = 0, 0, {}
  local book = {}
  for id, s in pairs(SPELLS) do book[#book + 1] = { id = id, name = s[1], level = 60 } end
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      local s = SPELLS[i]
      return s and { name = s[1], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = s[3], range = s[2], range_friend = 0,
                     range_min = 0, effects = { 2, 0, 0 }, points = { 100, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end,
    auras = function() return {} end, pet = function() return nil end, item = function() return nil end,
    sight = sight,
    cast = function(i) pressed = pressed + 1 presses = { { id = pressed, spell = i, stage = "failed", reason = 47 } } return pressed end,
    approach = function() walked = walked + 1 return true end, move_to = function() walked = walked + 1 return true end,
  }, { __index = function() return none end })
  local class = include("class")
  local foe = { guid = "foe", hostile = true, dead = false, health = 1000, max_health = 1000, x = 25, y = 0, z = 0, distance = 25, bearing = 0,
                moving = false, targeting_me = false, is_player = true, class = 1, level = 60 }
  local avoided_at, pressed_then, walked_then
  for tick = 100, 100 + ticks do
    local o = { guid = "me", class = 9, tick = tick, time = tick / 4, level = 60, health = 3000, max_health = 3000, power = 4000, max_power = 4000,
                power_type = 0, base_mana = 1000, moving = false, move_remaining = 0, x = 0, y = 0, z = 0, in_combat = true, map = 489,
                units = { foe }, items = {}, auras = {}, presses = presses, party = {}, bar = {} }
    presses = {}
    if not avoided_at and class.avoided(o, "foe") then avoided_at = tick end
    if avoided_at and not pressed_then then pressed_then, walked_then = pressed, walked end
    if not avoided_at or keep then class.fight(o, foe) end
  end
  return pressed, walked, avoided_at, pressed_then, walked_then
end

-- The server refuses each press; nothing says so beforehand.
local pressed, walked, at = stall(function() return nil end, 240)
expect(pressed <= 3, "refused for sight: three presses at most", pressed)
expect(walked > 0, "and a walk in towards it", walked)
expect(at and at - 100 <= 160, "then left to the next pick within 40 s", at)
-- wb.sight says no sight: nothing pressed at all.
pressed, walked, at = stall(function() return false end, 240)
expect(pressed == 0, "out of sight by the map: nothing pressed", pressed)
expect(walked > 0, "a walk in towards it", walked)
expect(at and at - 100 <= 160, "then left to the next pick within 40 s", at)
-- The policy fights it all the same (warsong's flag thief): no more presses
-- from where it was refused, and we keep walking in, for two and a half minutes.
local then_, walked_then
pressed, walked, at, then_, walked_then = stall(function() return nil end, 600, true)
-- Three more only when the minute it was given up for has run out.
expect(pressed <= 6, "a thief still fought, refused for sight: six presses in 150 s at most, not one a global cooldown", pressed .. " after " .. tostring(then_))
expect(walked - walked_then > 300, "and still walking in", walked - walked_then)
pressed, walked, at, then_, walked_then = stall(function() return false end, 600, true)
expect(pressed == 0 and walked - walked_then > 300, "out of sight by the map: walking in, nothing pressed", pressed .. "/" .. (walked - walked_then))
if bad > 0 then error(bad .. " wrong") end
