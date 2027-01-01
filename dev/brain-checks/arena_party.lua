-- The party at the arena (world/party.lua): the guests come in, keep the peace, dress and drink once each in their turn,
-- fight the rounds their class is called for, salute the fallen, and the last one wears the crown. Real pit and referee; the
-- ground is flat and a blow takes its part. What the server says to a costume or a rocket it does not prove.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local all, me, now, lines = {}, nil, 1000, {}
local boards = { pit = {}, pitmen = {}, party = {}, guests = {} }
local gives = true
local split = false                                       -- the realm refuses a group across the sides
local visitor                                             -- the guest of honour: no client of ours
local used, outside, stage_seen, broke = {}, 0, {}, 0
local function by_guid(g) for _, c in ipairs(all) do if c.guid == g then return c end end end
wb = setmetatable({
  post = function(b, n) boards[b][string.lower(me.name)] = n return true end,
  posted = function(b, who) return boards[b][who] or {} end,
  posters = function(b) local l = {} for k in pairs(boards[b]) do l[#l + 1] = k end return l end,
  player_name = function(g) local c = by_guid(g) return c and c.name or "Stranger" end,
  move_to = function(x, y) me.goal = { x = x, y = y } end, stop = function() me.goal = nil end,
  release = function() me.ghost, me.body = true, { x = me.x, y = me.y } me.x, me.y = -13400, 276 end,
  reclaim = function() me.dead, me.ghost, me.health = nil, nil, 50 end,
  emote = function(e) me.emote = e me.emoted = (me.emoted or 0) + 1 return true end,
  skills = function() return me.class == 1 and { { id = 160 } } or {} end,
  cast = function(id) if (id == 60424 or id == 55531) and me.knows then me.rides, me.rode = true, now end end,
  mounted = function() return me.rides end, dismount = function() me.rides = nil end, walk = function(on) me.slow = on end, leave_party = function() if visitor and visitor.with == me then visitor.with = nil end if me.with then me.with.with = nil end me.with = nil end,
  log = function(t)
    local round, who, items = string.match(t, "^party: prize: won (%a+) (%a+) ([%d ]+)$")
    if who and gives then for _, c in ipairs(all) do if c.name == who then
      for item in string.gmatch(items, "%d+") do c.bag[#c.bag + 1] = { guid = who .. item, entry = tonumber(item), count = 1 } end
    end end end
    lines[#lines + 1] = { who = me.name, text = t, at = now } if string.find(t, "PEACE BROKEN", 1, true) then broke = broke + 1 end
  end,
  blows = function() return me.hits or {} end, spellbook = function() return me.knows and { { id = (me.race or 1) == 1 and 60424 or 55531, name = "Chopper" } } or {} end,
  auras = function() return me.dressed and { { spell = 5 } } or me.bleeding and { { spell = 900 } } or {} end, cancel_aura = function() me.dressed = nil me.undressed = me.undressed or now end,
  spell = function(id) return id == 5 and { effects = { 6, 0, 0 }, auras = { 56, 0, 0 } } or nil end,
  items = function() return me.bag end, item = function() return {} end,
  equip = function(g, slot) for _, i in ipairs(me.bag) do if i.guid == g then i.worn = true if i.entry == 23323 then me.wears = i.entry else me.on = (me.on or "") .. i.entry .. " " me.held_at = { x = me.x, y = me.y, at = now } end end end end,
  invite = function(n)
    me.invited = (me.invited or 0) + 1 me.invitee = n
    if visitor and n == "Owner" and not visitor.with and not (split and me.race == 2) then visitor.with = me end
    for _, c in ipairs(all) do if c.name == n then
      local was, kept = me, memory
      me, memory, c.asked_by = c, c.memory, was
      c.on_invite(was.name)
      me, memory = was, kept
    end end
  end,
  accept_invite = function() me.with, me.asked_by.with = me.asked_by, me end,
  use_item = function(g)
    for k, i in ipairs(me.bag) do
      if i.guid == g then
        used[#used + 1] = { who = me.name, entry = i.entry, x = me.x, y = me.y, at = now, stage = boards.party.anna and boards.party.anna.stage }
        if i.entry == 33079 then me.dressed = true end
        if i.entry == 44413 or i.entry == 41508 then me.knows = true end
        i.count = i.count - 1
        if i.count == 0 then table.remove(me.bag, k) end
        return
      end
    end
  end,
}, { __index = function(_, k) if k == "stop_attack" or k == "face" then return function() end end end })
local combat = {
  upkeep = function() return false end, gear_up = function() if me.better then me.better, me.dressed_up = nil, true return true end end, support = function() me.helped = true return false end,
  pick = function(obs, is) local best for _, u in ipairs(obs.units) do if not u.dead and is(u) and (not best or u.distance < best.distance) then best = u end end return best end,
  fight = function(obs, u)
    local foe = by_guid(u.guid)
    if not foe then me.answered = (me.answered or 0) + 1 return end
    if not memory.pit then outside = outside + 1 end
    if u.distance > 5 then me.goal = { x = u.x, y = u.y } return end
    me.goal = nil
    foe.health = foe.health - me.arm
    if foe.health <= 0 then foe.dead, foe.goal = true, nil end
    foe.hits = { { by = me.guid, to = foe.guid, kind = "melee", landed = true, amount = 1, age = 0 } }
  end,
}
local inc = { combat = combat, emotes = { tick = function() end } }
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end

local function guest(name, class, bag, input)
  local i = #all + 1
  local c = { name = name, guid = string.format("%016x", i), class = class, x = -13277 + i, y = 127, health = 100, arm = 0.2 + (i % 5) / 10, memory = {}, bag = {} }
  for k, b in ipairs(bag or {}) do c.bag[k] = { guid = name .. k, entry = b[1], count = b[2] } end
  me, memory = c, c.memory
  assert(loadfile(BRAINS .. "/world/party.lua"))()
  c.decide, c.input, c.on_invite = decide, on_input, on_invite
  if input then c.input(input) end
  all[i] = c
  return c
end
local function bag() return { { 33079, 1 }, { 6657, 2 }, { 8529, 2 }, { 21718, 3 }, { 21576, 3 }, { 21744, 2 }, { 23323, 1 } } end
local anna = guest("Anna", 1, { { 21570, 4 } }, "as host")
local bert = guest("Bert", 8, { { 21570, 4 }, { 21718, 40 } }, "as host")
local cora = guest("Cora", 5, nil, "as steward Owner")
for i, class in ipairs({ 1, 1, 4, 4, 8, 8, 9, 9, 5, 11 }) do guest("G" .. string.char(96 + i), class, bag()) end
local stranger, owner
local function run(seconds)
  for _ = 1, seconds * 4 do
    now = now + 0.25
    for i, c in ipairs(all) do
      me, memory = c, c.memory
      if c.goal and (c.ghost or not c.dead) then
        local d = dist(c, c.goal)
        if d <= 1.75 then c.x, c.y, c.goal = c.goal.x, c.goal.y, nil
        else c.x, c.y = c.x + (c.goal.x - c.x) / d * 1.75, c.y + (c.goal.y - c.y) / d * 1.75 end
      end
      if not c.dead and c.health < 100 and not c.memory.pit then c.health = c.health + 1 end
      local ffa, units = c.y < 332 and c.y > 200, {}
      for _, o in ipairs(all) do
        if o ~= c then
          local free = ffa and o.y < 332 and o.y > 200
          units[#units + 1] = { guid = o.guid, is_player = true, hostile = free or i % 2 ~= (tonumber(o.guid, 16)) % 2, ffa = free, dead = o.dead, in_party = c.with == o, npc_flags = o.rides and not o.taken and 0x02000000 or 1, x = o.x, y = o.y, distance = dist(o, c) }
        end
      end
      if visitor and dist(visitor, c) < 40 then units[#units + 1] = { guid = "someone", is_player = true, in_party = visitor.with == c, x = visitor.x, y = visitor.y, z = 43, distance = dist(visitor, c) } end
      if c.looked_at then units[#units + 1] = { guid = "visitor", is_player = true, hostile = true, targeting_me = true, x = c.x, y = c.y, distance = 2 } end
      if stranger == c then units[#units + 1] = { guid = "wolf", hostile = true, targeting_me = true, x = c.x, y = c.y, distance = 2 } end
      if owner and (c == cora) == not owner.hidden then units[#units + 1] = { guid = "someone", is_player = true, hostile = false, in_party = owner.grouped, x = owner.x, y = owner.y, z = 43, distance = dist(owner, c) } end
      c.decide({ guid = c.guid, class = c.class, race = c.race or 1, tick = math.floor(now * 4) + i, time = now, map = 0, x = c.x, y = c.y, z = 43, units = units, party = c.with and { { name = c.with.name } } or visitor and visitor.with == c and { { name = "Owner" } } or {}, health = c.health, max_health = 100,
                 power = 0, max_power = 0, power_type = 1, level = 80, dead = c.dead, ghost = c.ghost, in_combat = stranger == c or c.looked_at, ffa = ffa, moving = c.goal ~= nil,
                 corpse = c.body and { x = c.body.x, y = c.body.y, z = 21.9, same_map = true, distance = dist(c, c.body), wait = 0 } })
      c.hits = nil
    end
    local s = boards.party.anna and boards.party.anna.stage or "none"
    if not stage_seen[s] then stage_seen[s] = now end
  end
end
local function tell(c, text) me, memory = c, c.memory c.input(text) end
local function count(entry, stage, who) local n = 0 for _, u in ipairs(used) do if u.entry == entry and (not stage or u.stage == stage) and (not who or u.who == who) then n = n + 1 end end return n end
local function said(text, who) for _, l in ipairs(lines) do if string.find(l.text, text, 1, true) and (not who or l.who == who) then return l end end end

run(60)
local close, low_y = 1e9, 1e9
for i, a in ipairs(all) do low_y = math.min(low_y, a.y) for j = i + 1, #all do close = math.min(close, dist(a, all[j])) end end
expect(low_y > 334 and close > 2, "before it begins: all on the stand, outside the free-for-all ground, no two on one spot", low_y .. " " .. close)
expect(#used == 0, "and nothing is used up", #used)

tell(anna, "begin")
run(10)
expect(stage_seen.feast and stage_seen.feast - 1060 < 5, "all there: the feast begins without waiting out the clock", stage_seen.feast)
expect(said("cries: Drinks", "Anna") and said("cries: Drinks", "Bert"), "both hosts call it out", "")
run(2 * 60 - 12)
expect(stage_seen.steel == nil and count(33079) == 10 and count(6657) == 10 and count(8529) == 10, "within two minutes everybody has dressed once and drunk one of each kind", count(33079) .. " " .. count(6657) .. " " .. count(8529))
local at, most = {}, 0
for _, u in ipairs(used) do at[u.at] = (at[u.at] or 0) + 1 most = math.max(most, at[u.at]) end
expect(most <= 2, "not all at once", most)
run(6 * 60)
local steel, fire = said("party: steel"), said("party: fire")
expect(steel and steel.at - stage_seen.feast <= 121, "the feast is over after two minutes", steel and steel.at - stage_seen.feast)
expect(steel and string.find(steel.text, "4 to fight", 1, true) and fire and string.find(fire.text, "4 to fight", 1, true), "two short rounds, by class", steel and steel.text)
expect(all[4].undressed and not all[4].dressed, "out of the costume before the fight", all[4].dressed)
run(8 * 60)
local final, crown = said("party: all"), said("party: crown")
expect(final and string.find(final.text, "10 to fight", 1, true), "then all ten fighters; hosts and steward look on", final and final.text)
expect(all[12].undressed and all[12].undressed >= final.at, "whoever was not called before kept the costume on till then", all[12].undressed)
expect(crown and crown.at - final.at < 16 * 60, "won, and not ended by the clock", crown and crown.at - final.at)
expect(count(21570, nil, "Anna") == 1 and count(21570, nil, "Bert") == 1, "each host sets up one launcher, not one every tick", count(21570))
local early = count(21718, "all") + count(21576, "all")
expect(early > 0 and count(21744, "all") == 0, "rockets for the fallen, the lucky ones kept", early .. " " .. count(21744, "all"))
expect(said("cries: G"), "the winner's name is cried", "")
local won_steel, won_fire
for _, l in ipairs(lines) do if string.find(l.text, "won by", 1, true) then if string.find(l.text, "steel", 1, true) then won_steel = won_steel or l.at elseif string.find(l.text, "fire", 1, true) then won_fire = won_fire or l.at end end end
local function gap(a, b) return won_steel and won_fire and b - a end
expect(gap(won_steel, fire.at) >= 11 and gap(won_steel, fire.at) < 30 and gap(won_fire, final.at) >= 11 and gap(won_fire, final.at) < 30, "the next round is called when the prize has been shown", gap(won_steel, fire.at) .. " " .. gap(won_fire, final.at))
for i, round in ipairs({ "steel", "fire", "all" }) do
  local call, line, worn = ({ steel, fire, final })[i], nil, said("party: prize: worn " .. round .. " ", "Anna")
  for _, l in ipairs(lines) do if l.who == "Anna" and string.find(l.text, "party: prize: show " .. round, 1, true) then line = l end end
  expect(line and math.abs(line.at - call.at) < 1, "the prize of " .. round .. " is shown with the call", line and line.at)
  local who, items = string.match(worn and worn.text or "", "(%a+) ([%d ]+)$")
  local c for _, g in ipairs(all) do if g.name == who then c = g end end
  local STEEL, FIRE = { [1] = "47589 41257", [4] = "47599" }, "47603"
  local SUIT = { [1] = "47589 49903 49906", [4] = "47599 49899 49895", [5] = "47605 49892 49893", [8] = "47603 49891 49890", [9] = "47603 49891 49890", [11] = "47602 49898 49894" }
  local right = c and ({ steel = STEEL[c.class], fire = FIRE })[round] or c and SUIT[c.class]
  if round == "all" and c then
    if who == string.match(said("party: prize: won steel", "Anna").text, "won steel (%a+)") or who == string.match(said("party: prize: won fire", "Anna").text, "won fire (%a+)") then right = string.gsub(right, "^%d+ ", "") end
    right = right .. " 44413"                             -- the crown they all hold in here
  end
  expect(items == right, "and " .. tostring(who) .. " gets what is for the class, and no piece twice", tostring(items) .. " / " .. tostring(right))
  if c then
    local on = true
    for item in string.gmatch(right, "%d+") do on = on and (item == "44413" or string.find(c.on or "", item, 1, true) ~= nil) end
    expect(on and c.held_at.y < 332 and c.emoted >= 4, "puts it all on in the pit, and cheers in it", tostring(c.on) .. " " .. c.held_at.y .. " " .. tostring(c.emoted))
  end
end
expect(said("party: prize: show all rounds", "Anna"), "at the start all of them are shown", "")
local function cried(who, from, to) local l = {} for _, x in ipairs(lines) do local c = string.match(x.text, "^party: cries: (.+)$") if c and x.who == who and x.at >= from and x.at < to then l[#l + 1] = { at = x.at, text = c } end end return l end
for _, host in ipairs({ "Anna", "Bert" }) do
  local l = cried(host, steel.at, fire.at)
  local text = {}
  for i, c in ipairs(l) do text[i] = c.text end
  text = table.concat(text, " | ")
  expect(string.find(text, "^Steel!.- | They fight for the finest.- | Into the pit: Ga, Gb, Gc, Gd! | Ten seconds! | Three! | Two! | One! | Fight! | "), host .. " calls the round, names the fighters and counts to the bell", text)
  expect(string.find(text, "is down! 3 left!", 1, true) and string.find(text, "down! G%a against G%a!"), host .. " tells who falls and who is left", text)
  local first = cried(host, fire.at, final.at)[1]
  expect(first and string.find(first.text, "^Fire!"), host .. " calls the next round", first and first.text)
  expect(string.find(text, "G%a wins! And wins the %a+ %a+.-! | Look into the pit! G%a wears the %a+ %a+.-!"), host .. " names the winner and the prize, and points at it", text)
end
for _, host in ipairs({ "Anna", "Bert" }) do
  local last, near, n = nil, false, 0
  for _, c in ipairs(cried(host, final.at, crown.at)) do
    if string.find(c.text, "^%a+s: G") then n = n + 1 near = near or last and c.at - last < 5 last = c.at end
  end
  local l = cried(host, final.at, crown.at)
  local text = {}
  for i, c in ipairs(l) do text[i] = c.text end
  text = table.concat(text, " | ")
  expect(string.find(text, "Warriors: Ga, Gb! Rogues: Gc, Gd! ", 1, true) and not near, host .. " calls the large round class by class, one after another", n .. " " .. text)
end
local bell, ten = nil, nil
for _, c in ipairs(cried("Anna", steel.at, fire.at)) do if c.text == "Ten seconds!" then ten = c.at elseif c.text == "Fight!" then bell = c.at end end
expect(ten and bell and math.abs(bell - ten - 10) <= 1, "ten seconds are ten seconds", ten and bell and bell - ten)
run(5 * 60)
local champion for _, c in ipairs(all) do if c.wears == 23323 then champion = c end end
local GATE, PIT = { x = -13277, y = 127 }, { x = -13210.4, y = 276 }
expect(champion and champion.rode and champion.rode - crown.at < 60 and champion.rides and dist(champion, PIT) > dist(GATE, PIT) and said("party: ride: out of the arena", champion.name), "the last winner mounts the horse after the crowning, rides the lap and out of the arena, and stays there", champion and champion.rode and champion.rode - crown.at)
local kept = { [21744] = 0, [21718] = 0, [21576] = 0 }
for _, i in ipairs(champion and champion.bag or {}) do if kept[i.entry] then kept[i.entry] = kept[i.entry] + i.count end end
expect(count(21744) + kept[21744] == 20 and count(21718) + kept[21718] - count(21718, nil, "Bert") == 30 and count(21576) + kept[21576] == 30, "at the crowning everybody else's rockets go up", count(21744) .. " " .. count(21718) .. " " .. count(21576))
local close, last = false, {}
for _, u in ipairs(used) do
  if u.who and last[u.who] and u.at - last[u.who] < 2 and u.at > last[u.who] then close = true end
  if u.who then last[u.who] = u.at end
end
expect(not close, "two things are never used within the rockets' own two seconds", "")
expect(count(21718, "all", "Bert") > 0, "a host salutes the fallen too", count(21718, "all", "Bert"))
local dress, drink = 0, 0
for _, u in ipairs(used) do if u.who == "Ga" then if u.entry == 33079 then dress = u.at elseif u.entry == 6657 or u.entry == 8529 then drink = u.at end end end
expect(dress > drink and drink > 0, "the costume goes on after the last drink, which would take it off", "")
local spots = {}
for _, u in ipairs(used) do if u.entry == 21570 then spots[#spots + 1] = u end end
expect(#spots == 2 and spots[1].y < 330 and spots[2].y < 330 and math.abs(spots[1].x - spots[2].x) > 10, "the launchers stand before the guests, one to each side", #spots)
local crowned, right = 0, false
for _, c in ipairs(all) do if c.wears == 23323 then crowned = crowned + 1 right = string.find(said("is the last one", "Anna").text, c.name, 1, true) ~= nil end end
expect(crowned == 1 and right, "one crown, on the winner", crowned)
for _, c in ipairs(all) do
  if c.wears == 23323 then
    c.better, c.dressed_up = true, nil
    run(1)
    expect(not c.dressed_up, "and the helmet does not go back on over it", "")
    c.better = nil
  end
end
expect(said("the evening is over") and next(boards.party) == nil, "and it ends by itself", "")
expect(outside == 0 and broke == 0, "nobody struck a guest outside a round", outside .. " " .. broke)

stranger = all[6]
run(3)
expect(all[6].answered and all[6].answered > 0, "a beast that goes for one of us is answered", all[6].answered)
stranger = nil
me = all[7]
all[7].hits = { { by = all[8].guid, to = all[7].guid, kind = "melee", landed = true } }
for k = 1, 4 do all[7].hits = { { by = all[8].guid, to = all[7].guid, kind = "melee", landed = true } } run(0.25) end
expect(broke > 0, "a blow at a guest outside a round is told", broke)

local function struck(spell)
  local before = broke
  for k = 1, 8 do all[7].hits = { { by = all[8].guid, to = all[7].guid, kind = "spell", spell = spell, landed = true, age = 0 } } run(0.25) end
  return broke - before
end
all[7].bleeding, all[7].memory.party.peace = true, nil
expect(struck(900) == 0, "a wound laid in the round and still bleeding breaks no peace", "")
expect(struck(901) > 0, "another spell does", "")
-- A player without a guest note: looked at us and left alone, answered once they strike.
all[7].bleeding, all[7].looked_at, all[7].answered = nil, true, nil
run(3)
expect(not all[7].answered, "a stranger who only targets a guest is not struck", all[7].answered)
for k = 1, 8 do all[7].hits = { { by = "visitor", to = all[7].guid, kind = "melee", landed = true, age = 0 } } run(0.25) end
expect(all[7].answered, "a stranger who strikes first is answered", "")
all[7].looked_at = nil
-- A hundred and ten guests: a place for each.
do
  local held = boards.guests
  boards.guests = {}
  for k, v in pairs(held) do boards.guests[k] = v end
  for i = #all + 1, 110 do boards.guests[string.format("zz%03d", i)] = { class = 1, as = "fighter", there = true } end
  local taken, twice = {}, 0
  for _, c in ipairs(all) do c.memory.party.place = nil end
  run(1)
  local real = wb.player_name
  for i = #all + 1, 110 do
    me, memory = { name = string.format("zz%03d", i), guid = "z" .. i, class = 1, x = -13205, y = 342, bag = {}, health = 100 }, {}
    wb.player_name = function(g) return g == me.guid and me.name or real(g) end
    assert(loadfile(BRAINS .. "/world/party.lua"))()
    decide({ guid = me.guid, class = 1, race = 1, tick = 4, time = now, map = 0, x = me.x, y = me.y, z = 43, units = {}, party = {}, health = 100, max_health = 100, power = 0, max_power = 0, level = 80 })
    local p = memory.party.place
    for _, o in ipairs(taken) do if dist(o, p) < 1.6 then twice = twice + 1 end end
    taken[#taken + 1] = p
  end
  wb.player_name = real
  boards.guests = held
  expect(#taken == 110 - #all and twice == 0, "a hundred and ten guests, and no two on one spot", twice)
end
run(30)
all[7].better = true
run(1)
expect(all[7].dressed_up, "a better piece in the bags is put on during the peace", "")

owner = { x = -13215, y = 344 }
wb.player_name = function(g) local c = by_guid(g) return c and c.name or "Owner" end
run(20)
expect(cora.invited == 1 and cora.invitee == "Owner" and dist(cora, owner) <= 5.1, "the steward asks once and stands beside", tostring(cora.invited) .. " " .. dist(cora, owner))
do
  local taken, was = 0, wb.accept_invite
  wb.accept_invite = function() taken = taken + 1 end
  me, memory = cora, cora.memory
  cora.on_invite("Somebody") cora.on_invite("Owner")
  wb.accept_invite = was
  expect(taken == 1, "asked by its own guest, and by nobody else, it joins", taken)
end
owner.grouped, owner.x = true, -13190
run(15)
expect(dist(cora, owner) <= 5.1 and cora.helped, "goes where they go, and looks after them", dist(cora, owner))
-- In the crowd the steward does not see its guest, who stands close by, but others do (28 December 2026: up and back, over and over).
do
  owner.hidden, owner.x = true, -13215
  run(20)
  local far, walks = 0, 0
  for _ = 1, 20 do run(1) far = math.max(far, dist(cora, owner)) if cora.goal then walks = walks + 1 end end
  expect(far <= 5.1 and walks == 0, "unseen in the crowd, but known to be near: the steward stands there", far .. " " .. walks)
  owner.hidden, owner.x = nil, -13190
  run(15)
end

-- Nobody hands a prize over: the evening goes on once the others are back on the stand.
run(60)
gives, lines = false, {}
for _, c in ipairs(all) do for k = #c.bag, 1, -1 do if c.bag[k].entry > 41000 then table.remove(c.bag, k) end end end
tell(anna, "begin steel")
run(8 * 60)
local without, next_call = said("has not got", "Anna"), said("party: fire", "Anna")
expect(without and next_call and next_call.at - without.at < 1 and not said("party: prize: worn"), "a prize that never comes does not hold the evening up", without and without.text)
tell(anna, "stop")
gives = true
run(60)

-- A client that knows the sidecar: the runner-up is asked into the group, takes the seat, and is driven round.
for _, c in ipairs(all) do for k = #c.bag, 1, -1 do if c.bag[k].entry > 41000 then table.remove(c.bag, k) end end c.knows, c.with = nil, nil end
wb.leave_vehicle = function() if me.seat then me.seat.taken = nil end me.seat = nil end
wb.board_player = function(g) local d = by_guid(g) if d.rides and d.with == me and dist(d, me) <= 5.5 then me.seat = d end end
wb.vehicle = function() if me.seat and not me.seat.rides then me.seat = nil end if me.seat then return me.seat.guid, 1 end end
lines = {}
tell(anna, "begin all")
local both, sat_at
for _ = 1, 16 * 60 do
  run(1)
  for _, c in ipairs(all) do if c.seat then sat_at = sat_at or now c.x, c.y = c.seat.x, c.seat.y end end
  if said("the evening is over", "Anna") then break end
end
local crowned_at, last_out = said("party: crown", "Anna"), nil
for _, l in ipairs(lines) do local who = string.match(l.text, "referee: all%d+: (%a+) out") if who then last_out = who end end
both = said("party: lap of honour with ")
expect(both and string.lower(string.match(both.text, "with (%a+)")) == string.lower(last_out or "") and sat_at and sat_at <= both.at + 1, "where the client can, the runner-up rides along on a second lap", both and both.text)
local seated = 0
for _, c in ipairs(all) do if wb.vehicle and c.seat and c.seat.rides then seated = seated + 1 end end
expect(seated == 0, "and nobody is left in the sidecar", seated)

-- And then the guest of honour: beside whom the winner stops, who climbs in by a click, and is driven out.
wb.player_name = function(g) local c = by_guid(g) return c and c.name or "Owner" end
local function evening(from, climbs)
  owner, lines = nil, {}
  for _, c in ipairs(all) do for k = #c.bag, 1, -1 do if c.bag[k].entry > 41000 then table.remove(c.bag, k) end end c.with, c.seat, c.taken, c.rides = nil, nil, nil, nil end
  visitor = { x = -13190, y = 345 }
  cora.memory.party.ward = "Owner"
  run(30)
  tell(anna, from)
  local near
  for _ = 1, 30 * 60 do
    run(1)
    for _, c in ipairs(all) do
      if c.seat and not c.seat.rides then c.seat = nil end
      if c.seat then c.seat.taken = true c.x, c.y = c.seat.x, c.seat.y end
    end
    local d = visitor.with
    if visitor.seat then visitor.x, visitor.y = visitor.seat.x, visitor.seat.y
    elseif climbs and d and d.rides and not d.taken and dist(d, visitor) <= 5 then
      near = near or now
      if now - near > 5 then visitor.seat, d.taken = d, true end
    end
    if said("the evening is over", "Anna") then break end
  end
  return said("party: ride: Owner is in"), said("party: ride: out of the arena")
end
local is_in, is_out = evening("begin all", true)
both = said("party: lap of honour with ")
expect(both and is_in and is_out and both.at < is_in.at and is_in.at < is_out.at and is_in.who == is_out.who and visitor.seat and dist(visitor, PIT) > dist(GATE, PIT), "after the lap with the runner-up the guest of honour sits in, and both are out of the arena", (both and both.at or "-") .. " " .. (is_in and is_in.at or "-") .. " " .. (is_out and is_out.at or "-"))
expect(said("cries: Owner! ", "Anna") and said("Make way!", "Anna"), "and is told what to do", "")
wb.board_player, wb.vehicle, wb.leave_vehicle = nil, nil, nil
used = {}
is_in, is_out = evening("begin all dry", false)
expect(not is_in and is_out and said("Owner did not get in") and not said("party: lap of honour with "), "who does not climb in is waited for a while, then the winner rides alone; no runner-up without the client for it", is_out and is_out.at)
local wasted = 0
for _, u in ipairs(used) do if u.entry ~= 44413 then wasted = wasted + 1 end end
expect(wasted == 0, "a rehearsal uses up neither rockets nor launchers", wasted)
-- A winner of the other side takes the guest along, if the realm lets the two into one group; if not, the last of the guest's own side to
-- fall drives, with a machine of their own.
for i, c in ipairs(all) do
  c.was_arm = c.arm
  if i > 3 and i ~= 5 and i ~= 7 then c.race = 2 elseif i > 3 then c.arm = 0.01 end
end
for _, k in ipairs({ 5, 7 }) do all[k].bag[#all[k].bag + 1] = { guid = "own" .. k, entry = 44413, count = 1 } end
local clear = table.remove
table.remove = function(t, k) if t[k] and string.find(tostring(t[k].guid), "^own") and t[k].count > 0 then return end return clear(t, k) end
is_in, is_out = evening("begin all dry", true)
expect(is_in and string.lower(is_in.who) == string.match(said("won by", "Anna").text, "won by (%a+)"), "a winner of the other side drives the guest, where the realm allows it", is_in and is_in.who)
split = true
is_in, is_out = evening("begin all dry", true)
split = false
table.remove = clear
local victor = string.match(said("won by", "Anna").text, "won by (%a+)")
victor = string.upper(string.sub(victor, 1, 1)) .. string.sub(victor, 2)
expect(is_in and (is_in.who == all[5].name or is_in.who == all[7].name) and victor ~= is_in.who and said("party: ride: out of the arena", victor), "and where it does not, one of the guest's own side drives them, and the winner rides out as well", (is_in and is_in.who or "-") .. " " .. victor)
for _, c in ipairs(all) do c.with, c.seat, c.taken, c.race, c.arm = nil, nil, nil, nil, c.was_arm end
visitor, cora.memory.party.ward = nil, nil
run(60)

tell(anna, "begin all")
run(1)
expect(not string.find(cried("Anna", now - 1.5, now + 1)[1].text, "wins!", 1, true), "a winner of before is not cried again when the evening is begun anew", cried("Anna", now - 1.5, now + 1)[1].text)
run(39)
local fighting = 0
for _, c in ipairs(all) do if c.memory.pit then fighting = fighting + 1 end end
tell(anna, "stop")
run(3)
local still = 0
for _, c in ipairs(all) do if c.memory.pit then still = still + 1 end end
expect(fighting == 10 and still == 0 and next(boards.party) == nil, "the word to stop: over for all at once", fighting .. " " .. still)
all[5].memory.party = { lead = 7 }
all[5].memory.party.as = "fighter"
all[6].memory.party = "old"
anna.memory.party.lead = { old = true }
run(3)
expect(type(all[6].memory.party) == "table", "memory of another shape does no harm", type(all[6].memory.party))
if bad > 0 then error(bad .. " wrong") end
