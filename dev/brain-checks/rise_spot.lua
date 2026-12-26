-- The spot to rise at lies out of the body's reach: to the body after all
-- (Berbel, the Deadmines' mine, 2026-12-26 09:44 to 09:58, 31.0 yards from it).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local up, asked, none = 0, false, function() end
local BODY, at, to = { x = -11227.3, y = 1558.4, z = 34.4 }, { x = -11232, y = 1589, z = 35 }, nil
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
wb = setmetatable({ name = "Berbel", log = function(s) if string.find(s, "PLACE US", 1, true) then asked = true end end, keep = function() return true end,
  spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
  spawns = function() return {} end, items = function() return {} end, cooldown = function() return 0 end, mounted = function() return false end,
  path = function() return { length = 10, points = {} } end,
  -- Every way but the one to the body itself ends where we stand, 31 yards off.
  move_to = function(x, y, z) to = gap({ x = x, y = y }, BODY) < 3 and { x = x, y = y } or nil return true end,
  reclaim = function() up = up + 1 end }, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
on_input("instance dm")
memory.on_map, memory.arrived, memory.now = 0, 0, 2250
for t = 1, 400 do
  local tick, moving = 9000 + t, to ~= nil and gap(at, to) > 0.5
  if moving then local d = gap(at, to) local k = math.min(1, 1.75 / d) at = { x = at.x + (to.x - at.x) * k, y = at.y + (to.y - at.y) * k, z = 35 } end
  local o = { tick = tick, time = tick / 4, guid = "me", map = 0, x = at.x, y = at.y, z = at.z, facing = 0, health = 1, max_health = 442, power = 0, max_power = 100, power_type = 0,
    base_mana = 0, level = 25, class = 5, race = 5, money = 10000, free_slots = 9, items = {}, units = {}, errands = {}, presses = {}, auras = {}, objects = {}, bar = {}, cooldowns = {},
    loot = {}, quests = {}, in_combat = false, moving = moving, move_remaining = 0, dead = false, ghost = true,
    corpse = { map = 0, x = BODY.x, y = BODY.y, z = BODY.z, same_map = true, distance = gap(at, BODY), wait = 0 },
    party = { { guid = "g1", name = "Husdan", health = 1, max_health = 700, dead = false, map = 0, x = -11203, y = 1572, z = 29 } } }
  memory.now = o.time
  decide(o)
  if up > 0 then break end
end
print(up > 0 and "ok   " or "WRONG", "a spot out of the body's reach: given up, to the body, and up", up > 0 and "" or string.format("%.1f yards from it, asked to be placed: %s", gap(at, BODY), tostring(asked)))
if up == 0 then error("failed: 1") end

-- The way to the spot leads off from the body first, round a bend: walked to its end, not turned back on at 34 yards.
local turns, last = 0, nil
do
  local spot, leg = nil, 0
  up, memory.died, memory.rising, memory.phase = 0, nil, nil, nil
  at = { x = BODY.x + 33, y = BODY.y, z = 35 }
  for t = 1, 60 do
    local tick = 20000 + t
    to = nil
    wb.move_to = function(x, y, z) to = { x = x, y = y } return true end
    local d = gap(at, BODY)
    local o = { tick = tick, time = tick / 4, guid = "me", map = 0, x = at.x, y = at.y, z = at.z, facing = 0, health = 1, max_health = 442, power = 0, max_power = 100, power_type = 0,
      base_mana = 0, level = 25, class = 5, race = 5, money = 10000, free_slots = 9, items = {}, units = {}, errands = {}, presses = {}, auras = {}, objects = {}, bar = {}, cooldowns = {},
      loot = {}, quests = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = true,
      corpse = { map = 0, x = BODY.x, y = BODY.y, z = BODY.z, same_map = true, distance = d, wait = 0 },
      party = { { guid = "g1", name = "Husdan", health = 1, max_health = 700, dead = false, map = 0, x = -11203, y = 1572, z = 29 } } }
    memory.now = o.time
    decide(o)
    if to then
      local where = gap(to, BODY) < 3 and "body" or "spot"
      if last and where ~= last then turns = turns + 1 end
      last = where
      -- To the spot: two yards further off a step for the first four; to the body: nearer.
      if where == "spot" then leg = leg + 1 at.x = at.x + (leg <= 4 and 2 or 0) else at.x = at.x - 2 end
    end
  end
end
print(turns <= 1 and "ok   " or "WRONG", "round a bend: no going to and fro", turns <= 1 and "" or turns .. " turns")
if turns > 1 then error("failed: turns") end
