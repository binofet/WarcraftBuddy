-- The party at the Gurubashi Arena: guests of both sides come in, swear peace, eat, dress up, fight two short rounds in the
-- pit (world/pit.lua) and one with everybody, fire a rocket for each who falls, and crown the last one. Every round has its
-- prize (world/prize_list.lua): called out before the bell, and worn and shown in the pit before the next round is called.
--
--   wb ctl <name> brain use lua:/path/to/world/party.lua        -- every guest; whoever is told nothing else is a fighter
--   wb ctl <name> brain input as host                           -- fights in no round; sets up the launchers, calls out
--   wb ctl <name> brain input as steward [Name]                 -- fights in no round; looks after Name
--   wb ctl <name> brain input begin                             -- to one host: the evening, from the start
--   wb ctl <name> brain input begin feast                       -- ... from there on: arrive feast steel fire all crown
--   wb ctl <name> brain input begin all dry                     -- a rehearsal: no drink, costume, launcher or rocket is used up
--
-- For the screen and for whoever hands the prizes over, lines of the leading host: "party: prize: show all rounds" as the feast
-- begins, "show steel" with the call, "won steel <Name> <item> <item>" the moment it is won,
-- "worn steel <Name> <item> <item>" once it is on.
--
--   wb ctl <name> brain input stop                              -- to the same one: over for everybody, blows as well
--
-- Who is there, and who takes part in what, comes from the guests' own notes (board "guests"), never from a list in here.
-- What is on is one note of the leading host (board "party"): { stage =, since =, ends =, round = }.
-- Peace: nobody strikes a guest outside a round. A beast or a stranger who goes for one of us is answered.
memory = memory or {}
local pit = include("world/pit")
local referee = include("world/referee")
local prizes = include("world/prizes")
local combat = include("combat")
local emotes = include("emotes")

-- The evening. Minutes: the programme as agreed for 28 December 2026; the longest a stage may take. A round ends when it is won.
-- What the full run of 27 December 2026 took, with 40 guests: 21 s from the word to all on the stand (they had set off 20 s
-- before it); steel 61 s from the call to the bell and 25 s of fight, fire 75 and 57, all 69 and 171. The feast had eight
-- minutes and nobody saw anything happen: two at the most is the owner's word. Fire has as long as steel since there are more than eight.
local PROGRAMME = {
  { stage = "arrive", minutes = 5, line = "Welcome to the arena! Whoever came to fight, wait for the pit. Until then: peace!" },
  { stage = "feast", minutes = 2, line = "Drinks are open! Put on what you brought, and show yourselves!" },
  { stage = "steel", minutes = 6, classes = { [1] = true, [4] = true }, line = "Steel! Warriors and rogues, into the pit!" },
  { stage = "fire", minutes = 6, classes = { [8] = true, [9] = true }, line = "Fire! Mages and warlocks, into the pit!" },
  { stage = "all", minutes = 16, classes = true, line = "Now all of you! Everybody against everybody, and the last one standing wears the crown!" },
  { stage = "crown", minutes = 4, line = "%s! %s is the last one standing! Every rocket you have left, into the sky!" },
}
local BELL = { steel = 3, fire = 3, all = 5 }             -- minutes: the latest bell after the call, by the same programme
local SHOW = 11                                           -- seconds a prize is held up: as long as one line of the stream's voice takes (the median
                                                          -- of 77 of her lines, 28 December 2026)
local COUNTDOWN = 10                                      -- seconds from "all are ready" to the bell: a count from ten

