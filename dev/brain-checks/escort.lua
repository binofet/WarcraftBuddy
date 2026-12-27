-- Companions to a player who leads by hand (dungeon/escort.lua): his
-- invitation only; they never start a fight, join the one he is in, keep up
-- with him, and out of his party stand still. Against a stand-in harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local acts, said = {}, {}
local function did(what) return function(...) acts[#acts + 1] = { what, ... } return true end end
local none = function() end
wb = setmetatable({
  name = "Mira",
  accept_invite = did("accept"), decline_invite = did("decline"),
  move_to = did("move"), approach = did("approach"), attack = did("attack"), cast = did("cast"),
  log = function(text) said[#said + 1] = text end,
  -- A mage's one spell: Frostbolt.
  spellbook = function() return { { id = 116, name = "Frostbolt", level = 60 } } end, spell_count = function() return 1 end,
  spell = function(i) return i == 116 and { name = "Frostbolt", cost = 50, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30,
                                             range_min = 0, range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
  cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end, uses = function() return {} end,
  auras = function() return {} end, channeling = function() return nil end, item = function() return nil end,
}, { __index = function(_, k) return function(...) if FIGHTING then acts[#acts + 1] = { k } end end end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()

local function count(what)
  local n = 0
  for _, a in ipairs(acts) do if a[1] == what then n = n + 1 end end
  return n
end

-- Invitations: none taken before the leader is named; then his only.
on_invite("Somebody")
expect(count("accept") == 0, "with no leader named, no invitation is taken", count("accept"))
on_input("leader Stonehoof")
on_invite("Somebody")
on_invite("Stonehoof")
expect(count("accept") == 1 and count("decline") == 2, "then only the leader's", count("accept") .. "/" .. count("decline"))
-- A restart: he is remembered, with whatever else is kept; "leader none" forgets him.
do
  local file, had, was = { artisan = { on = true } }, memory, acts
  wb.kept, wb.keep = function() return file end, function(k) file = k end
  on_input("leader Stonehoof")
  memory, acts = {}, {}
  on_invite("Stonehoof")
  expect(count("accept") == 1 and file.artisan.on, "after a restart the leader's invitation is still taken", count("accept"))
  on_input("leader none")
  memory, acts = {}, {}
  on_invite("Stonehoof")
  expect(count("accept") == 0, "and no longer once told none", count("accept"))
  wb.kept, wb.keep, memory, acts = nil, nil, had, was
end

local LEAD, MOB = "0000000000000a01", "f130000000000b01"
local function obs(tick, units, party)
  return { tick = tick, time = tick / 4, guid = "0000000000000a02", map = 229, x = 0, y = 0, z = 0, facing = 0, class = 8,
           health = 4000, max_health = 4000, power = 6000, max_power = 6000, power_type = 0, level = 60, base_mana = 1500, attack_target = nil,
           money = 0, free_slots = 20, items = {}, units = units, party = party, errands = {}, presses = {}, auras = {}, bar = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function lead_unit(x, moving, target)
  return { guid = LEAD, name = "Stonehoof", is_player = true, hostile = false, class = 1, x = x, y = 0, z = 0, distance = math.abs(x),
           health = 9000, max_health = 9000, moving = moving, target = target, unit_flags = 0, auras = {} }
end
local function mob(target, health)
  return { guid = MOB, entry = 9200, hostile = true, x = 25, y = 0, z = 0, distance = 25, bearing = 0, health = health or 5000,
           max_health = 5000, target = target, unit_flags = 0, power_type = 0, max_power = 0, auras = {} }
end
local party = { { guid = LEAD, name = "Stonehoof", is_leader = true, in_view = true, x = 6, y = 0, distance = 6, health = 9000, max_health = 9000 } }

-- A creature that is not fighting anyone, beside him: left alone.
acts = {}
for t = 1, 20 do decide(obs(t, { lead_unit(6, false), mob(nil) }, party)) end
expect(count("attack") + count("cast") + count("approach") == 0, "a creature nobody is fighting is left alone",
       count("attack") .. " " .. count("cast") .. " " .. count("approach"))

-- He is fighting it: we join in.
acts = {}
FIGHTING = true
for t = 21, 40 do
  local o = obs(t, { lead_unit(6, false, MOB), mob(LEAD, 4000) }, party)
  o.in_combat = true
  decide(o)
end
FIGHTING = false
local names = {}
for _, a in ipairs(acts) do names[a[1]] = true end
local list = {}
for k in pairs(names) do list[#list + 1] = k end
expect(count("attack") + count("cast") + count("approach") + count("move") > 0, "one he is fighting is fought", table.concat(list, ","))

-- He walks off 30 yards: we follow.
acts = {}
for t = 41, 50 do decide(obs(t, { lead_unit(30, true) }, { { guid = LEAD, name = "Stonehoof", is_leader = true, in_view = true, x = 30, y = 0, distance = 30, health = 9000, max_health = 9000 } })) end
expect(count("move") > 0, "and when he walks off, we keep up", count("move"))

-- In a party led by someone else: standing by, no moving.
acts = {}
for t = 51, 70 do decide(obs(t, { lead_unit(30, true) }, { { guid = "0000000000000a09", name = "Other", is_leader = true, in_view = true, x = 30, y = 0, distance = 30 } })) end
expect(count("move") + count("approach") == 0, "in another's party it stands by", #acts)

-- Dead, one of the party offers to raise us: taken. A stranger's offer is not.
local OFFER
wb.resurrect_offer = function() if OFFER then return OFFER[1], OFFER[2] end end
wb.accept_resurrect, wb.release = did("raised"), did("release")
local function dead(tick, units, party)
  local o = obs(tick, units, party)
  o.dead, o.health = true, 0
  return o
end
acts, memory.died = {}, nil
OFFER = { "0000000000000a77", "Stranger" }
for t = 100, 110 do decide(dead(t, { lead_unit(6, false) }, party)) end
expect(count("raised") == 0, "a stranger's resurrection is not taken", count("raised"))
OFFER = { LEAD, "Stonehoof" }
for t = 111, 115 do decide(dead(t, { lead_unit(6, false) }, party)) end
expect(count("raised") > 0, "the leader's is", count("raised"))
OFFER = nil

-- Dead with no healer near: let go once the fight is over. With the priest
-- alive beside us: wait for him.
local PRIEST = "0000000000000a03"
local function priest_unit(is_dead)
  return { guid = PRIEST, name = "Arlen", is_player = true, hostile = false, class = 5, x = 5, y = 0, z = 0, distance = 5,
           health = is_dead and 0 or 3000, max_health = 3000, dead = is_dead, unit_flags = 0, auras = {} }
end
local with_priest = { party[1], { guid = PRIEST, name = "Arlen", in_view = true, x = 5, y = 0, distance = 5, health = 3000, max_health = 3000 } }
acts, memory.died = {}, nil
for t = 200, 260 do decide(dead(t, { lead_unit(6, false) }, party)) end
expect(count("release") > 0, "no healer near: released after the fight", count("release"))
acts, memory.died = {}, nil
for t = 300, 500 do decide(dead(t, { lead_unit(6, false), priest_unit(false) }, with_priest)) end
expect(count("release") == 0, "the priest alive beside us: waited for", count("release"))

-- Summons: from the leader, out of a fight, taken; from a stranger, declined.
local SUMMON
wb.summon_offer = function() if SUMMON then return SUMMON, 100 end end
wb.player_name = function(g) return g == LEAD and "Stonehoof" or "Stranger" end
wb.accept_summon, wb.decline_summon = did("summoned"), did("declined")
acts, memory.died = {}, nil
SUMMON = "0000000000000a77"
decide(obs(600, { lead_unit(6, false) }, party))
expect(count("declined") == 1 and count("summoned") == 0, "a stranger's summons is declined", count("declined"))
SUMMON = LEAD
local fighting = obs(601, { lead_unit(6, false) }, party)
fighting.in_combat = true
decide(fighting)
expect(count("summoned") == 0, "not taken in a fight", count("summoned"))
decide(obs(602, { lead_unit(6, false) }, party))
expect(count("summoned") == 1, "taken from the leader out of one", count("summoned"))
SUMMON = nil

-- The priest, after the fight, raises one of the party who lies dead in reach.
local oldbook, oldcount, oldspell = wb.spellbook, wb.spell_count, wb.spell
local BOOK = { { id = 2006, name = "Resurrection", level = 60 }, { id = 458, name = "Horse", level = 40 } }
local SPELLS = {
  [2006] = { name = "Resurrection", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 10000, range = 30, range_min = 0,
             range_friend = 30, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } },
  [458] = { name = "Horse", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 0, range_min = 0,
            range_friend = 0, effects = { 6, 6, 0 }, points = { 0, 60, 0 }, auras = { 78, 32, 0 }, targets = { 0, 0, 0 } },
}
wb.spellbook, wb.spell_count = function() return BOOK end, function() return 2 end
wb.spell = function(i) return SPELLS[i] end
local casts = {}
wb.cast = function(id, guid) casts[#casts + 1] = (SPELLS[id] and SPELLS[id].name or id) .. " " .. tostring(guid) return true end
acts, memory.died = {}, nil
local o = obs(700, { lead_unit(6, false), priest_unit(true) },
              { party[1], { guid = PRIEST, name = "Arlen", in_view = true, dead = true, x = 5, y = 0, distance = 5, health = 0, max_health = 3000 } })
o.class = 5
decide(o)
expect(casts[1] == "Resurrection " .. PRIEST, "the priest raises a dead member after the fight", table.concat(casts, ", "))

-- He rides off: so do we, on our own mount.
casts = {}
wb.auras = function(g) if g == LEAD then return { { spell = 458 } } end return {} end
wb.mounted = function() return false end
for t = 800, 806 do decide(obs(t, { lead_unit(20, true) }, party)) end
expect(casts[1] == "Horse nil", "he rides, so we mount", table.concat(casts, ", "))
wb.auras = function() return {} end
wb.spellbook, wb.spell_count, wb.spell = oldbook, oldcount, oldspell

-- Asked in while off gathering, the leader out of sight: the artisan walks
-- us back to where free time began, rather than standing where we are.
local backs = 0
for k in pairs(inc) do inc[k] = nil end
inc.artisan = { step = function() return false end, input = function() return false end,
                back = function() backs = backs + 1 return true end }
memory = { leader = "stonehoof" }
assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()
acts = {}
decide(obs(900, {}, { { guid = LEAD, name = "Stonehoof", is_leader = true, in_view = false, x = 400, y = 0, distance = 400 } }))
expect(backs == 1 and count("move") == 0, "out of sight of him, the artisan takes us back first", backs .. " " .. count("move"))

-- Held by hand ("hold 30"): he walks off and we stay; after it, we follow.
for k in pairs(inc) do inc[k] = nil end
memory = { leader = "stonehoof" }
assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()
local far_party = { { guid = LEAD, name = "Stonehoof", is_leader = true, in_view = true, x = 30, y = 0, distance = 30, health = 9000, max_health = 9000 } }
acts = {}
on_input("hold 30")
for t = 1000, 1100 do decide(obs(t, { lead_unit(30, true) }, far_party)) end
expect(count("move") + count("approach") == 0, "held for 30 s: no move of our own", count("move"))
for t = 1121, 1130 do decide(obs(t, { lead_unit(30, true) }, far_party)) end
expect(count("move") > 0, "and after it, we follow again", count("move"))

-- A ghost thirty yards off a body it cannot get nearer: after a minute and a
-- half, to the spirit healer.
local healed = 0
wb.spirit_healer = function() healed = healed + 1 end
memory.died = nil
local function ghost(t)
  local o = obs(t, { lead_unit(6, false), { guid = "f130000000001111", entry = 6491, spirit_healer = true, hostile = false, x = 2, y = 0, z = 0,
                                             distance = 2, health = 100, max_health = 100, unit_flags = 0, auras = {} } }, party)
  o.ghost, o.dead = true, false
  o.corpse = { x = 30, y = 0, z = 0, distance = 30, same_map = true, wait = 0 }
  return o
end
for t = 1200, 1500 do decide(ghost(t)) end
expect(healed == 0, "not before a minute and a half", healed)
for t = 1501, 1600 do decide(ghost(t)) end
expect(healed > 0, "then the spirit healer", healed)

-- He logs off, still leading the party: two minutes waited out where we are,
-- then free time (the artisan is asked); back online, his again.
local steps = 0
for k in pairs(inc) do inc[k] = nil end
inc.artisan = { step = function() steps = steps + 1 return true end, input = function() return false end, back = function() return false end }
memory = { leader = "stonehoof" }
assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()
local away = { { guid = LEAD, name = "Stonehoof", is_leader = true, online = false, in_view = false } }
for t = 2000, 2400 do decide(obs(t, {}, away)) end
expect(steps == 0, "offline under two minutes: still his", steps)
for t = 2401, 2500 do decide(obs(t, {}, away)) end
expect(steps > 0, "offline two minutes: free time", steps)
-- In it we drink too, before the next plant, and not in the middle of picking one.
do
  local camp = include("camp")
  local was, drinks = camp.consume, 0
  camp.consume = function() drinks = drinks + 1 return true end
  memory.artisan, steps = { on = true }, 0
  decide(obs(2501, {}, away))
  expect(drinks == 1 and steps == 0, "thirsty in its free time: drinks first", drinks .. " " .. steps)
  inc.artisan.busy = function() return true end
  decide(obs(2502, {}, away))
  expect(drinks == 1 and steps == 1, "a plant in hand: that first", drinks .. " " .. steps)
  camp.consume, memory.artisan, inc.artisan.busy = was, nil, nil
  -- A trade asked of us: in its free time by the rule for everybody, with the leader there by the party's.
  local water = include("water")
  local by, h1, h2, hd = "", camp.hand, water.hand, water.heard
  camp.hand = function() by = by .. "party " return true end
  water.hand = function() by = by .. "all " return true end
  water.heard = function() by = by .. "heard " return true end
  decide(obs(2501, {}, away))
  on_message("Calhil", "water ask 20 20 5")
  expect(by == "all heard ", "in its free time water is given to whoever asks", by)
  by, away[1].online = "", true
  decide(obs(2502, {}, away))
  on_message("Calhil", "water ask 20 20 5")
  expect(by == "party ", "with the leader there, to the party only", by)
  away[1].online, memory.offline_at = false, 2000
  camp.hand, water.hand, water.heard = h1, h2, hd
end
-- One with leave to go far (artisan superior on): what the artisan is told, and all of it dropped once he is logged in.
do
  local told, was = "none", inc.artisan
  local went = 0
  inc.artisan.step = function(_, _, _, gone) steps = steps + 1 told = tostring(gone) return true end
  inc.artisan.back = function() went = went + 1 return true end
  local function at(t, units, group) steps, told, went, acts = 0, "none", 0, {} decide(obs(t, units, group)) end
  memory.artisan = { on = true, leave = true }
  at(2502, {}, {})
  expect(steps == 1 and told == "nil", "the client cannot say whether he is logged in: work as ever, no leave", steps .. " " .. told)
  at(2502, {}, away)
  expect(steps == 1 and told == "nil", "in his party while he is offline: no leave either", steps .. " " .. told)
  -- Out of his party: the server's who list, as the client gives it (nothing at all until the first answer is there).
  do
    local answer, asked = nil, nil
    wb.online = function(name, age) asked = name .. " " .. tostring(age) if answer == nil then return end return answer end
    at(2502, {}, {})
    expect(steps == 1 and told == "nil" and asked == "stonehoof 5", "no answer yet: not away", told .. " " .. tostring(asked))
    answer = false
    at(2502, {}, {})
    expect(steps == 1 and told == "true", "the server says he is not logged in: away", told)
    at(2502, {}, away)
    expect(steps == 1 and told == "nil", "grouped with him: not, whatever the list says", told)
    answer = true
    at(2502, {}, {})
    expect(steps == 0 and went == 1, "the server says he is logged in: all dropped, back to where we parted", steps .. " " .. went)
    memory.artisan.leave = nil
    asked = nil
    at(2502, {}, {})
    expect(steps == 1 and asked == nil, "one without the leave works on and asks nothing", steps .. " " .. tostring(asked))
    memory.artisan.leave, wb.online = true, nil
  end
  local here = { { guid = LEAD, name = "Stonehoof", is_leader = false, online = true, in_view = false } }
  at(2502, {}, here)
  expect(steps == 0 and went == 1, "he is logged in: the work is dropped, back to where we parted", steps .. " " .. went)
  local name0 = rawget(wb, "player_name")
  wb.player_name = function(g) return g == LEAD and "Stonehoof" or nil end
  at(2502, { lead_unit(40, false) }, here)
  expect(steps == 0 and count("approach") == 1, "in sight: straight to him", steps .. " " .. count("approach"))
  memory.artisan = { on = true }
  at(2502, {}, here)
  expect(steps == 1, "without the leave: as before", steps)
  wb.player_name, memory.artisan, memory.called = name0, nil, nil
  inc.artisan.step, inc.artisan.back = function() steps = steps + 1 return true end, function() return false end
end
steps = 0
away[1].online = true
for t = 2503, 2510 do decide(obs(t, {}, away)) end
expect(steps == 0, "back online: his again", steps)

-- Group loot: an enchanter votes disenchant when the group allows it (mask 15)
-- and the item is no upgrade; greed when it does not (7); others greed.
local function votes()
  local v = {}
  for _, a in ipairs(acts) do if a[1] == "roll" then v[#v + 1] = a[4] end end
  return table.concat(v, " ")
end
wb.roll = did("roll")
wb.item = function(e) return e == 5000 and { inventory_type = 0, class = 15, subclass = 0, quality = 2 } or nil end
wb.skills = function() return { { id = 333, name = "Enchanting", value = 300, max = 300 } } end
acts = {}
on_roll("f140000000000c01", 0, 5000, 15) on_roll("f140000000000c01", 1, 5000, 7)
decide(obs(2600, {}, away))
expect(votes() == "greed disenchant", "an enchanter: disenchant when allowed, else greed", votes())
wb.skills = function() return { { id = 197, name = "Tailoring", value = 300, max = 300 } } end
acts = {}
on_roll("f140000000000c01", 2, 5000, 15)
decide(obs(2601, {}, away))
expect(votes() == "greed", "no enchanting: greed", votes())

-- Instance doors (instances.lua): Blackrock Depths, area trigger 1466 outside
-- on map 0. A ghost whose body shows at the door goes in through it; so does
-- one whose leader was last seen beside it and is gone.
local function moved_to_door()
  for _, a in ipairs(acts) do
    if a[1] == "move" and math.abs(a[2] + 7176.6) < 1 and math.abs(a[3] + 937.7) < 1 then return true end
  end
  return false
end
for k in pairs(inc) do inc[k] = nil end
memory = { leader = "stonehoof" }
assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()
acts = {}
local function outside(t)
  local o = obs(t, {}, party)
  o.map, o.x, o.y, o.z = 0, -7215, -925, 168
  return o
end
for t = 3000, 3040 do
  local o = outside(t)
  o.ghost = true
  o.corpse = { x = -7180, y = -935, z = 170, distance = 36, same_map = true, wait = 0 }
  decide(o)
end
expect(moved_to_door(), "a ghost whose body lies at an instance door goes through the door", #acts)
memory = { leader = "stonehoof", last = { x = -7182, y = -934, z = 170, map = 0 } }
acts = {}
local gone = { { guid = LEAD, name = "Stonehoof", is_leader = true, online = true, in_view = false } }
for t = 3100, 3110 do
  local o = outside(t)
  o.party = gone
  decide(o)
end
expect(moved_to_door(), "the leader last seen at an instance door and gone: through it after him", #acts)

-- Words from others: an order for potions goes to the artisan, all else to the camp.
do
  local camp, artisan = include("camp"), include("artisan")
  local told, to_camp = {}, {}
  local real, tell = camp.heard, rawget(wb, "tell")
  camp.heard = function(_, text) to_camp[#to_camp + 1] = text end
  wb.tell = function(to, text) told[#told + 1] = to .. " " .. text return true end
  on_message("degmir", "supply:order 3385 5 200")
  expect(#to_camp == 0 and told[1] == "degmir supply:no 3385", "an order is the artisan's: with nothing to sell, a no", told[1])
  for _, text in ipairs({ "rest", "stop", "go", "shop", "instance 90", "pick 1 2 3 4 5", "water ask 28 20", "supply" }) do on_message("degmir", text) end
  expect(#to_camp == 8, "every other word still reaches the camp", #to_camp)
  camp.heard, wb.tell = real, tell
end

-- The best mana potion for a level: an artisan's (supply.lua) as the parties' own vendor list has it.
do
  local camp, goods = include("camp"), include("supply").GOODS
  local real, off = rawget(wb, "sellers"), nil
  wb.sellers = function() return { { x = 0, y = 0, z = 0, entry = 1 } } end
  for level = 1, 60 do
    local _, theirs = camp.shop_for_potions({ level = level }, { x = 0, y = 0 }, 50)
    local ours, from
    for entry, g in pairs(goods) do if g[1] == "mana" and g[2] <= level and (not from or g[2] > from) then ours, from = entry, g[2] end end
    if ours ~= theirs then off = string.format("level %d: %s, %s", level, tostring(ours), tostring(theirs)) break end
  end
  wb.sellers = real
  expect(not off, "the best mana potion for every level is the vendor list's", off)
end

-- A trade with no potion order behind it (water, gold) is camp.hand's, the same tick.
do
  local camp, artisan, was = include("camp"), include("artisan"), memory
  local real, reached, answered = camp.hand, 0, nil
  camp.hand = function() reached = reached + 1 return true end
  wb.trade = function() return { with = LEAD, stage = "asked" } end
  memory = { leader = "stonehoof" }
  local o = obs(2000, {}, party)
  decide(o)
  answered = artisan.hand(o)
  expect(reached == 1 and answered == false, "a plain trade reaches camp.hand in the same tick", reached .. " " .. tostring(answered))
  camp.hand, wb.trade, memory = real, nil, was
end

-- One who leads the group itself has nobody's name to look up: the kept leader is still read, and said.
do
  local was, kept, n = memory, wb.kept, #said
  wb.kept, memory = function() return { leader = "stonehoof" } end, {}
  decide(obs(4000, {}, {}))
  local heard = false
  for i = n + 1, #said do if said[i] == "leader: stonehoof (kept)" then heard = true end end
  expect(memory.leader == "stonehoof" and heard, "leading the group ourselves: the kept leader is read at the first tick", memory.leader)
  wb.kept, memory = kept, was
end

-- A hold that knows nothing of an item answers nil: it may be eaten, and nothing raises.
do
  local camp = include("camp")
  local was, held, items, spell, use, item, eaten = memory, camp.held, wb.items, wb.spell, wb.use_item, wb.item, nil
  camp.held, memory, wb.use_item = function() return nil end, {}, function(g) eaten = g end
  wb.spell = function() return { name = "Food", auras = { 84 }, effects = {}, points = {} } end
  wb.item = function() return { class = 0, subclass = 5 } end
  wb.items = function() return { { guid = "bread", entry = 1, count = 2, use_spell = 434 } } end
  local o = obs(4100, {}, {})
  o.health, o.max_health, o.in_combat, o.moving = 10, 100, false, false
  local fine, err = pcall(camp.consume, o)
  expect(fine and eaten == "bread", "a hold that answers nil holds nothing", err)
  memory, camp.held, wb.items, wb.spell, wb.use_item, wb.item = was, held, items, spell, use, item
end

if bad > 0 then error("failed: " .. bad) end
