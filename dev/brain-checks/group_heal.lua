-- Prayer of Healing for a party hurt together (Thrall, 26 Dec): when it mends
-- more of what is missing, for its mana, than the best heal on one.
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local NAMES = { "Prayer of Healing", "Greater Heal", "Flash Heal", "Renew", "Inner Fire", "Power Word: Fortitude", "Penance", "Heal" }
local COST = { 48, 32, 18, 17, 1, 1, 16, 32 }
local log, gives, known, sub, said, cool
wb = setmetatable({ spell_count = function() return #NAMES end,
  spellbook = function() local t = {} for i, n in ipairs(NAMES) do if known[i] ~= false then t[#t + 1] = { id = i, name = n, level = 1 } end end return t end,
  spell = function(i) return NAMES[i] and { name = NAMES[i], cost = 0, cost_percent = COST[i], power_type = 0, cast_time = i <= 2 and 3 or 0, cooldown = 0, range_min = 0, range = 40, range_friend = 40,
    radius = i == 1 and 30 or 0, points = { gives[i] or 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { gives[i] and 10 or 0, 0, 0 }, targets = { 0, 0, 0 } } end,
  cooldown = function(i) return cool[i] and 9 or 0 end, mounted = function() return false end, channeling = function() return nil end, sight = function() return true end,
  auras = function(g) return g == "me" and { { spell = 5, mine = true }, { spell = 6, mine = true } } or { { spell = 4, mine = true } } end,
  roster = function() local m = {} for i = 1, 4 do m[i] = { guid = "p" .. i, subgroup = i <= sub and 1 or 2 } end return { in_group = true, raid = sub < 4, subgroup = 1, members = m } end,
  cast = function(i, g) log[#log + 1] = NAMES[i] .. " " .. tostring(g) end, stop = function() log[#log + 1] = "stop" end,
  log = function(t) said[#said + 1] = t end, uses = function() return {} end, group = function() return {} end }, { __index = function() return function() end end })
local SIXTY = { 997, 1966, 913, nil, nil, nil, nil, 712 }
local bad = 0
-- hp: the shares of the four others, of 5,000 health each.
local function T(title, s, want)
  inc, memory, log, said = {}, {}, {}, {}
  gives, known, sub, cool = s.gives or SIXTY, s.known or {}, s.sub or 4, { [7] = true }
  local units = {}
  for i, h in ipairs(s.hp) do
    units[i] = { guid = "p" .. i, hostile = false, is_player = true, in_party = true, health = h * 5000, max_health = 5000, distance = 10, x = (s.x and s.x[i]) or 5, y = 0, z = 0, bearing = 0,
      entry = 0, level = 60, power_type = i == 1 and 1 or 0, class = 1 }
  end
  units[#units + 1] = { guid = "foe", hostile = true, is_player = s.player or false, health = 1000, max_health = 1000, distance = 12, x = 12, y = 0, z = 0, bearing = 0, target = "p1", entry = 0, level = 60 }
  include("class").support({ guid = "me", class = 5, tick = 1000, time = 250, level = 61, map = 547, health = (s.me or 1) * 5000, max_health = 5000, power = 5000, max_power = 5000, power_type = 0,
    base_mana = 1000, x = 0, y = 0, z = 0, facing = 0, moving = false, in_combat = true, move_remaining = 0, units = units, auras = {}, items = {}, presses = {}, free_slots = 5 })
  local got = table.concat(log, ", ")
  local ok = type(want) == "function" and want(got) or got == want
  if not ok then bad = bad + 1 end
  print((ok and "ok   " or "WRONG") .. " " .. title .. " -> " .. got .. (ok and "" or "   wanted: " .. tostring(want)))
  return got
end
local group = function(g) return g:find("Prayer of Healing", 1, true) ~= nil end
local one = function(g) return g ~= "" and not g:find("Prayer", 1, true) end
T("all five at 60%", { hp = { 0.6, 0.6, 0.6, 0.6 }, me = 0.6 }, group)
if not (said[1] and said[1]:find("5 hurt", 1, true)) then bad = bad + 1 print("WRONG no log line: " .. tostring(said[1])) end
T("four at 60%", { hp = { 0.6, 0.6, 0.6, 0.6 } }, group)
T("three at 60%, rank 5: 2,991 for 48% beats 1,966 for 32%: together", { hp = { 0.6, 0.6, 0.6, 1 } }, group)
T("two at 60%: one after the other", { hp = { 0.6, 0.6, 1, 1 } }, one)
T("the tank at 60%, two at 90%: one after the other", { hp = { 0.6, 0.9, 0.9, 1 } }, one)
T("three at 50%, the last ranks: together", { hp = { 0.5, 0.5, 0.5, 1 }, gives = { 2091, 3950, 1887, nil, nil, nil, nil, 712 } }, group)
T("the tank alone at 50%", { hp = { 0.5, 1, 1, 1 } }, one)
T("the tank at 60%, the rest scratched", { hp = { 0.6, 0.98, 0.98, 0.98 }, me = 0.98 }, one)
T("all hurt, one nearly dead: that one", { hp = { 0.3, 0.6, 0.6, 0.6 }, me = 0.6 }, one)
T("all hurt, a player on the worst: quick heals", { hp = { 0.5, 0.6, 0.6, 0.6 }, me = 0.6, player = true }, one)
T("four hurt, three of them of another party of the raid", { hp = { 0.6, 0.6, 0.6, 0.6 }, sub = 1 }, one)
T("four hurt, spread beyond the spell's radius", { hp = { 0.6, 0.6, 0.6, 0.6 }, x = { 0, 35, -35, 70 } }, one)
T("splashed, no creature on them: the heal for the mana", { hp = { 1, 0.5, 1, 1 } }, function(g) return g == "Greater Heal p2" end)
T("splashed and nearly dead: the quick one", { hp = { 1, 0.37, 1, 1 } }, function(g) return g == "Flash Heal p2" end)
T("nobody on them, but an enemy player in view: the quick one", { hp = { 1, 0.5, 1, 1 }, player = true }, function(g) return g == "Flash Heal p2" end)
T("not learned", { hp = { 0.6, 0.6, 0.6, 0.6 }, me = 0.6, known = { false } }, one)
if bad > 0 then error("failed: " .. bad .. " wrong") end
