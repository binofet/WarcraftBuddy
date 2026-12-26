-- Our warlock keeps a soulstone on the healer, at a rest, before the drinking (dungeon/lay_stone.lua).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { "Guxdan", "Nusbel", "Delzin", "Joxfay", "Bexhil" }
local CLASS = { 1, 5, 8, 9, 3 }
local function guid(i) return string.format("%016x", 0x15a + i) end
local said, asked, drank
local function scene(o2)
  said, asked, drank = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  local i = o2.who or 4
  wb = setmetatable({ name = NAMES[i], log = function(t) said[#said + 1] = t end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, kept = function() return {} end, sight = function() return true end },
    { __index = function() return none end })
  if not o2.old_client then wb.self_raise = function() return nil end end
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smgy")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, o2.map or 189, 0
  include("camp").consume = function() drank = drank + 1 return true end
  if o2.no_call then include("class").lay_stone = nil else
    include("class").lay_stone = function(_, g)
      asked[#asked + 1] = g
      if o2.answer then return false, o2.answer end
      if #asked <= 6 then return true end
      return false, "done", 1800
    end
  end
  for t = 1, 60 do
    local tick = 1000 + t
    local o = { tick = tick, time = tick / 4, guid = guid(i), map = o2.map or 189, x = 1700, y = -300, z = 18, facing = 0, health = 900, max_health = 900, power = 500, max_power = 1000,
      power_type = i == 1 and 1 or 0, base_mana = 600, level = 28, class = CLASS[i], race = 1, money = 1000, free_slots = 20, items = {}, units = {}, objects = {}, errands = {},
      presses = {}, auras = {}, in_combat = o2.fight or false, moving = o2.moving or false, move_remaining = 0, dead = false, ghost = false, party = {} }
    memory.now = o.time
    for k = 1, 5 do
      if k ~= i then
        local dead = k == 2 and o2.healer_dead or false
        o.units[#o.units + 1] = { guid = guid(k), name = NAMES[k], class = CLASS[k], is_player = true, hostile = false, dead = dead, x = 1703, y = -300, z = 18, distance = 3,
          health = 900, max_health = 900, level = 28, unit_flags = 0 }
        o.party[#o.party + 1] = { name = NAMES[k], guid = guid(k), unit = #o.units, online = true, in_view = true, dead = dead, health = 900, max_health = 900,
          x = 1703, y = -300, z = 18, distance = 3, power = 500, max_power = 1000, power_type = 0, level = 28 }
      end
    end
    if type(memory.heard) ~= "table" then memory.heard = {} end
    memory.heard["nusbel"] = { time = tick / 4, map = o.map, role = "healer", close = true, dead = o2.healer_dead or nil }
    on_message("Guxdan", string.format("st rest %d 1703.0 -300.0 18.0 none 1703.0 -300.0 18.0 none 0 0 0", o.map))
    decide(o)
  end
end
local function all() return #asked .. " asked, drank " .. drank .. " | " .. table.concat(said, " | ") end
scene({})
expect(#asked >= 7 and asked[1] == guid(2), "the warlock at a rest: laid on the healer", all())
expect(drank > 0, "then the drinking", all())
scene({ answer = "no shard" })
local n = 0 for _, s in ipairs(said) do if string.find(s, "no soulstone on Nusbel: no shard", 1, true) then n = n + 1 end end
expect(n == 1 and drank > 0, "no shard: said once, the drinking goes on", all())
scene({ answer = "cooldown" })
expect(drank > 0 and not string.find(all(), "no soulstone", 1, true), "laid a while ago: nothing said", all())
scene({ who = 3 }) expect(#asked == 0 and drank > 0, "the mage: not asked", all())
scene({ map = 0 }) expect(#asked == 0, "outside: not", all())
scene({ healer_dead = true }) expect(#asked == 0, "the healer dead: not", all())
scene({ moving = true }) expect(#asked == 0, "on the way: not", all())
scene({ old_client = true }) expect(#asked == 0 and drank > 0, "a client that cannot use a stone: not", all())
scene({ no_call = true }) expect(drank > 0, "a class file without the call: as before", all())
if bad > 0 then error("failed: " .. bad) end
