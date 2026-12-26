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

-- The kept file stays small (Thrall, 24 Dec: givers were half of 84 MB of
-- kept files): whole yards, every giver with something for us, and of the
-- rest the sixty nearest on this map.
do
  local files2 = setup(true)
  memory.quest = nil
  quest.save({ tick = 5000, level = 17, map = 0, x = 0, y = 0, z = 0 })
  local q2 = memory.quest
  q2.givers = {}
  for i = 1, 150 do q2.givers[i] = { map = 0, x = i * 10 + 0.3203125, y = 0.597999572754, z = 56.597999572754, mark = "none", name = "Idle " .. i } end
  for i = 201, 220 do q2.givers[i] = { map = 0, x = 9000.25, y = 0, z = 1, mark = "offer", name = "Giver " .. i } end
  for i = 301, 330 do q2.givers[i] = { map = 1, x = 5, y = 5, z = 1, mark = "none", name = "Elsewhere " .. i } end
  q2.falls = { { map = 0, x = -8240.9716796875, y = -499.53161621094, z = 12.5, level = 5, times = 2 } }
  q2.kept_at = nil
  quest.save({ tick = 6000, level = 17, map = 0, x = 0, y = 0, z = 0 })
  local g = files2.dunbel and files2.dunbel.quest and files2.dunbel.quest.givers or {}
  local n, whole = 0, true
  for _, v in pairs(g) do n = n + 1 if v.x ~= math.floor(v.x) or v.y ~= math.floor(v.y) or v.z ~= math.floor(v.z) then whole = false end end
  expect(n == 80, "kept: the twenty givers with an offer and the sixty nearest of the rest", n)
  expect(g[201] and g[1] and g[60] and not g[61] and not g[301], "the far offer kept, the 61st idle one and another map's left out")
  expect(whole and g[1].x == 10 and g[1].name == "Idle 1", "in whole yards, the name kept", g[1] and g[1].x)
  local f = files2.dunbel.quest.falls[1]
  expect(f and f.x == -8241 and f.y == -500 and f.times == 2, "a fall in whole yards", f and f.x)
  local live = 0
  for _ in pairs(q2.givers) do live = live + 1 end
  expect(live == 200 and q2.givers[1].x ~= 10, "what is in memory is left as it was", live)
end
if bad > 0 then error(bad .. " wrong") end
