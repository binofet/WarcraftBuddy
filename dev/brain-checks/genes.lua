-- What one life hands to the next (world/genes.lua): today's numbers for
-- generation 0, parents of the heir's own side drawn by chance, genes without a range that
-- still mean something, steps small or strong, and the same choice whenever it is made again.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
wb = setmetatable({}, { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local genes = include("genes")
local function guid(n) return string.format("%016x", n) end
local function same(a, b) for k, v in pairs(a) do if b[k] ~= v then return false end end for k in pairs(b) do if a[k] == nil then return false end end return true end

local g0 = genes.first(guid(561))
expect(g0.reach == 3 and g0.nerve == 0.9 and g0.wary == 0.88 and g0.danger == 90 and g0.keep_off == 60 and g0.rest_hp == 0.8 and g0.rest_mana == 0.6 and g0.courage == 1.4,
       "generation 0: today's numbers")
local t = include("days").temperament(guid(561))
expect(g0.bg == t.bg and g0.stretch == t.quest[2] and g0.matches == t.matches[2], "and its own temperament's days")

local function life(n, over)
  local l = { population = "lifecycle", life = { guid = guid(n), faction = "horde" },
              record = { played = 360000, level_from = 10, level = 20, xp_levels = n % 10, quests = n % 10, money = 100 * (n % 10), idle = 0,
                         deaths = { creature = 10 - n % 10, player = 0 }, matches = { played = 0, won = 0 } } }
  for k, v in pairs(over or {}) do if k == "played" then l.record.played = v else l.life[k] = v end end
  return l
end
local lives = {}
for n = 1, 40 do lives[n] = life(n) end
for n = 41, 80 do lives[n] = life(n, { faction = "alliance" }) end
for n = 81, 90 do lives[n] = life(n, { played = 3600 }) end
for n = 91, 95 do lives[n] = life(n, { operator = n < 94 or nil, converted = n >= 94 and 1798300000 or nil }) end
lives[96], lives[97] = { population = "stream" }, "nonsense"

local drawn, side, twins, stopped = {}, true, false, false
for h = 1000, 3999 do
  local p = genes.parents(lives, { guid = guid(h), faction = "horde" })
  for i = 1, 2 do
    local n = tonumber(p[i].life.guid, 16)
    if n > 40 and n <= 80 then side = false end
    if n > 90 then stopped = true end
    drawn[n] = (drawn[n] or 0) + 1
  end
  if p[1] == p[2] then twins = true end
end
expect(side, "both parents of the heir's own side")
expect(not stopped, "none stopped by hand")
expect(not twins, "two different parents")
-- 6,000 places for 50 lives: 120 each, give or take 11 (the root of it). Five times that is no chance.
local least, most = math.huge, 0
for n = 1, 90 do if n <= 40 or n > 80 then least, most = math.min(least, drawn[n] or 0), math.max(most, drawn[n] or 0) end end
expect(least > 65 and most < 175, "by chance alone, good, bad and young alike", least .. " to " .. most)
local p1, p2 = genes.parents(lives, { guid = guid(1234), faction = "horde" }), genes.parents(lives, { guid = guid(1234), faction = "horde" })
expect(p1[1] == p2[1] and p1[2] == p2[2], "asked again: the same two")
local none, why = genes.parents({ lives[1], lives[41] }, { guid = guid(7777), faction = "horde" })
expect(none == nil and why, "one life of its side: no parents", why)
expect(genes.parents({ lives[1], lives[2] }, { guid = guid(7777), faction = "horde" }), "two: enough")

-- What the fault finder looks at: each beside those of its own level now.
local two = { life(1), life(2), life(3) }
for _, l in ipairs(two) do l.record.level_from, l.record.level, l.record.xp_levels, l.record.quests, l.record.money, l.record.deaths = 34, 36, 2, 10, 500, { creature = 4 } end
two[3].record.level, two[3].record.xp_levels = 5, 40
local f, parts = genes.places(two)
expect(f[1] == 0.5 and f[2] == 0.5 and f[3] == nil, "two alike: even; one alone at its level: no place", tostring(f[1]) .. " " .. tostring(f[3]))
two[1].record.deaths, two[1].record.died_at = { creature = 4, player = 20 }, { ["529:9:10"] = 20, ["1:5:5"] = 4 }
f = genes.places(two)
expect(f[1] == 0.5, "deaths in a battleground do not count against a life", f[1])
two[1].record.deaths = { creature = 9 }
two[1].record.died_at = {}
f, parts = genes.places(two)
expect(f[1] < f[2] and parts[1].deaths == 0 and parts[2].deaths == 1, "who dies more stands lower", f[1])
-- Half its time in battlegrounds, and as good in the world the other half.
two[1].record.xp_levels, two[1].record.quests, two[1].record.money, two[1].record.deaths = 1, 5, 250, { creature = 2 }
two[1].record.field_minutes, two[1].record.field_before = two[1].record.played / 120, 0
f = genes.places(two)
expect(f[1] == 0.5, "hours in battlegrounds do not thin out what is done in the world", f[1])
two[1].record.field_minutes, two[1].record.field_before, two[1].record.matches.played = nil, nil, 60
expect(math.abs(genes.world_hours(two[1]) - (100 - 20.7)) < 1e-9, "matches from before their time was counted: by the mean length", genes.world_hours(two[1]))
two[1].record.matches.played = 100000
f = genes.places(two)
expect(f[1] == nil, "no hour in the world on record: no place", f[1])

-- Steps. The middle of many children is their parents' number; the spread is the step's.
local base = genes.first(guid(561))
local function lean(name, v) return name == "wary" or name == "rest_hp" or name == "rest_mana" or name == "bg" end
local function step_of(name, child, parent)
  if lean(name) then return math.log(child / (1 - child)) - math.log(parent / (1 - parent)) end
  return math.log(child / parent)
end
local N, sums, squares, cross, sound = 4000, {}, {}, {}, true
for h = 1, N do
  local m, own = genes.mix(base, base, guid(h * 7919), "strong"), {}
  for i, g in ipairs(genes.GENES) do
    local v = m[g[1]]
    if not v or v <= 0 or v ~= v or v == math.huge or (g[3] == "share" and v >= 1) then sound = false end
    own[i] = step_of(g[1], v, base[g[1]])
    sums[i], squares[i] = (sums[i] or 0) + own[i], (squares[i] or 0) + own[i] ^ 2
  end
  for i = 1, #own do for j = i + 1, #own do cross[i * 100 + j] = (cross[i * 100 + j] or 0) + own[i] * own[j] end end
end
expect(sound, "4,000 strong children: every gene still means something")
local off, wide, tied = 0, 0, 0
for i in ipairs(genes.GENES) do
  off = math.max(off, math.abs(sums[i] / N))
  wide = math.max(wide, math.abs(math.sqrt(squares[i] / N) - genes.STEPS.strong))
end
for k, v in pairs(cross) do
  local i, j = math.floor(k / 100), k % 100
  tied = math.max(tied, math.abs(v / math.sqrt(squares[i] * squares[j])))
end
-- By chance: 0.5 / sqrt(4000) = 0.008 for the middle, 0.006 for the spread, 0.016 for a tie. Five times each.
expect(off < 0.04, "no gene leans to one side", off)
expect(wide < 0.03, "and each spreads as wide as the step says", wide)
expect(tied < 0.08, "no two genes move together, so their effects can be told apart", tied)
local small, strong = genes.mix(base, base, guid(77), "small"), genes.mix(base, base, guid(77), "strong")
expect(math.abs(step_of("danger", strong.danger, 90) / step_of("danger", small.danger, 90) - genes.STEPS.strong / genes.STEPS.small) < 1e-6, "small and strong: the same child, nearer or farther")
expect(same(genes.mix(base, base, guid(77)), strong) and strong.step == genes.STEPS.strong, "unless told otherwise: strong, and it carries its step")
local down, kept_step = 0, true
for h = 1, 1000 do
  local s = genes.mix(strong, strong, guid(h * 31), "small").step
  if s < strong.step then down = down + 1 end
  if s == strong.step or s == genes.STEPS.small then kept_step = false end
end
expect(kept_step and down > 420 and down < 580, "a grandchild: its parents' step, a little more or less, whatever is switched", down)
local other = {}
for k, v in pairs(base) do other[k] = v end
other.danger = 9000
local from = 0
for h = 1, 4000 do if genes.mix(base, other, guid(h * 7919), "small").danger > 1000 then from = from + 1 end end
expect(from > 1840 and from < 2160, "half from each parent, and a large number is not refused", from)
expect(same(genes.mix(base, other, guid(5)), genes.mix(base, other, guid(5))), "mixed again: the same")
local m = genes.mix({ danger = "x", reach = 0 / 0, rest_hp = 1, bg = -1, step = -3 }, nil, guid(561))
expect(m.danger > 0 and m.reach > 0 and m.rest_hp < 1 and m.bg > 0 and m.step == genes.STEPS.strong, "parents without genes, or with nonsense: from today's numbers")
-- Far out, many generations of steps upwards: never past what a share can be.
local far = { rest_hp = 1 - 1e-16, danger = 1e300, step = 1e6 }
local ok = true
for h = 1, 200 do local v = genes.mix(far, far, guid(h * 13)) if not (v.rest_hp < 1 and v.rest_hp > 0 and v.danger > 0 and v.danger < math.huge) then ok = false end end
expect(ok, "at the end of what a number can hold: the parent's, not nonsense")
local played = genes.play({ reach = 2.6, matches = 0.2, danger = 91.5, step = 0.5 })
expect(played.reach == 3 and played.matches == 1 and played.danger == 91.5, "played: whole levels and matches, one match at least", played.reach .. " " .. played.matches)
local sum, inside = 0, true
for h = 1, 1000 do local u = genes.place(guid(h)) sum = sum + u if u < 0 or u >= 1 then inside = false end end
expect(inside and sum > 450 and sum < 550, "its place in the range of ages: even from 0 to 1", sum)
-- A child: its first file, made from two parents.
lives[9].life.name, lives[9].life.generation = "Goodone", 2
for n = 1, 40 do lives[n].genes = genes.first(guid(n)) end
local seen, file, line = 0
for h = 3000, 3099 do
  local f, l = genes.child(lives, { guid = guid(h), name = "Newborn", faction = "horde", at = 1000 })
  local b = f.born
  if b.guid == guid(h) and b.at == 1000 and #b.parents == 2 and b.parents[1].guid ~= b.parents[2].guid and b.genes.reach and b.lineage == b.parents[1].guid then seen = seen + 1 end
  if b.parents[1].name == "Goodone" then file, line = b, l end
end
expect(seen == 100, "a hundred children: two parents, genes, a line of descent, an hour of birth", seen)
expect(file and file.generation == 3 and line:find("Newborn, generation 3, born to Goodone and ", 1, true), "one generation after the older of its parents, and a line to read", line)
none, why = genes.child(lives, { guid = guid(1), faction = "horde", steps = "huge" })
expect(none == nil and why:find("huge", 1, true), "a step nobody knows: no child", why)
none, why = genes.child({}, { guid = guid(1), faction = "horde" })
expect(none == nil and why, "nobody to be born to: no child", why)
if bad > 0 then error(bad .. " wrong") end