-- The north stand: outside the free-for-all ground (that ends at y 332), and within a launcher's reach of its middle. Each
-- place was tried with our own route finder on 26 December 2026.
local STAND = { x = -13205, y = 342, z = 43.3 }
-- Where the hosts set up the launchers: on the steps before the stand, so that who watches the pit has the rockets before
-- them: filmed from the stand on 26 December 2026. Behind the guests, as at first, nobody saw one rocket. From the last
-- place at either end it is 34 yards to the nearer one, and a launcher reaches 35 (its published data).
local LAUNCHERS = { { x = -13213, y = 325, z = 33.5 }, { x = -13197, y = 325, z = 33.5 } }
-- More guests than places: the next ones stand between them, a third of a step to the right, then to the left. All 135 places were tried
-- with our own route finder on 28 December 2026.
local ROWS, COLUMNS, STEP = { 342, 338, 346 }, 15, 5
local BETWEEN_PLACES = { [0] = 0, STEP / 3, -STEP / 3 }
local PIT = { x = -13210.4, y = 276, z = 21.9 }
-- Item numbers: what the pictures of 26 December 2026 showed to be seen.
local COSTUMES = { 49704, 43499, 44719, 33079 }      -- the first one held is worn: the murloc, which eight have from the trial, last
local DRINKS = { 6657, 8529, 19221 }
local ROCKETS = { 21718, 21714, 21716, 21576, 21571, 21574 }
local LUCKY, LAUNCHER = 21744, 21570
local LAUNCHER_LASTS = 1800                               -- seconds, by the item's own text
local APART = 3                                            -- seconds from one use to the next: the longest shared cooldown among these things
                                                          -- (Noggenfogger's 3; rockets have 2, by the published item data). In the
                                                          -- trial of 26 December 2026 a rocket after 0.25 s was refused as not ready.
local WAIT = 90                                           -- seconds a machine waits for whoever is to sit in it: "a good minute" is the wish
local DRESSED = 56                                        -- the aura that changes a shape (the client's spell data)

local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

local M = {}
local now, my_name, prize

local function low(name) return string.lower(name or "") end
local function title(name) return string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2) end
local names = {}
local function name_of(guid)
  if not names[guid] then names[guid] = wb.player_name(guid) end
  return names[guid] and low(names[guid])
end
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function own()
  if type(memory.party) ~= "table" then memory.party = { as = "fighter" } end
  return memory.party
end

-- Read once a second, as often as they are written: a hundred guests are a hundred small files.
local seen_at, seen
local function guests()
  local second = now and math.floor(now.tick / 4)
  if seen and second and seen_at == second then return seen end
  local list = {}
  seen_at, seen = second, list
  for _, who in ipairs(wb.posters("guests") or {}) do
    local g = wb.posted("guests", who)
    if type(g) == "table" and g.class then list[#list + 1] = { name = who, class = g.class, as = g.as, there = g.there, prize = type(g.prize) == "table" and g.prize or {}, wears = g.wears, shown = g.shown, side = g.side, seated = g.seated,
                                                            ward = g.ward, ride = g.ride, board = g.board, sees = g.sees, seat = g.seat } end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

local function note()
  for _, who in ipairs(wb.posters("party") or {}) do
    local n = wb.posted("party", who)
    if type(n) == "table" and type(n.stage) == "string" and type(n.since) == "number" and type(n.ends) == "number" then return n end
  end
end

-- How many of these we hold, and one of them to use.
local function held(entries)
  local n, first = 0, nil
  for _, entry in ipairs(entries) do
    for _, item in ipairs(wb.items() or {}) do
      if item.entry == entry then n = n + (item.count or 1) first = first or item end
    end
  end
  return n, first
end

local function guest(name)
  for _, g in ipairs(guests()) do if g.name == low(name) then return g end end
end

-- The guest of honour, who has no note: the name a steward was given and that steward's side; and where any of us saw them last. In a
-- crowd each of us sees the nearest players only, so one who stands there tells the others.
local FRESH = 3                                           -- seconds: a note is written every second; older, and its writer is gone
local function honoured()
  for _, g in ipairs(guests()) do if g.as == "steward" and type(g.ward) == "string" then return g.ward, g.side end end
end
local function where(obs)
  local best
  for _, g in ipairs(guests()) do
    local s = g.sees
    if type(s) == "table" and type(s.at) == "number" and type(s.x) == "number" and obs.time - s.at <= FRESH and (not best or s.at > best.at) then best = s end
  end
  return best
end

-- Whether the seat beside that driver is free, by those who see the machine: the server takes the mark off as it fills
-- (Vehicle.cpp, UNIT_NPC_FLAG_PLAYER_VEHICLE; a motorcycle has one seat to fill). true, false, or nil: nobody looks.
local SEAT = 0x02000000
local function seat_free(obs, driver)
  local free, taken = 0, 0
  for _, g in ipairs(guests()) do
    local s = g.seat
    if type(s) == "table" and s.of == driver and type(s.at) == "number" and obs.time - s.at <= FRESH then
      if s.free then free = free + 1 else taken = taken + 1 end
    end
  end
  if free > 0 then return true end
  if taken > 0 then return false end
end

-- Whose machine it is about: the winner's, and once that one has given up, the other's.
local function driver(n)
  local r = n.reserve and guest(n.reserve)
  return r and r.ride and r.ride ~= "none" and n.reserve or n.driver
end

local function look(obs, n)
  local ward, sees, seat = honoured(), nil, nil
  local crown = n and n.stage == "crown"
  if not ward and not crown then return end
  local whose = crown and driver(n)
  for _, u in ipairs(obs.units or {}) do
    if u.is_player then
      local who = name_of(u.guid)
      if who and who == ward then sees = { x = u.x, y = u.y, z = u.z, at = obs.time } end
      if who and who == whose then seat = { of = who, free = math.floor((u.npc_flags or 0) / SEAT) % 2 == 1, at = obs.time } end
    end
  end
  return sees, seat
end

-- The leading host ---------------------------------------------------------------------------------------------------------

local function enter(obs, m, i)
  local s = PROGRAMME[i]
  if not s then wb.log("party: the evening is over") m.lead = nil referee.stop() wb.post("party", nil) return end
  m.lead = { at = i, since = obs.time, prize = s.stage == "crown" and m.winner and m.prize and { stage = "all", winner = m.winner, items = table.concat(m.prize, " "), since = obs.time } or nil }
  local names = {}
  if s.classes then
    for _, g in ipairs(guests()) do
      if g.as == "fighter" and (g.there or type(m.came) == "table" and m.came[g.name]) and (s.classes == true or s.classes[g.class]) then names[#names + 1] = g.name end
    end
    if #names < 2 then wb.log("party: " .. s.stage .. ": " .. #names .. " to fight, left out") return enter(obs, m, i + 1) end
    referee.call(obs, { id = s.stage .. math.floor(obs.time), names = names, wait = 60 * BELL[s.stage], early = COUNTDOWN })
  end
  local ends = obs.time + 60 * s.minutes
  wb.post("party", { stage = s.stage, since = obs.time, ends = ends, winner = m.winner, prize = s.stage == "crown" and m.prize or nil,
                     second = s.stage == "crown" and m.second or nil,
                     dry = m.dry, driver = s.stage == "crown" and m.winner and low(m.winner) or nil,
                     reserve = s.stage == "crown" and m.reserve or nil })
  m.lead.ends = ends
  wb.log(string.format("party: %s, %d guests, %d to fight", s.stage, #guests(), #names))
  if prizes.said(s.stage) then wb.log("party: prize: show " .. (s.classes and s.stage or "all rounds")) end
end

-- A steward does not count: it stands where the one it looks after stands.
local function everybody_there(but)
  for _, g in ipairs(guests()) do if not g.there and g.name ~= but and g.as ~= "steward" then return false end end
  return true
end

-- A round is won: what for, and by whom. Whoever hands the prizes over reads this line. The last to fall is the runner-up: a seat
-- beside the winner is only for one of the same side, for the server wants the two in one group.
local function won(obs, m, stage, falls)
  local g = m.winner and guest(m.winner)
  local last = falls and falls[#falls]
  local b = last and guest(last.name)
  m.second = stage == "all" and g and b and g.side and g.side == b.side and b.name or nil
  -- The winner drives the guest of honour out of the arena. Of the other side, that takes a group across the sides, which the realm must
  -- allow (28 December 2026: refused as "wrong faction" until it was switched on): should the guest not get in, the last of the guest's
  -- own side to fall drives them, with a machine of their own.
  local ward, side = honoured()
  m.reserve = nil
  if stage == "all" and ward and g and g.side ~= side then
    for i = #(falls or {}), 1, -1 do
      local f = guest(falls[i].name)
      if f and f.side == side then
        m.reserve = f.name
        wb.log(string.format("party: ride: if %s cannot take %s, %s does, with a machine of their own", title(m.winner), title(ward), title(f.name)))
        break
      end
    end
  end
  m.prize = g and g.prize[stage] or nil
  m.lead.prize = m.prize and { stage = stage, winner = m.winner, items = table.concat(m.prize, " "), since = obs.time } or nil
  if m.prize then wb.log(string.format("party: prize: won %s %s %s", stage, title(m.winner), m.lead.prize.items)) end
end

-- Between a round and the next call: the winner puts the prize on and shows it, alone in the pit. Over when it has been shown;
-- or, if it never comes, when all the others are back on the stand.
local function shown(obs, m)
  local p = m.lead.prize
  if type(p) ~= "table" or type(p.items) ~= "string" then return true end
  local g = guest(p.winner)
  if g and g.wears == p.since and not p.worn then
    p.worn = true
    wb.log(string.format("party: prize: worn %s %s %s", p.stage, title(p.winner), p.items))
  end
  if g and p.worn then return g.shown == p.since end
  if not g or everybody_there(g.name) then
    wb.log(string.format("party: prize: %s has not got %s, on without it", title(p.winner), p.items))
    return true
  end
  return false
end

local function lead(obs, m)
  if type(m.lead) ~= "table" then m.lead = nil return end
  if type(m.lead.at) ~= "number" or type(m.lead.ends) ~= "number" then m.lead = nil return end
  local s, state = PROGRAMME[m.lead.at], referee.step(obs)
  if obs.tick % 4 ~= 0 then return end
  if type(m.came) ~= "table" then m.came = {} end           -- who was on the stand this evening: they may be called from anywhere
  for _, g in ipairs(guests()) do if g.there then m.came[g.name] = true end end
  local done = obs.time >= m.lead.ends
  if s.stage == "arrive" then
    done = done or everybody_there()
  elseif s.classes then
    if state == "over" then
      local result = referee.result()
      m.winner, m.lead.won = result.winner, true
      referee.stop()
      won(obs, m, s.stage, result.falls)
      if m.lead.prize and s.stage ~= "all" then             -- the last winner shows it at the crowning
        wb.post("party", { stage = "won", of = s.stage, since = obs.time, ends = m.lead.ends, winner = m.winner, prize = m.prize, dry = m.dry })
      end
    elseif done and not m.lead.won then
      wb.log("party: " .. s.stage .. ": not won in time, ended")
      m.winner, m.prize, m.second, m.reserve = nil, nil, nil, nil
      referee.stop()
    end
    -- The next call comes as soon as the prize has been shown: the fallen go from where they are to their places in the pit, and the bell waits for them
    -- (pit.lua). Until all were back on the stand, 71 s went by in the second run of 27 December 2026 and nothing happened.
    if m.lead.won then done = s.stage == "all" or shown(obs, m) end
  elseif s.stage == "crown" and type(m.lead.prize) == "table" and not m.lead.prize.worn then
    if shown(obs, m) and not m.lead.prize.worn then m.lead.prize = nil end
  end
  -- Nobody is stopped on the way out: the evening is over when they are out of the arena. If one is stuck, after four waits more.
  if done and s.stage == "crown" and obs.time < m.lead.ends + 4 * WAIT then
    for _, name in ipairs({ m.winner or "", m.reserve or "" }) do
      local g = guest(name)
      if g and g.ride and g.ride ~= "out" and g.ride ~= "none" then done = false end
    end
  end
  if done then enter(obs, m, m.lead.at + 1) end
end

-- Every guest --------------------------------------------------------------------------------------------------------------

-- Our place on the stand, by our place among the guests. Hosts stand in the middle, where a launcher reaches everybody.
local function place(obs, m)
  if not m.place or obs.tick % 40 == 0 then
    local list, k, host = guests(), 0, 0
    for i, g in ipairs(list) do if g.name == my_name then k = i end end
    for _, g in ipairs(list) do if g.as == "host" then host = host + 1 if g.name == my_name then m.place = { x = STAND.x + (host % 2 == 1 and -2 or 2), y = 350, z = 44.6 } return m.place end end end
    k = math.max(k, 1) - 1
    local col, row = k % COLUMNS, math.floor(k / COLUMNS) % #ROWS
    m.place = { x = STAND.x + (col - (COLUMNS - 1) / 2) * STEP, y = ROWS[row + 1], z = STAND.z }
    m.place.x = m.place.x + BETWEEN_PLACES[math.floor(k / (COLUMNS * #ROWS)) % 3]
  end
  return m.place
end

-- n things, evenly through the stage, everybody a little after the one before: whose turn it is by the clock alone.
local function turn(obs, m, n, uses)
  local list, k = guests(), 0
  for i, g in ipairs(list) do if g.name == my_name then k = i - 1 end end
  local each = (n.ends - n.since) / math.max(uses, 1)
  return math.floor((obs.time - n.since) / each - k / (#list + 1)) + 1
end

local function use(m, item, what)
  m.used = now.time
  wb.use_item(item.guid)
  wb.log("party: " .. what .. " " .. item.entry)
end

-- Whoever comes back late owes more than one: they come one after another, never at once.
local function resting(obs, m)
  return m.used and obs.time - m.used < APART and obs.time >= m.used
end

-- One drink of each kind, so that the costumes are on for a while before the first call. The drinks first and the costume last: a drink of deviate fish takes a costume off again (seen on 26 December 2026), and
-- whoever is not called to the first rounds then stands there in it.
local function feast(obs, m, n)
  if not m.feast then
    local kinds = held(COSTUMES) > 0 and 1 or 0
    for _, d in ipairs(DRINKS) do if held({ d }) > 0 then kinds = kinds + 1 end end
    m.feast = { uses = kinds, done = 0 }
  end
  local f = m.feast
  if resting(obs, m) or turn(obs, m, n, f.uses) <= f.done or f.done >= f.uses then return false end
  f.done = f.done + 1
  local item
  if f.done == f.uses then local _, c = held(COSTUMES) item = c end
  if not item then local _, d = held({ DRINKS[1 + f.done % #DRINKS], DRINKS[1], DRINKS[2], DRINKS[3] }) item = d end
  if item then use(m, item, "to feast") return true end
  return false
end

-- A rocket for each who falls, from the stand: hosts, stewards and those who fell before. As likely as makes ours last to
-- the end. The lucky ones are kept. (In the trial of 26 December 2026 the round of eight was over in 74 seconds, before
-- anybody who fell was back: without the hosts nothing would go up.)
local function salute(obs, m)
  if obs.tick % 4 ~= 0 then return false end
  local r = pit.round()
  local left = r and r.bell and obs.time >= r.bell and #pit.standing(r)
  if not left then return false end
  if m.salute ~= r.id then m.salute, m.left = r.id, #r.names end
  if left >= m.left then return false end
  if resting(obs, m) then return false end
  m.left = left
  local n, item = held(ROCKETS)
  if n > 0 and math.random() < n / math.max(left, 1) then use(m, item, "rocket") return true end
  return false
end

-- Onto the machine: false when there is none, or not now.
local function mount(obs)
  if obs.in_combat or obs.casting_spell or obs.tick % 8 ~= 0 then return false end
  local horse, knows = prizes.horse(obs.race), false
  for _, s in ipairs(wb.spellbook() or {}) do knows = knows or s.id == horse.spell end
  local _, thing = held({ horse.item })
  if not knows and not thing then return false end
  if obs.moving then wb.stop() return true end
  if knows then wb.cast(horse.spell) else wb.use_item(thing.guid) end
  return true
end

-- The machine of the last winner: its spell is learned from the thing itself, then it is called, and goes round the pit three times,
-- halfway between the middle and the rim.
-- First alone; and once more with the runner-up, as soon as that one sits in the sidecar.
local ROUND, LAPS, CORNERS = 18, 3, 8
local function ride(obs, sh, n)
  if wb.mounted and wb.mounted() then
    local second = n.second and guest(n.second)
    if second and second.seated and not sh.both and sh.corner and sh.corner > LAPS * CORNERS then
      sh.both, sh.corner, sh.to, sh.faced_again = true, 0, nil, nil
      wb.log("party: lap of honour with " .. title(n.second))
    end
    if not sh.corner then sh.corner = 0 wb.log("party: lap of honour") end
    if sh.corner > LAPS * CORNERS then return false end
    local a = math.pi / 2 + 2 * math.pi * sh.corner / CORNERS
    local at = { x = PIT.x + ROUND * math.cos(a), y = PIT.y + ROUND * math.sin(a) }
    if flat(obs, at) < 7 then sh.corner = sh.corner + 1     -- half the way it goes in a second: on without a halt
    elseif not obs.moving or sh.to ~= sh.corner then sh.to = sh.corner wb.move_to(at.x, at.y, PIT.z) end
    return true
  end
  if sh.corner and sh.corner > LAPS * CORNERS then return false end
  return mount(obs)
end
-- After the laps: to the guest of honour, wait until they sit, and out of the arena by the way everybody came in; at a walk where
-- people are to see it, at the machine's own pace between. The guest climbs in by a click of their own.
local GATE = { x = -13277, y = 127 }                      -- the way in; from there on it is the road
local ROAD = { x = -13400, y = 90, z = 28 }               -- on the road, 370 yards from the stand by our own route finder (28 December 2026)
local SLOW_FIRST, SLOW_LAST = 20, 40                      -- yards at a walk: 8 and 16 s at 2.5 yards a second
local function has_machine(obs)
  local horse = prizes.horse(obs.race)
  for _, s in ipairs(wb.spellbook() or {}) do if s.id == horse.spell then return true end end
  return held({ horse.item }) > 0
end
local function gait(sh, slow)
  if sh.slow ~= slow then sh.slow = slow wb.walk(slow) end
end
local function escort(obs, n, sh)
  local ward = honoured()
  local function go(phase, text)
    sh.phase, sh.phase_at = phase, obs.time
    if text then wb.log("party: ride: " .. text) end
  end
  if not sh.phase then
    if ward and where(obs) then go("fetch", "to " .. title(ward))
    else go("going", (ward and title(ward) .. " is not here, " or "") .. title(my_name) .. " rides out alone") end
  end
  if not (wb.mounted and wb.mounted()) then mount(obs) return true end
  if sh.phase == "fetch" or sh.phase == "wait" then
    local at, near = where(obs), false
    local second = n.second and guest(n.second)
    if second and second.seated and obs.time - sh.phase_at < WAIT then return true end      -- first the one who still sits there gets out
    if not at then go("going", title(ward) .. " is not here, " .. title(my_name) .. " rides out alone") return true end
    for _, p in ipairs(obs.party or {}) do near = near or low(p.name) == ward end
    if not near and obs.party and #obs.party > 0 then
      if obs.tick % 8 == 0 then wb.leave_party() end
      return true
    end
    local far = flat(obs, at)
    if sh.phase == "fetch" then
      if far > 3.5 then                                   -- the server seats whoever is within 5 yards
        if not obs.moving or obs.tick % 8 == 0 then wb.move_to(at.x, at.y, at.z) end
        return true
      end
      if obs.moving then wb.stop() end
      sh.waited = sh.waited or obs.time
      go("wait", "beside " .. title(ward) .. ", the seat is free")
      return true
    end
    local free = seat_free(obs, my_name)
    if free then sh.was_free = true end
    if near and sh.was_free and free == false then go("going", title(ward) .. " is in")
    elseif obs.time - sh.waited > WAIT and n.driver == my_name and n.reserve then go("yield", title(ward) .. " did not get in, " .. title(n.reserve) .. " is to try")
    elseif obs.time - sh.waited > WAIT then go("going", title(ward) .. " did not get in, " .. title(my_name) .. " rides out alone")
    elseif far > 10 then sh.phase = "fetch"               -- walked off: after them, the clock runs on
    elseif not near and (not sh.invited or obs.time - sh.invited >= 10) then sh.invited = obs.time wb.invite(title(ward)) end
    return true
  end
  if sh.phase == "yield" then                             -- the guest is free for the other's group; then both ride out together
    local r = guest(n.reserve)
    if obs.party and #obs.party > 0 and obs.tick % 8 == 0 then wb.leave_party() end
    if r and r.ride ~= "none" and r.ride ~= "going" and r.ride ~= "out" and obs.time - sh.phase_at < 2 * WAIT then return true end
    go("going", title(my_name) .. " rides out alone")
  end
  local left = flat(obs, ROAD)
  sh.from = sh.from or { x = obs.x, y = obs.y }
  gait(sh, flat(obs, sh.from) < SLOW_FIRST or left < SLOW_LAST)
  if sh.phase == "going" and flat(obs, PIT) >= flat(GATE, PIT) then go("out", "out of the arena") end
  if left <= 4 then
    if obs.moving then wb.stop() end
  elseif not obs.moving then wb.move_to(ROAD.x, ROAD.y, ROAD.z) end
  return true
end

-- The winner, alone in the middle of the pit: puts the prize on, shows it before the stand, and after the last round mounts as well.
-- Until the stage is over it stays there. Armor goes on only out of a fight; a weapon does at any time (the server's rule).
local FEATS = { "victory", "roar", "flex", "cheer" }
local MAIN_HAND = { [13] = true, [17] = true, [21] = true }
local function show(obs, m, n)
  if type(m.show) ~= "table" or m.show.since ~= n.since then m.show = { since = n.since, feats = 0 } end
  local sh = m.show
  local wear = prizes.wear(n.prize)
  if n.stage == "crown" then
    m.crowned = true                                      -- nothing of the old goes back on over it
    if #wear == 0 or wear[#wear] ~= prizes.CROWN and held({ prizes.CROWN }) > 0 then wear[#wear + 1] = prizes.CROWN end
  end
  local all_on = true
  for _, entry in ipairs(wear) do
    local _, item = held({ entry })
    if not item or not item.worn then
      all_on = false
      if item and obs.tick % 4 == 0 and not obs.casting_spell and (not obs.in_combat or MAIN_HAND[item.inventory_type or 0]) then
        wb.equip(item.guid)
        return
      end
    end
  end
  if all_on and not sh.on then sh.on = true wb.log("party: the prize is on") end
  -- If a piece is missing after a third of the crowning, the machine does not wait for it.
  if n.stage == "crown" and (sh.done or obs.time - n.since > (n.ends - n.since) / 3) and ride(obs, sh, n) then return end
  if n.stage == "crown" and sh.corner and sh.corner > LAPS * CORNERS then
    sh.lapped = sh.lapped or obs.time
    -- A runner-up whose client can take the seat is waited for in the middle; after the second ride, or without one, it goes out.
    local second = n.second and guest(n.second)
    if sh.phase or sh.both or not (second and second.board) or obs.time - sh.lapped > WAIT then
      sh.away = true
      escort(obs, n, sh)
      return
    end
  end
  if flat(obs, PIT) > 3 then
    if not sh.sent or not obs.moving then sh.sent = true wb.move_to(PIT.x, PIT.y, PIT.z) end
    return
  end
  if obs.moving or obs.casting_spell then return end
  if not sh.faced or sh.corner and not sh.faced_again then
    sh.faced, sh.faced_again = true, sh.corner ~= nil
    wb.face(math.atan2(STAND.y - obs.y, STAND.x - obs.x))
    return
  end
  if not sh.on then return end
  sh.at = sh.at or obs.time
  if obs.time - sh.at >= SHOW then sh.done = true
  elseif obs.time - sh.at >= sh.feats * SHOW / #FEATS then
    sh.feats = sh.feats + 1
    wb.emote(FEATS[sh.feats])
  end
end

-- The winner asks the runner-up into the group; the runner-up comes down and takes the seat. Only where the client can (28 Dec 2026).
local function ask(obs, m, n)
  if not n.second or not wb.board_player or m.show.asked then return end
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and not u.dead and not u.in_party and name_of(u.guid) == n.second then
      m.show.asked = true
      wb.invite(title(n.second))
    end
  end
end

-- The seat was given: we sit on somebody else's vehicle. From then on not a step, a turn or a gait of ours.
local function seated(obs)
  local driver = wb.vehicle and wb.vehicle()
  return driver ~= nil and driver ~= false and driver ~= obs.guid
end

local function sidecar(obs, n)
  local winner = guest(n.winner)
  if winner and winner.ride and winner.ride ~= "laps" then        -- the lap is over: out, for the seat is for another
    if obs.tick % 8 == 0 then
      if seated(obs) then wb.leave_vehicle() elseif obs.party and #obs.party > 0 then wb.leave_party() end
    end
    return seated(obs)
  end
  if seated(obs) then return true end
  local driver
  for _, u in ipairs(obs.units or {}) do if u.is_player and name_of(u.guid) == low(n.winner) then driver = u end end
  if not driver or not driver.in_party then
    if flat(obs, PIT) > 8 then                            -- near the middle, where the winner stops
      if not obs.moving then wb.move_to(PIT.x, PIT.y + 5, PIT.z) end
    elseif obs.moving then wb.stop() end
    return true
  end
  if flat(obs, PIT) > 8 then
    if not obs.moving then wb.move_to(PIT.x, PIT.y + 5, PIT.z) end
  elseif driver.distance <= 4 and obs.tick % 8 == 0 and not obs.in_combat then  -- the server wants 5 yards (INTERACTION_DISTANCE is 5.5)
    if obs.moving then wb.stop() end
    wb.board_player(driver.guid)
  elseif driver.distance > 4 and flat(driver, PIT) <= 4 and obs.tick % 4 == 0 then wb.move_to(driver.x, driver.y, driver.z) end
  return true
end

local function crowning(obs, m, n)
  if not m.finale then m.finale = { uses = held({ LUCKY }) + (held(ROCKETS)), done = 0 } end
  local f = m.finale
  if f.done >= f.uses or resting(obs, m) or turn(obs, m, n, f.uses) <= f.done then return false end
  f.done = f.done + 1
  local lucky, l = held({ LUCKY })
  local plain, r = held(ROCKETS)
  -- The two kinds in turn as long as there are both.
  local item = (f.done % 2 == 1 and l or r) or l or r
  if item then use(m, item, "rocket") return true end
  return false
end

-- Undress before a fight: the shape goes, nothing else.
local function undress(obs)
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    local f = wb.spell(a.spell)
    for i = 1, 3 do
      if f and f.auras and f.auras[i] == DRESSED and wb.cancel_aura then wb.cancel_aura(a.spell) return true end
    end
  end
  return false
end

-- The count of the peace: every blow of a guest at us outside a round is a line of the log. There must be none. A wound
-- laid in the round goes on bleeding after it (the trial of 26 Dec 2026: the winner of the first round, by one already
-- dead), so what is on us as a round ends does not count, and neither does a blow older than the peace.
local function watch(obs, m, among)
  if not m.peace then
    m.peace = { since = obs.time, wounds = {} }
    for _, a in ipairs(wb.auras(obs.guid) or {}) do m.peace.wounds[a.spell] = true end
  end
  if obs.tick % 4 ~= 0 then return end
  for _, b in ipairs(wb.blows and wb.blows(1) or {}) do
    if b.to == obs.guid and b.landed and b.kind ~= "heal" and b.by ~= obs.guid and among[name_of(b.by) or ""]
       and not (b.spell and m.peace.wounds[b.spell]) and (b.age or 0) <= obs.time - m.peace.since then
      wb.log(string.format("party: PEACE BROKEN by %s with %s", names[b.by], b.spell and tostring(b.spell) or "a weapon"))
    end
  end
end

-- A beast that goes for us, or a stranger who struck us: a player who only looks at us (targeting_me) is no foe. The owner's own
-- character comes with no guest note (28 December 2026).
local function struck_by(guid, obs)
  for _, b in ipairs(wb.blows and wb.blows(10) or {}) do
    if b.by == guid and b.to == obs.guid and b.kind ~= "heal" then return true end
  end
  return false
end

local function trouble(obs, among)
  if not obs.in_combat then return false end
  local foe
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and u.targeting_me and not (u.is_player and (among[name_of(u.guid) or ""] or not struck_by(u.guid, obs))) and (not foe or u.distance < foe.distance) then foe = u end
  end
  if foe then combat.fight(obs, foe) return true end
  return false
end

-- A steward stays with the one it looks after: asks it into the group when it comes in sight, heals it, goes where it goes.
local function steward(obs, m, n)
  if not m.ward then return false end
  local ward
  local d = n and n.stage == "crown" and n.driver and guest(driver(n))
  if d and d.ride and d.ride ~= "laps" and d.ride ~= "none" and honoured() == low(m.ward) then        -- the driver is to have them in the group
    if obs.party and #obs.party > 0 and obs.tick % 8 == 0 then wb.leave_party() end
    return false
  end
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and name_of(u.guid) == low(m.ward) then ward = u end
  end
  if not ward then
    m.asked = nil
    local at = where(obs)
    if not at then return false end
    if flat(obs, at) <= 5 then                            -- near enough, though in the crowd we do not see them: here we stay
      if obs.moving then wb.stop() end
      return true
    end
    if not obs.moving or obs.tick % 8 == 0 then wb.move_to(at.x, at.y, at.z) end
    return true
  end
  if not ward.in_party then
    if not m.asked then m.asked = true wb.invite(m.ward) wb.log("party: asked " .. m.ward .. " into the group") end
  elseif combat.support(obs) then return true end
  if ward.distance > 5 then                               -- yards: near enough to stand together
    if obs.tick % 4 == 0 then wb.move_to(ward.x, ward.y, ward.z) end
    return true
  end
  if obs.moving then wb.stop() end
  return true
end

-- A policy has no voice in the game: what a host cries out is a line of the log, and dev/party_voice.py yells it.
local function cry(text) wb.log("party: cries: " .. text) end

-- Who fights, by name, in as many cries as it takes: a short round in one, a large one class by class, as many names to a cry
-- as in a short round, so that something is heard while the last ones get up, eat and walk in.
local FEW = 8                                             -- as many as fight a short round
local BETWEEN = 6                                         -- seconds: nine classes in the 69 s from the call of all to the bell (27 Dec 2026)
local CLASS = { "Warriors", "Paladins", "Hunters", "Rogues", "Priests", "Death knights", "Shamans", "Mages", "Warlocks", [11] = "Druids" }
local function roll(r)
  local class, by, all = {}, {}, {}
  for _, g in ipairs(guests()) do class[g.name] = g.class end
  for i, name in ipairs(r.names) do
    local c = class[low(name)]
    all[i] = title(low(name))
    if c then by[c] = by[c] or {} by[c][#by[c] + 1] = all[i] end
  end
  if #all <= FEW then return { "Into the pit: " .. table.concat(all, ", ") .. "!" } end
  local list = {}
  local said = FEW
  for c = 1, 11 do
    if by[c] then
      local text = CLASS[c] .. ": " .. table.concat(by[c], ", ") .. "!"
      if said + #by[c] <= FEW then list[#list], said = list[#list] .. " " .. text, said + #by[c]
      else list[#list + 1], said = text, #by[c] end
    end
  end
  return list
end

-- A round, told by the hosts: who walks into the pit, the count to the bell, and from as many as fight a short round on, who
-- is down and how many are left. A count that comes too late is left out.
local COUNT = { { 10, "Ten seconds!" }, { 3, "Three!" }, { 2, "Two!" }, { 1, "One!" }, { 0, "Fight!" } }
local function tell(obs, m, n)
  local r = pit.round()
  if not r or string.find(r.id, n.stage, 1, true) ~= 1 then return false end
  if type(m.tale) ~= "table" or m.tale.id ~= r.id then 
    m.tale = { id = r.id, count = math.huge, left = #r.names, names = {} }
    for i, name in ipairs(r.names) do m.tale.names[i] = low(name) end
  end
  local s, to = m.tale, math.ceil(r.bell - obs.time)
  if to > COUNTDOWN and (not s.told or obs.time - s.told >= BETWEEN) then
    local list = roll(r)
    s.nth = (s.nth or 0) + 1
    if list[s.nth] then s.told = obs.time cry(list[s.nth]) return true end
  end
  for i = #COUNT, 1, -1 do
    local c = COUNT[i]
    if to <= c[1] and s.count > c[1] then
      s.count = c[1]
      if to > c[1] - 1 then cry(c[2]) return true end
      break
    end
  end
  if to > 0 or obs.tick % 4 ~= 0 then return false end
  local left, now_in, down = pit.standing(r), {}, {}
  if #left >= s.left then return false end
  for _, name in ipairs(left) do now_in[name] = true end
  for _, name in ipairs(s.names) do if not now_in[name] then down[#down + 1] = title(name) end end
  s.left, s.names = #left, left
  if #left > FEW or #left < 2 or #down == 0 then return false end
  cry(table.concat(down, " and ") .. (#down == 1 and " is" or " are") .. " down! " ..
      (#left == 2 and title(left[1]) .. " against " .. title(left[2]) .. "!" or #left .. " left!"))
  return true
end

local function host(obs, m, n)
  local s
  for _, p in ipairs(PROGRAMME) do if p.stage == n.stage then s = p end end
  if s and m.called ~= n.since then
    m.called = n.since
    if n.stage == "crown" then
      if n.winner then cry(string.format(s.line, title(n.winner), title(n.winner))) end
    else cry(s.line) end
    return true
  end
  if n.stage == "won" and m.called ~= n.since then
    m.called = n.since
    cry(title(n.winner) .. " wins! And wins " .. (prizes.names(n.prize) or "the prize") .. "!")
    return true
  end
  -- What it is for, right after the call; and the prize itself, once the winner holds it.
  local r = pit.round()
  local said = s and prizes.said(s.stage)
  if said and m.priced ~= n.since and not (r and r.bell - obs.time <= COUNTDOWN) then m.priced = n.since cry(said) return true end
  if (n.stage == "won" or n.stage == "crown") and n.winner and n.prize and m.priced ~= n.since then
    local g = guest(n.winner)
    if g and g.wears == n.since then
      m.priced = n.since
      cry("Look into the pit! " .. title(n.winner) .. " wears " .. (prizes.names(n.prize) or "it all") .. (n.stage == "crown" and ", and the engine is running!" or "!"))
      return true
    end
  end
  -- The guest of honour is told what to do, and once more after a third of the wait.
  local d, ward = n.stage == "crown" and n.driver and guest(driver(n)), honoured()
  if d and ward then
    if m.bid and m.bidder ~= d.name and d.ride == "wait" then m.waits, m.bid = nil, nil end
    if d.ride == "wait" then
      m.bidder = d.name
      m.waits = m.waits or obs.time
      if not m.bid then m.bid = 1 cry(title(ward) .. "! " .. title(d.name) .. " takes you out! Take the invitation, then click the motorcycle!") return true end
      if m.bid == 1 and obs.time - m.waits >= WAIT / 3 then
        m.bid = 2
        cry(title(ward) .. "! No invitation? Then leave your group, or invite " .. title(d.name) .. ", and click the motorcycle!")
        return true
      end
    elseif d.ride == "going" and m.bid and m.bid < 3 then
      m.bid = 3
      cry("Make way! They ride out of the arena!")
      return true
    end
  end
  return tell(obs, m, n)
end

-- A host sets up its launcher for the round of all and for the crowning, and goes back to its place.
local function plant(obs, m, n)
  if m.as ~= "host" or not n or n.dry or m.called ~= n.since or n.stage ~= "all" and n.stage ~= "crown" then return false end
  if n.stage == "all" and m.priced ~= n.since then return false end        -- first what they fight for
  if m.launched and obs.time - m.launched < LAUNCHER_LASTS then return resting(obs, m) end        -- it takes two seconds: no step yet
  local k, item = held({ LAUNCHER })
  if k == 0 then return false end
  local mine, i = 1, 0
  for _, g in ipairs(guests()) do if g.as == "host" then i = i + 1 if g.name == my_name then mine = i end end end
  local at = LAUNCHERS[(mine - 1) % #LAUNCHERS + 1]
  if flat(obs, at) > 2 then
    if not m.planting or not obs.moving then m.planting = true wb.move_to(at.x, at.y, at.z) end
    return true
  end
  if obs.moving or obs.casting_spell then return true end
  m.planting, m.launched = nil, obs.time
  use(m, item, "launcher")
  return true
end

function M.step(obs)
  local m = own()
  my_name = my_name or low(wb.player_name(obs.guid))
  if my_name == "" then my_name = nil return end
  lead(obs, m)
  local n = note()
  local at = place(obs, m)
  local there = flat(obs, at) <= 3
  -- What we can hold is looked at anew now and then: a skill may be taught during the evening.
  if not prize or obs.tick % 40 == 0 then prize = prizes.mine(obs, function(item) return held({ item }) > 0 end) end
  local up = n and n.winner and low(n.winner) == my_name and (n.stage == "won" or n.stage == "crown")
  local drives = not up and n and n.stage == "crown" and n.reserve == my_name
  local sh = (up or drives) and type(m.show) == "table" and m.show.since == n.since and m.show or {}
  local sees, seat
  if obs.tick % 4 == 0 then sees, seat = look(obs, n) end
  if obs.tick % 4 == 0 then wb.post("guests", { class = obs.class, as = m.as, there = there, side = ALLIANCE[obs.race] and "alliance" or "horde", prize = prize,
                                                 seated = seated(obs) or nil, wears = sh.on and sh.since or nil, shown = sh.done and sh.since or nil,
                                                 ward = m.as == "steward" and m.ward and low(m.ward) or nil, board = wb.board_player and true or nil, sees = sees, seat = seat,
                                                 ride = sh.phase or sh.away and "lapped" or up and sh.corner and "laps" or nil }) end
  if not n then m.feast, m.finale, m.left, m.salute, m.called, m.waits, m.bid = nil, nil, nil, nil, nil, nil, nil end
  local among = {}
  for _, g in ipairs(guests()) do among[g.name] = true end

  if m.parked and n and n.stage ~= "crown" then
    m.parked = nil
    if wb.mounted and wb.mounted() then wb.dismount() return end
  end
  if memory.pit and not memory.pit.state and undress(obs) then return end
  if pit.step(obs) then m.peace = nil return end
  if pit.rise(obs) then return end
  watch(obs, m, among)
  if trouble(obs, among) then return end
  if up then
    show(obs, m, n)
    if n.stage == "crown" then ask(obs, m, n) end
    return
  end
  if n and n.stage == "crown" and n.second == my_name and wb.board_player and sidecar(obs, n) then return end
  if drives then                                          -- not the winner: from the stand, once that one has given up
    if type(m.show) ~= "table" or m.show.since ~= n.since then m.show = { since = n.since } end
    local w = guest(n.winner)
    if m.show.phase == nil and w and w.ride == "yield" and not has_machine(obs) then m.show.phase = "none" end
    if m.show.phase ~= "none" and (m.show.phase or w and w.ride == "yield") then escort(obs, n, m.show) return end
  elseif type(m.show) == "table" then
    if m.show.slow then wb.walk(false) end
    -- Out on the road they stay on it, whoever sits beside them: until the next evening.
    if m.show.phase == "out" then m.parked = true end
    if not m.parked and (m.show.corner or m.show.phase) and wb.mounted and wb.mounted() then wb.dismount() return end
    m.show = nil
  end
  if m.parked then return end
  if m.as == "steward" and steward(obs, m, n) then return end
  -- A better piece handed over since is put on before anything else; but the crown stays on until the next call to a round (27 Dec 2026:
  -- the helmet went back on over it).
  if n and n.stage ~= "crown" then m.crowned = nil end
  if not m.crowned and combat.gear_up(obs) then return end
  if plant(obs, m, n) then m.sent = nil return end
  if not there then
    if not m.sent or not obs.moving then m.sent = true wb.move_to(at.x, at.y, at.z) end
    return
  end
  m.sent = nil
  if obs.moving or obs.casting_spell then return end
  if wb.mounted and wb.mounted() then wb.dismount() return end
  if not m.faced then m.faced = true wb.face(math.atan2(PIT.y - obs.y, PIT.x - obs.x)) return end
  if n then
    if m.as == "host" and host(obs, m, n) then return end
    if n.dry then emotes.tick(obs) return end
    if n.stage == "feast" and feast(obs, m, n) then return end
    if n.stage == "all" and salute(obs, m) then return end
    if n.stage == "crown" and crowning(obs, m, n) then return end
  end
  emotes.tick(obs)
end

function decide(obs)
  now = obs
  M.step(obs)
end

function on_message() end

-- The winner asks the runner-up. And in a crowd a steward may not see the one it looks after (obs.units shows the nearest players only):
-- then that one asks the steward.
function on_invite(from)
  local n, m = note(), own()
  if m.as == "steward" and m.ward and low(from) == low(m.ward) then wb.accept_invite() return end
  if n and n.stage == "crown" and n.second == my_name and low(from) == low(n.winner) then wb.accept_invite() end
  if n and n.stage == "crown" and driver(n) == my_name and low(from) == honoured() then wb.accept_invite() end        -- the guest's own group will do
end

function on_input(text)
  local m = own()
  local as, ward = string.match(text, "^as (%a+)%s*(%S*)$")
  if as == "host" or as == "steward" or as == "fighter" then m.as, m.ward = as, ward ~= "" and ward or nil
  elseif text == "stop" then
    m.lead = nil
    referee.stop()
    wb.post("party", nil)
    wb.log("party: stopped")
  elseif now and string.match(text, "^begin") then
    local from, dry = string.match(text, "^begin (%a+) ?(%a*)$")
    m.dry = dry == "dry" or nil
    for i, s in ipairs(PROGRAMME) do
      if not from or s.stage == from then
        -- Whoever won before this word is not cried out again, unless the evening goes straight on from that round.
        local on = type(m.lead) == "table" and m.lead.won and m.lead.at == i - 1
        if not on then m.winner, m.prize, m.second, m.reserve = nil, nil, nil, nil end
        enter(now, m, i)
        return
      end
    end
  end
end

return M
