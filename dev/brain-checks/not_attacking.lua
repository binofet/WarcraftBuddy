-- One that is on us, stands sixty yards off and never comes is no fight without
-- end: the party goes on and pulls it in its turn. (The Deadmines, Hosdan's
-- five, 2026-12-26 20:42 to 21:57, some 360 fights without a blow.)
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none, said = function() end, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(said, " | ") end
-- field.engaged by itself: in combat all along.
local FOE = "f130001141000011"
wb = setmetatable({ log = function(t) said[#said + 1] = t end }, { __index = function() return none end })
local field, blows
local function anew() for k in pairs(inc) do inc[k] = nil end memory, said, blows = {}, {}, {} field = include("field") wb.blows = function() return blows end end
local function look(t, o)
  o = o or {}
  local units = {}
  for i = 1, o.full and 24 or 0 do units[i] = { guid = "c" .. i, entry = 1, dead = true, distance = 5, x = 5, y = 0, z = 0, unit_flags = 0 } end
  if not o.gone then units[1] = { guid = FOE, entry = 4417, name = "Defias Taskmaster", hostile = true, dead = false, health = o.its or 1251, max_health = 1251, level = 18, unit_flags = 0x80000,
                                 target = "me", distance = 59, x = o.x or 59, y = 0, z = 0, moving = true } end
  local obs = { tick = t, time = t / 4, guid = "me", class = 1, map = 36, health = 844, power = 0, in_combat = true, party = {}, units = units, run_speed = 7, x = o.far or (o.gone and not o.stay) and -1 or 0, y = 0, z = 0 }
  return #field.engaged(obs, field.ours(obs), true)
end
anew()
expect(look(1) == 1 and look(2) == 1, "on us: a fight, as before")
look(3, { gone = true })
expect(has("not attacking us: Defias Taskmaster") and look(4) == 0 and look(400) == 0, "lost from view untouched, and seen again where it stood: no fight", all())
expect(look(401, { x = 58 }) == 1, "it comes: a fight")
anew() look(1) look(2, { gone = true })
expect(look(3, { its = 1200 }) == 1, "it has lost health: a fight")
anew() look(1) look(2, { gone = true }) look(3)
blows = { { by = FOE, to = "me", kind = "spell", landed = false } }
expect(look(4) == 1, "it shoots at us: a fight")
blows = {}
expect(look(5) == 1, "and stays one")
look(6, { gone = true })
expect(look(7) == 1, "one that has shot at us and is lost from view: a fight when seen again", all())
anew() look(1) look(2, { x = 50 }) look(3, { gone = true })
expect(look(4, { x = 50 }) == 1, "one that came nearer: a fight when seen again")
anew() look(1) look(2, { gone = true, stay = true })
expect(look(3) == 1, "gone from view though we did not go away: a fight when seen again")
anew() look(1) look(2, { gone = true, far = -900 })
expect(not has("not attacking us") and look(3) == 1, "taken away by the hearthstone: no proof of anything", all())
anew() look(1) look(2, { gone = true, full = true })
expect(look(3) == 1, "only crowded out of the list: a fight when seen again")
memory = { never_came = "x" } expect(pcall(look, 1), "kept thing of another shape: no error")
memory = { never_came = { on = { [FOE] = 3 }, out = { [FOE] = 7 }, map = 36, tick = 0 } } expect(pcall(look, 1) and pcall(look, 2, { gone = true }), "its insides of another shape: no error")

-- The leader of a five: in view within sixty yards only.
local function run(ticks)
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  local me, to, hp = { x = -40, y = 0, z = 50 }, nil, 1251
  local at, least = { x = 62, y = 0 }, 99
  wb = setmetatable({ name = "Ourdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end,
    blows = function() return {} end, sight = function(x1, _, _, x2)   -- a bend: from beyond it none is seen
      if type(x1) ~= "number" then return true end
      local a, b = x1, x2 or me.x
      return (a < -8) == (b < -8)
    end,
    move_to = function(x, y, z) to = { x = x, y = y, z = z } return true end, stop = function() to = nil end,
    approach = function(g) if g == FOE then to = { x = at.x, y = at.y } end return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  local here = include("instances").instances.bf
  here.stops = { { boss = 1, name = "Him", x = 200, y = 0, z = 50 } }
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 5, at = 0, last_fight = 0, pulls = 35, kills = 30, down = {} }
  memory.stop, memory.on_map, memory.arrived = 1, here.map, 0
  for tick = 1, ticks do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, to = to.x, to.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 30000 + tick
    local gap = math.sqrt((at.x - me.x) ^ 2 + (at.y - me.y) ^ 2)
    least = math.min(least, gap)
    local o = { tick = t, time = t / 4, guid = "0000000000000156", map = here.map, x = me.x, y = me.y, z = 50, facing = 0, health = 7000, max_health = 7000, power = 300, max_power = 1000, power_type = 1,
                run_speed = 7, base_mana = 300, level = 65, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    if gap < 60 then
      o.units[1] = { guid = FOE, entry = 4417, name = "Defias Taskmaster", hostile = true, attackable = true, dead = false, is_player = false, health = hp, max_health = 1251, level = 63, x = at.x, y = at.y, z = 50,
                     distance = gap, unit_flags = 0x80000, target = "0000000000000156", moving = true, facing = 0 }
    end
    for i = 1, 5 do   -- those who stand by it, not in the fight
      local x, y = at.x + 4 + i, 3 * i - 9
      local d = math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2)
      if d < 60 then
        o.units[#o.units + 1] = { guid = string.format("f1300011400000%02x", 0x20 + i), entry = 4416, name = "Defias Strip Miner", hostile = true, attackable = true, dead = false, is_player = false,
                                  health = 417, max_health = 417, level = 63, x = x, y = y, z = 50, distance = d, unit_flags = 0, moving = false, facing = 0 }
      end
    end
    for i, n in ipairs({ "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x - 2, y = me.y, z = 50, health = 4000, max_health = 4000,
                     power = 3000, max_power = 3000, power_type = 0, level = 65, dead = false }
      on_message(n, string.format("hi %d %s 0 0 0 1 0 0 - 0", here.map, i == 1 and "healer" or "dps"))
    end
    decide(o)
  end
  local n = 0 for _, s in ipairs(said) do if string.find(s, "first=Defias Taskmaster", 1, true) then n = n + 1 end end
  return least, n
end
local least, n = run(1200)
expect(least < 35 and n <= 3, "five minutes: gone up to it, not one fight after another", string.format("%.0f yards at the least, %d fights: %s", least, n, all()))
if bad > 0 then error("failed: " .. bad) end
