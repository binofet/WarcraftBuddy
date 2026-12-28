-- quest.named_in answers whether a creature kind's name is in a text (an item's
-- name or a quest's objectives): whole words, a plural "s" allowed, and the last
-- word of a two-word name tried alone. The answer for a name and a text never
-- changes, so it is now remembered by text, then name, as word_in's is. This
-- check holds the answers as they were -- a plural, a two-word name, a name under
-- four letters, no name, no text -- and that a name asked twice has the text
-- searched once: the second ask adds no searching.
-- (Zosdan's profile, 24 Dec: the guess by name was 5.3 of its 7 ms a tick; the
-- texts and names do not change, "brain profile", 25 Dec.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
-- The searching is counted where it is done: string.find and string.match.
local finds, matches = 0, 0
local real_find, real_match = string.find, string.match
string.find = function(s, ...) finds = finds + 1 return real_find(s, ...) end
string.match = function(s, ...) matches = matches + 1 return real_match(s, ...) end
memory = {}
local TEXT = "Kill 8 Mottled Boars and Plainstriders; the Oz-bringers steal the hoofs."
local told = false
wb = setmetatable({ name = "Zosdan", log = function() end, spawns = function() return {} end,
  quest = function(id) if not told then return nil end return { title = "Quest " .. id, objectives = TEXT } end,
  item_name = function(id) return nil end,          -- no item ever has a name: every guess waits, the walk is made every ten seconds
  creature = function() return { quest_items = {} } end },
  { __index = function() return function() end end })
local quest = include("quest")
local function obs(tick)
  return { tick = tick, map = 0, x = 0, y = 0, z = 0, level = 17, moving = false, units = {}, objects = {}, party = {}, items = {},
           quests = { { id = 22, complete = false, failed = false, objectives = { { kind = "item", id = 501, done = false } } } } }
end
quest.prey(obs(1))
local q = memory.quest
q.spots = {
  [1] = { name = "Mottled Boar", level = 16 },        -- a plural in the text
  [2] = { name = "Adult Plainstrider", level = 16 },  -- the last word of a two-word name
  [3] = { name = "Oz", level = 16 },                  -- under four letters: never, though the text has oz-bringers
  [4] = { level = 16 },                               -- no name at all
  [1001] = { name = "Defias Trapper 1", level = 17 },
  [1002] = { name = "Defias Trapper 2", level = 17 },
  [1003] = { name = "Defias Trapper 3", level = 17 },
  [1004] = { name = "Defias Trapper 4", level = 17 },
  [1005] = { name = "Defias Trapper 5", level = 17 },
}
-- No text yet: nothing is prey, and no text is searched.
finds, matches = 0, 0
local kinds = quest.prey(obs(2))
expect(not kinds[1], "no text yet: Mottled Boar is no prey, though its name is in the text to come")
expect(finds == 0 and matches == 0, "no text yet: nothing searched", finds .. " finds, " .. matches .. " matches")
-- The text comes. The first ask of a name searches it; the answers are the old ones.
told = true
finds, matches = 0, 0
kinds = quest.prey(obs(42))
expect(finds > 0, "the text come: searched for the first time", finds)
expect(kinds[1], "a plural: Mottled Boars in the text make Mottled Boar prey")
expect(kinds[2], "a two-word name: its last word in the text makes Adult Plainstrider prey")
expect(not kinds[3], "a name under four letters: Oz is no prey, though the text has oz-bringers")
expect(not kinds[4], "no name: no prey")
expect(not kinds[1001] and not kinds[1002] and not kinds[1003] and not kinds[1004] and not kinds[1005], "a name in no text: no Defias Trapper is prey")
local n = 0
for _ in pairs(kinds) do n = n + 1 end
expect(n == 2, "and no more than the two: prey and no other", n)
-- Asked again -- the item's name never comes, so the walk is made again every ten
-- seconds: the text is searched once, not once an ask.
finds, matches = 0, 0
kinds = quest.prey(obs(82))
expect(finds == 0 and matches == 0, "asked twice: the text is searched once, and the second ask adds no searching", finds .. " finds, " .. matches .. " matches")
expect(kinds[1] and kinds[2] and not kinds[3] and not kinds[4] and not kinds[1001], "the answers the second time: the same as the first")
n = 0
for _ in pairs(kinds) do n = n + 1 end
expect(n == 2, "the same two and no more", n)
if bad > 0 then error(bad .. " wrong") end