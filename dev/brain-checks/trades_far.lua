-- A path set by hand walks far for a first lesson (Malfurion, 25 Dec): Sorbel,
-- set "trade alchemist" at Southshore, never set out in thirteen hours, the
-- nearest teachers of her side 2,900 and 4,100 yd off and only 700 looked at.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local kept, logs, asked, titles = {}, {}, 0, true
local TEACHERS = {
  { entry = 10, x = -2000, y = 0, z = 0, name = "Herb Teacher", subname = "Herbalism Trainer" },
  { entry = 13, x = -2500, y = 0, z = 0, name = "Second Teacher", subname = "Herbalism Trainer" },
  { entry = 14, x = -2700, y = 0, z = 0, name = "Third Teacher", subname = "Herbalism Trainer" },
  { entry = 11, x = -2100, y = 0, z = 0, name = "Helene Peltskinner", subname = "Skinning Trainer" },
}
local by = {}
for _, r in ipairs(TEACHERS) do by[r.entry] = r end
wb = setmetatable({ log = function(s) logs[#logs + 1] = s end, spell_count = function() return 1 end,
  spellbook = function() return {} end, skills = function() return {} end, kept = function() return kept end, keep = function(k) kept = k end,
  services = function() asked = asked + 1 return TEACHERS end, sellers = function() return {} end,
  creature = function(e) return titles and by[e] and { subname = by[e].subname } or nil end,
  creature_name = function(e) return by[e] and by[e].name end, item = function() return { buy_price = 50 } end },
  { __index = function() return function() end end })
local travel, errands, trades = include("travel"), include("errands"), include("trades")
local how = "going"
travel.to = function() return how end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function said(t) local n = 0 for _, l in ipairs(logs) do if l:find(t, 1, true) then n = n + 1 end end return n end
local function step(t, o)
  local r = { tick = t, level = 37, race = 1, class = 5, money = 7725, free_slots = 28, items = {}, units = {}, auras = {}, party = {}, map = 0, x = 0, y = 0, z = 0 }
  for k, v in pairs(o or {}) do r[k] = v end
  trades.step(r, 900)
  return memory.trades.job
end
local function fresh() memory, logs, how = {}, {}, "going" end

expect(not step(40), "no path set: skinning is not walked 2,100 yd for", said("trade:"))
trades.input("trade alchemist")
fresh()
local j = step(80)
expect(j and j.entry == 10 and said("Herb Teacher, 2000 yd") == 1, "a path set: off to the teacher 2,000 yd away", logs[1])
expect(step(80 + 9000) ~= nil, "still under way after 37 minutes", logs[#logs])
expect(not step(80 + 9601) and said("took too long") == 1, "given up after forty", logs[#logs])
expect(not step(80 + 9640) and step(24120), "and not again for an hour", "")

fresh()
how = "stuck"
step(40) step(80) step(120)
expect(said("cannot get there") == 3 and said("Third Teacher") == 1, "no way there at once: the next nearest, three in all", said("cannot get there"))
fresh()
expect(not step(40, { party = { {} } }) and not step(600, { auras = { { spell = 15007 } } }) and not step(1120, { map = 529 }), "not from a party, sick or in a battleground", "")
memory.rally = { call = {} }
expect(not step(1640), "nor with a rally call open", "")
memory.rally = nil
expect(step(2160) ~= nil, "once free: off", "")

fresh()
errands.closed = function() return true end
asked = 0
for t = 40, 4800, 40 do step(t) end
expect(not memory.trades.job and said("no teacher of Herb Gathering") == 1 and said("Herb Teacher, 2000 yd") == 1, "none open to us: said once, the nearest named", table.concat(logs, "; "))
expect(asked <= 20, "and looked for no oftener than every two minutes, for two crafts", asked)
errands.closed = nil
fresh()
titles = false
step(40)
expect(#logs == 0, "titles still to come: nothing is claimed", logs[1])
titles = true

fresh()
memory.errands = { broken = true }
step(40) step(80)
expect(said("waits: gear to mend") == 1, "what holds it back is said once", said("waits"))
memory.errands = nil
step(120, { free_slots = 0 }) step(160, { money = 20 })
expect(said("no free bag slot") == 1 and said("too little money") == 1, "each cause by its name", table.concat(logs, "; "))
-- Sick, or under half health, on the way: it waits, and goes on after.
fresh()
local walked = 0
travel.to = function() walked = walked + 1 return how end
step(40)
walked = 0
step(44, { health = 40, max_health = 100 }) step(48, { auras = { { spell = 15007 } } })
expect(walked == 0 and memory.trades.job ~= nil, "hurt or sick on the way: no step further, the trip kept", walked)
step(52, { health = 80, max_health = 100 })
expect(walked == 1, "well again: on", walked)
-- Dead on the way: the trip ends, the place is remembered, no other for an hour.
local function see(t, o)
  local r = { tick = t, level = 37, race = 1, class = 5, money = 7725, free_slots = 28, items = {}, units = {}, objects = {}, auras = {}, party = {}, quests = {}, errands = {},
              health = 0, max_health = 100, map = 0, x = -500, y = 0, z = 0, dead = true }
  for k, v in pairs(o or {}) do r[k] = v end
  errands.see(r)
end
see(56, { map = 529 })
expect(memory.trades.job ~= nil, "a death in a battleground is not one on the way", "")
see(60) see(61)
local deaths = memory.errands.way_deaths or {}
expect(not memory.trades.job and #deaths == 1 and deaths[1].x == -500 and said("died on the way to Herb Teacher, 1500 yd short") == 1, "dead on the way: the trip ends, the place remembered once", #deaths)
expect(not step(600) and not step(14000) and step(14480) ~= nil, "and no other for an hour", "")
-- Memory of an earlier version, a job under way: goes on, with its old limit.
fresh()
memory.trades = { want = {}, keep = {}, later = {}, job = { craft = "Herb Gathering", lesson = "Apprentice Herbalist", need = "learn", entry = 10, at = { map = 0, x = -2000, y = 0, z = 0 }, since = 40 } }
expect(step(80) ~= nil and not step(2100), "an old store: its job goes on, its eight minutes hold", "")
if bad > 0 then error(bad .. " wrong", 0) end
