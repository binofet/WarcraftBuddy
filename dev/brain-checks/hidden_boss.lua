-- A boss that shows itself only when its guards are dead (`hidden_by`): their
-- places first, its own last, and then a wait (Timmy the Cruel, Stratholme;
-- Tibdan's five, 2026-12-26 01:51: "no Timmy at any of its places").
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none, said, went = function() end, {}, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local HOME = { x = 3624.6, y = -3188, z = 130.6 }
local SPAWNS = { [10808] = { HOME }, [10418] = { { x = 3600, y = -3180, z = 130 }, { x = 3603, y = -3182, z = 130 }, { x = 3500, y = -3188, z = 130 },
                             { x = 3680.7, y = -3148.4, z = 127.4 }, { x = 3589.1, y = -3116.5, z = 151.8 } },
                 [10420] = { { x = 3660, y = -3215, z = 130 } } }
local function run(ticks, guards)
  said, went = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local me, to = { x = 3640, y = -3190, z = 130 }, nil
  wb = setmetatable({ name = "Tibdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function(e) return (guards or e == 10808) and SPAWNS[e] or {} end, uses = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) if not to or to.x ~= x or to.y ~= y then went[#went + 1] = { x = x, y = y } end to = { x = x, y = y, z = z } return true end,
    stop = function() to = nil end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance strat")
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 30, down = { [10516] = true } }
  memory.stop, memory.on_map, memory.arrived = 2, 329, 0
  for tick = 1, ticks do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, to = to.x, to.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 30000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000156", map = 329, x = me.x, y = me.y, z = 130, facing = 0, health = 5000, max_health = 5000, power = 300, max_power = 1000, power_type = 1,
                base_mana = 300, level = 61, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false,
                moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs({ "Tibmir", "Tibtok", "Tibsyn", "Tibbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x - 2, y = me.y, z = 130, health = 4000, max_health = 4000,
                     power = 3000, max_power = 3000, power_type = 0, level = 61, dead = false }
      on_message(n, string.format("hi 329 %s 0 0 0 1 0 0 - 0", i == 1 and "healer" or "dps"))
    end
    decide(o)
  end
end
local function all() local t = {} for _, w in ipairs(went) do t[#t + 1] = string.format("%.0f/%.0f", w.x, w.y) end return table.concat(t, " ") .. " " .. table.concat(said, " | ") end
local function at(p) for i, w in ipairs(went) do if math.abs(w.x - p.x) < 1 and math.abs(w.y - p.y) < 1 then return i end end end
run(400, true)
local seek = at({ x = 3660, y = -3215 })
expect(has("seeking Timmy the Cruel: 4 places, its guards' first"), "three guards' places within 70 yards (two in one spot are one) and his own", all())
expect(at({ x = 3600, y = -3180 }) and seek, "to where the guards stand", all())
expect(not at({ x = 3500, y = -3188 }), "not to one 125 yards off", all())
-- (Tibdan's five, Stratholme, 2026-12-27 13:28:09: this one passed over, for it
-- stands nearer to Malor, and Timmy never came.)
expect(at({ x = 3680.7, y = -3148.4 }), "to the one 69 yards off as well, though another boss is nearer to it", all())
expect(not at({ x = 3589.1, y = -3116.5 }), "not to the one 80 yards off, which hides nobody", all())
expect(went[#went] and math.abs(went[#went].x - HOME.x) < 1, "his own place last", all())
expect(has("Timmy the Cruel walks a round") and memory.stop == 2, "then waiting for him there", all())
run(1600, true)
expect(memory.stop > 2, "four minutes of that, then on", tostring(memory.stop))
run(130, false)
expect(has("seeking Timmy the Cruel: 7 places"), "nothing known of the guards: as before", all())
if bad > 0 then error("failed: " .. bad) end
