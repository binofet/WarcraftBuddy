-- The taming chain's rod (Thrall, 24 Dec: Fentok pressed it 164 times in
-- three hours; the server answered 64, mounted, and 7, a pet out). Pressed
-- on foot only; each refusal said once per beast; three of one reason stop
-- the rod; a hunter who knows Tame Beast does not use it, and class_trip
-- counts Tame Beast as everything the chain gives.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local mounted, book, presses, used, said, dismounts = true, {}, {}, {}, {}, 0
wb = setmetatable({ name = "Toltok", log = function(s) said[#said + 1] = s end,
  mounted = function() return mounted end, dismount = function() dismounts = dismounts + 1 mounted = false return true end,
  spellbook = function() return book end,
  spell = function(id) return id == 19674 and { name = "Tame Large Crag Boar" } or nil end,
  items = function() return { { entry = 15908, name = "Taming Rod", use_spell = 19674, guid = "rod", count = 1, worn = false, bag = 0, slot = 1 } } end,
  item = function() return { name = "Taming Rod", use_spell = 19674 } end,
  use_item = function(item, target) used[#used + 1] = target return true end },
  { __index = function() return function() end end })
local quest = include("quest")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(t, boar)
  return { guid = "me", class = 3, level = 35, map = 0, x = 0, y = 0, z = 0, tick = t, moving = false, in_combat = false,
           quests = { { id = 6085, complete = false, objectives = {} } }, items = wb.items(), presses = presses,
           units = { { guid = boar or "boar1", name = "Large Crag Boar", entry = 1125, dead = false, is_player = false, health = 100, max_health = 100,
                       x = 10, y = 0, z = 0, distance = 10 } } }
end
local go = function() return "going" end

-- Mounted beside the beast: off the mount first, the press on the next tick.
quest.use_rod(obs(1), go)
expect(dismounts == 1 and #used == 0, "mounted: dismounts, no press yet", dismounts .. "/" .. #used)
quest.use_rod(obs(2), go)
expect(#used == 1 and used[1] == "boar1", "on foot the next tick: the rod on the boar", #used)

-- Refused (reason 7): said once for that beast; three refusals stop the rod.
presses[1] = { id = 1, spell = 19674, stage = "failed", reason = 7, reason_name = "ALREADY_HAVE_SUMMON" }
quest.use_rod(obs(300, "boar2"), go)
quest.use_rod(obs(301, "boar2"), go)
local n = 0
for _, s in ipairs(said) do if s:find("refused on Large Crag Boar: server reason 7", 1, true) then n = n + 1 end end
expect(n == 1, "a refusal is said once", n)
table.insert(presses, 1, { id = 2, spell = 19674, stage = "failed", reason = 7 })
quest.use_rod(obs(600, "boar3"), go)
table.insert(presses, 1, { id = 3, spell = 19674, stage = "failed", reason = 7 })
local before = #used
quest.use_rod(obs(900, "boar4"), go)
quest.use_rod(obs(901, "boar4"), go)
local stopped = false
for _, s in ipairs(said) do if s:find("refused three times for reason 7", 1, true) then stopped = true end end
expect(stopped and #used == before, "three refusals for reason 7: said, and no more beasts", tostring(stopped) .. " " .. (#used - before))

-- A hunter who knows Tame Beast leaves the rod alone.
memory, presses, used, mounted = {}, {}, {}, false
book = { { id = 1515, name = "Tame Beast" } }
quest.use_rod(obs(1000), go)
quest.use_rod(obs(1001), go)
expect(#used == 0, "knows Tame Beast: the rod is not used", #used)

-- class_trip: Tame Beast known counts for both hunter wants.
local ct = include("class_trip")
expect(ct.GIVES[1579] and ct.GIVES[1579][1] == 1515, "Tame Beast's teach is met by Tame Beast")
local met = {}
for _, id in ipairs(ct.GIVES[5300] or {}) do met[id] = true end
expect(met[982] and met[6991] and not met[1515], "Beast Training, gone from 3.3.5, is met by Revive Pet or Feed Pet, not by Tame Beast")
-- A beast never seen, far off: by the table to its nearest spawn (Mertok
-- held 6084 for hours far from the leopards); one in ground over us is not
-- walked to.
do
  memory, presses, used, mounted, book, said = {}, {}, {}, false, {}, {}
  local went
  local walk = function(o, place) went = place return "going" end
  wb.spell = function(id) return id == 19674 and { name = "Tame Snow Leopard" } or nil end
  wb.spawns = function(entry) return entry == 1201 and { { x = 3000, y = 0, z = 5 }, { x = 900, y = 0, z = 5 } } or {} end
  wb.ground_levels = function(map, x) return 0, x == 900 and 60 or 8 end
  local far = obs(2000) far.units = {}
  expect(quest.use_rod(far, walk) == true and went and went.x == 3000, "no leopard seen: walks to the nearest spawn not in hot ground", went and went.x)
  local ok = false
  for _, l in ipairs(said) do if l:find("to tame a Snow Leopard: the nearest at 3000 0", 1, true) then ok = true end end
  expect(ok, "said once where")
  expect(quest.TAMED["Nightsaber Stalker"] == 2043 and quest.TAMED["Mistbat"] == 16353 and quest.TAMED["Swoop"] == 2970, "the table covers the other races")
end
if bad > 0 then error(bad .. " wrong") end
