-- A shaman, druid or paladin named the healer of a five met by chance (company.lua, `mends`), in a fight of
-- the party's own: the hurt tank gets the heal, and with nobody hurt that one strikes nothing and stays out of
-- melee, its mana full or not. The same class as one of the damage strikes, as before.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local BOOK = { [7] = { "Healing Wave", "Lesser Healing Wave", "Lightning Bolt", "Ancestral Spirit" }, [11] = { "Healing Touch", "Regrowth", "Rejuvenation", "Wrath", "Revive" },
               [2] = { "Holy Light", "Flash of Light", "Crusader Strike", "Redemption" } }
local HEALS = { ["Healing Wave"] = true, ["Lesser Healing Wave"] = true, ["Healing Touch"] = true, ["Regrowth"] = true, ["Rejuvenation"] = true, ["Holy Light"] = true, ["Flash of Light"] = true }
local LEAD, FOE, ME = "000000000000015B", "F130000600000031", "000000000000015C"
local function fight(class, name, tank)
  for k in pairs(inc) do inc[k] = nil end
  local store, pressed, near, names, book = nil, {}, 0, {}, {}
  for i, n in ipairs(BOOK[class]) do names[100 + i] = n book[i] = { id = 100 + i, name = n, level = 28 } end
  local function press(id, guid) pressed[#pressed + 1] = { names[id], guid } return #pressed end
  wb = setmetatable({ name = name, keep = function(t) store = t return true end, kept = function() return store end,
    spellbook = function() return book end, spell_count = function() return #book end,
    spell = function(id) return names[id] and { name = names[id], cost = 50, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 2, range = names[id] == "Crusader Strike" and 5 or 40, range_min = 0, range_friend = 40,
                                  effects = { HEALS[names[id]] and 10 or 2, 0, 0 }, points = { 300, 0, 0 }, auras = { 0, 0, 0 }, targets = { 21, 0, 0 } } end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, auras = function() return {} end, items = function() return {} end, skills = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, channeling = none, sight = function() return true end,
    attack = function(g) pressed[#pressed + 1] = { "attack", g } return true end,
    approach = function(g) if g == FOE then near = near + 1 end return true end, move_to = function() return true end, cast = press, press = press }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("party Tanko Healo Mago Lokko Roga smlib")
  memory.woke, memory.inside = "used", true
  for tick = 1, 40 do
    local t = 5000 + tick
    local o = { tick = t, time = t / 4, guid = ME, map = 189, x = 0, y = 0, z = 0, facing = 0, health = 1200, max_health = 1200, power = 1500, max_power = 1600, power_type = 0, base_mana = 700,
                level = 30, class = class, race = 8, money = 10000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, quests = {}, in_combat = true, moving = false,
                move_remaining = 0, dead = false, ghost = false }
    o.units = { { guid = FOE, entry = 4283, name = "Scarlet Sentry", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400, x = 17, y = 0, z = 0, distance = 17, bearing = 0,
                  unit_flags = 0x80000, target = LEAD, level = 31, moving = false, power = 0, max_power = 0, power_type = 1 },
                { guid = LEAD, name = "Tanko", class = 1, is_player = true, in_party = true, hostile = false, dead = false, x = 14, y = 0, z = 0, distance = 14, bearing = 0, health = tank, max_health = 1500, power_type = 1,
                  power = 0, max_power = 1000, unit_flags = 0x80000, level = 30, moving = false } }
    o.party[1] = { name = "Tanko", guid = LEAD, in_view = true, online = true, distance = 14, x = 14, y = 0, z = 0, health = tank, max_health = 1500, power = 0, max_power = 1000, power_type = 1, level = 30, dead = false }
    memory.now = o.time
    on_message("Tanko", string.format("st fight 189 14.0 0.0 0.0 %s 14.0 0.0 0.0 none 0 0", FOE))
    decide(o)
  end
  local healed, struck = false, near > 0
  for _, p in ipairs(pressed) do
    if HEALS[p[1]] and p[2] == LEAD then healed = true elseif p[2] == FOE then struck = p[1] end
  end
  return healed, struck
end
for class, what in pairs({ [7] = "shaman", [11] = "druid", [2] = "paladin" }) do
  local healed, struck = fight(class, "Healo", 1000)
  expect(healed and not struck, "a " .. what .. " as the healer, the tank at two thirds: healed, nobody struck", tostring(healed) .. " " .. tostring(struck))
  healed, struck = fight(class, "Healo", 1500)
  expect(not healed and not struck, "and the tank whole: no heal, and nobody struck", tostring(healed) .. " " .. tostring(struck))
  healed, struck = fight(class, "Mago", 1500)
  expect(struck, "a " .. what .. " who is not the healer: strikes", tostring(struck))
end
if bad > 0 then error("failed: " .. bad) end
