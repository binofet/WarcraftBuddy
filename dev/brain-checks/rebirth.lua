-- class.raise_in_fight: a druid's Rebirth on a named body, or the reason why
-- not (agreed between the leads of dungeons, raids and healers, 26 Dec).
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local FORM = { [50] = { "Dire Bear Form", 36 }, [51] = { "Tree of Life", 36 }, [52] = { "Moonkin Form", 36 }, [53] = { "Cheap Shot", 12 } }
local log, s
wb = setmetatable({ spell_count = function() return 1 end,
  spellbook = function() return s.unknown and {} or { { id = 20748, name = "Rebirth", level = 60 } } end,
  spell = function(i)
    local a = FORM[i]
    if a then return { name = a[1], dispel = 0, mechanic = i == 53 and 12 or 0, auras = { a[2], 0, 0 }, effects = { 6, 0, 0 }, points = { 0, 0, 0 }, targets = { 1, 0, 0 }, cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range_min = 0, range = 0, range_friend = 0, duration = 5 } end
    return i == 20748 and { name = "Rebirth", dispel = 0, mechanic = 0, cost = 0, cost_percent = 68, power_type = 0, cast_time = 2, cooldown = 600, range_min = 0, range = 30, range_friend = 30, duration = 0, radius = 0,
      points = { 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { 113, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
  cooldown = function() return s.cooldown or 0 end, mounted = function() return s.mounted or false end, channeling = function() return nil end, sight = function() return s.sight ~= false end,
  auras = function(g) return g == "me" and s.form and { { spell = s.form, mine = true, harmful = s.form == 53, remaining = 5 } } or {} end,
  items = function() return s.bag or { { entry = 17038, count = 3 } } end,
  roster = function() return { in_group = true, raid = true, subgroup = 1, members = { { guid = "tank", name = "Tank", in_view = s.view ~= false, online = true, distance = s.far or 20, dead = s.dead ~= false, x = 20, y = 0, z = 0 } } } end,
  cast = function(i, g) log[#log + 1] = "cast " .. i .. " " .. tostring(g) end, cancel_aura = function(i) log[#log + 1] = "leave " .. i end, stop = function() log[#log + 1] = "stop" end,
  log = function() end, uses = function() return {} end, group = function() return {} end }, { __index = function() return function() end end })
local bad = 0
local function T(title, case, want_ok, want_why, want_did)
  inc, memory, log, s = {}, {}, {}, case
  local o = { guid = "me", class = 11, tick = 1000, time = 250, level = 60, map = 409, health = 4000, max_health = 4000, power = case.power or 4000, max_power = 4000, power_type = case.type or 0, base_mana = 2000,
    x = 0, y = 0, z = 0, facing = 0, moving = case.moving or false, in_combat = true, move_remaining = 0, casting_spell = case.casting, units = {}, auras = {}, items = {}, presses = {}, free_slots = 5 }
  local target = "tank"
  if case.ask then target = nil end
  local ok, why = include("class").raise_in_fight(o, target)
  local did = table.concat(log, ", ")
  local good = ok == want_ok and why == want_why and did == want_did
  if not good then bad = bad + 1 end
  print((good and "ok   " or "WRONG") .. " " .. title .. " -> " .. tostring(ok) .. " " .. tostring(why) .. " [" .. did .. "]")
end
T("the tank dead at twenty yards", {}, true, nil, "cast 20748 tank")
T("not learned", { unknown = true }, false, "unknown", "")
T("no seed at all", { bag = {} }, false, "no seed", "")
T("the seed of another rank", { bag = { { entry = 17037, count = 5 } } }, false, "no seed", "")
T("its cooldown runs", { cooldown = 420 }, false, "cooldown", "")
T("the global cooldown runs", { cooldown = 0.8 }, false, "busy", "")
T("too little mana", { power = 1000 }, false, "no mana", "")
T("he is up", { dead = false }, false, "no body", "")
T("out of view", { view = false }, false, "no body", "")
T("at forty yards", { far = 40 }, false, "far", "")
T("behind a wall", { sight = false }, false, "unseen", "")
T("as a bear: out of the shape first", { form = 50, type = 1, power = 30 }, true, nil, "leave 50")
T("as a bear without a seed: stays one", { form = 50, type = 1, power = 30, bag = {} }, false, "no seed", "")
T("as a moonkin: out of it first", { form = 52 }, true, nil, "leave 52")
T("as a tree: cast from it", { form = 51 }, true, nil, "cast 20748 tank")
T("stunned", { form = 53 }, false, "held", "")
T("on the move: stands still first", { moving = true }, true, nil, "stop")
T("casting it already", { casting = 20748 }, true, nil, "")
T("asked whether we could, no body named", { ask = true }, true, nil, "")
T("the same without a seed", { ask = true, bag = {} }, false, "no seed", "")
if bad > 0 then error("failed: " .. bad .. " wrong") end
