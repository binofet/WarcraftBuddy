-- A character set "trade alchemist" learns Herbalism and Alchemy, first rank
-- each, and no skinning (Malfurion, 24 Dec: Gildan, Gilfay and Gorfay brew
-- for the residents; both profession slots kept for it). The setting is kept
-- in wb.kept(), over a restart; "trade none" goes back to skinning.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local kept, skills = {}, {}
local TRAINERS = {
  { entry = 10, x = 100, y = 0, z = 0, name = "Herb Teacher", subname = "Herbalism Trainer" },
  { entry = 11, x = 120, y = 0, z = 0, name = "Helene Peltskinner", subname = "Skinning Trainer" },
  { entry = 12, x = 140, y = 0, z = 0, name = "Brew Teacher", subname = "Alchemy Trainer" },
}
local by = {}
for _, r in ipairs(TRAINERS) do by[r.entry] = r end
wb = setmetatable({ log = function() end, spell_count = function() return 1 end,
  spellbook = function() return {} end, skills = function() return skills end,
  kept = function() return kept end, keep = function(k) kept = k end,
  services = function() return TRAINERS end, sellers = function() return {} end,
  creature = function(e) return by[e] and { subname = by[e].subname } end,
  creature_name = function(e) return by[e] and by[e].name end,
  item = function() return { buy_price = 50 } end },
  { __index = function() return function() end end })
local trades = include("trades")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t) return { tick = t, level = 20, money = 5000, free_slots = 4, items = {}, units = {}, map = 0, x = 0, y = 0, z = 0 } end
local function job(t)
  memory.trades = memory.trades or {}
  memory.trades.job = nil
  trades.step(obs(t), 900)
  return memory.trades.job
end

expect(trades.path() == nil, "nothing set: no path (skinning)", trades.path())
local j = job(40)
expect(j and j.craft == "Skinning", "no path: skinning learned as before", j and j.craft)
expect(trades.input("trade alchemist") and trades.path() == "alchemist", "\"trade alchemist\": kept", kept.trades and kept.trades.path)
j = job(80)
expect(j and j.craft == "Herb Gathering" and j.entry == 10 and j.lesson == "Apprentice Herbalist", "an alchemist: Herbalism first, at a Herbalism Trainer", j and j.craft)
skills = { { id = 182, value = 1, max = 75 } }
j = job(120)
expect(j and j.craft == "Alchemy" and j.entry == 12, "Herbalism known by its skill line: Alchemy next", j and j.craft)
skills = { { id = 182, value = 1, max = 75 }, { id = 171, value = 1, max = 75 } }
j = job(160)
expect(not j, "both known: no lesson, and never skinning", j and j.craft)
memory = {}
expect(trades.path() == "alchemist", "kept over a restart (memory gone)", trades.path())
expect(not trades.input("trade jeweller") and trades.path() == "alchemist", "an unknown path: not ours, nothing changed", trades.path())
expect(trades.input("trade none") and trades.path() == nil, "\"trade none\": back to skinning", trades.path())
skills = {}
j = job(200)
expect(j and j.craft == "Skinning", "after \"trade none\": skinning again", j and j.craft)
if bad > 0 then error(bad .. " wrong", 0) end
