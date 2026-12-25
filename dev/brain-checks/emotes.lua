-- Emotes (emotes.lua): never in a fight, dead, stealthed, mid-cast or over a
-- drink that is needed; one a minute a character; of a crowd only some react;
-- never the same twice in a row; nothing asked of the client on a quiet tick.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local done, calls, heard = {}, 0, nil
local AURAS = { [1784] = "Stealth", [430] = "Drink" }
local KNOWN = { joke = false }                 -- a token this client does not have
wb = setmetatable({
  name = "Me",
  emote = function(name, at) if KNOWN[name] == false then return false, "no such emote" end done[#done + 1] = { name = name, at = at } return true end,
  spell = function(id) calls = calls + 1 return AURAS[id] and { name = AURAS[id] } or nil end,
  creature = function(e) calls = calls + 1 return e == 77 and { rank = 3 } or { rank = 0 } end,
  player_name = function(g) calls = calls + 1 return "Friend" .. g end, is_ours = function() calls = calls + 1 return true end,
  channeling = function() return nil end,
}, { __index = function(_, k) return nil end })
local emotes = include("emotes")

local function friend(guid, level, d) return { guid = guid, is_player = true, hostile = false, dead = false, level = level, distance = d or 10, class = 5, in_party = true } end
local function obs(guid, tick, units, more)
  local o = { guid = guid, tick = tick, level = 20, health = 1000, max_health = 1000, power = 1000, max_power = 1000, power_type = 0, x = 0, y = 0,
              in_combat = false, dead = false, ghost = false, moving = false, units = units or {}, party = {}, auras = {}, presses = {} }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
-- One character watches a friend gain a level at `at`, for `ticks` more; `how(tick)` adds to each observation.
local function watch(guid, how, ticks, start)
  memory, done = {}, {}
  local from = start or 1000
  for tick = from, from + (ticks or 200) do
    emotes.tick(obs(guid, tick, { friend("f1", tick < from + 20 and 30 or 31) }, how and how(tick) or nil))
  end
  return #done, done[1]
end
-- A guid that joins in when alone with the friend.
local keen
for i = 1, 200 do
  local g = string.format("%016x", i)
  if emotes.temper(g) >= 2 and watch(g) == 1 then keen = g break end
end
expect(keen ~= nil, "a friend gains a level: a character reacts", "none of 200 did")
local n, first = watch(keen)
expect(n == 1 and first.at == "f1" and (first.name == "cheer" or first.name == "congratulate" or first.name == "applaud" or first.name == "hug" or first.name == "dance" or first.name == "roar"),
       "once, at the friend, a cheer of some kind", first and first.name)
expect(watch(keen, function() return { in_combat = true } end) == 0, "never in a fight", #done)
expect(watch(keen, function() return { dead = true } end) == 0, "never dead", #done)
expect(watch(keen, function() return { auras = { { spell = 1784 } } } end) == 0, "never stealthed", #done)
expect(watch(keen, function() return { casting_spell = 116 } end) == 0, "never mid-cast", #done)
expect(watch(keen, function() return { auras = { { spell = 430 } }, power = 300 } end) == 0, "never over a drink that is needed", #done)
expect(watch(keen, function() return { auras = { { spell = 430 } } } end) == 1, "a drink at full mana does not stop it", #done)
-- A fight that begins before its moment: dropped, not kept for after.
expect(watch(keen, function(t) return { in_combat = t >= 1024 and t < 1100 } end, 400) == 0, "seen, then a fight begins before its moment: dropped, not done after it", #done)

-- One a minute: the friend gains a level every ten seconds for two minutes.
memory, done = {}, {}
for tick = 1000, 1480 do
  emotes.tick(obs(keen, tick, { friend("f1", 30 + math.floor((tick - 1000) / 40)) }))
end
expect(#done <= 2, "a level every ten seconds for two minutes: two emotes at most", #done)
-- Never the same twice in a row, over an hour of levels.
memory, done = {}, {}
for tick = 1000, 15400 do
  emotes.tick(obs(keen, tick, { friend("f1", 30 + math.floor((tick - 1000) / 40)) }))
end
local same = 0
for i = 2, #done do if done[i].name == done[i - 1].name then same = same + 1 end end
expect(#done >= 5 and #done <= 61 and same == 0, "an hour of them: at most one a minute, never the same twice running", #done .. " done, " .. same .. " repeats")

-- A crowd: forty see the same level gained; only some react.
local reacted = 0
for i = 1, 40 do
  memory, done = {}, {}
  local g = string.format("%016x", 5000 + i)
  for tick = 1000, 1200 do
    local units = { friend("f1", tick < 1020 and 30 or 31) }
    for k = 1, 39 do units[#units + 1] = friend("c" .. k, 30, 15) end
    emotes.tick(obs(g, tick, units))
  end
  reacted = reacted + #done
end
expect(reacted >= 1 and reacted <= 8, "forty see a level gained: one to eight react, not a chorus", reacted)

-- Our own level.
memory, done = {}, {}
for tick = 1000, 1100 do emotes.tick(obs(keen, tick, {}, { level = tick < 1010 and 20 or 21 })) end
expect(#done == 1 and done[1].at == nil, "our own level: one emote, at nobody", #done)
-- Raised where we fell, by the one who offered: thanked.
memory, done = {}, {}
wb.resurrect_offer = function() return "priest1", "Priest" end
for tick = 1000, 1200 do
  emotes.tick(obs(keen, tick, { friend("priest1", 30, 5) }, { dead = tick >= 1010 and tick < 1060 }))
end
wb.resurrect_offer = nil
expect(#done == 1 and done[1].at == "priest1" and (done[1].name == "thank" or done[1].name == "bow" or done[1].name == "hug" or done[1].name == "kneel" or done[1].name == "kiss"),
       "raised: thanks, at who raised us", done[1] and (done[1].name .. " at " .. tostring(done[1].at)))
-- The enemy who killed us, killed by us: a salute.
memory, done = {}, {}
for tick = 1000, 1400 do
  local foe = { guid = "foe", is_player = true, hostile = true, dead = tick >= 1300, distance = 8, targeting_me = tick < 1300, level = 20 }
  emotes.tick(obs(keen, tick, { foe }, { dead = tick >= 1010 and tick < 1100, in_combat = tick < 1010 or (tick >= 1200 and tick < 1310) }))
end
expect(#done == 1 and done[1].at == "foe", "who killed us, killed by us: one emote at them", #done)
-- A boss dies: a cheer when the fight is over, never during it.
memory, done = {}, {}
local during = 0
for tick = 1000, 1300 do
  local b = { guid = "boss", entry = 77, is_player = false, hostile = true, dead = tick >= 1100, distance = 10, max_health = 20000 }
  emotes.tick(obs(keen, tick, { b }, { in_combat = tick < 1150 }))
  if tick < 1150 then during = during + #done end
end
expect(during == 0 and #done == 1, "a boss dies: one emote, after the fight", during .. "/" .. #done)

-- Idle in a town for an hour: a few, by temperament; a token the client lacks is passed over.
local function idle(g)
  memory, done = {}, {}
  local vendor = { guid = "v", is_player = false, hostile = false, vendor = true, distance = 10 }
  for tick = 1000, 15400 do emotes.tick(obs(g, tick, { vendor })) end
  return #done
end
local shy, clown
for i = 1, 400 do
  local g = string.format("%016x", 9000 + i)
  if not shy and emotes.temper(g) == 1 then shy = g end
  if not clown and emotes.temper(g) == 4 then clown = g end
end
local a, b = idle(shy), idle(clown)
local joke = false
for _, d in ipairs(done) do if d.name == "joke" then joke = true end end
expect(a <= 6 and b >= 5 and b <= 30 and b > a, "an hour idle in town: the shy a few at most, the clown more, nobody every minute", a .. " and " .. b)
expect(not joke, "a token this client lacks is not counted as done", "joke")

-- What others do (wb.heard): a fart near us gets an answer from some.
local answered = 0
for i = 1, 20 do
  memory, done = {}, {}
  local g = string.format("%016x", 7000 + i)
  for tick = 1000, 1100 do
    wb.heard = function() if tick >= 1010 and tick < 1014 and not heard then heard = true return { { kind = "say", from = "f1", name = "Friend", text = "fart" }, { kind = "emote", emote = "fart", from = "f1", name = "Friend", text = "Friend farts loudly." } } end return {} end
    emotes.tick(obs(g, tick, { friend("f1", 30) }))
  end
  heard = nil
  if #done > 0 and done[1].at == "f1" then answered = answered + 1 end
end
wb.heard = nil
expect(answered >= 3 and answered <= 20, "a fart heard: some of twenty answer it", answered)
-- A wave aimed at us by name is waved back at; one aimed at another is not.
local function waved(at_name)
  memory, done = {}, {}
  local said = false
  for tick = 1000, 1100 do
    wb.heard = function() if tick >= 1010 and not said then said = true return { { kind = "emote", emote = "wave", from = "f1", name = "Friend", at_name = at_name, text = "Friend waves." } } end return {} end
    emotes.tick(obs(keen, tick, { friend("f1", 30) }))
  end
  wb.heard = nil
  return #done, done[1]
end
local n1, d1 = waved("me")
expect(n1 == 1 and d1.at == "f1", "a wave at us, by our name in any case: answered, at the waver", n1)
expect(waved("Other") == 0 and waved(nil) == 0, "a wave at another, or at nobody: not ours to answer", #done)

-- A quiet tick asks the client nothing; a client without wb.emote is left alone.
memory, done, calls = {}, {}, 0
for tick = 1000, 1400 do emotes.tick(obs(keen, tick, { { guid = "wolf", is_player = false, hostile = true, dead = false, distance = 30 } })) end
expect(calls == 0 and #done == 0, "four hundred quiet ticks: nothing asked of the client, nothing done", calls)
local emote = wb.emote
wb.emote = nil
memory = {}
expect(emotes.tick(obs(keen, 1000, {})) == false and memory.emotes == nil, "no wb.emote in this client: nothing at all", tostring(memory.emotes))
wb.emote = emote
if bad > 0 then error(bad .. " wrong") end
