-- What a raider may put in the bank (raid/to_bank.lua), and what stays with them.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local PLAIN, FIRE = { 0, 0, 0, 0, 0, 0 }, { 0, 15, 0, 0, 0, 0 }
local FACTS = {
  [1] = { class = 4, subclass = 4, quality = 3, inventory_type = 5, resist = PLAIN },     -- a blue breastplate
  [2] = { class = 2, subclass = 7, quality = 3, inventory_type = 13, resist = PLAIN },    -- a blue sword
  [3] = { class = 4, subclass = 6, quality = 3, inventory_type = 14, resist = PLAIN },    -- a blue shield
  [4] = { class = 4, subclass = 0, quality = 3, inventory_type = 11, resist = FIRE },     -- a ring against fire
  [5] = { class = 4, subclass = 1, quality = 4, inventory_type = 5, resist = PLAIN },     -- purple
  [6] = { class = 4, subclass = 1, quality = 2, inventory_type = 5, resist = PLAIN },     -- green
  [7] = { class = 9, subclass = 0, quality = 2 },                                         -- a book
  [8] = { class = 3, subclass = 0, quality = 2 },                                         -- a gem
  [9] = { class = 7, subclass = 5, quality = 1 },                                         -- cloth
  [10] = { class = 7, subclass = 0, quality = 0 },                                        -- grey goods
  [11] = { class = 4, subclass = 4, quality = 3 },                                        -- blue, not described in full yet
  [12] = { class = 1, subclass = 0, quality = 3, inventory_type = 18, slots = 16 },       -- a bag
  [13] = { class = 4, subclass = 0, quality = 3, inventory_type = 4, resist = PLAIN },    -- a shirt
  [14] = { class = 13, subclass = 0, quality = 1 },                                       -- a key
  [18232] = { class = 7, subclass = 3, quality = 1 },
  [15138] = { class = 4, subclass = 1, quality = 3, inventory_type = 16, resist = { 0, 16, 0, 0, 0, 0 } },
  [17020] = { class = 7, subclass = 0, quality = 1 },                                     -- Arcane Powder, were it goods
}
wb = setmetatable({ item = function(e) return FACTS[e] end }, { __index = function() return function() end end })
memory = {}
local bank = include("raid/to_bank")
local mage, warrior = { class = 8, level = 60 }, { class = 1, level = 60 }
local function said(obs, item, tank)
  if type(item) == "number" then item = { entry = item, bag = 19, slot = 3 } end
  local yes, why = bank.allows(obs, item, tank)
  return (yes and "in: " or "stays: ") .. tostring(why)
end
local function is(want, obs, item, tank, what) local got = said(obs, item, tank) expect(got == want, what, got) end

is("in: blue, not worn", mage, 1, false, "a blue piece nobody wears goes in")
is("stays: worn", mage, { entry = 1, worn = true }, false, "a worn one stays")
is("in: blue, not worn", warrior, 2, false, "the spare sword of one who does not tank goes in")
is("stays: a tank's weapon or shield", warrior, 2, true, "a tank's stays")
is("stays: a tank's weapon or shield", warrior, 3, true, "and the shield")
is("in: blue, not worn", warrior, 1, true, "a tank's spare breastplate goes in")
is("stays: resists fire", mage, 4, false, "what resists fire stays")
is("stays: epic", mage, 5, false, "purple stays")
is("stays: not blue", mage, 6, false, "green is for the smith")
is("in: recipe or book", mage, 7, false, "a book goes in")
is("in: gem", mage, 8, false, "a gem goes in")
is("in: trade goods", mage, 9, false, "cloth goes in")
is("stays: not for the bank", mage, 10, false, "grey goods do not")
is("stays: not known in full yet", mage, 11, false, "gear not described in full waits")
is("stays: a bag in use", mage, { entry = 12, bag = 255, slot = 20 }, false, "a bag on us stays")
is("stays: shirt or tabard", mage, 13, false, "a shirt stays")
is("stays: quest item or key", mage, 14, false, "a key stays")
is("stays: the repair bot", mage, 18232, false, "the repair bot stays")
is("stays: worn in Blackwing Lair", mage, 15138, false, "the cloak for the lair stays")
is("stays: reagent", mage, 17020, false, "a reagent of our class stays")
is("stays: unknown", mage, 999, false, "what the client does not know stays")
is("stays: unknown", mage, {}, false, "nothing at all is no error")

if bad > 0 then error(bad .. " wrong") end
