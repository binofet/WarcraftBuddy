-- tame_lesson.lua: the hunter's level 10 chain, from a policy that is not a
-- resident's. Against a stand-in world: a trainer who gives three rods, a
-- beast for each, a second trainer in the capital for the last word.
local real = {}
local function load(n) if real[n] == nil then real[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return real[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local CHAIN = { 6062, 6083, 6082, 6081 }
local ROD = { [6062] = { 901, "Dire Mottled Boar", 3099 }, [6083] = { 902, "Surf Crawler", 3107 }, [6082] = { 903, "Armored Scorpid", 3126 } }
local GIVER, CAPITAL = 3171, 3352
local PLACE = { [GIVER] = { 0, 0 }, [CAPITAL] = { 900, 0 }, [3099] = { 200, 0 }, [3107] = { 0, 300 }, [3126] = { -250, 0 } }
local BEASTNAME = { [3099] = "Dire Mottled Boar", [3107] = "Surf Crawler", [3126] = "Armored Scorpid" }

local function world(how)
  how = how or {}
  memory = how.memory or {}
  local w = { said = {}, x = how.x or 50, y = 0, log = {}, done = {}, book = {}, tick = 0, channel = nil, presses = {}, rod = nil, fought = 0, uses = 0 }
  for _, id in ipairs(how.done or {}) do w.done[id] = true end
  for _, n in ipairs(how.book or {}) do w.book[#w.book + 1] = { id = #w.book + 1, name = n } end
  for _, id in ipairs(how.log or {}) do w.log[#w.log + 1] = { id = id, complete = false, objectives = {} } if ROD[id] and not how.no_rod then w.rod = ROD[id] end end
  local dialog
  local function next_offer() for _, id in ipairs(CHAIN) do if not w.done[id] then for _, q in ipairs(w.log) do if q.id == id then return nil end end return id end end end
  local function entry_of(g) return tonumber(string.match(g, "^u(%d+)")) end
  local function learn(...) for _, n in ipairs({ ... }) do w.book[#w.book + 1] = { id = #w.book + 1, name = n } end end
  local inc = {
    class = { taming = function() return w.channel ~= nil end },
    combat = { fight = function() w.fought = w.fought + 1 w.foe = nil end, upkeep = function() return false end },
    ["world/travel"] = { to = function(o, p, within)
      if how.stuck then return "stuck" end
      local d = math.sqrt((p.x - w.x) ^ 2 + (p.y - w.y) ^ 2)
      if d <= within then return "there" end
      local step = math.min(d, 20)
      w.x, w.y = w.x + (p.x - w.x) / d * step, w.y + (p.y - w.y) / d * step
      return "going"
    end },
  }
  function include(n) if inc[n] then return inc[n] end error("include: " .. n .. " is not to be had from a dungeon policy") end
  wb = setmetatable({
    log = function(t) w.said[#w.said + 1] = t end, spellbook = function() w.reads = (w.reads or 0) + 1 return w.book end, spell_count = function() return #w.book end, mounted = function() return w.mounted or false end,
    dismount = function() w.mounted = false end,
    quest_givers = function(id)
      return { { kind = "creature", entry = GIVER }, { kind = "creature", entry = id == 6081 and CAPITAL or GIVER, ender = true } }
    end,
    spawns = function(e) local p = PLACE[e] if not p or how.nowhere then return {} end return { { x = p[1], y = p[2], z = 0 } } end,
    approach = function(g) local p = PLACE[entry_of(g)] w.x, w.y = p[1] - 2, p[2] end,
    quest_hello = function(g)
      local id = entry_of(g) == GIVER and next_offer() or nil
      local rows = {}
      if id and not how.offers_nothing then rows[1] = { id = id, on_offer = true, level = 10 } end
      rows[#rows + 1] = { id = 77, on_offer = true, level = 12 }        -- not of the chain
      dialog = { npc = g, quests = rows }
    end,
    dialog = function() return dialog end,
    quest_accept = function(g, id)
      dialog = nil w.log[#w.log + 1] = { id = id, complete = id == 6081, objectives = {} } w.rod = ROD[id]
      w.took = (w.took or "") .. id .. " "
    end,
    quest_turn_in = function(g, id)
      dialog = nil
      for i, q in ipairs(w.log) do if q.id == id and (q.complete or false) then table.remove(w.log, i) w.done[id] = true break end end
      if id == 6082 then learn("Tame Beast", "Call Pet", "Dismiss Pet") elseif id == 6081 and entry_of(g) == CAPITAL then learn("Feed Pet", "Revive Pet") end
    end,
    quest_drop = function(id) for i, q in ipairs(w.log) do if q.id == id then table.remove(w.log, i) w.rod = nil w.dropped = id break end end end,
    items = function() return w.rod and { { guid = "rod", entry = 1, name = "Taming Rod", use_spell = w.rod[1] } } or {} end,
    spell = function(id) for _, r in pairs(ROD) do if r[1] == id then return { name = "Tame " .. r[2] } end end end,
    use_item = function(_, g)
      w.uses = w.uses + 1
      if how.refuse then table.insert(w.presses, 1, { id = w.uses, spell = w.rod[1], stage = "failed", reason = how.refuse }) return true end
      if not w.mounted and w.rod[3] == entry_of(g) then w.channel = w.tick + 80 end
      return true
    end,
  }, { __index = function() return function() return nil end end })
  local file = "tame_lesson"
  real[file] = nil
  w.lesson = load(file)
  function w.obs()
    local units = {}
    for e, p in pairs(PLACE) do
      local d = math.sqrt((p[1] - w.x) ^ 2 + (p[2] - w.y) ^ 2)
      if d < 60 then units[#units + 1] = { guid = "u" .. e, entry = e, name = BEASTNAME[e] or "Trainer", x = p[1], y = p[2], z = 0, distance = d, hostile = false, dead = false, health = 100, max_health = 100, bearing = 0 } end
    end
    if w.foe then units[#units + 1] = { guid = "foe", entry = 5, name = "Kobold", x = w.x, y = w.y, z = 0, distance = 3, hostile = true, dead = false, targeting_me = true, health = 100, max_health = 100 } end
    return { guid = "me", class = how.class or 3, race = how.race or 8, level = how.level or 19, map = 1, x = w.x, y = w.y, z = 0, tick = w.tick, moving = false, in_combat = w.foe ~= nil,
             quests = w.log, units = units, presses = w.presses, errands = {}, objects = {}, party = {} }
  end
  function w.run(ticks, each)
    for _ = 1, ticks do
      w.tick = w.tick + 1
      if w.channel and w.tick >= w.channel then
        w.channel = nil
        for _, q in ipairs(w.log) do if ROD[q.id] == w.rod then q.complete = true end end
      end
      if each then each(w) end
      w.how, w.why = w.lesson.step(w.obs())
      if w.how ~= "going" then break end
    end
    return w.how, w.why
  end
  return w
end

do
  local w = world()
  expect(w.lesson.needs(w.obs()), "a troll hunter of 19 with none of the spells: needs it")
  local how, why = w.run(4000)
  expect(how == "done" and w.took == "6062 6083 6082 6081 ", "the whole chain: four quests, all five spells", tostring(how) .. " " .. tostring(why) .. " " .. tostring(w.took) .. table.concat(w.said, " | "))
  expect(w.uses == 3, "one rod for each beast", w.uses)
  expect(w.reads <= 3, "the spellbook read once, and again only when it grew", w.reads)
  expect(not w.lesson.needs(w.obs()), "and needs nothing more")
end
do
  local w = world()
  w.mounted = true
  local how = w.run(4000, function(x) if x.tick == 300 then x.foe = true end end)
  expect(how == "done" and w.fought == 1 and w.uses == 3, "mounted, and attacked on the way: down first, fought, on with it", tostring(how) .. " " .. w.fought .. " " .. w.uses)
end
do   -- Ardtok, 37: Tame Beast known, the last lesson not done.
  local w = world({ done = { 6062, 6083, 6082 }, book = { "Tame Beast", "Call Pet", "Dismiss Pet" } })
  local how = w.run(4000)
  expect(how == "done" and w.took == "6081 ", "Feed and Revive Pet lacking: the last quest only", tostring(how) .. " " .. tostring(w.took))
end
do
  local w = world({ log = { 6083 }, done = { 6062 } })
  local how = w.run(4000)
  expect(how == "done" and w.took == "6082 6081 ", "a step in the log already: carried on from there", tostring(how) .. " " .. tostring(w.took))
end
do
  local w = world({ log = { 6083 }, done = { 6062 }, no_rod = true })
  local how = w.run(4000)
  expect(how == "done" and w.dropped == 6083, "the rod lost: the quest dropped and taken again", tostring(how) .. " " .. tostring(w.dropped))
end
do
  local w = world({ refuse = 7 })
  local how, why = w.run(4000)
  expect(how == "no" and tostring(why):find("reason 7", 1, true) and w.uses == 3, "refused three times: no, and why", tostring(why) .. " " .. w.uses)
  local n = #w.said
  how, why = w.run(1)
  expect(how == "no" and tostring(why):find("reason 7", 1, true) and #w.said == n, "asked again: the same answer, nothing logged", tostring(why))
end
do
  local how, why = world({ offers_nothing = true }).run(4000)
  expect(how == "no" and why == "no quest of the chain is offered", "nothing offered: no, and why", tostring(why))
  how, why = world({ nowhere = true }).run(10)
  expect(how == "no" and tostring(why):find("on this map", 1, true), "the giver on another map: no", tostring(why))
  how, why = world({ stuck = true }).run(10)
  expect(how == "no" and tostring(why):find("no way", 1, true), "no way there: no", tostring(why))
  how = world({ class = 1 }).run(1) expect(how == "no", "a warrior: no", how)
  how = world({ level = 9 }).run(1) expect(how == "no", "level 9: no", how)
  how = world({ memory = { tame_lesson = { tried = 5, used = "x", off = "y", spent = {}, stuck = true } } }).run(4000)
  expect(how == "done", "remembered values of another shape: no error", how)
end
-- The two copies of the facts say the same.
do
  local lesson = world().lesson
  local chains = load("world/class_chains").hunter
  local wrong = {}
  for race, list in pairs(lesson.CHAINS) do
    local ends = {}
    for _, c in ipairs(chains) do if math.floor(c.races / 2 ^ (race - 1)) % 2 == 1 then ends[c.teach] = c.ends end end
    if ends[1579] ~= list[3] or ends[5300] ~= list[4] then wrong[#wrong + 1] = race .. ": " .. tostring(ends[1579]) .. " " .. tostring(ends[5300]) end
  end
  expect(#wrong == 0, "every race's third and last quest as in class_chains.lua", table.concat(wrong, ", "))
  local stub = { class = {}, errands = {}, travel = {} }
  function include(n) return stub[n] or {} end
  local quest = assert(loadfile(BRAINS .. "/world/quest.lua"))()
  local off = {}
  for name, entry in pairs(quest.TAMED) do if lesson.TAMED[name] ~= entry then off[#off + 1] = name end end
  for name, entry in pairs(lesson.TAMED) do if quest.TAMED[name] ~= entry then off[#off + 1] = name end end
  expect(#off == 0, "every beast as in quest.lua", table.concat(off, ", "))
end
if bad > 0 then error("failed: " .. bad) end
