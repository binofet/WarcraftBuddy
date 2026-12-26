-- What quest.lua remembers changes no choice. Two of it walk through the same
-- made-up world, side by side: one as it is, the other loaded anew every tick,
-- so that it remembers nothing of its own. Names and records come late, new
-- kinds and drops are met, levels gained, partners come and go, there are deaths,
-- crowds, camps and closed ground: every tick both must choose the same goal.
-- With the global QUEST_REF set to the path of another quest.lua (by a file that
-- sets it and then runs this one): that one instead, an older one to compare with.
local REF = rawget(_G, "QUEST_REF")
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local rnd = math.random
local function chance(p) return rnd() < p end
local W, side, count, calm                       -- the world; whose turn; wb calls of each side
local function told(kind, id) return W.tick >= (W.late[kind .. id] or 0) end
local function near(list, n)
  local out = {}
  for _, p in ipairs(list or {}) do if p.map == W.map then out[#out + 1] = p end end
  table.sort(out, function(a, b) return (a.x - W.x) ^ 2 + (a.y - W.y) ^ 2 < (b.x - W.x) ^ 2 + (b.y - W.y) ^ 2 end)
  for i = #out, (n or 40) + 1, -1 do out[i] = nil end
  return out
end
local function tally(what) count[side][what] = (count[side][what] or 0) + 1 end
wb = setmetatable({ name = "Nensyn", log = function(s) local l = side == 1 and W.said1 or W.said2 l[#l + 1] = s end,
  quest = function(id)
    tally("quest")
    local r = W.records[id]
    if not r or not told("q", id) then return nil end
    return { title = r.title, level = r.level, objectives = r.objectives, needs = r.needs }
  end,
  creature = function(e) tally("creature") if W.creatures[e] and told("c", e) then return { quest_items = W.creatures[e] } end end,
  object = function(e) tally("object") if W.objects[e] and told("o", e) then return { quest_items = W.objects[e] } end end,
  item_name = function(i) if told("i", i) then return W.items[i] end end,
  item_sources = function(i) return W.sources[i] end,
  spawns = function(e, n) return near(W.spawns[e], n) end,
  object_spawns = function(e, n) return near(W.ospawns[e], n) end,
  quest_givers = function(id) return W.enders[id] end,
  quest_poi = function(id) return W.poi[id] end,
  items = function() return W.bag end,
  item = function() return nil end,
  spell_count = function() return 0 end, spellbook = function() return {} end,
  quest_drop = function() end, move_to = function() return true end, stop = function() end },
  { __index = function() return function() end end })
local NAMES = { "Defias Trapper", "Goretusk", "Young Fleshripper", "Riverpaw Gnoll", "Harvest Watcher", "Murloc Oracle", "Dust Devil", "Coyote", "Crab", "Rusty Golem" }
local function place(r) return { map = chance(0.93) and 0 or 1, x = W.x + rnd(-r, r), y = W.y + rnd(-r, r), z = rnd(0, 20) } end
local function world(seed)
  math.randomseed(seed)
  W = { tick = 1000, map = 0, x = rnd(-3000, 3000), y = rnd(-3000, 3000), level = rnd(12, 24), late = {}, records = {}, creatures = {}, objects = {}, items = {}, sources = {},
        spawns = {}, ospawns = {}, enders = {}, poi = {}, bag = {}, quests = {}, units = {}, party = {}, said1 = {}, said2 = {}, guid = 0 }
  for i = 1, 30 do W.items[500 + i] = NAMES[rnd(#NAMES)] .. " " .. (chance(0.5) and "Meat" or "Eye") end
  for e = 1, 60 do
    W.creatures[e] = chance(0.25) and { 500 + rnd(30) } or {}
    if chance(0.5) then W.spawns[e] = {} for i = 1, rnd(30) do W.spawns[e][i] = place(1700) end end
    if chance(0.3) then W.late["c" .. e] = 1000 + rnd(300) end
  end
  for e = 1, 30 do
    W.objects[e] = chance(0.6) and { 500 + rnd(30), 500 + rnd(30) } or {}
    if chance(0.6) then W.ospawns[e] = {} for i = 1, rnd(12) do W.ospawns[e][i] = place(1700) end end
    if chance(0.3) then W.late["o" .. e] = 1000 + rnd(300) end
  end
  for i = 501, 530 do if chance(0.3) then W.late["i" .. i] = 1000 + rnd(300) end if chance(0.25) then W.sources[i] = { { kind = "creature", entry = rnd(60), chance = 20 } } end end
  for id = 1, 9 do
    local q = { id = id, complete = chance(0.2), failed = false, objectives = {} }
    local needs = {}
    for i = 1, rnd(3) do
      local kind = ({ "creature", "item", "item", "gameobject" })[rnd(4)]
      local o = { kind = kind, id = kind == "item" and 500 + rnd(30) or kind == "creature" and rnd(80) or rnd(30), have = 0, need = rnd(3, 12), done = false }
      q.objectives[i] = o
      needs[i] = { kind = kind, target = o.id, text = kind == "creature" and chance(0.5) and NAMES[rnd(#NAMES)] .. " slain" or "" }
    end
    W.quests[id] = q
    W.records[id] = { title = "Q" .. id, level = W.level + rnd(-4, 2), needs = needs, objectives = "Bring what the " .. NAMES[rnd(#NAMES)] .. "s carry. Use the Rusty Whistle " .. (chance(0.2) and "4" or "") }
    if chance(0.3) then W.late["q" .. id] = 1000 + rnd(200) end
    if chance(0.7) then W.enders[id] = { { kind = "creature", entry = rnd(60), ender = true } } end
    if chance(0.4) then local p = place(2500) W.poi[id] = { { objective = chance(0.5) and -1 or 0, map = p.map, x = p.x, y = p.y, points = { place(1500), place(1500), place(1500) } } } end
  end
  for i = 1, 6 do W.bag[i] = { entry = 900 + i, name = i == 1 and "Rusty Whistle " .. rnd(8) or "Thing " .. i, count = 1, use_spell = chance(0.6) and 77 or nil } end
end
local function units()
  W.units = {}
  -- Now and then a camp, some of it about one of the places a quest points at.
  local camp, at = chance(0.4), nil
  if camp then
    local l = {}
    for _, all in ipairs({ W.spawns, W.ospawns }) do for e = 1, 60 do for _, p in ipairs(near(all[e], 1)) do l[#l + 1] = p end end end
    table.sort(l, function(a, b) return (a.x - W.x) ^ 2 + (a.y - W.y) ^ 2 < (b.x - W.x) ^ 2 + (b.y - W.y) ^ 2 end)
    at = l[rnd(math.min(#l, 6))]
  end
  for i = 1, camp and rnd(5, 9) or rnd(0, 14) do
    W.guid = W.guid + 1
    local e = rnd(60)
    local x, y = W.x + rnd(-60, 60), W.y + rnd(-60, 60)
    if at then x, y = at.x + rnd(-20, 20), at.y + rnd(-20, 20) end
    W.units[i] = { guid = "u" .. W.guid, entry = e, name = (W.tick >= 1000 + e * 3) and NAMES[e % #NAMES + 1] .. (e > 40 and " Elder" or "") or nil, level = W.level + rnd(-7, 3), x = x, y = y, z = 0,
      distance = math.sqrt((x - W.x) ^ 2 + (y - W.y) ^ 2), bearing = rnd() * 6 - 3, hostile = chance(0.7), dead = chance(0.15), is_player = chance(0.05), npc_flags = 0, health = 100, max_health = 100,
      dynamic_flags = 0, faction = rnd(3), quest_giver = chance(0.05), quest = "reward" }
  end
end
local function obs()
  local o = { tick = W.tick, time = W.tick / 4, map = W.map, x = W.x, y = W.y, z = 0, level = W.level, class = 5, race = 1, health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0,
    moving = W.moving, move_remaining = 50, units = W.units, objects = W.about or {}, party = W.party, items = W.bag, auras = {}, errands = {}, presses = {}, free_slots = 9, guid = "me", quests = {} }
  for i, q in ipairs(W.quests) do
    local c = { id = q.id, complete = q.complete, failed = false, objectives = {} }
    for k, ob in ipairs(q.objectives) do c.objectives[k] = { kind = ob.kind, id = ob.id, have = ob.have, need = ob.need, done = ob.done } end
    o.quests[i] = c
  end
  return o
end
local mine = {}
local function load_quest(path, inc)
  include = function(n)
    if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return inc[n]
  end
  local M = assert(loadfile(path))()
  M.far_work = true
  inc.quest = M
  return M
end
local HERE = BRAINS .. "/world/quest.lua"
local function run(seed, ticks)
  world(seed)
  local a, b = { mem = {}, inc = {} }, { mem = {}, inc = {} }
  a.M, b.M = load_quest(HERE, a.inc), load_quest(REF or HERE, b.inc)
  local differ, goals, seen = nil, 0, {}
  local answer = "going"
  local function on(s, n, f)
    memory, side = s.mem, n
    include = function(k) if s.inc[k] == nil then s.inc[k] = assert(loadfile(BRAINS .. "/world/" .. k .. ".lua") or loadfile(BRAINS .. "/" .. k .. ".lua"))() end return s.inc[k] end
    return f(s.M)
  end
  for _ = 1, ticks do
    W.tick = W.tick + 1
    if chance(0.3) then units() end
    if chance(0.05) then W.about = {} for i = 1, rnd(4) do W.about[i] = { entry = rnd(30), guid = "o" .. i, x = W.x, y = W.y, z = 0, distance = 5 } end end
    if chance(0.5) then W.x, W.y = W.x + rnd(-8, 8), W.y + rnd(-8, 8) end
    W.moving = chance(0.6)
    if chance(0.01) then W.level = W.level + 1 end
    if chance(0.02) then W.party = chance(0.5) and { { name = "Pal", in_view = true, distance = 10 } } or {} end
    if chance(0.02) then local q = W.quests[rnd(9)] local o = q.objectives[1] o.have = math.min(o.have + 1, o.need) o.done = o.have >= o.need or chance(0.3) if o.done and #q.objectives == 1 then q.complete = true end end
    local ev, p, i, e = rnd(), { x = W.x + rnd(-900, 900), y = W.y + rnd(-900, 900) }, 500 + rnd(30), rnd(60)
    local clear, got = chance(0.5), chance(0.1) and "stuck" or chance(0.1) and "there" or "going"
    if not REF then local M = load_quest(HERE, b.inc) b.M = M end
    local res = {}
    for n, s in ipairs({ a, b }) do
      res[n] = on(s, n, function(M)
        local o = obs()
        M.see(o)
        local q = memory.quest
        if ev < 0.02 then                                                        -- died twice about there
          q.falls = q.falls or {}
          q.falls[#q.falls + 1] = { map = W.map, x = p.x, y = p.y, level = W.level, times = 2 }
        elseif ev < 0.03 then q.mobbed = { map = W.map, x = p.x, y = p.y, tick = W.tick, till = W.tick + 60 }
        elseif ev < 0.05 then M.contest(o, p.x, p.y, 200, 80)
        elseif ev < 0.07 then q.crowds = q.crowds or {} q.crowds[#q.crowds + 1] = { map = W.map, x = p.x, y = p.y, till = W.tick + 100 }
        elseif ev < 0.09 then q.drops[i] = q.drops[i] or {} q.drops[i][e] = true
        elseif ev < 0.10 then q.fatal = q.fatal or {} q.fatal[e % 9 + 1] = { level = W.level, times = 2 }
        elseif ev < 0.11 then q.been, q.effort = {}, {} end
        if clear then q.goal, q.trip = nil, nil end
        local out = {}
        out[1] = tostring(M.round(o, function() return got end))
        local g = memory.quest.goal
        out[2] = g and table.concat({ g.key, tostring(g.x), tostring(g.y), tostring(g.z), tostring(g.complete), tostring(g.distant), tostring(g.trip) }, " ") or "none"
        for k = 1, 9 do local t = M.tool(o, o.quests[k]) out[#out + 1] = t and t.name or "-" end
        out[#out + 1] = tostring(M.work_far(o, e % 9 + 1))
        if REF then local l = {} for k in pairs(M.prey(o)) do l[#l + 1] = k end table.sort(l) out[#out + 1] = table.concat(l, ",") end
        return table.concat(out, " | ")
      end)
    end
    local g = a.mem.quest.goal
    if g then goals = goals + 1 seen[g.key] = true end
    if res[1] ~= res[2] then differ = string.format("seed %d tick %d: %s <> %s", seed, W.tick, res[1], res[2]) break end
  end
  if not differ and table.concat(W.said1, "\n") ~= table.concat(W.said2, "\n") and not table.concat(W.said1):find("lifts:", 1, true) then differ = "seed " .. seed .. ": what they say differs" end
  -- Everything told and nothing new: what is still asked in fifty ticks?
  W.late, W.units, W.about = {}, {}, {}
  for _, l in pairs(a.mem.quest.spots) do l.name = l.name or "Crab" end
  local function still() W.tick = W.tick + 1 on(a, 1, function(M) local o = obs() a.mem.quest.goal = nil M.round(o, function() return "going" end) for k = 1, 9 do M.tool(o, o.quests[k]) end end) end
  still()
  local c = count[1]
  local before = { c.creature, c.object, c.quest }
  for _ = 1, 50 do still() end
  calm.kinds, calm.quests = calm.kinds + c.creature - before[1] + c.object - before[2], math.max(calm.quests, c.quest - before[3])
  local kinds = 0
  for _ in pairs(seen) do kinds = kinds + 1 end do kinds = kinds + 1 end
  return differ, goals, kinds
end
count, calm = { {}, {} }, { kinds = 0, quests = 0 }
local differ, goals, kinds, worlds = nil, 0, 0, rawget(_G, "WORLDS") or 4
for seed = 1, worlds do
  local d, g, k = run(seed, 300)
  differ, goals, kinds = differ or d, goals + g, kinds + k
  if d then break end
end
expect(not differ, "the same goal, tool and answer every tick, in " .. worlds .. " worlds of 300 ticks", differ)
expect(goals > worlds * 100 and kinds > worlds * 10, "and goals there were, many different ones", goals .. " " .. kinds)
expect(calm.kinds == 0, "all known and nothing new: no creature and no thing asked after again", calm.kinds)
expect(calm.quests <= 50 * 9, "and each quest's record built once a tick at most", calm.quests)
if bad > 0 then error(bad .. " wrong") end
