-- A raid's five with full bags (room.lua, M.rolls): what one of us needs is rolled for all
-- the same, and the last free slot is kept for it. (Uther, Stratholme, 2026-12-27 05:15.)
local bad = 0
local modules = { keep = { keep = function() return false end }, wanted = { by_quests = function() return {} end } }
function include(n) return modules[n] end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local GREEN, BLUE, NEW = 10, 20, 30           -- NEW: not described yet
local mine, passed, gone
local function run(free, rolls, o)
  o = o or {}
  passed, gone = {}, {}
  memory = { rolls = {}, rolls_held = o.held }
  for _, r in ipairs(rolls) do memory.rolls[#memory.rolls + 1] = { item = r, source = "f1", slot = 0, mask = o.mask or 7 } end
  wb = { log = function() end, item = function(e) if e >= NEW then return nil end return { quality = e >= BLUE and 3 or e >= GREEN and 2 or 0, class = 7 } end,
         destroy = function(g) gone[#gone + 1] = g end }
  local room, voted = assert(loadfile(BRAINS .. "/dungeon/room.lua"))(), {}
  for t = 1, o.ticks or 1 do
    room.rolls({ tick = t, free_slots = free, units = {}, in_combat = false, dead = false, ghost = false }, o.items or {}, function() return false end,
               function(r) passed[#passed + 1] = r.item end, function(_, e) return mine[e] == true end)
    for _, r in ipairs(memory.rolls) do voted[#voted + 1] = r.item end
    memory.rolls = {}
  end
  return table.concat(voted, " ") .. " / passed " .. table.concat(passed, " ")
end
mine = { [11] = true, [21] = true }
local got = run(2, { 10, 11 })
expect(got == "11 / passed 10", "two slots, two greens: the one we need is rolled for, the other passed on", got)
got = run(0, { 11 })
expect(got == "11 / passed ", "no slot at all: what we need is rolled for", got)
got = run(0, { 21 }, { ticks = 100 })
expect(got == "21 / passed ", "a blue we need, no slot: rolled for at once, once", got)
got = run(0, { 11 }, { ticks = 4, items = { { guid = "claw", entry = 1, quality = 0, sell_price = 5, count = 1 } } })
expect(gone[1] == "claw", "and room is made for it", table.concat(gone, " "))
got = run(1, { 20 }, { ticks = 60 })
expect(got == " / passed ", "one slot, a blue of no use to us: it waits for a second slot", got)
got = run(1, { 20 }, { ticks = 100 })
expect(got == " / passed 20", "and is passed on after its twenty seconds", got)
got = run(2, { 20 })
expect(got == "20 / passed ", "two slots: a blue is rolled for as before", got)
got = run(2, { 20, 21 })
expect(got == "20 21 / passed ", "a blue for greed and one we need, two slots: both", got)
got = run(5, { 10, 20 })
expect(got == "10 20 / passed ", "five slots: everything as before", got)
got = run(2, { 11 }, { mask = 5 })
expect(got == " / passed 11", "need not on offer to us: as any other green", got)
got = run(1, { 30 }, { ticks = 60 })
expect(got == " / passed ", "not described yet: waited for", got)
if bad > 0 then error("failed: " .. bad) end
