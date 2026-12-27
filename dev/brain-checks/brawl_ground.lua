-- The brawl on a named ground (world/brawl_ground.lua): who is called and who is not, the walk, whom one fights there, down
-- and back as a ghost, a reload half way, and the end: never as a ghost, never in a fight. Real days.lua; the walk, the
-- class and the server are stand-ins, so whether the way is walked and the fights are good it does not prove.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local fought, moved, released, reclaimed, shows, lines, how
local function clear() fought, moved, released, reclaimed, shows, lines, how = nil, nil, 0, 0, {}, {}, "going" end
local company_on, bewares, left_party = false, 0, 0
wb = setmetatable({
  log = function(t) lines[#lines + 1] = t end, release = function() released = released + 1 end, reclaim = function() reclaimed = reclaimed + 1 end,
  post = function() end, posters = function() return {} end, posted = function() return {} end, stand = function() end,
  show = function(k) shows[#shows + 1] = k or "none" end, move_to = function() end, stop_attack = function() end, stop = function() end,
  leave_party = function() left_party = left_party + 1 end, is_ours = function(n) return n ~= "Owner" end,
}, { __index = function() return nil end })
local inc
local function load_all()
  inc = { class = { avoided = function() return false end, fight = function(_, u) fought = u.guid return true end },
          combat = { upkeep = function() return false end, support = function() return false end },
          pvp = { OVER = 4, low = function(o) return o.health < 50 and "low" or nil end },
          company = { on = function() return company_on end },
          travel = { to = function(_, p) moved = p return how end, beware = function(o, foes) bewares = bewares + (foes == nil and 1 or 100) end } }
end
load_all()
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local function fresh() memory = {} clear() return include("brawl_ground") end
local tick
local function obs(t) tick = (tick or 0) + 20
  local o = { guid = "0000000000000abc", tick = tick, time = 1000, map = 0, x = 900, y = 0, z = 0, level = 30, health = 100, max_health = 100, units = {}, party = {} }
  for k, v in pairs(t or {}) do o[k] = v end
  return o
end
local CALL = "brawl 0 0 0 0 50 2000 1 29-34,41-48"
local M = fresh()
expect(M.step(obs()) == false, "nobody called: nothing")
expect(M.input("fish on") == false, "another's word is left alone")
expect(not pcall(M.input, "brawl 0 0 0"), "half a call is refused")

local function why(t, busy, call)
  M = fresh() M.input(call or CALL)
  local took = M.step(obs(t), busy)
  return not took and memory.brawl_ground.why or took and "came"
end
expect(why() == "came", "called and free: off", why())
for _, c in ipairs({ { { map = 1 }, "on another map" }, { { level = 25 }, "not of the levels called" }, { { level = 38 }, "not of the levels called" }, { { ghost = true }, "dead" },
  { { in_combat = true }, "in a fight" }, { { party = { { name = "A" }, { name = "B" }, { name = "C" } } }, "in a group" }, { { party = { { name = "Owner" } } }, "in a group" }, { { battlefields = { { status = "queued" } } }, "in a battleground's queue" } }) do
  expect(why(c[1]) == c[2], "not called: " .. c[2], why(c[1]))
end
local two = { party = { { name = "A" }, { name = "B" } } }
expect(why(two) == "came" and left_party > 0, "a chance group of three is left for it", why(two))
company_on = true expect(why(two) == "in a group", "a company is not", why(two)) company_on = false
expect(why(nil, function() return "on a trip" end) == "on a trip", "not called: what resident.lua says", "")
expect(why(nil, nil, "brawl 0 0 0 0 50 2000 0 29-34") == "not our turn", "a share of none calls nobody")
expect(M.input("brawl share 1") and M.step(obs()) == true, "the share raised: now it comes")

-- The line: half of them at a half; the keen all before the others; a bold heir before a shy one.
local days, here, keen_last, other_first = include("days"), 0, 0, 1
for i = 1, 2000 do
  memory = {}
  local o = { guid = string.format("%016x", i * 7919) }
  local p, name = M.place(o, { till = 2000 }), days.temperament(o.guid).name
  if p < 0.5 then here = here + 1 end
  if name == "soldier" or name == "duelist" then keen_last = math.max(keen_last, p) else other_first = math.min(other_first, p) end
end
expect(here > 900 and here < 1100, "a share of a half calls about half", here)
expect(keen_last <= other_first, "soldiers and duelists before the others", keen_last .. " " .. other_first)
memory = { genes = { courage = 2.8 } } local bold = M.place(obs(), { till = 2000 })
memory = { genes = { courage = 0.7 } } local shy = M.place(obs(), { till = 2000 })
expect(bold < shy, "a bold heir before a shy one", bold .. " " .. shy)

-- On the way, there, and whom it fights.
local hits = {}
wb.blows = function() return hits end
local function hit(by) hits = by and { { by = by, to = "0000000000000abc", kind = "melee", landed = true, amount = 5, age = 0 } } or {} end
local function foe(g, t) local u = { guid = g, is_player = true, hostile = true, health = 90, level = 31, x = 10, y = 0, distance = 10 } for k, v in pairs(t or {}) do u[k] = v end return u end
M = fresh() M.input(CALL) M.step(obs())
expect(moved and math.sqrt(moved.x ^ 2 + moved.y ^ 2) <= 25, "it walks to its own spot on the ground")
M.step(obs({ units = { foe("a") } }))
expect(not fought, "on the way it begins nothing")
M.step(obs({ in_combat = true, units = { foe("a", { targeting_me = true, x = 890, level = 60 }) } }))
expect(not fought, "on the way one that only has it selected is no attacker")
hit("a") M.step(obs({ in_combat = true, units = { foe("a", { targeting_me = true, target = "0000000000000abc", x = 890, level = 60 }) } })) hit()
expect(fought == "a", "on the way it answers whoever strikes it")
fought = nil
local at = { x = 5, y = 0 }
local function there(t) t.x, t.y = 5, 0 return M.step(obs(t)) end
there({}) expect(memory.brawl_ground.arrived, "it is there")
there({ units = { foe("far", { x = 60 }), foe("old", { level = 34 }), foe("low", { level = 26 }), foe("dead", { dead = true }) } })
expect(not fought, "not outside the ground, not four levels off either way, not the dead", fought)
there({ units = { foe("b", { distance = 20 }), foe("a") } })
expect(fought == "a" and shows[1] == "brawl", "the nearest is fought, and the camera is told", fought)
fought = nil there({ health = 30, units = { foe("a") } }) expect(not fought, "low: none begun")
hit("a") there({ in_combat = true, health = 30, units = { foe("a", { targeting_me = true, target = "0000000000000abc" }) } }) hit() expect(fought == "a", "low and struck: answered")
memory.brawl_ground.struck = nil           -- its blow is long past
there({ in_combat = true, units = { foe("a", { distance = 1 }), foe("bear", { is_player = false, targeting_me = true }) } }) expect(fought == "bear", "a beast on us is answered")
fought = nil there({ in_combat = true, units = { foe("small", { level = 24, distance = 3, targeting_me = true, target = "0000000000000abc" }), foe("a", { distance = 20 }) } })
expect(fought == "a", "one far below that only has us selected is left alone", fought)
fought = nil hit("small") there({ in_combat = true, units = { foe("small", { level = 24, targeting_me = true, target = "0000000000000abc" }) } }) hit()
expect(fought == "small", "and answered once it has struck", fought)
for _ = 1, 12 do there({ units = { foe("a"), foe("b", { distance = 20 }) } }) end
expect(fought == "b", "one it cannot hurt is left for another", fought)

-- Down, a reload meanwhile, back to the body, up, on.
local m = memory.brawl_ground
for _ = 1, 3 do there({ dead = true }) end
expect(released > 0 and m.deaths == 1, "down: released, counted once", m.deaths)
load_all() M = include("brawl_ground") moved = nil
M.step(obs({ ghost = true, corpse = { same_map = true, distance = 300, x = 5, y = 0, z = 0, wait = 0 } }))
expect(moved and moved.x == 5, "a ghost runs to its body, over a reload")
M.step(obs({ ghost = true, corpse = { same_map = true, distance = 10, x = 5, y = 0, z = 0, wait = 9 } })) expect(reclaimed == 0, "not before the server allows")
M.step(obs({ ghost = true, corpse = { same_map = true, distance = 10, x = 5, y = 0, z = 0, wait = 0 } })) expect(reclaimed == 1, "up by the body")
fought = nil there({ units = { foe("a") } }) expect(fought == "a", "and on with it")

-- The end.
expect(M.step(obs({ time = 2001, ghost = true, corpse = { same_map = true, distance = 300, x = 5, y = 0, z = 0 } })) == true, "over, a ghost: not given back yet")
fought = nil hit("a")
expect(there({ time = 2002, in_combat = true, units = { foe("a", { targeting_me = true, target = "0000000000000abc" }) } }) == true and fought == "a", "over, in a fight: fought out")
fought = nil
expect(there({ time = 2003, units = { foe("a") } }) == false and not fought and memory.brawl_ground == nil, "over: home, none begun")
expect(shows[#shows] == "none" and string.find(lines[#lines], "home, it is over, 1 deaths", 1, true), "the camera is let go and one line says it", lines[#lines])
-- Ghosts at the end: with a way they come back first, without one they are life.lua's; called off the same.
local function ghost(t) local c = { same_map = true, distance = 300, x = 5, y = 0, z = 0, wait = 0 } for k, v in pairs(t or {}) do c[k] = v end return { ghost = true, corpse = c } end
M = fresh() M.input(CALL) M.step(obs()) M.input("brawl off")
expect(M.step(obs(ghost())) == true and moved.x == 5, "called off, a ghost: to its body first")
how = "stuck" expect(M.step(obs(ghost())) == false and memory.brawl_ground == nil, "called off, no way to its body: given to life.lua")
M = fresh() M.input(CALL) M.step(obs()) how = "stuck"
expect(M.step(obs(ghost())) == true, "no way to its body while it lasts: tried on")
M = fresh() M.input(CALL) M.step(obs())
local o2 = ghost({ same_map = false }) o2.time = 2001
expect(M.step(obs(o2)) == false and memory.brawl_ground == nil, "over, the body on another map: given to life.lua")
M = fresh() M.input(CALL) M.step(obs()) bewares = 0
for i = 1, 16 do local o = obs(ghost()) o.tick = 8000 + i M.step(o) end
expect(bewares == 2, "what to go round is said anew every eight ticks, by a ghost too", bewares)
M = fresh() M.input(CALL) M.step(obs()) M.input("brawl off")
expect(M.step(obs()) == false and memory.brawl_ground == nil, "called off: over at once")
M = fresh() M.input(CALL) M.step(obs()) how = "stuck"
expect(M.step(obs()) == false and memory.brawl_ground == nil, "no way there: home")
memory = { brawl_ground = "old" } expect(M.step(obs()) == false, "another shape in the memory is left alone")

-- The service: sixteen from both sides on flat ground, each with its own memory, one board, one clock. Real file, real notes.
local LONG = "brawl 0 0 0 0 50 3000 1 40-49 1300 2080"          -- begins 300 s after the call, 780 s long: 60 s a part; the brawl to 3000
local all, board, who = {}, {}, nil
local function at_side(c) return c.race == 1 and "alliance" or "horde" end
local function world()
  wb.name = who.name
  wb.post = function(_, n) board[string.lower(who.name)] = n end
  wb.posters = function() local l = {} for k in pairs(board) do l[#l + 1] = k end return l end
  wb.posted = function(_, n) return board[n] or {} end
  wb.log = function(t) lines[#lines + 1] = { who = who, text = t, t = who.now } end
  wb.emote = function(e) who.emotes[#who.emotes + 1] = { e = e, t = who.now } end
  wb.sit = function() who.sits = true end wb.stand = function() who.sits = nil end wb.face = function(a) who.face = a end wb.stop = function() end
end
local strikes, begun = 0, nil
clear() load_all()
inc.travel.to = function(o, p) local d = math.sqrt((p.x - o.x) ^ 2 + (p.y - o.y) ^ 2) local k = math.min(1, 1.75 / math.max(d, 0.01))
  who.x, who.y, who.sits = o.x + (p.x - o.x) * k, o.y + (p.y - o.y) * k, nil return "going" end
inc.class.fight = function(o) if o.time < 2080 then strikes = strikes + 1 end begun = begun or o.time return true end
for i = 1, 16 do
  all[i] = { name = "C" .. string.char(96 + i), guid = string.format("%016x", i * 104729), race = i % 2 == 1 and 1 or 2, class = i % 5 == 0 and 5 or 1,
             x = i % 2 == 1 and -300 - i * 9 or 250 + i * 9, y = 40, memory = {}, emotes = {} }
end
M = include("brawl_ground")
for _, c in ipairs(all) do who, memory = c, c.memory world() M.input(LONG) end
local spread, ts = nil, 0
for step = 1, 8800 do
  local t = 1000 + step / 4
  for i, c in ipairs(all) do
    who, memory, c.now = c, c.memory, t
    world()
    local units = {}
    for _, o in ipairs(all) do if o ~= c then units[#units + 1] = { guid = o.guid, is_player = true, hostile = o.race ~= c.race, health = 90, level = 45, x = o.x, y = o.y,
      distance = math.sqrt((o.x - c.x) ^ 2 + (o.y - c.y) ^ 2) } end end
    c.took = M.step({ guid = c.guid, tick = step * 1 + 7, time = t, map = 0, x = c.x, y = c.y, z = 0, level = 45, race = c.race, class = c.class, health = 100, max_health = 100,
                      units = units, party = {}, moving = false })
  end
  if t == 1299 then
    spread = 1e9
    for i, a in ipairs(all) do ts = ts + (a.sits and 1 or 0) for j = 1, i - 1 do spread = math.min(spread, math.sqrt((a.x - all[j].x) ^ 2 + (a.y - all[j].y) ^ 2)) end end
  end
end
local function said(what) local l = {} for _, x in ipairs(lines) do if type(x) == "table" and string.find(x.text, what, 1, true) then l[#l + 1] = x end end return l end
expect(ts == 16 and spread > 1, "all sit when it begins, no two on one seat", ts .. " " .. tostring(spread))
expect(#said("service: the priest of the") == 2, "one priest a side", #said("service: the priest of the"))
for _, x in ipairs(said("service: the priest of the")) do expect(x.who.class == 5, "and it is a priest", x.who.class) end
local s = said("service: sermon") expect(#s == 6 and at_side(s[1].who) == "alliance" and at_side(s[2].who) == "horde", "six parts of a sermon, in turns", #s)
local up_, con = said("steps up to confess"), said("service: confesses")
expect(#up_ == 4 and #con == 4, "four confess, one at a time", #up_ .. " " .. #con)
local once_, two = {}, 0 for i, x in ipairs(con) do if once_[x.who] then two = two + 1 end once_[x.who] = true if x.t - up_[i].t < 20 then two = two + 1 end end
expect(two == 0, "nobody twice, and there is time to write the words")
local wrote = 0 for _, n in pairs(board) do if type(n.says) == "table" and type(n.says.what) == "string" and n.says.at >= 1300 and n.says.at < 2081 then wrote = wrote + 1 end end
expect(wrote == 6, "the board says it too: two priests and four who confessed", wrote)
expect(#said("service: amen") == 2, "both priests say amen")
expect(strikes == 0, "not one blow before the last amen", strikes)
expect(begun and begun >= 2080 and begun < 2083, "the brawl begins with it", begun)
local prayed = 0 for _, c in ipairs(all) do for _, e in ipairs(c.emotes) do if e.e == "pray" or e.e == "kneel" then prayed = prayed + 1 break end end end
expect(prayed == 16, "all of them prayed", prayed)
local left = 0 for _, c in ipairs(all) do if c.took or c.memory.brawl_ground then left = left + 1 end end
expect(left == 0, "all home at its end", left)
-- The truce itself: for those who do not attend, and against a stranger.
memory, who = {}, all[1] world() M.input("brawl 0 0 0 0 50 3000 0 40-49 1300 2080")
local function o(t) local r = { time = 1500, map = 0, x = 10, y = 0 } for k, v in pairs(t or {}) do r[k] = v end return r end
expect(M.truce(o()) and not M.truce(o({ time = 2081 })) and not M.truce(o({ x = 151 })), "who does not attend begins nothing on that ground, until the amen")
memory = {} expect(M.truce(o()) == false, "nobody told: no truce")

-- In the truce a stranger who only looks at us is let be, one who strikes us is answered.
memory = {} who = all[1] world() clear() M.input(LONG) M.step(obs({ level = 45 }))
inc.class.fight = function(_, u) fought = u.guid return true end
local function looks(by) hit(by) fought = nil
  M.step(obs({ time = 1500, x = 5, level = 45, in_combat = true, units = { foe("s", { level = 45, targeting_me = true, target = "0000000000000abc" }) } })) hit() return fought end
expect(looks() == nil, "in the truce a stranger's look is no attack", fought)
expect(looks("s") == "s", "and its blow is", fought)

-- Unix seconds would never come: refused, and nobody is called.
memory = {}
expect(not pcall(M.input, "brawl 0 0 0 0 50 1798395600 1 40-49 1798395000 1798395390") and memory.brawl_ground == nil, "unix seconds are refused")

-- And pvp.lua's own answer to it: the real file, with who struck us given.
local struck, begun_at, inc2 = false, nil, nil
inc2 = { class = { avoided = function() return false end, fight = function(_, u) begun_at = u.guid return true end }, struck = { list = function() return struck and { 1 } or {} end },
         company = { on = function() return false end }, neutral_guards = {}, brawl_ground = M }
include = function(n) return inc2[n] end
local pvp = assert(loadfile(BRAINS .. "/world/pvp.lua"))()
local tk = 0
local function meets(what, hit, t)
  tk = tk + 1000
  memory, struck, begun_at = { brawl_ground = what }, hit, nil
  pvp.step({ guid = "me", tick = tk, time = t or 1500, map = 0, x = 120, y = 0, level = 45, health = 100, max_health = 100, presses = {}, in_combat = hit,
             units = { { guid = "e", is_player = true, hostile = true, health = 90, max_health = 100, level = 45, distance = 20, x = 100, y = 0, targeting_me = hit } } })
  return begun_at == "e"
end
memory = {} M.input("brawl 0 0 0 0 50 3000 0 40-49 1300 2080") local told = memory.brawl_ground
expect(not meets(told, false), "pvp.lua: told of the service, within sight of its ground: none begun")
expect(meets(told, true), "pvp.lua: struck there: it defends itself")
expect(meets(told, false, 2081), "pvp.lua: after the last amen: begun as before")
expect(meets(nil, false), "pvp.lua: never told: begun as before")
for _, odd in ipairs({ "old", 7, true, {}, { till = 9, x = 1, levels = {} }, { map = 0, x = 0, y = 0, z = 0, r = 50, till = 3000, share = 1, levels = {}, amen = "x", from = 1 } }) do
  expect(meets(odd, false), "pvp.lua: another shape in the memory does no harm")
end
if bad > 0 then error(bad .. " wrong") end
print("all checks pass")
