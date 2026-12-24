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
assert(not bad, "raid_buffs failed")
