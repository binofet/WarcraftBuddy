-- What one life hands to the next (world/genes.lua): today's numbers for
-- generation 0, parents of the heir's own side and the better of three, genes
-- that stay in their range, and the same choice whenever it is made again.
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
for n = 91, 95 do lives[n] = life(n, { operator = true }) end
lives[96], lives[97] = { population = "stream" }, "nonsense"

local fits, all, side, twins, young = {}, 0, true, false, false
for h = 1000, 1999 do
  local p = genes.parents(lives, { guid = guid(h), faction = "horde" })
  for i = 1, 2 do
    local n = tonumber(p[i].life.guid, 16)
    if n > 40 then if n <= 80 then side = false else young = true end end
    fits[n % 10] = (fits[n % 10] or 0) + 1
    all = all + 1
  end
  if p[1] == p[2] then twins = true end
end
expect(side, "both parents of the heir's own side")
expect(not young, "none that lived under a day, none stopped by hand")
expect(not twins, "two different parents")
expect((fits[9] or 0) > 2 * all / 10 and (fits[0] or 0) < all / 40, "the best tenth is chosen more than twice as often, the worst hardly", (fits[9] or 0) .. " " .. (fits[0] or 0) .. " of " .. all)
expect((fits[9] or 0) < 4 * all / 10, "and nobody takes over", fits[9])
local p1, p2 = genes.parents(lives, { guid = guid(1234), faction = "horde" }), genes.parents(lives, { guid = guid(1234), faction = "horde" })
expect(p1[1] == p2[1] and p1[2] == p2[2], "asked again: the same two")
local none, why = genes.parents({ lives[1], lives[2], lives[3], lives[4], lives[5] }, { guid = guid(7777), faction = "horde" })
expect(none == nil and why, "five lives: no parents yet", why)
expect(genes.parents({ lives[1], lives[2], lives[3], lives[4], lives[5], lives[6] }, { guid = guid(7777), faction = "horde" }), "six: enough")

-- A quick life at level 5 does not beat a good one at 35 by the levels it gained.
local two = { life(1), life(2) }
two[1].record.level_from, two[1].record.level, two[1].record.xp_levels = 1, 9, 8
two[2].record.level_from, two[2].record.level, two[2].record.xp_levels = 34, 36, 2
two[1].record.quests, two[2].record.quests, two[1].record.money, two[2].record.money = 5, 5, 5, 5
two[1].record.deaths, two[2].record.deaths = { creature = 3 }, { creature = 3 }
local f = genes.fitness(two)
expect(math.abs(f[1] - f[2]) < 1e-9, "each is measured among its own levels", f[1] .. " " .. f[2])

-- Twenty deaths in Arathi Basin are no worse than none.
two[1].record.level_from, two[1].record.level, two[1].record.xp_levels = 34, 36, 2
two[1].record.deaths, two[1].record.died_at = { creature = 3, player = 20 }, { ["529:9:10"] = 20, ["1:5:5"] = 3 }
f = genes.fitness(two)
expect(math.abs(f[1] - f[2]) < 1e-9, "deaths in a battleground do not count against a life", f[1] .. " " .. f[2])

-- Half its time in battlegrounds, and as good in the world the other half.
two = { life(1), life(2) }
for _, l in ipairs(two) do l.record.level_from, l.record.level, l.record.xp_levels, l.record.quests, l.record.money, l.record.deaths = 34, 36, 2, 10, 500, { creature = 4 } end
two[1].record.xp_levels, two[1].record.quests, two[1].record.money, two[1].record.deaths = 1, 5, 250, { creature = 2 }
two[1].record.field_minutes, two[1].record.field_before = two[1].record.played / 120, 0
f = genes.fitness(two)
expect(math.abs(f[1] - f[2]) < 1e-9, "hours in battlegrounds do not thin out what is done in the world", f[1] .. " " .. f[2])
two[1].record.field_minutes, two[1].record.field_before, two[1].record.matches.played = nil, nil, 60
expect(math.abs(genes.world_hours(two[1]) - (100 - 20.7)) < 1e-9, "matches from before their time was counted: by the mean length", genes.world_hours(two[1]))
two[1].record.matches.played = 100000
expect(genes.world_hours(two[1]) == 10, "and never less than a tenth", genes.world_hours(two[1]))

local low, high = {}, {}
for _, g in ipairs(genes.GENES) do low[g[1]], high[g[1]] = g[3], g[4] end
local inside, whole, from_low, moved, leaps = true, true, 0, 0, 0
for h = 1, 4000 do
  local m = genes.mix(low, high, guid(h * 7919))
  for _, g in ipairs(genes.GENES) do
    local v = m[g[1]]
    if not v or v < g[3] or v > g[4] then inside = false end
    if g[5] and v ~= math.floor(v) then whole = false end
  end
  if m.danger < 100 then from_low = from_low + 1 end
  local same_parents = genes.mix({ danger = 100 }, { danger = 100 }, guid(h * 7919)).danger
  if same_parents ~= 100 then moved = moved + 1 end
  if math.abs(same_parents - 100) > 16 then leaps = leaps + 1 end
end
expect(inside, "4,000 heirs: no gene leaves its range")
expect(whole, "whole numbers stay whole")
expect(from_low > 1800 and from_low < 2200, "half from each parent", from_low)
expect(moved > 3900, "each a little different from its parents", moved)
expect(leaps > 40 and leaps < 200, "and one in some thirty by a lot", leaps)
expect(same(genes.mix(low, high, guid(5)), genes.mix(low, high, guid(5))), "mixed again: the same")
local m = genes.mix({ danger = "x", reach = 0 / 0 }, nil, guid(561))
expect(m.danger >= 60 and m.danger <= 140 and m.reach >= 1 and m.reach <= 4 and m.bg, "parents without genes, or with nonsense: from today's numbers")
local sum = 0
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
none, why = genes.child({}, { guid = guid(1), faction = "horde" })
expect(none == nil and why, "nobody to be born to: no child", why)
if bad > 0 then error(bad .. " wrong") end
