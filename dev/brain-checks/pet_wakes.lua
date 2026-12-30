-- A pet is not sent at one that stands by others who sleep. (Zul'Farrak, 29
-- December 2026, Tuldan's five 18:18:43: a Sandfury Shadowcaster at 1660 902
-- shot at from 1612 874, three Witch Doctors at 1670 896, 1664 911 and 1672
-- 906; all three in the fight seven to ten seconds later, on none of us.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ME, LEAD, HEAL, PET, FOE = "0000000000000162", "000000000000015B", "0000000000000401", "F140000000000009", "F130001610000059"
local said, did
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(did, ", ") .. " / " .. table.concat(said, " | ") end
local function count(w) local n = 0 for _, d in ipairs(did) do if d == w then n = n + 1 end end return n end

-- opt: phase; others: those who stand by it (true: the three; "fight": they are in the fight; "far": 30 yards from it);
-- tank: where he stands; entry; gone: from that tick on nobody stands by it.
local function scene(opt)
  said, did = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Ragsyn", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, sight = function() return true end, pet = function() return PET end, pet_spells = function() return {} end,
    pet_mode = function(m) did[#did + 1] = m end, pet_follow = function() did[#did + 1] = "follow" end, pet_attack = function(g) did[#did + 1] = g == FOE and "bite" or "bite another" end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance zf")
  memory.woke, memory.inside, memory.shop, memory.on_map, memory.arrived = "used", true, false, 209, 0
  for tick = 1, opt.ticks or 30 do
    local t = tick + 6000
    local x, y = 1628, 884
    local o = { tick = t, time = t / 4, guid = ME, map = 209, x = x, y = y, z = 9, facing = 0, health = 1900, max_health = 1900, power = 1500, max_power = 2000, power_type = 0, base_mana = 800,
                level = 46, class = opt.class or 3, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false,
                move_remaining = 0, dead = false, ghost = false }
    local function gap(a, b) return math.sqrt((a - x) ^ 2 + (b - y) ^ 2) end
    local function unit(guid, entry, name, ux, uy, target)
      o.units[#o.units + 1] = { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, health = 4000, max_health = 4400, level = 45, x = ux, y = uy, z = 9,
                                distance = gap(ux, uy), unit_flags = target and 0x80000 or 0, target = target, targeting_me = target == ME, moving = false, faction = 37, facing = 0, bearing = 0 }
    end
    local tank = opt.tank or { 1624, 882 }
    for i, m in ipairs({ { LEAD, "Ragdan", 1, tank[1], tank[2] }, { HEAL, "Ragmir", 5, 1622, 880 } }) do
      o.units[#o.units + 1] = { guid = m[1], name = m[2], class = m[3], is_player = true, hostile = false, dead = false, x = m[4], y = m[5], z = 9, distance = gap(m[4], m[5]), health = 2000, max_health = 2000 }
      o.party[i] = { name = m[2], guid = m[1], unit = i, in_view = true, online = true, distance = gap(m[4], m[5]), x = m[4], y = m[5], z = 9, health = 2000, max_health = 2000, power = 900, max_power = 1000,
                     power_type = i == 1 and 1 or 0, level = 46, dead = false }
    end
    unit(FOE, opt.entry or 5648, "Sandfury Shadowcaster", 1652, 900, LEAD)
    if opt.others and not (opt.gone and tick >= opt.gone) then
      local off = opt.others == "far" and 34 or 0
      for i, p in ipairs({ { 1662, 894 }, { 1656, 909 }, { 1664, 904 } }) do
        unit(string.format("F1300016120000%02X", i), 5650, "Sandfury Witch Doctor", p[1] + off, p[2], opt.others == "fight" and LEAD or nil)
      end
    end
    memory.now = o.time
    on_message("Ragdan", string.format("st %s 209 1620.0 880.0 9.0 %s 0.0 0.0 0.0 none 0 0 0", opt.phase or "shoot", FOE))
    decide(o)
  end
end

scene({ others = true })
expect(count("bite") == 0 and has("the pet stays with us: Sandfury Shadowcaster"), "told to shoot one with three asleep by it: the pet stays", all())
expect(count("passive") == 1 and count("follow") == 1 and count("defensive") == 0, "on passive and at our side, told once", all())
scene({ others = true, phase = "fight" })
expect(count("bite") == 0, "in the fight, from our ground: the same", all())
scene({ others = true, class = 9 })
expect(count("bite") == 0, "a warlock's: the same", all())
scene({})
expect(count("bite") > 0 and count("passive") == 0, "nobody by it: sent, as before", all())
scene({ others = "far" })
expect(count("bite") > 0, "the others over twenty yards from it: sent", all())
scene({ others = "fight" })
expect(count("bite") > 0, "the others in the fight already: sent", all())
scene({ others = true, tank = { 1648, 898 } })
expect(count("bite") > 0, "the tank stands at it: sent", all())
scene({ others = true, entry = 7275 })
expect(count("bite") > 0, "one that summons while it lives: sent", all())
scene({ others = true, gone = 15 })
expect(count("bite") > 0 and did[1] == "passive" and count("defensive") == 1, "nobody by it any more: on defensive again and sent", all())

-- The fight over: on defensive again five seconds later, whoever we fight next.
do
  local class = include("class")
  did = {}
  local function o(t) return { guid = ME, class = 3, map = 209, tick = t, time = t / 4, level = 46, health = 9, max_health = 9, power = 9, max_power = 9, power_type = 0, base_mana = 5, x = 0, y = 0, z = 0,
                               in_combat = false, units = {}, auras = {}, presses = {}, items = {}, moving = false, party = {} } end
  memory.pet_stays = nil
  class.pet_stay(o(7000))
  for t = 7001, 7030 do class.taming(o(t)) end
  expect(count("passive") == 1 and count("defensive") == 1, "out of the fight: on defensive again, once", table.concat(did, ", "))
  did = {}
  memory.pet_stays = "x"
  class.taming(o(7040))
  expect(memory.pet_stays == nil, "memory of another shape: begun anew")
end

-- Beside the other rules for a pet (Jaina's read of PR 2080).
do
  local class = include("class")
  local function o(t, units) return { guid = ME, class = 9, map = 209, tick = t, time = t / 4, level = 46, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 500,
                                      x = 0, y = 0, z = 0, in_combat = true, attacking = false, units = units or {}, auras = {}, presses = {}, items = {}, moving = false, party = {} } end
  did, memory.pet_stays, memory.pet_heel, memory.let_be, memory.pet_on, memory.pet_mode = {}, nil, nil, nil, nil, PET
  memory.pet_holds = { guid = "F1", pet = PET, tick = 8000 }
  expect(class.pet_stay(o(8000)) == false and #did == 0, "she holds one this tick: not called off it", table.concat(did, ", "))
  expect(class.pet_stay(o(8001)) == true and count("follow") == 1, "she holds none any more: to our side", table.concat(did, ", "))
  memory.pet_holds = nil
  local foe = { guid = FOE, entry = 5648, name = "Sandfury Shadowcaster", level = 45, hostile = true, dead = false, health = 4000, max_health = 4400, is_player = false, x = 20, y = 0, z = 0, distance = 20,
                bearing = 0, target = ME, targeting_me = true }
  for _, rule in ipairs({ "pet_heel", "let_be" }) do
    did, memory.pet_stays, memory.pet_heel, memory.let_be, memory.pet_mode = {}, nil, nil, nil, PET
    class.pet_stay(o(8100))
    memory[rule] = { pet = PET, at = 8101, tick = 8101, guid = "F2" }
    class.fight(o(8101, { foe }), foe)
    expect(count("defensive") == 0, rule .. " has it on passive too: left so when we fight another", table.concat(did, ", "))
    expect(memory.pet_stays == nil, "and ours is over", type(memory.pet_stays))
  end
end
if bad > 0 then error("failed: " .. bad) end
