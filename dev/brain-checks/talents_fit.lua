-- talents.lua: no point goes into a talent for a weapon or shield we do not wear, and a rogue's points go
-- in the stated order, which a word changes while it plays. Points already spent stay.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
-- The rogue's Combat tree and the first two rows of Subtlety, from the client's Talent.dbc and Spell.dbc:
-- id, tree, row, column, ranks, needs, at that rank, kinds of weapon (bit = subclass, 0 any), first aura.
local ROGUE = {
  { 203, 2, 0, 0, 3, 0, 0, 0, 107 },
  { 201, 2, 0, 1, 2, 0, 0, 0, 107 },
  { 221, 2, 0, 2, 5, 0, 0, 0, 122 },
  { 1827, 2, 1, 0, 2, 0, 0, 0, 108 },
  { 187, 2, 1, 1, 3, 0, 0, 0, 47 },
  { 181, 2, 1, 3, 5, 0, 0, 368797, 54 },
  { 204, 2, 2, 0, 2, 0, 0, 0, 107 },
  { 301, 2, 2, 1, 1, 187, 3, 0, 0 },
  { 182, 2, 2, 2, 5, 221, 5, 40960, 52 },
  { 206, 2, 3, 0, 2, 0, 0, 0, 42 },
  { 222, 2, 3, 1, 2, 0, 0, 0, 109 },
  { 186, 2, 3, 2, 3, 0, 0, 0, 49 },
  { 1122, 2, 3, 3, 5, 0, 0, 0, 108 },
  { 184, 2, 4, 0, 5, 0, 0, 16, 280 },
  { 223, 2, 4, 1, 1, 0, 0, 0, 138 },
  { 242, 2, 4, 2, 5, 0, 0, 129, 42 },
  { 1703, 2, 5, 1, 2, 223, 1, 0, 240 },
  { 1706, 2, 5, 2, 2, 0, 0, 173555, 42 },
  { 1705, 2, 6, 0, 3, 0, 0, 0, 110 },
  { 205, 2, 6, 1, 1, 0, 0, 0, 110 },
  { 1707, 2, 6, 2, 2, 0, 0, 0, 69 },
  { 2072, 2, 7, 0, 2, 0, 0, 0, 107 },
  { 1825, 2, 7, 2, 5, 0, 0, 0, 42 },
  { 2073, 2, 8, 0, 2, 0, 0, 0, 42 },
  { 1709, 2, 8, 1, 1, 205, 1, 0, 202 },
  { 2074, 2, 8, 2, 2, 0, 0, 0, 42 },
  { 2075, 2, 9, 1, 5, 0, 0, 0, 226 },
  { 2076, 2, 10, 1, 1, 0, 0, 173555, 226 },
  { 2244, 3, 0, 0, 5, 0, 0, 0, 109 },
  { 241, 3, 0, 1, 3, 0, 0, 0, 154 },
  { 261, 3, 0, 2, 2, 0, 0, 0, 108 },
  { 1700, 3, 1, 0, 2, 0, 0, 0, 108 },
  { 262, 3, 1, 1, 2, 0, 0, 0, 107 },
  { 244, 3, 1, 2, 3, 0, 0, 0, 107 },
}
-- A warrior's shapes, cut down: one talent for maces, one for swords, one for a shield, two for anything.
local WARRIOR = { { 1, 3, 0, 0, 5, 0, 0, 16, 280 }, { 2, 3, 0, 1, 5, 0, 0, 384, 42 }, { 3, 3, 0, 2, 5, 0, 0, -64, 4 }, { 4, 3, 0, 3, 5, 0, 0, 0, 4 }, { 5, 1, 0, 0, 5, 0, 0, 0, 4 } }
local DAGGER, SWORD, MACE, POLE, SHIELD = { 2, 15 }, { 2, 7 }, { 2, 4 }, { 2, 20 }, { 4, 6 }
local rank, asked, broken, points, M, worn, tick, kept, said
-- A character with so many points and this in its hands (main hand, off hand); `more`: role, words, spent, old.
local function born(tree, class, n, main, off, more)
  more = more or {}
  rank, asked, broken, points, tick, memory, worn, kept, said = {}, {}, nil, n, 100, {}, {}, more.kept or {}, {}
  for id, r in pairs(more.spent or {}) do rank[id] = r end
  if main then worn[#worn + 1] = { worn = true, slot = 15, entry = main } end
  if off then worn[#worn + 1] = { worn = true, slot = 16, entry = off } end
  wb = setmetatable({
    talent_points = function() return points end,
    kept = function() return kept end, keep = function(k) kept = k end, log = function(text) said[#said + 1] = text end,
    talents = function()
      local out = {}
      for _, t in ipairs(tree) do
        out[#out + 1] = { id = t[1], tab = t[2], row = t[3], col = t[4], rank = rank[t[1]] or 0, max_rank = t[5], requires = t[6], requires_ranks = t[7], spell = t[1] }
      end
      return out
    end,
    spell = function(id)
      for _, t in ipairs(tree) do
        if t[1] == id then
          local s = { effects = { 6, 0, 0 }, auras = { t[9], 0, 0 } }
          if not more.old then s.item_class, s.item_kinds = t[8] > 0 and 2 or t[8] < 0 and 4 or -1, math.abs(t[8]) end
          return s
        end
      end
    end,
    item = function(entry) if entry ~= "unknown" then return { class = entry[1], subclass = entry[2] } end end,
    learn_talent = function(id)
      local spent, me, need = {}, nil, nil
      for _, t in ipairs(tree) do spent[t[2]] = (spent[t[2]] or 0) + (rank[t[1]] or 0) if t[1] == id then me = t end end
      if (rank[id] or 0) >= me[5] or spent[me[2]] < me[3] * 5 or me[6] ~= 0 and (rank[me[6]] or 0) < me[7] then broken = id end
      rank[id], points = (rank[id] or 0) + 1, points - 1
      asked[#asked + 1] = id
    end,
  }, { __index = function() return function() end end })
  M = assert(loadfile(BRAINS .. "/talents.lua"))()
  M.role = more.role
  if more.word then M.input(more.word) end
  return function() for _ = 1, 80 do M.spend({ class = class, level = 61, items = worn, tick = tick }) tick = tick + 10 end end
end
local function spent(...) local n = 0 for _, id in ipairs({ ... }) do n = n + (rank[id] or 0) end return n end

-- The raid's five: level 61, two daggers, 52 points.
local go = born(ROGUE, 4, 52, DAGGER, DAGGER) go()
expect(points == 0 and not broken, "all 52 points spent, none the server would refuse", broken or points)
expect(spent(184) == 0 and spent(242) == 0 and spent(182) == 5, "two daggers: Close Quarters Combat, no maces, no swords", spent(184, 242))
expect(spent(181) == 5 and spent(201) == 2 and spent(1122) >= 4, "Precision, Improved Sinister Strike, Aggression", spent(181, 201, 1122))
expect(spent(1122) == 5 and spent(2075) == 5 and spent(2076) == 1 and spent(241, 261, 262) == 0, "the raid build: Aggression 5, Prey on the Weak, Killing Spree, nothing for the sap", spent(1122, 2075, 2076))
expect(spent(187, 206, 2072) == 0, "nothing in Deflection, Improved Kick or Throwing Specialization", spent(187, 206, 2072))
go = born(ROGUE, 4, 51, DAGGER, DAGGER) go()
expect(spent(2076) == 1, "Killing Spree with the 51st point, level 60", spent(2076))
go = born(ROGUE, 4, 52, DAGGER, DAGGER, { word = "talents five" }) go()
expect(spent(241) == 3 and spent(261) == 2 and spent(262) == 2 and points == 0 and not broken, "'talents five': Master of Deception 3, Dirty Tricks 2", spent(241, 262))
expect(spent(2075, 2076) == 0 and spent(182) == 5, "and then not Prey on the Weak: 52 points do not hold both", spent(2075, 2076))
go = born(ROGUE, 4, 58, DAGGER, DAGGER, { word = "talents five" }) go()
expect(spent(241, 261, 262) == 7 and spent(2075) == 5 and spent(2076) == 1, "level 67 has both", spent(2075, 2076))
go = born(ROGUE, 4, 51, MACE, MACE) go()
expect(spent(184) == 5 and spent(182, 242) == 0, "two maces: Mace Specialization", spent(184))
go = born(ROGUE, 4, 51, SWORD, DAGGER) go()
expect(spent(242) == 5 and spent(182) == 5 and spent(184) == 0 and not broken, "a sword and a dagger: both of theirs", spent(242, 182))
go = born(ROGUE, 4, 51, DAGGER) go()
expect(spent(221) == 0 and points == 0 and not broken, "nothing in the off hand: no Dual Wield Specialization", spent(221))
go = born(ROGUE, 4, 51) go()
expect(points == 0 and not broken, "bare hands: the points are spent all the same", points)
go = born(ROGUE, 4, 51, "unknown", DAGGER) memory.talent_last = { id = 181, points = 51, tries = 0 } go()
expect(points == 51, "a weapon the server has not described yet: wait", points)
expect(next(memory.talent_banned or {}) == nil, "waiting is no refusal")
worn[1].entry = DAGGER go()
expect(points == 0 and spent(182) == 5, "and spend once it has", points)
go = born(ROGUE, 4, 51, POLE) go()
expect(points == 51, "a fishing pole in hand: wait", points)

-- Spent points stay; a new one goes on from there.
go = born(ROGUE, 4, 0, DAGGER, DAGGER, { spent = { [184] = 5, [187] = 3 } }) go()
expect(#asked == 0, "no free point: nothing asked", #asked)
go = born(ROGUE, 4, 1, DAGGER, DAGGER, { spent = { [184] = 5, [187] = 3, [221] = 5, [1827] = 2 } }) go()
expect(#asked == 1 and asked[1] == 201 and rank[184] == 5, "one more level: the first of the order that is missing", asked[1])
-- A client that does not name the weapons yet: as before this change.
go = born(ROGUE, 4, 5, DAGGER, DAGGER, { old = true }) go()
expect(spent(221) == 5, "an older client: the tree by its shape", asked[1])

go = born(ROGUE, 4, 52, DAGGER, DAGGER, { old = true, word = "talents 201:2 221:3 1827:2 181:5 221:5 204:1 186:3 1122:2 223:1 182:5 1706:2 1122:4 205:1 1705:3 1703:1 1825:5 1709:1 2074:2 1703:2 2073:1 241:3 261:2 262:2" }) go()
expect(points == 0 and not broken and spent(182) == 5 and spent(241, 261, 262) == 7 and spent(184, 242) == 0, "and there an order written out is followed: the sap order for two daggers, 52 points", broken or points)

-- After an unlearning: all of them as fast as the server answers.
born(ROGUE, 4, 52, DAGGER, DAGGER)
for i = 1, 60 do M.spend({ class = 4, level = 61, items = worn, tick = 1000 + i }) end
expect(points == 0 and not broken, "52 points in 60 ticks, fifteen seconds", points)

-- Points left and nothing to be had: the list is not judged again at every tick.
go = born(WARRIOR, 1, 60, MACE) go()
local looks, all = 0, wb.talents
wb.talents = function() looks = looks + 1 return all() end
for i = 1, 16 do M.spend({ class = 1, level = 60, items = worn, tick = 5000 + i }) end
expect(points > 0 and looks == 2, "points nobody can use: looked at every eighth tick", looks)

-- By word.
go = born(ROGUE, 4, 3, DAGGER, DAGGER, { word = "talents 241:2 261:1" }) go()
expect(spent(241) == 2 and spent(261) == 1, "an order written out", spent(241, 261))
go = born(ROGUE, 4, 1, DAGGER, DAGGER, { word = "talents shape" }) go()
expect(asked[1] == 221, "'talents shape': the tree by its shape", asked[1])
expect(M.input("talents usual") and kept.talents.build == nil and M.build(4) == "raid", "'talents usual' takes it back", M.build(4))
go = born(ROGUE, 4, 52, DAGGER, DAGGER, { kept = { talents = { build = "five", why = "by lot", cost = 50000 }, honor = 1 } }) go()
expect(spent(241, 261, 262) == 7 and string.match(said[#said] or "", "^TALENTS level 61: 0/45/7, build five, given: by lot, cost 50000 copper; holds .*241:3"), "kept over a restart, and the log says what stands", said[#said])
local lines = #said go()
expect(#said == lines, "once", #said - lines)
expect(M.input("talents shape") and kept.honor == 1 and kept.talents.build == "shape" and kept.talents.why == "by word", "what else is kept stays", kept.honor)
expect(not M.input("talentsx") and not M.input("sap on"), "other words are not ours")
go = born(ROGUE, 4, 51, DAGGER, DAGGER, { word = "talents nonsense" }) go()
expect(points == 0 and spent(2076) == 1 and M.build(4) == "raid", "a name its class does not have: the first of its kind", M.build(4))
go = born(ROGUE, 4, 3, DAGGER, DAGGER, { word = "talents 241:2 x 99999:3 2076:1 261:1" }) go()
expect(spent(241) == 2 and spent(261) == 1 and points == 0 and not broken, "what is no talent, or out of reach, is passed over", spent(241, 261))
expect(table.concat(M.names(4), " ") == "five raid shape", "the names there are to choose from", table.concat(M.names(4), " "))

-- Everybody else, by the shape, without what does not fit.
go = born(WARRIOR, 1, 20, SWORD, SHIELD, { role = "tank" }) go()
expect(spent(1) == 0 and spent(2) == 5 and spent(3) == 5 and spent(4) == 5, "a tank with sword and shield: theirs, no maces", spent(1))
go = born(WARRIOR, 1, 15, MACE) go()
expect(spent(2, 3) == 0 and spent(1) == 5, "a warrior with a mace alone: no swords, no shield", spent(2, 3))
go = born(WARRIOR, 1, 20, MACE, nil, { role = "tank" }) go()
expect(spent(1, 2, 3, 4) == 20, "a tank whose shield is off just now is not judged by it", spent(1, 2, 3, 4))
if bad > 0 then error("failed: " .. bad) end
