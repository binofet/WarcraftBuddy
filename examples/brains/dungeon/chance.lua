-- A chance five: five who met by themselves, given to the dungeon party by a
-- word instead of a row in instances.lua, for one run with an end (the owner,
-- 2026-12-25: residents group up by themselves for their dungeon quests).
--
-- In party.lua:  "party <tank> <healer> <three more> <dungeon>" to each of
-- the five. The party is kept over a restart (wb.keep, `chance`). The run
-- ends after the last boss or when given up; they walk out and part. Nobody
-- is placed by hand: where one of the standing parties asks for that, this
-- one gives the run up.
--
-- In another policy (a resident), which owns the character between runs:
--   local chance = include("dungeon/chance")
--   chance.begin({ tank, healer, a, b, c }, "wc")   -- true, or false and why
--   if chance.on() then chance.tick(obs) return end  -- the whole tick is ours
--   chance.message(peer, text), chance.invite(name)  -- true while it is on
--   chance.last()                                    -- { key, why, done, bosses } of the last run
--   chance.inside = function(obs) ... end            -- optional: a quest item or a hand-in near by; true while it
--     wants the tick. Asked between fights inside only, a minute at a time, with the caller's own memory, include and
--     walking in place; the party waits for that member meanwhile.
-- party.lua then runs with a memory, an include path and a wb.move_to of its
-- own; the caller's are back after every call.
local M = {}

local GATHER, UNHEARD, OUT = 2700, 600, 300   -- seconds: to be in, without the leader's word, to walk out
local MOST = 900   -- and to walk out in all; OUT is without coming nearer the door
-- A run has no hours of its own: it goes on as long as it gets on. (Three hours
-- until 27 December 2026, and one and a half more at most, from no source: of the
-- newcomers' runs twelve were ended by it, Fondan's in the Deadmines at 10:15:35
-- that day with two bosses left, 21 seconds after it came back in with water.)
-- Given up when, with the leader inside, no fight began, nothing fell and no stop
-- was passed for longer than in any run that was won: in 812 of them, 24 to 27
-- December, the longest such pause was 1,177 seconds (a wipe and the shops after
-- it). Four had longer ones, 1,292 to 4,958, each in a fight that hung. Time
-- outside does not count: one five was out for its supplies 7,913 seconds, and won.
local PAUSE_MOST = 1177
local WIPES, STUCK = 3, 360

local function kept()
  local k = wb.kept and wb.kept()
  return type(k) == "table" and k or {}
end

-- A record as we wrote it, or nil: five different names and a dungeon.
local function sound(c)
  if type(c) ~= "table" or type(c.key) ~= "string" or type(c.names) ~= "table" or #c.names ~= 5 then return nil end
  local seen = {}
  for _, n in ipairs(c.names) do
    if type(n) ~= "string" or not string.match(n, "^%l+$") or seen[n] then return nil end
    seen[n] = true
  end
  return c
end

local function list_of(c)
  local list = { instance = c.key, single = true, healer = c.names[2] }
  for i, n in ipairs(c.names) do list[i] = n end
  return list
end

-- The party kept from before a load or a restart, or nil.
function M.party(data, me)
  local c = sound(memory.chance) or sound(kept().chance)
  if not c or c.over or not data.instances[c.key] then return nil end
  local ours = false
  for _, n in ipairs(c.names) do ours = ours or n == me end
  if not ours then return nil end
  memory.chance, memory.instance, memory.ordered = c, c.key, c.key
  return list_of(c)
end

