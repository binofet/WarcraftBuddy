-- A hunter's ammunition fits its weapon: bullets never go in a bow. With none
-- that fits, the log names what to bring (an item a vendor sells at its level).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local ITEMS = { [19561] = { class = 2, subclass = 2 }, [2508] = { class = 2, subclass = 3 },   -- a bow, a gun
                [3033] = { class = 6, subclass = 3, required_level = 25, dps = 2.5 },             -- Solid Shot
                [3030] = { class = 6, subclass = 2, required_level = 25, dps = 2.5 },             -- Razor Arrow
                [2515] = { class = 6, subclass = 2, required_level = 10, dps = 1.5 }, [11285] = { class = 6, subclass = 2, required_level = 40, dps = 4.3 } }
local function run(worn, bags, later, ticks, fighting)
  inc, memory = { bars = false }, {}
  local logs, set = {}, {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 75, name = "Auto Shot", level = 1 } } end,
    spell = function(i) return i == 75 and { name = "Auto Shot", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 35,
                                             range_friend = 0, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    item = function(e) return ITEMS[e] end, cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end,
    combo_points = function() return 0 end, pet = function() return "wolf", 3 end,
    log = function(s) logs[#logs + 1] = s end, set_ammo = function(e) set[#set + 1] = e end }, { __index = function() return none end })
  local class = include("class")
  local items = { { guid = "w", entry = worn, worn = true, slot = 17, inventory_type = 15 } }
  for i, e in ipairs(bags) do items[#items + 1] = { guid = "b" .. i, entry = e } end
  for t = 1, ticks or 8 do
    if later and t == 100 then items[#items + 1] = { guid = "new", entry = later } end
    local o = { guid = "me", class = 3, tick = t, time = t / 4, level = 30, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0,
                 base_mana = 400, x = 0, y = 0, z = 0, in_combat = fighting or false, moving = false, units = {}, items = items, auras = {}, presses = {} }
    if fighting then
      local foe = { guid = "foe", kind = "creature", level = 30, health = 900, max_health = 900, x = 20, y = 0, z = 0, distance = 20, hostile = true, attackable = true, in_combat = true, auras = {} }
      o.units[1] = foe
      class.fight(o, foe)
    else class.rest(o) end
  end
  return table.concat(logs, " | "), table.concat(set, ",")
end

local logs, set = run(19561, { 3033 })
expect(set == "", "a bow and only bullets: no bullets loaded", set)
expect(logs:find("needs arrows, item 3030", 1, true) ~= nil, "and the log names the arrows to bring", logs)
logs, set = run(19561, { 3033, 3030 })
expect(set == "3030", "a bow with bullets and arrows: the arrows", set)
logs, set = run(2508, { 3030 })
expect(logs:find("needs bullets, item 3033", 1, true) ~= nil and set == "", "a gun and only arrows: names the bullets", logs .. " / " .. set)
logs, set = run(2508, { 3030 }, 3033, 160)
expect(set == "3033", "bullets brought later are loaded within ten seconds, once", set)
logs, set = run(19561, { 2515 }, 11285, 160)
expect(set == "2515", "arrows above our level are left", set)
logs, set = run(19561, { 2515 }, 3030, 160)
expect(set == "2515,3030", "better ones brought later replace the old", set)
-- Never out of the fight (Alterac, 25 Dec 20:33): what was brought is loaded all the same.
logs, set = run(19561, { 3030 }, nil, 8, true)
expect(set == "3030", "arrows are loaded in a fight", set)
logs, set = run(19561, {}, 3030, 160, true)
expect(set == "3030", "arrows brought during a fight are loaded, once", set)
-- A bow with nothing to shoot is no ranged weapon: the hunter fights in
-- melee (dgh Gnomeregan 2026-12-24 17:14: Ragsyn out of arrows stood at range).
do
  inc, memory = { bars = false }, {}
  wb = setmetatable({ item = function(e) return ITEMS[e] end, log = function() end }, { __index = function() return function() return nil end end })
  local hunter = include("classes/hunter")
  local function c_of(tick, bags, worn)
    local items = { { guid = "w", entry = worn or 19561, worn = true, slot = 17, inventory_type = 15 } }
    for i, e in ipairs(bags) do items[#items + 1] = { guid = "b" .. i, entry = e, count = 200 } end
    return { obs = { tick = tick, level = 30, items = items } }
  end
  expect(hunter.ranged(c_of(1, { 3030 })) == true, "a bow and arrows: ranged")
  expect(hunter.ranged(c_of(2, {})) == true, "the count is kept five seconds")
  expect(hunter.ranged(c_of(30, {})) == false, "a bow and no arrows: melee")
  expect(hunter.ranged(c_of(60, { 3033 })) == false, "a bow and only bullets: melee")
  expect(hunter.ranged(c_of(90, { 11285 })) == false, "a bow and only arrows above our level: melee")
  expect(hunter.ranged(c_of(120, { 2515 })) == true, "arrows brought: ranged again")
  expect(hunter.ranged(c_of(150, {}, 99999)) == true, "a weapon the item table does not know: ranged as before")
  memory.ammo_seen = "x"
  expect(pcall(hunter.ranged, c_of(151, {})), "ammo_seen of another shape: no error")
end
if bad > 0 then error("failed: " .. bad) end
