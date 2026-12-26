-- A wound that only full health ends (Slave Pens, 26 Dec: two tanks died of
-- one after the boss fell, the healer drinking): healed to full, before a drink.
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local WOUND, OTHER = 31956, 900
local NAMES = { [31956] = "Grievous Wound", [900] = "Rend", [1] = "Flash Heal", [2] = "Renew", [3] = "Greater Heal", [4] = "Heal", [5] = "Drink", [6] = "Penance",
  [7] = "Holy Light", [8] = "Flash of Light", [9] = "Healing Wave", [10] = "Lesser Healing Wave", [11] = "Regrowth", [12] = "Healing Touch", [13] = "Dire Bear Form",
  [14] = "Inner Fire", [15] = "Power Word: Fortitude", [16] = "Power Word: Shield" }
local HEALS = { [1] = 900, [3] = 1966, [4] = 712, [7] = 2000, [8] = 400, [9] = 1700, [10] = 800 }
local BOOK = { [5] = { 1, 2, 3, 4, 5, 6, 14, 15, 16 }, [2] = { 7, 8 }, [7] = { 9, 10 }, [11] = { 11, 12 } }
local log, on, book, cooling, seen
local rank = {}   -- what a rank gives, when not HEALS'
wb = setmetatable({ spell_count = function() return #book end,
  spellbook = function() local t = {} for i, id in ipairs(book) do t[i] = { id = id, name = NAMES[id], level = 1, passive = id == 5 } end return t end,
  spell = function(id) return NAMES[id] and { name = NAMES[id], cost = 0, cost_percent = (id == 1 and 18 or HEALS[id] and 32 or 0), power_type = 0, cast_time = HEALS[id] and 2.5 or 0, cooldown = 0,
    range_min = 0, range = 40, range_friend = 40, points = { rank[id] or HEALS[id] or 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { HEALS[id] and 10 or 0, 0, 0 }, targets = { 0, 0, 0 } } end,
  cooldown = function(id) return cooling[id] and 9 or 0 end, mounted = function() return false end, channeling = function() return nil end,
  auras = function(g) local t = {} for _, id in ipairs(on[g] or {}) do t[#t + 1] = { spell = id, mine = true } end return t end,
  sight = function() return seen end,
  cast = function(id, g) log[#log + 1] = NAMES[id] .. " " .. tostring(g) end, use_item = function() log[#log + 1] = "drink" end,
  cancel_aura = function(id) log[#log + 1] = "cancel " .. NAMES[id] end, stop = function() log[#log + 1] = "stop" end,
  log = function() end, uses = function() return {} end, group = function() return {} end }, { __index = function() return function() end end })
local bad = 0
local water = { guid = "water", name = "Dew", entry = 1, count = 20, slot = 30, use_spell = 5, required_level = 1 }
-- s.hp: the tank's share of 9,000 health.
local function run(call, s)
  rank = s.gives or {}
  inc, memory, log = {}, s.memory or {}, {}
  book, cooling, seen = BOOK[s.class or 5], s.cooling or {}, s.seen
  on = { tank = { s.wound == false and OTHER or WOUND }, me = s.mine or { 14, 15 } }
  if s.role then include("talents").role = s.role end
  local tank = { guid = "tank", name = "Tank", hostile = false, is_player = true, in_party = s.party ~= false, health = s.hp * 9000, max_health = 9000, distance = s.far or 10,
    x = 5, y = 0, z = 0, bearing = 0, entry = 0, level = 60, power_type = 1, class = 1 }
  local o = { guid = "me", class = s.class or 5, tick = 1000, time = 250, level = 60, map = 547, health = 1000, max_health = 1000, power = (s.mana or 0.5) * 1000, max_power = 1000, power_type = 0,
    base_mana = 1000, x = 0, y = 0, z = 0, facing = 0, moving = false, in_combat = s.combat or false, move_remaining = 0, units = { tank, s.other }, auras = {}, items = { water }, presses = {}, free_slots = 5 }
  local r = include("class")[call](o)
  return table.concat(log, ", "), r and true or false
end
local function T(title, call, s, want, used)
  local got, r = run(call, s)
  local ok = got == want and r == used
  if not ok then bad = bad + 1 end
  print((ok and "ok   " or "WRONG") .. " " .. title .. " -> " .. got .. " " .. tostring(r) .. (ok and "" or "   wanted: " .. want .. " " .. tostring(used)))
end
local late = { [6] = true, [2] = true }   -- Penance and Renew cooling
T("wound, 95%, nothing else wrong: healed", "tend", { hp = 0.95 }, "Penance tank", true)
T("wound, 450 short: the quick heal fills it", "tend", { hp = 0.95, cooling = late }, "Flash Heal tank", true)
T("wound, 1,800 short: the big one", "tend", { hp = 0.8, cooling = late }, "Greater Heal tank", true)
T("wound, between two heals: do not sit down", "tend", { hp = 0.8, memory = { pressed = 999 } }, "", true)
T("wound, no mana for a heal: free to drink", "tend", { hp = 0.8, mana = 0.1, cooling = late }, "", false)
T("wound, full health: nothing to do", "tend", { hp = 1 }, "", false)
T("another bleed: not ours to fill", "tend", { hp = 0.95, wound = false }, "", false)
T("wound on a stranger: no", "tend", { hp = 0.95, party = false }, "", false)
T("wound out of sight: free to drink", "tend", { hp = 0.8, seen = false }, "", false)
T("wound out of reach: free to drink", "tend", { hp = 0.8, far = 60 }, "", false)
T("rest, wound at 95%, low on mana: heal, no drink", "rest", { hp = 0.95, mana = 0.4, cooling = late }, "Flash Heal tank", true)
T("rest, already drinking: heal", "rest", { hp = 0.8, mana = 0.6, cooling = late, mine = { 5, 14, 15 } }, "Greater Heal tank", true)
T("rest, no wound, 95%: drink as before", "rest", { hp = 0.95, mana = 0.4, wound = false }, "drink", true)
T("in the fight, wound at 95%: healed at once", "support", { hp = 0.95, combat = true, cooling = late }, "Flash Heal tank", true)
T("in the fight, no wound, 95%: nothing", "support", { hp = 0.95, combat = true, wound = false }, "", false)
T("paladin after the fight", "tend", { class = 2, hp = 0.8, mine = {} }, "Holy Light tank", true)
T("paladin who deals damage, in the fight: no", "support", { class = 2, hp = 0.95, combat = true, mine = {} }, "", false)
T("paladin who heals, in the fight", "support", { class = 2, hp = 0.96, combat = true, mine = {}, role = "healer" }, "Flash of Light tank", true)
T("shaman after the fight", "tend", { class = 7, hp = 0.8, mine = {} }, "Healing Wave tank", true)
T("druid after the fight", "tend", { class = 11, hp = 0.8, mine = {} }, "Regrowth tank", true)
T("bear after the fight: out of the form first", "tend", { class = 11, hp = 0.8, mine = { 13 } }, "cancel Dire Bear Form", true)
T("17%, as at Rokmar's end: the shield first", "tend", { hp = 0.17 }, "Power Word: Shield tank", true)
T("17%, shielded, Penance and Renew cooling: the quick heal", "tend", { hp = 0.17, cooling = { [2] = true, [6] = true, [16] = true } }, "Flash Heal tank", true)
T("paladin, the wounded at 17%: the big heal", "tend", { class = 2, hp = 0.17, mine = {} }, "Holy Light tank", true)
local dying = { guid = "mage", name = "Mage", hostile = false, is_player = true, in_party = true, health = 300, max_health = 3000, distance = 10, x = 5, y = 5, z = 0, bearing = 0, entry = 0,
  level = 60, power_type = 0, class = 8 }
T("another nearly dead: that one first", "tend", { hp = 0.8, other = dying, cooling = { [2] = true, [6] = true, [16] = true } }, "Flash Heal mage", true)
-- Every heal by the rank known (Vanndar, 26 Dec): health for the mana.
local ogre = { guid = "ogre", hostile = true, is_player = false, health = 1000, max_health = 1000, distance = 12, x = 12, y = 0, z = 0, bearing = 0, target = "tank", entry = 0, level = 60 }
T("level 64's ranks, the tank at 50%: Greater Heal", "support", { hp = 0.5, combat = true, wound = false, other = ogre, gives = { [1] = 913 }, cooling = late }, "Greater Heal tank", true)
T("level 80, Greater Heal rank 5, Flash Heal rank 11: Flash Heal", "support", { hp = 0.5, combat = true, wound = false, other = ogre, gives = { [1] = 1887 }, cooling = late }, "Flash Heal tank", true)
T("level 80, both at their last rank: Greater Heal", "support", { hp = 0.5, combat = true, wound = false, other = ogre, gives = { [1] = 1887, [3] = 3950 }, cooling = late }, "Greater Heal tank", true)
T("level 36, Heal rank 4 and Flash Heal rank 3: Heal", "support", { hp = 0.5, combat = true, wound = false, other = ogre, gives = { [1] = 327 }, cooling = { [2] = true, [6] = true, [3] = true } }, "Heal tank", true)
T("a wound 4,500 short, Flash Heal the better rank: Flash Heal", "tend", { hp = 0.5, gives = { [1] = 1887 }, cooling = late }, "Flash Heal tank", true)
if bad > 0 then error("failed: " .. bad .. " wrong") end
