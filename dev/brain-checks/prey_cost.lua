-- quest.prey is asked every tick, and guesses by name which creature kinds
-- carry an item still needed: for every kind we know of and every such item.
-- Zosdan, with 110 kinds and six items, made 640 wb.quest calls a tick, 5.3
-- of its 7 ms (Thrall's "brain profile", 24 Dec: every newcomer process over
-- a core). Each guess is now made once; the answers are the same.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local asked, late = 0, true
local ITEM = { [501] = "Goretusk Liver", [502] = "Crisp Spider Meat", [503] = "Stringy Vulture Meat" }
wb = setmetatable({ name = "Zosdan", log = function() end, spawns = function() return {} end,
  quest = function(id) asked = asked + 1 return { title = "Quest " .. id, objectives = id == 22 and "Bring 8 livers to Salma. The Young Fleshrippers carry something too." or "Bring them." } end,
  item_name = function(id) if id == 503 and late then return nil end return ITEM[id] end,
  creature = function() return { quest_items = {} } end },
  { __index = function() return function() end end })
local quest = include("quest")
local function obs(tick)
  return { tick = tick, map = 0, x = 0, y = 0, z = 0, level = 17, moving = false, units = {}, objects = {}, party = {}, items = {},
           quests = { { id = 22, complete = false, failed = false, objectives = {
                        { kind = "item", id = 501, done = false }, { kind = "item", id = 502, done = false }, { kind = "item", id = 503, done = false } } } } }
end
quest.prey(obs(1))
local q = memory.quest
-- A hundred kinds we know of, four of them named in an item or the text.
q.spots = {}
for e = 1, 96 do q.spots[1000 + e] = { name = "Defias Trapper " .. e, level = 17 } end
q.spots[1] = { name = "Goretusk", level = 16 }
q.spots[2] = { name = "Forest Spider", level = 16 }
q.spots[3] = { name = "Young Fleshripper", level = 16 }
q.spots[4] = { name = "Dire Vulture", level = 16 }
asked = 0
local kinds = quest.prey(obs(2))
expect(kinds[1] and kinds[2] and kinds[3], "named in the item or in the quest's text: prey (Goretusk, Forest Spider, Young Fleshripper)")
expect(not kinds[1001] and not kinds[4], "a Defias Trapper is not; nor the vulture while its item's name has not come")
local first = asked
expect(first > 0 and first <= 100 * 3, "the first ask: each kind and item once at most", first)
asked = 0
for t = 3, 102 do kinds = quest.prey(obs(t)) end
-- The vulture's item has no name yet: that one guess is asked again, the rest are not.
expect(asked <= 100 * 100, "a hundred more ticks: only the guesses still waiting on a name are made again", asked)
expect(asked < first * 100 / 2, "and far fewer than every tick anew", asked .. " of " .. first * 100)
-- Who carries what is worked out when the items, the kinds known or a drop
-- seen change; while a name has not come, every ten seconds.
late = false
kinds = quest.prey(obs(103 + 40))
expect(kinds[4], "the item's name come: Dire Vulture is prey for Stringy Vulture Meat within ten seconds")
asked = 0
for t = 144, 243 do kinds = quest.prey(obs(t)) end
-- (One ask a tick is left: quest.tool looks at each quest in the log.)
expect(asked <= 100 and kinds[1] and kinds[4] and not kinds[1001], "every name known: a hundred ticks, no guess made again, the same prey", asked)
-- And the walk of every kind is not made again: wb.creature is asked for
-- each kind once, then not at all until something changes.
local facts = 0
wb.creature = function() facts = facts + 1 return { quest_items = {} } end
quest.prey(obs(300))
facts = 0
for t = 301, 400 do kinds = quest.prey(obs(t)) end
expect(facts == 0 and kinds[1] and kinds[4], "a hundred ticks with nothing changed: no kind walked again", facts)
q.spots[5] = { name = "Crisp Spider", level = 16 }
kinds = quest.prey(obs(401))
expect(facts > 0 and kinds[5], "a new kind known (named in Crisp Spider Meat): walked again, and it is prey", facts)
-- A creature to kill: whether one of our spells is meant for it (quest.trick)
-- is asked of the quest's text once, not on every tick.
do
  local book = { { name = "Arcane Torrent", level = 1 }, { name = "Fireball", level = 1 } }
  local count = 2
  wb.spell_count = function() return count end
  wb.spellbook = function() return book end
  local texts = 0
  wb.quest = function(id) texts = texts + 1 return { title = "Q", objectives = id == 30 and "Unleash an Arcane Torrent on a Mana Wyrm." or "Kill them.", needs = {} } end
  local function log(t)
    local o = obs(t)
    o.quests = { { id = 30, complete = false, failed = false, objectives = { { kind = "creature", id = 9001, done = false } } },
                 { id = 31, complete = false, failed = false, objectives = { { kind = "creature", id = 9002, done = false } } } }
    return o
  end
  local o = log(500)
  local spell = quest.trick(o.quests[1], o.quests[1].objectives[1])
  expect(spell and spell.name == "Arcane Torrent" and quest.trick(o.quests[2], o.quests[2].objectives[1]) == nil, "the spell named in the text: found; none for the other quest", spell and spell.name)
  quest.prey(log(501))
  texts = 0
  for t = 502, 601 do kinds = quest.prey(log(t)) end
  expect(kinds[9001] and kinds[9002], "both still prey")
  expect(texts == 0, "a hundred ticks: the tricks not searched for again, and with nothing usable held quest.tool reads no quest", texts)
  book[3], count = { name = "Mana Wyrm", level = 5 }, 3
  texts = 0
  spell = quest.trick(o.quests[1], o.quests[1].objectives[1])
  expect(texts == 1 and spell and spell.name == "Mana Wyrm", "a spell learned: asked again, the higher one named is taken", spell and spell.name)
end
if bad > 0 then error(bad .. " wrong") end
