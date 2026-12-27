-- A spell that an aura of ours makes free is not held back for its plain
-- price. (Oulmir, Ghaz'an, 26 Dec 2026 21:31:45: Inner Focus with 92 mana,
-- then no spell for 9.7 seconds; the tank died in the sixth.)
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local NAMES = { "Greater Heal", "Flash Heal", "Renew", "Inner Focus", "Pain Suppression", "Power Word: Shield", "Weakened Soul", "Heal", "Healing Touch", "Rebirth" }
local COST = { 32, 18, 17, 0, 8, 23, 0, 32, 32, 68 }
local GIVES = { 1966, 913, nil, nil, nil, nil, nil, 712, 2000 }
local AURA = { [14751] = { "Inner Focus", -100 }, [33151] = { "Surge of Light", -100 }, [16870] = { "Clearcasting", -100 } }
local log, mine, cool, known
wb = setmetatable({ spell_count = function() return #NAMES end,
  spellbook = function() local t = {} for i, n in ipairs(NAMES) do if i ~= 7 and known[i] ~= false then t[#t + 1] = { id = i, name = n, level = 1 } end end return t end,
  spell = function(i)
    local a = AURA[i]
    if a then return { name = a[1], cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range = 0, range_friend = 0, points = { a[2], 25, 0 }, auras = { 108, 107, 0 }, effects = { 6, 6, 0 }, targets = { 1, 1, 0 } } end
    return NAMES[i] and { name = NAMES[i], cost = 0, cost_percent = COST[i], power_type = 0, cast_time = (i <= 2 or i >= 8) and 3 or 0, cooldown = 0, range_min = 0, range = 40, range_friend = 40, radius = 0,
      points = { GIVES[i] or 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { GIVES[i] and 10 or 0, 0, 0 }, targets = { 0, 0, 0 } } end,
  cooldown = function(i) return cool[i] and 9 or 0 end, mounted = function() return false end, channeling = function() return nil end, sight = function() return true end,
  auras = function(g) return g == "me" and mine or { { spell = 7, harmful = true } } end,
  cast = function(i) log[#log + 1] = NAMES[i] end, uses = function() return {} end, group = function() return {} end }, { __index = function() return function() end end })
local bad = 0
local function T(title, s, want)
  inc, memory, log, mine, cool, known = {}, {}, {}, {}, s.cool or {}, s.known or {}
  for _, id in ipairs(s.auras or {}) do mine[#mine + 1] = { spell = id, mine = true } end
  local units = { { guid = "tank", hostile = false, is_player = true, in_party = true, health = (s.hp or 0.3) * 6663, max_health = 6663, distance = 10, x = 5, y = 0, z = 0, bearing = 0, entry = 0, level = 60, power_type = 1, class = 1 },
    { guid = "foe", hostile = true, is_player = false, health = 1000, max_health = 1000, distance = 12, x = 12, y = 0, z = 0, bearing = 0, target = "tank", entry = 0, level = 60 } }
  local o = { guid = "me", class = 5, tick = 1000, time = 250, level = 65, map = 546, health = 5000, max_health = 5000, power = s.mana, max_power = 6788, power_type = 0,
    base_mana = 2000, x = 0, y = 0, z = 0, facing = 0, moving = false, in_combat = true, move_remaining = 0, units = units, auras = {}, items = {}, presses = {}, free_slots = 5 }
  local got
  if s.ready then
    local class = include("class")
    include("classes/priest").support = function(c) got = tostring(c.ready(s.ready)) return true end
    class.support(o)
  else include("class").support(o) got = table.concat(log, ", ") end
  local ok = type(want) == "function" and want(got) or got == want
  if not ok then bad = bad + 1 end
  print((ok and "ok   " or "WRONG") .. " " .. title .. " -> " .. tostring(got) .. (ok and "" or "   wanted: " .. tostring(want)))
end
local PRESSED = { [4] = true }
T("92 mana, no aura: nothing to be had", { mana = 92, cool = PRESSED }, "")
T("92 mana under Inner Focus: a heal at once", { mana = 92, auras = { 14751 }, cool = PRESSED }, function(g) return g == "Flash Heal" or g == "Greater Heal" end)
T("under Inner Focus, not nearly dead: the heal that gives most", { mana = 92, hp = 0.5, auras = { 14751 }, cool = { [3] = true } }, "Greater Heal")
T("mana for both: Pain Suppression before Inner Focus", { mana = 5000 }, "Pain Suppression")
T("92 mana, both ready: Inner Focus", { mana = 92 }, "Inner Focus")
T("Pain Suppression does not take the free cast", { mana = 5000, auras = { 14751 }, cool = PRESSED }, function(g) return g:find("Heal", 1, true) ~= nil end)
T("Surge of Light: Flash Heal is free", { mana = 0, auras = { 33151 }, ready = "Flash Heal" }, "true")
T("Surge of Light: Greater Heal is not", { mana = 0, auras = { 33151 }, ready = "Greater Heal" }, "false")
T("a druid's Clearcasting: Healing Touch is free", { mana = 0, auras = { 16870 }, ready = "Healing Touch" }, "true")
T("a druid's Clearcasting: Rebirth is not", { mana = 0, auras = { 16870 }, ready = "Rebirth" }, "false")
T("no aura: the plain price", { mana = 639, ready = "Greater Heal" }, "false")
if bad > 0 then error("failed: " .. bad .. " wrong") end
