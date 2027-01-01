-- One of ours dead farther off than the raise looks (dungeon/far_body.lua;
-- Ouldan, the Slave Pens, 2026-12-26 14:01:07 and 14:08:22).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, told, went = {}, {}, {}
local none = function() end
local function has(t, list) for _, s in ipairs(list or said) do if string.find(s, t, 1, true) then return s end end end
local MAP = include("instances").instances.smarm.map
local ROGUE = "000000000000015F"
local TANK, HEAL = "000000000000015B", "000000000000015C"
-- The tank dead at x = opt.off, we at 0. who: Degmir (the healer) or Degbel; foe: where one stands; speed: yards a tick.
local function scene(opt)
  said, told, went = {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local x, healer = 0, opt.who ~= "Degbel"
  local slot
  local other = opt.stand_in   -- we are of a class that raises, but not the healer
  local to, members
  wb = setmetatable({ name = opt.stand_in and "Degbel" or opt.who or "Degmir", log = function(s) said[#said + 1] = s end,
    tell = function(peer, text) told[#told + 1] = peer .. ": " .. text end,
    move_to = function(tx) went[#went + 1] = tx to = tx return true end, approach = function(g, near) went[#went + 1] = g if opt.up then near = 0 end if g == TANK then to = opt.off - (near or 0) elseif g == ROGUE then to = near - opt.two end return true end, stop = function() to = nil end,
    path = function(tx, ty, tz)   -- as the client: one goal at a time, "planning" first, an answer once
      local key = tx .. " " .. ty .. " " .. tz
      if not slot or slot.key ~= key then slot = { key = key, at = memory.now } end
      if slot.at >= (memory.now or 0) then return nil, "planning" end
      slot = nil
      return { length = (opt.round or 1) * math.sqrt((tx - x) ^ 2 + tz ^ 2), partial = opt.partial or false, points = { { tx, ty, tz } } }
    end,
    spellbook = function() return {} end, spell_count = function() return 5 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end, combo_points = function() return 0 end,
    roster = function() return { members = members } end, mounted = function() return false end, sight = function() return true end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local camp = include("camp")
  local known = camp.known
  camp.known = function(name) if name == "Ancestral Spirit" then return other and 2008 or nil end if name == "Resurrection" then return healer and 2006 or nil end return known(name) end
  camp.press = function(_, name) told[#told + 1] = "pressed " .. tostring(name) return true end
  include("dungeon/camp").known, include("dungeon/camp").press = camp.known, camp.press   -- the raise's own copy here
  on_input("instance smarm")
  memory.woke, memory.on_map, memory.arrived = "used", MAP, 0
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  for k, v in pairs(opt.mem or {}) do memory[k] = v end
  for tick = 1, opt.ticks or 300 do
    if to and opt.speed then x = to > x and math.min(to, x + opt.speed) or math.max(to, x - opt.speed) end
    memory.now = tick / 4
    memory.heard = memory.heard or {}
    memory.heard["degdan"] = { time = tick / 4, map = MAP, role = "tank", dead = true, z = 0 }
    if not healer then memory.heard["degmir"] = { time = tick / 4, map = MAP, role = "healer", z = 0 } if opt.word and tick % 40 == 1 then on_message("degmir", "tobody") end end
    local d = math.abs(opt.off - x)
    local o = { tick = tick, time = tick / 4, guid = healer and HEAL or "000000000000015D", map = MAP, x = x, y = 0, z = 0, facing = 0, health = 883, max_health = 883,
                power = opt.power or 900, max_power = 900, power_type = healer and 0 or 3, level = 32, class = healer and 5 or 4, money = 1000, free_slots = 20, items = {}, units = {},
                objects = {}, errands = {}, presses = {}, auras = {}, in_combat = opt.fight or false, moving = opt.speed ~= nil and to ~= nil and to ~= x, move_remaining = 0,
                dead = false, ghost = false,
                party = { { name = "Degdan", guid = TANK, online = true, in_view = d < 60, health = 0, max_health = 1249, power = 0, max_power = 100, power_type = 1,
                            dead = true, distance = opt.up and math.sqrt(d * d + opt.up ^ 2) or d, x = opt.off, y = 0, z = d < 60 and (opt.up or 0) or nil, level = 32 } } }
    if not healer then o.party[2] = { name = "Degmir", guid = HEAL, online = true, in_view = true, health = 883, max_health = 883, power = 900, max_power = 900, power_type = 0,
                                      dead = false, distance = 30, x = 30, y = 0, z = 0, level = 32 } end
    if opt.foe and math.abs(opt.foe - x) < 100 then
      o.units[1] = { guid = "f130001000000001", entry = 4286, name = "Scarlet Soldier", hostile = true, dead = false, is_player = false, health = 3000, max_health = 3000, level = 32,
                     distance = math.abs(opt.foe - x), x = opt.foe, y = opt.side or 0, z = 0, unit_flags = 0, facing = 0, reach = 1.5 }
    end
    if opt.rogue then   -- the rogue lies there, the tank stands beside us
      o.party[1].name = "Degbel"
      memory.heard["degbel"], memory.heard["degdan"] = { time = tick / 4, map = MAP, role = "dps", dead = true, z = 0 }, { time = tick / 4, map = MAP, role = "tank", z = 0 }
      o.party[2] = { name = "Degdan", guid = "0000000000000159", online = true, in_view = true, health = 1249, max_health = 1249, power = 0, max_power = 100, power_type = 1,
                     dead = false, distance = 2, x = x - 2, y = 0, z = 0, level = 32 }
      if tick % 4 == 1 then on_message("Degdan", string.format("st ready %d %.1f 0.0 0.0 none %.1f 0.0 0.0 none 0 0", MAP, x - 2, x - 2)) end
    end
    if opt.two then   -- another lies as far on our other side
      local e = math.abs(-opt.two - x)
      memory.heard["degbel"] = { time = tick / 4, map = MAP, role = "dps", dead = true, z = 0 }
      o.party[2] = { name = "Degbel", guid = ROGUE, online = true, in_view = e < 60, health = 0, max_health = 1249, power = 0, max_power = 100, power_type = 3,
                     dead = true, distance = opt.up and math.sqrt(e * e + opt.up ^ 2) or e, x = -opt.two, y = 0, z = e < 60 and (opt.up or 0) or nil, level = 32 }
    end
    members = o.party
    if other then
      o.guid, o.class = "000000000000015D", 7
      memory.heard["degmir"] = { time = tick / 4, map = MAP, role = "healer", dead = other == true, z = 0 }
      o.party[2] = { name = "Degmir", guid = HEAL, online = true, in_view = true, health = other == true and 0 or 883, max_health = 883, power = 900, max_power = 900, power_type = 0,
                     dead = other == true, distance = d, x = opt.off, y = 0, z = 0, level = 32 }
    end
    decide(o)
  end
  return x
end
for _, off in ipairs({ 69, 121, 457 }) do
  local x = scene({ off = off, speed = 1.75, ticks = 400 })
  expect(has("to Degdan's body, " .. off .. " yards off: the way is safe") and off - x <= 60 and not has("degdan: release", told),
         off .. " yards off, nobody by the way: the healer goes, no word to release", x .. " " .. table.concat(said, " | "))
end
expect(has("tobody", told), "and the others are told", table.concat(told, " | "))
local x = scene({ off = 121, speed = 1.75, foe = 80 })
expect(x < 1 and has("degdan dead 121 yards off for a minute, Scarlet Soldier stands by the way, 80 yards from us: told to release") and has("degdan: release", told),
       "one stands on the way: not gone, told to release after a minute, and why", x .. " " .. table.concat(said, " | "))
x = scene({ off = 121, speed = 1.75, foe = 80, side = 40 })
expect(x > 50 and not has("degdan: release", told), "one stands forty yards beside it: gone", x .. " " .. table.concat(said, " | "))
x = scene({ off = 300, speed = 1.75, foe = 200, ticks = 500 })
expect(x > 90 and x < 180 and has("Scarlet Soldier stands by the way"), "one comes into view on the way: no farther, told to release", x .. " " .. table.concat(said, " | "))
x = scene({ off = 121, speed = 1.75, partial = true })
expect(x < 1 and has("no way there on foot: told to release"), "no way there: told so", x .. " " .. table.concat(said, " | "))
scene({ off = 121 })
expect(has("we came no nearer: told to release"), "going and not getting there, a minute: told to release", table.concat(said, " | "))
x = scene({ off = 121, speed = 1.75, fight = true, ticks = 100 })
expect(not has("safe as far"), "in a fight: not now", table.concat(said, " | "))
scene({ who = "Degbel", off = 121, word = true, ticks = 60 })
expect(has(HEAL, went), "the healer goes: we with it", table.concat(went, " "))
scene({ off = 121, speed = 1.75, mem = { far_body = 3, to_far_body = "x", apart = { degdan = { since = 1, least = "x" } } } })
expect(has("the way is safe"), "memory of another shape: no error", table.concat(said, " | "))
-- Fifty yards off and 125 on foot, round a wall (Ragdan, the Cathedral, 15:00).
-- The leader beside us: the walk is not called back.
x = scene({ rogue = true, off = 50, round = 2.5, speed = 1.75 })
expect(x > 20 and has("pressed Resurrection", told) and not has("degbel: release", told), "near and round a wall, the way safe: gone to and raised", x .. " " .. table.concat(said, " | "))
x = scene({ rogue = true, off = 50, round = 2.5, speed = 1.75, foe = 12, side = 8 })
expect(x < 3 and has("degbel: release", told) and has("stands by the way"), "the same, one stands by the way: not begun, told to release", x .. " " .. table.concat(said, " | "))
x = scene({ rogue = true, off = 50, round = 2.5, speed = 1.75, foe = 57 })
expect(x > 20 and not has("degbel: release", told) and has("pressed Resurrection", told), "one stands by the body, beyond the place we raise from: gone to", x .. " " .. table.concat(said, " | "))
x = scene({ rogue = true, off = 50, speed = 1.75, foe = 57 })
expect(x > 20 and has("pressed Resurrection", told), "a straight way of fifty yards: gone as before", x .. " " .. table.concat(said, " | "))
-- What the long-way rule asks: on our way to raise him, and safely.
local far, seen = include("far_body"), { tick = 900, time = 225, x = 0, y = 0, z = 0, level = 32, units = {}, party = { { name = "Degdan", guid = TANK, dead = true, distance = 50, x = 50, y = 0, z = 0 } } }
memory.asked, memory.far_body = "approach " .. TANK .. ", in view at 50 0, by raising the dead", nil
expect(far.bound and far.bound(seen) == true, "on the way to raise: the long way is ours")
memory.asked = "approach " .. TANK .. ", by following"
expect(far.bound and far.bound(seen) == false, "for another reason: called back as before")
-- Two dead, 122 yards apart, we midway (Ourmir, the Mana-Tombs, 22:42 to 22:53).
x = scene({ off = 61, two = 61, speed = 1.75, ticks = 200 })
expect(math.abs(x) > 30 and has("pressed Resurrection", told), "two far apart and we between them: to one, and that one raised", x .. " " .. table.concat(said, " | "))
-- One near that three raises failed on does not keep us from the far one.
x = scene({ off = 69, two = 20, speed = 1.75, ticks = 200, mem = { raise_refused = { [ROGUE] = 3 } } })
expect(x > 5, "the near one given up: to the far one", x .. " " .. table.concat(said, " | "))
-- Tank and healer dead, and another of us can raise (Nordan's five, Scholomance, 28 Dec 2026, 21:29:19).
x = scene({ off = 121, speed = 1.75, foe = 80, stand_in = true })
expect(x < 1 and has("degdan: cannot raise", told) and not has("degdan: release", told), "the healer dead too: who else can raise says it cannot come", x .. " " .. table.concat(told, " | "))
x = scene({ off = 121, speed = 1.75, foe = 80, stand_in = true, fight = true })
expect(has("degdan: cannot raise", told), "held in combat: the same", x .. " " .. table.concat(told, " | "))
x = scene({ off = 121, speed = 1.75, stand_in = true })
expect(x > 50 and not has("degdan: cannot raise", told), "and goes itself where the way is safe", x .. " " .. table.concat(said, " | "))
x = scene({ off = 121, speed = 1.75, foe = 80, stand_in = "healer lives" })
expect(not has("cannot raise", told), "the healer alive: it is the healer's to say", table.concat(told, " | "))
-- Far above us and within the raise's sixty yards (Degdan's five, Zul'Farrak, 1 Jan 2027: nine hours and nobody's to raise or to send off).
scene({ off = 26, up = 25.4, speed = 1, round = 1.4, ticks = 60 })
expect(went[1] == TANK and not has("release", told), "up a steep stair, the way straight: gone to and raised", tostring(went[1]) .. " " .. table.concat(told, " | "))
scene({ off = 26, up = 25.4, speed = 1, round = 5, ticks = 60 })
expect(has("to Degdan's body") and not has("release", told), "on another floor, the way there a round and safe: gone to as to a far one", table.concat(said, " | "))
scene({ off = 26, up = 25.4, partial = true, ticks = 300 })
expect(has("degdan: release", told) and has("told to release"), "on another floor and no way there: told to release after a minute", table.concat(told, " | "))
scene({ off = 26, up = 25.4, two = 24, speed = 1, round = 1.4, ticks = 60 })
expect((went[1] == TANK or went[1] == ROGUE) and has("pressed Resurrection", told) and not has("release", told), "two dead above: gone to and raised", tostring(went[1]) .. " " .. table.concat(told, " | "))
-- The ways, tick by tick (Uther's reading of PR 2126): each verdict once known stays; few plans; walking spoils none.
for _, moving in ipairs({ false, true }) do
  local plans, slot, now = 0, nil, 0
  memory = {}
  wb.path_from = function(fx, fy, fz, x, y, z)
    if not slot or math.abs(slot[1] - x) + math.abs(slot[2] - y) + math.abs(slot[3] - z) >= 1 or math.abs(slot[4] - fx) >= 1 then
      slot = { x, y, z, fx, at = now } plans = plans + 1
    end
    if now < slot.at + 3 then return nil, "planning" end
    slot = nil
    return { length = 37, partial = false, points = { { x, y, z } } }
  end
  local raise, flips, was, known = include("raid/raise"), 0, {}, 0
  for tick = 1, 40 do
    now = tick
    local me = { tick = tick, map = 209, x = moving and math.min(tick, 9) * 0.5 or 0, y = 0, z = 0 }
    for i, b in ipairs({ { guid = "a", x = 26, y = 0, z = 25.4 }, { guid = "b", x = 24, y = 6, z = 25.4 } }) do
      local v = raise.cut_off(me, b)
      if was[i] ~= nil and v ~= was[i] then flips = flips + 1 end
      if v ~= nil then was[i] = v end
      if tick == 40 and v == false then known = known + 1 end
    end
  end
  expect(known == 2 and flips == 0 and plans == 2, "two above us" .. (moving and ", we walking" or "") .. ": both known, no verdict turns, two plans", known .. " " .. flips .. " " .. plans)
end
wb.path_from = nil
if bad > 0 then error("failed: " .. bad) end
