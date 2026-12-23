-- What the server's refusals mean (wsg, 22 Dec): 29, no weapon for it, is a
-- disarm, and every strike that wanted a weapon waits it out, then comes back;
-- 9, a stronger aura in place, is not asked again for five minutes; and a
-- least range counts from the bodies' edges, three yards inside the centres.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- spells: { name = { range, range_min, power_type, cost } }; refuse(name, tick) -> reason or nil
local function world(class_id, spells, refuse, points, how)
  how = how or {}
  inc, memory = { bars = false }, {}
  local names, book, pressed, presses, t = {}, {}, {}, {}, 0
  local id = 100
  for name, f in pairs(spells) do id = id + 1; names[id] = name; book[#book + 1] = { id = id, name = name, level = 10 } end
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) local f = names[i] and spells[names[i]]
      return f and { name = names[i], cost = f[4] or 0, cost_percent = 0, power_type = f[3] or 0, cooldown = f[5] or 0, cast_time = 0, range = f[1], range_friend = f[1],
                     range_min = f[2] or 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end, combo_points = function() return points and points(t) or 0 end,
    pet = function() return "pet", 3 end, companion = function() return "pet" end, item = function() return nil end,
    cast = function(i)
      pressed[#pressed + 1] = { t = t, name = names[i] }
      local why = refuse and refuse(names[i], t)
      table.insert(presses, 1, { id = #pressed, spell = i, stage = why and "failed" or "launched", reason = why, age = 0 })
      return #pressed
    end }, { __index = function() return none end })
  local class = include("class")
  local function at(tick, dist, mode)
    t = tick
    local e = { guid = "foe", hostile = true, dead = false, health = 900, max_health = 1000, x = dist, y = 0, z = 0, distance = dist, bearing = 0, moving = how.running or false,
                targeting_me = true, is_player = true, class = 1, level = 40 }
    local o = { guid = "me", class = class_id, tick = tick, time = tick / 4, level = 40, health = 1000, max_health = 1000,
                power = how.power or 100, max_power = how.max_power or 100, moving = how.moving or false,
                power_type = class_id == 4 and 3 or class_id == 1 and 1 or 0, base_mana = 500, x = 0, y = 0, z = 0, in_combat = true, attack_target = "foe", attacking = true,
                units = { e, { guid = "pet", hostile = false, dead = false, health = 100, max_health = 100, x = dist, y = 1, z = 0, distance = dist, bearing = 0 } },
                items = { { guid = "bow", entry = 1, worn = true, slot = 17, inventory_type = 15 } }, auras = {}, presses = presses }
    if mode == "rest" then class.rest(o) else class.fight(o, e) end
  end
  local function count(name, from, to)
    local n = 0
    for _, p in ipairs(pressed) do if p.name == name and p.t >= from and p.t <= to then n = n + 1 end end
    return n
  end
  return at, count
end

do  -- a rogue disarmed at tick 10 for ten seconds; combo points come and go, so it has two strikes to press
  local at, count = world(4, { ["Sinister Strike"] = { 5, 0, 3, 40 }, ["Eviscerate"] = { 5, 0, 3, 35 } },
                          function(name, t) return t >= 10 and t < 50 and 29 or nil end, function(t) return t % 16 < 8 and 5 or 0 end)
  for t = 1, 160 do at(t, 2) end
  local function both(a, b) return count("Sinister Strike", a, b) + count("Eviscerate", a, b) end
  expect(count("Eviscerate", 1, 160) > 0 and count("Sinister Strike", 1, 160) > 0, "the scene presses both strikes", both(1, 160))
  -- The first strike after the disarm is how we learn of it; no strike of any kind after that until it ends.
  local first
  for t = 10, 49 do if not first and both(t, t) > 0 then first = t end end
  expect(first ~= nil and both(first + 1, 49) == 0, "disarmed (29): after the first refusal no strike of any kind while it lasts", both((first or 10) + 1, 49))
  expect(both(50, 160) >= 3, "and striking again soon after it ends", both(50, 160))
end
do  -- a paladin whose Blessing of Might bounces off a stronger aura
  local at, count = world(2, { ["Blessing of Might"] = { 30, 0, 0, 0 } }, function() return 9 end)
  for t = 1, 1100 do at(t, 30, "rest") end
  expect(count("Blessing of Might", 1, 1100) == 1, "aura bounced (9): not asked again for five minutes", count("Blessing of Might", 1, 1100))
end
do  -- a hunter at 7 yards: inside Arcane Shot's five by the bodies' edges
  local at, count = world(3, { ["Arcane Shot"] = { 35, 5, 0, 0 }, ["Auto Shot"] = { 35, 5, 0, 0 } })
  for t = 1, 20 do at(t, 7) end
  expect(count("Arcane Shot", 1, 20) == 0, "7 yards: no Arcane Shot, the server would say too close (128)", count("Arcane Shot", 1, 20))
  for t = 21, 40 do at(t, 12) end
  expect(count("Arcane Shot", 21, 40) >= 1, "12 yards: Arcane Shot", count("Arcane Shot", 21, 40))
end
do  -- Sprint not ready (67) though the client shows no cooldown: wait out the whole five minutes
  local at, count = world(4, { ["Sinister Strike"] = { 5, 0, 3, 40 }, ["Sprint"] = { 0, 0, 3, 0, 300 } },
                          function(name) return name == "Sprint" and 67 or nil end)
  for t = 1, 2000 do at(t, 20) end
  expect(count("Sprint", 1, 2000) >= 1 and count("Sprint", 1, 2000) <= 2, "Sprint refused as not ready: once per five minutes, not once a minute", count("Sprint", 1, 2000))
end
do  -- Heroic Strike waits for a swing that never comes while we move or a player runs (interrupted, 40)
  local n = {}
  for i, how in ipairs({ { power = 800, max_power = 1000 }, { power = 800, max_power = 1000, running = true }, { power = 800, max_power = 1000, moving = true } }) do
    local at, count = world(1, { ["Heroic Strike"] = { 5, 0, 1, 150 } }, nil, nil, how)
    for t = 1, 60 do at(t, 2) end
    n[i] = count("Heroic Strike", 1, 60)
  end
  expect(n[1] > 0, "rage to spare, both standing: Heroic Strike", n[1])
  expect(n[2] == 0 and n[3] == 0, "a player running off, or we moving: no Heroic Strike", n[2] .. " " .. n[3])
end
do  -- the hunter's Raptor Strike likewise
  local n = {}
  for i, how in ipairs({ {}, { running = true }, { moving = true } }) do
    local at, count = world(3, { ["Raptor Strike"] = { 5, 0, 0, 0 } }, nil, nil, how)
    for t = 1, 60 do at(t, 2) end
    n[i] = count("Raptor Strike", 1, 60)
  end
  expect(n[1] > 0 and n[2] == 0 and n[3] == 0, "Raptor Strike standing face to face only", table.concat(n, " "))
end
if bad > 0 then error("failed: " .. bad) end
