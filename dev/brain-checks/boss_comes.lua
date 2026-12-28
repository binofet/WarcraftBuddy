-- A boss who comes to us after his waves (dungeon/comes.lua): Rend Blackhand,
-- the upper Spire; times by the log of Vendan's five, 2026-12-27 23:18:46 to 23:24:07.
local AT
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none, said, went = function() end, {}, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local REND = 10429
local function run(ticks, fights, down)
  said, went = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local me, to = { x = 150, y = -434, z = 111 }, nil
  wb = setmetatable({ name = "Tibdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function(e) return e == REND and { { x = 159.3, y = -443.6, z = 122.1 }, { x = 212, y = -398, z = 111 } } or {} end, uses = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) if not to or to.x ~= x or to.y ~= y then went[#went + 1] = { x = x, y = y } end to = { x = x, y = y, z = z } return true end,
    stop = function() to = nil end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ubrs")
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = down or { [9816] = true } }
  for i, s in ipairs(include("instances").instances.ubrs.stops) do if s.boss == REND then memory.stop, AT = i, i end end
  memory.on_map, memory.arrived = 229, 0
  for tick = 1, ticks do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, to = to.x, to.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 30000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000156", map = 229, x = me.x, y = me.y, z = 111, facing = 0, health = 5000, max_health = 5000, power = 300, max_power = 1000, power_type = 1,
                base_mana = 300, level = 61, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false,
                moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs({ "Tibmir", "Tibtok", "Tibsyn", "Tibbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x - 2, y = me.y, z = 111, health = 4000, max_health = 4000,
                     power = 3000, max_power = 3000, power_type = 0, level = 61, dead = false }
      on_message(n, string.format("hi 229 %s 0 0 0 1 0 0 - 0", i == 1 and "healer" or "dps"))
    end
    if fights and fights(tick) then
      o.in_combat = true
      o.units[1] = { guid = "F13000288F000001", entry = 10447, name = "Chromatic Dragonspawn", hostile = true, dead = false, is_player = false, health = 9000, max_health = 9000, x = me.x + 3, y = me.y, z = 111,
                     distance = 3, target = o.guid, unit_flags = 0x80000, level = 58, power = 0, max_power = 0, power_type = 1, facing = 0 }
    end
    decide(o)
  end
end
local function all() local t = {} for _, w in ipairs(went) do t[#t + 1] = string.format("%.0f/%.0f", w.x, w.y) end return table.concat(t, " ") .. " " .. table.concat(said, " | ") end
local function at(p) for i, w in ipairs(went) do if math.abs(w.x - p.x) < 1 and math.abs(w.y - p.y) < 1 then return i end end end

local MOVED = function() local n = 0 for _, w in ipairs(went) do if math.abs(w.x - 157) > 1 or math.abs(w.y + 436) > 1 then n = n + 1 end end return n end
run(400)
expect(has("comes to us after his waves: we hold here"), "at the arena: held, and said", all())
expect(not has("seeking") and MOVED() == 0 and memory.stop == AT, "a hundred seconds with nobody there: not sought", all())
run(700)
expect(has("nothing has come for two minutes") and has("seeking Warchief Rend Blackhand"), "two minutes of nothing: sought as any other", all())
-- A wave of thirty seconds after each quiet minute.
run(1100, function(t) return t % 360 > 240 end)
expect(not has("nothing has come") and not has("seeking"), "a wave each minute and a half: held through all of them", all())
run(60, nil, { [9816] = true, [REND] = true })
expect(not has("we hold here"), "he is dead: not held for", all())
local C, m = include("comes"), {}
local say = function(_, t) m[#m + 1] = t end
expect(C.hold({ tick = 9 }, { boss = REND }, { comes = "x" }, say) == true, "memory of another shape: begun anew")
expect(C.hold({ tick = 9 }, { boss = REND }, nil, say) == false, "no run: not held")
if bad > 0 then error("failed: " .. bad) end
