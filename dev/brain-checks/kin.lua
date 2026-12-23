-- Siblings' deadly quests and dreaded creatures (world/quest.lua): written to
-- the small shared kept file beside rally's key, read from it first, one
-- sibling a tick; on a build without the shared file, the whole kept file.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local function setup(shared_build)
  inc, memory = {}, {}
  local files, shared, reads = {}, { dunbel = { rally = { calls = 1 } } }, { kept = 0, shared = 0 }
  files.dunsyn = { quest = { fatal = { [891] = { level = 20, times = 2 } }, dread = { [111] = { name = "Big", level = 30 } } } }
  shared.dungor = { quest = { fatal = { [891] = { level = 21, times = 2 } }, dread = {} } }
  wb = { name = "Dunbel", log = function() end,
         keep = function(t) files.dunbel = t end,
         kept = function(n) reads.kept = reads.kept + 1 return files[(n or "Dunbel"):lower()] end }
  if shared_build then
    wb.keep_shared = function(t) shared.dunbel = t end
    wb.kept_shared = function(n) reads.shared = reads.shared + 1 return shared[(n or "Dunbel"):lower()] end
  end
  include("errands").family = { "Dunbel", "Dunsyn", "Dungor" }
  return files, shared, reads
end

local files, shared, reads = setup(true)
local quest = include("quest")
memory.quest = nil
quest.save({ tick = 1000, level = 17, map = 0, x = 0, y = 0, z = 0 })
local q = memory.quest
q.fatal = { [42] = { level = 17, times = 2 } }
q.kept_at = nil
quest.save({ tick = 2000, level = 17, map = 0, x = 0, y = 0, z = 0 })
expect(shared.dunbel and shared.dunbel.quest and shared.dunbel.quest.fatal[42], "fatal quests written to the shared file")
expect(shared.dunbel.rally and shared.dunbel.rally.calls == 1, "rally's key there kept")
expect(files.dunbel.quest.fatal[42], "and still in the whole kept file")

local before = reads.kept + reads.shared
quest.dread({ tick = 3000, level = 17 })
expect(reads.kept + reads.shared - before <= 2, "one sibling a tick", reads.kept + reads.shared - before)
for t = 3001, 3005 do quest.dread({ tick = t, level = 17 }) end
local fatal = q.kin and q.kin.fatal or {}
expect(fatal[891] == 25, "two siblings dead on 891: four levels more than the highest", fatal[891])
expect(quest.dread({ tick = 3006, level = 17 })[111], "a sibling's dread from its whole file when it has no shared one")

files, shared, reads = setup(false)
quest = include("quest")
quest.save({ tick = 1000, level = 17, map = 0, x = 0, y = 0, z = 0 })
expect(shared.dunbel.quest == nil, "no shared file on an old build")
for t = 3000, 3005 do quest.dread({ tick = t, level = 17 }) end
expect(reads.shared == 0 and memory.quest.kin.fatal[891] == 20, "read from whole kept files on an old build", memory.quest.kin.fatal[891])

if bad > 0 then error(bad .. " wrong") end
