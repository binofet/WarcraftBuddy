-- An heir plays by its own numbers (memory.genes, world/genes.lua), each read
-- where the number is used; without genes every number is what it was.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function near(a, b) return a and math.abs(a - b) < 1e-6 end
local GUID = "00000000000001ff"
local function obs(over)
  local o = { tick = 1000, guid = GUID, map = 0, x = 0, y = 0, z = 0, level = 30, race = 2, class = 1, health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0,
              units = {}, objects = {}, party = {}, items = {}, auras = {}, presses = {}, quests = {}, errands = {}, in_combat = false }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
-- Everything read once, with these genes.
local function read(genes)
  inc = {}
  local kept_off
  wb = setmetatable({ avoid = function(list) kept_off = list end, cooldown = function() return 0 end }, { __index = function() return function() end end })
  memory = { genes = genes, stats = { idle = 0 } }
  local quest, r = include("quest"), {}
  quest.see(obs())
  memory.quest.falls = { { map = 0, x = 500, y = 0, level = 30, times = 2 }, { map = 0, x = 900, y = 0, level = 30, times = 1 } }
  r.reach = quest.reach(obs()) - 30
  local function within(d) return quest.fallen(obs(), { x = 500 + d, y = 0 }) end
  for d = 0, 200 do if within(d) then r.danger = d + 1 end end
  include("travel").beware(obs())
  for _, c in ipairs(kept_off or {}) do if c[1] == 500 then r.keep_off = c[3] elseif c[1] == 900 then r.keep_off_once = c[3] end end
  memory.quest.nerve, memory.quest.nerve_level = 0.5, 29
  quest.fought(obs(), true, 1)
  r.nerve = memory.quest.nerve - 0.02
  memory.quest.nerve, memory.quest.nerve_level = 1, 30
  quest.fought(obs(), false, 2)
  r.wary = memory.quest.nerve
  local function rests(hp, mana)
    memory.errands = nil
    return include("errands").rest(obs({ class = 8, health = hp, power = mana, tick = 5000 })) and true or memory.errands and memory.errands.resting ~= nil
  end
  for v = 100, 1, -1 do if not rests(v, 100) then r.rest_hp = v / 100 end end
  for v = 100, 1, -1 do if not rests(100, v) then r.rest_mana = v / 100 end end
  -- A player at 100 health against more and more of them: at what odds we no longer turn on them.
  for hp = 100, 400, 5 do
    memory.pvp = nil
    local foe = { guid = "e", is_player = true, hostile = true, level = 30, health = hp, max_health = 100, distance = 5, x = 5, y = 0, z = 0, targeting_me = false, npc_flags = 0, unit_flags = 0, dynamic_flags = 0 }
    pcall(include("pvp").step, obs({ units = { foe } }), function() return "going" end)      -- (only whom it turns on: the fight itself is not looked at)
    if memory.pvp and memory.pvp.foe == "e" then r.courage = hp end
  end
  r.days = include("days").likes(GUID)
  return r
end
local r = read(nil)
expect(r.reach == 3 and r.danger == 90 and r.keep_off == 60 and r.keep_off_once == 40, "without genes: three levels, 90 yards, 60 and 40", table.concat({ r.reach, r.danger, tostring(r.keep_off), tostring(r.keep_off_once) }, " "))
expect(near(r.nerve, 0.9) and near(r.wary, 0.88), "nerve 0.9 and 0.88", r.nerve .. " " .. r.wary)
expect(r.rest_hp == 0.8 and r.rest_mana == 0.6, "rests below 80% health, 60% mana", tostring(r.rest_hp) .. " " .. tostring(r.rest_mana))
expect(r.days == include("days").temperament(GUID), "its days: its temperament")
local h = read({ reach = 1, danger = 120, keep_off = 90, nerve = 1.05, wary = 0.8, rest_hp = 0.65, rest_mana = 0.45, courage = 1.9, bg = 0.62, stretch = 24, matches = 3 })
expect(h.reach == 1 and h.danger == 120 and h.keep_off == 90 and h.keep_off_once == 60, "an heir: its own reach and distances", table.concat({ h.reach, h.danger, tostring(h.keep_off), tostring(h.keep_off_once) }, " "))
expect(near(h.nerve, 1.05) and near(h.wary, 0.8), "its own nerve", h.nerve .. " " .. h.wary)
expect(h.rest_hp == 0.65 and h.rest_mana == 0.45, "its own rests", tostring(h.rest_hp) .. " " .. tostring(h.rest_mana))
expect(r.courage and h.courage and h.courage > r.courage, "its own courage: worse odds taken", tostring(r.courage) .. " " .. tostring(h.courage))
expect(h.days.bg == 0.62 and h.days.quest[1] == 12 and h.days.quest[2] == 24 and h.days.matches[1] == 1 and h.days.matches[2] == 3 and h.days.name == "duelist",
       "its own days, named after the nearest temperament", h.days.name)
-- Beyond any number we play by today: it rests late, and the rest goes on until there.
h = read({ rest_hp = 0.97, rest_mana = 0.93, nerve = 1.4, wary = 0.5 })
expect(h.rest_hp == 0.97 and h.rest_mana == 0.93, "an heir that rests at 97%: begun there, and not over at once", tostring(h.rest_hp) .. " " .. tostring(h.rest_mana))
expect(near(h.nerve, 1.38), "nerve above our highest: a win does not lower it", h.nerve + 0.02)
memory.quest.nerve, memory.quest.nerve_level = 0.4, 30
include("quest").fought(obs(), false, 2)
expect(memory.quest.nerve <= 0.4, "nerve below our least: a loss does not raise it", memory.quest.nerve)
memory.genes = nil
memory.quest.nerve = 0.7
include("quest").fought(obs(), false, 2)
expect(near(memory.quest.nerve, 0.65), "without genes: as before", memory.quest.nerve)
if bad > 0 then error(bad .. " wrong") end
