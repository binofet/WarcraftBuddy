-- Professions, the part done in town: choosing, learning, tools. The gathering
-- itself is gather.lua's; errands.lua calls this when it has nothing to do.
--
--   local trades = include("trades")
--   trades.step(obs, reach)   -- true while on the way to a teacher or a tool
--   memory.trades = { want = { [skill line] = true }, keep = { [item entry] = true } }
--
-- A skill is in `want` once it is known and its tool is in the bags. `keep` is
-- never sold. First comes skinning: beasts are most of what we kill, it costs
-- coppers, and the leather is money.
--
-- Mining beside it, for some (M.mines, set by the newcomers' policies): the homebodies, one in five, by
-- their nature (days.likes), once copper grows where they are and a teacher is near. No long way for it,
-- and nobody whose two professions are taken or set. Whoever knows Mining and has lost the pick buys another.
-- The ore itself is Malfurion's: `want` tells it.
--
-- Beside it a craft (workshop.lua), any the game has, for whoever has a place free (M.picks, set by the policies of those who
-- live in the world): the one that fits it and that few have. And First Aid, which takes no place. Teachers are known by
-- the title under their name, and what they teach by their own list.
--
-- A character set to another path learns that instead, and no skinning, so
-- both profession slots stay free for it:
--   trades.input("trade alchemist")   -- Herbalism and Alchemy, first rank each
--   trades.input("trade none")        -- back to skinning
-- A craft by its name is taken up by order, and its first lesson fetched over the sea if need be (lessons_away.lua):
--   trades.input("trade jewelcrafting")
-- The setting is kept in wb.kept().trades.path, over a restart. Only the
-- first rank: artisan.lua (Malfurion) trains the rest, brews and sells.

local travel = include("travel")
local workshop = include("workshop")
local prize = include("prize")
local M = {}

-- The reference table knows who teaches a craft but not which one: the title under his name tells.
local CRAFTS = { { line = 393, spell = "Skinning", lesson = "Apprentice Skinner", tool = 7005, level = 5, title = "Skinning Trainer" } }
local MINING = { line = 186, spell = "Mining", lesson = "Apprentice Miner", tool = 2901, level = 5, title = "Mining Trainer" }
M.mines = false               -- may one of ours take it up
M.picks = false               -- may one of ours take up a craft
-- May one of ours sail for a craft's next rank by itself (lessons_away.lua, M.onward): the residents (resident.lua) and whom
-- "trade ranks on" names, kept over a restart; "trade ranks off" shuts it. True here opens it to all: once the first such
-- trip, watched, has gone well there and home again (Thrall, 27 Dec).
M.ranks = false
M.markets = false             -- may one of ours go to the auction house (errands.lua; residents do it by resident.lua)
-- A craft by its skill line. Its lessons are whatever its teacher has for us (lesson "*").
local FIRST_AID, STEP = 129, 44         -- a skill line; the effect of a spell that teaches a rank of a skill
local made_of = {}
local function craft_of(line)
  if not made_of[line] then
    local name = workshop.title(line)
    made_of[line] = { line = line, spell = name, lesson = "*", tool = workshop.TOOLS[line], level = 5, title = name .. " Trainer", exact = true }
  end
  return made_of[line]
end
-- Copper Vein, both kinds; "where they are": within 300 yd. Of 243 newcomers within 700 yd of a teacher
-- (26 Dec) 193 had one so near; those who had not stood in the cities.
local COPPER, AROUND = { 1731, 3763 }, 300
-- By skill line, and the trainer by the title under his name: a rank once
-- learned replaces the spell before it, so the name alone can mislead.
local HERBALISM = { line = 182, spell = "Herb Gathering", lesson = "Apprentice Herbalist", level = 5, title = "Herbalism" }
local ALCHEMY = { line = 171, spell = "Alchemy", lesson = "Apprentice Alchemist", level = 5, title = "Alchemy" }
local PATHS = { alchemist = { HERBALISM, ALCHEMY } }
local PROFESSION_TRAINER = 0x40
-- A first lesson of a path set by hand is worth one long walk: from Southshore
-- the nearest herbalist of the Alliance is 2,900 yd off and the nearest
-- alchemist 4,100, and Sorbel never set out (Malfurion, 25 Dec). As errands.lua's
-- training trip: up to 6,000 yd on our map, forty minutes, a failed one not
-- again for an hour; one given up within two minutes passes that teacher only,
-- up to three times. errands.lua sets the two questions; without them, no far way.
local NEAR, FAR, FAR_LONG, FAR_AGAIN, QUICK, QUICKS = 700, 6000, 9600, 14400, 480, 3
local AT_FIELD = 200           -- yards: mine.lua goes on by itself from here (its NEXT is 230)
M.free = nil                  -- function(obs) -> may we leave on a long walk now
M.open = nil                  -- function(obs, place) -> may we walk far to that place

-- The path set for this character, or nil (skinning).
-- Read from the kept file once a process and remembered: wb.kept() parses
-- the whole file on every call (1.3 ms for Zosdan's 43 KB), and this is asked
-- every fourth tick of a character with no errand (Thrall, 24 Dec: the
-- newcomers' processes each over a core). M.input is the only writer.
local path_read, path_now = false, nil
function M.path()
  if not path_read and wb.kept then
    local k = wb.kept()
    local p = type(k) == "table" and type(k.trades) == "table" and k.trades.path
    path_read, path_now = true, PATHS[p] and p or nil
  end
  return path_now
end

local SHARE = 0.2             -- of what may be spent, for goods at a time
local unarmoured, keep_materials, take_craft, buy_goods, budget, by_order, pays, pocket, find, to_field      -- below

-- The word given to this one by name, else what the policy says. Read once a process, as M.path.
local ranks_read, ranks_now = false, nil
local function sails()
  if not ranks_read and wb.kept then
    local k = wb.kept()
    local r = type(k) == "table" and type(k.trades) == "table" and k.trades.ranks
    ranks_read, ranks_now = true, (r == "on" or r == "off") and r or nil
  end
  if ranks_now then return ranks_now == "on" end
  return M.ranks
end
-- "trade alchemist", "trade none", "trade <a craft>" or "trade ranks on" / "off": true when the text was ours.
function M.input(text)
  if prize.input(text) then if type(memory.workshop) == "table" then memory.workshop.looked = nil end return true end
  local word = type(text) == "string" and text:match("^trade ranks (o[nf]+)$")
  if word == "on" or word == "off" then
    ranks_read, ranks_now = true, word
    if wb.keep and wb.kept then
      local k = wb.kept()
      if type(k) ~= "table" then k = {} end
      k.trades = type(k.trades) == "table" and k.trades or {}
      k.trades.ranks = word
      wb.keep(k)
    end
    wb.log("trade: over the sea for the next rank: " .. word)
    return true
  end
  local p = type(text) == "string" and text:match("^trade (%a+)$")
  for _, list in ipairs({ workshop.CRAFTS, workshop.FIELD }) do
    for line, name in pairs(p and not PATHS[p] and list or {}) do
      if string.lower(name) == p then return by_order(line, name) end
    end
  end
  if not p or not (PATHS[p] or p == "none") then return false end
  if not (wb.keep and wb.kept) then return false end
  local k = wb.kept() or {}
  k.trades = type(k.trades) == "table" and k.trades or {}
  k.trades.path = p ~= "none" and p or nil
  wb.keep(k)
  path_read, path_now = true, p ~= "none" and p or nil
  if memory.trades then memory.trades.job = nil end
  wb.log("trade: path " .. p)
  return true
end

-- A tool of any craft, the runed rods of an enchanter too: never for sale.
function M.tool(entry)
  for _, tool in pairs(workshop.TOOLS) do if tool == entry then return true end end
  return workshop.ONCE[entry] or false
end

local function has_line(line)
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if s.id == line then return true end
  end
end
local SPARE = 60              -- coppers left over once lesson and tool are paid
-- A first lesson is 10 coppers: it does not wait behind the savings for a
-- class lesson (24 Dec: Bardan saving 20900 for Cleave with 2231, Gildan
-- 19000 for Pummel with 15603, never set out; Gorfay, saving nothing, did).
local CHEAP = 100

-- The primary professions by skill line: two at most to a character.
local PRIMARY = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism",
                  [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting",
                  [393] = "Skinning", [755] = "Jewelcrafting", [773] = "Inscription" }

-- The professions held that leave no room for the rest of a path, or nil.
local function no_room(crafts)
  local mine, held, need, others = {}, 0, 0, {}
  for _, c in ipairs(crafts) do mine[c.line] = true end
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if PRIMARY[s.id] then
      held = held + 1
      if not mine[s.id] then others[#others + 1] = PRIMARY[s.id] end
    end
  end
  for _, c in ipairs(crafts) do
    if not has_line(c.line) then need = need + 1 end
  end
  if need > 0 and held + need > 2 then return others end
end

local function state()
  local t = memory.trades or {}
  memory.trades = t
  t.want, t.keep, t.later = t.want or {}, t.keep or {}, t.later or {}
  return t
end

local names, count = {}, -1
local function known(name)
  if wb.spell_count() ~= count then
    count, names = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do names[s.name] = true end
  end
  return names[name]
end

-- Is it a miner? Asked every fourth tick, so read again only when a spell came or went.
local miner, miner_count = false, -1
local function mines()
  if wb.spell_count() ~= miner_count then miner_count, miner = wb.spell_count(), has_line(MINING.line) or known(MINING.spell) or false end
  return miner
end

-- Would it take up Mining, here and now?
local function would_mine(obs)
  if not M.mines or not wb.object_spawns or not obs.guid or include("days").likes(obs.guid).name ~= "homebody" or no_room({ CRAFTS[1], MINING }) then return false end
  for _, kind in ipairs(COPPER) do
    local near = (wb.object_spawns(kind, 1) or {})[1]
    if near and near.distance <= AROUND then return true end
  end
  return false
end

-- The craft we took up: one we know, else what we chose, kept over a restart.
local chosen, chosen_read
local function my_craft()
  for line in pairs(workshop.skills()) do if PRIMARY[line] then return line end end
  for line in pairs(workshop.FIELD) do if has_line(line) then return line end end
  if not chosen_read and wb.kept then
    local k = wb.kept()
    local line = type(k) == "table" and type(k.trades) == "table" and tonumber(k.trades.craft)
    chosen_read, chosen = true, line and workshop.title(line) and line or nil
  end
  return chosen
end
local function take_up(line)
  chosen_read, chosen = true, line
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  k.trades = type(k.trades) == "table" and k.trades or {}
  k.trades.craft = line
  wb.keep(k)
end

-- One craft beside what we have, by order. `abroad`: its teacher may be over the sea.
function by_order(line, name)
  local mine = my_craft()
  local why = not M.picks and "no craft is taken up here" or M.path() and "set to another path" or has_line(line) and "known already" or
              mine and mine ~= line and has_line(mine) and "a craft already: " .. workshop.title(mine) or no_room({ craft_of(line) }) and "no free profession slot"
  wb.log("trade: " .. name .. " by order" .. (why and ": no, " .. why or ""))
  if why then return true end
  if not (wb.keep and wb.kept) then return false end
  take_up(line)
  state().abroad = line
  return true
end

-- The craft to be learnt over the sea (lessons_away.lua), or nil and why not now.
function M.abroad(obs)
  local line = type(memory.trades) == "table" and memory.trades.abroad
  if type(line) ~= "number" or has_line(line) then return nil end
  if not M.picks or my_craft() ~= line or no_room({ craft_of(line) }) then return nil, "no place for the craft" end
  if not pays(obs, CHEAP) then return nil, "too little money for the first lesson" end
  return line
end

-- The craft we have, when its next rank may be asked for: { line, value, max }. lessons_away.lua knows who teaches it over the sea.
function M.onward(obs)
  local line = not M.path() and M.picks and my_craft()
  local s, e = line and has_line(line) and workshop.skills()[line], memory.errands or {}
  if not s or e.broken or e.ragged or unarmoured(obs) or not M.due(obs, line) then return nil end
  local lesson = workshop.owes(line)
  if not lesson and not (sails() and workshop.idle(line)) then return nil end      -- who is ordered to make a thing may sail for it
  return { line = line, value = s.value, max = s.max, lesson = lesson }
end
-- No teacher of it on this map that a long walk may lead to, now or later.
function M.nobody(obs, line)
  if not M.open or not wb.services then return false end
  local best, passed, unknown = find(obs, craft_of(line), "learn", NEAR, FAR)
  return not best and not unknown and not (passed and state().later[passed.entry] and obs.tick < state().later[passed.entry])
end
function M.affords(obs, cost) return budget(obs) >= cost end
-- Over there: to the teacher p, by trades.step. "learnt", "busy" while a way of ours is on, or "going" as it sets out (again: may it).
-- max: come for the next rank, with the skill's ceiling at this; one visit that brought none is enough. first: none
-- made yet over there; then `due` is not asked, for with the flights paid and the price put by it finds the money short (Malfurion).
-- lesson: come for that one recipe.
function M.visit(obs, line, p, again, max, first, lesson)
  local t = state()
  if t.job then return "busy" end
  local got = has_line(line) and (not max or ((workshop.skills()[line] or {}).max or 0) > max)
  if lesson then got = workshop.knows(lesson) end
  if got then t.abroad = nil return "learnt" end
  if not again or (max or lesson) and not first and not M.due(obs, line) then return nil end
  local c = craft_of(line)
  t.job = { craft = c.spell, lesson = c.lesson, need = "learn", line = line, entry = p.entry, at = { entry = p.entry, map = p.map, x = p.x, y = p.y, z = p.z },
            since = obs.tick, far = true }
  wb.log(string.format("trade: learn for %s at %s, %.0f yd", c.spell, wb.creature_name(p.entry) or p.entry, travel.distance(obs, p)))
  return "going"
end

-- The crafts to see to this tick. An artisan's Mining is artisan.lua's.
local function own_crafts(obs, t)
  local on = type(memory.artisan) == "table" and memory.artisan.on
  if not on and (mines() or t.job and t.job.craft == MINING.spell or not t.job and obs.tick % 40 == 0 and would_mine(obs)) then return { CRAFTS[1], MINING } end
  t.want[MINING.line] = nil
  return CRAFTS
end
local function crafts(obs, t)
  local path = M.path()
  for line in pairs(workshop.FIELD) do t.want[line] = nil end
  if path then return PATHS[path] end
  local own = own_crafts(obs, t)
  if not M.picks or type(memory.artisan) == "table" and memory.artisan.on then return own end
  local list = {}
  for i, c in ipairs(own) do list[i] = c end
  local line = my_craft()
  if line and not no_room({ craft_of(line) }) then list[#list + 1] = craft_of(line) end
  list[#list + 1] = craft_of(FIRST_AID)
  return list
end

-- All we hold: obs.items stops at 64 things, and a skinner with more never
-- saw its knife, bought another and never skinned (Malfurion, 24 Dec: the same
-- in artisan.lua sent Nixwick for three picks). wb.items() has no limit.
local function carries(obs, entry)
  local all = obs.held or (wb.items and wb.items())      -- obs.held: one wb.items() a tick for every file
  if type(all) == "table" then obs.held = all end
  for _, item in ipairs(type(all) == "table" and all or obs.items or {}) do
    if item.entry == entry then return true end
  end
  return false
end

-- Once a process each: asked every two minutes for as long as it holds.
local function say_once(t, key, text)
  t.said = type(t.said) == "table" and t.said or {}
  if not t.said[key] then t.said[key] = true wb.log("trade: " .. text) end
end

local function put_off(obs, t, key, ticks, why)
  if why then wb.log("trade: " .. key .. " put off: " .. why) end
  if t.job and t.job.far then
    ticks = math.max(ticks, FAR_AGAIN)
    t.quick = obs.tick - t.job.since < QUICK and (t.quick or 0) + 1 or QUICKS
    if t.quick >= QUICKS then t.quick, t.far_later = nil, obs.tick + FAR_AGAIN end
  end
  t.later[key], t.job = obs.tick + ticks, nil
  return false
end

-- Died on a far way (errands.see): it ends, and no other for an hour.
function M.fell(obs)
  local t = state()
  wb.log(string.format("trade: died on the way to %s, %.0f yd short: not again for an hour", wb.creature_name(t.job.entry) or t.job.entry, travel.distance(obs, t.job.at)))
  t.job, t.quick, t.far_later = nil, nil, obs.tick + FAR_AGAIN
end

-- Sick or under half health: a far way waits, rest first (as the training trip).
local function unwell(obs)
  if obs.health and obs.health / math.max(obs.max_health or 1, 1) < 0.5 then return true end
  for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return true end end
  return false
end

-- The nearest teacher of a craft, or seller of its tool, worth the walk: within
-- reach, or with `far` as far as that where the way is open to us. Else nil, the
-- nearest passed over { entry, distance }, and whether some titles are still to come.
function find(obs, craft, need, reach, far, item)
  local best, least, passed, unknown
  local later = state().later
  local rows = need == "learn" and wb.services(PROFESSION_TRAINER, 0, 60) or need == "tool" and wb.sellers(item or craft.tool, 6) or {}
  for _, r in ipairs(rows) do
    local c = need == "learn" and wb.creature and wb.creature(r.entry)
    if need == "learn" and not c then unknown = true end
    -- A craft's own teacher, not a master of one branch of it ("Gnomish Engineering Trainer"), who takes no beginners.
    local right = need == "tool" or c and (craft.exact and c.subname == craft.title or not craft.exact and string.find(c.subname or "", craft.title, 1, true))
    if right and r.x then
      local d = travel.distance(obs, { x = r.x, y = r.y })
      local place = { entry = r.entry, map = obs.map, x = r.x, y = r.y, z = r.z }
      if not least or d < least then
        if not (later[r.entry] and obs.tick < later[r.entry]) and (d <= reach or far and d <= far and M.open(obs, place)) then
          best, least = place, d
          place.far = d > reach
        elseif not passed or d < passed.distance then
          passed = { entry = r.entry, distance = d }
        end
      end
    end
  end
  return best, passed, unknown
end

-- What may be spent on lessons and goods of a craft: errands.lua's purse, less the repair.
M.spare = nil                 -- function(obs) -> copper
function budget(obs) return (M.spare and M.spare(obs) or obs.money) - SPARE end
-- What it takes to begin a craft, a lesson as cheap as a first one (CHEAP) and the one tool: from all we have but the
-- repair, whatever we save for. Wyndan, 5 gold in hand and saving 60 for riding, was held back from a lesson of 9 copper
-- (27 Dec, 21:09), and no saver chose a craft at all. All else, dearer lessons and goods, waits behind the savings.
M.mending = nil               -- function(obs) -> copper: the repair due
function pocket(obs) return obs.money - (M.mending and M.mending(obs) or 0) - SPARE end
function pays(obs, cost) return prize.order() ~= nil and cost <= pocket(obs) or cost <= budget(obs) or cost <= CHEAP and cost <= pocket(obs) end

-- All that a craft's teacher has for us now: the rank first, then the cheapest.
local function lessons(obs, t, job, unit)
  if not job.asked or obs.tick - job.asked > 60 then
    job.asked, job.asks = obs.tick, (job.asks or 0) + 1
    if job.asks > 3 then return put_off(obs, t, job.entry, 14400, "no lesson to be had") end
    wb.trainer(unit.guid)
    return true
  end
  local list = wb.trainer_spells()
  if not list or list.npc ~= unit.guid or obs.tick - job.asked < 8 then return true end
  job.took = job.took or {}
  local best, rank, dear, level
  for _, s in ipairs(list.spells) do
    local key = tostring(s.spell)
    if s.state == "available" and not job.took[key] and not pays(obs, s.cost) and (not dear or s.cost < dear) then dear = s.cost end
    if s.state == "unavailable" and (s.level or 0) > obs.level and (not level or s.level < level) then level = s.level end
    if s.state == "available" and not job.took[key] and pays(obs, s.cost) then
      local f = wb.spell(s.spell)
      local step = false
      for _, e in ipairs(f and f.effects or {}) do if e == STEP then step = true end end
      if not best or step and not rank or step == rank and s.cost < best.cost then best, rank = s, step end
    end
  end
  if best then
    job.took[tostring(best.spell)], job.n, job.paid = true, (job.n or 0) + 1, (job.paid or 0) + best.cost
    wb.log(string.format("learning %s for %d", best.name or best.spell, best.cost))
    wb.learn(best.spell)
    job.asked, job.asks = nil, 0                            -- one lesson may open the next: the list anew
    return true
  end
  wb.log(string.format("trade: %d lessons of %s for %dc", job.n or 0, job.craft, job.paid or 0))
  if has_line(job.line) then workshop.signed(obs, job.line) end
  t.taught = type(t.taught) == "table" and t.taught or {}
  -- What would bring us back: more skill, the level the next lesson asks for, the money for the cheapest too dear.
  t.taught[tostring(job.line)] = { value = (workshop.skill(job.line) or {}).value or 0, level = level, dear = dear }
  if #list.spells == 0 then t.later[job.entry] = obs.tick + 14400 end
  t.later[job.craft], t.job, t.quick = obs.tick + (job.n and 480 or 14400), nil, nil
  return true
end

local function due(obs, t, line)
  local was = type(t.taught) == "table" and t.taught[tostring(line)]
  if type(was) ~= "table" then return true end
  return ((workshop.skill(line) or {}).value or 0) > (was.value or 0) or was.level and obs.level >= was.level or was.dear and budget(obs) >= was.dear or false
end
-- Back to the teacher of a craft before all we know is dull: he has something new every five to ten points. The best tailor
-- had 40 of 75 with the five patterns of its first hour, while he taught ten more (28 Dec).
local ON = 10
local function newer(t, line)
  local was = type(t.taught) == "table" and t.taught[tostring(line)]
  return type(was) == "table" and workshop.slow(line) and ((workshop.skill(line) or {}).value or 0) >= (was.value or 0) + ON
end
function M.due(obs, line) return due(obs, state(), line) end

local function learn(obs, t, job, unit)
  if job.lesson == "*" then return lessons(obs, t, job, unit) end
  local list = wb.trainer_spells()
  if not job.asked or obs.tick - job.asked > 60 then
    job.asked, job.asks = obs.tick, (job.asks or 0) + 1
    if job.asks > 3 then return put_off(obs, t, job.entry, 14400, "no lesson to be had") end
    wb.trainer(unit.guid)
    return true
  end
  if not list or list.npc ~= unit.guid or obs.tick - job.asked < 4 then return true end
  for _, s in ipairs(list.spells) do
    if s.state == "available" and s.cost <= obs.money and s.name == job.lesson then
      wb.log(string.format("learning %s for %d", s.name, s.cost))
      wb.learn(s.spell)
      job.asked = obs.tick
      return true
    end
  end
  return true
end

-- Not before the armour our class wears from 40 on: 13 of the 75 residents who could had not learnt it, nine for want of
-- money (Tirion, 27 Dec).
local ARMOUR = { [1] = "Plate Mail", [2] = "Plate Mail", [3] = "Mail", [7] = "Mail" }
function unarmoured(obs)
  local name = obs.level >= 40 and ARMOUR[obs.class or 0]
  return name and (wb.spell_count and wb.spell_count() or 0) > 0 and not known(name) or false
end

-- What our recipes go through is not sold on the way, while there is room; what we paid a vendor for, not at all while it
-- is of use (27 Dec: enchanters sold him the rod and the wood they had bought, and bought them again). And who goes to
-- the auction house takes other materials there, not to a vendor: of 25 lots in the first half hour none was a material.
local GEM = 3
function keep_materials(obs, t)
  local all, roomy, now = workshop.materials(obs, M.markets), (obs.free_slots or 0) > 4, {}
  t.paid = type(t.paid) == "table" and t.paid or {}
  -- Of what we broke up too, however full the bags: a vendor had the first three pigments twenty seconds after the milling.
  for item in pairs(workshop.bits()) do if all[tonumber(item)] then t.paid[tonumber(item)] = true end end
  for item in pairs(t.paid) do if not all[item] then t.paid[item] = nil end end
  for item in pairs(roomy and all or t.paid) do now[item] = true end
  local stock = {}
  if roomy and M.markets then
    for _, i in ipairs(obs.held or wb.items and wb.items() or obs.items or {}) do
      local f = not i.worn and not now[i.entry] and wb.item(i.entry)
      -- Gems are a class of their own: 108 newcomers held Tigerseye and none offered it (29 Dec).
      if f and (f.class == 7 or f.class == GEM) and (f.buy_price or 0) > (f.sell_price or 0) then stock[i.entry] = true end
    end
  end
  for item in pairs(type(t.stock) == "table" and t.stock or {}) do if not stock[item] and not now[item] then t.keep[item] = nil end end
  for item in pairs(stock) do t.keep[item] = true end
  t.stock = stock
  -- What is promised to a customer stays till it is posted (stuff.lua).
  for _, j in ipairs(type(memory.supply) == "table" and type(memory.supply.jobs) == "table" and memory.supply.jobs or {}) do now[j.entry] = true end
  for item in pairs(type(t.mats) == "table" and t.mats or {}) do if not now[item] and not stock[item] then t.keep[item] = nil end end
  for item in pairs(now) do t.keep[item] = true end
  t.mats = now
  for _, i in ipairs(obs.held or {}) do if M.tool(i.entry) and next(workshop.skills()) then t.keep[i.entry] = true end end
end

-- A craft for who has none and a place free.
function take_craft(obs, t, reach)
  if my_craft() or obs.level < 5 or type(memory.artisan) == "table" and memory.artisan.on then return end
  if t.chose and obs.tick >= t.chose and obs.tick - t.chose < 4800 then return end
  local list = {}
  for line in pairs(workshop.CRAFTS) do if PRIMARY[line] and not no_room({ CRAFTS[1], craft_of(line) }) then list[#list + 1] = craft_of(line) end end
  for line in pairs(workshop.FIELD) do if not no_room({ CRAFTS[1], craft_of(line) }) then list[#list + 1] = craft_of(line) end end
  if #list == 0 then t.chose = obs.tick return end
  local e = memory.errands or {}
  if e.broken or e.ragged or unarmoured(obs) or pocket(obs) < CHEAP then return end
  local free, unsure = M.free and M.open and M.free(obs), false
  table.sort(list, function(a, b) return a.line < b.line end)
  local craft = workshop.choose(obs, list, function(c, far)
    local f = c.tool and wb.item(c.tool)
    if f and (f.buy_price or 0) > pocket(obs) then return nil end
    local place, _, unknown = find(obs, c, "learn", math.max(reach or 0, NEAR), free and far)
    if unknown then unsure = true end
    return place and travel.distance(obs, place)
  end, known, FAR)
  if unsure then return end                                 -- titles still to come: the choice waits for all of them
  t.chose = obs.tick
  if craft then take_up(craft.line) workshop.signed(obs, craft.line) end
end

-- What goods may still cost: a fifth of what may be spent, once an hour. (27 Dec: with the fifth at every purchase, two
-- minutes apart, one bought 74 pieces of wood for 26 silver and another four of dust for 30.)
local function allowance(obs, t)
  if prize.order() then return math.max(pocket(obs), 0) end          -- what a prize takes comes before our savings
  local s = type(t.spent) == "table" and t.spent or nil
  if not s or not s.at or obs.tick < s.at or obs.tick - s.at >= 14400 then
    return math.floor(math.max(budget(obs), 0) * SHARE)
  end
  return math.min(s.left or 0, budget(obs))
end
local function spend(obs, t, copper)
  local left = allowance(obs, t)
  local s = type(t.spent) == "table" and t.spent.at and obs.tick >= t.spent.at and obs.tick - t.spent.at < 14400 and t.spent or { at = obs.tick }
  s.left, t.spent = left - copper, s
end

function M.allowance(obs) return allowance(obs, state()) end
-- got: { ["entry"] = true }, what came for it by post; kept as what a vendor sold us is.
function M.spend(obs, copper, got)
  local t = state()
  t.paid, t.keep = type(t.paid) == "table" and t.paid or {}, t.keep or {}
  for item in pairs(got or {}) do t.paid[tonumber(item)], t.keep[tonumber(item)] = true, true end
  return spend(obs, t, copper)
end

-- A beginner in Herbalism to where its plants grow (mine.lua picks them from there on): by the time one learns it, the
-- ground of its own level has none it could pick. Once an hour at most, and no farther than to a teacher.
function to_field(obs, t)
  if not t.want[HERBALISM.line] or not workshop.novice(HERBALISM.line) or not wb.object_spawns or not (M.free and M.open) then return end
  if t.later.field and obs.tick < t.later.field and t.later.field - obs.tick <= FAR_AGAIN or t.far_later and obs.tick < t.far_later then return end
  local e = memory.errands or {}
  if e.broken or e.ragged or (obs.free_slots or 0) < 3 or unwell(obs) or not M.free(obs) then return end
  local best, least, untold = nil, FAR, false
  local mine = include("mine")
  for entry in pairs(mine.FIRST) do
    -- Earthroot asks 15: one of skill 1 went to where it grew and found nothing to pick (28 Dec).
    local can = mine.can(entry)
    if can == nil then untold = true end
    for _, p in ipairs(can and wb.object_spawns(entry, 8) or {}) do
      local d = travel.distance(obs, { map = obs.map, x = p.x, y = p.y })
      if d < AT_FIELD then return end                        -- we are there
      if d < least and M.open(obs, { map = obs.map, x = p.x, y = p.y, z = p.z }) then best, least = p, d end
    end
  end
  if untold then return end
  t.later.field = obs.tick + FAR_AGAIN
  if not best then return end
  t.job = { craft = HERBALISM.title, lesson = "*", need = "field", line = HERBALISM.line, entry = 0, at = { map = obs.map, x = best.x, y = best.y, z = best.z }, since = obs.tick, far = true }
  wb.log(string.format("trade: to where the first plants grow, %.0f yd", least))
end

-- What a vendor near by has and the next piece wants.
function buy_goods(obs, t, reach)
  if t.goods and obs.tick >= t.goods and obs.tick - t.goods < 240 or (obs.free_slots or 0) < 2 then return end
  t.goods = obs.tick
  local g = workshop.lacks(obs, allowance(obs, t))
  if not g or t.later["goods " .. g.item] and obs.tick < t.later["goods " .. g.item] then return end
  local npc = find(obs, { spell = "goods" }, "tool", math.max(reach or 0, NEAR), nil, g.item)
  if not npc then t.later["goods " .. g.item] = obs.tick + 2400 return end
  t.job = { craft = "goods", need = "tool", item = g.item, count = g.count, entry = npc.entry, at = npc, since = obs.tick }
  wb.log(string.format("trade: for %d %s to %s", g.count, wb.item_name and wb.item_name(g.item) or g.item, wb.creature_name(npc.entry) or npc.entry))
end

function M.step(obs, reach)
  local t = state()
  if not wb.services or not wb.sellers then return false end
  -- Thrall (24 Dec): no free slot for the whole path is said once, and then
  -- no going round trainers; "trade none", or a slot unlearned, ends it.
  local path = M.path()
  if path then
    local full = no_room(PATHS[path])
    if full then
      if t.full ~= path then
        t.full = path
        wb.log(string.format("trade: no free profession slot for %s (holds %s): not learning it", path, table.concat(full, ", ")))
      end
      t.job = nil
      return false
    end
    t.full = nil
  end
  if M.picks and not path then
    workshop.sign(obs)
    if t.making or not t.job then
      t.making = workshop.step(obs) or nil
      if t.making then return true end
      if obs.tick % 40 == 0 then keep_materials(obs, t) end
      if not t.job and obs.tick % 40 == 0 then take_craft(obs, t, reach) buy_goods(obs, t, reach) end
      if not t.job and obs.tick % 40 == 0 then to_field(obs, t) end
    end
  end
  local list = crafts(obs, t)
  if t.job and t.job.item then list = { { spell = t.job.craft, line = 0, level = 1, goods = true } } end
  -- A way begun for a craft we no longer take up. Nothing below looks at it, and it held up every other: Elntok had set
  -- out for a teacher of Alchemy when Jewelcrafting was ordered, landed by the Exodar and went nowhere for 40 minutes
  -- (27 Dec, 18:14).
  if t.job then
    local ours = false
    for _, craft in ipairs(list) do ours = ours or craft.spell == t.job.craft end
    if not ours then
      wb.log("trade: " .. t.job.craft .. " is no craft of ours now: that way is left")
      t.job, t.quick = nil, nil
    end
  end
  for _, craft in ipairs(list) do
    local able = craft.goods or known(craft.spell) or has_line(craft.line)
    local tooled = not craft.tool or carries(obs, craft.tool)
    -- A craft that teaches us nothing more: back to a teacher, once he has something for us.
    -- A skinner or a miner at its ceiling too: all 1,650 and 282 of them stood in their first rank, and there was no
    -- medium leather, no tin and no silver for anybody (28 Dec).
    local more = able and tooled and due(obs, t, craft.line) and
                 (craft.lesson == "*" and (workshop.idle(craft.line) or newer(t, craft.line) or workshop.owes(craft.line)) or
                  craft.lesson ~= "*" and M.picks and not path and craft.tool ~= nil and workshop.full(craft.line)) or false
    if workshop.FIELD[craft.line] then t.want[craft.line] = able or nil end
    if craft.tool then
      t.want[craft.line] = able and tooled or nil
      if able or craft ~= MINING then t.keep[craft.tool] = true end
    end
    if t.job and t.job.craft == craft.spell and (not t.job.lesson and not t.job.item or t.job.need == "learn" and able and t.job.lesson ~= "*" or t.job.need == "tool" and tooled and not t.job.item) then t.job, t.quick = nil, nil end
    local job = t.job
    if not job and obs.tick % 40 == 0 and (more or not (able and tooled)) and obs.level >= craft.level then
      local e = memory.errands or {}
      local need = able and not more and "tool" or "learn"
      local f = craft.tool and wb.item(craft.tool)
      local price = f and f.buy_price or (craft.tool and 100 or 0)
      local cost = (tooled and 0 or price) + (able and 0 or 10)
      -- Repairs and the lessons of our class come first.
      local held = craft.exact and unarmoured(obs) and "the armour of our class to learn" or (e.broken or e.ragged) and "gear to mend" or obs.free_slots <= 0 and "no free bag slot" or
                   (craft.exact and pocket(obs) < cost or not craft.exact and obs.money < cost + SPARE + (cost > CHEAP and e.owed or 0)) and "too little money"
      if held then
        if path then say_once(t, held, craft.spell .. " waits: " .. held) end
      elseif not (t.later[craft.spell] and obs.tick < t.later[craft.spell]) then
        local far = (path or craft.exact and craft.line ~= FIRST_AID) and need == "learn" and M.free and M.open and not (t.far_later and obs.tick < t.far_later) and M.free(obs) and FAR or nil
        local npc, passed, unknown = find(obs, craft, need, math.max(reach or 0, NEAR), far)
        if npc then
          job = { craft = craft.spell, lesson = more and "*" or craft.lesson, need = need, line = craft.line, entry = npc.entry, at = npc, since = obs.tick, far = npc.far or nil }
          t.job = job
          wb.log(string.format("trade: %s for %s at %s%s", need, craft.spell, wb.creature_name(npc.entry) or npc.entry,
                               npc.far and string.format(", %.0f yd", travel.distance(obs, npc)) or ""))
        else
          t.later[craft.spell] = obs.tick + 480
          -- Said when the far way was looked at too, and every title was known.
          if far and not unknown then
            say_once(t, "none " .. craft.spell, string.format("no teacher of %s to go to; the nearest: %s", craft.spell,
              passed and string.format("%s, %.0f yd, not open to us or too far", wb.creature_name(passed.entry) or passed.entry, passed.distance) or "none known on this map"))
          end
        end
      end
    end
    if job and job.craft == craft.spell then
      if job.at.map ~= obs.map then t.job = nil return false end
      if job.far and unwell(obs) then return false end
      if job.need == "field" and travel.distance(obs, job.at) < AT_FIELD then
        wb.log(string.format("trade: where the first plants grow, %.0f min on the way", (obs.tick - job.since) / 240))
        t.job, t.quick = nil, nil
        return false
      end
      if obs.tick - job.since > (job.far and FAR_LONG or 2000) then return put_off(obs, t, job.entry, 4800, "took too long") end
      local unit
      for _, u in ipairs(job.need ~= "field" and obs.units or {}) do      -- no plant is a unit; a player's entry is 0 too
        if u.entry == job.entry and not u.dead then unit = u break end
      end
      if not unit or unit.distance > 4.5 then
        local how = travel.to(obs, unit or job.at, unit and 4 or 6)
        if how == "stuck" then return put_off(obs, t, job.entry, 4800, "cannot get there") end
        if how == "there" and not unit then return put_off(obs, t, job.entry, 14400, "nobody there") end
        if how == "there" then wb.approach(unit.guid, 3) end
        return true
      end
      if obs.moving then wb.stop() return true end
      if job.need == "learn" then return learn(obs, t, job, unit) end
      if not job.opened or obs.tick - job.opened > 60 then
        job.opened, job.opens = obs.tick, (job.opens or 0) + 1
        if job.opens > 3 then return put_off(obs, t, job.entry, 4800, "it is not sold") end
        wb.vendor(unit.guid)
        return true
      end
      local list = wb.vendor_items()
      if list and list.npc == unit.guid and not job.bought then
        for _, item in ipairs(list.items) do
          if job.item == item.entry then
            local stack = math.max(item.stack or 1, 1)
            local lots = math.ceil(job.count / stack)
            if (item.available or 0) > 0 and item.available < 1000 then lots = math.min(lots, item.available) end
            if (item.price or 0) > 0 then lots = math.min(lots, math.floor(allowance(obs, t) / item.price)) end
            if lots < 1 then return put_off(obs, t, "goods " .. job.item, 4800, "more than the purse bears") end
            wb.log(string.format("trade: buying %d %s for %d", lots * stack, item.name or item.entry, lots * (item.price or 0)))
            spend(obs, t, lots * (item.price or 0))
            t.paid = type(t.paid) == "table" and t.paid or {}
            t.paid[item.entry], t.keep[item.entry] = true, true
            job.bought, t.later["goods " .. job.item] = obs.tick, obs.tick + 480
            wb.buy(item.entry, lots)
            return true
          elseif not job.item and item.entry == craft.tool and (item.price or 0) <= obs.money then
            wb.log("buying the tool for " .. craft.spell .. " for " .. (item.price or 0))
            job.bought = obs.tick
            wb.buy(craft.tool, 1)
            return true
          end
        end
      end
      if job.item and job.bought and obs.tick - job.bought > 12 then t.job = nil return false end
      if job.bought and obs.tick - job.bought > 40 then return put_off(obs, t, job.entry, 4800, "the tool did not come") end
      return true
    end
  end
  return false
end

return M
