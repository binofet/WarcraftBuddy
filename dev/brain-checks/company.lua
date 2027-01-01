-- company.lua: holders of one group quest call each other together, meet, hunt
-- as one and part. Several characters in one small world, each with its own
-- memory and modules; they talk by wb.tell and the board, as in the game.
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local MEET, AT, BOSS = { x = -4804, y = -3711 }, { x = -4758, y = -4189.1 }, 1210
local all, order, boards, foes, t, clock
-- Been in every dungeon once, unless a scene says otherwise (`eager`, or its own `been`): only a quest calls.
local BEEN = {}
for key in pairs(assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances) do BEEN[key] = true end
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function enter(c)               -- the globals are this character's from here on
  memory, wb = c.memory, c.wb
  include = function(n)
    if c.inc[n] == nil then c.inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return c.inc[n]
  end
  return include("company")
end
local function leave(c)
  if not c.group then return end
  local g = c.group
  for i, m in ipairs(g) do if m == c then table.remove(g, i) break end end
  c.group = nil
  if #g == 1 then g[1].group = nil end
end
local function copy(v) if type(v) ~= "table" then return v end local n = {} for k, x in pairs(v) do n[k] = copy(x) end return n end
local function add(name, class, level, x, y, more)
  local c = { name = name, class = class, level = level, x = x, y = y, z = 303, health = 100, memory = {}, inc = {}, said = {}, hits = {}, holds = true, guid = "g-" .. name }
  c.wb = { name = name, log = function(l) c.said[#c.said + 1] = l end, stop = function() c.to = nil end,
    post = function(b, e) boards[b] = boards[b] or {} boards[b][string.lower(name)] = client.board(b, e) end,
    posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end return l end,
    posted = function(b, n) return boards[b] and boards[b][n] or {} end,
    tell = function(n, text) client.tell(n, text) if all[n] and not all[n].gone then all[n].mail[#all[n].mail + 1] = { string.lower(name), text } end end,
    invite = function(n) local o = all[n] if o and not o.group and not o.gone then o.asked_by = c end end,
    accept_invite = function() c.accepts = true end, decline_invite = function() c.accepts = false end,
    leave_party = function() leave(c) end,
    kept = function() local k = copy(c.file or {}) if k.been == nil and not c.eager then k.been = copy(BEEN) end return k end, keep = function(k) c.file, c.writes = client.kept(k), (c.writes or 0) + 1 end }
  c.mail = {}
  c.inc.errands = { sell = function(o, _, reach, places) return c.sell ~= nil and c.sell(o, reach, places) or false end, junk = function(_, i) return i.junk == true end }
  c.inc.quest = { keep = function() return {} end }
  for k, v in pairs(more or {}) do c[k] = v end
  all[string.lower(name)] = c
  order[#order + 1] = c
  return c
end
local function world() all, order, boards, foes, t, clock = {}, {}, {}, {}, 1000, 5000 end
local function foe(entry, x, y, health, level) foes[#foes + 1] = { guid = "f" .. #foes + 1, entry = entry, x = x, y = y, z = 303, health = health, max_health = health, level = level, hostile = true, unit_flags = 0 } return foes[#foes] end
local function look(c)
  local o = { tick = t - (c.t0 or 0), time = clock, map = c.map or 0, x = c.x, y = c.y, z = c.z, level = c.level, class = c.class, race = c.race or 1, guid = c.guid, health = c.health, max_health = 100, power_type = 1,
              dead = c.dead or false, ghost = false, in_combat = false, free_slots = c.free or 5, items = c.bags or {}, money = c.money or 0, auras = {}, moving = c.to ~= nil, party = {}, units = {}, quests = {} }
  if c.holds and o.tick > (c.log_at or -1) then o.quests[1] = { id = c.quest or 256, complete = c.done or false } end
  for _, m in ipairs(c.group or {}) do
    if m ~= c then
      local d = flat(m, c)
      o.party[#o.party + 1] = { guid = m.guid, name = m.name, level = m.level, health = m.health, max_health = 100, power_type = 1, online = true, in_view = d < 100, dead = m.dead or false, x = m.x, y = m.y, z = m.z, distance = d }
    end
  end
  for _, u in ipairs(foes) do
    local d = flat(u, c)
    if d < 100 then local v = {} for k, x in pairs(u) do v[k] = x end v.distance, v.dead = d, u.health <= 0 o.units[#o.units + 1] = v if u.target then o.in_combat = o.in_combat or u.target == c.guid end end
  end
  return o
end
local runs
local first_blow, order_dead                -- who struck each first; in what order they fell
local function tick()
  t, clock = t + 1, clock + 0.25
  for _, c in ipairs(order) do
    if not c.gone then
      local M = enter(c)
      for _, l in ipairs(c.mail) do M.heard(l[1], l[2]) end
      c.mail = {}
      if c.asked_by then
        c.accepts = nil
        local yes = M.invited(c.asked_by.name)
        local by = c.asked_by
        c.asked_by = nil
        if yes then by.group = by.group or { by } c.group = by.group by.group[#by.group + 1] = c end
      end
      local o = look(c)
      c.memory.life = c.memory.life or {}
      c.memory.life.stay = c.memory.life.stay or { tick = o.tick }              -- as life.lua does it
      local co = c.memory.company and c.memory.company.co
      if type(co) == "table" and co.at and o.tick > co.at + 2 then c.waited = math.max(c.waited or 0, o.tick - c.memory.life.stay.tick) end
      local n = runs and #runs or 0
      local began = M.look(o)
      if runs and #runs > n then
        c.began = began == true and o.tick - (c.memory.life.stay or o).tick < 5 and not (c.said[#c.said] or ""):find("back from", 1, true)
      end
      if not c.dead and not began then
        c.work = true
        local function engage(_, u)
          for _, f in ipairs(foes) do
            if f.guid == u.guid and f.health > 0 then
              if u.distance > 5 then c.to = { x = f.x, y = f.y }
              else
                first_blow[f.guid] = first_blow[f.guid] or c.name
                f.health, f.target = f.health - 2, f.target or c.guid
                c.hits[#c.hits + 1] = f.guid
                if f.health <= 0 then order_dead[#order_dead + 1] = f.entry
                  if f.entry == BOSS then for _, m in ipairs(c.group or { c }) do if not m.dead and flat(m, c) < 60 then m.done = true end end end
                end
              end
            end
          end
          return true
        end
        if M.fight(o, engage) then c.work = false
        elseif M.go(o, function(obs, p, within) c.goal = p if c.walled or c.wall and c.wall(p) then return "stuck" end if flat(obs, p) <= within then return "there" end c.to = p return "going" end) then c.work = false end
        if c.to then
          local d = flat(c, c.to)
          if d <= 3 then c.x, c.y, c.to = c.to.x, c.to.y, nil else c.x, c.y = c.x + (c.to.x - c.x) / d * 3, c.y + (c.to.y - c.y) / d * 3 end
        end
      end
    end
  end
end
-- Logged out, and in again in a fresh process: no memory, ticks from 1, the quest log two seconds late.
local function log_out(c) c.gone, c.to = true, nil end
local function log_in(c)
  c.gone, c.memory, c.mail, c.t0, c.log_at = nil, {}, {}, t, 8
  local chance = c.inc["dungeon/chance"]
  local water, travel = c.inc.water, c.inc.travel
  c.inc = { ["dungeon/chance"] = chance, water = water, travel = travel, errands = c.inc.errands, quest = c.inc.quest }
end
local function run(ticks, stop) first_blow, order_dead = {}, {} for i = 1, ticks do tick() if stop and stop() then return i end end return ticks end
local function say(c) return table.concat(c.said, " | ") end
local function off() for _, c in ipairs(order) do enter(c) if not c.gone and include("company").on() then return false end end return true end
local function hunting() for _, c in ipairs(order) do if c.memory.company and c.memory.company.co and c.memory.company.co.phase == "hunt" then return true end end end
local function camp() foe(11, -4790, -3950, 40, 19) foe(12, -4765, -4180, 40, 20) foe(BOSS, AT.x, AT.y, 120, 22) end

-- Four of them, one a warrior and one a priest, apart by up to 1,000 yd.
world() camp()
local ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 5, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000)
local far = add("Eve", 4, 20, -9000, -900)                       -- one in another land
local old = add("Fay", 4, 30, -5000, -3000)                      -- and one too high for it
run(9000, function() return ann.done and off() end)
expect(ann.done and bob.done and cid.done and dot.done, "four holders: called, met, hunted, and all four have it", say(ann))
expect(not far.group and #far.said == 0 and #old.said == 0, "one far away and one of level 30 are left alone", say(far) .. say(old))
expect(string.find(say(bob), "bob leads", 1, true), "the warrior leads", say(bob))
expect(order_dead[#order_dead] == BOSS and #order_dead == 3, "the common ones fell first, the target last", table.concat(order_dead, " "))
local led = true
for _, who in pairs(first_blow) do if who ~= "Bob" then led = false end end
expect(led, "each first blow was the lead's")
expect(#ann.hits > 0 and #dot.hits > 0, "and the others struck too")
expect(off() and not ann.group and not bob.group and not dot.group, "over, and the group is left")
expect(next(boards.company256) == nil or (not boards.company256.ann and not boards.company256.bob), "no post of theirs is left hanging")

-- Too few, or none of them able to heal or stand: nobody is called, nobody moves.
world()
ann, bob = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300)
run(3000)
expect(ann.work and bob.work and ann.x == -5300 and not hunting() and off(), "two only: each at its own work", say(ann))
world()
ann, dot, cid = add("Ann", 4, 20, -5300, -3000), add("Dot", 8, 21, -4700, -3000), add("Cid", 9, 21, -4700, -3000)
run(3000)
expect(ann.work and off() and ann.x == -5300, "three without healer or tank: a fourth is waited for, at work", say(ann))
add("Gil", 3, 20, -4800, -3200)
run(4000, hunting)
expect(hunting(), "and with the fourth they go", say(ann))

-- One who cannot get there is not waited for; three with a warrior are enough.
world() camp()
ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 8, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000, { walled = true })
run(9000, function() return ann.done and off() end)
expect(ann.done and bob.done and cid.done and not dot.done, "one with no way there: the three go without it", say(ann) .. " / " .. say(dot))
expect(dot.work and off(), "and it is back at its own work", say(dot))

-- Nobody comes but one: given up in time, and not asked again for half an hour.
world()
ann, bob, cid = add("Ann", 1, 20, -4810, -3700), add("Bob", 1, 19, -4900, -3300, { walled = true }), add("Cid", 5, 20, -5000, -3000, { walled = true })
local n = run(4000, function() return #ann.said > 2 and off() end)
expect(off() and n < 3000 and not hunting(), "too few came: over within the time", n .. " " .. say(ann))
local lines = #ann.said
run(3000)
expect(#ann.said == lines and ann.work, "and quiet for a while after", say(ann))

-- Two fall: it ends, for all. And a caller who vanishes frees the others.
world() camp()
ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 5, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000)
run(6000, hunting)
bob.dead = true run(40)
expect(not off() and string.find(say(ann) .. say(cid) .. say(dot), "leads now", 1, true), "the lead falls: another leads", say(ann))
dot.dead = true run(60)
expect(off() and not ann.group, "a second falls: over for all", say(ann))
world() camp()
ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 5, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000)
run(6000, hunting)
for _, c in ipairs(order) do if c.memory.company.co.caller == string.lower(c.name) then c.gone = true end end
run(600)
expect(not off(), "the caller gone without a word: waited for, two and a half minutes")
run(300)
expect(off(), "and after three the others part")

-- A restart of half a minute, in the hunt: the caller, then another. All go on, and all four have it.
for _, who in ipairs({ "the caller", "one of them" }) do
  world() camp()
  ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 5, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000)
  run(6000, hunting)
  run(40)
  local gone
  for _, c in ipairs(order) do
    local calls = c.memory.company.co.caller == string.lower(c.name)
    if calls == (who == "the caller") and c ~= bob then gone = c end
  end
  gone = gone or bob
  log_out(gone) run(120) log_in(gone)
  run(9000, function() return ann.done and off() end)
  expect(ann.done and bob.done and cid.done and dot.done and off(), who .. " restarts in the hunt: taken up again, all four have it", say(gone))
  expect(gone.file.company == nil and gone.writes < 40, "kept no longer than it lasts, and not written all the time", gone.writes)
end
-- Away too long: the others went on, and it is told so.
world() camp()
ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 5, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000)
run(6000, hunting)
local gone = dot.memory.company.co.caller == "dot" and cid or dot
log_out(gone) run(9000, off) run(20) log_in(gone) run(60)
expect(not (gone.memory.company.co) and gone.file.company == nil, "back when it is all over: let go", say(gone))

-- One is taken away in the hunt: by its own word, or carried off without one. The others finish.
for _, how in ipairs({ "word", "none" }) do
  world() camp()
  ann, bob, cid, dot = add("Ann", 4, 20, -5300, -3000), add("Bob", 1, 19, -4900, -3300), add("Cid", 5, 20, -5000, -3000), add("Dot", 8, 21, -4700, -3000)
  run(6000, hunting)
  local caller = ann.memory.company.co.caller
  local gone = caller == "dot" and ann or dot
  if how == "word" then gone.memory.life = { leaving = t } else gone.walled = true end
  gone.x, gone.y, gone.to = -5300, -2900, nil
  local stayed = gone == dot and ann or dot
  n = run(5000, function() return stayed.done and off() end)
  expect(stayed.done and bob.done and cid.done and not gone.done, "one carried off in the hunt (" .. how .. "): the others go on without it", n .. " " .. say(bob))
  expect(how ~= "word" or n < 2500, "and at once, when it says so", n)
  expect(not gone.group, "and it is out of the group", say(gone))
end

-- Tharil'zun: four at least, whoever is among them; and a post for another quest comes down.
world()
ann, bob, cid = add("Ann", 5, 24, -9500, -2700), add("Bob", 1, 23, -9600, -2700), add("Cid", 8, 24, -9400, -2600)
for _, c in ipairs({ ann, bob, cid }) do c.quest = 19 end
run(1500)
expect(off() and boards.company19 and boards.company19.ann, "three for Tharil'zun, with healer and tank: a fourth is waited for", say(ann))
dot = add("Dot", 3, 25, -9500, -2500) dot.quest = 19
run(1200, function() return ann.memory.company.co ~= nil end)
expect(ann.memory.company.co and ann.memory.company.co.quest == 19, "with the fourth they go", say(ann))
world()
ann = add("Ann", 5, 22, -5000, -3300)
run(600)
expect(boards.company256.ann, "one alone: posted")
ann.quest, ann.x, ann.y = 19, -9500, -2700
run(600)
expect(boards.company19.ann and not boards.company256.ann, "its quest another: one post, not two")

-- The Horde's: Kel'gash.
world()
ann, bob, cid = add("Ann", 5, 20, 6551, -7000), add("Bob", 1, 20, 6500, -7000), add("Cid", 8, 20, 6600, -7000)
for _, c in ipairs({ ann, bob, cid }) do c.quest, c.map, c.race = 9215, 530, 10 end
run(1200, function() return ann.memory.company.co ~= nil end)
expect(ann.memory.company.co and ann.memory.company.co.quest == 9215, "three blood elves for Kel'gash: called", say(ann))
world()
ann = add("Ann", 5, 20, 6551, -7000) ann.quest, ann.map = 9215, 530
run(600)
expect(not (boards.company9215 and boards.company9215.ann), "Kel'gash is the Horde's: no post by one of the Alliance")

-- The Deadmines: five, a warrior with Taunt and a shield and a priest among them, who may lack the quest.
local function five(name, class, x, y, more)
  local c = add(name, class, 21, x, y, more)
  c.quest = 2040
  c.wb.spellbook = function() return c.notaunt and {} or { { id = 355, name = "Taunt" } } end
  c.wb.items = function() return c.noshield and {} or { { inventory_type = 14, entry = 1 } } end
  c.inc.water = { stock = function() return c.dry and 0 or 20 end }
  c.inc["dungeon/chance"] = { begin = function(names, key) runs[#runs + 1] = name .. ": " .. table.concat(names, " ") .. " " .. key return true end,
                              last = function() return { key = "dm", why = "the run is done", done = true, bosses = 6 } end }
  return c
end
local function deadmines(change)
  world() runs = {}
  local l = { five("Ann", 5, -10600, 1200, { holds = false }), five("Bob", 1, -10500, 1200), five("Cid", 8, -10400, 1100), five("Dot", 3, -10700, 1000),
              five("Eve", 2, -10300, 1300) }
  if change then change(l) end
  run(3000, function() return #runs == 5 end)
  return l
end
-- The caller finds no way: the call is handed on, and one from the board comes in its place.
do
  local function stuck_caller(more, spare, two)
    local caller
    local l = deadmines(function(l)
      if spare then l[6] = five("Fay", 9, -10250, 1350) end
      if two then l[7] = five("Gus", 9, -10150, 1450) end
      for _, c in ipairs(l) do
        c.wall = function()
          if c.began or not (c.memory.company and c.memory.company.co) then return false end
          if not caller and c.memory.company.co.caller == string.lower(c.name) then caller = c end
          if caller == c then more(c) return true end
          return false
        end
      end
    end)
    return l, caller
  end
  local function lines(l, text) local n = 0 for _, c in ipairs(l) do for _, s in ipairs(c.said) do if s:find(text, 1, true) then n = n + 1 end end end return n end
  local l, caller = stuck_caller(function() end, true)
  expect(caller and #runs == 5 and not runs[1]:find(string.lower(caller.name), 1, true) and runs[1]:find("fay", 1, true), "the caller finds no way: four go on, a sixth comes in its place", #runs .. " " .. tostring(runs[1]))
  expect(lines(l, "the call for the Deadmines is ours, from " .. string.lower(caller.name)) == 1 and lines(l, " calls in place of ") == 3, "one takes the call, three are told", lines(l, "is ours") .. " " .. lines(l, " calls in place of "))
  expect(caller.memory.company.co == nil and say(caller):find("no way for me", 1, true), "and it is out of it itself", say(caller))
  local function secs(c) return tonumber(say(c):match("after (%d+) s, no way for me")) end
  local slow = secs(caller)
  l, caller = stuck_caller(function(c) c.memory.travel = { too_hot = { map = 0, x = c.goal.x, y = c.goal.y, at = 1 } } end, true)
  expect(#runs == 5 and slow >= 15 and secs(caller) < 5, "a way refused for its ground: the same, and at once", #runs .. " " .. tostring(slow) .. " " .. tostring(secs(caller)))
  l, caller = stuck_caller(function(c) c.memory.travel = { too_hot = { map = 0, x = c.goal.x, y = c.goal.y, at = -5000 } } end, true)
  expect(#runs == 5 and secs(caller) >= 15, "refused more than ten minutes ago: the wait as for any other", #runs .. " " .. tostring(secs(caller)))
  -- Two on the board, the farther one an old companion: asked first by the one who has the call now.
  -- (Known as one only once the call is out, or it would be among the first five.)
  local function known(friends)
    stuck_caller(function() for _, o in ipairs(order) do o.memory.lineage = { rec = { life = {}, record = { friends = friends } } } end end, true, true)
    return tostring(runs[1])
  end
  local near, with = known(nil), known({ Fay = 300 })      -- (Gus calls; Eve and Fay are left on the board)
  expect(near:find("eve", 1, true) and not near:find("fay", 1, true), "two on the board, neither known: the nearer comes", near)
  expect(with:find("fay", 1, true) and not with:find("eve", 1, true), "the farther an old companion: that one comes", with)
  l, caller = stuck_caller(function() end, false)
  expect(#runs == 0 and lines(l, "too few left") >= 4, "nobody to fill the place: over for all, and said", #runs .. " " .. lines(l, "too few left"))
end
local l = deadmines()
expect(#runs == 5, "five for the Deadmines, the priest without the quest: all begin", #runs .. " " .. say(l[1]))
local same = true
for _, r in ipairs(runs) do same = same and r:match(": (.*)$") == "bob ann cid dot eve dm" end
expect(same, "the same order for all: the warrior, the priest, the rest", runs[1])
local clean, longest = true, 0
for _, c in ipairs(l) do clean = clean and c.began == true longest = math.max(longest, c.waited or 0) end
expect(clean, "the tick it begins is given up, with no word of coming back, by all five")
expect(longest < 5, "and the wait at the inn is not counted as standing about", longest)
expect(l[1].memory.company.co == nil and not l[1].group, "the company is over, no group in the way of the dungeon's")
run(500)
local back = 0
for _, c in ipairs(l) do for _, s in ipairs(c.said) do if s:find("back from the Deadmines", 1, true) then back = back + 1 end end end
expect(back == 5, "back: said once by each how it went", back)
local places = false
for _, t in ipairs(l[1].said) do places = places or t:find("8 free places, 8 before", 1, true) ~= nil or t:find("%d+ free places, %d+ before") ~= nil end
expect(places, "and with how many free places, now and before")
expect(#runs == 5, "and no second run at once", #runs)
-- Out with fuller bags than before: by the hearthstone to the inn where they met, once.
local function comes_out(free, bound, x, y)
  local l = deadmines()
  local c = l[2]
  local used, casting = {}, false
  c.inc.travel = setmetatable({ home = function(_, why) used[#used + 1] = why casting = true return true end,
                                homing = function() local was = casting casting = false return was end }, { __index = include("travel") })
  c.wb.home = function() return bound and 0 or 1, -10653, 1167 end
  c.x, c.y, c.free = x or -11208, y or 1672, free
  run(100)
  return used, c
end
local used, c = comes_out(2, true)
expect(#used == 1 and used[1]:find("2 places free", 1, true), "back with full bags: the hearthstone, once", #used .. " " .. say(c))
expect(#comes_out(9, true) == 0, "no fuller than before: on foot")
expect(#comes_out(2, false) == 0, "bound somewhere else: no")
expect(#comes_out(2, true, -10653, 1167) == 0, "out where they met, as at Ragefire: no")
for _, case in ipairs({ { "no shield", function(l) l[2].noshield = true end }, { "no Taunt", function(l) l[2].notaunt = true end },
                        { "a mage without water", function(l) l[3].dry = true end }, { "a paladin is no tank", function(l) l[2].class = 2 end },
                        { "no priest", function(l) l[1].class = 7 l[1].holds = true end }, { "four only", function(l) l[5].gone = true end },
                        { "nobody with the quest, and all have been in", function(l) for _, c in ipairs(l) do c.holds, c.file = false, { been = { dm = true } } end end } }) do
  deadmines(case[2])
  expect(#runs == 0, case[1] .. ": no run", runs[1])
end
deadmines(function(l) for _, c in ipairs(l) do c.holds, c.eager = false, true end end)
expect(#runs == 5, "nobody with the quest, none has been in: all the same", #runs)
-- Two priests: the one who holds the quest goes, though farther off and later on the board.
for _, near_calls in ipairs({ false, true }) do
  local late
  deadmines(function(l)
    late = five("Fay", 5, -9000, 1000)
    if near_calls then l[1].memory.company = { since = { [2040] = 1 } } end
  end)
  local r = tostring(runs[1])
  expect(#runs == 5 and r:find("bob fay", 1, true) and not r:find(" ann", 1, true), "two priests, " .. (near_calls and "the guest waiting longest" or "the guest nearer") .. ": the holder goes", r)
end
-- Whom a five lacks comes without the quest, of any class; one who holds it goes first, and of guests the
-- one who was a guest least often.
deadmines(function(l) l[2].holds = false end)
expect(#runs == 5, "no warrior with the quest: one comes as a guest", #runs)
l = deadmines(function(l) for i = 1, 4 do l[i].holds = false end end)
expect(#runs == 5, "one with the quest, four guests of four classes", #runs)
expect(say(l[2]):find("a guest for the Deadmines, with none of its quests: our run no. 1", 1, true) and not say(l[5]):find("a guest", 1, true), "said by a guest, not by the one with the quest", say(l[2]))
deadmines(function(l) l[2].holds, l[2].noshield, l[2].file = false, true, { been = { dm = true } } l[2].money = 99999 l[2].wb.sellers = function() error("asked for a shield") end end)
expect(#runs == 0, "a warrior who is a guest and has no shield: no run, and none bought", runs[1])
deadmines(function(l) l[4].holds = false five("Fay", 9, -9000, 1000) end)
expect(tostring(runs[1]):find("fay", 1, true) and not tostring(runs[1]):find("dot", 1, true), "a sixth with the quest goes before a guest who is nearer", runs[1])
for times, who in pairs({ [0] = "bob", [2] = "gus" }) do
  deadmines(function(l)
    l[2].holds = false
    l[2].memory.company = { guested = times }
    five("Gus", 1, -10000, 1000, { holds = false }).memory.company = { guested = 1 }
  end)
  expect(#runs == 5 and tostring(runs[1]):find(": " .. who .. " ann", 1, true), "two warriors as guests, once and " .. times .. " times: the rarer guest", runs[1])
end
deadmines(function(l) l[2].holds = false l[2].memory.company = { guested = "x" } end)
expect(#runs == 5, "a count of another shape: no fault", #runs)
-- Ragefire and the Wailing Caverns: one board for all a dungeon's quests, each five of one side.
local function cavern(race, x, y, quests, change)
  world() runs = {}
  local l = { five("Ann", 5, x + 40, y), five("Bob", 1, x + 60, y), five("Cid", 8, x, y + 50), five("Dot", 3, x, y + 70), five("Eve", 4, x - 60, y) }
  for i, c in ipairs(l) do c.map, c.race, c.quest, c.free = 1, race, quests[i], 8 end
  if change then change(l) end
  run(3000, function() return #runs == 5 end)
  return l
end
local ORG, CROSS, RATCHET = { 1813, -4418 }, { -407, -2645 }, { -1050, -3664 }
l = cavern(2, ORG[1], ORG[2], { 5722, 5723, 5728, 5761, 5725 }, function(l) l[1].done = true end)
expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve rfc", 1, true), "Ragefire: five with five of its quests, the satchel's complete when taken", tostring(runs[1]) .. " " .. say(l[1]))
l = cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 })
expect(#runs == 5 and tostring(runs[1]):find(" wc", 1, true), "the Caverns: the Horde's five, at the Crossroads", tostring(runs[1]) .. " " .. say(l[1]))
for _, c in ipairs(l) do expect(flat(c, { x = CROSS[1], y = CROSS[2] }) < 20, c.name .. " came to the Crossroads", c.x .. " " .. c.y) end
l = cavern(1, RATCHET[1], RATCHET[2], { 959, 1486, 1486, 1487, 1491 })
expect(#runs == 5 and flat(l[2], { x = RATCHET[1], y = RATCHET[2] }) < 20, "and the Alliance's, at Ratchet", tostring(runs[1]) .. " " .. l[2].x .. " " .. l[2].y)
cavern(8, CROSS[1], CROSS[2], { 1486, 1486, 1486, 1487, 1491 }, function(l) l[1].race, l[4].race = 1, 1 end)
expect(#runs == 0, "three of one side and two of the other: no five", runs[1])
-- To Ratchet a guest of the Alliance only by a way fit for it; the Horde's and those with a quest as before.
for _, case in ipairs({ { 1, RATCHET, 30, false, 0, "the Alliance's guest, its way over ground of 30: no" }, { 1, RATCHET, nil, false, 5, "its way fair: comes" },
                        { 1, RATCHET, 30, true, 5, "one with the quest: not asked" }, { 8, CROSS, 30, false, 5, "the Horde's guest: not asked" } }) do
  cavern(case[1], case[2][1], case[2][2], { 959, 1486, 1486, 1487, 1491 }, function(l)
    local c = l[2]
    c.holds = case[4]
    c.x = c.x + 300
    c.wb.path = function() return { points = {} } end
    c.inc.travel = setmetatable({ hottest = function() if case[3] then return 1, 1, case[3] end end, reaches = function() return false end }, { __index = include("travel") })
  end)
  expect(#runs == case[5], case[6], #runs)
end
-- The Stockade, in Stormwind: the Alliance's, at its door.
local STOCKS = { -8764.8, 846.1 }
local function stockade(quests, change)
  return cavern(1, STOCKS[1], STOCKS[2], quests, function(l)
    for _, c in ipairs(l) do c.map, c.level = 0, 24 end
    if change then change(l) end
  end)
end
-- The Scarlet Library: the Alliance's, at Southshore's inn.
local SOUTHSHORE = { x = -857.1, y = -570.8 }
local function library(quests, level, change)
  return cavern(1, SOUTHSHORE.x, SOUTHSHORE.y, quests, function(l)
    for _, c in ipairs(l) do c.map, c.level = 0, level end
    if change then change(l) end
  end)
end
l = library({ 1050, 1050, 1050, 1050, 1050 }, 32)
expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve smlib", 1, true), "the Library: five at Southshore", tostring(runs[1]) .. " " .. say(l[1]))
for _, c in ipairs(l) do expect(flat(c, SOUTHSHORE) < 20, c.name .. " came to Southshore", c.x .. " " .. c.y) end
library({ 1050, 1050, 1050, 1050, 1050 }, 32, function(l) for i = 1, 4 do l[i].holds = false end end)
expect(#runs == 5, "the Library: one holds the quest, four come along", #runs)
library({ 1053, 1053, 1053, 1053, 1053 }, 36)
expect(#runs == 0, "the four bosses of three wings call nobody to the Library", runs[1])
library({ 1050, 1050, 1050, 1050, 1050 }, 32, function(l) l[3].level = 28 end)
expect(#runs == 0, "the Library: nobody of 28", runs[1])
library({ 1050, 1050, 1050, 1050, 1050 }, 32, function(l) for _, c in ipairs(l) do c.race = 2 end end)
expect(#runs == 0, "the Alliance's quest calls nobody of the Horde", runs[1])
-- No priest: a druid, shaman or paladin who has learned the heals and the raise heals (`mends`), and only then.
do
  local BOOK = { [2] = { "Holy Light", "Flash of Light", "Redemption" }, [7] = { "Healing Wave", "Lesser Healing Wave", "Ancestral Spirit" },
                 [11] = { "Healing Touch", "Regrowth", "Revive" } }
  local Q = { 1050, 1050, 1050, 1050, 1050 }
  local function mender(c, class, lacks)
    c.class = class
    c.wb.spellbook = function() local b = {} for i, n in ipairs(BOOK[class]) do if n ~= lacks then b[#b + 1] = { id = 9000 + i, name = n } end end return b end
  end
  local function second() return tostring(runs[1]):match(": %w+ (%w+)") end
  for class, what in pairs({ [2] = "paladin", [7] = "shaman", [11] = "druid" }) do
    library(Q, 32, function(l) mender(l[1], class) end)
    expect(#runs == 5 and second() == "ann", "no priest, a " .. what .. ": the five begins and that one is named the healer", #runs .. " " .. tostring(runs[1]))
    library(Q, 32, function(l) mender(l[1], class, BOOK[class][3]) end)
    expect(#runs == 0, "a " .. what .. " who cannot raise: no run", runs[1])
  end
  library(Q, 32, function(l) mender(l[1], 2) l[1].dry = true end)
  expect(#runs == 0, "a paladin without water: no run", runs[1])
  for _, who in ipairs({ 3, 4, 5 }) do
    library(Q, 32, function(l) mender(l[who], 7) end)
    expect(#runs == 5 and second() == "ann", "a shaman and a priest: the priest heals", #runs .. " " .. tostring(runs[1]))
  end
  library(Q, 32, function(l) mender(l[1], 7) mender(l[4], 11) end)
  local one = second()
  local same = #runs == 5
  for _, r in ipairs(runs) do same = same and r:match(": %w+ (%w+)") == one end
  expect(same and (one == "ann" or one == "dot"), "a shaman and a druid: one of them, the same for all", #runs .. " " .. tostring(runs[1]))
  -- A priest farther off than all others is still the one who heals.
  library(Q, 32, function(l)
    mender(l[1], 7)
    local far = five("Fay", 5, SOUTHSHORE.x - 1500, SOUTHSHORE.y)
    far.map, far.level, far.quest, far.log, far.race = l[1].map, 32, 1050, l[1].log, l[1].race
  end)
  expect(#runs == 5 and second() == "fay", "six, the priest the farthest: the priest heals", #runs .. " " .. tostring(runs[1]))
  -- The priest called says no: one of those who can heals.
  library(Q, 32, function(l)
    mender(l[1], 7)
    local far = five("Fay", 5, SOUTHSHORE.x - 1500, SOUTHSHORE.y)
    far.map, far.level, far.quest, far.log, far.race = l[1].map, 32, 1050, l[1].log, l[1].race
    far.wall = function() return far.memory.company ~= nil and far.memory.company.co ~= nil end
  end)
  expect(#runs == 5 and second() == "ann", "the priest finds no way: the shaman heals", #runs .. " " .. tostring(runs[1]))
  deadmines(function(l) mender(l[1], 7) l[1].holds = true end)
  expect(#runs == 0, "a dungeon without the word in its row: a priest only", runs[1])
end
do
  local INN = { x = 1633.9, y = -4439.4 }
  local function over(quests, level, change)
    return cavern(2, INN.x, INN.y, quests, function(l) for _, c in ipairs(l) do c.level = level end if change then change(l) end end)
  end
  local l = over({ 1049, 1049, 1049, 1049, 1049 }, 32)
  expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve smlib", 1, true), "the Horde's Library: five in Orgrimmar", tostring(runs[1]) .. " " .. say(l[1]))
  for _, c in ipairs(l) do expect(flat(c, INN) < 20, c.name .. " came to Orgrimmar's inn", c.x .. " " .. c.y) end
  over({ 1049, 1049, 1049, 1049, 1049 }, 32, function(l) for i = 1, 4 do l[i].holds = false end end)
  expect(#runs == 5, "one holds the quest, four come along", #runs)
  over({ 1049, 1049, 1049, 1049, 1049 }, 32, function(l) l[3].level = 28 end)
  expect(#runs == 0, "nobody of 28", runs[1])
  over({ 1049, 1049, 1049, 1049, 1049 }, 32, function(l) for _, c in ipairs(l) do c.race = 1 end end)
  expect(#runs == 0, "the Horde's quest calls nobody of the Alliance", runs[1])
end
-- The rows made from instances.lua (dungeon_rows.lua): nobody holds a quest, and a five goes all the same, each once.
do
  local BRILL, SW, ORG = { x = 2269, y = 244 }, { x = -8867.8, y = 673.7 }, { x = 1633.9, y = -4439.4 }
  -- As the client lists them: innkeepers of the map we stand on that are not our enemies, the other side's among them.
  local INNS = { [0] = { { 5688, 2269, 244, 34 }, { 6741, 1633.9, 240.2, -43 }, { 6740, -8867.8, 673.7, 98 }, { 2388, -5.2, -942.3, 57 }, { 2352, -857.1, -570.8, 11 } },
                 [1] = { { 6929, 1633.9, -4439.4, 16 }, { 7733, -7159, -3841.6, 9 }, { 11106, -1595, 3145, 47 } } }
  local whole, hot = true, nil
  local function eager(race, map, at, level, change)
    return cavern(race, at.x, at.y, { 1, 1, 1, 1, 1 }, function(l)
      for _, c in ipairs(l) do
        c.map, c.level, c.eager = map, level, true
        c.wb.services = function(flag)
          local out = {}
          for _, n in ipairs(flag == 0x10000 and INNS[c.map] or {}) do out[#out + 1] = { entry = n[1], x = n[2], y = n[3], z = n[4], distance = flat(c, { x = n[2], y = n[3] }) } end
          table.sort(out, function(a, b) return a.distance < b.distance end)
          return out
        end
        c.wb.path_from = function() c.asked = (c.asked or 0) + 1 if c.asked == 1 then return nil, "planning" end return { points = {}, length = 1, partial = not whole } end
        c.inc.travel = setmetatable({ hottest = function() if hot then return 1, 1, hot end end }, { __index = include("travel") })
      end
      if change then change(l) end
    end)
  end
  local l = eager(2, 0, BRILL, 46)
  expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve mara", 1, true), "Maraudon from over the sea: the Horde's five, none with a quest", tostring(runs[1]) .. " " .. say(l[1]))
  for _, c in ipairs(l) do expect(flat(c, { x = 1633.9, y = 240.2 }) < 20, c.name .. " came to the Undercity, by the zeppelin", c.x .. " " .. c.y) end
  eager(1, 0, SW, 46)
  expect(#runs == 5 and tostring(runs[1]):find("mara", 1, true), "the Alliance's in Stormwind, by the ship", tostring(runs[1]))
  eager(1, 0, SW, 46, function(l) l[3].race = 2 end)
  expect(#runs == 0, "never the two sides mixed", runs[1])
  l = eager(2, 1, { x = -7100, y = -3800 }, 43)
  expect(#runs == 5 and tostring(runs[1]):find(" zf", 1, true) and flat(l[2], { x = -7159, y = -3841.6 }) < 20, "Zul'Farrak, at Gadgetzan: a row by existing", tostring(runs[1]) .. " " .. say(l[1]))
  hot = 57 l = eager(2, 1, { x = -7100, y = -3800 }, 43)
  expect(#runs == 0 and table.concat({ say(l[1]), say(l[2]), say(l[3]), say(l[4]), say(l[5]) }):find("ground of level 57 on the way", 1, true), "ground too high on the way in: nobody is called, and it is said", runs[1])
  hot, whole = nil, false eager(2, 1, { x = -7100, y = -3800 }, 43)
  expect(#runs == 0, "no whole way in: nobody", runs[1])
  whole = true
  -- The Sunken Temple lies behind water: the way in is asked to the dive's one end and on from the other (travel.lua, GAPS).
  do
    local STONARD, legs = { x = -10480, y = -3262 }, nil
    local function hall(x, y) return x > -10390 and x < -10100 and y < -3830 end
    local function temple(race, at, dry)
      legs = {}
      return eager(race, 0, at, 50, function(l) for _, c in ipairs(l) do
        c.wb.path_from = function(x, y, _, x2, y2)
          legs[#legs + 1] = string.format("%.0f>%.0f", x, x2)
          return { points = {}, length = 1, partial = dry or hall(x, y) ~= hall(x2, y2) }
        end
      end end)
    end
    temple(2, STONARD)
    expect(#runs == 5 and tostring(runs[1]):find(" st", 1, true), "the Sunken Temple, at Stonard: the Horde's five", tostring(runs[1]) .. " " .. table.concat(legs, " "))
    expect(table.concat(legs, " "):find("-10487>-10188 -10487>-10408 -10375>-10188", 1, true), "its way: to the water, and on from behind it", table.concat(legs, " "))
    temple(1, { x = -10516, y = -1161 })
    expect(#runs == 5 and tostring(runs[1]):find(" st", 1, true), "and at Darkshire: the Alliance's", tostring(runs[1]) .. " " .. table.concat(legs, " "))
    temple(2, STONARD, true)
    expect(#runs == 0, "no way to the water either: nobody", tostring(runs[1]))
  end
  -- The Armory's door wants the Scarlet Key: one who has it calls.
  local function armory(change) return eager(2, 0, BRILL, 41, change) end
  armory()
  expect(not tostring(runs[1]):find("smarm", 1, true) and not tostring(runs[1]):find("smcath", 1, true), "no key: neither the Armory nor the Cathedral", runs[1])
  armory(function(l) l[4].bags = { { entry = 7146, count = 1 } } end)
  expect(#runs == 5 and tostring(runs[1]):find("smcath", 1, true), "one has the key: the Cathedral", runs[1])
  eager(2, 0, BRILL, 59)
  expect(not tostring(runs[1]):find("scholo", 1, true), "Scholomance is the raid team's", runs[1])
  eager(2, 0, BRILL, 46, function(l) for _, c in ipairs(l) do c.file = { been = { mara = true } } end end)
  expect(#runs == 0, "all have been in: no five calls itself", runs[1])
  eager(2, 0, BRILL, 46, function(l) for i = 1, 4 do l[i].file = { been = { mara = true } } end end)
  expect(#runs == 5, "one has not been in: the others come along", #runs)
  eager(2, 0, BRILL, 46, function(l) for _, c in ipairs(l) do c.file = { been = 7 } end end)
  expect(#runs == 5, "kept in another shape: as if never in", #runs)
  eager(2, 0, BRILL, 46, function(l) for _, c in ipairs(l) do c.file = { been = { mara = 46 } } end end)
  expect(#runs == 0, "did not get in at this level: not again before the next", runs[1])
  eager(2, 0, BRILL, 46, function(l) for _, c in ipairs(l) do c.file = { been = { mara = 45 } } end end)
  expect(#runs == 5, "at the next: again", #runs)
  -- Back from it: kept, if it was inside; else the level.
  for _, inside in ipairs({ true, false }) do
    l = eager(2, 0, BRILL, 46, function(l)
      for _, c in ipairs(l) do c.inc["dungeon/chance"].last = function() return { key = "mara", why = "three wipes", done = false, bosses = 0, inside = inside } end end
    end)
    run(4)
    local n = 0
    for _, c in ipairs(l) do local k = c.file and c.file.been if type(k) == "table" and k.mara == (inside or 46) then n = n + 1 end end
    expect(n == 5, inside and "back from inside: kept by all five" or "given up on the way: its level kept by all five", n)
  end
  -- No two rows of one dungeon and side but by land, and no hand row lost its place.
  enter(l[1])
  local seen, all_rows = {}, include("dungeon/instances").instances
  for id, w in pairs(include("company").OPEN) do
    if w.dungeon and not w.journey and not w.march then
      for _, side in ipairs({ "alliance", "horde" }) do
        if w.side == "both" or w.side == side then
          local k = w.dungeon .. side .. (w.over and " over" or "")
          expect(not seen[k], k .. ": one row", tostring(seen[k]) .. " and " .. id)
          seen[k] = id
        end
      end
    end
  end
  for key, row in pairs(all_rows) do
    if row.levels and row.outside and not row.outside.cut_off and not row.outside.untried and not row.team then
      for _, side in ipairs(row.land and { row.land } or { "alliance", "horde" }) do expect(seen[key .. side], key .. ": a row for the " .. side) end
    end
  end
end
l = stockade({ 386, 377, 388, 387, 391 })
expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve stocks", 1, true), "the Stockade: five with five of its quests", tostring(runs[1]) .. " " .. say(l[1]))
for _, c in ipairs(l) do expect(flat(c, { x = STOCKS[1], y = STOCKS[2] }) < 20, c.name .. " came to its door", c.x .. " " .. c.y) end
stockade({ 377, 377, 378, 377, 386 }, function(l) l[1].holds = false end)
expect(#runs == 5, "the Stockade: a priest without the quest comes along", #runs)
stockade({ 386, 377, 388, 387, 386 }, function(l) l[5].done = true end)
expect(#runs == 0, "the Stockade: one whose quest is finished stays out", runs[1])
stockade({ 386, 377, 388, 387, 386 }, function(l) l[3].level = 21 end)
expect(#runs == 0, "the Stockade: nobody of 21", runs[1])
stockade({ 386, 377, 388, 387, 386 }, function(l) for _, c in ipairs(l) do c.race = 2 end end)
expect(#runs == 0, "the Stockade is not the Horde's", runs[1])
-- Razorfen Kraul: the Horde's at Camp Taurajo, the Alliance's at Ratchet.
local TAURAJO = { -2376.9, -1985.1 }
local function kraul(race, at, quests, change)
  return cavern(race, at[1], at[2], quests, function(l)
    for _, c in ipairs(l) do c.level = 30 end
    if change then change(l) end
  end)
end
l = kraul(8, TAURAJO, { 1102, 1102, 1109, 1102, 1102 })
expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve rfk", 1, true), "the Kraul: the Horde's five", tostring(runs[1]) .. " " .. say(l[1]))
for _, c in ipairs(l) do expect(flat(c, { x = TAURAJO[1], y = TAURAJO[2] }) < 20, c.name .. " came to Camp Taurajo", c.x .. " " .. c.y) end
l = kraul(1, RATCHET, { 1101, 1101, 1142, 1101, 1101 })
expect(#runs == 5 and flat(l[2], { x = RATCHET[1], y = RATCHET[2] }) < 20, "and the Alliance's, at Ratchet", tostring(runs[1]))
kraul(8, TAURAJO, { 1102, 1102, 1102, 1102, 1102 }, function(l) for i = 1, 4 do l[i].holds = false end end)
expect(#runs == 5, "one holds the quest, four come along", #runs)
kraul(8, TAURAJO, { 1102, 1102, 1102, 1102, 1102 }, function(l) l[1].level = 27 end)
expect(#runs == 0, "the Kraul: nobody of 27", runs[1])
kraul(8, TAURAJO, { 1221, 1221, 1221, 1221, 1221 })
expect(#runs == 0, "the tubers alone call nobody", runs[1])
-- One born late, with older helpers: Korvash of 16 stood alone on this board for twelve hours (28 Dec).
local function late(ages, change)
  return cavern(2, ORG[1], ORG[2], { 5723, 5723, 5723, 5761, 5725 }, function(l)
    for i, c in ipairs(l) do c.level = ages[i] c.holds = i == 5 end
    if change then change(l) end
  end)
end
l = late({ 25, 24, 23, 25, 16 })
expect(#runs == 5 and say(l[1]):find("a guest for Ragefire Chasm", 1, true) and say(l[5]):find("calling", 1, true), "Ragefire: one of 16 calls four helpers of 23 to 25", #runs .. " " .. say(l[5]))
late({ 25, 24, 26, 25, 16 })
expect(#runs == 0, "a mage no older than that", runs[1])
late({ 31, 28, 23, 25, 16 })
expect(#runs == 5, "a warrior and a priest of any age: whom else would they find", #runs)
late({ 25, 28, 23, 25, 16 }, function(l)
  local c = five("Gus", 1, ORG[1] + 900, ORG[2], { holds = false })
  c.map, c.race, c.quest, c.free, c.level = 1, 2, 5723, 8, 27
end)
expect(#runs == 5 and tostring(runs[1]):find(": gus ann", 1, true), "of two such warriors the younger, though farther off", runs[1])
l = late({ 25, 24, 23, 25, 16 }, function(l) l[1].holds, l[2].holds, l[2].done = true, true, true end)
expect(#runs == 5 and say(l[2]):find("a guest for", 1, true), "an elder who still holds its quest, done or not, comes as a helper", #runs)
late({ 25, 24, 23, 25, 24 })
expect(#runs == 0, "elders alone, one with the quest: nobody calls", runs[1])
stockade({ 386, 377, 388, 387, 386 }, function(l) l[1].level, l[1].holds = 31, false end)
expect(#runs == 0, "where no helpers' level is named, guests as before", runs[1])
cavern(1, ORG[1], ORG[2], { 5723, 5723, 5723, 5723, 5723 })
expect(#runs == 0, "Ragefire is not the Alliance's yet", runs[1])
cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(l) l[4].done = true end)
expect(#runs == 0, "one whose quest is finished has no need to go in", runs[1])
cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(l) l[3].free = 1 end)
expect(#runs == 5, "one place free: no reason to stay behind there", #runs)
cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(l) l[3].free, l[3].bags = 0, { { entry = 7, junk = true } } end)
expect(#runs == 5, "no place free, but something to sell: goes", #runs)
cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(l) l[3].free, l[3].bags = 0, { { entry = 7 } } end)
expect(#runs == 0, "no place free and nothing to sell: stays", #runs)
-- The warrior without a shield: bought at the nearest trader, the best it can pay; then they go.
local function shop(money, change)
  local w
  local got = cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(l)
    w = l[2]
    w.noshield, w.money, w.asked, w.buys = true, money, {}, {}
    w.wb.sellers = function(item)
      if item == 2445 then return { { entry = 90, x = CROSS[1] + 200, y = CROSS[2], z = 303 } } end
      if item == 2446 or item == 1202 then return { { entry = 91, x = CROSS[1] + 900, y = CROSS[2], z = 303 } } end
      return {}
    end
    w.wb.approach = function() end
    w.wb.vendor = function(g) w.asked[#w.asked + 1] = g end
    w.wb.vendor_items = function() return #w.asked > 0 and { npc = w.asked[#w.asked], items = { { entry = 2445, price = 3433 }, { entry = 2446, price = 6182 } } } or nil end
    w.wb.buy = function(item) w.buys[#w.buys + 1] = item w.noshield = false end
    foes[#foes + 1] = { guid = "smith", entry = 90, x = CROSS[1] + 200, y = CROSS[2], z = 303, health = 100, max_health = 100, level = 30 }
    if change then change(w) end
  end)
  return w, got
end
local w = shop(9000)
expect(#w.buys == 1 and w.buys[1] == 2445, "a shield from the nearest trader, once", table.concat(w.buys, " ") .. " " .. say(w))
expect(#runs == 5, "and then the five go", #runs .. " " .. say(w))
expect(w.memory.company.shield == 1, "the shield in the bags is known, so that it is not sold", w.memory.company.shield)
w = shop(100)
expect(#w.buys == 0 and #runs == 0, "too poor for one: refused as before", say(w))
w = shop(9000, function(w) w.wall = function(p) return math.abs(p.x - CROSS[1] - 200) < 1 end end)
expect(#w.buys == 0 and w.memory.company.shieldless and w.memory.company.shieldless[90] == 21, "no way to that trader: not asked again at this level", say(w))
w = shop(9000, function(w) w.wb.buy = function(i) w.buys[#w.buys + 1] = i end end)
expect(#w.buys == 1 and w.memory.company.shieldless[90] == 21, "bought and not come: once, not again and again", #w.buys)
w = shop(9000, function(w)
  w.free = 0
  w.bags = { { entry = 7, junk = true } }
  w.sell = function(o) if o.tick % 4 ~= 0 then return false end w.free = 3 return true end       -- as the errands look: every fourth tick
end)
expect(#w.buys == 1 and #runs == 5, "full bags at the shield trader: sold there, then bought", say(w))
w = shop(9000, function(w) w.free, w.bags = 0, { { entry = 7, junk = true } } end)
expect(#w.buys == 0 and w.memory.company.shieldless[90] == 21, "nothing goes after all: away again, not for ever at the counter", say(w))
w = shop(9000, function(w) w.memory.company = { shop = { entry = 90, item = 2445, map = 1, x = CROSS[1] + 200, y = CROSS[2], z = 303, died = true } } end)
expect(#w.buys == 0 and w.memory.company.shieldless[90] == 21, "died on the way: that trader is off", say(w))
l = cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(l) l[4].y = CROSS[2] + 9000 end)
do
  local asked = false
  for _, c in ipairs(l) do for _, t in ipairs(c.said) do asked = asked or t:find("calling", 1, true) ~= nil and (t:find("dot", 1, true) ~= nil or c.name == "Dot") end end
  expect(asked, "one 9,000 yd off is asked too", say(l[1]))
end
do                                                      -- done on the way there: the company stands
  local l
  l = cavern(8, CROSS[1], CROSS[2], { 962, 914, 1486, 1487, 1491 }, function(m)
    m[5].x = CROSS[1] - 900
    local real = m[5].wb.log
    m[5].wb.log = function(t) if t:find(": going", 1, true) or t:find(" meet for ", 1, true) then m[5].done = true end return real(t) end
  end)
  expect(#runs == 5 and l[5].done, "a quest done on the way to the inn: all five go in", tostring(runs[1]) .. " " .. say(l[5]))
end
do
  local M = enter(l[1])
  local function o(level) return { level = level, race = 8, map = 1 } end
  expect(M.keeps(o(21), 1487) and M.keeps(o(20), 962) and not M.keeps(o(26), 1487) and not M.keeps(o(17), 1487), "the Caverns' other quests are kept in the log while the level fits")
  expect(M.keeps(o(15), 2040) and not M.keeps(o(21), 1), "the Deadmines' as before; another's not")
end
-- One says no: the next is asked; with no other left nobody rests for it.
local function refuses(c)
  enter(c)
  local real = c.inc.company.heard
  c.inc.company.heard = function(p, text)
    if text:find("^company call") then c.wb.tell(p, "company no " .. text:match("^company call (%S+)") .. " busy") return true end
    return real(p, text)
  end
end
deadmines(function(l) five("Fay", 9, -9000, 1000) refuses(l[4]) end)
local r = tostring(runs[1])
expect(#runs == 5 and r:find("fay", 1, true) and not r:find("dot", 1, true), "one says no: the sixth is asked in its place", r)
-- Gnomeregan: the Alliance's, at the inn of Kharanos.
local KHARANOS = { x = -5601, y = -531 }
local function gnomer(quests, level, change)
  return cavern(1, KHARANOS.x, KHARANOS.y, quests, function(l)
    for _, c in ipairs(l) do c.map, c.level = 0, level end
    if change then change(l) end
  end)
end
l = gnomer({ 2924, 2924, 2928, 2929, 2924 }, 28)
expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve gnomer", 1, true), "Gnomeregan: one board for its three quests", tostring(runs[1]) .. " " .. say(l[1]))
for _, c in ipairs(l) do expect(flat(c, KHARANOS) < 20, c.name .. " came to Kharanos", c.x .. " " .. c.y) end
gnomer({ 2924, 2924, 2924, 2924, 2924 }, 28, function(l) for i = 1, 4 do l[i].holds = false end end)
expect(#runs == 5, "Gnomeregan: one holds the quest, four come along", #runs)
gnomer({ 2930, 2926, 2922, 2930, 2926 }, 28)
expect(#runs == 0, "the card, the flask and the robot call nobody", runs[1])
gnomer({ 2924, 2924, 2924, 2924, 2924 }, 28, function(l) l[3].level = 23 end)
expect(#runs == 0, "Gnomeregan: nobody of 23", runs[1])
l = deadmines(function(l) refuses(l[4]) end)
local resting, called = 0, 0
for _, c in ipairs(l) do
  if c.memory.company.rest then resting = resting + 1 end
  for _, s in ipairs(c.said) do if s:find("company: calling", 1, true) then called = called + 1 end end
end
expect(#runs == 0 and resting == 0 and called > 1, "no sixth: no run, nobody rests for it, and it is tried again", #runs .. " " .. resting .. " " .. called)
-- Two companies' worth of holders: the second is not called while the first is out, and is after it.
world()
local many = {}
for i, n in ipairs({ "Ann", "Bob", "Cid", "Dot", "Eve", "Fay", "Gus", "Hal" }) do many[i] = add(n, (i == 1 or i == 6) and 5 or 1, 20, -4900 + 10 * i, -3300) end
local function out() local l = {} for _, c in ipairs(many) do local co = c.memory.company and c.memory.company.co if co then l[co.id] = true end end local n = 0 for _ in pairs(l) do n = n + 1 end return n end
local most = 0
run(1500, function() most = math.max(most, out()) return false end)
expect(most == 1, "eight holders: one company out at a time", most)
local boss = foe(BOSS, AT.x, AT.y, 100, 22)
local whose = nil
for _, c in ipairs(many) do if c.memory.company.co then c.done = true whose = true end end
run(1500, function() local n = 0 for _, c in ipairs(many) do if not c.done and c.memory.company.co then n = n + 1 end end return n >= 3 end)
local second = 0
for _, c in ipairs(many) do if not c.done and c.memory.company.co then second = second + 1 end end
expect(whose and second >= 3, "the first is home: the others are called", second)
expect(next(boards.companyout256 or {}) ~= nil, "and it says so on its board")
-- The way to Sentinel Hill refused from the east: by Goldshire. Refused from there too: out, and another is asked.
local afresh = 0
l = deadmines(function(l)
  l[4].x, l[4].y = -9400, -900
  l[4].inc.travel = { afresh = function() afresh = afresh + 1 l[4].clear = true end }
  l[4].wall = function(p) return p.x == -10653 and not l[4].clear end
end)
expect(#runs == 5 and afresh == 1, "no straight way for one: by Goldshire, judged afresh there, and all five begin", #runs .. " " .. afresh .. " " .. say(l[4]))
l = deadmines(function(l)
  five("Fay", 9, -9000, 1000)
  l[4].inc.travel = { afresh = function() end }
  l[4].wall = function(p) return true end
end)
r = tostring(runs[1])
expect(#runs == 5 and r:find("fay", 1, true) and not r:find("dot", 1, true), "no way at all for one: the sixth comes in its place", #runs .. " " .. r .. " " .. say(l[4]))
l = deadmines(function(l)
  l[4].inc.travel = { afresh = function() end }
  l[4].wall = function(p) return true end
end)
expect(#runs == 0 and l[1].memory.company.co == nil, "and with no sixth: over, nobody waits on", #runs)
-- Restarts on the way to the Deadmines and at the meeting place: one, the caller, all at once.
for _, case in ipairs({ { "one", function(l, c) return c == l[2] end }, { "the caller", function(l, c) return c.memory.company.co and c.memory.company.co.caller == string.lower(c.name) end },
                        { "all five", function() return true end } }) do
  world() runs = {}
  l = { five("Ann", 5, -10600, 1200, { holds = false }), five("Bob", 1, -10620, 1150), five("Cid", 8, -10400, 1100), five("Dot", 3, -10700, 1000), five("Eve", 2, -10000, 1300) }
  run(3000, function() return l[2].memory.company.co and l[2].memory.company.co.here end)
  local out = {}
  for _, c in ipairs(l) do if case[2](l, c) then out[#out + 1] = c end end
  for _, c in ipairs(out) do log_out(c) end
  run(120)
  for _, c in ipairs(out) do log_in(c) end
  expect(#runs == 0, case[1] .. " logged out: the others wait", #runs)
  run(3000, function() return #runs == 5 end)
  expect(#out > 0 and #runs == 5, case[1] .. " back after half a minute: all five begin", #out .. " " .. #runs .. " " .. say(out[1] or l[1]))
end
-- A caller restarted that kept nothing: asked after a minute, it says so, and the others are free at once.
world() runs = {}
l = { five("Ann", 5, -10600, 1200, { holds = false }), five("Bob", 1, -10620, 1150), five("Cid", 8, -10400, 1100), five("Dot", 3, -10700, 1000), five("Eve", 2, -10000, 1300) }
run(3000, function() return l[2].memory.company.co and l[2].memory.company.co.here end)
local first
for _, c in ipairs(l) do if c.memory.company.co.caller == string.lower(c.name) then first = c end end
local id = first.memory.company.co.id
log_out(first) run(120) log_in(first) first.file = nil
run(200)
local still, rest = 0, 0
for _, c in ipairs(l) do local k = c.memory.company if k.co and k.co.id == id then still = still + 1 end if k.rest then rest = rest + 1 end end
expect(still == 0 and rest == 0, "the caller forgot the company: the others free within a minute and a half, with no rest", still .. " " .. rest)
run(4000, function() return #runs == 5 end)
expect(#runs == 5, "and a new five is called and begins", #runs)
-- What is kept is of another shape: no fault, no company.
for _, k in ipairs({ { company = 5 }, { company = { co = 7, run = "x" } }, { company = { co = { id = "a1", quest = 2040, caller = "bob", phase = "meet", members = { 3 }, at = 5000, till = "soon" } } } }) do
  world() runs = {}
  local c = five("Ann", 5, -10600, 1200, { file = k })
  expect(pcall(run, 100) and not c.memory.company.co and c.file.company == nil, "a spoilt kept file: as if none", say(c))
end
-- One free for two boards is on both, and called once.
world()
ann = add("Ann", 5, 21, -10600, 1200) ann.memory.company = { posted = 256 }
ann.inc.water = { stock = function() return 20 end }
ann.quest = 19 ann.level = 22 ann.x, ann.y = -9700, -1200
run(600)
expect(boards.company19 and boards.company19.ann and boards.company2040 and boards.company2040.ann, "a priest of 22 with Tharil'zun: on his board and the Deadmines'")

-- A post of long ago counts for nothing; a memory of another shape is no company.
world()
bob = add("Bob", 1, 19, -4900, -3300)
boards.company256 = {}
for _, n in ipairs({ "ann", "cid", "dot" }) do boards.company256[n] = { map = 0, x = -4900, y = -3300, level = 20, class = 5, time = clock - 900, since = clock - 2000, side = "alliance" } end
run(2000)
expect(off() and bob.work and not string.find(say(bob), "calling", 1, true), "posts of a quarter of an hour ago: nobody called", say(bob))
bob.memory.company = { co = { quest = 256 }, inbox = 3 }
run(600)
expect(off() and bob.work, "a memory of another shape: let go", say(bob))
do
  local M = enter(add("Zed", 1, 20, 0, 0))
  expect(M.keeps({ level = 21 }, 4021) and not M.keeps({ level = 25 }, 4021) and not M.keeps({ level = 21 }, 4022), "Counterattack! is kept to 24, though no company is called for it yet")
  expect(M.OPEN[4021] == nil, "and none is")
end
-- At the meeting place for a dungeon: sold off first, then "here".
do
  world()
  local c = add("Bix", 1, 21, -10653, 1167)
  local M = enter(c)
  local sold, walks, told = 0, 0, 0
  c.free = 3
  c.wb.tell = function(_, text) if string.find(text, "here", 1, true) then told = told + 1 end end
  c.memory.company = { recalled = true, co = { id = "a1", quest = 2040, caller = "ann", phase = "meet", at = 900, till = 90000, heard = 1000, members = { bix = { role = "tank" }, ann = { role = "healer" } } } }
  local function go(n) t = 1000 + n return M.go(look(c), function() walks = walks + 1 return "going" end) end
  c.sell = function(o, reach) sold = sold + 1 c.x = -10610 if sold >= 50 then c.free = 12 return false end return reach == 150 end
  for n = 1, 49 do go(n) end
  expect(sold == 49 and told == 0 and walks == 0, "selling, 43 yd off: not here yet, and not walked back", sold .. " " .. told .. " " .. walks)
  for n = 50, 60 do go(n) end
  expect(walks > 0 and told == 0 and string.find(say(c), "12 free places, were 3", 1, true), "sold: back to the others", say(c))
  c.x = -10653
  local before = sold
  for n = 61, 70 do go(n) end
  expect(told == 1 and sold == before, "there: here, and not sold twice", told .. " " .. sold)
  local co = c.memory.company.co
  co.sold, co.here, told = nil, nil, 0
  c.free, c.sell = 3, function() return true end
  for n = 71, 550 do go(n) end
  expect(told == 0, "still at it: not here", told)
  for n = 551, 560 do go(n) end
  expect(told > 0, "two minutes at most", told)
  co.sold, co.here, c.free, sold = nil, nil, 20, 0
  c.sell = function() sold = sold + 1 return true end
  go(600)
  expect(sold == 0, "room enough: no selling", sold)
  -- Before a march: a place for each worn piece that can wear out (not the ring, not what is in the bags).
  local asked = "none"
  c.sell = function(_, _, places) asked = places return false end
  c.wb.items = function() return { { worn = true, max_durability = 50 }, { worn = true, max_durability = 75 }, { worn = true, max_durability = 0 }, { max_durability = 40 } } end
  co.sold, co.here, c.free = nil, nil, 3
  for n = 601, 604 do go(n) end
  expect(asked == nil, "the Alliance's own Deadmines: no number asked for", asked)
  co.sold, co.here, co.quest, c.race = nil, nil, -36, 2
  c.x, c.y, c.map = M.OPEN[-36].meet.x, M.OPEN[-36].meet.y, M.OPEN[-36].meet.map
  for n = 620, 640 do go(n) end
  expect(asked == 2 and say(c):find("2 pieces to take off on the way", 1, true), "a march: two places for two pieces, and said", tostring(asked) .. " " .. say(c):sub(-200))
  co.quest, c.race, c.map, c.x, c.y = 2040, nil, nil, -10653, 1167
  co.sold, c.free, c.sell = { at = "x" }, 3, nil
  expect(pcall(go, 610), "a memory of another shape: no error")
end
-- A quest of the dungeon on offer in sight of the meeting: taken before "here" (Warden Thelwater, 26 Dec).
do
  world()
  local c = add("Bix", 1, 24, -8764, 846)
  local M = enter(c)
  local told, walks, talks, answer, log = 0, 0, 0, true, { { id = 386 } }
  local warden = { guid = "w", entry = 1719, name = "Warden Thelwater", quest = "offer", distance = 41 }
  c.free = 20
  c.wb.tell = function(_, text) if string.find(text, "here", 1, true) then told = told + 1 end end
  c.wb.quests_of = function(entry) return entry == 1719 and { { quest = 386, ender = true }, { quest = 387 }, { quest = 391 } } or entry == 5 and { { quest = 999 } } or nil end
  c.inc.quest.talk_to = function() talks = talks + 1 return answer end
  c.memory.company = { recalled = true, co = { id = "a1", quest = 386, caller = "ann", phase = "meet", at = 900, till = 90000, heard = 1000, members = { bix = { role = "tank" }, ann = { role = "healer" } } } }
  local function go(n, change)
    t = 1000 + n
    local o = look(c)
    o.quests, o.units = log, { warden }
    if change then change(o) end
    return M.go(o, function() walks = walks + 1 return "going" end)
  end
  go(1) go(2)
  expect(talks == 2 and told == 0 and say(c):find("Warden Thelwater has quest 387 for the Stockade", 1, true), "to the giver first, not here yet", talks .. " " .. told .. " " .. say(c))
  c.x = -8799
  go(3)
  expect(talks == 3 and walks == 0, "beside the giver, 35 yd off: not walked back", talks .. " " .. walks)
  log = { { id = 386 }, { id = 387 }, { id = 391 } }
  go(4)
  expect(talks == 3 and walks == 1, "taken: back to the others", talks .. " " .. walks)
  c.x, log = -8764, { { id = 386 } }
  answer = false
  go(5)
  expect(told == 1, "the giver has nothing or no way there: here", told)
  c.memory.quest, talks, answer = { skip = { w = 5000 } }, 0, true
  go(50)
  expect(talks == 0, "left for later by quest.lua: not asked", talks)
  c.memory.quest = { skip = 5 }
  go(51, function(o) warden.hostile = true end) warden.hostile = nil
  go(52, function(o) o.in_combat = true end)
  go(53, function(o) o.units = { { guid = "x", entry = 5, quest = "offer", distance = 9 }, { guid = "y", entry = 6, quest = "offer", distance = 9 } } end)
  go(54, function(o) warden.quest = nil end) warden.quest = "offer"
  expect(talks == 0, "an enemy, a fight, another dungeon's or nobody's quest, no mark: no", talks)
  c.wb.quests_of = nil
  expect(pcall(go, 55) and talks == 0, "a client without the list: no error", talks)
end

-- A run over and still in the dungeon: into no group, out of the one we are in, and still until the server puts us out.
do
  world()
  local c, d = add("Bix", 1, 21, -120, -400), add("Mul", 8, 20, -130, -400)
  c.group = { c, d } d.group = c.group
  local M = enter(c)
  local left, stops, homes = 0, 0, 0
  c.wb.leave_party = function() left = left + 1 leave(c) end
  c.wb.stop = function() stops = stops + 1 end
  c.inc.travel = { home = function() homes = homes + 1 return true end }
  local function tick(n, more)
    local o = look(c) o.tick, o.map = n, 36
    for k, v in pairs(more or {}) do o[k] = v end
    return M.look(o)
  end
  expect(tick(5000, { moving = true }) == true and left == 1 and stops == 1, "the run over, still inside: out of the group and still", left .. " " .. stops)
  expect(M.invited("Mul") == false and M.on(), "and into no new one")
  expect(tick(5001, { in_combat = true }) == false, "struck there: the fight is had")
  for n = 5002, 5300 do tick(n) end
  expect(homes == 0, "a minute and more: waited", homes)
  for n = 5301, 5361 do tick(n) end
  expect(homes == 1, "not put out in a minute and a half: the hearthstone", homes)
  expect(tick(5362, { map = 0 }) ~= true and M.invited("Mul") == nil and not M.on(), "outside: as ever")
  expect(tick(5400, { ghost = true }) ~= true, "a ghost in there is left to its own way")
end
-- Old companions are asked before those who are nearer: by the friends of the life's record, or a first shared.
do
  local function called(rec)
    world() runs = {}
    local l = { five("Bob", 1, -10653, 1170), five("Ann", 5, -10600, 1200), five("Pam", 5, -9900, 1200), five("Cid", 8, -10600, 1100), five("Dot", 3, -10650, 1100), five("Eve", 2, -10600, 1160), five("Fay", 9, -9800, 1100) }
    l[1].memory.lineage = rec and { rec = { life = {}, record = rec } } or nil
    enter(l[1])
    for i = 2, #l do l[i].memory.company = { look_at = 1 } end
    l[1].memory.company = { since = { [2040] = 1 } }
    run(1500, function() return say(l[1]):find("calling", 1, true) end)
    return say(l[1]):match("calling (.-) for") or say(l[1])
  end
  local plain = called(nil)
  expect(plain:find("ann", 1, true) and not plain:find("pam", 1, true) and not plain:find("fay", 1, true), "no record: the nearest", plain)
  expect(say(order[1]):find("0 old companions", 1, true), "and said so", say(order[1]))
  local with = called({ friends = { Pam = 300 }, deeds = { { kind = "dungeon", what = "x", with = { "Fay" } } } })
  expect(with:find("^pam") and with:find("fay", 1, true), "a friend who heals and one of a first together, both farther off: she is the healer, and both are asked", with)
  expect(say(order[1]):find("2 old companions, the farthest 856 yd", 1, true), "how many, and how far the farthest comes, is said", say(order[1]))
  expect(called({ friends = 5, deeds = { { with = "x" } } }) == plain, "a record of another shape: as if none")
end

-- The Horde's march to the Deadmines: who dares, together from Orgrimmar's inn, home by the stone, on record.
do
  local INN, ROW = { 1634, -4439 }, -36
  local MINE = "the march to the Deadmines"
  local function seen(n) local d = {} for i = 1, n do d[i] = { kind = "boss", what = "boss " .. i } end return d end
  local function deeds(c) return c.memory.lineage.rec.record.deeds end
  local over                             -- what chance.last() says; nil: a run is on
  local function marcher(name, class, x, y, bosses)
    local c = five(name, class, INN[1] + x, INN[2] + y)
    c.map, c.race, c.holds, c.free = 1, 2, false, 12
    c.memory.lineage = { rec = { life = {}, record = { deeds = seen(bosses or 7) } } }
    c.inc["dungeon/chance"].last = function() return over end
    c.inc["dungeon/chance"].on = function() return over == nil and c.memory.company ~= nil and type(c.memory.company.run) == "table" end
    c.wb.home = function() return 1, 340, -4686 end
    c.stone, c.used = 0, 0
    c.inc.travel = { homing = function() return false end, home = function(o) if c.stone > 0 then return false end c.used = c.used + 1 c.map, c.x, c.y = 1, 340, -4686 return true end }
    enter(c).marches = true
    return c
  end
  local function march(change)
    world() runs, over = {}, nil
    local l = { marcher("Ann", 5, 40, 0), marcher("Bob", 1, 60, 0), marcher("Cid", 8, 0, 50), marcher("Dot", 3, 0, 70), marcher("Eve", 7, -60, 0) }
    if change then change(l) end
    run(3000, function() return #runs == 5 end)
    return l
  end
  local function abroad(l, map) for _, c in ipairs(l) do c.map, c.x, c.y = map or 0, -11208, 1672 enter(c).sign(look(c)) end end
  local l = march()
  expect(#runs == 5 and tostring(runs[1]):find("bob ann cid dot eve dm", 1, true), "five who have seen seven bosses fall, no quest held: they march", #runs .. " " .. say(l[1]))
  for _, c in ipairs(l) do expect(flat(c, { x = INN[1], y = INN[2] }) < 20 and c.file.company.run.five[5] == "eve", c.name .. " met the others at the inn, and the five are kept") end
  l = march(function(l) l[3].memory.lineage.rec.record.deeds = seen(6) end)
  expect(#runs == 0, "one of them has seen six: no five", #runs)
  l = march(function(l) l[3].memory.lineage.rec.record.deeds, l[3].memory.genes = seen(6), { courage = 1.7 } end)
  expect(#runs == 5, "but a bold one goes with six", #runs)
  l = march(function(l) l[3].memory.genes = { courage = 1.2 } end)
  expect(#runs == 0, "and a timid one not with seven", #runs)
  l = march(function(l) for _, c in ipairs(l) do enter(c).DARING = 0.5 end end)
  expect(#runs == 0, "the weight halved: fourteen are asked", #runs)
  l = march(function(l) for _, c in ipairs(l) do enter(c).marches = false end end)
  expect(#runs == 0, "under a policy that knows nothing of it (the residents'): none", #runs)
  l = march(function(l) for _, c in ipairs(l) do c.race = 1 end end)
  expect(#runs == 0, "and none of the Alliance", #runs)
  local asks, hot, plans = 0, {}, {}
  local function ways(l)
    for _, c in ipairs(l) do
      local me = c
      c.inc.travel.hottest = function(o, points) assert(points[1][1], "the points of a way") if hot[me.name] then return 1951, -2553, 32 end end
      c.inc.travel.reaches = function() return me.flies == true end
      c.wb.path = function(x, y, z)
        assert(x == INN[1] - 0.1 and z, "the way to the inn") asks = asks + 1
        if plans[me.name] then plans[me.name] = nil return nil, "planning" end
        return { points = { { x, y, z } } }
      end
    end
  end
  hot.Bob = true
  l = march(ways)
  expect(#runs == 0 and say(l[2]):find("not for " .. MINE .. " yet: the way to the meeting crosses ground of level 32 at 1951 -2553", 1, true), "the tank's way to the inn leads over ground too high for it: it is not called, and says why", #runs .. " " .. say(l[2]))
  expect(not say(l[1]):find("calling", 1, true), "and no four are called together for nothing")
  l = march(function(l) ways(l) l[2].flies = true end)
  expect(#runs == 5, "it knows a flight there: they march", #runs)
  hot, plans, asks = {}, { Ann = true, Bob = true }, 0
  l = march(ways)
  expect(#runs == 5 and asks <= 7, "a way still being planned is known at the next look, and is not asked every tick", #runs .. " " .. asks)
  l = march(function(l) l[2].memory.lineage = nil end)
  expect(#runs == 0, "no record yet: not", #runs)
  local still = setmetatable({}, { __index = function(_, k) return k == "time" and clock or nil end })      -- said anew all the time
  l = march(function() boards.marchdm = { zed = still } end)
  expect(#runs == 0, "another five on its way, none ever back: one at a time", #runs)
  -- Two fives at once: the one called first goes. One under way, or of the older code, says no since when.
  local function later(since)
    local put = false
    return march(function(l)
      for _, c in ipairs(l) do
        local log = c.wb.log
        c.wb.log = function(line)            -- (on the board once ours has met: before that nobody would say yes)
          log(line)
          if line:find(" meet for ", 1, true) and not put then put = true boards.marchdm.zed = setmetatable({}, { __index = function(_, k) if k == "time" then return clock elseif k == "since" then return since and clock + since or nil end end }) end
        end
      end
    end)
  end
  local function told(l, text) local n = 0 for _, c in ipairs(l) do if say(c):find(text, 1, true) then n = n + 1 end end return n end
  l = later(-5000)
  expect(#runs == 0 and told(l, "the five of zed was called before ours") == 5, "another five was called before ours: ours stands down, all five told", #runs .. " " .. told(l, "called before ours"))
  l = later(nil)
  expect(#runs == 0 and told(l, "the five of zed was called before ours") == 5, "or is under way", #runs)
  l = later(5000)
  expect(#runs == 5, "called after ours: we go", #runs .. " " .. say(l[1]))
  do                                       -- a flight to the inn: the caller signs aloft
    world() runs, over = {}, nil
    local a = marcher("Ann", 5, 40, 0)
    a.memory.company = { co = { id = "ann1", quest = ROW, caller = "ann", phase = "meet", at = t, till = t + 9000, members = {} } }
    enter(a).aloft(look(a))
    local was = boards.marchdm.ann.time
    t, clock = t + 1200, clock + 300
    enter(a).aloft(look(a))
    expect(boards.marchdm.ann.time == was + 300 and boards.marchdm.ann.since == was, "five minutes in the air: signed again, called when it was", tostring(boards.marchdm.ann.time))
  end
  l = march(function() boards.marchdm = { zed = { time = clock - 400 } } end)
  expect(#runs == 5, "a sign of long ago counts for nothing", #runs)
  l = march(function() boards.marchdm = { zed = still, yul = { back = true } } end)
  expect(#runs == 5, "one five has been there and back: as many as like", #runs)

  -- Won: home from inside by its own stone (the party's), on record for all five.
  l = march()
  abroad(l) abroad(l, 36)
  for _, c in ipairs(l) do c.map, c.x, c.y = 1, 340, -4686 end
  over = { key = "dm", why = "the run is done", done = true, bosses = 7 }
  run(5)
  local d = deeds(l[1])
  d = d[#d]
  expect(d.kind == "march" and d.what == MINE and d.won == true and d.bosses == 7 and d.level == 21 and table.concat(d.with, " ") == "Bob Cid Dot Eve", "won and home: on record, with whom", d.kind .. " " .. tostring(d.with and table.concat(d.with, " ")))
  expect(l[1].used == 0 and l[1].memory.company.run == nil and boards.marchdm.ann.back, "no second stone, and the others may read of it")
  runs = {} for _, c in ipairs(l) do c.x, c.y = INN[1], INN[2] end
  run(9000)
  expect(#runs == 0, "won once: not again", #runs)

  -- Lost in Westfall: the stone is cooling, one is dead, one was restarted there.
  l = march()
  abroad(l)
  l[1].stone, l[2].dead = 1, true
  log_out(l[3]) run(20)
  local rec, chance = l[3].memory.lineage, l[3].inc["dungeon/chance"]
  log_in(l[3]) l[3].memory.lineage = rec enter(l[3]).marches = true
  over = { key = "dm", why = "three wipes", done = false, bosses = 2 }
  run(40)
  for i = 3, 5 do d = deeds(l[i]) d = d[#d] expect(l[i].used == 1 and l[i].map == 1 and d.kind == "march" and d.won == false and d.bosses == 2, l[i].name .. ": home by the stone, and lost is on record", l[i].used .. " " .. say(l[i])) end
  expect(l[2].memory.life.crowded == true and not l[1].memory.life.crowded, "the dead one is sent to the spirit healer, not back to its body")
  expect(l[1].map == 0 and l[1].work and l[1].memory.company.run and l[2].map == 0, "the stone cooling, or dead: not home, not idle, not forgotten")
  local read = l[1].file.company.run
  expect(read.across and read.ended.why == "three wipes", "how it ended is kept over a restart")
  l[1].stone, l[2].dead = 0, nil
  run(10)
  expect(l[1].used == 1 and l[1].map == 1 and l[2].used == 1 and deeds(l[2])[8].kind == "march", "ready again, and raised: home too", l[1].used .. " " .. l[2].used)
  runs, over = {}, nil
  for _, c in ipairs(l) do c.x, c.y = INN[1], INN[2] end
  run(9000)
  expect(#runs == 0, "lost: not again at this level", #runs)
  for _, c in ipairs(l) do c.level = 22 end
  run(3000, function() return #runs == 5 end)
  expect(#runs == 5, "but at the next", #runs)

  -- Given up while undressed on the way, with the real enemy_ground.lua: the gear first, then the stone.
  local function bared(case, also)
    l = march()
    abroad(l)
    local e, events = l[5], {}
    local gear = { { guid = "sword", name = "sword", slot = 15 }, { guid = "vest", name = "vest", slot = 4 } }
    for _, i in ipairs(gear) do i.worn, i.durability, i.max_durability = false, 50, 50 end
    e.wb.items = function() return gear end
    e.wb.equip = function(g) for _, i in ipairs(gear) do if i.guid == g then i.worn = true events[#events + 1] = g end end end
    e.wb.release = function() end
    local home = e.inc.travel.home
    e.inc.travel.home = function(o) events[#events + 1] = "stone" return home(o) end
    local k = e.wb.kept()
    k.enemy_ground = { to = { x = -11196, y = 258, z = 31 }, map = 0, stage = "bare", off = { { g = "sword", s = 15 }, { g = "vest", s = 4 } }, deaths = 0, won = {}, was = {}, spent = 0 }
    k.crossing = { key = "dm", word = "on" }
    e.wb.keep(k)
    over = { key = "dm", why = "a fault in the policy", done = false, bosses = 0 }
    if also then also(e, events) end
    run(20)
    expect(table.concat(events, " ") == "sword vest stone" and e.used == 1, case .. ": both pieces on, then one stone", table.concat(events, " "))
    expect(e.file.enemy_ground == nil and e.file.crossing == nil and e.memory.company.run == nil, "and nothing left on file")
  end
  bared("given up undressed on the way")
  bared("dead there", function(e, events)
    e.dead = true run(20)
    expect(#events == 0 and e.map == 0, "dead: nothing until raised", table.concat(events, " "))
    e.dead = nil
  end)
  bared("restarted while dressing", function(e, events)
    run(100, function() return #events == 1 end)
    local rec = e.memory.lineage
    log_out(e) run(20) log_in(e)
    e.memory.lineage = rec enter(e).marches = true
  end)

  -- A restart empties the board: who has won says so again.
  world() runs, over = {}, nil
  local w = marcher("Wim", 8, 0, 50)
  w.memory.lineage.rec.record.deeds = { { kind = "march", what = MINE, won = true } }
  local x = marcher("Xan", 8, 0, 60)
  x.memory.lineage.rec.record.deeds = { { kind = "march", what = MINE, won = false, level = 21 } }
  run(3)
  expect(boards.marchdm.wim.back and not boards.marchdm.xan, "a winner loaded anew: it says again that it can be done; a loser does not")

  -- Over before the ship was taken: nothing to tell.
  l = march()
  run(5)
  over = { key = "dm", why = "a standstill", done = false, bosses = 0 }
  run(10)
  expect(#deeds(l[1]) == 7 and l[1].memory.company.run == nil and l[1].used == 0, "given up on our own side: no march on record, no stone")
  expect(not enter(l[1]).keeps({ level = 21, quests = {} }, 36), "and the key keeps no quest")
end
-- One over the sea with quests to hand in (over_sea.lua) is called by nobody, and calls nobody.
do
  local function sailing(list)
    return deadmines(function(l) l[2].memory.over_sea = { list = list } end)
  end
  sailing(nil)
  expect(#runs == 5, "nothing to hand in over there: the five go", #runs)
  local l = sailing({ { id = 1 } })
  expect(#runs == 0 and not (l[2].memory.company and l[2].memory.company.co), "the warrior is over the sea: not called", #runs .. " " .. say(l[2]))
end
if bad > 0 then error(bad .. " wrong") end
