-- Which buffs count as lacking before a raid begins: Kings by itself, while the
-- one who gives it is here. Might in its place hid that nobody had it.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
local bags, said = {}, {}
wb = setmetatable({
  name = "Hoxmir",
  items = function() return bags end,
  log = function(s) said[#said + 1] = s end,
  auras = function() return {} end,
  spell = function() return nil end,
  spellbook = function() return {} end,
  spell_count = function() return 0 end,
  channeling = function() return nil end,
  roster = function() return { members = {} } end,
  use_item = function() return false end,
}, { __index = function() return function() end end })
local bad = false
local function expect(ok, what, got)
  if not ok then bad = true print("WRONG",  what, got) end
end
local buffs = include("raid/buffs")
local function look(tick, class, fighting)
  return { tick = tick, class = class, guid = "1", x = 0, y = 0, z = 0, health = 4000, max_health = 4000,
           in_combat = fighting or false, presses = {}, units = {}, items = {} }
end
local NAMES = { "Prayer of Fortitude", "Gift of the Wild", "Greater Blessing of Might", "Greater Blessing of Kings" }
local on = { 1, 2, 3 }
wb.spell = function(id) return { name = NAMES[id] } end
wb.auras = function() local l = {} for i, id in ipairs(on) do l[i] = { spell = id } end return l end
buffs.paladins = { "hoxmir", "normir" }
expect(buffs.lacking(look(1, 2)) == 1, "Might alone is a lack", buffs.lacking(look(1, 2)))
expect(string.find(buffs.missing(look(2, 2)), "Kings 1", 1, true), "and named", buffs.missing(look(2, 2)))
buffs.paladins = { "paxdan" }
expect(buffs.lacking(look(3, 2)) == 0, "with nobody here to give Kings it is none")
buffs.paladins, on = { "hoxmir" }, { 1, 2, 4 }
expect(buffs.lacking(look(4, 2)) == 0, "with Kings nothing lacks")

-- Refused for want of sight: over to that one, and no farther than it takes.
do
  local camp, allies = include("dungeon/camp"), include("raid/allies")
  local blessed, casts, walks, stops = {}, 0, 0, 0
  local spell, auras = wb.spell, wb.auras
  buffs.paladins, on = { "hoxmir" }, { 1, 2 }
  wb.auras = function(g) return blessed[g] and { { spell = 4 } } or {} end
  camp.known = function(n) return n == "Greater Blessing of Kings" and 4 or nil end
  camp.press = function(_, n, g) if n == "Greater Blessing of Kings" and g == "2" then casts = casts + 1 return casts % 2 == 1 end return false end
  allies.list = function() return { { guid = "2", class = 8, health = 4000, x = 10, y = 0, z = 0, distance = 10 } } end
  wb.approach = function(g) if g == "2" then walks = walks + 1 end return true end
  wb.stop = function() stops = stops + 1 end
  blessed["1"] = true
  memory = {}
  local function step(from, to, failed)
    for tick = from, to do
      local o = look(tick, 2)
      if failed then o.presses = { { spell = 4, stage = "failed", reason = failed, age = 0.5 } } end
      buffs.run(o)
    end
  end
  step(1, 8)
  expect(casts > 0 and walks == 0, "asked for, and nobody walks", casts .. " " .. walks)
  step(9, 9 + 12, 97)
  expect(walks == 0, "nor for another refusal", walks)
  memory = {}
  casts = 0
  step(1, 5)
  step(6, 20, 47)
  expect(walks > 0, "out of sight: over to that one", walks)
  blessed["2"] = true
  local before = walks
  step(21, 40)
  expect(walks == before and stops > 0 and memory.buff_last == nil, "and it ends with the buff", walks - before)
  blessed["2"] = nil
  memory = { buff_last = { guid = "2", buff = "Greater Blessing of Kings", tick = 100, blind = true } }
  camp.press = function() return false end
  walks = 0
  step(100, 300)
  expect(walks > 0 and walks <= 11, "ten seconds at most", walks)
end
-- Without a symbol the plain blessing; it counts as Kings.
do
  local camp = include("dungeon/camp")
  local pressed, holdings = {}, camp.holdings
  NAMES[5] = "Blessing of Kings"
  buffs.paladins, on = { "hoxmir" }, { 1, 2 }
  wb.auras = function() local l = {} for i, id in ipairs(on) do l[i] = { spell = id } end return l end
  include("raid/allies").list = function() return {} end
  camp.known = function(n) return n == "Greater Blessing of Kings" and 4 or n == "Blessing of Kings" and 5 or nil end
  camp.press = function(_, n) pressed[n] = (pressed[n] or 0) + 1 return true end
  local function with(symbols)
    camp.holdings = function() return symbols > 0 and { { entry = 21177, count = symbols, guid = "s" } } or {} end
    memory, pressed = {}, {}
    for tick = 1, 8 do buffs.run(look(tick, 2)) end
  end
  with(3)
  expect(pressed["Greater Blessing of Kings"] and not pressed["Blessing of Kings"], "with symbols the greater one")
  with(0)
  expect(pressed["Blessing of Kings"] and not pressed["Greater Blessing of Kings"], "without, the plain one")
  on = { 1, 2, 5 }
  expect(buffs.lacking(look(9, 2)) == 0, "and that is Kings too", buffs.lacking(look(9, 2)))
  camp.holdings = holdings
end
-- A mage makes a mana stone when there is none, and uses it in a fight.
do
  local camp = include("dungeon/camp")
  local pressed, used = 0, {}
  camp.known = function(n) return n == "Conjure Mana Gem" and 9 or nil end
  camp.press = function(_, n) if n == "Conjure Mana Gem" then pressed = pressed + 1 return true end return false end
  include("raid/allies").list = function() return {} end
  wb.use_item = function(g) used[#used + 1] = g return true end
  local function mage(tick, power, fighting)
    local o = look(tick, 8, fighting)
    o.power, o.max_power, o.power_type = power, 1000, 0
    return o
  end
  memory, bags = {}, {}
  for tick = 1, 50 do buffs.run(mage(tick, 900)) end
  expect(pressed == 1, "made once, and given time", pressed)
  bags = { { entry = 8008, guid = "gem", count = 1 } }
  for tick = 100, 200 do buffs.run(mage(tick, 900)) end
  expect(pressed == 1, "none made while there is one", pressed)
  buffs.fight(mage(300, 900, true))
  expect(#used == 0, "not used with the mana there", #used)
  buffs.fight(mage(301, 650, true))
  expect(used[1] == "gem", "used below seven tenths", used[1])
  used, memory.drunk = {}, nil
  local now = { tick = 9000, class = 8, in_combat = true, health = 10, max_health = 10, power = 5, max_power = 10, power_type = 0, items = bags }
  memory.no_mana = 9000
  include("raid/buffs").fight(now)
  expect(used[1] == nil, "not while a careful boss is being fetched", used[1])
end
-- A druid who came as an animal leaves that form first, and then gives the Gift.
do
  local camp = include("dungeon/camp")
  local form, pressed, off = true, 0, 0
  camp.known = function(n) return n == "Gift of the Wild" and 7 or nil end
  camp.press = function(_, n) if n == "Gift of the Wild" and not form then pressed = pressed + 1 return true end return false end
  local aura = camp.aura
  camp.aura = function(_, n) return form and n == "Travel Form" and { spell = 783 } or nil end
  wb.cancel_aura = function(id) if id == 783 then form, off = false, off + 1 end end
  wb.auras = function() return {} end
  memory, bags = {}, {}
  for tick = 1, 8 do buffs.run(look(tick, 11)) end
  expect(off == 1, "out of the travel form, once", off)
  expect(pressed > 0, "and the Gift is given", pressed)
  camp.aura, wb.cancel_aura = aura, nil
end
-- A flask or elixirs, never one over the other; oil and stone on the weapon in the right hand; one potion against shadow.
do
  local names = { [17626] = "Flask of the Titans", [17628] = "Supreme Power", [17538] = "Elixir of the Mongoose", [17548] = "Shadow Protection", [976] = "Shadow Protection" }
  local up, used = {}, {}
  wb.spell = function(id) return { name = names[id] } end
  wb.auras = function() local l = {} for i, id in ipairs(up) do l[i] = { spell = id } end return l end
  wb.use_item = function(guid, on) used[#used + 1] = guid .. (on and ">" .. on or "") return true end
  wb.item = function(entry) return entry == 1 and { class = 2, name = "a sword" } or { class = 0 } end
  local function carry(list) bags = {} for entry, slot in pairs(list) do bags[#bags + 1] = { entry = entry, guid = "i" .. entry, count = 5, worn = slot == 15, bag = 255, slot = slot } end end
  local function at(tick, class, fighting) local o = look(tick, class, fighting) o.items, o.power, o.max_power, o.power_type, o.level = bags, 100, 100, 0, 60 return o end
  memory, bags = {}, {}
  carry({ [13452] = 30, [9206] = 31, [13512] = 32 })
  expect(buffs.elixir(at(10, 4)) and used[1] == "i13452", "a rogue without a flask: of the Mongoose", used[1])
  up, used = { 17538 }, {}
  expect(not buffs.elixir(at(100, 4)) and #used == 0, "and of the Giants not over it", used[1])
  up, used, memory = { 17628 }, {}, { burn = { on = 1, till = 9000 } }
  carry({ [13454] = 30 })
  expect(not buffs.elixir(at(200, 8)) and #used == 0 and memory.burn.elixir == true, "a flask is on: no elixir, nor by the class", used[1])
  up, used, memory = {}, {}, {}
  carry({ [13512] = 30 })
  buffs.run(at(300, 8))
  expect(used[1] == "i13512", "a mage drinks the Flask of Supreme Power", used[1])
  up, used, memory = { 17628 }, {}, {}
  carry({ [1] = 15, [20749] = 30 })
  buffs.run(at(400, 9))
  expect(used[1] == "i20749>i1", "oil on the weapon", used[1])
  used = {}
  buffs.run(at(500, 9))
  expect(#used == 0, "once an hour", used[1])
  carry({ [1] = 15, [18262] = 30 })
  used, memory, up = {}, {}, { 17626 }
  buffs.run(at(600, 1))
  expect(used[1] == "i18262>i1", "a stone on a warrior's", used[1])
  carry({ [13459] = 30 })
  up, used, memory = { 976 }, {}, {}
  expect(buffs.shadow(at(700, 1, true)) and used[1] == "i13459", "the priests' prayer is no potion", used[1])
  up, used = { 17548 }, {}
  expect(not buffs.shadow(at(800, 1, true)) and #used == 0, "one is on", used[1])
end
-- Where they breathe shadow, the priest who knows the prayer against it gives it, once, and only with a candle.
do
  local camp = include("dungeon/camp")
  local names, up, pressed = { [1] = "Prayer of Fortitude", [2] = "Prayer of Shadow Protection" }, { 1 }, {}
  wb.spell = function(id) return { name = names[id] } end
  wb.auras = function() local l = {} for i, id in ipairs(up) do l[i] = { spell = id } end return l end
  camp.known = function(n) return n == names[1] and 1 or n == names[2] and 2 or nil end
  camp.press = function(_, n) pressed[#pressed + 1] = n return true end
  include("raid/allies").list = function() return {} end
  local function run(dark, candles, from)
    memory, pressed = { dark = dark, blessed = false }, {}
    bags = candles > 0 and { { entry = 17029, guid = "c", count = candles } } or {}
    for tick = from, from + 8 do local o = look(tick, 5) o.items, o.power, o.max_power, o.power_type, o.level = bags, 100, 100, 0, 60 buffs.run(o) end
    return pressed[1]
  end
  expect(run(nil, 5, 9000) == nil, "elsewhere: not", pressed[1])
  expect(run(true, 5, 9100) == names[2], "there: given", pressed[1])
  expect(run(true, 0, 9200) == nil, "without a candle: not asked for", pressed[1])
  up = { 1, 2 }
  expect(run(true, 5, 9300) == nil, "it is on", pressed[1])
end
assert(not bad, "raid_buffs failed")
