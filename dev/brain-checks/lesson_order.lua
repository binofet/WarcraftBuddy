-- The order of lessons (Thrall, 24 Dec): role buttons first (a warrior's
-- stances and Taunt) from the floor of a heal; a dear role lesson is saved
-- for; any other dear one no longer holds back the cheaper ones after it
-- (Zuldan and Vokdan, warriors of 33, saved for Heroic Strike at 14,000 c).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local TG = "F130000000000099"
local SPELLS = {
  [71] = { name = "Defensive Stance", effects = { 6 }, auras = { 17 } },
  [355] = { name = "Taunt", effects = { 114 }, auras = {} },
  [78] = { name = "Heroic Strike", effects = { 2 }, auras = {} },
  [772] = { name = "Rend", effects = { 6 }, auras = { 3 } },
  [6343] = { name = "Thunder Clap", effects = { 2 }, auras = {} },
}
local list, learned = {}, {}
wb = setmetatable({ log = function() end, name = "Zuldan",
  spell = function(id) return SPELLS[id] end,
  trainer_spells = function() return { npc = TG, spells = list } end,
  learn = function(id)
    learned[#learned + 1] = SPELLS[id].name
    for _, s in ipairs(list) do if s.spell == id then s.state = "known" end end
    return true
  end,
  creature_name = function() return "Sorek" end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, money)
  return { map = 1, x = 0, y = 0, z = 10, tick = t, level = 33, class = 1, money = money, objects = {}, items = {},
           units = { { guid = TG, entry = 3354, distance = 2, x = 1, y = 0, z = 10, npc_flags = 49 } },
           quests = {}, errands = {}, party = {}, auras = {}, free_slots = 10, health = 100, max_health = 100, power = 0, max_power = 100 }
end
local function visit(money, spells)
  learned, list = {}, spells
  memory = {}
  errands.see(obs(1, money))
  local m = memory.errands
  m.npcs[3354] = { entry = 3354, map = 1, x = 1, y = 0, z = 10, teaches = true, met = true }
  m.cool = {}
  m.job = { entry = 3354, name = "Sorek", wanted = { train = "strong" }, since = 1 }
  for t = 2, 300 do
    errands.step(obs(t, money), {}, 900)
    if not m.job then return m end
  end
  return m
end
local function a(id, cost) return { spell = id, cost = cost, level = 30, state = "available" } end
local function names() return table.concat(learned, ", ") end

-- Zuldan: 44 silver; Heroic Strike 14,000 c on the list before Rend and Thunder Clap.
local m = visit(4399, { a(78, 14000), a(772, 1000), a(6343, 1200) })
expect(names() == "Rend, Thunder Clap", "Heroic Strike out of reach: Rend and Thunder Clap bought, not held back", names())
expect(m.owed == 14000, "and Heroic Strike still saved for", m.owed)

-- Defensive Stance, unlisted, and Taunt: first, from a heal's floor.
visit(5000, { a(772, 1000), a(71, 1000), a(355, 1000) })
expect(learned[1] == "Defensive Stance" or learned[1] == "Taunt", "a stance or Taunt first", names())
expect(#learned == 3, "and all three bought with 50 silver (floor 1,089 c)", names())

-- A role lesson out of reach is saved for: nothing after it bought.
m = visit(3000, { a(71, 5000), a(772, 1000) })
expect(names() == "" and m.owed == 5000, "Defensive Stance out of reach: saved for, Rend waits", names() .. " owed " .. tostring(m.owed))

if bad > 0 then error(bad .. " wrong", 0) end
