-- What rally.lua's directory costs: the big kept file of a name with nothing of ours is
-- read once by a process, the small one on every pass; and the roster is one table until
-- something in it changes, so that watch.lua can keep its order by it.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc = { combat = { fight = function() end }, travel = { to = function() return "going" end } }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local told = {}
local none = function() end
memory = {}
wb = setmetatable({ name = "def", log = none, tell = function(peer, text) told[#told + 1] = text return true end,
                    kept = function() return {} end, kept_shared = function() return {} end, kept_list = function() return {} end },
                  { __index = function() return none end })
local rally = assert(loadfile(BRAINS .. "/world/rally.lua"))()
rally.defends = true
local function obs(tick) return { tick = tick, guid = "def", race = 1, level = 32, map = 0, x = 100, y = 0, z = 0, health = 1000, max_health = 1000,
                                  dead = false, ghost = false, in_combat = false, units = {}, party = {}, auras = {} } end
local function offers() local n = 0 for _, t in ipairs(told) do if string.find(t, "^rally coming ") then n = n + 1 end end return n end
local big, small, bigs, smalls = {}, {}, {}, {}
rawset(wb, "kept_list", function() return { "none", "old", "late" } end)
rawset(wb, "kept", function(n) if n then bigs[n] = (bigs[n] or 0) + 1 end return n and big[n] or {} end)
rawset(wb, "kept_shared", function(n) if n then smalls[n] = (smalls[n] or 0) + 1 end return n and small[n] or {} end)
local mine
do memory.rally = nil rally.step(obs(1000)) end
local ORC = { faction = "horde", defends = true, town = "Innkeeper Shay" }
local MAN = { faction = "alliance", defends = true, town = "Innkeeper Shay" }
big.old = { rally = obs(1).race and (({ [1] = true, [3] = true, [4] = true, [7] = true, [11] = true })[obs(1).race] and MAN or ORC) }
mine = big.old.rally
local tick = 10000
local function pass()
  tick = tick + 3000
  for i = 0, 8 do rally.step(obs(tick + i)) end
end
local function listed() local t = {} for _, r in ipairs(memory.rally.roster or {}) do t[r.name] = true end return t end
memory.rally = nil
rally.step(obs(tick))
pass()
expect(bigs.none == 1 and bigs.late == 1 and listed().old and not listed().none, "first pass: each looked up in the big file too", tostring(bigs.none))
pass() pass()
expect(bigs.none == 1 and bigs.late == 1, "later passes: a name with nothing not looked up there again", tostring(bigs.none))
expect((smalls.none or 0) >= 3, "but still in the small file", tostring(smalls.none))
expect(bigs.old >= 3 and listed().old, "one that publishes in the big file only is still read there", tostring(bigs.old))
small.late = { rally = mine }
pass()
expect(listed().late, "one that begins to publish is found")
-- The roster: one table until something in it changes.
rally.about = { town = "Innkeeper Shay", keen = true }
local a = rally.roster(obs(1))
expect(a == rally.roster(obs(2)) and #a == 3, "nothing changed: the same table", #a)
rally.about = { town = "Innkeeper Shay", keen = false }
local b = rally.roster(obs(3))
expect(b ~= a and b[#b].keen == false, "our keenness changed: a new one")
rally.about = { town = "Innkeeper Adegwa", keen = false }
expect(rally.roster(obs(4))[3].town == "Innkeeper Adegwa", "our town changed: a new one")
local c = rally.roster(obs(4))
pass()
expect(rally.roster(obs(5)) ~= c, "after a pass: a new one")
if bad > 0 then error(bad .. " wrong") end
