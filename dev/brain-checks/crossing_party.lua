-- The party's side of crossing.lua: a Horde leader in Orgrimmar whose dungeon is
-- the Deadmines sets out for the ship instead of asking to be placed; a member
-- told so goes too; an Alliance leader walks as before.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, told, walked = {}, {}, {}
local none = function() end
local function base(name, key)
  said, told, walked = {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(s) said[#said + 1] = s end, tell = function(to, t) told[#told + 1] = to .. ": " .. t end,
    move_to = function(x, y) walked[#walked + 1] = string.format("%.0f %.0f", x, y) return true end, approach = function() return true end,
    transports = function() return {} end, riding = none, board = none, alight = none, items = function() return {} end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, sight = function() return true end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (key or "dm"))
  memory.woke, memory.on_map, memory.arrived, memory.shop = "used", 1, 0, false
end
local function tick(t, race, me, other, at)
  local o = { tick = 1000 + t, time = 250 + t / 4, guid = "000000000000015c", map = MAP or 1, x = 1600, y = -4400, z = 10, facing = 0, race = race,
              health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 900, level = 24, class = 5, money = 0, free_slots = 9,
              items = {}, units = {}, errands = {}, auras = {}, objects = {}, presses = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false,
              party = {} }
  for i, n in ipairs({ other, "Berzin", "Desfay", "Bertok" }) do
    o.party[i] = { name = n, guid = "000000000000015" .. i, online = true, in_view = true, x = 1601, y = -4400, z = 10, distance = 1,
                   health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 24, dead = false }
    if memory.heard == nil then memory.heard = {} end
  end
  if at then
    o.x, o.y, o.z = at.x, at.y, at.z
    for i, m in ipairs(o.party) do m.x, m.y, m.z = at.x + i, at.y, at.z end
  end
  memory.now = o.time
  decide(o)
end
local function has(list, text) for _, s in ipairs(list) do if string.find(s, text, 1, true) then return s end end end
base("Husdan")
for t = 1, 200 do tick(t, 2, "Husdan", "Berbel") if memory.crossing then break end end
for t = 201, 230 do tick(t, 2, "Husdan", "Berbel") end
expect(has(said, "crossing: to The Deadmines by the Orgrimmar-Grom'gol zeppelin"), "a Horde leader: to the ship", table.concat(said, " | "))
expect(has(told, "berbel: cross dm go") and has(walked, "1362 -4636"), "says so, and walks to the tower", table.concat(told, " | ") .. " " .. table.concat(walked, ","))
base("Berbel")
for t = 1, 40 do
  if t % 10 == 5 then on_message("Husdan", "cross dm go") end
  tick(t, 2, "Berbel", "Husdan")
end
expect(has(walked, "1362 -4636") and has(told, "husdan: crossat dm coming"), "a member told so: the same, and tells the leader where it is", table.concat(walked, ",") .. table.concat(told, "|"))
base("Husdan")
for t = 1, 200 do tick(t, 1, "Husdan", "Berbel") end
expect(not has(said, "crossing:"), "an Alliance leader: no ship", "")
-- The Horde to the Scarlet Library: over by the zeppelin, and from the tower in Tirisfal on foot to its door.
base("Husdan", "smlib")
for t = 1, 230 do tick(t, 2, "Husdan", "Berbel") end
expect(has(said, "by the Undercity-Orgrimmar zeppelin") and not has(said, "PLACE US"), "the Library: to the ship, no placement asked", table.concat(said, " | "))
base("Husdan", "smlib")
memory.on_map = 0
MAP = 0
wb.path = function(x, y, z) return { length = 1635, points = { { x, y, z or 0 } } } end
for t = 1, 200 do tick(t, 2, "Husdan", "Berbel", { x = 2066.8, y = 290.2, z = 97.0 }) end
MAP = nil
expect(has(walked, "2871 -820") and not has(said, "PLACE US") and not has(said, "crossing:"), "at the tower in Tirisfal: on foot to the door", table.concat(walked, ",") .. " | " .. table.concat(said, " | "))
-- The Alliance to Ragefire Chasm, by land: together to where we undress, not to the door; the word is given there.
base("Guxdan", "rfc")
for t = 1, 200 do tick(t, 1, "Guxdan", "Nusbel", { x = -956.7, y = -3754.7, z = 5.3 }) end
expect(has(walked, "1131 -4352") and not has(walked, "1814 -4419") and not has(said, "PLACE US") and not has(said, "crossing:"),
       "from Ratchet: walks to where we undress, not to the door, and asks for no placement", table.concat(walked, ",") .. " | " .. table.concat(said, " | "))
for t = 201, 260 do tick(t, 1, "Guxdan", "Nusbel", { x = 1130.7, y = -4352.0, z = 25.6 }) end
expect(has(said, "through the other side's guards: undressed from here") and has(told, "nusbel: cross rfc go"), "there: the word to all", table.concat(said, " | "))
-- Set down at Grom'gol for the Stockade: one round to the smith there, no farther; then on. (Ragdan's
-- five, 2026-12-27 07:16:01: off for the healer's potions and lesson, a thousand yards south.)
local function landed(smith_at)
  base("Ragdan", "stocks")
  memory.on_map, memory.sailed, memory.shop = 0, "stocks", nil
  wb.home = function() return 1, -618, -4251 end
  wb.path = function(x, y, z) return { length = 50, points = { { x, y, z or 0 } } } end
  wb.services = function(kind, class)
    if kind == 4096 then return { { entry = 1146, x = -12441 + smith_at, y = 215, z = 31, distance = smith_at } } end
    return { { entry = 1, x = -13441, y = 215, z = 31, distance = 1000 } }   -- the trainers, far south
  end
  local at = { x = -12441.3, y = 215.0, z = 31.3 }
  for t = 1, 400 do
    if t % 8 == 1 then on_message("Ragmir", "nd pt") end
    if type(memory.heard) == "table" and type(memory.heard.ragmir) == "table" then memory.heard.ragmir.needs, memory.heard.ragmir.short, memory.heard.ragmir.time = true, "pt", 250 + t / 4 end
    if t == 200 then memory.shop = false memory.shop_quit = { map = 0, x = -13441, y = 215 } end   -- the round done, and asked anew 500 yards on
    MAP = 0
    tick(t, 2, "Ragdan", "Ragmir", at)
    MAP = nil
  end
  local rounds = 0
  for _, s in ipairs(said) do if string.find(s, "off to the smith", 1, true) then rounds = rounds + 1 end end
  return rounds, table.concat(said, " | "), table.concat(walked, ",")
end
local rounds, all, way = landed(44)
expect(rounds == 1 and has(said, "then 0 more stops"), "landed, a smith 44 yards off: one round, to him alone", rounds .. " " .. all)
rounds, all, way = landed(900)
expect(rounds == 0 and has(said, "no smith in this town, on as we are") and not string.find(way, "-11541 215", 1, true), "the nearest smith 900 yards off: on as we are", rounds .. " " .. all .. " " .. way)
if bad > 0 then error("failed: " .. bad) end
