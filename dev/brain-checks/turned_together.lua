-- Who turned on us together is remembered by kind and place, and counted whole the
-- next time. Nordan, Stratholme, 2026-12-27 08:58:02: counted five, seven came at once.
local inc, SEEN = {}, {}
function include(n)
  if n == "turned_seen" then return SEEN end
  if n == "risen_seen" then return "" end   -- what gets up out of them is counted apart (risen.lua, its own check)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local kept, said, FULL
local function fresh(keep)   -- the client begun anew: only the kept file is left
  for k in pairs(inc) do inc[k] = nil end
  memory, said, kept = {}, {}, keep
  wb = { log = function(s) said[#said + 1] = s end, kept = function() return kept end,
         keep = function(k) if FULL and k.turned then error("wb.keep: over 262144 bytes") end kept = k return true end }
  return include("field"), include("turned")
end
local say = function(_, s) said[#said + 1] = s end
local function foe(guid, entry, x, y, extra)
  local u = { guid = guid, entry = entry, hostile = true, dead = false, health = 900, max_health = 900, x = x, y = y, z = 0, distance = math.sqrt(x * x + y * y), level = 58, unit_flags = 0 }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
-- Seven as they stood that morning, the last two eighteen yards from the next.
local function seven() return { foe("a", 10390, 30, 0), foe("b", 10390, 34, 4), foe("c", 10391, 38, 0), foe("d", 10381, 40, 6), foe("e", 10382, 44, 2), foe("f", 10382, 62, 2), foe("g", 10391, 64, 5) } end
local function look(units, tick) return { map = 329, tick = tick or 1, time = (tick or 1) / 4, units = units, x = 0, y = 0, z = 0 } end
local function pull(T, units, came, later)
  T.track(look(units, 1), say)
  memory.fighting = 1
  for t = 5, 20 do
    local foes = {}
    for _, u in ipairs(units) do
      if came[u.guid] or (later and later[u.guid] and t / 4 - 1 >= later[u.guid]) then u.unit_flags, u.x = 0x80000, u.x - 1 foes[#foes + 1] = u end
    end
    T.track(look(units, t), say)
    T.fight(look(units, t), foes, say)
  end
  memory.fighting = nil
  T.track(look(units, 30), say)
end
local ALL = { a = true, b = true, c = true, d = true, e = true, f = true, g = true }
local function rest(units, n) local r = {} for i = n, #units do r[#r + 1] = units[i] end return r end

local F, T = fresh()
local u = seven()
local n, own, near = F.expect(look(u), { u[1], u[2], u[3], u[4], u[5] }, rest(u, 6))
expect(n == 5 and own == 5 and near == 0, "never seen to turn: by distance, as before", n)
pull(T, seven(), ALL)
n, own, near = F.expect(look(u), { u[1], u[2], u[3], u[4], u[5] }, rest(u, 6))
expect(n == 7 and own == 5 and near == 2, "seen once: all seven counted", n)
local told = 0
for _, s in ipairs(said) do if string.find(s, "7 turned on us together: remembered", 1, true) then told = told + 1 end end
expect(told == 1, "said once", told)
local before = kept.turned["329"]
pull(T, seven(), ALL)
expect(kept.turned["329"] == before, "the same group again: not kept twice", #kept.turned["329"])
kept.other = { 1 }
local mine = kept
F, T = fresh(mine)
n = F.expect(look(u), { u[1] }, rest(u, 2))
expect(n == 7, "and after a restart, from the kept file", n)
pull(T, { foe("z", 77, 5, 5) }, { z = true })
expect(type(kept.other) == "table", "what others keep stays")

-- The group from the recordings.
SEEN[329] = "10390 30 0 0 10382 62 2 0;\n"
F, T = fresh()
n, own, near = F.expect(look(u), { u[1] }, rest(u, 2))
expect(n == 2 and near == 1, "a group of the recordings: those of it, not all within fifteen yards", n)
local moved = seven()
moved[6].x = 80
n = F.expect(look(moved), { moved[1] }, rest(moved, 2))
expect(n == 1, "one of it gone from its place: not counted", n)
moved = seven() moved[6].dead = true
n = F.expect(look(moved), { moved[1] }, rest(moved, 2))
expect(n == 1, "a dead one is not counted", n)
SEEN[329] = nil

-- One that came by itself says so too: the one ten steps off is no part of it.
F, T = fresh()
local two = { foe("a", 10405, 20, 0), foe("b", 10405, 33, 0) }
pull(T, two, { a = true })
two = { foe("a", 10405, 20, 0), foe("b", 10405, 33, 0) }
n = F.expect(look(two), { two[1] }, { two[2] })
expect(n == 1, "seen to come alone: counted alone", n)

-- Those it calls two seconds later belong to it; one that joins at four does not; nor one nobody saw standing.
F, T = fresh()
local five = seven()
pull(T, five, { a = true }, { f = 2, g = 4 })
u = seven()
n, own, near = F.expect(look(u), { u[1] }, rest(u, 2))
expect(n == 2 and near == 1, "called two seconds later: of the group; at four seconds: not", n)
F, T = fresh()
T.track(look({ foe("a", 10390, 30, 0) }, 1), say)
memory.fighting = 1
T.fight(look({}, 5), { foe("a", 10390, 30, 0), foe("s", 510, 31, 0) }, say)
memory.fighting = nil
T.track(look({}, 6), say)
expect(kept and kept.turned["329"] == "10390 30 0 0;", "a fight over within a second counts; one summoned in it does not", kept and kept.turned["329"])

-- A full file: the others' things stay, and it is said.
F, T = fresh({ other = { 1 } })
FULL = true
local ok, why = pcall(pull, T, seven(), ALL)
FULL = nil
expect(ok and type(kept.other) == "table" and kept.turned == nil, "the file is full: no error, the others' things kept", why)
expect(string.find(said[#said] or "", "no longer kept", 1, true) ~= nil, "and said", said[#said])
F, T = fresh({ turned = "of another shape" })
ok, why = pcall(pull, T, seven(), ALL)
expect(ok, "a kept value of another shape: no error", why)
F, T = fresh({ turned = { ["329"] = 7 } })
ok, why = pcall(function() pull(T, seven(), ALL) return F.expect(look(seven()), { seven()[1] }, {}) end)
expect(ok, "nor inside it", why)

-- The data itself: every line is whole, and it can be read.
local data, groups, odd = assert(loadfile(BRAINS .. "/dungeon/turned_seen.lua"))(), 0, 0
for map, text in pairs(data) do
  for line in string.gmatch(text, "[^;]+") do
    local k = 0
    for _ in string.gmatch(line, "%-?%d+") do k = k + 1 end
    if k > 0 then groups = groups + 1 if k % 4 ~= 0 then odd = odd + 1 end end
  end
end
expect(groups > 0 and odd == 0, "the recordings' groups: four numbers to each", groups .. " " .. odd)
print(bad == 0 and "turned_together: all right" or "turned_together: " .. bad .. " wrong")
if bad > 0 then error("failed: " .. bad) end