-- "party a b c d e key": the party, or nil and why not.
function M.order(text, data, me)
  local names = {}
  for w in string.gmatch(string.lower(text), "%S+") do names[#names + 1] = w end
  table.remove(names, 1)
  local key = table.remove(names)
  local c = sound({ names = names, key = key })
  if not c then return nil, "party: five different names, tank and healer first, then the dungeon" end
  local row = data.instances[key]
  if not row then return nil, "party: no dungeon " .. key end
  if row.outside and row.outside.cut_off then return nil, "party: no way on foot to " .. key end
  local ours = false
  for _, n in ipairs(names) do
    ours = ours or n == me
    if data.party_of(n) then return nil, "party: " .. n .. " has a party of its own" end
  end
  if not ours then return nil, "party: " .. me .. " is not among them" end
  memory.chance, memory.instance, memory.ordered = c, key, key
  c.new = true
  local k = kept()
  k.chance = { names = c.names, key = key }
  k.dungeon, k.assigned, k.ordered = nil, nil, nil
  if wb.keep then wb.keep(k) end
  return list_of(c)
end

-- In place of an ask to be placed: a clock. Some asks are over by themselves
-- ("in one minute we walk it"), so the run is given up only where we are
-- still within 50 yards of the place six minutes later (step).
function M.ask()
  local c = memory.chance
  if type(c) == "table" and type(c.ask) ~= "table" then c.ask = {} end
  return "stuck (a chance five is not placed; six minutes of it and the run is given up): "
end

local function stuck(obs, c)
  if type(c.crowded) == "string" then return c.crowded end   -- rise.lua: no quiet minute by our bodies
  -- On the way over the sea we wait for whoever is missing (crossing.lua):
  -- that is no standstill, and nothing of it is one afterwards. (Husdan's
  -- five, 2026-12-26 09:25:20 to 09:31:45: four stood six minutes, dressed,
  -- for the fifth.)
  if type(memory.crossing) == "table" then
    c.ask = nil
    if type(memory.still) == "table" and memory.still.placed then memory.still = nil end
    if type(memory.still_wait) == "table" and memory.still_wait.placed then memory.still_wait = nil end
    return nil
  end
  local function spoke(w) return type(w) == "table" and w.placed == true end   -- the standstill alarm's last word (party.lua)
  if spoke(memory.still) or spoke(memory.still_wait) then return "a standstill" end
  local a = c.ask
  if type(a) ~= "table" then return nil end
  if type(a.time) ~= "number" or obs.time < a.time then a.time, a.x, a.y, a.map = obs.time, obs.x, obs.y, obs.map return nil end
  if a.map ~= obs.map or (a.x - obs.x) ^ 2 + (a.y - obs.y) ^ 2 > 2500 then c.ask = nil return nil end
  return obs.time - a.time >= STUCK and "no way on from here" or nil
end

-- A way over the sea begun, or its far side: the minutes to the door have no
-- limit there, and the hours count from the door. The one way walked so far
-- took 66 minutes to the door, 50 of them in fights with players at the mine,
-- and the run inside another 134 (Husdan's five, 2026-12-26 09:15 to 12:35).
-- How long each takes is said at the door.
local function at_sea(obs, c, here)
  if c.began then return end
  if not c.sea then
    local crossing = include("crossing")
    c.sea = (type(memory.crossing) == "table" or crossing.beyond(obs, here)) and crossing.way(obs, here) ~= nil or nil
  end
  if c.sea and obs.map == here.map then
    wb.log(string.format("DG %.1f chance five: at the door over the sea after %.0f minutes; the hours count from here", obs.time, (obs.time - c.since) / 60))
    c.since, c.onward = obs.time, nil
  end
end

-- One of us who was in the party on that way and is not any more: nobody
-- waits for that one at the ship. (A party of nobody at all is one the
-- client has not been told of yet.)
local function gone(obs, c, party)
  if not c.sea or c.began or type(obs.party) ~= "table" or #obs.party == 0 then return nil end
  if type(c.with) ~= "table" then c.with = {} end
  local here = {}
  for _, m in ipairs(obs.party) do here[string.lower(m.name or "")] = true end
  for i = 2, #party do
    if here[party[i]] then c.with[party[i]] = true
    elseif c.with[party[i]] then return party[i] .. " left the party on the way" end
  end
end

-- One of the five who never was on that way: we are over the sea ourselves, and
-- that one has not said one word to us since "go", which each says every five
-- seconds from wherever it is, nor ever been in our group. No run began there,
-- and nobody waits for it. (27 Dec, 12:25 to 13:28, a load half in: with some of
-- the called the run did not begin, and their leaders stood at Grom'gol, six of
-- them, Rinhil's for seventeen hours: "waiting for pirmir".) Fifteen seconds
-- after "go", or after a restart, the word is asked for: as long as one counts.
local UNSAID = 60   -- ticks, crossing.lua's FRESH
local function never(obs, c, party, here)
  local x = memory.crossing
  if not c.sea or c.began or type(x) ~= "table" or x.word ~= "go" or type(x.since) ~= "number" or obs.tick - x.since < UNSAID or
     type(here.outside) ~= "table" or obs.map ~= here.outside.map then return nil end
  local with = type(c.with) == "table" and c.with or {}
  for _, m in ipairs(obs.party or {}) do with[string.lower(m.name or "")] = true end
  for i = 2, #party do
    local n = party[i]
    if not with[n] and not (type(x.at) == "table" and x.at[n]) and not (type(memory.heard) == "table" and memory.heard[n]) then return n .. " never set out with us" end
  end
end

-- All five down outside, on the far side of the sea: a defeat like one inside,
-- once for each time. (Husdan's five, 2026-12-26: three at the mine, 09:38,
-- 09:42 and 10:02, and no rule of ours would have sent them home.) Not on the stretch where
-- we mean to be killed.
local function beaten(obs, c, party)
  if not c.sea or c.began then return nil end
  if not obs.dead and not obs.ghost then c.down = nil return nil end
  if c.down or type(memory.crossing) == "table" or include("enemy_ground").on() or #(obs.party or {}) < #party - 1 then return nil end
  for _, m in ipairs(obs.party) do
    local h = type(memory.heard) == "table" and memory.heard[string.lower(m.name or "")]
    if not (m.dead or type(h) == "table" and h.dead or (m.health or 2) <= 1) then return nil end
  end
  c.down, c.lost = true, (type(c.lost) == "number" and c.lost or 0) + 1
  wb.log(string.format("DG %.1f chance five: all five down outside, defeat %d", obs.time, c.lost))
  return c.lost >= WIPES and "three defeats on the way" or nil
end

-- The run begun, and its leader killed outside by one far above us (party.lua's word for it, `died.by`): the way back leads through
-- land that is not ours to walk. (Seven leaders in all our logs to 29 Dec 2026, all on the way back to Gnomeregan: two of the fives
-- got there, after 71 and 242 minutes and three and four such deaths. Two others came to nothing, and the last three were still out
-- after sixteen to twenty-one hours, with two, six and eight such deaths.)
local function astray(inside)
  local d = memory.died
  return not inside and type(d) == "table" and d.by == true and "killed outside by one far above us" or nil
end

-- Inside, and in a group that our healer is not in: no run of ours any more. (One logged off stays in the group; and the
-- group's list comes in one piece, so a list with anybody on it is the whole one. Nobody on it: not told yet.) Huldan's
-- five, Zul'Farrak, 30 December 2026: back after a restart at 11:10:32, the dungeon still theirs by what is kept, in a group
-- of three without the healer, who was off on other business; in by the door, and the tank dead in each of five fights, 11:14 to 11:28.
local function unhealed(obs, party, inside)
  local healer = party.healer
  if not inside or type(healer) ~= "string" or healer == string.lower(wb.name or "") or type(obs.party) ~= "table" or #obs.party == 0 then return nil end
  for _, m in ipairs(obs.party) do if string.lower(m.name or "") == healer then return nil end end
  return "our healer " .. healer .. " is not in our group any more"
end

-- Undressed on the other side's land (enemy_ground.lua): the gear is on again
-- before we part, or whoever has the character next finds it in the bags.
-- True while at it; a fight and a death on the way are the party's.
local function dressing(why)
  local ground = include("enemy_ground")
  if not ground.on() then return false end
  ground.stop("the five part: " .. why)
  return true
end

local function downs()
  local down, n = memory.run and memory.run.down, 0
  for _ in pairs(type(down) == "table" and down or {}) do n = n + 1 end
  return n
end

local healed_line   -- below
local function over(obs, c, why, done)
  if c.over then return end
  c.over, c.done = why, done or false
  memory.healing = nil
  -- The list of the fallen is the leader's alone; the others have its number
  -- by its word. (Peshil's five, the Deadmines, 2026-12-26 18:09:06: "7 bosses
  -- down" in the leader's log and record, "0" in the four others'.)
  local n = type(c.downs) == "number" and c.downs or downs()
  c.bosses = n
  if type(obs.party) ~= "table" or #obs.party > 0 then wb.leave_party() end
  local k = kept()
  k.chance, k.dungeon, k.assigned, k.ordered = nil, nil, nil, nil
  if wb.keep then wb.keep(k) end
  include("crossing").drop()
  wb.log(string.format("DG %.1f chance five: over (%s), %s, %d bosses down", obs.time or 0, c.key, why, n))
  healed_line(obs, c, n)
end

-- Who heals this run, and what became of us under that one: the healer says it once, and the leader counts for
-- its last line, the priests' runs like the others', so that they can be set side by side. `memory.healing`: one who is
-- no priest is the healer; its class file then heals and does not strike (classes/shaman.lua, party.lua).
local CLASS = { [2] = "paladin", [5] = "priest", [7] = "shaman", [11] = "druid" }
local function healed(obs, c, party, leading)
  local ours = party.healer == string.lower(wb.name or "")
  memory.healing = ours and obs.class ~= 5 or nil
  if ours and not c.heals then
    c.heals = true
    wb.log(string.format("DG %.1f heals this run, as a %s, level %d", obs.time, CLASS[obs.class] or "class " .. tostring(obs.class), obs.level or 0))
  end
  if not leading then return end
  local n = c.count
  if type(n) ~= "table" or type(n.time) ~= "number" or obs.time < n.time then n = { time = obs.time, from = obs.time, deaths = 0, down = 0, lie = {} } c.count = n end
  local dt = obs.time - n.time
  n.time = obs.time
  local function look(name, dead)
    if dead and not n.lie[name] then n.deaths = n.deaths + 1 end
    n.lie[name] = dead or nil
    if dead then n.down = n.down + dt end
  end
  look(party[1], obs.dead or obs.ghost or false)
  for _, m in ipairs(obs.party or {}) do
    local name = string.lower(m.name or "")
    local h = type(memory.heard) == "table" and memory.heard[name]
    look(name, m.dead or type(h) == "table" and h.dead or false)
    if name == party.healer then
      n.level = m.level or n.level
      if not n.class then for _, u in ipairs(obs.units or {}) do if u.guid == m.guid then n.class = u.class end end end
    end
  end
end
function healed_line(obs, c, bosses)
  local n = c.count
  if type(n) ~= "table" then return end
  wb.log(string.format("DG %.1f chance five: healed by %s, %s of %s: %s, %d bosses, %d deaths, %.0f s dead or a ghost, all five together, in %.0f s", obs.time or 0, tostring(c.names[2]),
                       CLASS[n.class] or "class unseen", tostring(n.level or "?"), c.key, bosses, n.deaths, n.down, n.time - n.from))
end

-- Before the party's own step. True when it takes the tick.
-- `p`: leading, here, tell_all, foes(obs), fight(obs, foe).
function M.step(obs, party, p)
  local c = memory.chance
  if type(c) ~= "table" then return false end
  if c.over then   -- on party.lua alone nobody else has the tick: what strikes us is still fought
    local foes = not obs.dead and not obs.ghost and p.foes(obs) or {}
    if #foes > 0 then p.fight(obs, foes[1]) end
    return true
  end
  if type(c.since) ~= "number" or obs.time < c.since then
    c.since, c.heard, c.leaving = obs.time, obs.time, nil
    -- Still in a group, seen or not, without one of the five in it: out of
    -- it, or the tank's invitation cannot land. (Melbel, 2026-12-25 18:36:57:
    -- "refused by the server: result 5", in a group already, every five
    -- seconds, and no group in the frames.) Unseen only when the five were just
    -- named: after a restart in the run the frames fill a moment later.
    local mate, stranger = false, false
    for _, m in ipairs(obs.party) do
      local of_us = false
      for _, n in ipairs(party) do of_us = of_us or n == string.lower(m.name or "") end
      if of_us then mate = true else stranger = true end
    end
    if stranger or c.new == true and not mate then wb.leave_party() end
    c.new = nil
  end
  healed(obs, c, party, p.leading)
  local run = type(memory.run) == "table" and memory.run or {}
  local inside = obs.map == p.here.map
  at_sea(obs, c, p.here)
  if inside then c.began = true end
  if not p.leading then
    local why = not c.told and stuck(obs, c)
    if why then c.told = true wb.tell(party[1], "giveup " .. string.gsub(why, "%s+", "_")) end
    local h = type(memory.heard) == "table" and memory.heard[party[1]]
    if type(h) == "table" and type(h.time) == "number" and h.time > (c.heard or 0) then c.heard = h.time end
    if c.parted and dressing(c.parted) then return false end
    if c.parted then over(obs, c, c.parted, c.parted == "the run is done")
    elseif obs.time - (c.heard or obs.time) > UNHEARD then
      if dressing("no word of the leader") then return false end
      over(obs, c, "no word of the leader for ten minutes")
    end
    return c.over ~= nil
  end
  if c.began and not c.quit and run.done and not inside then
    p.tell_all("downs " .. downs())   -- a word of its own: one on the version before does not know it, and parts all the same
    p.tell_all("part done")
    over(obs, c, "the run is done", true)
    return true
  end
  if not c.quit then
    local n = 0
    for _ in pairs(type(run.down) == "table" and run.down or {}) do n = n + 1 end
    local sig = string.format("%s:%s:%s:%d:%s", tostring(run.n), tostring(run.pulls), tostring(run.kills), n, tostring(memory.stop))
    local on = c.onward
    if type(on) ~= "table" or on.sig ~= sig or type(on.time) ~= "number" or obs.time < on.time or not inside then
      on = { sig = sig, time = obs.time, hours = type(on) == "table" and tonumber(on.hours) or 0 }
      c.onward = on
    end
    local sea = c.sea and not c.began
    -- How long they really take, to look at: a line for each whole hour.
    local hours = math.floor((obs.time - c.since) / 3600)
    if hours > (tonumber(on.hours) or 0) then
      on.hours = hours
      wb.log(string.format("DG %.1f chance five: %d hour%s so far, %d bosses down", obs.time, hours, hours == 1 and "" or "s", n))
    end
    if c.began and obs.time - on.time > PAUSE_MOST then
      c.quit = string.format("nothing fought and nothing passed for %d minutes%s", math.floor((obs.time - on.time) / 60), type(memory.fighting) == "number" and ", in a fight that does not end" or "")
    elseif not c.began and not sea and obs.time - c.since > GATHER then c.quit = "not all at the door in 45 minutes"
    elseif (run.wipes or 0) >= WIPES then c.quit = "three wipes"
    else c.quit = c.began and astray(inside) or unhealed(obs, party, inside) or beaten(obs, c, party) or gone(obs, c, party) or never(obs, c, party, p.here) or stuck(obs, c) end
  end
  if not c.quit then return false end
  if not c.leaving then
    c.leaving = obs.time
    wb.log(string.format("DG %.1f chance five: given up (%s)%s", obs.time, c.quit, inside and ", walking out" or ""))
  end
  -- Nearer the door by five yards or more: the five minutes begin anew. (The
  -- Deadmines, 2026-12-25 22:00:21: from Mr. Smite's ship, a fight on the
  -- way, they were parted walking, most of 389 yards behind them.)
  local door = inside and p.here.exit
  if type(door) == "table" and type(door.x) == "number" and type(door.y) == "number" and type(obs.x) == "number" and type(obs.y) == "number" then
    local off = math.sqrt((obs.x - door.x) ^ 2 + (obs.y - door.y) ^ 2)
    if type(c.off) ~= "number" or type(c.nearer) ~= "number" or c.nearer < c.leaving or c.nearer > obs.time or off <= c.off - 5 then
      c.off, c.nearer = off, obs.time
    end
  end
  local nearer = type(c.nearer) == "number" and c.nearer >= c.leaving and c.nearer <= obs.time and c.nearer or c.leaving
  if not inside and dressing(c.quit) then return false end
  -- Outside, or five minutes of walking out in vain: parted. The server puts
  -- one without a party out of the instance after a minute.
  -- Dead on the far side, or with players by the bodies: at once. The way home
  -- by the spirit healer is the holder's (world/company.lua).
  local there = c.sea and not c.began or type(c.crowded) == "string"
  if not inside and (there or not obs.dead and not obs.ghost) or obs.time - nearer > OUT or obs.time - c.leaving > MOST then
    p.tell_all("downs " .. downs())
    p.tell_all("part " .. string.gsub(c.quit, "%s+", "_"))
    over(obs, c, c.quit)
    return true
  end
  -- The route as if at its end: no stop left, no boss gone back for.
  if inside then
    memory.stop, memory.seek, memory.resupply = #p.here.stops + 1, nil, nil
    if type(run.back) ~= "table" then run.back = {} end
    for i = 1, #p.here.stops do run.back[i] = true end
  end
  return false
end

-- Words between the five. True when it was ours.
function M.heard(peer, text, party, leading)
  local c = memory.chance
  if type(c) ~= "table" or c.over then return false end
  local word, why = string.match(text, "^(%l+) ?(.*)$")
  if word == "giveup" and leading then
    for _, n in ipairs(party) do
      if n == peer and not c.quit then c.quit = peer .. ": " .. string.gsub(why, "_", " ") end
    end
    return true
  elseif word == "downs" and peer == party[1] then
    c.downs = tonumber(why)
    return true
  elseif word == "part" and peer == party[1] then
    c.parted = why == "done" and "the run is done" or string.gsub(why, "_", " ")
    return true
  end
  return false
end

-- ------------------------------------------------ held by another policy

local NAMES = { "decide", "on_input", "on_message", "on_invite" }
local plain = include
local missing = {}
local function near(name)   -- the dungeon's own file first, as beside party.lua
  if not missing[name] then
    local ok, got = pcall(plain, "dungeon/" .. name)
    if ok then return got end
    if not string.find(tostring(got), "cannot read", 1, true) then error(got, 0) end
    missing[name] = true
  end
  return plain(name)
end

local host   -- while party.lua runs for another policy: that policy's memory, include and walking functions
local own, moves, drinks   -- party.lua's four functions, its two walking functions, its camp settings

-- One call into party.lua with its own things in place; the caller's back after.
local function within(name, ...)
  local mem, walk, close = memory, wb.move_to, wb.approach
  local theirs = {}
  for _, n in ipairs(NAMES) do theirs[n] = _G[n] end
  mem.dungeon_memory = type(mem.dungeon_memory) == "table" and mem.dungeon_memory or {}
  memory, include = mem.dungeon_memory, near
  host = { memory = mem, walk = walk, close = close, names = theirs }
  local ok, err = true, nil
  -- What party.lua has class.lua spare is its own, and asks for files of its own folder. Left behind after the run, every
  -- blow of ours outside failed on it ("cannot read world/held_back.lua": 215 newcomers on 27 Dec, 16:00 to 18:02).
  local class = near("class")
  local spared = type(class) == "table" and class.spared or nil
  -- So are the ways by ship and zeppelin, which crossing.lua opens for the run and nobody closed after it.
  local ride = near("world/ride")
  local side, allow = ride.side, ride.allow
  if not own then
    local camp = near("camp")
    local before = { camp.run_drinks, camp.potions }
    ok, err = pcall(plain, "dungeon/party")
    if ok then
      own = {}
      for _, n in ipairs(NAMES) do own[n] = _G[n] end
      moves, drinks = { wb.move_to, wb.approach }, { camp.run_drinks, camp.potions }
    end
    camp.run_drinks, camp.potions = before[1], before[2]
  end
  if ok then
    local camp = near("camp")
    local before = { camp.run_drinks, camp.potions }
    camp.run_drinks, camp.potions = drinks[1], drinks[2]
    wb.move_to, wb.approach = moves[1], moves[2]
    ok, err = pcall(own[name], ...)
    drinks = { camp.run_drinks, camp.potions }
    camp.run_drinks, camp.potions = before[1], before[2]
  end
  if type(class) == "table" then class.spared = spared end
  ride.side, ride.allow = side, allow
  mem.dungeon_memory = memory
  memory, include, wb.move_to, wb.approach, host = mem, plain, walk, close, nil
  for _, n in ipairs(NAMES) do _G[n] = theirs[n] end
  return ok, err
end

-- The holder's quest step, with its own things in place; ours back after,
-- whatever happens in it.
local function ask(obs)
  local mine = { memory, include, wb.move_to, wb.approach }
  local ours = {}
  for _, n in ipairs(NAMES) do ours[n] = _G[n] end
  memory, include, wb.move_to, wb.approach = host.memory, plain, host.walk, host.close
  for _, n in ipairs(NAMES) do _G[n] = host.names[n] end
  local ok, got = pcall(M.inside, obs)
  host.memory = memory
  memory, include, wb.move_to, wb.approach = mine[1], mine[2], mine[3], mine[4]
  for _, n in ipairs(NAMES) do _G[n] = ours[n] end
  return ok, got
end

local TURN, PAUSE, LOOK = 240, 480, 8   -- ticks: at it at most, then not for, and between two looks

-- Between fights, inside: true while the holder's quest step has the tick.
-- `calm`: no foe on us, nobody pulling, the phase one of rest or walk. `resting`: do we eat or drink?
function M.quest(obs, inside_map, calm, resting)
  if type(M.inside) ~= "function" or not host then return false end
  local q = memory.quest_turn
  if type(q) ~= "table" or type(q.look) ~= "number" or obs.tick < q.look - PAUSE then q = { look = 0 } memory.quest_turn = q end
  local fit = calm and obs.map == inside_map and not obs.in_combat and not obs.dead and not obs.ghost
  if fit then
    for _, m in ipairs(obs.party or {}) do fit = fit and not m.dead end
  end
  if fit and not q.since then
    fit = obs.tick >= q.look and not (resting and resting())   -- not up from our drink for it
    -- One at a time: nobody else drinking or at a quest of his own.
    for _, h in pairs(type(memory.heard) == "table" and memory.heard or {}) do
      if type(h) == "table" and h.busy and type(h.time) == "number" and obs.time - h.time < 8 then fit = false end
    end
  end
  if not fit then
    if q.since then q.since, q.look = nil, obs.tick + LOOK end
    return false
  end
  if type(q.since) == "number" and obs.tick - q.since >= TURN then
    q.since, q.look = nil, obs.tick + PAUSE
    wb.log("chance five: a minute at a quest inside is over, on with the party")
    if obs.moving then wb.stop() end
    return false
  end
  local ok, wants = ask(obs)
  if not ok then
    q.since, q.look = nil, obs.tick + PAUSE
    if q.fault ~= tostring(wants) then q.fault = tostring(wants) wb.log("chance five: the quest step inside: " .. q.fault) end
    return false
  end
  if wants ~= true then q.since, q.look = nil, obs.tick + LOOK return false end
  if type(q.since) ~= "number" then q.since = obs.tick end
  q.at = obs.tick
  return true
end

-- For "hi": at it now, the party waits.
function M.busy(obs)
  local q = memory.quest_turn
  return type(q) == "table" and type(q.at) == "number" and obs.tick >= q.at and obs.tick - q.at < 6
end

local read_for, on_file   -- the memory the kept file was read for, and the party in it (false: none)
local function record()
  local d = memory.dungeon_memory
  local c = type(d) == "table" and d.chance
  if type(c) == "table" then return c end
  -- After a restart: memory is empty, the party is kept. Read once for a memory, not every tick:
  -- world/alliance.lua asks M.on() each tick, and reading the whole kept file each time took 2 to
  -- 2.7 ms, half a core for a program of fifty (25 Dec). Written since only by a party of ours,
  -- which is in memory then; one that would not begin: M.begin.
  if read_for ~= memory then read_for, on_file = memory, kept().chance or false end
  return on_file or nil
end

function M.on()
  local c = sound(record())
  return c ~= nil and not c.over
end

function M.last()
  local d = memory.dungeon_memory
  local c = type(d) == "table" and sound(d.chance)
  return c and c.over and { key = c.key, why = c.over, done = c.done == true, bosses = c.bosses or 0, inside = c.began == true } or nil
end

function M.begin(names, key)
  if M.on() then return false, "a run is under way" end
  memory.dungeon_memory = { heard = {}, stop = 1, run = { n = 0 } }
  local ok, err = within("on_input", "party " .. table.concat(names, " ") .. " " .. key)
  read_for = nil
  if not ok then memory.dungeon_memory = nil return false, tostring(err) end
  return true
end

-- A run nobody ever drove, put away: no word to the others, no group left.
function M.drop()
  memory.dungeon_memory = nil
  local k = wb.kept and wb.kept()
  if type(k) == "table" and k.chance ~= nil and wb.keep then k.chance = nil wb.keep(k) end
  read_for = nil
end

-- A fault is said once and costs the tick; twenty in a row end the run.
function M.tick(obs)
  -- The offers of loot come to the holder's on_roll, into its memory: handed
  -- to the party, whose votes they are. (The Deadmines, 2026-12-25 18:55 to
  -- 22:00: twenty offers to each of five, not one answered in the run.)
  local d = memory.dungeon_memory
  if type(d) == "table" and type(memory.rolls) == "table" and #memory.rolls > 0 then
    if type(d.rolls) ~= "table" then d.rolls = {} end
    for _, r in ipairs(memory.rolls) do d.rolls[#d.rolls + 1] = r end
    memory.rolls = nil
  end
  local ok, err = within("decide", obs)
  if ok then M.faults = 0 return end
  M.faults = (M.faults or 0) + 1
  if M.fault ~= tostring(err) then
    M.fault = tostring(err)
    wb.log("chance five: " .. M.fault)
  end
  if M.faults >= 20 then
    local mem = memory
    local d = type(mem.dungeon_memory) == "table" and mem.dungeon_memory or {}
    d.chance = sound(d.chance) or sound(kept().chance)
    mem.dungeon_memory, M.faults = d, 0
    memory, include = d, near
    local fine, no = true, nil
    if d.chance then fine, no = pcall(over, obs, d.chance, "a fault in the policy") end
    memory, include = mem, plain
    if not fine then wb.log("chance five: " .. tostring(no)) end
  end
end

function M.message(peer, text)
  if not M.on() then return false end
  local ok, err = within("on_message", peer, text)
  if not ok then wb.log("chance five: " .. tostring(err)) end
  return true
end

function M.invite(name)
  if not M.on() then return false end
  within("on_invite", name)
  return true
end

return M
