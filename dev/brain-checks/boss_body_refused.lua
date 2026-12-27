-- A boss's body: one refused step is not yet "no way to it". Asked again for
-- six seconds, then left with the reason; any other body is left at once.
-- (Targorr the Dread, the Stockade, 2026-12-26 19:04:00: Jixfay 12 yards off
-- with eight places free, "no way to it, tried once", and no head.)
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local said, asked, opened = {}, 0, false
local BOSS = "F1300006A0000001"
local function run(ticks, refusals, entry, mem)
  said, asked, opened = {}, 0, false
  for k in pairs(inc) do inc[k] = nil end
  local none = function() end
  wb = setmetatable({ log = function(t) said[#said + 1] = t end, spellbook = function() return {} end, spell_count = function() return 0 end,
    approach = function() asked = asked + 1 if asked <= refusals then return false, "planning" end return true end,
    loot = function() opened = true return true end, stop = none }, { __index = function() return none end })
  memory = mem or {}
  local camp, body = include("camp"), include("boss_body")
  local here = { stops = { { boss = 1696, name = "Targorr the Dread" } } }
  camp.stops = here.stops
  local d = 12
  for t = 1, ticks do
    local moving = asked > refusals and d > 3
    if moving then d = d - 1.75 end
    local o = { tick = 1000 + t, time = (1000 + t) / 4, free_slots = 8, in_combat = false, moving = moving, items = {}, quests = {}, party = {}, x = 0, y = 0, z = 0, level = 23, health = 100, max_health = 100,
                units = { { guid = BOSS, entry = entry or 1696, name = "x", dead = true, lootable = not opened, hostile = true, is_player = false, distance = d, x = d, y = 0, z = 0, unit_flags = 0, level = 24, health = 0, max_health = 100 } } }
    camp.loot(o)
    body.look(o, here)
  end
  body.look({ tick = 9000, time = 2250, units = {}, free_slots = 8 }, here)
end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
run(40, 3)
expect(opened, "three refusals, then a way: opened", asked .. " asked | " .. table.concat(said, " | "))
run(40, 1000)
expect(not opened and asked > 20 and asked < 30, "refused all along: asked for six seconds, then left", asked)
expect(has("no way to it, tried once (planning)"), "the reason in the log", table.concat(said, " | "))
run(20, 3, 1708)
expect(not opened and asked == 1, "not a boss: left at the first refusal, as before", asked)
local ok, err = pcall(run, 40, 1000, nil, { loot_no = "of another shape" })
expect(ok, "reasons of another shape in memory: no error", err)
if bad > 0 then error("failed: " .. bad) end
