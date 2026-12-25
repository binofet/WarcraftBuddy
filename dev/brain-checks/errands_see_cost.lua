-- errands.see runs every tick over every unit in view: its cost must grow
-- with the units, not with traders times units (Thrall, 24 Dec: the
-- newcomers' processes over a core; 57 traders among 284 units cost 110,000
-- instructions a tick, each trader walking every unit for enemies round it).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, name = "Zosdan",
  services = function() return {} end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end end
-- Each unit counts how often its "hostile" is read.
local reads = 0
local function unit(i, fields)
  local t = { guid = "u" .. i, entry = 100 + i, level = 10, dead = false, is_player = false, name = "Unit" .. i, x = i, y = 0, z = 0, distance = i }
  local hidden = { hostile = fields.hostile }
  fields.hostile = nil
  for k, v in pairs(fields) do t[k] = v end
  return setmetatable(t, { __index = function(_, k) if k == "hostile" then reads = reads + 1 end return hidden[k] end })
end
local function obs(tick, units)
  return { map = 0, x = 0, y = 0, z = 0, tick = tick, time = 90000 + tick / 4, level = 17, class = 1, race = 1, money = 100,
           objects = {}, items = {}, units = units, quests = {}, party = {}, auras = {}, free_slots = 10,
           health = 100, max_health = 100, power = 100, max_power = 100 }
end
-- Forty vendors, 160 others of ours, and no enemy: a town.
local town = {}
for i = 1, 200 do town[i] = unit(i, { hostile = false, npc_flags = i <= 40 and 128 or (i % 3) }) end
errands.see(obs(1001, town))
local m = memory.errands
expect(m.npcs[101] and m.npcs[101].sells and m.npcs[140] and not m.npcs[141], "forty vendors in view: all forty known, nobody else")
reads = 0
errands.see(obs(1002, town))
expect(reads <= 2 * #town, "a town of 200 with 40 traders: each unit's side read twice at most, not once a trader", reads)
-- A trader among three enemies is still no trader of ours; one with two is.
memory, said = {}, {}
local camp = { unit(1, { hostile = false, npc_flags = 128, x = 0, y = 0 }), unit(2, { hostile = false, npc_flags = 4224, x = 500, y = 0 }) }
for i = 3, 5 do camp[i] = unit(i, { hostile = true, npc_flags = 0, x = (i - 3) * 5, y = 10 }) end
for i = 6, 7 do camp[i] = unit(i, { hostile = true, npc_flags = 0, x = 500, y = (i - 5) * 8 }) end
errands.see(obs(2001, camp))
m = memory.errands
expect(m.npcs[101] and m.npcs[101].camp == true and has("stands among 3 enemies"), "a vendor among three enemies: not for errands", m.npcs[101] and m.npcs[101].camp)
expect(m.npcs[102] and not m.npcs[102].camp and m.npcs[102].mends and m.npcs[102].sells, "a smith with two enemies near: ours, mends and sells")
-- Flags under 16 (gossip, a quest giver) are no trader's: not looked at.
expect(m.npcs[103] == nil, "an enemy is no trader")
if bad > 0 then error(bad .. " wrong") end
