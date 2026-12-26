-- The leader never sends a fighting place left over from elsewhere: the
-- others keep near it and would not help (dga at Southshore, 2026-12-25
-- 14:50:16: "1142 yards from where we fight", a place in the Library).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
-- The anchor in the last "st" word sent, with `anchor` in memory, we at 100 0 on `map`.
local function sent(anchor, map, was)
  for k in pairs(inc) do inc[k] = nil end
  local last
  wb = setmetatable({ name = "Degdan", log = none, kept = function() return nil end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    tell = function(_, t) if string.sub(t, 1, 3) == "st " then last = t end end, move_to = function() return true end, approach = function() return true end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, was or map, 0
  memory.run = { n = 2, at = 0, last_fight = 0, pulls = 5, kills = 0, down = {} }
  memory.stop, memory.since, memory.phase, memory.anchor = 2, 1000, "walk", anchor
  for t = 1001, 1040 do
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = map, x = 100, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 0, max_power = 1000, power_type = 1,
                base_mana = 0, level = 25, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.party[1] = { name = "Degmir", guid = "0000000000000401", in_view = true, online = true, distance = 3, x = 100, y = 3, z = 0, health = 900, max_health = 900, power = 900,
                   max_power = 900, power_type = 0, level = 25, dead = false }
    decide(o)
  end
  local w = {}
  for p in string.gmatch(last or "", "%S+") do w[#w + 1] = p end
  return tonumber(w[8]), last
end
local x, line = sent({ x = 1177, y = -427, z = 19 }, 34)
expect(x == 100, "a place a thousand yards off: where we stand is sent", line)
x, line = sent({ x = 120, y = 5, z = 0 }, 34, 0)
expect(x == 100, "a near one, but from the map we came from: where we stand", line)
x, line = sent({ x = 60, y = 0, z = 0 }, 34)
expect(x == 60, "forty yards back, on this map: sent as before", line)
x, line = sent(nil, 34)
expect(x == 100, "none: where we stand", line)
local ok
ok, line = pcall(sent, "x", 34)
expect(ok, "memory of another shape: no error", line)
if bad > 0 then error("failed: " .. bad) end
