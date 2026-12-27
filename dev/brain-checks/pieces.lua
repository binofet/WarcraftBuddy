-- Uldaman's staff: two pieces to the leader, put together, used on the keystone
-- (pieces.lua, lever.lua `with`).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local SHAFT, MEDAL, STAFF = 7741, 7740, 7733
local said, votes, used, clicked, thrown
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(said, " | ") .. " // " .. table.concat(used, ",") end

-- The leader inside at a stop, nobody fighting. o.items: entries in the bags.
local function run(who, ticks, o)
  said, votes, used, clicked, thrown = {}, {}, {}, 0, 0
  for k in pairs(inc) do inc[k] = nil end
  local bag, seal = {}, false
  for _, e in ipairs(o.items or {}) do bag[#bag + 1] = { guid = "i" .. e, entry = e, name = "item " .. e, count = 1, quality = e == 9308 and 0 or 3, sell_price = e == 9308 and 38 or 0 } end
  local function drop(e) for i = #bag, 1, -1 do if bag[i].entry == e then table.remove(bag, i) end end end
  local function got(e) for _, i in ipairs(bag) do if i.entry == e then return true end end end
  wb = setmetatable({ name = who, log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, move_to = function() return true end, approach = function() return true end,
    lock = function(e) if e == 124371 then return { id = 359, ways = { { item = STAFF } } } end return { id = 0, ways = {} } end,
    roll = function(s, n, v) votes[#votes + 1] = v end, item_name = function(i) return "item " .. i end,
    destroy = function(g) thrown = thrown + 1 drop(tonumber(string.sub(g, 2))) end,
    use_object = function() clicked = clicked + 1 if o.chest then bag[#bag + 1] = { guid = "i" .. MEDAL, entry = MEDAL, name = "medallion", count = 1, quality = 3 } end end,
    use_item = function(g, on)
      used[#used + 1] = g .. (on and " on " .. on or "")
      if o.dud then return end
      if (g == "i" .. SHAFT or g == "i" .. MEDAL) and got(SHAFT) and got(MEDAL) then
        drop(SHAFT) drop(MEDAL) bag[#bag + 1] = { guid = "i" .. STAFF, entry = STAFF, name = "the staff", count = 1, quality = 1 }
      elseif g == "i" .. STAFF and on == "stone" then seal = true end
    end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ulda")
  local down = { [6910] = o.at ~= "chest" or nil }
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 5, at = 0, last_fight = 0, pulls = 5, kills = 5, down = down }
  memory.on_map, memory.arrived = 70, 0
  include("pieces").sides({ race = 1 }, include("instances").instances.ulda)
  local stops = include("instances").instances.ulda.stops
  for i, s in ipairs(stops) do if s.take and o.at == "chest" or s.with and o.at == "stone" then memory.stop = i end end
  local at = stops[memory.stop]
  if o.roll then on_roll("body", 0, o.roll, 7) end
  for tick = 1, ticks do
    local t = 30000 + tick
    if o.later and tick == o.later then bag[#bag + 1] = { guid = "i" .. SHAFT, entry = SHAFT, name = "shaft", count = 1, quality = 3 } end
    local ob = { tick = t, time = t / 4, guid = "000000000000015b", race = 1, map = 70, x = at.x + 2, y = at.y, z = at.z, facing = 0, health = 2000, max_health = 2000, power = 0, max_power = 100,
                 power_type = 1, base_mana = 0, level = 39, class = 1, money = 10000, free_slots = o.full and thrown == 0 and 0 or 5, items = bag, units = {}, party = {}, errands = {}, presses = {},
                 auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false,
                 objects = { o.at == "stone" and { guid = "stone", entry = 124371, type = 0, ready = not seal, flags = 0, distance = 2, x = at.x, y = at.y, z = at.z } or
                                                 { guid = "chest", entry = 123329, type = 3, ready = true, flags = 0, distance = 2, x = at.x, y = at.y, z = at.z },
                             o.at == "stone" and { guid = "seal", entry = 124372, type = 0, ready = not seal, flags = 0, distance = 55, x = -234.6, y = 294.8, z = -47.6 } or nil } }
    memory.now = ob.time
    if o.later and tick < o.later then on_message("Degmir", "atbody") end
    for i, name in ipairs({ "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }) do
      if name ~= who then
        ob.party[#ob.party + 1] = { name = name, guid = string.format("%016x", 0x15a + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = at.x, y = at.y, z = at.z, health = 1400, max_health = 1400,
                                    power = 2000, max_power = 2000, power_type = i == 5 and 3 or 0, level = 39, dead = false }
        on_message(name, string.format("hi 70 %s 0 0 0 1 0 0 - 0", i == 2 and "healer" or "dps"))
      end
    end
    decide(ob)
  end
  return memory.stop, stops, got
end

-- Who gets them.
run("Degdan", 60, { at = "stone", roll = SHAFT })
expect(#votes == 1 and votes[1] == "need", "the leader rolls need on the shaft", #votes .. " " .. tostring(votes[1]))
run("Degbel", 60, { at = "stone", roll = SHAFT })
expect(#votes == 1 and votes[1] == "pass", "the rogue passes", #votes .. " " .. tostring(votes[1]))
run("Degdan", 60, { at = "stone", roll = 1234 })
expect(votes[1] ~= "pass" and not has("a piece"), "any other thing: as ever", tostring(votes[1]))

-- The chest.
local n, stops, got = run("Degdan", 60, { at = "chest", chest = true })
expect(clicked == 1 and got(MEDAL) and stops[n].boss == 6910, "the medallion out of the chest, then Revelosh", clicked .. " " .. tostring(stops[n] and stops[n].name) .. " " .. all())
n, stops, got = run("Degdan", 60, { at = "chest", chest = true, items = { STAFF } })
expect(clicked == 0 and stops[n].boss == 6910, "the staff in the bags from before: not needed", clicked .. " " .. all())
n, stops, got = run("Degdan", 60, { at = "chest", chest = true, full = true, items = { 9308 } })
expect(thrown == 1 and got(MEDAL), "full bags: a grey thing goes for it", thrown .. " " .. all())

-- The staff and the keystone.
n, stops, got = run("Degdan", 400, { at = "stone", items = { SHAFT, MEDAL } })
expect(got(STAFF) and used[1] == "i" .. SHAFT and used[2] == "i" .. STAFF .. " on stone" and #used == 2 and clicked == 0 and stops[n].boss == 7228, "put together, used on the keystone, on to Ironaya",
       tostring(stops[n] and stops[n].name) .. " " .. clicked .. " " .. all())
n, stops, got = run("Degdan", 400, { at = "stone", items = { SHAFT, MEDAL }, dud = true })
expect(#used == 5 and (stops[n].boss == 7228 or stops[n - 1].boss == 7228), "they do not go together: five tries, said, and on", #used .. " " .. tostring(stops[n] and stops[n].name) .. " " .. all())
n, stops, got = run("Degdan", 400, { at = "stone", items = { MEDAL } })
expect(#used == 0 and stops[n].boss == 7228 and has("it wants item 7733"), "no shaft: said, and on", #used .. " " .. all())
n, stops, got = run("Degdan", 60, { at = "stone", items = { MEDAL }, later = 80 })
expect(stops[n].with == STAFF and not has("cannot do"), "one of us still at Revelosh's body: we wait at the keystone", all())
n, stops, got = run("Degdan", 480, { at = "stone", items = { MEDAL }, later = 80 })
expect(got(STAFF) and stops[n].boss == 7228, "and with the shaft it goes on", tostring(stops[n] and stops[n].name) .. " " .. all())
if bad > 0 then error("failed: " .. bad) end
