-- The last one standing (world/pit.lua): nobody strikes before the bell, without the free-for-all mark, or at one who is not
-- on the list; the ring closes with those left; the last two do not mend; one is left and says so; the note taken down ends it.
-- The pit here is flat ground and a blow in reach takes its part. How long a real fight lasts, and whether the server lets
-- two of one side strike each other, it does not prove.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local MID = { x = -13210.4, y = 276 }

local all, me, now, marked = {}, nil, 0, true
local boards = { pit = {}, pitmen = {} }
local blows, strangers, early, upkept, seen = 0, 0, 0, 0, {}
local function by_guid(g) for _, c in ipairs(all) do if c.guid == g then return c end end end
wb = setmetatable({
  post = function(b, n) boards[b][string.lower(me.name)] = n return true end,
  posted = function(b, who) return boards[b][who] or {} end,
  posters = function(b) local l = {} for k in pairs(boards[b]) do l[#l + 1] = k end return l end,
  player_name = function(g) local c = by_guid(g) return c and c.name end,
  move_to = function(x, y) me.goal = { x = x, y = y } end, stop = function() me.goal = nil end,
  release = function() me.ghost, me.body = true, { x = me.x, y = me.y } me.x, me.y = MID.x - 200, MID.y end,
  reclaim = function() me.dead, me.ghost, me.rose, me.health = nil, nil, { x = me.x, y = me.y }, 50 end,
  stop_attack = function() me.stopped = true end, leave_party = function() me.party = {} end,
  emote = function(e) me.emote = e return true end, face = function() end, log = function() end, blows = function() return me.hits or {} end,
  spellbook = function() return { { id = 1, name = "Flash Heal" }, { id = 2, name = "Renew" }, { id = 3, name = "Smite" }, { id = 4, name = "Penance" }, { id = 5384, name = "Feign Death" } } end,
  cast = function(id) if id == 5384 then me.feigns = (me.feigns or 0) + 1 if me.deaf then me.deaf = nil else me.feigned, me.lay = now, me.dead or me.ghost end end end,
  cooldown = function(id) return id == 5384 and me.feigned and math.max(0, me.feigned + 30 - now) or 0 end,
  cancel_aura = function(id) me.rose_again = id == 5384 end,
  auras = function() return me.eating and { { spell = 9 } } or {} end,
  items = function() return { { guid = "old", entry = 7 }, { guid = "bread", entry = 8 }, { guid = "too good", entry = 9 } } end,
  item = function(e) return ({ [7] = { class = 0, use_spell = 9, required_level = 5 }, [8] = { class = 0, use_spell = 9, required_level = 75 }, [9] = { class = 0, use_spell = 9, required_level = 85 } })[e] end,
  use_item = function(g) me.ate = (me.ate or 0) + 1 me.eating = g end,
  spell = function(id) if id == 9 then return { effects = { 6, 0, 0 }, auras = { 84, 0, 0 } } end return ({ { effects = { 10, 0, 0 }, auras = { 0, 0, 0 } }, { effects = { 6, 0, 0 }, auras = { 8, 0, 0 } }, { effects = { 2, 0, 0 }, auras = { 0, 0, 0 } }, { effects = { 3, 0, 0 }, auras = { 0, 0, 0 } } })[id] end,
}, { __index = function() return nil end })
local combat = {
  upkeep = function() upkept = upkept + 1 return false end,
  pick = function(obs, is) local best for _, u in ipairs(obs.units) do if not u.dead and is(u) and (not best or u.distance < best.distance) then best = u end end return best end,
  fight = function(obs, u)
    for _, s in ipairs(obs.units) do seen[s.guid] = true end
    local foe = by_guid(u.guid)
    if not foe.listed then strangers = strangers + 1 end
    if now < me.bell then early = early + 1 end
    blows = blows + 1
    if u.distance > 5 then me.goal = { x = u.x, y = u.y } return end
    me.goal = nil
    foe.health = foe.health - me.arm
    if foe.health <= 0 then foe.dead, foe.fell, foe.goal = true, now, nil end
    foe.hits = { { by = me.guid, to = foe.guid, kind = "melee", landed = true, amount = me.arm, age = 0 } }
  end,
}
local inc = { combat = combat }
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local pit = include("world/pit")
local referee = include("world/referee")

local function crowd(n, arms)
  all, boards.pit, boards.pitmen = {}, {}, {}
  blows, strangers, early, upkept, seen = 0, 0, 0, 0, {}
  for i = 1, n + 2 do              -- the last two look on from the rim, one of each side, marked like the rest
    all[i] = { name = "F" .. i, guid = string.format("%016x", i), side = i % 2, x = MID.x - 60 + i, y = MID.y, health = 100, arm = arms and arms[i] or 3 + i % 4,
               listed = i <= n, memory = {}, party = i <= 2 and { { name = "x" } } or {}, bell = 1e9 }
  end
end
local function call(id, n, wait)
  local names = {}
  for i = 1, n do names[i] = all[i].name all[i].bell = now + wait end
  boards.pit.caller = { id = id, names = names, bell = now + wait }
end
local far = 0
local function run(ticks)
  for _ = 1, ticks do
    now = now + 0.25
    for i, c in ipairs(all) do
      me, memory = c, c.memory
      if c.whistle then referee.step({ tick = math.floor(now * 4), time = now }) end
      if c.goal and (c.ghost or not c.dead) then
        local d = dist(c, c.goal)
        if d <= 1.75 then c.x, c.y, c.goal = c.goal.x, c.goal.y, nil
        else c.x, c.y = c.x + (c.goal.x - c.x) / d * 1.75, c.y + (c.goal.y - c.y) / d * 1.75 end
      end
      if c.eating then c.health = math.min(100, c.health + 1) if c.health == 100 then c.eating = nil end end
      if c.listed and not c.silent then
        local units = {}
        for _, o in ipairs(all) do
          if o ~= c then units[#units + 1] = { guid = o.guid, is_player = true, hostile = marked or o.side ~= c.side, ffa = marked, dead = o.dead, x = o.x, y = o.y, distance = dist(o, c) } end
        end
        c.busy = pit.step({ guid = c.guid, class = c.class, tick = math.floor(now * 4) + i, time = now, map = 0, x = c.x, y = c.y, z = 21.9, units = units, party = c.party, health = c.health, max_health = 100, power = 0, max_power = 0, power_type = 1, level = 80, dead = c.dead, ghost = c.ghost, corpse = c.body and { x = c.body.x, y = c.body.y, z = 21.9, same_map = true, distance = dist(c, c.body), wait = 0 },
                            ffa = marked, moving = c.goal ~= nil })
      end
    end
  end
end
local function state(i) local n = boards.pitmen["f" .. i] return n and n.state end
local function count(s, n) local k = 0 for i = 1, n do if state(i) == s then k = k + 1 end end return k end

expect(math.abs(pit.radius(36) - 36) < 0.01 and pit.radius(99) == 36 and math.abs(pit.radius(9) - 18) < 0.01 and math.abs(pit.radius(4) - 12) < 0.01, "the ring: all of the floor for thirty-six, half as wide for nine", pit.radius(9))

crowd(8)
run(8)
expect(all[1].busy == false, "no round: not used", all[1].busy)
for i = 1, 8 do all[i].goal = { x = MID.x - 900, y = MID.y } end          -- each on a walk of its own when it is called
all[3].health = 40
call("one", 8, 40)
run(4 * 39)
expect(count("ready", 8) == 8 and blows == 0, "eight at their places before the bell, no blow", count("ready", 8) .. " " .. blows)
expect(all[3].health == 100 and all[3].ate == 1 and not all[4].ate, "the one who was hurt has eaten, once, and is whole", all[3].health .. " " .. tostring(all[3].ate))
expect(#all[1].party == 0 and upkept > 0, "out of their parties, buffs seen to", #all[1].party)
local least = 1e9
for i = 1, 8 do for j = i + 1, 8 do least = math.min(least, dist(all[i], all[j])) end end
expect(least > 20, "spread about the rim", least)
run(4 * 240)
expect(count("won", 8) == 1 and count("out", 8) == 7, "one is left, seven are out", count("won", 8) .. " " .. count("out", 8))
local up, struck = 0, 0
for i = 1, 8 do
  if state(i) == "out" then
    if all[i].rose and not all[i].dead and math.abs(all[i].y - 345) < 3 then up = up + 1 end
    if all[i].health < 50 then struck = struck + 1 end
  end
end
expect(up == 7 and struck == 0, "the fallen are up again and at the north stand, and nobody strikes them any more", up .. " " .. struck)
expect(early == 0 and strangers == 0, "nobody struck before the bell or off the list", early .. " " .. strangers)
expect(not seen[all[9].guid] and not seen[all[10].guid], "the onlookers are not even shown to the class files", "")
local won
for i = 1, 8 do if state(i) == "won" then won = all[i] end end
expect(won and won.stopped and won.emote == "victory" and not won.goal, "the winner stops and cheers", won and won.emote)
local was = blows
run(40)
expect(blows == was, "and strikes no more", blows - was)
boards.pit.caller = nil
run(8)
expect(next(boards.pitmen) == nil and all[1].memory.pit == nil and all[1].busy == false, "the note taken down: all free again", tostring(all[1].busy))

crowd(4)
call("two", 4, 30)
run(4 * 33)
boards.pit.caller = nil
run(8)
was = blows
run(80)
expect(was > 0 and blows == was and all[3].stopped, "the word to stop in the middle of it: no blow after", blows - was)

crowd(4)
marked = false
call("three", 4, 30)
run(4 * 60)
expect(blows == 0, "no free-for-all mark: no blow, not even at the other side", blows)
marked = true

crowd(3, { 0, 0, 0 })
call("four", 3, 30)
run(4 * 40)
expect(not (all[1].memory.cool and all[1].memory.cool[1]), "three left: whoever can mend may", "held")
boards.pit.caller.gone = { "F3" }
run(12)
local cool, tick = all[1].memory.cool or {}, math.floor(now * 4) + 1
expect(state(3) == "out", "out by the caller's word", state(3))
expect(cool[1] and cool[2] and cool[4] and cool[1] > tick and not cool[3], "two left: no healing, their other spells as before", tostring(cool[1]))
expect(cool[1] and cool[1] - tick <= 4, "and held for a second only", cool[1])
expect(dist(all[1], MID) <= pit.radius(2) + 2 and dist(all[2], MID) <= pit.radius(2) + 2, "both inside the small ring", dist(all[1], MID))

-- The referee: the last but one of the crowd, off the list.
crowd(6)
local ref = all[7]
ref.whistle = true
me, memory = ref, ref.memory
local list = {}
for i = 1, 6 do list[i] = all[i].name all[i].bell = now + 40 end
all[6].silent = true                                       -- never comes
referee.call({ time = now, tick = 0 }, { id = "ref", names = list, wait = 40 })
run(4 * 41)
expect(boards.pit.f7.gone[1] == "F6" and #boards.pit.f7.gone == 1, "who is not at the bell is out by the referee's word", #boards.pit.f7.gone)
all[5].silent = true                                       -- a client lost in the middle of it
run(4 * 240)
me, memory = ref, ref.memory
local res = referee.result()
expect(res and res.winner and #res.falls == 5 and res.of == 6, "the referee has a winner and five falls of six", res and #res.falls)
local named, alive = 0, 0
for _, f in ipairs(res and res.falls or {}) do if f.by and string.match(f.by, "^f%d$") then named = named + 1 end end
for i = 1, 4 do if not all[i].dead and not all[i].rose then alive = alive + 1 end end
expect(named >= 3 and alive == 1, "each who was felled says by whom", named .. " " .. alive)
expect(res and state(tonumber(string.sub(res.winner, 2))) == "won", "the winner is the one who says so too", res and res.winner)
referee.stop()
run(8)
expect(all[1].busy == false and referee.result() == nil, "stopped: all free", "")

-- The server shoots on for a hunter who fell, once both are up again: each of them ends that, alive, the winner as well.
crowd(4)
for i = 1, 3 do all[i].class = 3 end
all[2].deaf = true                                        -- the first press is lost
call("shots", 4, 30)
run(4 * 29)
local soon = 0
for i = 1, 3 do soon = soon + (all[i].feigns or 0) end
run(4 * 240)
local ended = 0
for i = 1, 3 do if all[i].feigned and all[i].rose_again and not all[i].lay and not all[i].memory.hold_fire then ended = ended + 1 end end
expect(count("won", 4) == 1 and soon == 0 and ended == 3 and all[1].feigns == 1 and all[2].feigns == 2 and all[3].feigns == 1 and not all[4].feigns, "every hunter ends the shooting once after the round, and nobody else feigns",
       ended .. " " .. soon .. " " .. tostring(all[1].feigns) .. tostring(all[2].feigns) .. tostring(all[3].feigns) .. tostring(all[4].feigns))
boards.pit.caller = nil
run(8)

-- One of six never gets ready: the bell does not wait five minutes for it, but as long as anybody was ever waited for.
crowd(7, { 0, 0, 0, 0, 0, 0, 0 })
ref = all[7]
ref.whistle = true
me, memory = ref, ref.memory
list = {}
for i = 1, 6 do list[i] = all[i].name all[i].bell = now end
all[6].silent = true
local called = now
referee.call({ time = now, tick = 0 }, { id = "late", names = list, wait = 300, early = 10 })
run(4 * 130)
local bell = boards.pit.f7 and boards.pit.f7.bell - called
expect(bell and bell >= 83 and bell < 125, "one who never gets ready does not hold the bell to the last minute", bell)
me, memory = ref, ref.memory
referee.stop()
run(8)

crowd(3, { 0, 0, 0 })
call("five", 3, 30)
run(4 * 40)
all[1].memory.pit = { old = true }
run(4)
expect(type(all[1].memory.pit) == "table" and all[1].memory.pit.id == "five" and state(1) == "in", "memory of another shape: begun afresh, still in", state(1))

if bad > 0 then error(bad .. " wrong") end
