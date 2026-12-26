-- What becomes of a boss's body is in the log (dungeon/boss_body.lua).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said
wb = setmetatable({ name = "Baxhil", log = function(t) said[#said + 1] = t end, spellbook = function() return {} end, spell_count = function() return 0 end }, { __index = function() return function() return nil end end })
memory = {}
local M = include("boss_body")
local HERE = { stops = { { boss = 6243, name = "Gelihast" } } }
local function look(t, o)
  local units = {}
  if not o.gone then units[1] = { guid = "f1", entry = o.entry or 6243, dead = not o.alive, lootable = o.ours, distance = o.far or 8, x = 8, y = 0, z = 0 } end
  if o.guard then units[2] = { guid = "f2", entry = 1, name = "Myrmidon", hostile = true, dead = false, health = 500, max_health = 500, level = 25, unit_flags = 0, faction = 16, distance = 14, x = 14, y = 0, z = 0 } end
  M.look({ tick = t, guid = "me", units = units, free_slots = o.free or 9, in_combat = false, quests = {}, x = 0, y = 0, z = 0 }, HERE)
end
local function all() return table.concat(said, " | ") end
local function has(t) return string.find(all(), t, 1, true) ~= nil end
said, memory = {}, {} look(1, { alive = true }) look(2, { entry = 99, ours = true }) look(3, { gone = true })
expect(#said == 0, "alive, or no boss: nothing said", all())
said, memory = {}, {} look(1, { ours = true }) look(2, { ours = true }) look(3, {}) look(4, {}) look(5, { gone = true })
expect(#said == 2 and has("ours to open, 8 yards off") and has("opened, nothing left"), "ours, then opened: each said once", all())
said, memory = {}, {} look(1, { ours = true, guard = true }) look(2, { gone = true })
expect(has("left closed: somebody living within twenty yards"), "left beside one living: said why", all())
said, memory = {}, {} look(1, { ours = true, free = 0 }) look(2, { gone = true })
expect(has("left closed: no free place"), "bags full: said why", all())
said, memory = {}, {} look(1, {}) look(2, { gone = true })
expect(#said == 1 and has("never ours to open"), "another's turn: said", all())
said, memory = {}, { boss_body = { f1 = "x", f3 = 7 }, looted = nil }
expect(pcall(look, 1, { ours = true }), "kept things of another shape: no error", "")
if bad > 0 then error("failed: " .. bad) end
