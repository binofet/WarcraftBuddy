-- What a kind of enemy leaves behind or calls is learned and counted before the pull.
-- Stratholme, our recordings of 26 and 27 December 2026: a Broken Cadaver out of nearly
-- every Mangled and every Ravaged one.
local inc, SEEN = {}, ""
function include(n)
  if n == "risen_seen" then return SEEN end
  if n == "turned_seen" then return {} end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local kept, said, FULL
local function fresh(keep)
  for k in pairs(inc) do inc[k] = nil end
  memory, said, kept = {}, {}, keep
  wb = { log = function(s) said[#said + 1] = s end, kept = function() return kept end,
         keep = function(k) if FULL then error("wb.keep: over 262144 bytes") end kept = k return true end }
  return include("field"), include("risen")
end
local say = function(_, s) said[#said + 1] = s end
local function foe(guid, entry, x, y, extra)
  local u = { guid = guid, entry = entry, name = "Kind " .. entry, hostile = true, dead = false, health = 900, max_health = 900, x = x, y = y, z = 0, distance = math.sqrt(x * x + y * y), level = 58, unit_flags = 0 }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
local function look(units, time) return { map = 329, tick = time * 4, time = time, units = units, x = 0, y = 0, z = 0 } end
-- Two cadavers stand; the fight; each falls and one gets up where it fell, `off` yards beside, in the fight `late` seconds after.
local function fight(R, off, late, more)
  local a, b = foe("a", 10382, 20, 0), foe("b", 10382, 24, 0)
  local units = { a, b }
  for i = 1, more or 0 do units[#units + 1] = foe("far" .. i, 7, 50, i) end
  R.track(look(units, 1), say)
  memory.fighting = 2
  local foes = { a, b }
  R.fight(look(units, 2), foes, say)
  a.x, b.x = 3, 4
  R.fight(look(units, 5), foes, say)
  a.dead = true
  local c = foe("c", 10383, 3 + off, 0)
  units[#units + 1] = c
  R.fight(look(units, 10), { b }, say)
  R.fight(look(units, 10 + late), { b, c }, say)
  b.dead = true
  local d = foe("d", 10383, 4, off)
  units[#units + 1] = d
  R.fight(look(units, 20), { c }, say)
  R.fight(look(units, 20 + late), { c, d }, say)
  memory.fighting = nil
  R.track(look(units, 30), say)
end
local function count(F) local p = { foe("x", 10382, 20, 0), foe("y", 10382, 24, 0) } return F.expect(look(p, 40), p, {}) end

local F, R = fresh()
expect(count(F) == 2, "never fought: those that stand", count(F))
fight(R, 0, 1)
local n, own, near, seen, rise = count(F)
expect(n == 4 and own == 2 and rise == 2, "one got up beside each: counted with them", n)
expect(string.find(table.concat(said, "|"), "rose or were called in this fight: 2 beside Kind 10382", 1, true) ~= nil, "and said", table.concat(said, "|"))
expect(kept and kept.risen == "10382 2 2;", "kept", kept and kept.risen)
kept.other = 1
F, R = fresh(kept)
expect(count(F) == 4 and kept.other == 1, "after a restart from the kept file", count(F))
fight(R, 0, 1)
expect(kept.risen == "10382 4 4;" and kept.other == 1, "and added to, what others keep stays", kept.risen)

F, R = fresh()
fight(R, 9, 1)
expect(count(F) == 2 and kept.risen == "10382 2 0;", "nine yards from any: no kind's own", kept.risen)
F, R = fresh()
fight(R, 0, 8)
expect(count(F) == 2, "in view eight seconds before it fights: it had stood there", count(F))
F, R = fresh()
fight(R, 0, 1, 24)
expect(count(F) == 2, "as many in view as we are told of: not learned from", count(F))

SEEN = "10382 537 543;\n10419 239 75;\n"
F, R = fresh()
expect(count(F) == 4, "from the recordings", count(F))
local one, three = { foe("x", 10419, 20, 0) }, { foe("x", 10419, 20, 0), foe("y", 10419, 21, 0), foe("z", 10419, 22, 0) }
expect(F.expect(look(one, 1), one, {}) == 1, "a third of them bring one: one alone, none", F.expect(look(one, 1), one, {}))
expect(F.expect(look(three, 1), three, {}) == 4, "three of them: one", F.expect(look(three, 1), three, {}))
memory.spots = { [F.spot(329, one[1])] = 6 }
expect(F.expect(look(one, 1), one, {}) == 6, "more once fought here: that number", F.expect(look(one, 1), one, {}))
SEEN = ""

F, R = fresh({ other = 1 })
FULL = true
local ok, why = pcall(fight, R, 0, 1)
FULL = nil
expect(ok and kept.other == 1 and kept.risen == nil, "the file is full: no error, the rest stays", why)
F, R = fresh({ risen = { 1 } })
ok, why = pcall(fight, R, 0, 1)
expect(ok, "a kept value of another shape: no error", why)

local lines, odd = 0, 0
local text = assert(loadfile(BRAINS .. "/dungeon/risen_seen.lua"))()
for line in string.gmatch(text, "[^\n]+") do lines = lines + 1 if not string.find(line, "^%d+ %d+ %d+;$") then odd = odd + 1 end end
expect(lines > 0 and odd == 0, "the recordings' kinds: three numbers to each", lines .. " " .. odd)
print(bad == 0 and "risen: all right" or "risen: " .. bad .. " wrong")
if bad > 0 then error("failed: " .. bad) end
