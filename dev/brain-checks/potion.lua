-- A healing potion when badly hurt in a fight: the best one allowed, once, never from stealth.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local ITEMS = { [1] = { class = 0, subclass = 1, required_level = 12, use_spell = 101 }, [2] = { class = 0, subclass = 1, required_level = 35, use_spell = 102 },
                [3] = { class = 0, subclass = 1, required_level = 55, use_spell = 103 }, [4] = { class = 0, subclass = 1, required_level = 1, use_spell = 104 },
                [5] = { class = 0, subclass = 5, required_level = 1, use_spell = 105 },
                [6] = { class = 0, subclass = 8, required_level = 36, use_spell = 106, name = "Greater Healthstone" },
                [7] = { class = 0, subclass = 8, required_level = 48, use_spell = 107, name = "Major Healthstone" } }
local EFFECT = { [101] = { 10, 200 }, [102] = { 10, 800 }, [103] = { 10, 1500 }, [104] = { 30, 9000 }, [105] = { 10, 5000 }, [106] = { 10, 800 }, [107] = { 10, 1200 } }
-- Runs `ticks` of a rogue at `hp` in a fight; answers with who was used at which tick, and what the server says to each.
local function run(ticks, hp, how)
  inc, memory = {}, {}
  local used, presses, tick, aura = {}, {}, 0, how.aura
  local none = function() return true end
  wb = setmetatable({ spell_count = function() return 0 end, spellbook = function() return {} end, combo_points = function() return 0 end,
    spell = function(i) local e = EFFECT[i] if e then return { name = "Potion", cooldown = 10, cast_time = 0, effects = { e[1], 0, 0 }, points = { e[2], 0, 0 }, auras = { 0, 0, 0 } } end
      if i == 7 then return { name = aura, cooldown = 0, cast_time = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 } } end end,
    item = function(e) return ITEMS[e] end, cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
    channeling = function() return nil end,
    auras = function(g) return g == "me" and aura and { { spell = 7, harmful = false } } or {} end,
    use_item = function(g)
      local entry = tonumber(g)
      used[#used + 1] = { entry = entry, tick = tick }
      local no = how.refuse and #used > 1 or how.stunned and #used <= how.stunned
      table.insert(presses, 1, { id = #used, spell = ITEMS[entry].use_spell, stage = no and "failed" or "launched", reason = no and (how.stunned and 108 or 67) or nil })
      if how.mends and not no then hp = hp + how.mends end
    end }, { __index = function() return none end })
  local class = include("class")
  local bag = {}
  for i = 1, 5 do bag[i] = { guid = tostring(i), entry = i, worn = false } end
  if how.stone then bag[#bag + 1] = { guid = tostring(how.stone), entry = how.stone, worn = false } end
  for t = 1, ticks do
    tick = t
    local enemy = { guid = "foe", target = "me", hostile = true, is_player = true, class = 1, dead = false, health = 900, max_health = 900, x = 2, y = 0, z = 0,
                    distance = 2, bearing = 0, targeting_me = true, moving = false }
    class[how.heals and "support" or "fight"]({ guid = "me", class = how.heals and 5 or 4, tick = t, time = t / 4, level = 40, health = hp * 10, max_health = 1000, power = 0, max_power = 100, power_type = 3, base_mana = 0,
                  x = 0, y = 0, z = 0, moving = false, in_combat = how.combat ~= false, move_remaining = 0, units = { enemy }, items = how.empty and {} or bag, auras = {}, presses = presses }, enemy)
  end
  return used
end
-- A Healthstone first: its lock is its own, and a healer's one potion stays for mana.
local h = run(400, 30, { heals = true, stone = 6, mends = 30 })
expect(#h == 1 and h[1].entry == 6, "a healer with a Healthstone eats it, and drinks no potion", #h)
h = run(40, 30, { heals = true, stone = 6 })
expect(#h == 2 and h[1].entry == 6 and h[2].entry == 2, "still badly hurt after it: the potion too, and no second stone", #h)
h = run(40, 30, { stone = 6, stunned = 1, mends = 30 })
expect(#h == 2 and h[2].entry == 6, "refused while stunned: asked again", #h)
h = run(24, 30, { stone = 6, stunned = 2 })
expect(#h >= 3 and h[3].entry == 2, "refused twice: the potion waits no longer", #h)
h = run(40, 30, { stone = 7 })
expect(#h == 1 and h[1].entry == 2, "a stone above our level: the potion", #h)
expect(#run(40, 60, { stone = 6 }) == 0 and #run(40, 30, { stone = 6, aura = "Stealth" }) == 0 and #run(40, 30, { stone = 6, combat = false }) == 0, "healthy, hidden or out of a fight: no stone")
local u = run(40, 30, {})
expect(#u == 1 and u[1].entry == 2, "drinks once, the best healing one its level allows", #u)
expect(#run(40, 60, {}) == 0, "none while still healthy")
expect(#run(40, 30, { aura = "Stealth" }) == 0 and #run(40, 30, { aura = "Vanish" }) == 0, "none from stealth")
expect(#run(40, 30, { combat = false }) == 0, "none out of a fight")
expect(#run(40, 30, { empty = true }) == 0, "none without potions, and no error")
u = run(1200, 30, { refuse = true })
expect(#u >= 3 and #u <= 10, "not ready: asks again now and then, not all the time", #u)
-- A healer at the heals, no mana for one (Oulmir, 2026-12-26 17:36:54: dead with twenty potions in the bags).
u = run(40, 27, { heals = true })
expect(#u == 1 and u[1].entry == 2, "a healer at the heals, badly hurt: drinks too, once", #u)
expect(#run(40, 60, { heals = true }) == 0 and #run(40, 27, { heals = true, combat = false }) == 0, "a healer still healthy, or out of a fight: none")
if bad > 0 then error("failed: " .. bad) end
