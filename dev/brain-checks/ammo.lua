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
local function run(worn, bags, later, ticks)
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
    class.rest({ guid = "me", class = 3, tick = t, time = t / 4, level = 30, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0,
                 base_mana = 400, x = 0, y = 0, z = 0, in_combat = false, moving = false, units = {}, items = items, auras = {}, presses = {} })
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
if bad > 0 then error("failed: " .. bad) end
