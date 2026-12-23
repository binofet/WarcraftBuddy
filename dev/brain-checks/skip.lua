-- A battleground skipped for a while ("skip Warsong Gulch 60"): another group's
-- test needs its bracket. world/resident.lua with stand-in fields and days.
local inc = {}
local seen
inc.arathi_play = { play = function() end, queue = function() end }
inc.warsong_play = { play = function() end, queue = function() end }
inc.days = setmetatable({ step = function(obs, fields) seen = fields return true end,
                          temperament = function() return { name = "soldier" } end },
                        { __index = function() return function() end end })
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
wb = setmetatable({ name = "Sordan", log = function(t) said[#said + 1] = t end }, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/world/resident.lua"))()

local function at(tick, map)
  return { tick = tick, time = tick / 4, guid = "0000000000000169", map = map, x = 0, y = 0, z = 0, race = 2,
           health = 834, max_health = 834, level = 32, class = 1, money = 0, free_slots = 12, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, quests = {}, objects = {}, in_combat = false, moving = false, dead = false, ghost = false }
end
local function names() local l = {} for _, f in ipairs(seen or {}) do l[#l + 1] = f.name end table.sort(l) return table.concat(l, ",") end

decide(at(100, 529))
expect(names() == "Arathi Basin,Warsong Gulch", "both fields open before any skip", names())
on_input("skip Warsong Gulch 60")
expect(memory.resident.skip and memory.resident.skip.till == 100 + 60 * 240, "the input sets a skip for 60 minutes from now", "")
decide(at(200, 529))
expect(names() == "Arathi Basin", "skipped: the days see only the other fields", names())
decide(at(201, 489))
expect(names() == "Arathi Basin,Warsong Gulch", "a match of the skipped field under way is still played out", names())
decide(at(100 + 60 * 240, 529))
expect(names() == "Arathi Basin,Warsong Gulch" and memory.resident.skip == nil, "after the hour it lifts by itself", names())
expect(said[#said] == "resident: Warsong Gulch open again", "and says so", said[#said])
on_input("skip Warsong Gulch 30")
on_input("skip none")
expect(memory.resident.skip == nil, "\"skip none\" lifts it at once", "")
expect(not pcall(on_input, "skip Alterac Valley 60") and not pcall(on_input, "skip Warsong Gulch"),
       "an unknown field, or no minutes, is refused", "")

if bad > 0 then error(bad .. " wrong") end
