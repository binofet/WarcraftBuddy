-- Presses the server would refuse for range or sight, held back: a cast that
-- takes time at a player running away (97), and nothing more at a unit we had
-- no line of sight to a moment ago until we move (47). Buffs on ourselves by
-- name, not on whatever is selected. (wsg, 22 Dec: some 80 of 255 refusals.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local HOLDS = { [900] = { 12, 0, 0 }, [901] = { 27, 0, 0 }, [902] = { 7, 0, 0 } }
local function run(class_id, kit, how)
  inc, memory = {}, {}
  local names, book, pressed = {}, {}, {}
  local last
  for i, name in ipairs(kit) do names[100 + i] = name; book[i] = { id = 100 + i, name = name, level = 10 } end
  local none = function() return true end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if HOLDS[i] then return { name = "hold", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0, range_min = 0, range_friend = 0,
                                effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = HOLDS[i], targets = { 0, 0, 0 } } end
      local n = names[i]
      return n and { name = n, cost = how.rage and 10 or 30, cost_percent = 0, power_type = how.rage and 1 or 0, cooldown = 0, cast_time = (how.casts and how.casts[n]) or 0, range = 30, range_min = 0, range_friend = 40,
                     effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
    auras = function(g) if g == "me" and how.hold then return { { spell = how.hold, harmful = true } } end return {} end,
    item = function() return nil end, channeling = function() return false end, attack = function() end, combo_points = function() return 0 end,
    cast = function(id)
      pressed[#pressed + 1] = names[id]
      last = how.answer and { id = #pressed, spell = id, stage = "failed", reason = how.answer } or nil
      if how.answer and how.once then how.answer = nil end
      return #pressed
    end },
    { __index = function() return none end })
  local class = include("class")
  for t = 1, how.ticks or 8 do
    local d = (how.d or 15) + (how.away or 0) * t
    local foe = { guid = "foe", hostile = true, dead = false, health = 600, max_health = 1000, x = d, y = 0, z = 0, distance = d, bearing = 0,
                  targeting_me = not how.away, target = "me", moving = how.away ~= nil, is_player = true, level = 60 }
    class.fight({ guid = "me", class = class_id, tick = t, time = t / 4, level = 60, health = 900, max_health = 1000, dead = how.dead or false,
                  power = 500, max_power = 1000, power_type = how.rage and 1 or 0, base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true,
                  attack_target = "foe", units = { foe }, auras = {}, presses = { last }, items = {} }, foe)
  end
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local SHAM = { "Lightning Bolt", "Flame Shock", "Earth Shock" }
local p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 20 })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "a player standing at 20 yd: Lightning Bolt", p)
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 20, away = 0.8 })
expect(not p:find("Lightning Bolt", 1, true) and p:find("Shock", 1, true), "a player running off from 20 yd: shocks, no Lightning Bolt", p)
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 8, away = 0.5 })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "a player walking off at 8 yd, well in reach: Lightning Bolt", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { answer = 47, once = true, ticks = 12 })
expect(select(2, p:gsub(",", "")) == 0, "no line of sight to it, standing still: nothing more at it for three seconds", p)
if bad > 0 then error("failed: " .. bad) end
