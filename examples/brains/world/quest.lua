-- Choosing, doing and handing in quests, for either faction. It names no
-- quest: what to do comes from the quest log, whom to talk to from the marks
-- the server puts over quest givers, and where things are from the areas the
-- server marks on a quest's map, the spawn index, and what this character
-- has seen. With none of those it searches outward from the giver.
--
--   quest.see(obs)         every tick: remember who and what is where
--   quest.step(obs, go)    do the next thing; true when it used the tick
--   quest.keep(obs)        set of item entries that must not be sold
--   quest.prey(obs)        set of creature entries worth killing now
--   quest.target(obs)      the best such creature in view, or nil
--
-- `go(obs, place, within)` walks: "there", "going" or "stuck".
-- State is in memory.quest.

local M = {}
local class = include("class")
local has_errands, errands = pcall(include, "errands")
if not has_errands or type(errands) ~= "table" then errands = nil end

local CELL = 40            -- Exploring: the ground is remembered in squares of this many yards.
local LOG_FULL = 11        -- The observation shows twelve quests.
local TAPPED_BY_OTHER = 4

local function store()
  local q = memory.quest
  if not q then
    q = { from = {}, givers = {}, spots = {}, drops = {}, cells = {}, skip = {}, opened = {}, done = 0, wrong = {} }
    -- What outlives a restart (wb.keep): where creatures live and how strong,
    -- who gives quests, what drops what, where and on which quests we died.
    local k = wb.kept and (wb.kept() or {}).quest
    if k then
      q.spots, q.givers, q.drops = k.spots or q.spots, k.givers or q.givers, k.drops or q.drops
      q.falls, q.fatal, q.finished, q.beaten = k.falls, k.fatal, k.finished, k.beaten
      q.dread = k.dread
    end
    memory.quest = q
  end
  return q
end

local function apart(a, b)
  return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

local function here(obs)
  return { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
end

local function pending(obs, kind)
  for _, e in ipairs(obs.errands) do
    if e.stage == "sent" and (not kind or e.kind == kind) and e.age < 6 then return true end
  end
  return false
end

local function in_log(obs, id)
  for _, quest in ipairs(obs.quests) do
    if quest.id == id then return quest end
  end
end

-- ---------------------------------------------------------------- what is wanted

-- "Plainstrider Meat" and "Kill 8 Mottled Boars" both name their creature.
-- Until a drop has been seen, that is the best guess at who carries what.
-- Whole words only (a plural "s" allowed), or every "locate" has a cat in it.
-- The answer for a name and a text never changes: remembered by text, then name.
-- (With what each quest's places are asked every tick, "brain profile", 25 Dec.)
local worded, worded_texts = {}, 0
local function word_in(name, text)
  local of = worded[text]
  if not of then
    if worded_texts >= 128 then worded, worded_texts = {}, 0 end       -- texts of quests long done
    of, worded_texts = {}, worded_texts + 1
    worded[text] = of
  end
  local known = of[name]
  if known == nil then
    known = string.find(string.lower(text), "%f[%a]" .. string.gsub(string.lower(name), "%W", "%%%0") .. "s?%f[%A]") ~= nil
    of[name] = known
  end
  return known
end

-- A quest's record, built once a tick however many ask (each wb.quest makes
-- the whole table anew, 6 us: 24 to 40 a tick). Not to be written to.
local record_obs, record_tick, records
local function record_of(obs, id)
  if record_obs ~= obs or record_tick ~= obs.tick then record_obs, record_tick, records = obs, obs.tick, {} end
  local facts = records[id]
  if not facts then
    facts = wb.quest(id)
    records[id] = facts
  end
  return facts
end

-- The answer for a name and a text never changes: remembered by text, then name,
-- as word_in's is. Without it every ask cut the name's last word out anew and
-- walked word_in's two tables twice.
local named, named_texts = {}, 0
local function named_in(name, text)
  if not name or not text or #name < 4 then return false end
  local of = named[text]
  if not of then
    if named_texts >= 128 then named, named_texts = {}, 0 end        -- texts of quests long done
    of, named_texts = {}, named_texts + 1
    named[text] = of
  end
  local known = of[name]
  if known == nil then
    if word_in(name, text) then known = true
    else
      local last = string.match(name, "(%a+)$")            -- "Adult Plainstrider" -> "plainstrider"
      known = last ~= nil and #last > 4 and word_in(last, text) or false
    end
    of[name] = known
  end
  return known
end

local function unfinished_items(obs)
  local out = {}
  for _, quest in ipairs(obs.quests) do
    if not quest.complete and not quest.failed then
      for _, o in ipairs(quest.objectives) do
        if o.kind == "item" and not o.done then out[#out + 1] = { item = o.id, quest = quest.id } end
      end
    end
  end
  return out
end

-- An item whose carrier stands nowhere: he is called when others die, about
-- one time in thirty-three, and stands for five minutes at one place. So those
-- others are hunted around that place. Verog's Head (quest 851): 308 of ours
-- took the quest and 6 did it, for all went to his empty tent (25 Dec). By the
-- published scripts he is the only one of his kind up to level 60.
local CALLED = {
  [5023] = { map = 1, x = -1210.6, y = -2725.8, z = 106.8, within = 300, by = { 3274, 3275, 3397 } },
}
local function called(quest)
  for _, o in ipairs(quest.objectives or {}) do if o.kind == "item" and not o.done and CALLED[o.id] then return CALLED[o.id] end end
end

-- Where an item comes from, by the reference index when the harness has one.
local sources = {}
local function sources_of(item)
  if not wb.item_sources then return {} end
  if not sources[item] then
    sources[item] = {}
    local c = CALLED[item]
    for _, entry in ipairs(c and c.by or {}) do table.insert(sources[item], { kind = "creature", entry = entry, from = c }) end
    for _, s in ipairs(wb.item_sources(item) or {}) do
      -- Chance 0: one of a set, the odds not given.
      if (s.chance or 0) == 0 or s.chance >= 4 then table.insert(sources[item], s) end
    end
  end
  return sources[item]
end

-- The guess by name, for one creature kind and one needed item: asked once
-- and remembered. M.prey asks it for every kind we know of and every item
-- still needed, every tick: Zosdan, with 110 kinds and six items, made 640
-- wb.quest calls a tick (each builds the quest's whole table) and as many
-- lowerings and searches of the texts; that was 5.3 of its 7 ms a tick and
-- 84% of its Lua (Thrall's "brain profile", 24 Dec). The names and texts do
-- not change; they arrive a moment after they are first asked for, so only
-- an answer from all three is remembered.
-- Who gives or takes the quest is no carrier of what it wants, though the text names them: "Bring 12 Essential
-- Artificials to Klockmort Spannerspan". Newcomers with 288 (Menethil) and 2924 or 14111 (Ironforge) unfinished flew
-- between the two takers every seven to ten minutes (27 Dec, midnight to 04:17).
local function in_the_quest(entry, id)
  for _, who in ipairs(wb.quest_givers and wb.quest_givers(id) or {}) do
    if who.kind == "creature" and who.entry == entry then return true end
  end
  return false
end
local guessed, guessed_items = {}, 0
local guess_waits = false      -- a guess made without all its names: asked again (see M.prey)
local drops_seen = 0           -- counts what learn_drops adds, for M.prey
local function guess(entry, name, need)
  local by = guessed[need.item]
  if not by then
    if guessed_items >= 64 then guessed, guessed_items = {}, 0 end     -- items of quests long done
    by, guessed_items = {}, guessed_items + 1
    guessed[need.item] = by
  end
  local of = by[need.quest]
  if not of then of = {} by[need.quest] = of end
  local known = of[entry]
  if known ~= nil then return known end
  if in_the_quest(entry, need.quest) then of[entry] = false return false end
  local text = wb.quest(need.quest)
  local item = wb.item_name(need.item)
  local yes = (named_in(name, item) or named_in(name, text and text.objectives)) and true or false
  if name and item and text and text.objectives then of[entry] = yes else guess_waits = true end
  return yes
end

-- Whether a creature kind is known or thought to carry an item we still need.
local function carries(entry, name, items)
  local q = store()
  local facts = wb.creature and wb.creature(entry)
  if not facts then guess_waits = true end           -- not described yet: asked again
  for _, need in ipairs(items) do
    local seen = q.drops[need.item]
    if seen and seen[entry] then return true end
    for _, id in ipairs(facts and facts.quest_items or {}) do
      if id == need.item then return true end
    end
    if not seen and not (facts and facts.quest_items and #facts.quest_items > 0) then
      if guess(entry, name, need) then return true end
    end
  end
  return false
end

-- Of all the kinds in `all` (entry -> what we know), those `judge` says yes to,
-- in the order pairs() gives them. judge(entry, value) -> yes or no, and
-- whether that is final: it is not while something it rests on has not come
-- from the server. Only such a one is asked again; the rest when a kind is
-- added. All else an answer rests on belongs into `key`. So this is what judging them all each time gives.
-- Only for what does not change with us: never level, party, deaths or crowds.
local picked, picked_n = {}, 0
local function picks(key, all, judge)
  local n = 0
  for _ in pairs(all) do n = n + 1 end
  local p = picked[key]
  if not (p and p.all == all and p.n == n) then
    if not p then
      if picked_n >= 128 then picked, picked_n = {}, 0 end             -- quests long done
      picked_n = picked_n + 1
    end
    p = { all = all, n = n, rows = {} }
    for entry in pairs(all) do p.rows[#p.rows + 1] = { entry = entry } end
    picked[key] = p
    p.open = true
  end
  if p.open then
    local rows, out = {}, {}
    p.open = false
    for _, row in ipairs(p.rows) do
      local yes = row.yes
      if not row.final then
        yes, row.final = judge(row.entry, all[row.entry])
        row.yes = yes
        if not row.final then p.open = true end
      end
      if yes then out[#out + 1] = row.entry end
      if yes or not row.final then rows[#rows + 1] = row end            -- a final no is not looked at again
    end
    p.rows, p.out = rows, out
  end
  return p.out
end

local carriers                 -- M.prey's last answer on who carries what, and what it rested on
function M.prey(obs)
  local kinds = {}
  for _, quest in ipairs(obs.quests) do
    if not quest.complete and not quest.failed and not M.tool(obs, quest) then
      for _, o in ipairs(quest.objectives) do
        -- One to be healed or blessed for the quest is no prey.
        local spell = o.kind == "creature" and not o.done and M.trick(quest, o)
        local help = spell and wb.spell(spell.id)
        if o.kind == "creature" and not o.done and not (help and (help.range_friend or 0) > 0) then kinds[o.id] = true end
      end
    end
  end
  local items = unfinished_items(obs)
  if #items > 0 then
    -- Who carries the items still needed is worked out when something it
    -- rests on changes, not every tick: the items needed, the kinds we know
    -- of, a drop seen. (After the guess by name was remembered, this walk of
    -- every kind times every item, a wb.creature call each, was still 36% of
    -- Zosdan's and Goldan's samples: Thrall's profile, 24 Dec.) While a name
    -- or a creature's facts have not come, it is worked out every ten seconds.
    local spots, n = store().spots, 0
    for _ in pairs(spots) do n = n + 1 end
    local sig = {}
    for i, need in ipairs(items) do sig[i] = need.quest .. ":" .. need.item end
    sig = table.concat(sig, " ")
    local c = carriers
    if not (c and c.spots == spots and c.n == n and c.drops == drops_seen and c.sig == sig and
            (not c.till or (obs.tick < c.till and obs.tick >= c.till - 40))) then
      guess_waits = false
      local set = {}
      for entry, list in pairs(spots) do
        if carries(entry, list.name, items) then set[entry] = true end
      end
      for _, need in ipairs(items) do
        for _, s in ipairs(sources_of(need.item)) do
          if s.kind == "creature" then set[s.entry] = true end
        end
      end
      -- Something not yet described: good for ten seconds, then asked again.
      c = { spots = spots, n = n, drops = drops_seen, sig = sig, set = set, till = guess_waits and obs.tick + 40 or nil }
      carriers = c
    end
    for entry in pairs(c.set) do kinds[entry] = true end
  end
  return kinds
end

-- Whether we are on the way to hand something in, or have nothing to do in the
-- field: the time for errands.
function M.in_town(obs)
  local goal = store().goal
  if goal then return goal.complete end
  return #obs.quests == 0
end

-- Everything held: wb.items() has no limit; obs.items stops at 64 (Thrall,
-- 24 Dec: Nixwick could not find the pick it carried). Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  -- One wb.items a tick for the whole policy (Muradin, #647: each file's
  -- own holdings() called it, four times a tick at about 100 us): the first
  -- to ask leaves the list on the observation and the others take it.
  if obs.held then return obs.held end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  obs.held = holdings_list
  return holdings_list
end
M.holdings = holdings   -- for dev/brain-checks/held_shared.lua

function M.keep(obs)
  local keep = {}
  for _, quest in ipairs(obs.quests) do
    for _, o in ipairs(quest.objectives) do
      if o.kind == "item" then keep[o.id] = true end
    end
  end
  -- Facts kept by class.lua: asked of the client for all 47 things held, every tick,
  -- this was nearly every wb.item call of a newcomer (26 Dec: 32 to 48 a tick, 3 us each).
  for _, item in ipairs(holdings(obs)) do
    local facts = class.item(item.entry)
    if facts and facts.class == 12 then keep[item.entry] = true end   -- quest items
  end
  -- A warrior's one shield, for a dungeon (company.lua): with a two-hander in hand it betters nothing.
  local company = memory.company
  if type(company) == "table" and company.shield then keep[company.shield] = true end
  return keep
end

-- ---------------------------------------------------------------- walking up to something

-- Walks up to a unit or an object: "there", "going", or "no" when there is no
-- way to it or it takes over forty seconds. One target at a time.
-- A spot of our own beside a quest giver or other service creature, by our
-- name: 300 newcomers on one point by each giver (23 Dec scale test) became a
-- ring. Nil for creatures that offer nothing and for objects.
local function beside(thing, reach)
  if not thing.npc_flags or thing.npc_flags == 0 or not thing.x or reach < 3 then return nil end
  local h = 0
  for i = 1, #(wb.name or "") do h = (h * 31 + string.byte(wb.name, i)) % 3600 end
  local a, r = h / 3600 * 2 * math.pi, 1.5 + (h % 7) / 6 * (math.min(reach, 6) - 3)
  return thing.x + r * math.cos(a), thing.y + r * math.sin(a)
end
M.beside = beside

local function up_to(obs, thing, reach)
  local q = store()
  local sx, sy = beside(thing, reach)
  if thing.distance <= reach then
    -- Within reach: on to our own spot for at most five seconds, then here will do.
    if sx and q.toward == thing.guid and obs.tick - (q.inside_at or obs.tick) < 20 and
       math.sqrt((obs.x - sx) ^ 2 + (obs.y - sy) ^ 2) > 1 then
      q.inside_at = q.inside_at or obs.tick
      if not obs.moving and not wb.move_to(sx, sy, thing.z) then q.inside_at = -999 end
      return "going"
    end
    q.toward, q.inside_at = nil, nil
    if not obs.moving then return "there" end
    wb.stop()
    return "going"
  end
  q.inside_at = nil
  if q.toward ~= thing.guid or obs.tick - q.toward_seen > 40 then
    q.toward, q.toward_at, q.refused = thing.guid, obs.tick, 0
  end
  q.toward_seen = obs.tick
  local ok, why = true, nil
  if not obs.moving then
    -- Our spot first; refused, or not in reach after fifteen seconds: straight to it.
    local spot = sx and q.refused == 0 and obs.tick - q.toward_at < 60
    if spot then ok, why = wb.move_to(sx, sy, thing.z) end
    if not spot or not ok then ok, why = wb.approach(thing.guid, reach - 1) end
  end
  if not ok and not (why and string.find(why, "planning", 1, true)) then q.refused = q.refused + 1 end
  if q.refused >= 8 or obs.tick - q.toward_at > 160 then
    q.toward = nil
    return "no"
  end
  return "going"
end

-- ---------------------------------------------------------------- what is where

local function remember(list, place, limit, gap)
  for _, p in ipairs(list) do
    if p.map == place.map and apart(p, place) < gap then return p end
  end
  if #list >= limit then table.remove(list, 1) end
  list[#list + 1] = place
  return place
end

-- Which creature gave a quest item: the count went up just after its corpse was opened.
local function learn_drops(obs, q)
  local loot = obs.loot
  if not loot or loot.stage ~= "done" or loot.id == q.last_loot then return end
  q.last_loot = loot.id
  local entry = q.corpses and q.corpses[loot.guid]
  for _, need in ipairs(unfinished_items(obs)) do
    local have = 0
    for _, item in ipairs(holdings(obs)) do
      if item.entry == need.item then have = have + item.count end
    end
    q.held = q.held or {}
    if entry and have > (q.held[need.item] or 0) then
      q.drops[need.item] = q.drops[need.item] or {}
      if not q.drops[need.item][entry] then drops_seen = drops_seen + 1 end
      q.drops[need.item][entry] = true
    end
    q.held[need.item] = have
  end
end

function M.see(obs)
  local q = store()
  if obs.tick % 4 ~= 0 then return end          -- Once a second is enough.
  -- We see sixty yards around us, so the squares beside ours are looked at too.
  local cx, cy = math.floor(obs.x / CELL), math.floor(obs.y / CELL)
  for i = -1, 1 do
    for j = -1, 1 do q.cells[obs.map .. ":" .. (cx + i) .. ":" .. (cy + j)] = obs.tick end
  end
  -- A quest already in the log when we first look (a new Lua state) was taken
  -- we know not where: the starting area for the young, else about here.
  for _, quest in ipairs(obs.quests) do
    if not q.from[quest.id] then
      local home = M.home and M.home[obs.race]
      q.from[quest.id] = home and home.map == obs.map and obs.level < 6 and home or here(obs)
    end
  end
  learn_drops(obs, q)
  q.things = q.things or {}
  for _, object in ipairs(obs.objects) do q.things[object.entry] = true end
  q.corpses = {}
  for _, unit in ipairs(obs.units) do
    -- A player's pet or guardian (unit flag 0x8, or a pet's guid) says nothing of where its kind lives, nor how strong it is
    -- there. From an enemy's boar Valmir (54) took the boars of level 1 in the Valley of Trials for its hunting ground, and
    -- flew for them from Gadgetzan to Ratchet and back twenty times (28 Dec, 01:39 to 03:05). Of 1,799 kept files 1,702
    -- held such kinds, 25,147 of 274,354 (03:08).
    if not unit.is_player and unit.entry ~= 0 and math.floor((unit.unit_flags or 0) / 8) % 2 == 0 and string.sub(tostring(unit.guid), 1, 4) ~= "f140" then
      if unit.dead then
        q.corpses[unit.guid] = unit.entry
      else
        local spots = q.spots[unit.entry]
        if not spots then
          spots = {}
          q.spots[unit.entry] = spots
        end
        spots.name = spots.name or unit.name
        if unit.hostile then spots.level, spots.wild = unit.level, true end
        remember(spots, { map = obs.map, x = unit.x, y = unit.y, z = unit.z }, 12, 30)
      end
      if unit.quest_giver then
        q.givers[unit.entry] = { map = obs.map, x = unit.x, y = unit.y, z = unit.z, mark = unit.quest or "none",
                                 name = unit.name }
      end
    end
  end
end

-- ---------------------------------------------------------------- talking

-- How good an item is for this character: the errands module knows, else a guess from its numbers.
local function worth(obs, entry)
  if errands and errands.score then return errands.score(entry, obs) or 0 end
  local facts = wb.item(entry)
  if not facts then return 0 end
  return (facts.item_level or 0) + (facts.dps or 0) * 3 + (facts.armor or 0) / 20 + (facts.sell_price or 0) / 1000
end

local function pick_reward(obs, id)
  local best, score = 0, -1
  local facts = wb.quest(id)
  for i, choice in ipairs(facts and facts.choices or {}) do
    local s = worth(obs, choice.item)
    if s > score then best, score = i - 1, s end
  end
  return best
end

local function accept(obs, npc, id)
  local q = store()
  wb.log("taking quest " .. id)
  wb.quest_accept(npc, id)
  q.from[id] = here(obs)
  q.taken = q.taken or {}
  q.taken[id] = obs.tick
  q.asked = q.asked or {}
  q.asked[id] = (q.asked[id] or 0) + 1
end

local function turn_in(obs, npc, id)
  local q = store()
  q.offers = q.offers or {}
  local key = npc .. ":" .. id
  q.offers[key] = (q.offers[key] or 0) + 1
  if q.offers[key] > 3 then                     -- It will not take it: come back in twenty minutes.
    q.skip[npc], q.offers[key] = obs.tick + 4800, nil
    -- An object's skip is for its offers; a hand-in to it is tried in spite of
    -- it (talk). Guxzin handed quest 8768 to a present under the tree 221
    -- times in 40 minutes, the server silent each time (25 Dec).
    q.no_take = q.no_take or {}
    q.no_take[npc] = obs.tick + 4800
    wb.log("quest " .. id .. " is not taken here")
    return false
  end
  wb.log("handing in quest " .. id)
  wb.quest_turn_in(npc, id, pick_reward(obs, id))
  q.handing = { id = id, tick = obs.tick }
  return true
end

-- Places the paths do not reach: Thunder Bluff's top, above its lifts. Open
-- where lifts carry us (lifts.lua), else a quest handed in only there is not worth taking.
local OUT_OF_REACH = { { map = 1, x1 = -1500, x2 = -950, y1 = -350, y2 = 350, z = 80 } }
local function out_of_reach(map, p)
  for _, box in ipairs(OUT_OF_REACH) do
    if map == box.map and p.x > box.x1 and p.x < box.x2 and p.y > box.y1 and p.y < box.y2 and (p.z or 0) > box.z then
      return not include("lifts").ride_them()
    end
  end
  return false
end
local function ends_aloft(id)
  local any, all = false, true
  for _, who in ipairs(wb.quest_givers and wb.quest_givers(id) or {}) do
    if who.ender then
      for _, p in ipairs((who.kind == "object" and wb.object_spawns or wb.spawns)(who.entry, 4) or {}) do
        any = true
        if not out_of_reach(1, p) then all = false end
      end
    end
  end
  return any and all
end

-- Class quests (Thrall, 23 Dec: none of the 18 resident warriors had
-- Defensive Stance, the level-10 quest; shamans no totems, druids no Bear
-- Form, paladins no Redemption, 8 hunters no Tame Beast). A quest taken from
-- one of our class's trainers, or from the ender of one such, is a class
-- quest: taken whatever its level, never grey, never dropped for room. The
-- trainer shows a low quest as "low level" (status 2), not as an offer: it is
-- talked to all the same.
local trainers = {}        -- map -> { entry -> true }, our class's trainers there
local function class_trainer(obs, entry)
  if not entry or not wb.services then return false end
  local key = obs.map .. ":" .. tostring(obs.class)
  local set = trainers[key]
  if not set then
    set = {}
    for _, npc in ipairs(wb.services(0x20, obs.class or 0) or {}) do set[npc.entry] = true end
    trainers[key] = set
  end
  return set[entry] == true
end

-- Whether this giver hands out our class's quests: one of our trainers, or
-- the ender of a class quest of ours (the chain goes on from it).
local function class_giver(obs, unit)
  if not unit or not unit.entry then return false end
  if class_trainer(obs, unit.entry) then return true end
  local q = store()
  return q.class_enders ~= nil and q.class_enders[unit.entry] == true
end
M.class_giver = class_giver

local function class_quest(id)
  local q = store()
  return q.classq ~= nil and q.classq[id] == true
end
M.class_quest = class_quest

-- A giver a class trip goes to (class_trip.lua): its offers are class quests.
function M.class_giver_add(entry)
  local q = store()
  q.class_enders = q.class_enders or {}
  q.class_enders[entry] = true
end
local function mark_class(id)
  local q = store()
  q.classq = q.classq or {}
  if q.classq[id] then return end
  q.classq[id] = true
  q.class_enders = q.class_enders or {}
  for _, who in ipairs(wb.quest_givers and wb.quest_givers(id) or {}) do
    if who.ender and who.kind == "creature" then q.class_enders[who.entry] = true end
  end
  wb.log("quest " .. id .. " is a class quest")
end

-- Dropped for where its work lay, not for being too hard: an hour, no more.
local function put_back(obs, id)
  local put = type(store().put_back) == "table" and store().put_back[id]
  return type(put) == "number" and obs.tick >= put and obs.tick - put < 14400
end
M.put_back = put_back      -- for quest_places.lua: nobody goes back for what it will not take

-- All the work of these lies in the cave under Blackfathom's ruins, and the walking map has no way down there. By our own
-- logs to 27 Dec, 20:40: 6563 taken 764 times and 1275 32 times, neither ever handed in; 88 of ours were told 631 times of
-- 22 places there that no way leads to them, and ran to and fro on the roof from one to the next (47 bouts of turning about
-- in the hour from 19:35, of 87). Until the gap at Blackfathom's door is
-- mended (bfd in dungeon/instances.lua): from the door, in the same cave, a whole way leads to three of four sapphires looked
-- up, from outside to none (Rexxar, 27 Dec). Who mends it takes the two off. What a dungeon five keeps is another matter.
M.NO_WAY = { [6563] = true, [1275] = true }
local function no_way(obs, id) return M.NO_WAY[id] == true and not include("company").keeps(obs, id) end

local function acceptable(obs, id, level, cls, held)       -- held: all it asks for is in our bags
  local q = store()
  if not held and no_way(obs, id) then return false end
  if cls then
    -- Whatever its level and wherever its work: what it teaches is ours.
    if in_log(obs, id) or #obs.quests >= LOG_FULL then return false end
    if q.asked and (q.asked[id] or 0) >= 3 then return false end
    return not (level and level > obs.level + 3)
  end
  if obs.map == 1 and ends_aloft(id) then return false end
  if in_log(obs, id) or #obs.quests >= LOG_FULL then return false end
  if q.asked and (q.asked[id] or 0) >= 3 then return false end    -- It keeps saying no.
  if q.dropped and q.dropped[id] and obs.level < q.dropped[id] + 3 then return false end
  if put_back(obs, id) then return false end
  if level and level > 0 and level <= obs.level - 6 then return false end     -- Grey: next to nothing.
  if level and level > obs.level + 3 then return false end
  -- Work all over 1,500 yd off: make_room would drop it within the minute
  -- (eighteen taken and dropped in hw's hour to 14:07, 23 Dec).
  if not held and M.work_far and M.work_far(obs, id) then
    q.far_said = q.far_said or {}
    if not q.far_said[id] then q.far_said[id] = true wb.log("not taking quest " .. id .. ": its work lies too far off") end
    return false
  end
  return true
end

M.acceptable = acceptable    -- for dev/brain-checks/no_way_down.lua

-- One quest giver, one step a tick: walk up, greet, do one thing, greet again.
local function talk_to(obs, unit)
  local q = store()
  local walked = up_to(obs, unit, 4)
  if walked ~= "there" then
    q.greeted = nil
    if walked == "no" then
      -- Come back later: in five minutes, and each time after that three times
      -- as long, to an hour. Nalpak stands on a ledge at the Wailing Caverns:
      -- 34 stood under it at once, many with a quest to hand in (25 Dec).
      q.talk_vain = q.talk_vain or {}
      local v = q.talk_vain[unit.guid]
      if not v or obs.tick < v.tick or obs.tick - v.tick > 28800 then v = { n = 0 } end
      q.skip[unit.guid] = obs.tick + math.min(1200 * 3 ^ v.n, 14400)
      q.talk_vain[unit.guid] = { n = math.min(v.n + 1, 5), tick = obs.tick }
      -- (A thing's skip is for its offers only: talk.)
      if unit.object then q.no_take = q.no_take or {} q.no_take[unit.guid] = q.skip[unit.guid] end
    end
    -- "Going" without a step for fifteen seconds: up on a ledge we cannot climb
    -- (Dunfay stood 40% of a window under Ebru and Nalpak at the Wailing Caverns).
    local pin = q.talk_pin
    -- Only while we ask for it: after a fight or a meal between, it begins anew.
    if walked ~= "going" or obs.moving or include("lifts").waits(obs) or not pin or pin.guid ~= unit.guid or obs.tick - (pin.seen or 0) > 4 then
      q.talk_pin = { guid = unit.guid, tick = obs.tick, seen = obs.tick }
    elseif obs.tick - pin.tick > 60 then
      wb.log("cannot reach " .. (unit.name or "a quest giver") .. " to talk: later")
      q.skip[unit.guid], q.talk_pin = obs.tick + 2400, nil
      return false
    else pin.seen = obs.tick end
    return walked == "going"
  end
  if q.talk_vain then q.talk_vain[unit.guid] = nil end
  if pending(obs) then return true end
  local dialog = wb.dialog()
  if q.greeted ~= unit.guid or not dialog or dialog.npc ~= unit.guid then
    q.hellos = q.greeted == unit.guid and (q.hellos or 0) + 1 or 0
    if q.hellos > 1 then
      -- Opened twice and no word of it, but we know what it takes: handed in
      -- outright. The Old Lion Statue (quest 94) answers no opening and took the
      -- quest at once when it was handed in by hand (Elnfay, aw, 25 Dec).
      if unit.object and unit.takes then
        if q.handing and q.handing.id == unit.takes and obs.tick - q.handing.tick < 20 then return true end
        q.greeted = nil
        if turn_in(obs, unit.guid, unit.takes) then return true end
        q.no_take = q.no_take or {}
        q.no_take[unit.guid] = obs.tick + 4800            -- three times in vain: twenty minutes, for a hand-in too
        return false
      end
      q.skip[unit.guid], q.greeted = obs.tick + 4800, nil        -- It does not answer.
      return false
    end
    -- An object that takes quests (a console, a crate, a boat) is opened, not
    -- greeted: the server answers a greeting from creatures only, and Dunbel
    -- and Dunsyn stood at the Control Console four times with 894 done, the
    -- console skipped as one that "does not answer" (hw, 24 Dec).
    if unit.object then wb.use_object(unit.guid) else wb.quest_hello(unit.guid) end
    q.greeted = unit.guid
    return true
  end
  q.greeted = nil
  if dialog.reward then
    return turn_in(obs, unit.guid, dialog.reward)
  end
  for _, row in ipairs(dialog.quests) do
    local mine = in_log(obs, row.id)
    if mine and mine.complete and not (q.handing and q.handing.id == row.id and obs.tick - q.handing.tick < 20) then
      return turn_in(obs, unit.guid, row.id)
    end
  end
  local cls = class_giver(obs, unit)
  if dialog.offered and acceptable(obs, dialog.offered, nil, cls) then
    if cls then mark_class(dialog.offered) end
    accept(obs, unit.guid, dialog.offered)
    return true
  end
  for _, row in ipairs(dialog.quests) do
    if row.on_offer and acceptable(obs, row.id, row.level, cls) then
      if cls then mark_class(row.id) end
      accept(obs, unit.guid, row.id)
      return true
    end
  end
  -- Nothing for us after all: ten minutes. It stays marked for offers we
  -- turn down (dropped, grey, too high), and two minutes brought us back to
  -- greet it again and again (quest/talk was the largest idle in hw, 23 Dec).
  q.skip[unit.guid] = obs.tick + 2400
  q.nothing = q.nothing or {}
  if not q.nothing[unit.guid] then
    q.nothing[unit.guid] = true
    wb.log("nothing for us at " .. (unit.name or "a quest giver") .. ": ten minutes")
  end
  return false
end

-- Boards, posters and graves that give or take quests carry no mark we are
-- shown; what they are for is looked up.
local boards = {}
local function board_has(obs, entry)
  local q = store()
  local list = boards[entry]
  if not list then
    list = wb.quests_of and wb.quests_of(entry, "object") or {}
    boards[entry] = list
  end
  -- A hand-in first, whatever order the rows come in: the Control Console
  -- starts 900 and 901 and ends 894, and "offer" came first, so 894 was
  -- never handed in (hw, 23 Dec: three trips there, nothing handed in).
  local offer
  for _, row in ipairs(list) do
    local mine = in_log(obs, row.quest)
    if row.ender and mine and mine.complete then return "reward", row.quest end
    if not offer and not row.ender and not mine and not (q.finished and q.finished[row.quest]) and #obs.quests < LOG_FULL then
      local facts = wb.quest(row.quest)
      if facts and facts.level <= obs.level + 3 then offer = "offer" end
    end
  end
  return offer
end
M.board_has = board_has   -- for dev/brain-checks/board.lua

M.talk_to = function(obs, unit) return talk_to(obs, unit) end   -- for class_trip.lua

local sunk
local function sunken()
  if not sunk then
    local ok, found = pcall(include, "sunken")
    sunk = ok and type(found) == "table" and found or include("world/sunken")
  end
  return sunk
end
-- From life.lua, before all else of the living: true while on the way up from such a dive.
function M.surface(obs)
  local d = store().sunk
  if d == nil then return false end
  local wanted, refused = false, type(d) == "table" and (store().no_take or {})[d.guid]
  if type(d) == "table" and not (refused and obs.tick < refused) then
    for _, object in ipairs(obs.objects) do
      if object.guid == d.guid and board_has(obs, object.entry) == "reward" then wanted = true end
    end
    for _, unit in ipairs(obs.units) do
      if unit.guid == d.guid and unit.quest == "reward" then wanted = true end       -- (class_trip.lua's: 9501's taker)
    end
    local trip = type(memory.class_trip) == "table" and memory.class_trip.trip         -- its place, before it is in sight
    if type(trip) == "table" and trip.handin and trip.entry and d.guid == "place:" .. trip.entry then
      for _, quest in ipairs(obs.quests) do if quest.id == trip.handin and quest.complete then wanted = true end end
    end
  end
  return sunken().up(obs, wanted)
end

local function talk(obs)
  local q = store()
  local best
  for _, object in ipairs(obs.objects) do
    local skip = q.skip[object.guid]
    if object.type == 2 and object.distance < 60 then
      local what, takes = board_has(obs, object.entry)
      local refused = q.no_take and q.no_take[object.guid]
      -- Skipped after an offer that came to nothing; a hand-in is still tried.
      if what and not (skip and obs.tick < skip and what ~= "reward") and not (what == "reward" and refused and obs.tick < refused) then
        -- The client's distance to a thing leaves its height out: 248 was pressed 3,709 times, most of them 20 yd under
        -- it, and the server, which measures in space, never answered (26 Dec).
        local up = object.z and obs.z and object.z - obs.z or 0
        -- Under water: down to it once we are over it (sunken.lua); till then the walk goes on.
        local deep = what == "reward" and up < 0 and sunken().depth(object)
        local how = deep and sunken().down(obs, object)
        if how == "going" then return true end
        if how == "no" then
          q.no_take = q.no_take or {}
          q.no_take[object.guid] = obs.tick + 4800
        end
        if not deep or how == "there" then
          best = { guid = object.guid, distance = math.sqrt(object.distance ^ 2 + up ^ 2), quest = what, takes = takes, object = true, name = object.name } break
        end
      end
    end
  end
  for _, unit in ipairs(obs.units) do
    local skip = q.skip[unit.guid]
    local marked = unit.quest == "reward" or (unit.quest == "offer" and #obs.quests < LOG_FULL) or
                   (unit.quest_status == 2 and #obs.quests < LOG_FULL and not unit.hostile and class_giver(obs, unit))
    if marked and not unit.hostile and not (skip and obs.tick < skip) then
      if not best or (unit.quest == "reward" and best.quest ~= "reward") then best = unit end
    end
  end
  return best ~= nil and talk_to(obs, best)
end

M.talk = talk   -- for dev/brain-checks/board.lua

-- ---------------------------------------------------------------- doing

-- Things lying about that the server marks as usable for one of our quests.
local function gather(obs)
  local q = store()
  local last = obs.presses[1]
  if q.opening and obs.tick - q.opening < 40 and last and (last.stage == "sent" or last.stage == "started") then return true end
  for _, object in ipairs(obs.objects) do
    local tried = q.opened[object.guid]
    q.kinds = q.kinds or {}
    local kind = q.kinds[object.entry]
    if object.marked and object.ready and object.type ~= 2 and not (tried and obs.tick < tried) and
       not (kind and kind.till and obs.tick < kind.till) and obs.free_slots > 0 and not memory.bags_full then
      local walked = up_to(obs, object, 4)
      if walked == "no" then
        q.opened[object.guid] = obs.tick + 2400
        return false
      elseif walked == "there" then
        -- From the saddle the server refuses it (64), and three of those left it for twenty minutes: Zagdan by the
        -- mausoleum of quest 1819, 29 Dec 2026, refused twice riding, let in at once on foot.
        if wb.mounted and wb.mounted() then wb.dismount() return true end
        -- Three tries that the server never answers or that leave it as it was: twenty minutes without.
        q.opens = q.opens or {}
        q.opens[object.guid] = (q.opens[object.guid] or 0) + 1
        if q.opens[object.guid] > 3 then
          q.opened[object.guid], q.opens[object.guid] = obs.tick + 4800, nil
          wb.log("leaving an object that gives nothing: " .. (object.name or object.entry))
          -- Two of a kind that gave nothing: that kind is not for us now.
          q.kinds[object.entry] = q.kinds[object.entry] or { n = 0 }
          local k = q.kinds[object.entry]
          k.n = k.n + 1
          if k.n >= 2 then k.till, k.n = obs.tick + 4800, 0 end
          return false
        end
        wb.use_object(object.guid)
        q.opening = obs.tick
        q.opened[object.guid] = obs.tick + 60
      end
      return true
    end
  end
  return false
end

M.gather = function(obs) return gather(obs) end   -- for class_trip.lua

-- Whether a creature can be fought at all, and is not a fight we would lose.
-- The highest level worth pulling. Who loses to a single creature takes one level
-- less each time (at most to two below its own), and three wins give one back.
function M.reach(obs)
  local beaten = math.ceil(store().beaten or 0)
  if beaten <= 0 then return obs.level + (memory.genes and memory.genes.reach or 3) end      -- an heir's own number (genes.lua), else 3
  return math.max(obs.level + 1 - math.min(beaten, 3), 1)      -- (nothing is under level 1: beaten twice there, it had nothing left to win against)
end

-- Whether a creature's people are friends of ours: asked once a faction in five
-- minutes (reputation moves slowly), since fair() is asked for every unit.
local kinfolk = {}
local function townsfolk(obs, unit)
  if unit.hostile or not unit.faction or not rawget(wb, "friendly") then return false end
  local k = kinfolk[unit.faction]
  if not k or obs.tick < k.at or obs.tick - k.at > 1200 then
    k = { at = obs.tick, yes = wb.friendly(unit.faction) and true or false }
    kinfolk[unit.faction] = k
  end
  return k.yes
end

function M.fair(obs, unit)
  if unit.dead or unit.is_player or unit.npc_flags ~= 0 then return false end
  -- A player's pet or guardian (unit flag 0x8, player controlled) is no wild creature: to take one on is to begin it with
  -- its owner, by a town's guards too (likely, not proven, for eight deaths by Gadgetzan's bruisers from 23:13, 26 Dec);
  -- one of our own side was chosen and dropped again some 71,000 times in the logs at hand. On us it is fought as ever.
  if math.floor(unit.unit_flags / 8) % 2 == 1 or string.sub(tostring(unit.guid), 1, 4) == "f140" then return false end
  -- Not our own townspeople: without an errand of theirs they looked like any
  -- lone creature. Elnsyn (20) took on Hargin Mundar in Menethil, and each such
  -- one held it up to half a minute, by the givers it had come for (25 Dec).
  if townsfolk(obs, unit) then return false end
  if math.floor(unit.unit_flags / 2) % 2 == 1 or math.floor(unit.unit_flags / 256) % 2 == 1 then return false end
  -- Another's kill, unless it is ours too (flag 8). One standing about unhurt
  -- with the flag still on pays nothing either, but its replacement will: see choose().
  local flags = unit.dynamic_flags
  if flags % 8 >= TAPPED_BY_OTHER and flags % 16 < 8 and (unit.health < unit.max_health or unit.target) then return false end
  if unit.level > M.reach(obs) then return false end
  local kind = wb.creature and wb.creature(unit.entry)
  if kind and (kind.type == 8 or (kind.rank > 0 and kind.rank <= 4 and unit.level > obs.level - 5)) then return false end
  local wrong = store().wrong[unit.guid]
  return not (wrong and obs.tick < wrong) and not class.avoided(obs, unit.guid)
end

-- How much of a fight a creature is: one of our own level is 1.
local function weight(obs, unit)
  return math.max(1 + 0.25 * (unit.level - obs.level), 0.2)
end

-- How much fight we can take on: cloth less than mail, with friends near more.
local CLOTH = { [5] = true, [8] = true, [9] = true }
local function company(obs)
  for _, m in ipairs(obs.party) do
    if m.in_view and not m.dead and (m.distance or 99) < 60 then return true end
  end
  return false
end

-- A partner for work that is not for one alone: beside us (company) when it is taken up, and from then on until none of
-- the party is in view. With one line for both, work that lay past it was taken up and dropped by turns: two steps
-- towards it the partner was 60 yards off and the work closed, two steps back and it was open again. Of 306 bouts of
-- turning about on the spot between a quest's place and other work from noon to 17:44 on 27 Dec, 284 were in a party.
local function partnered(obs)
  local q = store()
  local with = company(obs)
  if not with and q.partnered == true then
    for _, m in ipairs(obs.party) do with = with or m.in_view == true and not m.dead end
  end
  q.partnered = with or nil
  return with
end

-- What we have learned of ourselves at this level: lower for each fight lost to
-- one or two, higher for each one won. See M.fought.
local function nerve(obs)
  local q = store()
  if q.nerve_level ~= obs.level then
    -- An heir begins with its own number, a timid one timid; anybody else with 1. A new level forgets losses up to that number.
    local own = memory.genes and memory.genes.nerve
    q.nerve, q.nerve_level = math.max(q.nerve or own or 1, own or 0.9), obs.level
  end
  return q.nerve
end

function M.fought(obs, won, foes)
  if not won and type(memory.enemy_ground) == "table" then return end      -- meant to be killed there: see M.fell
  local now = nerve(obs)
  local q = store()
  q.won, q.lost = (q.won or 0) + (won and 1 or 0), (q.lost or 0) + (won and 0 or 1)      -- (for its record: lineage.lua)
  if won then
    q.beaten = math.max((q.beaten or 0) - 0.34, 0)
  elseif foes == 1 then
    q.beaten = math.min(math.ceil(q.beaten or 0) + 1, 3)
    wb.log("beaten by a single one: pulling up to level " .. M.reach(obs))
  end
  -- An heir may begin above or below these ends (genes.lua): a win never lowers it, a loss never raises it.
  if won then store().nerve = math.max(now, math.min(now + 0.02, 1.15))
  elseif foes <= 2 then store().nerve = math.min(now, math.max(now * (memory.genes and memory.genes.wary or 0.88), 0.65)) end
end

local function in_gear()
  local gear = memory.errands or {}
  return gear.broken and 0.6 or gear.ragged and 0.7 or 1      -- A broken weapon hits like a fist.
end

-- Whole and alone, not even the weakest that still gives experience (the highest grey level is known: M.graze). In cloth
-- at level 1 a nerve under 0.67, else under 0.53: a creature of its own level counts 1 (weight), and none is weaker.
-- For first_walk.lua.
function M.dares_nothing(obs)
  local low = math.max(obs.level > 5 and obs.level - 4 - math.floor(obs.level / 10) or 1, 1)
  return (CLOTH[obs.class] and 1.5 or 1.9) * in_gear() * nerve(obs) < weight(obs, { level = low })
end

local function strength(obs)
  local can = CLOTH[obs.class] and 1.5 or 1.9
  for _, m in ipairs(obs.party) do
    if m.in_view and not m.dead and (m.distance or 99) < 30 then can = can + 1.2 end
  end
  local fit = obs.health / math.max(obs.max_health, 1)
  if obs.power_type == 0 then fit = math.min(fit, 0.4 + obs.power / math.max(obs.max_power, 1)) end
  can = can * in_gear()
  can = can * nerve(obs)
  -- Resurrection Sickness: three quarters of everything gone for minutes. Only
  -- what is far below us (Elnbel died two minutes after its healer).
  for _, a in ipairs(obs.auras or {}) do
    if a.spell == 15007 then can = can * 0.3 break end
  end
  can = can * (0.4 + 0.6 * fit)
  return can, can / nerve(obs)               -- second: with a nerve of 1, which everybody but an heir begins with
end

-- An heir passes over a creature it would have taken on with a nerve of 1: kept apart, so
-- that a life that refuses its fights shows whether it was born so or a rule of ours holds
-- it (the owner, 26 Dec: let genes decide). By its gene, when it would have refused with
-- the nerve it was born with too; else by its lost fights. Each creature is counted once;
-- one line for each kind of it at each level.
local function said_no(obs, unit, load, can, usual)
  local own = memory.genes and memory.genes.nerve
  if not own then return end
  local q = store()
  local no = q.no or { gene = 0, losses = 0, seen = {}, told = {} }
  q.no = no
  if no.seen[unit.guid] then return end
  no.seen[unit.guid] = true
  local why = load > usual * own and "gene" or "losses"
  no[why] = no[why] + 1
  local key = obs.level .. ":" .. unit.entry .. ":" .. why
  if no.told[key] then return end
  no.told[key] = true
  wb.log(string.format("passes over %s (%d): %.2f is more than the %.2f it dares, by %s (nerve %.2f, born with %.2f; with 1 it would dare %.2f)", unit.name or unit.entry, unit.level, load, can,
    why == "gene" and "its gene" or "its lost fights", nerve(obs), own, usual))
end

-- A place where we died twice at this level (see M.fell).
local DANGER = 90
local function danger() return memory.genes and memory.genes.danger or DANGER end      -- an heir's own number (genes.lua)
-- Ground where players killed us twice: nothing there for a while, not a
-- fight, a quest goal or a place to work (life.lua: Duntok died to players
-- nine times in an hour round Tarren Mill, the town closed but its quests
-- still worked, 24 Dec).
local function contested(obs, place)
  local list = store().contested
  if type(list) ~= "table" then return false end
  for i = #list, 1, -1 do
    local c = list[i]
    if type(c) ~= "table" or not c.till or obs.tick >= c.till or obs.tick < c.till - 14400 then
      table.remove(list, i)
    elseif c.map == obs.map and place.x and math.abs(place.x - c.x) < c.r and math.abs(place.y - c.y) < c.r then
      return true
    end
  end
  return false
end
M.contested = contested
function M.contest(obs, x, y, r, ticks)
  local q = store()
  q.contested = type(q.contested) == "table" and q.contested or {}
  q.contested[#q.contested + 1] = { map = obs.map, x = x, y = y, r = r, till = obs.tick + ticks }
end

-- This map's closed ground is open again: for one who found no way out of it (life.lua, no_way_out).
function M.reopen_contested(obs)
  local list = store().contested
  for i = #(type(list) == "table" and list or {}), 1, -1 do
    if type(list[i]) ~= "table" or list[i].map == obs.map then table.remove(list, i) end
  end
end

-- Where we fell twice at this level, or among three or more just now: the
-- part of `deadly` that is about creatures, not players' closed ground.
local function fallen(obs, place, within)
  for _, f in ipairs(store().falls or {}) do
    if f.times >= 2 and obs.level <= f.level and f.map == obs.map and apart(f, place) < (within or danger()) then return true end
  end
  -- Killed among three or more: fifteen minutes away, unless a partner is with us.
  local m = store().mobbed
  -- A camp reaches further than one spot: 150 yd (Dundan, 26, died again at
  -- Bael'dun 33 yd from a spot closed 14 minutes before, its goal 111 yd off).
  if m and obs.tick < m.till and obs.tick >= m.tick and m.map == obs.map and apart(m, place) < math.max(within or danger(), 150) and
     not partnered(obs) then return true end
  return false
end
M.fallen = fallen
local function deadly(obs, place, within)
  return contested(obs, place) or fallen(obs, place, within)
end

M.deadly = deadly

-- A rogue alone takes nothing beside which another stands that would come along. By the newcomers' own count (kept files, 28
-- Dec, 06:00) it loses one fight in 8, the other classes one in 14 to 29, and dies 1.6 times an hour, the others 0.4 to 1.0
-- (levels 10 to 29); of its deaths after a pull of its own two in five were to two or more at once. On trial: `half` is
-- those of an odd guid, to be held against the others in the same hours; an heir always, there are too few to halve.
M.LONE = "half"
local LONE = { [4] = true }
local function lone(obs)
  if not LONE[obs.class] or company(obs) then return false end
  if M.LONE ~= "half" then return M.LONE == true end
  return memory.genes ~= nil or (tonumber(string.sub(tostring(obs.guid or ""), -1), 16) or 0) % 2 == 1
end
M.lone = lone

-- The creature to pull: near, and with as few others beside it as possible.
-- Company we could not survive rules it out: there are others elsewhere.
local function choose(obs, kinds, room)
  local best, least, no
  local single, left = lone(obs), nil
  local can, usual = strength(obs)
  for _, unit in ipairs(obs.units) do
    if unit.distance < 45 and kinds[unit.entry] and M.fair(obs, unit) and not deadly(obs, unit) then
      local score = unit.distance + math.max(unit.level - obs.level, 0) * 12
      if unit.dynamic_flags % 16 >= TAPPED_BY_OTHER and unit.dynamic_flags % 16 < 8 then score = score + 60 end
      local load = weight(obs, unit)
      for _, other in ipairs(obs.units) do
        -- Its own faction comes to its help hostile to us or not (Dunbel, 18,
        -- pulled one Grimtotem Mercenary at 27 yd and three more of its camp,
        -- 7 and 8 yd from it, came within 11 s: dead twice in five minutes).
        local kin = other.faction ~= nil and other.faction == unit.faction
        if (other.hostile or kin) and not other.dead and other.guid ~= unit.guid and not other.is_player and
           apart(other, unit) < (room or 25) then
          score = score + 30                   -- Two at once is what kills at these levels.
          -- Within 12 yards it comes along (all ten aw deaths 19:52 to 20:12 were
          -- such adds): count it as one of our own level, unless grey.
          local close = apart(other, unit) < 12 and other.level > obs.level - 6
          load = load + (close and math.max(weight(obs, other), 1) or weight(obs, other))
          if close and single then load, left = math.huge, left or { unit, other } end
        end
      end
      if load <= can and (not best or score < least) then best, least = unit, score end
      if load > can and load <= usual then no = no or {} no[#no + 1] = { unit, load } end
    end
  end
  local q = left and not best and store()      -- said once an hour, that the rule is seen at work
  if q and not (type(q.lone_said) == "number" and obs.tick >= q.lone_said and obs.tick - q.lone_said < 14400) then
    q.lone_said = obs.tick
    wb.log(string.format("alone, and %s stands by %s: not pulled", left[2].name or left[2].entry, left[1].name or left[1].entry))
  end
  -- Passed over for another is no refusal: only when it takes none of them.
  for _, one in ipairs(not best and no or {}) do said_no(obs, one[1], one[2], can, usual) end
  return best
end

function M.explain(obs)
  local q, kinds, list = store(), M.prey(obs), {}
  for entry in pairs(kinds) do list[#list + 1] = entry end
  wb.log("why: prey " .. table.concat(list, " ") .. " goal " .. (q.goal and q.goal.key or "none") ..
         " busy " .. (q.busy or "-") .. " doing " .. tostring(memory.life and memory.life.doing))
  -- Does the way past the nearest enemy bend round it?
  local list = M.shun(obs)
  for _, c in ipairs(wb.path and list or {}) do
    local dx, dy = c[1] - obs.x, c[2] - obs.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > c[3] + 8 then
      local route, no = wb.path(obs.x + dx * 1.8, obs.y + dy * 1.8, obs.z)
      local near, ax, ay = 999, obs.x, obs.y
      for _, p in ipairs(route and route.points or {}) do
        for t = 0, 1, 0.05 do near = math.min(near, math.sqrt((ax + t * (p[1] - ax) - c[1]) ^ 2 + (ay + t * (p[2] - ay) - c[2]) ^ 2)) end
        ax, ay = p[1], p[2]
      end
      wb.log(string.format("why: %d circles; the way past one at %.0f yd, radius %.0f: %s, passes at %.0f yd", #list, d, c[3],
        route and #route.points .. " points" or tostring(no), near))
      break
    end
  end
  for i, unit in ipairs(obs.units) do
    if i <= 8 and not unit.is_player then
      wb.log(string.format("why: %s %d level=%d hostile=%s at=%.0f prey=%s fair=%s avoided=%s wrong=%s npc=%d flags=%d dyn=%d", unit.name or "?", unit.entry, unit.level, tostring(unit.hostile), unit.distance,
        tostring(kinds[unit.entry]), tostring(M.fair(obs, unit)), tostring(class.avoided(obs, unit.guid)),
        tostring((q.wrong[unit.guid] or 0) > obs.tick), unit.npc_flags, unit.unit_flags, unit.dynamic_flags))
    end
  end
end

function M.target(obs)
  return choose(obs, M.prey(obs))
end

-- Looking for something with no idea where it is: what we pass is worth fighting.
function M.searching(obs)
  local at = store().searching
  return at ~= nil and obs.tick - at < 40
end

-- Anything alive of about our level: experience when no quest is at hand.
function M.game(obs)
  local kinds = {}
  for _, unit in ipairs(obs.units) do
    if unit.level >= obs.level - 4 and unit.max_health > 25 and not unit.quest_giver then kinds[unit.entry] = true end
  end
  return choose(obs, kinds, 32)          -- No need of this one: only if it really stands alone.
end

-- Walks to the nearest ground around `anchor` not yet looked at. Rings grow
-- outward; when all within `limit` yards has been seen it starts over.
-- `once`: a single look around, leaving the record of what was seen alone.
-- The ring grows by a round each time all within it is seen, up to
-- EXPLORE_ROUNDS; never wider than EXPLORE_FAR. With nothing open in it (all
-- closed by deaths or strong creatures) it grew on every call, and the grid
-- of cells with it, several times a tick: Fustok, 21, in the Wetlands, ran
-- out of instruction budget twice a minute for 15 hours (23-24 Dec).
local EXPLORE_ROUNDS = 5
local EXPLORE_FAR = 220 + 160 * EXPLORE_ROUNDS

function M.explore(obs, go, anchor, limit, once)
  local q = store()
  limit = math.min(limit, EXPLORE_FAR)
  local goal = q.look
  -- Chosen in the ring round another place: that search's, not ours. Lalhil (28), hunting in Redridge, was flown to Duskwood
  -- for a look left over from a search there, where that search was refused and the hunt flew it back: eleven flights in 14
  -- minutes between the same two places (27 Dec, 05:45 to 05:59; 59 newcomers flew for a look from 05:25 to 06:25).
  if goal and goal.map == obs.map and apart(goal, anchor) > limit then
    wb.log(string.format("the look at %.0f %.0f is of another search, %.0f yd from this one: left", goal.x, goal.y, apart(goal, anchor)))
    q.look, goal = nil, nil
  end
  if goal and goal.map == obs.map then
    local key = goal.key
    local state = q.cells[key] and "there" or go(obs, goal, 12)
    -- Near as the crow flies, far on foot: not worth a look.
    if not goal.asked then goal.asked, goal.fx, goal.fy = obs.tick, obs.x, obs.y end
    if state == "going" and obs.moving and obs.tick - goal.asked >= 6 and obs.move_remaining > 2.5 * apart(goal, obs) + 150 then
      wb.stop()
      state = "stuck"
    end
    -- "Going" without a step for two seconds: no way there from here (Duntok,
    -- 27, stood two minutes on a ledge by Sun Rock searching for quest 1221).
    goal.still = state == "going" and not obs.moving and not include("lifts").waits(obs) and (goal.still or 0) + 1 or 0
    if goal.still > 8 then state = "stuck" end
    if state == "going" then return true end
    if state == "stuck" then q.cells[key] = obs.tick end
    -- Refused at once, several in a row: the ground here is closed (see M.step).
    -- Or given up where it was asked, however long that took (as in M.graze):
    -- Dunhil, by a cliff in Thousand Needles, stood over four minutes of an
    -- hour while every way up was tried and refused (25 Dec).
    local here = goal.fx and (obs.x - goal.fx) ^ 2 + (obs.y - goal.fy) ^ 2 < 100
    if state ~= "there" and (obs.tick - goal.asked < 3 or here) then q.refusals = (q.refusals or 0) + 1 else q.refusals = 0 end
    q.look = nil
  end
  -- One fruitless look round a place a tick: each unplaced quest asks again.
  local ask = obs.tick .. ":" .. obs.map .. ":" .. math.floor(anchor.x) .. ":" .. math.floor(anchor.y) .. ":" .. limit
  if q.empty_at == ask then return false end
  local best, least
  local n = math.ceil(limit / CELL)
  local ax, ay = math.floor(anchor.x / CELL), math.floor(anchor.y / CELL)
  -- Not among creatures more than two levels above us, seen or known to spawn
  -- there (Henmir, 2, explored round Dolanaar among level 5-8: five deaths in
  -- thirty minutes, 23 Dec).
  -- Kept by squares of 50 yards: a cell asks the nine about it, not every
  -- spawn known. 2,809 cells times all of them ran out of the tick's
  -- instructions, and the whole tick was lost: Rosgor, 28, for twenty minutes
  -- (Muradin, 25 Dec); Keshil, Durzin and Kassyn for hours before.
  local strong = {}
  local function add(p)
    if (p.map == nil or p.map == obs.map) and apart(p, anchor) < limit + 100 then
      local x, y = math.floor(p.x / 50), math.floor(p.y / 50)
      local row = strong[x]
      if not row then row = {} strong[x] = row end
      local square = row[y]
      if not square then square = {} row[y] = square end
      square[#square + 1] = p
    end
  end
  for entry, spots in pairs(q.spots or {}) do
    if spots.level and spots.level > obs.level + 2 then
      for _, p in ipairs(spots) do if p.map == obs.map then add(p) end end
      for _, p in ipairs(wb.spawns and wb.spawns(entry, 24) or {}) do add(p) end
    end
  end
  local function among_strong(p)
    local x, y = math.floor(p.x / 50), math.floor(p.y / 50)
    for i = x - 1, x + 1 do
      local row = strong[i]
      if row then
        for j = y - 1, y + 1 do
          for _, c in ipairs(row[j] or {}) do if apart(c, p) < 50 then return true end end
        end
      end
    end
    return false
  end
  local p = { x = 0, y = 0 }
  for i = -n, n do
    for j = -n, n do
      -- What costs least is asked first: within the ring, nearer than the best yet.
      p.x, p.y = (ax + i + 0.5) * CELL, (ay + j + 0.5) * CELL
      local out = apart(p, anchor)
      local score = out <= limit and out + 0.8 * apart(p, obs)
      if score and (not best or score < least) then
        local key = obs.map .. ":" .. (ax + i) .. ":" .. (ay + j)
        if not q.cells[key] and not deadly(obs, p) and not among_strong(p) then
          best, least = { map = obs.map, x = p.x, y = p.y, z = obs.z, key = key }, score
        end
      end
    end
  end
  if not best then q.empty_at = ask end
  if not best and once then return false end
  if not best then
    q.cells = {}
    q.rounds = math.min((q.rounds or 0) + 1, EXPLORE_ROUNDS)
    return false
  end
  q.look = best
  return true
end

-- The areas the server marks for a quest: the middle of each and its corners.
-- They carry no height; the walker finds one.
local function marked(obs, quest, done, add)
  for _, poi in ipairs(wb.quest_poi and wb.quest_poi(quest.id) or {}) do
    if (poi.objective == -1) == done and poi.x then
      add(poi.map, poi.x, poi.y)
      if not done and #poi.points > 2 then
        for _, p in ipairs(poi.points) do add(poi.map, (p.x + poi.x) / 2, (p.y + poi.y) / 2) end
      end
    end
  end
  local facts = record_of(obs, quest.id)
  if facts and facts.point_x and done then add(facts.point_map, facts.point_x, facts.point_y) end
end

-- Whose taker stands on another continent only (quest_takers/, from the published world data). Asked once a quest and map.
local across, across_n = {}, 0
local function taken_across(obs, id)
  local key = obs.map .. ":" .. id
  if across[key] == nil then
    local ok, yes = pcall(function()
      local takers, us = include("over_sea").takers, include("travel").side(obs)
      if takers(us, obs.map)[id] then return false end
      for _, map in ipairs({ 0, 1, 530 }) do if map ~= obs.map and takers(us, map)[id] then return true end end
      return false
    end)
    if across_n >= 256 then across, across_n = {}, 0 end
    across[key], across_n = ok and yes == true, across_n + 1
  end
  return across[key]
end

-- Every place worth going to for one quest, through add(map, x, y, z).
-- Is `name` the creature an objective speaks of ("Nestlewood Owlkin inoculated")?
-- Asked of every kind we know for every kill with no spawn on this map, each
-- time the quest is placed; the answer never changes, so it is remembered.
-- Residents with "The Battle for Arathi Basin!" (four such) made 159 wb.quest
-- calls a tick, each building the whole record: 1.5 of their 2.4 ms in wb.*
-- ("brain profile", eleven of them, 25 Dec).
local meants, meant_quests = {}, 0
-- Second: whether that is final (the name and the record have come).
local function meant(quest, objective, name)
  if not name then return false, false end
  if #name < 4 then return false, true end
  local of = meants[quest.id]
  if not of then
    if meant_quests >= 64 then meants, meant_quests = {}, 0 end       -- quests long done
    of, meant_quests = {}, meant_quests + 1
    meants[quest.id] = of
  end
  local by = of[objective.id]
  if not by then by = {} of[objective.id] = by end
  local known = by[name]
  if known ~= nil then return known, true end
  local facts = wb.quest(quest.id)
  if not facts then return false, false end      -- not told yet: asked again
  local yes = false
  for _, need in ipairs(facts.needs or {}) do
    if need.target == objective.id and need.text and need.text ~= "" then yes = word_in(name, need.text) break end
  end
  by[name] = yes
  return yes, true
end

-- The things to use for a quest whose creature stands nowhere (quest_callers.lua), where they stand on our map; nil for
-- any other quest.
local callers
function M.callers(id)
  if not callers then
    local ok, found = pcall(include, "quest_callers")
    if not ok or type(found) ~= "table" then found = include("world/quest_callers") end
    callers = found
  end
  if not callers[id] then return nil end
  local list = {}
  for _, entry in ipairs(callers[id]) do
    for _, p in ipairs(wb.object_spawns and wb.object_spawns(entry, 24) or {}) do
      list[#list + 1] = { entry = entry, x = p.x, y = p.y, z = p.z }
    end
  end
  return list
end

local function places(obs, quest, add)
  local q = store()
  if quest.complete then
    marked(obs, quest, true, add)
    -- Who takes it: known outright, or named in the text ("Speak with Gornek").
    local sure = false
    for _, who in ipairs(wb.quest_givers and wb.quest_givers(quest.id) or {}) do
      if who.ender then
        for _, p in ipairs((who.kind == "object" and wb.object_spawns or wb.spawns)(who.entry, 4) or {}) do
          add(obs.map, p.x, p.y, p.z)
          sure = true
        end
      end
    end
    if sure then return end
    -- Not back to where it was taken: whoever takes 1065 stands in Tarren Mill, and it was carried back to its giver on
    -- Thunder Bluff 249 times (26 Dec; 493, 502, 264, 438 and 477 likewise).
    if (obs.map == 0 or obs.map == 1 or obs.map == 530) and taken_across(obs, quest.id) then return end
    local facts = record_of(obs, quest.id)
    for _, g in pairs(q.givers) do
      if g.mark == "reward" or named_in(g.name, facts and facts.objectives) then add(g.map, g.x, g.y, g.z) end
    end
    local from = q.from[quest.id]
    if from then add(from.map, from.x, from.y, from.z) end
    return
  end
  local known, items = false, {}
  for _, o in ipairs(quest.objectives) do
    if not o.done and o.kind == "creature" then
      local spawns = wb.spawns and wb.spawns(o.id, 40) or {}
      for _, p in ipairs(spawns) do add(obs.map, p.x, p.y, p.z) end
      local things = #spawns == 0 and M.callers(quest.id)
      if #spawns > 0 then
        known = true
      elseif things then
        for _, p in ipairs(things) do add(obs.map, p.x, p.y, p.z) end
        known = true
        q.placed = q.placed or {}
        q.placed[quest.id] = true            -- on another map too: no search for what stands nowhere
      else
        for _, p in ipairs(q.spots[o.id] or {}) do add(p.map, p.x, p.y, p.z) end
        -- Counted under another entry than the one that stands there.
        for _, entry in ipairs(picks("m" .. quest.id .. ":" .. o.id, q.spots, function(entry, spots)
          if entry == o.id then return false, true end
          return meant(quest, o, spots.name)
        end)) do
          for _, p in ipairs(wb.spawns and wb.spawns(entry, 24) or q.spots[entry]) do
            add(p.map or obs.map, p.x, p.y, p.z)
            known = true
          end
        end
      end
    elseif not o.done and o.kind == "gameobject" then
      for _, p in ipairs(wb.object_spawns and wb.object_spawns(o.id, 24) or {}) do
        add(obs.map, p.x, p.y, p.z)
        known = true
      end
    elseif not o.done and o.kind == "item" then
      items[#items + 1] = { item = o.id, quest = quest.id }
    end
  end
  -- What the answers by item rest on: the items still needed and the drops seen of each.
  local seal = {}                                -- a part of their keys
  for i, need in ipairs(items) do
    local seen, n = q.drops[need.item], 0
    for _ in pairs(seen or {}) do n = n + 1 end
    seal[i] = need.item .. (seen and "+" .. n or "")
  end
  seal = table.concat(seal, " ")
  -- Items that lie about in things we have come across: go to more of those.
  for _, entry in ipairs(#items > 0 and q.things and picks("t" .. quest.id .. " " .. seal, q.things, function(entry)
    local facts = wb.object and wb.object(entry)
    for _, id in ipairs(facts and facts.quest_items or {}) do
      for _, need in ipairs(items) do if need.item == id then return true, true end end
    end
    return false, facts ~= nil
  end) or {}) do
    for _, p in ipairs(wb.object_spawns(entry, 24) or {}) do add(obs.map, p.x, p.y, p.z) end
  end
  for _, need in ipairs(items) do
    for _, s in ipairs(sources_of(need.item)) do
      for _, p in ipairs((s.kind == "object" and wb.object_spawns or wb.spawns)(s.entry, 40) or {}) do
        if not s.from or obs.map == s.from.map and apart(p, s.from) <= s.from.within then
          add(obs.map, p.x, p.y, p.z)
          known = true
        end
      end
    end
  end
  if #items > 0 and not known then
    for _, entry in ipairs(picks("c" .. quest.id .. " " .. seal, q.spots, function(entry, spots)
      local waits = guess_waits
      guess_waits = false
      local yes = carries(entry, spots.name, items)
      local final = not guess_waits
      guess_waits = waits
      return yes, final
    end)) do
      for _, p in ipairs(wb.spawns and wb.spawns(entry, 24) or q.spots[entry]) do add(p.map or obs.map, p.x, p.y, p.z) end
    end
  end
  if not known then marked(obs, quest, false, add) end
end

-- How far off a quest's work may lie to be taken and kept: 1,500 yd, or as far
-- as round() walks for it (M.far_work: 4,000 yd, no level over ours). With the
-- walk at 4,000 and these still at 1,500 the far work was never held to be
-- walked to: ten characters took four quests in the hour to 09:29, and 405 of
-- hw's 810 taken had been dropped again for distance (25 Dec).
function M.work_reach(obs, level)
  return M.far_work and (level or 0) > 0 and level <= obs.level and 4000 or 1500
end

-- An offered quest whose work, as far as we know it, all lies further off than
-- that on this map (or on another). Unknown work is not far.
function M.work_far(obs, id)
  local facts = wb.quest(id)
  if not facts or not facts.needs or #facts.needs == 0 then return false end
  local pseudo = { id = id, objectives = {} }
  for _, n in ipairs(facts.needs) do
    pseudo.objectives[#pseudo.objectives + 1] = { kind = n.kind == "object" and "gameobject" or n.kind, id = n.target, done = false }
  end
  local placed, near, reach = false, false, M.work_reach(obs, facts.level)
  places(obs, pseudo, function(map, x, y)
    placed = true
    if map == obs.map and math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2) <= reach then near = true end
  end)
  return placed and not near
end

-- A quest that has gone nowhere for twenty minutes is put aside for an hour.
-- What killed our own other characters, from their kept files (wb.kept(name)):
-- quest id to the highest level at which one died there twice. One sibling's
-- file a tick at most, each again after five minutes (a parse costs about
-- 0.6 ms; all nine in one tick was the cost Tirion measured).
local function kin_fatal(obs)
  local q = store()
  q.kin_of = q.kin_of or {}
  local family = include("errands").family or {}
  -- Looked for once a tick: this is asked for every unit in sight (M.dread),
  -- and each ask walked the family for a file due.
  if wb.kept and (not q.kin or q.kin_looked ~= obs.tick) then
    q.kin_looked = obs.tick
    for _, name in ipairs(family) do
      local seen = q.kin_of[name]
      if name ~= wb.name and (not seen or obs.tick - seen.at >= 1200) then
        -- The small shared file first; the whole kept file from builds without it.
        local k = rawget(wb, "kept_shared") and wb.kept_shared(name)
        if not (k and k.quest) then k = wb.kept(name) end
        local quest = k and k.quest or {}
        q.kin_of[name] = { at = obs.tick, fatal = quest.fatal or {}, dread = quest.dread or {} }
        q.kin = nil
        break
      end
    end
  end
  if q.kin and q.kin.dread then return q.kin.fatal, q.kin.dread end
  local fatal, dread, many = {}, {}, {}
  for name, seen in pairs(q.kin_of) do
    for id, f in pairs(seen.fatal) do
      if (f.times or 0) >= 2 then
        if not fatal[id] or f.level > fatal[id] then fatal[id] = f.level end
        many[id] = (many[id] or 0) + 1
      end
    end
    for entry, d in pairs(seen.dread) do dread[entry] = d end
  end
  -- Two of us or more: four levels more for the rest (Northwatch, quest 891,
  -- killed Dundan and Dunfay at 19 and 20, then Duntok, Dunhil and Dundan at 22).
  for id, n in pairs(many) do
    if n >= 2 then fatal[id] = fatal[id] + 4 end
  end
  for entry, d in pairs(q.dread or {}) do dread[entry] = d end
  q.kin = { at = obs.tick, fatal = fatal, dread = dread }
  return fatal, dread
end

-- Creatures far above us that killed one of us, by entry, ours and our
-- siblings': { name, level }. Kept off by sight wherever they wander.
function M.dread(obs)
  local _, dread = kin_fatal(obs)
  return dread or {}
end

function M.dreaded(obs, entry, name, level)
  local q = store()
  q.dread = q.dread or {}
  if not q.dread[entry] then wb.log(string.format("dreading %s (%d), level %d", name or "?", entry, level)) end
  q.dread[entry] = { name = name, level = level }
  q.kin = nil
end

local function shelved(obs, quest)
  if quest.complete then return false end
  local q = store()
  q.effort = q.effort or {}
  local sum = 0
  for _, o in ipairs(quest.objectives) do sum = sum + o.have end
  local e = q.effort[quest.id]
  if not e or e.sum ~= sum or not e.spent then
    e = { sum = sum, spent = 0, times = e and e.times, till = e and e.till }
    q.effort[quest.id] = e
  end
  if e.till and obs.tick < e.till then return true end
  local fatal = q.fatal and q.fatal[quest.id]
  if fatal and fatal.times >= 2 and obs.level <= fatal.level then return true end
  -- A sibling it killed twice at our level or above waits too: each had to
  -- learn the Bristleback quest (899) by dying there itself.
  local theirs = kin_fatal(obs)[quest.id]
  if theirs and obs.level <= theirs then return true end
  if e.spent > (called(quest) and 9600 or 2400) then      -- Ten minutes on the way to it and nothing gained; forty where many must die first.
    e.till, e.spent = obs.tick + 14400, 0
    e.times = (e.times or 0) + 1
    if e.times >= 2 and wb.quest_drop and not class_quest(quest.id) and not include("company").keeps(obs, quest.id) then      -- Twice in vain: make room in the log.
      wb.log("dropping quest " .. quest.id)
      wb.quest_drop(quest.id)
      q.dropped = q.dropped or {}
      q.dropped[quest.id] = obs.level
      return true
    end
    wb.log("putting quest " .. quest.id .. " aside")
    return true
  end
  local facts = record_of(obs, quest.id)
  return facts ~= nil and facts.level > obs.level + (partnered(obs) and 2 or 1)
end
-- Closed only because the partner it wants is gone.
local function wants_partner(obs, quest)
  local facts = not quest.complete and record_of(obs, quest.id)
  return facts and facts.level == obs.level + 2 and not partnered(obs) or false
end

-- What a quest in the log has so far, all its objectives together.
local function had(obs, id)
  local sum = 0
  for _, quest in ipairs(obs.quests) do
    if quest.id == id then for _, o in ipairs(quest.objectives or {}) do sum = sum + (o.have or 0) end end
  end
  return sum
end

-- Far work (M.far_work) we could not get to: that quest's rests for an hour, all
-- its places, for each asked in turn costs the planner a long route.
M.far_work = false
local function far_off(obs, q, goal, why)
  q.work_off = q.work_off or {}
  q.work_off[goal.quest] = obs.tick + 14400
  wb.log(string.format("the work of quest %d, %.0f yd off, given up for an hour: %s", goal.quest, apart(goal, obs), why))
end

-- The round: of all the places all our quests point at, the nearest not
-- visited in the last few minutes. Kept until reached.
-- Where we died: after two deaths around a place it waits until we have grown.
-- On a way over enemy ground (dungeon/enemy_ground.lua) we go to be killed: such a
-- death says nothing of the place, the creature or our strength.
-- `alone`: to a single creature, in a fight begun at full health (life.lua witness): once is enough then.
function M.fell(obs, mob, by_players, alone)
  if type(memory.enemy_ground) == "table" then return end
  local q = store()
  local trip = q.trip
  if trip and trip.map == obs.map then
    for _, d in ipairs(trip.deaths) do
      if math.sqrt((d.x - obs.x) ^ 2 + (d.y - obs.y) ^ 2) < 200 then
        q.trip_off = q.trip_off or {}
        q.trip_off[trip.key] = obs.tick + 14400
        wb.log(string.format("hand-in trip to %.0f %.0f given up for an hour: died twice on the stretch %.0f %.0f to %.0f %.0f",
                             trip.x, trip.y, d.x, d.y, obs.x, obs.y))
        q.trip, q.goal, trip = nil, nil, nil
        break
      end
    end
    if trip then trip.deaths[#trip.deaths + 1] = { x = obs.x, y = obs.y } end
  end
  if mob and mob >= 3 then
    q.mobbed = { map = obs.map, x = obs.x, y = obs.y, tick = obs.tick, till = obs.tick + 3600 }
    q.goal = nil
    wb.log(string.format("killed among %d: around %.0f %.0f closed fifteen minutes, unless with a partner", mob, obs.x, obs.y))
  end
  -- A camp too big for one closed spot: count against the quest that took us there as well.
  local toil = q.toil
  if toil and obs.tick - toil.tick < 400 and toil.map == obs.map and apart(toil, obs) >= 150 then
    -- On the way to it: twice, and the way is too dangerous for us.
    q.fatal = q.fatal or {}
    local f = q.fatal[toil.quest] or { times = 0, level = obs.level }
    q.fatal[toil.quest] = f
    f.way = (f.way_level == obs.level and f.way or 0) + 1
    f.way_level = obs.level
    if f.way == 2 then
      f.times, f.level = 2, obs.level
      wb.log("quest " .. toil.quest .. " waits for the next level: the way there")
    end
  elseif toil and obs.tick - toil.tick < 400 and toil.map == obs.map then
    q.fatal = q.fatal or {}
    local f = q.fatal[toil.quest]
    if not f then f = { times = 0, level = obs.level } q.fatal[toil.quest] = f end
    f.times, f.level = ((f.level == obs.level or f.times >= 2) and f.times or 0) + 1, obs.level
    if f.times == 2 then wb.log("quest " .. toil.quest .. " waits for the next level") end
  end
  -- To players, with no crowd of creatures by: no word on the ground, for they
  -- move on (life.lua's witness closes the town's ground for an hour). Kept
  -- until we levelled, they walled Duntok (30) in: 60 of its 75 deaths at that
  -- level were to players, three spots lay on the only low road out of Tarren
  -- Mill, and it earned nothing, so never levelled (25 Dec, 11,777 idle ticks
  -- of the hour to 08:10).
  if by_players and not (mob and mob >= 3) then q.goal = nil return end
  q.falls = q.falls or {}
  for _, f in ipairs(q.falls) do
    if f.map == obs.map and apart(f, obs) < danger() / 2 then
      -- Once closed, a single death after the next level closes it again.
      f.times, f.level = math.max(((f.level == obs.level or f.times >= 2) and f.times or 0) + 1, alone and 2 or 0), obs.level
      if f.times >= 2 then wb.log("too dangerous for now: around " .. math.floor(f.x) .. " " .. math.floor(f.y)) end
      q.goal = nil
      return
    end
  end
  q.falls[#q.falls + 1] = { map = obs.map, x = obs.x, y = obs.y, level = obs.level, times = alone and 2 or 1 }
  if alone then
    q.goal = nil
    wb.log(string.format("too dangerous for now: around %.0f %.0f, beaten there by a single one at full health", obs.x, obs.y))
  end
end

-- The places we died are open again: for one who has earned nothing for forty
-- minutes (life.lua ride_away). They wait for our next level, and it brings none.
function M.reopen()
  local q = store()
  local n = #(q.falls or {})
  if n == 0 then return end
  q.falls = {}
  wb.log(string.format("no experience in forty minutes: %d places where we died are open again", n))
end

-- Enemies in the way that we could not take together: on the path we walk,
-- near enough to notice us within a few steps. Returns the middle of them.
local function crowd(obs)
  local load, n, x, y, top = 0, 0, 0, 0, nil
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and not unit.is_player and unit.level > obs.level - 5 and
       unit.distance < 42 + math.min(math.max(unit.level - obs.level, 0), 20) and
       math.abs(unit.bearing or 0) < 1.2 and math.abs(unit.z - obs.z) < 20 then
      load, n, x, y = load + weight(obs, unit), n + 1, x + unit.x, y + unit.y
      top = math.max(top or 0, unit.level)
    end
  end
  if load > math.max(strength(obs), 1.3) then return { x = x / n, y = y / n, map = obs.map, top = top } end
end

-- Enemies in sight, as circles { x, y, radius } for routes to go round: they
-- notice us from further off the higher they are above us. Not the one we are after,
-- nor those on another floor: further over or under us than a walk of that length
-- climbs. The miners 55 yd under Moonbrook closed the ways above them, more or fewer
-- of them at each step, and Guxgor ran to and fro over their heads (25 Dec).
local CLIMB, FLOOR = 0.6, 10
local function other_floor(obs, unit)
  if type(unit.z) ~= "number" or type(obs.z) ~= "number" then return false end
  return math.abs(unit.z - obs.z) > CLIMB * math.sqrt((unit.x - obs.x) ^ 2 + (unit.y - obs.y) ^ 2) + FLOOR
end
function M.shun(obs, foe)
  local list = {}
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and not unit.is_player and unit.guid ~= foe and unit.distance < 80 and
       unit.level > obs.level - 6 and #list < 24 and not other_floor(obs, unit) then
      list[#list + 1] = { unit.x, unit.y, math.min(math.max(18 + unit.level - obs.level, 12), 40) }
    end
  end
  return list
end

-- Where such a crowd stood in the last three minutes.
local function crowded(obs, place)
  for _, c in ipairs(store().crowds or {}) do
    if obs.tick < c.till and c.map == obs.map and apart(c, place) < 45 then return true end
  end
  return false
end

-- For one look at many places: shut(x, y, complete) says whether `deadly` (half
-- as wide for a finished quest's taker), `crowded` or, for work, a camp closes
-- x, y. What of the falls, crowds and enemies counts for us now is picked out
-- once, here; good for this tick only. (A camp: more than five enemies we can see
-- within 30 yards of it. Only a finished quest's taker is worth that.)
local function shut_ground(obs)
  local q, circles, them = store(), {}, {}
  for _, f in ipairs(q.falls or {}) do
    if f.times >= 2 and obs.level <= f.level and f.map == obs.map then circles[#circles + 1] = { x = f.x, y = f.y, r = danger(), half = danger() / 2 } end
  end
  local m = q.mobbed
  if m and obs.tick < m.till and obs.tick >= m.tick and m.map == obs.map and not partnered(obs) then circles[#circles + 1] = { x = m.x, y = m.y, r = 150, half = 150 } end
  for _, c in ipairs(q.crowds or {}) do
    if obs.tick < c.till and c.map == obs.map then circles[#circles + 1] = { x = c.x, y = c.y, r = 45, half = 45 } end
  end
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and not unit.is_player then them[#them + 1] = unit end
  end
  return function(x, y, complete)
    for _, c in ipairs(circles) do
      if math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2) < (complete and c.half or c.r) then return true end
    end
    if contested(obs, { x = x, y = y }) then return true end
    if complete or #them <= 5 then return false end
    local n = 0
    for _, unit in ipairs(them) do
      if math.sqrt((unit.x - x) ^ 2 + (unit.y - y) ^ 2) < 30 then n = n + 1 end
    end
    return n > 5
  end
end
M.shut_ground = shut_ground   -- for dev/brain-checks/round_same.lua

-- Turned back four times in ten minutes on one quest's ways, by camps or by
-- no way at all: its places lie past them. Twenty minutes for other work
-- (Elnsyn, 18 minutes for 71 xp).
local function blocked(obs, goal, why)
  local q = store()
  if not goal.quest or goal.complete then return end
  q.blocks = q.blocks or {}
  local b = q.blocks[goal.quest]
  if not b or obs.tick - b.since > 2400 then b = { n = 0, since = obs.tick } q.blocks[goal.quest] = b end
  if obs.tick - (b.last or -99) > 40 then b.n, b.last = b.n + 1, obs.tick end
  if b.n >= 4 then
    q.effort = q.effort or {}
    local e = q.effort[goal.quest] or {}
    q.effort[goal.quest] = e
    e.till = obs.tick + 4800
    q.blocks[goal.quest] = nil
    wb.log("quest " .. goal.quest .. " waits: " .. why .. " in the way to all its places")
  end
end

-- How near a quest is to done, 0 to 1: finished is 1.
local HOP = 0.5
local function progress(quest)
  if quest.complete then return 1 end
  local have, need = 0, 0
  for _, o in ipairs(quest.objectives or {}) do
    if o.need and o.need > 0 then have, need = have + math.min(o.have or 0, o.need), need + o.need end
  end
  return need > 0 and have / need or 0
end

-- The hand-in trip: a finished quest whose taker is over 1,500 yd off is one
-- trip for every finished quest that ends there, kept through fights and
-- deaths until it arrives, and given up for an hour after two deaths on the
-- same stretch. Our characters near by who hold one of them are called to
-- go along (Thrall, 23 Dec: 6 of hw's 13 deaths in an hour were lone walks
-- to far hand-ins, picked again after each death, Dunbel five times).
-- No flight paths: the harness has none yet; the way is travel's, judged.
local TRIP_FROM, TRIP_HUB, TRIP_CALL, TRIP_MEET = 1500, 150, 400, 25
local CALL, JOIN = "world:trip", "world:trip-join"

local function trip_key(map, x, y) return map .. ":" .. math.floor(x / 50) .. ":" .. math.floor(y / 50) end

-- The finished quests whose taker stands within TRIP_HUB of x, y.
local function trip_quests(obs, map, x, y)
  local ids = {}
  for _, quest in ipairs(obs.quests) do
    if quest.complete and not quest.failed then
      local hit = false
      places(obs, quest, function(m, px, py)
        if m == map and math.sqrt((px - x) ^ 2 + (py - y) ^ 2) < TRIP_HUB then hit = true end
      end)
      if hit then ids[#ids + 1] = quest.id end
    end
  end
  return ids
end

-- From on_message: another of ours calls a trip, or answers ours.
function M.heard(peer, text)
  if type(text) ~= "string" then return end
  local q = store()
  local ids, map, ex, ey, cx, cy = string.match(text, "^" .. CALL .. " ([%d,]+) (%-?%d+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
  if ids then
    local list = {}
    for id in string.gmatch(ids, "%d+") do list[#list + 1] = tonumber(id) end
    q.calls = q.calls or {}
    q.calls[string.lower(peer)] = { quests = list, map = tonumber(map), x = tonumber(ex), y = tonumber(ey), cx = tonumber(cx), cy = tonumber(cy) }
    return
  end
  if string.sub(text, 1, #JOIN + 1) == JOIN .. " " and q.trip then     -- plain: "-" is a pattern character
    q.trip.mates = q.trip.mates or {}
    q.trip.mates[string.lower(peer)] = true
  end
end

-- Where the taker itself stands: the quest's map point is only near it
-- (hw, 23 Dec: four trips reached the point and nobody was there to take
-- 749 or 894). Its nearest spawn within 600 yd of the point, if any.
local function ender_spot(obs, ids, x, y)
  local best, least
  for _, id in ipairs(ids) do
    for _, who in ipairs(wb.quest_givers and wb.quest_givers(id) or {}) do
      if who.ender then
        local spawns = who.kind == "object" and wb.object_spawns or wb.spawns
        for _, p in ipairs(spawns and spawns(who.entry, 8) or {}) do
          if (not p.map or p.map == obs.map) and p.x then
            local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
            if d < 600 and (not least or d < least) then best, least = p, d end
          end
        end
      end
    end
  end
  return best
end

-- Whether somebody takes a finished quest at a point: nobody when its takers are
-- listed and none stands within 600 yd of it (they are on another map; the
-- quest's own point is then often where it was given), unless we have seen one
-- there. Asked before a trip of over TRIP_FROM already; nearer than that Dunzin
-- walked from Ratchet to Sen'jin and back, a quarter of an hour, for a quest
-- taken in the Undercity (25 Dec). The answer does not change: kept.
-- Inside a dungeon, and we outside: never gone to, from no distance (Thrall, 26
-- Dec). The marker of such a quest lies on the mountain over it: ten residents
-- in the Badlands climbed to that of 2398, whose taker is inside Uldaman.
-- wb.spawns tells only of the map we are on, so who stands there is a list
-- (dungeon_takers.lua, from the published world data).
local dungeon_list
local function dungeon_takers()
  if not dungeon_list then                          -- Artisans and dungeon parties include us as "world/quest".
    local ok, found = pcall(include, "dungeon_takers")
    if not ok or type(found) ~= "table" then found = include("world/dungeon_takers") end
    dungeon_list = found
  end
  return dungeon_list
end
local starters
local function begun_by()
  if not starters then
    local ok, found = pcall(include, "quest_starters")
    if not ok or type(found) ~= "table" then found = include("world/quest_starters") end
    starters = found
  end
  return starters
end
local inside_of = {}
local function taken_inside(obs, id)
  local map = inside_of[id]
  if map == nil then
    map = false
    for _, who in ipairs(wb.quest_givers and wb.quest_givers(id) or {}) do
      if who.ender then
        map = (dungeon_takers()[who.kind] or {})[who.entry] or false
        if not map then break end                    -- one of them stands elsewhere, or nobody knows where
      end
    end
    inside_of[id] = map
  end
  return map and map ~= obs.map
end

local taken_at, taken_n = {}, 0
local function takers_at(obs, id, x, y)
  for _, g in pairs(store().givers) do
    if g.mark == "reward" and g.map == obs.map and (g.x - x) ^ 2 + (g.y - y) ^ 2 < 100 ^ 2 then return true end
  end
  local key = id .. ":" .. obs.map .. ":" .. math.floor(x / 20) .. ":" .. math.floor(y / 20)
  local known = taken_at[key]
  if known == nil then
    local listed = false
    for _, who in ipairs(wb.quest_givers and wb.quest_givers(id) or {}) do if who.ender then listed = true end end
    known = not listed or ender_spot(obs, { id }, x, y) ~= nil
    if taken_n >= 256 then taken_at, taken_n = {}, 0 end
    taken_at[key], taken_n = known, taken_n + 1
  end
  return known
end
local BY = 300             -- yards: so near it is looked at all the same
-- Once. Come there in vain, or no way there, it is left for a day, unless
-- somebody is seen there who takes a quest. Ten residents working in the Badlands
-- went up the mountain over Uldaman again and again for quest 2398, whose taker
-- is inside; one stood on a shelf there for a hundred minutes (Tirion, 26 Dec).
local A_DAY = 345600

-- A finished quest whose way ends right under or over its taker, on another
-- level: "no", else "yes", or nil while the way is planned. Quest 343: from
-- Stormwind's trade district the way runs 2,284 yards through a level under the
-- city and ends 62 yards below the keep. Characters walked it, stood there, and
-- began again; 114 of 735 newcomers held such a quest (Muradin, 25 Dec). Only
-- an end near the taker on the map says it: a long way cut short elsewhere is
-- the planner's search running out.
local BELOW_FLAT, BELOW = 60, 20
local function reaches_taker(obs, goal)
  if not wb.path then return "yes" end
  local spot = goal.z and goal or ender_spot(obs, { goal.quest }, goal.x, goal.y)
  if not (spot and spot.z) then return "yes" end
  local route, no = wb.path(spot.x, spot.y, spot.z)
  if not route then return not (no and string.find(no, "planning", 1, true)) and "yes" or nil end
  local last = route.partial and route.points and route.points[#route.points]
  if not last then return "yes" end
  local flat = math.sqrt((last[1] - spot.x) ^ 2 + (last[2] - spot.y) ^ 2)
  local high = math.abs((last[3] or spot.z) - spot.z)
  if not (flat < BELOW_FLAT and high > 8 and math.sqrt(flat ^ 2 + high ^ 2) > BELOW) then return "yes" end
  -- A gap in the map that travel.to knows and crosses by itself (the keep's
  -- stairs, quest 343): a table. False: none. Nil: not planned yet.
  local tv = include("travel")
  if not tv.gap_to then return "no", last[3] end
  local gap = tv.gap_to(obs, { map = goal.map, x = spot.x, y = spot.y, z = spot.z })
  if gap == nil then return nil end
  return gap and "yes" or "no", last[3]
end

-- Such a quest rests an hour, then four at a time: from another side there may
-- be a way (Elnsyn came by the gate and handed 343 in).
local function rests_below(obs, id)
  local b = store().below and store().below[id]
  return b and obs.tick >= b.at and obs.tick < b.till or false
end

-- Before a hand-in trip: the planned way, every 40 yd past the first 60,
-- through travel's own ground test. True when it passes; false and why when
-- ground over us lies on it or there is no way; nil while it is planned.
-- On hw, 12:00-14:20, 9 of 18 trips begun were refused by travel's judge on
-- the way and 4 more found no way on, some in fifteen seconds (Thrall:
-- begin no trip whose way is not passed).
-- Whether travel.to would fly there from here (travel.flies, Muradin). The answer
-- is kept a minute a place: it is asked while goals are weighed.
local function flown(obs, x, y)
  local tv = include("travel")
  if not tv.flies then return false end
  local q = store()
  local key = trip_key(obs.map, x, y)
  q.flown = type(q.flown) == "table" and q.flown or {}
  local f = q.flown[key]
  if not (f and obs.tick >= f.at and obs.tick - f.at < 240) then
    f = { at = obs.tick, yes = tv.flies(obs, { map = obs.map, x = x, y = y }) and true or false }
    q.flown[key] = f
  end
  return f.yes
end

-- Whether a spell of ours carries us near a place (jump.lua). With its taker's height, or the way on from there is not judged.
local function carried(obs, id, x, y, z)
  if not z then
    local spot = ender_spot(obs, { id }, x, y)
    z = spot and spot.z
  end
  local tv = include("travel")
  return tv.jumps and tv.jumps().serves(obs, { map = obs.map, x = x, y = y, z = z }) ~= nil
end

local function way_passes(obs, goal)
  local tv = include("travel")
  if tv.jumps and tv.jumps().serves(obs, goal) then return true end
  -- Flown, not walked: the ground between is not ours to judge; the walk to
  -- the flight master is judged by travel.lua as any other.
  if flown(obs, goal.x, goal.y) then return true end
  if not (wb.path and wb.ground_levels and tv.hot) then return true end
  -- A goal with no height (a hub's place): our own, as travel plans it.
  -- wb.path raised "number expected, got nil" on four residents (Tirion, 24 Dec).
  local route, no = wb.path(goal.x, goal.y, goal.z or obs.z)
  if not route then
    if no and string.find(no, "planning", 1, true) then return nil end
    if no == nil then return true end                -- unknown, as travel's judge: the walk's business
    -- Our height is only a guess at its: travel.to tries others.
    if not goal.z and string.find(no, "not on walkable", 1, true) then return true end
    return false, "no way there (" .. tostring(no) .. ")"
  end
  local ax, ay, walked, at = obs.x, obs.y, 0, 60
  for _, p in ipairs(route.points or {}) do
    local len = math.sqrt((p[1] - ax) ^ 2 + (p[2] - ay) ^ 2)
    while len > 0 and at <= walked + len do
      local f = (at - walked) / len
      local x, y = ax + f * (p[1] - ax), ay + f * (p[2] - ay)
      if tv.hot(obs, obs.map, x, y) then return false, string.format("ground over us on the way at %.0f %.0f", x, y) end
      at = at + 40
    end
    walked, ax, ay = walked + len, p[1], p[2]
  end
  return true
end
M.way_passes = way_passes   -- for dev/brain-checks/trip.lua

-- Where a hand-in trip came to its end with no way on, short of the taker (Dunhil, 33:
-- three times in ninety minutes up the same spur by Thunder Bluff, 1,027 yd short, for
-- three takers near each other, and home by the hearthstone each time, 26 Dec). At the
-- same level no trip is begun again to that taker, or to one nearer to it than the
-- spur was, while we stand nearer to the spur or to where that trip began than to the
-- taker: from its far side the way is another. A new level opens other ways too.
local function off_xy(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function ended_short(obs, q, map, x, y)
  local list = type(q.short_ends) == "table" and q.short_ends or {}
  for _, e in ipairs(list) do
    if e.map == map and map == obs.map and e.level == obs.level and off_xy(x, y, e.gx, e.gy) < off_xy(e.x, e.y, e.gx, e.gy) and
       off_xy(x, y, e.gx, e.gy) < off_xy(x, y, e.x, e.y) and
       math.min(off_xy(obs.x, obs.y, e.x, e.y), off_xy(obs.x, obs.y, e.fx, e.fy)) < off_xy(obs.x, obs.y, e.gx, e.gy) then return true end
  end
  return false
end
M.ended_short = ended_short
local function mark_short(obs, q, trip)
  local from = trip.from
  if type(from) ~= "table" or off_xy(obs.x, obs.y, trip.x, trip.y) >= off_xy(from.x, from.y, trip.x, trip.y) then return end      -- it led nowhere yet
  local list = {}
  for _, e in ipairs(type(q.short_ends) == "table" and q.short_ends or {}) do
    if e.level == obs.level and not (e.map == trip.map and e.gx == trip.x and e.gy == trip.y) then list[#list + 1] = e end
  end
  list[#list + 1] = { map = trip.map, x = obs.x, y = obs.y, gx = trip.x, gy = trip.y, fx = from.x, fy = from.y, level = obs.level }
  q.short_ends = list
  wb.log(string.format("the way to %.0f %.0f ended at %.0f %.0f %.0f, %.0f yd short: not again at this level from this side", trip.x, trip.y, obs.x, obs.y, obs.z or 0,
                       off_xy(obs.x, obs.y, trip.x, trip.y)))
end

local function begin_trip(obs, q, goal, d)
  local ids = trip_quests(obs, goal.map, goal.x, goal.y)
  if #ids == 0 then ids = { goal.quest } end
  local spot = ender_spot(obs, ids, goal.x, goal.y)
  if spot then goal.x, goal.y, goal.z = spot.x, spot.y, spot.z or goal.z end
  local key = trip_key(goal.map, goal.x, goal.y)
  q.trip = { map = goal.map, x = goal.x, y = goal.y, z = goal.z, key = key, quests = ids, at = obs.tick, deaths = {}, from = { x = obs.x, y = obs.y } }
  wb.log(string.format("hand-in trip begun to %.0f %.0f for quests %s: %.0f yd", goal.x, goal.y, table.concat(ids, ", "), d))
  -- Carried there by a spell of ours: nobody is called, nobody else could come along.
  local tv, peers = include("travel"), 0
  if tv.jumps and tv.jumps().serves(obs, goal) then return end
  for peer in pairs(memory.band and memory.band.ours or {}) do
    wb.tell(peer, string.format("%s %s %d %.0f %.0f %.0f %.0f", CALL, table.concat(ids, ","), goal.map, goal.x, goal.y, obs.x, obs.y))
    peers = peers + 1
  end
  if peers > 0 then q.trip.wait_till = obs.tick + 60 end    -- fifteen seconds for an answer
end

-- A call we can answer: we hold one of its quests finished, stand within
-- TRIP_CALL of the caller and are on no trip elsewhere. Then we meet the
-- caller first and go on with it.
local function answer_calls(obs, q)
  if not q.calls then return end
  for peer, c in pairs(q.calls) do
    c.seen = c.seen or obs.tick
    if obs.tick - c.seen > 240 or obs.tick < c.seen then q.calls[peer] = nil
    elseif c.map == obs.map and not q.trip and math.sqrt((c.cx - obs.x) ^ 2 + (c.cy - obs.y) ^ 2) < TRIP_CALL then
      local mine = trip_quests(obs, c.map, c.x, c.y)
      if #mine > 0 and not (q.short_ends and M.ended_short(obs, q, c.map, c.x, c.y)) then
        -- The call names no height; the taker's own is known here as well. Without
        -- it one far below the place finds no way there at once (25 Dec).
        local spot = ender_spot(obs, mine, c.x, c.y)
        q.trip = { map = c.map, x = c.x, y = c.y, z = spot and spot.z, key = trip_key(c.map, c.x, c.y), quests = mine, at = obs.tick, deaths = {}, from = { x = obs.x, y = obs.y },
                   meet = { x = c.cx, y = c.cy }, leader = peer }
        q.goal = nil
        wb.tell(peer, JOIN .. " " .. table.concat(mine, ","))
        wb.log(string.format("joining %s's hand-in trip to %.0f %.0f for quests %s", peer, c.x, c.y, table.concat(mine, ", ")))
      end
      q.calls[peer] = nil
    end
  end
end

-- The caller waits for those who answered, up to a minute and a half, until
-- each stands within TRIP_MEET; with no answer in fifteen seconds it goes alone.
local function waiting(obs, trip)
  if trip.wait_till and trip.mates and not trip.extended then trip.extended, trip.wait_till = true, trip.at + 360 end
  if not trip.wait_till or obs.tick >= trip.wait_till then trip.wait_till = nil return false end
  if not trip.mates then return true end
  for name in pairs(trip.mates) do
    local near = false
    for _, u in ipairs(obs.units) do
      if u.name and string.lower(u.name) == name and (u.distance or 99) < TRIP_MEET then near = true end
    end
    if not near then return true end
  end
  trip.wait_till = nil
  return false
end

local function round(obs, go)
  local q = store()
  q.been = q.been or {}
  answer_calls(obs, q)
  local trip = q.trip
  if trip then
    local live = trip.map == obs.map and obs.tick >= trip.at and obs.tick - trip.at < 14400
    local left = {}
    for _, id in ipairs(live and trip.quests or {}) do
      local quest = in_log(obs, id)
      if quest and quest.complete then left[#left + 1] = id end
    end
    -- Handed in: said once each; the trip is done when none is left.
    if live then
      for _, id in ipairs(trip.quests) do
        local kept = false
        for _, l in ipairs(left) do if l == id then kept = true end end
        if not kept then wb.log(string.format("hand-in trip: quest %d handed in", id)) end
      end
    end
    if #left == 0 then
      if live then wb.log(string.format("hand-in trip done at %.0f %.0f after %.0f min", trip.x, trip.y, (obs.tick - trip.at) / 240)) end
      q.trip, trip = nil, nil
    else
      trip.quests = left
    end
  end
  -- At the taker's spot half a minute and nobody took them (of 171 that were
  -- taken after the arrival, 26 Dec, three in four were within 25 s): given up
  -- for an hour, and from the second time on for good: only in passing then
  -- (talk). 310's barrel in Kharanos stands there only while its guard is away:
  -- walked to in vain 2,262 times and never once taken. Of 4,797 trips after two
  -- in vain 135 were paid (one in ten of the second trips), so a hand-in costs 35
  -- trips of ten minutes: more than any quest pays. Without the 65 quests nobody
  -- was ever paid for on a trip, one in 14.
  if trip and trip.at_hub and obs.tick - trip.at_hub > 120 then
    q.trip_off = q.trip_off or {}
    q.trip_none = type(q.trip_none) == "table" and q.trip_none or {}
    local times = (q.trip_none[trip.key] or 0) + 1
    q.trip_none[trip.key] = times
    q.trip_off[trip.key] = obs.tick + (times > 1 and math.huge or 14400)
    wb.log(string.format("hand-in trip at %.0f %.0f: nobody took quests %s, given up for %s", trip.x, trip.y, table.concat(trip.quests, ", "),
                         times > 1 and "good" or "an hour"))
    q.trip, q.goal, trip = nil, nil, nil
  end
  if trip and waiting(obs, trip) then
    if obs.moving then wb.stop() end
    return true
  end
  if trip and trip.meet then
    if apart(trip.meet, obs) > TRIP_MEET and obs.tick - trip.at < 720 and
       go(obs, { map = obs.map, x = trip.meet.x, y = trip.meet.y, z = obs.z }, 10) == "going" then return true end
    trip.meet = nil
  end
  local goal = q.goal
  if goal then
    local quest = in_log(obs, goal.quest)
    -- A goal picked before a death closed its ground is not kept (Dundan,
    -- 26, died at Bael'dun again 14 minutes after the first, 23 Dec).
    if goal.map ~= obs.map or not quest or quest.complete ~= goal.complete or shelved(obs, quest) or
       deadly(obs, goal, goal.complete and danger() / 2) then
      -- Left behind by the partner on the way there: four times in ten minutes, and it waits (blocked).
      if quest and goal.map == obs.map and wants_partner(obs, quest) then blocked(obs, goal, "no partner beside us") end
      goal, q.goal = nil, nil
    end
  end
  if not goal and trip then
    goal = { map = trip.map, x = trip.x, y = trip.y, z = trip.z, quest = trip.quests[1], complete = true,
             key = "e" .. trip.quests[1] .. ":" .. math.floor(trip.x / 15) .. ":" .. math.floor(trip.y / 15), trip = true }
    q.goal = goal
  end
  if not goal then
    local least, far, farthest, work, work_d
    local shut = shut_ground(obs)
    -- Whether we may go to a place at all: its key, or nil. Asked last, and only
    -- of a place that would be the best so far: no other can be chosen, whatever
    -- the answer (Nensyn, 25 Dec: half its Lua went on this, forty places a quest).
    local function open(quest, map, x, y, z)
      if quest.complete and taken_inside(obs, quest.id) then return nil end
      if out_of_reach(map, { x = x, y = y, z = z }) then return nil end     -- Up on Thunder Bluff: no lifts yet.
      -- On the bed of a sea we have found we only swim on top of.
      local sea = q.sea
      if sea and sea.map == map and z and z < sea.z - 6 and math.abs(sea.x - x) + math.abs(sea.y - y) < 800 then return nil end
      -- Who takes a finished one may stand at the edge of such a place: half as wide then.
      if shut(x, y, quest.complete) then return nil end
      local key = (quest.complete and "e" or "d") .. quest.id .. ":" .. math.floor(x / 15) .. ":" .. math.floor(y / 15)
      if q.been[key] and obs.tick < q.been[key] then return nil end
      if quest.complete then
        local d2 = (x - obs.x) ^ 2 + (y - obs.y) ^ 2
        local till = q.nobody and q.nobody[key]
        local been = till and obs.tick < till and till - obs.tick <= A_DAY
        if (d2 > BY ^ 2 or been) and d2 <= TRIP_FROM ^ 2 and not takers_at(obs, quest.id, x, y) then return nil end      -- (farther: judged, and said, below)
      end
      return key
    end
    for _, quest in ipairs(obs.quests) do
      local facts = not quest.complete and record_of(obs, quest.id)
      -- Grey work pays next to nothing: not worth a walk across a spent zone.
      local grey = facts and (facts.level or 0) > 0 and facts.level <= obs.level - 6 and not class_quest(quest.id)
      if not quest.failed and not grey and not shelved(obs, quest) and not (quest.complete and rests_below(obs, quest.id)) then
        -- Work above our level waits while there is easier work: 60 yards a level.
        -- A finished one draws us back, more with every minute it is carried about.
        q.ready = q.ready or {}
        if quest.complete then q.ready[quest.id] = math.min(q.ready[quest.id] or obs.tick, obs.tick) else q.ready[quest.id] = nil end
        local vain = q.vain and q.vain[quest.id]        -- Nobody took it where we went: no hurry then.
        local bias = quest.complete and (vain and 0 or -200 - (obs.tick - q.ready[quest.id]) / 4) or facts and math.max(facts.level - obs.level, 0) * 60 or 0
        -- Hub first: a goal far from the last one costs half a yard more per
        -- yard between them, less the nearer the quest is to done (Dungor, 22,
        -- crossed Taurajo, Ratchet, the Crossroads and Mulgore every six
        -- minutes for 617 xp in an hour, 23 Dec). A cost, not a rule: a
        -- nearly done or long finished one far off still wins in time.
        local hop = HOP * (1 - 0.6 * progress(quest))
        places(obs, quest, function(map, x, y, z)
          q.placed = q.placed or {}
          q.placed[quest.id] = true
          if map ~= obs.map then return end
          local d = math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2)
          -- Work more than 1,500 yards off lies in another zone, perhaps one far
          -- above us (Elnnus walked 4,600 yards into Searing Gorge): leave it.
          -- Kept as the last resort by a policy that asks for it (M.far_work,
          -- horde.lua): the nearest of it, up to 4,000 yards and no level
          -- over ours. The ground on the way is judged now (travel.lua). Dunsyn
          -- (21) held three quests of level 20 in the Barrens and hunted by
          -- one town or the next for hours (25 Dec).
          if not quest.complete and d > 1500 then
            local rest = q.work_off and q.work_off[quest.id]
            if rest and q.work_had and q.work_had[quest.id] and had(obs, quest.id) > q.work_had[quest.id] then rest = nil end    -- something was gained there
            if M.far_work and d <= 4000 and facts and (facts.level or 0) > 0 and facts.level <= obs.level and
               not (rest and obs.tick < rest and rest - obs.tick <= 14400) and (not work_d or d < work_d) then
              local key = open(quest, map, x, y, z)
              if not key then return end
              work_d = d
              work = { map = map, x = x, y = y, z = z, key = key, quest = quest.id, complete = quest.complete, distant = true }
            end
            return
          end
          -- A hand-in across two zones waits until the way brings us nearer
          -- (Elndan walked 3,071 yards past Duskwood's level-25 skeletons).
          -- Kept as the hand-in of last resort, up to 4,500 yards: with nothing
          -- nearer to do it is taken, not waited on (Duntok, 28, 23 Dec: two
          -- finished quests held a whole hour while it fought for xp).
          local off = q.trip_off and q.trip_off[trip_key(map, x, y)]
          if quest.complete and d > TRIP_FROM and (off and obs.tick < off or q.short_ends and M.ended_short(obs, q, map, x, y)) then return end
          if quest.complete and d > 2000 then
            -- Up to 8,000 when it is flown: Westfall to Ironforge is 5,700, and
            -- 279 newcomers held a hand-in there (Muradin, 25 Dec).
            local key = (not farthest or d < farthest) and open(quest, map, x, y, z)
            if key and (d <= 4500 or d <= 8000 and flown(obs, x, y) or carried(obs, quest.id, x, y, z)) then
              farthest = d
              far = { map = map, x = x, y = y, z = z, key = key,
                      quest = quest.id, complete = true }
            end
            return
          end
          d = d + bias
          local base = q.base
          if base and base.map == map and obs.tick - base.tick < 4800 then
            d = d + hop * math.sqrt((x - base.x) ^ 2 + (y - base.y) ^ 2)
          end
          local key = (not least or d < least) and open(quest, map, x, y, z)
          if key then
            least = d
            goal = { map = map, x = x, y = y, z = z, key = key, quest = quest.id, complete = quest.complete }
          end
        end)
      end
    end
    if not goal and far then
      goal = far
      wb.log(string.format("nothing nearer to do: handing in quest %d, %.0f yd off", far.quest, farthest))
    end
    if not goal and work then
      goal = work
      wb.log(string.format("nothing nearer to do: to the work of quest %d, %.0f yd off", work.quest, work_d))
    end
    q.goal = goal
    if goal and goal.complete and not q.trip then
      local d = apart(goal, obs)
      local passes, why, spot = true, nil, nil
      -- Takers known, none within 600 yd of the point on this map: they
      -- stand on another continent (Dunbel, Barrens, three times to
      -- -667 -2491 with four of Silverpine's quests: nobody took them).
      if d > TRIP_FROM then
        local listed = false
        for _, who in ipairs(wb.quest_givers and wb.quest_givers(goal.quest) or {}) do
          if who.ender then listed = true end
        end
        spot = ender_spot(obs, { goal.quest }, goal.x, goal.y)
        if listed and not spot then
          passes, why = false, "its taker is not near that point on this map"
        end
      end
      -- A quest's marker on the map has no height, its taker has: the way is
      -- asked to where the taker stands. Elnsyn (20) held five finished quests
      -- and began no trip: at the Wetlands' height the place for quest 310, 397
      -- yd up in Dun Morogh, is under the mountain (25 Dec).
      if d > TRIP_FROM and passes then
        passes, why = way_passes(obs, spot and not goal.z and { map = goal.map, x = spot.x, y = spot.y, z = spot.z } or goal)
      end
      -- A long way takes the planner a while: up to half a minute (Dunbel's
      -- 2,188 yd to the Control Console was still planned after five
      -- seconds, and was rested four hours for it). Still planned then: ten
      -- minutes, not four hours.
      if passes == nil and obs.tick - (q.judging or obs.tick) < 120 then
        q.judging = q.judging or obs.tick
        q.goal = nil                                  -- chosen again next tick, and judged again
        return true
      end
      q.judging = nil
      if d > TRIP_FROM and not passes then
        q.trip_off = q.trip_off or {}
        q.trip_off[trip_key(goal.map, goal.x, goal.y)] = obs.tick + (passes == nil and 2400 or 14400)
        wb.log(string.format("hand-in trip to %.0f %.0f for quest %d not begun: %s", goal.x, goal.y, goal.quest, why or string.format("still planned after half a minute (map %d, from %.0f %.0f %.0f to %.0f %.0f %.0f); again in ten minutes",
                           obs.map, obs.x, obs.y, obs.z, goal.x, goal.y, goal.z or 0)))
        q.goal = nil
        return false
      end
      if d > TRIP_FROM then
        begin_trip(obs, q, goal, d)
        goal.trip = true
        if q.trip.wait_till then return true end
      end
    end
  end
  if not goal then return false end
  -- Asked once a walk (every eighth tick until the planner has said).
  if goal.complete and not goal.trip and not goal.asked and obs.tick % 8 == 0 then
    goal.asked = reaches_taker(obs, goal)
    if goal.asked == "no" then
      q.below = q.below or {}
      local b = q.below[goal.quest]
      q.below[goal.quest] = { at = obs.tick, till = obs.tick + (b and 57600 or 14400) }
      wb.log(string.format("the way to who takes quest %d ends on another level under or over them: not for %s", goal.quest, b and "four hours" or "an hour"))
      q.goal, q.pin = nil, nil
      if obs.moving then wb.stop() end
      return true
    end
  end
  -- Work under the floor we walk on, or over our heads: the same question, asked once we are near. The sapphires of quest
  -- 6563 lie in the cave under Blackfathom's ruins, and no way leads down there: taken up 678 times by the newcomers and
  -- never once done, they ran to and fro on the roof over them (27 Dec: 239 of 670 bouts of turning about, noon to 17:44).
  -- What lies under water is hunted from the surface: only a way that ends well above that, too, is none (the fourth
  -- sapphire, 3.9 yards deep in the cave: Rexxar). Nor where a lift leads.
  if not goal.complete and goal.z and not goal.asked and obs.tick % 8 < 4 and apart(goal, obs) < BELOW_FLAT then
    local height
    goal.asked, height = reaches_taker(obs, goal)
    -- The planner works on one question at a time, and the walk's own put ours out: asked in between, the answer took 30 to
    -- 40 seconds of running to and fro (27 Dec, 18:20 to 19:00). So for a second out of two only ours is asked, and the
    -- body goes on as it was: of 45,600 slow plans that day 99 in 100 took less than half a second.
    if not goal.asked then return true end
    if goal.asked == "no" then
      local _, surface
      if wb.water then _, surface = wb.water(goal.x, goal.y, goal.z) end
      if surface and height and height <= surface + 8 or include("travel").lift_leads(obs, goal) then goal.asked = "yes" end
    end
    if goal.asked == "no" then
      wb.log(string.format("the work of quest %d at %.0f %.0f %.0f is on another level, no way there: not for an hour", goal.quest, goal.x, goal.y, goal.z))
      q.been[goal.key] = obs.tick + 14400
      blocked(obs, goal, "no way")
      q.goal, q.pin = nil, nil
      if obs.moving then wb.stop() end
      return true
    end
  end
  q.base = { map = goal.map, x = goal.x, y = goal.y, tick = obs.tick }
  if not goal.complete then q.toil = { quest = goal.quest, map = goal.map, x = goal.x, y = goal.y, tick = obs.tick } end
  local them = obs.moving and crowd(obs)
  if them then
    if apart(them, goal) > 45 then q.been[goal.key] = obs.tick + 720 end      -- They stand in the way to it.
    q.crowds = q.crowds or {}
    if #q.crowds >= 8 then table.remove(q.crowds, 1) end
    them.till = obs.tick + 720
    table.insert(q.crowds, them)
    if obs.tick - (q.warned or -999) > 40 then wb.log(string.format("too many ahead: around %.0f %.0f", them.x, them.y)) end
    q.warned = obs.tick
    blocked(obs, goal, "camps")
    q.goal = nil
    wb.stop()
    -- On a trip the goal comes straight back: it walked on into them (Dundan,
    -- 26, saw two Astranaar Sentinels of 40 and died 19 yd on, 57 s later).
    -- Guards eight levels over us, or a third crowd in two minutes: given up.
    local trip = goal.trip and q.trip
    if trip then
      trip.crowds = trip.crowds or {}
      local recent = {}
      for _, at in ipairs(trip.crowds) do if obs.tick >= at and obs.tick - at < 480 then recent[#recent + 1] = at end end
      if #recent == 0 or obs.tick - recent[#recent] > 40 then recent[#recent + 1] = obs.tick end
      trip.crowds = recent
      local why = (them.top or 0) >= obs.level + 8 and string.format("enemies of level %d ahead around %.0f %.0f", them.top, them.x, them.y)
                  or #recent >= 3 and string.format("a third crowd ahead in two minutes, around %.0f %.0f", them.x, them.y)
      if why then
        q.trip_off = q.trip_off or {}
        q.trip_off[trip.key] = obs.tick + 14400
        wb.log(string.format("hand-in trip to %.0f %.0f given up for an hour: %s", trip.x, trip.y, why))
        q.trip = nil
      end
    end
    return true
  end
  -- Not into the middle of them: from here we see who stands alone.
  local state = go(obs, goal, goal.complete and 6 or 25)
  -- A hand-in close by whose way ends short of it (up on a ledge): no way, at
  -- once, not after a minute pressed against the rock.
  if goal.complete and state == "going" and obs.tick % 8 == 0 and M.ends_short(obs, goal) then state = "stuck" end
  -- A minute without moving two yards while the way says "going": pressed
  -- against something (Elnzin, six minutes at Sentinel Hill's tower). Give it up.
  local pin = q.pin
  if state ~= "going" or not pin or pin.key ~= goal.key or include("lifts").waits(obs) or math.abs(obs.x - pin.x) + math.abs(obs.y - pin.y) > 2 then
    q.pin = { key = goal.key, x = obs.x, y = obs.y, tick = obs.tick }
  elseif obs.tick - pin.tick > 240 then
    wb.log(string.format("no step towards quest %d for a minute at %.0f %.0f", goal.quest, obs.x, obs.y))
    q.pin = nil
    state = "stuck"
  end
  -- Said once travel's judge has settled on this way, not on the first step
  -- (it decides over the next second or two: "round it", then "not taken").
  local tv = memory.travel
  if goal.trip and q.trip and not q.trip.said and state == "going" and tv and tv.judged and tv.x and
     math.abs(tv.x - goal.x) < 3 and math.abs(tv.y - goal.y) < 3 then
    q.trip.said = true
    wb.log(string.format("hand-in trip to %.0f %.0f: the way passes for level %d", q.trip.x, q.trip.y, obs.level))
  end
  local effort = q.effort and q.effort[goal.quest]
  -- The walk to far work is not time spent on it in vain (ten minutes, shelved).
  if effort and effort.spent and not goal.distant then effort.spent = effort.spent + 1 end
  if state == "going" then
    -- The straight line lied: a mountain is in between. Try elsewhere first.
    local straight = math.sqrt((goal.x - obs.x) ^ 2 + (goal.y - obs.y) ^ 2)
    if obs.moving and not goal.checked then
      goal.checked = obs.tick
    elseif goal.checked and not goal.far and obs.tick - goal.checked >= 4 then
      goal.far = true
      if not goal.complete and obs.moving and obs.move_remaining > 2.5 * straight + 150 then
        q.been[goal.key] = obs.tick + 2400
        if goal.distant then far_off(obs, q, goal, "the way is far longer than the line") end
        q.goal = nil
        wb.stop()
      end
    end
    return true
  end
  if state == "stuck" and goal.z and goal.z < obs.z - 6 and
     math.abs(goal.x - obs.x) + math.abs(goal.y - obs.y) < 12 then
    q.sea = { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
  end
  if state == "stuck" then blocked(obs, goal, "no way") end
  if goal.trip and q.trip then
    local trip = q.trip
    if state == "there" then
      -- Arrived: the taker is talked to (talk goes first each tick); the trip
      -- ends when the quests are handed in, or after half a minute here.
      if not trip.at_hub then
        trip.at_hub = obs.tick
        wb.log(string.format("hand-in trip arrived at %.0f %.0f after %.0f min, %d deaths", trip.x, trip.y, (obs.tick - trip.at) / 240, #trip.deaths))
      end
      return true
    end
    local hot = tv and tv.too_hot and math.abs(tv.too_hot.x - goal.x) < 40 and math.abs(tv.too_hot.y - goal.y) < 40 and obs.tick - tv.too_hot.at < 40
    q.trip_off = q.trip_off or {}
    q.trip_off[trip.key] = obs.tick + 14400
    wb.log(string.format("hand-in trip to %.0f %.0f given up for an hour: %s", trip.x, trip.y,
                         hot and "travel's judge refused the way" or state == "stuck" and "no way on" or tostring(state)))
    if state == "stuck" and not hot then mark_short(obs, q, trip) end
    q.trip = nil
  end
  if goal.distant and state ~= "there" then far_off(obs, q, goal, "no way on") end
  -- There: with nothing gained by it, not again for an hour. Dunzin (27) flew
  -- between Ratchet, where quest 1221 was given and marked, and its home in
  -- Splintertree Post fifteen times in an hour, 640 copper each and no
  -- experience; the quest's work is in a dungeon (25 Dec).
  if goal.distant and state == "there" then
    q.work_off = q.work_off or {}
    q.work_off[goal.quest] = obs.tick + 14400
    q.work_had = q.work_had or {}
    q.work_had[goal.quest] = had(obs, goal.quest)
  end
  local wait = state == "stuck" and 2400 or 720
  -- Still ours when we come again, or no way there at all: rarer each time, to an hour.
  if goal.complete and (state == "there" or state == "stuck") then
    q.vain = q.vain or {}
    q.vain[goal.quest] = (q.vain[goal.quest] or 0) + 1
    wait = math.min(720 * 3 ^ (q.vain[goal.quest] - 1), 14400)
    if goal.key and not takers_at(obs, goal.quest, goal.x, goal.y) then
      q.nobody = q.nobody or {}
      q.nobody[goal.key] = obs.tick + A_DAY
      wb.log(string.format("nobody listed takes quest %d at %.0f %.0f: looked at once (%s), not again for a day", goal.quest, goal.x, goal.y, state))
    end
  end
  q.been[goal.key] = obs.tick + wait
  -- The pin goes with the goal: kept, the same goal taken again from the same
  -- spot, however much later, was "no step for a minute" on its first tick.
  q.goal, q.pin = nil, nil
  q.arrived = state == "there" and { quest = goal.quest, tick = obs.tick } or nil
  return true
end

-- Of all we hold, what does something when used and is not worn.
local usable_of, usable_list
local function usable(obs)
  local held = holdings(obs)
  if usable_of ~= held or held == obs.items then
    usable_of, usable_list = held, {}
    for _, item in ipairs(held) do
      if item.use_spell and not item.worn and item.name then usable_list[#usable_list + 1] = item end
    end
  end
  return usable_list
end
local tools, tools_n = {}, 0

-- An item the quest hands out to be used on its target ("Use the blackjack
-- on lazy peons"): held, does something when used, and named in the text.
local function tool(obs, quest)
  if quest.complete then return nil end
  -- Asked every tick for every quest (M.prey): what can be used of all we hold
  -- is looked out once a tick, and whether a text names it is remembered.
  local list = usable(obs)
  if #list == 0 then return nil end
  local of = tools[quest.id]
  for _, item in ipairs(list) do
    local named = of and of[item.name]
    if named == nil then
      local facts = record_of(obs, quest.id)
      if not facts then return nil end
      named = string.find(string.lower(facts.objectives or ""), string.lower(item.name), 1, true) ~= nil
      if facts.objectives then
        if not of then
          if tools_n >= 64 then tools, tools_n = {}, 0 end              -- quests long done
          of, tools_n = {}, tools_n + 1
          tools[quest.id] = of
        end
        of[item.name] = named
      end
    end
    if named then return item end
  end
end

M.tool = tool

-- "Find Kodo Rock and drink the Earth Sapta": the spirit that takes the quest is
-- seen only by who has drunk. At its spot, with none of its takers in sight, the
-- drink is taken, once a minute at most. Dungor walked to both of the spirit's
-- places in one hour with the sapta in its bags ("nobody took quests 1520"), and
-- "class trip for quest 1520 gave up: not taken at the ender" stood 284 times in
-- the logs of the newcomers and residents (25 Dec).
local SPOT = 40
function M.sip(obs)
  local q = store()
  if q.sip_at and obs.tick >= q.sip_at and obs.tick - q.sip_at < 240 then return obs.casting_spell and true or false end
  for _, quest in ipairs(obs.quests) do
    if quest.complete and not quest.failed then
      local facts = wb.quest(quest.id)
      local text = facts and string.lower(facts.objectives or "") or ""
      if string.find(text, "drink the ", 1, true) then
        local drink
        for _, item in ipairs(holdings(obs)) do
          if item.use_spell and not item.worn and item.name and string.find(text, "drink the " .. string.lower(item.name), 1, true) then drink = item break end
        end
        local near, seen = false, false
        for _, who in ipairs(drink and wb.quest_givers and wb.quest_givers(quest.id) or {}) do
          if who.ender and who.kind ~= "object" then
            for _, p in ipairs(wb.spawns and wb.spawns(who.entry, 4) or {}) do
              if (not p.map or p.map == obs.map) and apart(p, obs) < SPOT and math.abs((p.z or obs.z) - obs.z) < 20 then near = true end
            end
            for _, u in ipairs(obs.units) do if u.entry == who.entry and not u.dead then seen = true end end
          end
        end
        if near and not seen then
          if obs.moving then wb.stop() return true end
          if wb.mounted and wb.mounted() then wb.dismount() return true end
          q.sip_at = obs.tick
          wb.log(string.format("drinking the %s for quest %d", drink.name, quest.id))
          wb.use_item(drink.guid)
          return true
        end
      end
    end
  end
  return false
end

-- Every quest of the hunters' taming chains, per race: three rods, then the
-- lesson in the capital.
local TAMING_CHAIN = {}
for _, id in ipairs({ 6062, 6083, 6082, 6081, 6061, 6087, 6088, 6089, 6064, 6084, 6085, 6086,
                      6063, 6101, 6102, 6103, 9484, 9485, 9486, 9673, 9591, 9592, 9593, 9675 }) do
  TAMING_CHAIN[id] = true
end

-- The beasts of the taming chains, by the name in the rod's spell ("Tame
-- Snow Leopard"): the spell gives no entry, and a beast never seen has no
-- spot of ours to walk to (Mertok and Wyntok held 6084 for hours, far from
-- Dun Morogh's leopards, 24 Dec). Checked against creature_template.
M.TAMED = {
  ["Dire Mottled Boar"] = 3099, ["Surf Crawler"] = 3107, ["Armored Scorpid"] = 3126,             -- Orc, Troll
  ["Adult Plainstrider"] = 2956, ["Prairie Stalker"] = 2959, ["Swoop"] = 2970,                   -- Tauren
  ["Large Crag Boar"] = 1126, ["Snow Leopard"] = 1201, ["Ice Claw Bear"] = 1196,                 -- Dwarf
  ["Webwood Lurker"] = 1998, ["Nightsaber Stalker"] = 2043, ["Strigid Screecher"] = 1996,        -- Night Elf
  ["Crazed Dragonhawk"] = 15650, ["Elder Springpaw"] = 15652, ["Mistbat"] = 16353,               -- Blood Elf
  ["Barbed Crawler"] = 17217, ["Greater Timberstrider"] = 17374, ["Nightstalker"] = 17203,       -- Draenei
}
local ROD_FAR = 6000      -- yd on our own map, as a class trip's reach

-- A hunter's Taming Rod ("Tame Dire Mottled Boar"): its quest shows only the
-- rod, already carried. Use it on the beast its spell names and let the channel
-- run; the quest is done when it ends.
-- Tame Beast in the book (read every ten minutes): the chain has nothing left
-- to give, and the rod is not used (Thrall, 24 Dec: Fentok, 164 presses).
local function knows_tame(obs, q)
  if not q.tame_at or obs.tick - q.tame_at > 2400 then
    q.tame_at, q.tame = obs.tick, false
    for _, sp in ipairs(wb.spellbook and wb.spellbook() or {}) do
      if sp.id == 1515 or sp.name == "Tame Beast" then q.tame = true end
    end
  end
  return q.tame == true
end
M.knows_tame = knows_tame

local function use_rod(obs, go)
  local q = store()
  q.used = q.used or {}
  if obs.class ~= 3 or obs.casting_spell then return false end
  if knows_tame(obs, q) then return false end
  -- Three refusals for the same reason: no more beasts until it is seen to.
  if type(q.rod_stop) == "number" and obs.tick < q.rod_stop then return false end
  -- The beast tamed, the quest is done: the rod waits for the next step's hand-in.
  local open = false
  for _, quest in ipairs(obs.quests) do
    if TAMING_CHAIN[quest.id] and not quest.complete then open = true end
  end
  if not open then return false end
  for _, item in ipairs(holdings(obs)) do
    local f = item.use_spell and not item.worn and item.name and string.find(item.name, "Taming Rod", 1, true) and wb.spell(item.use_spell)
    local beast = f and f.name and string.match(f.name, "^Tame (.+)$")
    -- "No charges remain" (76): the rod is spent. Drop the quest; the trainer
    -- gives it again, with a new rod.
    -- Every other refusal, once per beast and reason; three of one reason
    -- stop the rod for an hour (64 on a mount, 7 a pet out: Fentok's, 10:55).
    if beast then
      q.rod_why = type(q.rod_why) == "table" and q.rod_why or {}
      q.rod_said = type(q.rod_said) == "table" and q.rod_said or {}
      for _, p in ipairs(obs.presses) do
        if p.spell == item.use_spell and p.id > (q.rod_seen or 0) and (p.stage == "failed" or p.stage == "launched") then
          q.rod_seen = p.id
          if p.stage == "launched" then q.rod_why = {}
          elseif p.reason ~= 76 then
            local r = tostring(p.reason)
            local key = tostring(q.rod_beast) .. ":" .. r
            if not q.rod_said[key] then
              q.rod_said[key] = true
              wb.log("the Taming Rod refused on " .. beast .. ": server reason " .. r .. " " .. tostring(p.reason_name or ""))
            end
            q.rod_why[r] = (q.rod_why[r] or 0) + 1
            if q.rod_why[r] >= 3 then
              q.rod_why, q.rod_stop = {}, obs.tick + 14400
              wb.log("the Taming Rod refused three times for reason " .. r .. ": no more beasts for an hour")
              return false
            end
          end
        end
      end
      for _, p in ipairs(obs.presses) do
        if p.spell == item.use_spell and p.stage == "failed" and p.reason == 76 and p.id > (q.rod_spent or 0) then
          q.rod_spent = p.id                     -- The new rod's spell is the same: this press is settled.
          for _, quest in ipairs(obs.quests) do
            if TAMING_CHAIN[quest.id] and wb.quest_drop then
              wb.log("the Taming Rod is spent: dropping quest " .. quest.id .. " to take it again")
              wb.quest_drop(quest.id)
              return true
            end
          end
        end
      end
    end
    if beast then
      local best
      for _, unit in ipairs(obs.units) do
        if unit.name == beast and not unit.dead and not unit.is_player and unit.health == unit.max_health and
           not (q.used[unit.guid] and obs.tick < q.used[unit.guid]) and (not best or unit.distance < best.distance) then
          best = unit
        end
      end
      if best then
        local walked = up_to(obs, best, 20)
        if walked == "no" then q.used[best.guid] = obs.tick + 2400 return false end
        if walked == "there" then
          if obs.moving then wb.stop() return true end
          -- On foot: off the mount, and the press on the next tick we are
          -- down, before anything mounts us again (reason 64, Fentok).
          if wb.mounted and wb.mounted() then wb.dismount() return true end
          wb.log("using the Taming Rod on " .. beast)
          wb.use_item(item.guid, best.guid)
          q.used[best.guid], q.using, q.rod_beast = obs.tick + 240, obs.tick, best.guid
        end
        return true
      end
      -- None in sight: to the nearest place one lives.
      if q.rod_off and obs.tick < q.rod_off then return false end
      -- By the table: the nearest spawn on our map within a class trip's
      -- reach and not in ground over us or the other side's town.
      local known = M.TAMED[beast]
      if known and wb.spawns then
        local tv = include("travel")
        local best, least
        for _, p in ipairs(wb.spawns(known, 8) or {}) do
          local d = math.sqrt((p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2)
          if (not p.map or p.map == obs.map) and d < ROD_FAR and not (tv.hot and tv.hot(obs, obs.map, p.x, p.y)) and (not least or d < least) then
            best, least = p, d
          end
        end
        if best then
          if q.rod_to ~= beast then
            q.rod_to = beast
            wb.log(string.format("to tame a %s: the nearest at %.0f %.0f, %.0f yd", beast, best.x, best.y, least))
          end
          local state = go(obs, { map = obs.map, x = best.x, y = best.y, z = best.z }, 15)
          if state == "going" or state == "planning" or state == "bend" then return true end
          q.rod_off = obs.tick + (state == "stuck" and 2400 or 120)
          return false
        end
        if q.rod_none ~= beast then
          q.rod_none = beast
          wb.log("to tame a " .. beast .. ": none in reach on this map")
        end
      end
      for entry, spots in pairs(q.spots) do
        if spots.name == beast then
          local p = (wb.spawns and wb.spawns(entry, 1) or {})[1] or spots[1]
          if p and (not p.map or p.map == obs.map) then
            local state = go(obs, { map = obs.map, x = p.x, y = p.y, z = p.z }, 15)
            if state == "going" then return true end
            q.rod_off = obs.tick + (state == "stuck" and 2400 or 120)     -- There, and none about: look again soon.
          end
          return false
        end
      end
      return false
    end
  end
  return false
end

M.use_rod = use_rod   -- for dev/brain-checks/rod_on_foot.lua

local function use_tools(obs)
  local q = store()
  q.used = q.used or {}
  if obs.casting_spell then return q.using ~= nil and obs.tick - q.using < 80 end
  for _, quest in ipairs(obs.quests) do
    local item = not quest.failed and not shelved(obs, quest) and tool(obs, quest)
    if item then
      for _, o in ipairs(quest.objectives) do
        if not o.done and o.kind ~= "item" then
          for _, thing in ipairs(o.kind == "creature" and obs.units or obs.objects) do
            local used = q.used[thing.guid]
            if (thing.entry == o.id or o.kind == "creature" and not thing.dead and meant(quest, o, thing.name)) and
               not (used and obs.tick < used) then
              local walked = up_to(obs, thing, 5)
              if walked == "no" then
                q.used[thing.guid] = obs.tick + 2400
                return false
              elseif walked == "there" then
                wb.use_item(item.guid, thing.guid)
                q.used[thing.guid], q.using = obs.tick + 240, obs.tick
                local e = q.effort and q.effort[quest.id]      -- A dozen uses that count for nothing are enough.
                if e and e.spent then e.spent = e.spent + 200 end
              end
              return true
            end
          end
        end
      end
      -- Nothing to aim it at: use it where the quest's map sent us.
      if q.arrived and q.arrived.quest == quest.id and obs.tick - q.arrived.tick < 8 and not obs.moving then
        q.arrived, q.using = nil, obs.tick
        wb.use_item(item.guid)
        return true
      end
    end
  end
  return false
end

-- A quest that asks for one of our own spells ("Unleash an Arcane Torrent on
-- a Mana Wyrm"): cast it at, or beside, whoever the text names.
-- The answer for a quest and objective is remembered until we learn a spell:
-- M.prey asks it on every tick for every creature still to kill, and each
-- ask built the quest's table, lowered its texts and searched them for every
-- spell we know (after #652 a quarter of Zosdan's samples and 25 wb.quest
-- calls a tick: "brain profile", 24 Dec). Not while the quest's text has not come.
local tricks, trick_count = {}, -1
local tricked, tricked_quests = {}, 0
local function trick(quest, objective)
  if wb.spell_count() ~= trick_count then
    trick_count, tricks = wb.spell_count(), {}
    tricked, tricked_quests = {}, 0
    for _, s in ipairs(wb.spellbook() or {}) do
      if not s.passive and #s.name > 4 then tricks[#tricks + 1] = s end
    end
  end
  local of = tricked[quest.id]
  local known = of and objective.id and of[objective.id]
  if known then return known.best or nil, known.text end
  local facts = wb.quest(quest.id)
  local text = facts and string.lower(facts.objectives or "") or ""
  for _, need in ipairs(facts and facts.needs or {}) do
    if need.target == objective.id then text = text .. " " .. string.lower(need.text or "") end
  end
  local best
  for _, s in ipairs(tricks) do
    if word_in(s.name, text) and (not best or s.level > best.level) then best = s end
  end
  if facts and quest.id and objective.id then
    if not of then
      if tricked_quests >= 64 then tricked, tricked_quests = {}, 0 end     -- quests long done
      of, tricked_quests = {}, tricked_quests + 1
      tricked[quest.id] = of
    end
    of[objective.id] = { best = best or false, text = text }
  end
  return best, text
end

M.trick = trick

local function use_tricks(obs)
  local q = store()
  if obs.casting_spell or (q.tricked and obs.tick - q.tricked < 12) then return false end
  for _, quest in ipairs(obs.quests) do
    if not quest.complete and not quest.failed then
      for _, o in ipairs(quest.objectives) do
        local spell, text
        if o.kind == "creature" and not o.done then spell, text = trick(quest, o) end
        if spell and wb.cooldown(spell.id) == 0 and obs.tick >= (q.trick_ready and q.trick_ready[spell.id] or 0) then
          local facts = wb.spell(spell.id)
          local reach = facts.range > 5 and math.min(facts.range, facts.range_friend > 0 and facts.range_friend or 99, 25) or 5
          for _, unit in ipairs(obs.units) do
            if not unit.is_player and not unit.dead and unit.name and unit.npc_flags == 0 and word_in(unit.name, text) and
               not (q.wrong[unit.guid] and obs.tick < q.wrong[unit.guid]) then
              local walked = up_to(obs, unit, reach)
              if walked == "no" then
                q.wrong[unit.guid] = obs.tick + 2400
                return false
              elseif walked == "there" then
                q.tricked = obs.tick
                q.trick_ready = q.trick_ready or {}      -- The server does not always say what a cooldown is.
                q.trick_ready[spell.id] = obs.tick + (facts.cooldown or 0) * 4 + 8
                q.tries = q.tries or {}
                q.tries[unit.guid] = (q.tries[unit.guid] or 0) + 1
                if q.tries[unit.guid] >= 4 then q.wrong[unit.guid], q.tries[unit.guid] = obs.tick + 2400, nil end
                wb.cast(spell.id, facts.range > 5 and unit.guid or obs.guid)
              end
              return true
            end
          end
        end
      end
    end
  end
  return false
end

-- Notices when a quest we handed in has left the log.
local function settle(obs, q)
  if q.handing and not in_log(obs, q.handing.id) then
    q.done = q.done + 1
    q.finished = q.finished or {}
    q.finished[q.handing.id] = true
    q.rounds = 0
    q.skip = {}                  -- The next in the chain may be on offer where nothing was before.
    local facts = wb.quest(q.handing.id)
    q.handing = nil
    if facts and (facts.next or 0) > 0 then
      for _, who in ipairs(wb.quest_givers and wb.quest_givers(facts.next) or {}) do
        if not who.ender and type(q.offer_none) == "table" and q.offer_none[who.entry] then
          q.offer_none[who.entry] = nil
          if q.called then q.called[who.entry] = nil end
        end
      end
    end
  end
end

-- To a giver we passed who had something for us.
-- One we have set out for is seen through, though the road first leads away
-- from it. Asked afresh each tick, the 500 yards were a line to pace on: Dungor
-- stepped to and fro over it for seventeen minutes, 497 yd from Mebok Mizzyrix
-- to 501, where the round's own goal took it back (hw, 25 Dec). Each turn was a
-- new journey to travel.lua, whose "no nearer for a minute" so never came.
local OFFER_NEAR, OFFER_LOST = 500, 1000     -- set out within the one, given up beyond the other

-- A giver not got to is left for longer each time at this level: ten minutes,
-- an hour, four hours. Ebru and Nalpak stand five yards apart on the ledge over
-- the Wailing Caverns, where every way ends 14 yd short: fifty-eight newcomers
-- stood under them at 11:12 on 25 Dec, going for the one and the other in turn,
-- and "cannot reach Ebru" was in the newcomers' logs 3,336 times.
local OFFER_REST = { 2400, 14400, 57600 }
M.OFFER_NEAR, M.OFFER_REST, M.LOG_FULL = OFFER_NEAR, OFFER_REST, LOG_FULL       -- for quest_places.lua
local function offer_vain(obs, q, entry)
  q.offer_vain = q.offer_vain or {}
  local v = q.offer_vain[entry]
  if not v or v.level ~= obs.level then v = { n = 0, level = obs.level } q.offer_vain[entry] = v end
  v.n = math.min(v.n + 1, #OFFER_REST)
  q.called[entry], q.offer_pin, q.offer_out = obs.tick + OFFER_REST[v.n], nil, nil
end

-- One we came to who still shows an offer has nothing we take: talk goes first each tick, and took what there was.
-- With five minutes' rest the givers of a town were a tour without end: nine newcomers of 26 to 31 went round Stormwind
-- from 04:30 to 05:15 without a point of experience, from Clavicus Knavingham (silk for level 60, shown from 26) to
-- Mathias Shaw, Collin Mauren and Shoni, and each way out led by the next within 500 yd (28 Dec). So the same rests as
-- above. A list of its own: quest_places.lua reads offer_vain as "never got there". Not in sight, it refused nothing:
-- five minutes as ever. (With six open quests a giver come to is still asked: talk takes until the log is full.)
local function offer_none(obs, q, entry)
  local seen = false
  for _, u in ipairs(obs.units) do if u.entry == entry then seen = true end end
  for _, o in ipairs(obs.objects) do if "o" .. tostring(o.entry) == entry then seen = true end end      -- (quest_places.lua's key for a thing)
  if not seen then return 1200 end
  q.offer_none = type(q.offer_none) == "table" and q.offer_none or {}
  local v = q.offer_none[entry]
  if not v or v.level ~= obs.level then v = { n = 0, level = obs.level } q.offer_none[entry] = v end
  v.n = math.min(v.n + 1, #OFFER_REST)
  return OFFER_REST[v.n]
end

-- Whether the way to a giver close by ends short of it: how many yards, or nil
-- (it does not, or the planner has not said yet). Close by only: a long way cut
-- short is the planner's search running out.
local function ends_short(obs, g)
  if not (wb.path and g.z) or apart(g, obs) > 60 then return nil end
  local route = wb.path(g.x, g.y, g.z)
  local last = route and route.partial and route.points and route.points[#route.points]
  if not last then return nil end
  local d = math.sqrt((last[1] - g.x) ^ 2 + (last[2] - g.y) ^ 2 + ((last[3] or g.z) - g.z) ^ 2)
  return d > 10 and d or nil
end

M.ends_short = ends_short   -- for M.round, above

-- A policy that would rather keep away from some ground sets this: function(obs, place) -> true.
-- New quests there come after every other within reach, hunting grounds there unless the other is 2,000 yards
-- further: a ground is given up after five minutes' walk. What is in the log is worked as ever.
M.last = nil
local LAST_OFFER, LAST_GROUND = 100000, 2000
local function put_last(obs, x, y, yards) return M.last and M.last(obs, { map = obs.map, x = x, y = y }) and yards or 0 end

local function offered(obs, go)
  local q = store()
  local best, least
  local out = q.offer_out
  if out then
    local g, tried = q.givers[out.entry], q.called and q.called[out.entry]
    -- A minute without a step towards it (a fight, an errand): chosen afresh.
    if g and g.mark == "offer" and g.map == obs.map and not (tried and obs.tick < tried) and
       obs.tick >= out.tick and obs.tick - out.tick <= 240 and not deadly(obs, g) then
      if apart(g, obs) < OFFER_LOST then best = out.entry
      else
        q.called = q.called or {}
        q.called[out.entry] = obs.tick + 2400
      end
    end
    if not best then q.offer_out = nil end
  end
  if not best then
    for entry, g in pairs(q.givers) do
      local tried = q.called and q.called[entry]
      -- Not into ground closed to us: Dunnus went for Tallow's quests in
      -- Tarren Mill forty minutes into the hour the town was closed to it.
      if g.mark == "offer" and g.map == obs.map and not (tried and obs.tick < tried) and not deadly(obs, g) then
        local d = apart(g, obs)
        if d < OFFER_NEAR then
          d = d + put_last(obs, g.x, g.y, LAST_OFFER)
          if not best or d < least then best, least = entry, d end
        end
      end
    end
  end
  if not best or #obs.quests >= LOG_FULL then return false end
  q.called = q.called or {}
  -- Asked once in five seconds, once we are close.
  local asked = q.offer_out and q.offer_out.asked
  if not asked or obs.tick - asked >= 20 then
    asked = obs.tick
    local short = ends_short(obs, q.givers[best])
    if short then
      wb.log(string.format("cannot reach %s for its quests: the way ends %.0f yards short", q.givers[best].name or "a quest giver", short))
      offer_vain(obs, q, best)
      return false
    end
  end
  q.offer_out = { entry = best, tick = obs.tick, asked = asked }
  local state = go(obs, q.givers[best], 6)
  -- "Going" without a step for fifteen seconds: out of reach (Dunfay, Ebru's ledge).
  local pin = q.offer_pin
  if state ~= "going" or obs.moving or include("lifts").waits(obs) or not pin or pin.entry ~= best or obs.tick - (pin.seen or 0) > 4 then
    q.offer_pin = { entry = best, tick = obs.tick, seen = obs.tick }
  elseif obs.tick - pin.tick > 60 then
    wb.log("cannot reach " .. (q.givers[best].name or "a quest giver") .. " for its quests: later")
    offer_vain(obs, q, best)
    return false
  else pin.seen = obs.tick end
  if state == "going" then return true end
  if state == "stuck" then offer_vain(obs, q, best) return true end
  q.called[best], q.offer_out = obs.tick + offer_none(obs, q, best), nil
  if q.offer_vain then q.offer_vain[best] = nil end
  return true
end

-- How many quests there is something to do for now.
-- Taken on another continent: its work and its taker are most likely there
-- too (Dunbel, off the zeppelin in Orgrimmar, spent five minutes searching
-- Durotar for quest 375 of Silverpine). Neither sought nor counted here.
local function elsewhere(obs, quest)
  local from = store().from[quest.id]
  return from ~= nil and from.map ~= nil and from.map ~= obs.map
end
M.elsewhere = elsewhere

function M.at_hand(obs)
  local n = 0
  for _, quest in ipairs(obs.quests) do
    if not quest.failed and not elsewhere(obs, quest) and not shelved(obs, quest) then n = n + 1 end
  end
  return n
end

M.offered = offered   -- for dev/brain-checks/townsfolk.lua

-- A town's offers, for whoever has just come to it: the known ones first, then
-- a look round for more. False when the log is full enough or all has been seen.
function M.survey(obs, go, town, limit)
  if talk(obs) then return true end
  if #obs.quests >= 8 then return false end
  return offered(obs, go) or M.explore(obs, go, town, limit, true)
end

-- Come to a place for its quests (quest_places.lua): to each giver known there who has not been asked.
function M.look_round(obs, go) return talk(obs) or offered(obs, go) end

-- Only what those in sight have for us or take from us: on a walk that is not to be left (first_walk.lua).
function M.talk(obs) return talk(obs) end

-- A finished quest whose taker is near goes before errands: what it pays often
-- pays the repair. Once begun it is seen through; one refused there is no hurry.
function M.deliver(obs, go)
  local q = store()
  local goal = q.goal
  if not (goal and goal.near) then
    if obs.tick % 8 ~= 0 then return false end
    local least = 250
    goal = nil
    for _, quest in ipairs(obs.quests) do
      if quest.complete and not quest.failed and not (q.vain and q.vain[quest.id]) and not rests_below(obs, quest.id) then
        places(obs, quest, function(map, x, y, z)
          if map ~= obs.map then return end
          local d = apart({ x = x, y = y }, obs)
          local key = "e" .. quest.id .. ":" .. math.floor(x / 15) .. ":" .. math.floor(y / 15)
          if d < least and not (q.been and q.been[key] and obs.tick < q.been[key]) and
             not deadly(obs, { x = x, y = y }, danger() / 2) and not crowded(obs, { x = x, y = y }) then
            goal, least = { map = map, x = x, y = y, z = z, key = key, quest = quest.id, complete = true, near = true }, d
          end
        end)
      end
    end
    if not goal then return false end
    q.goal = goal
  end
  if talk(obs) then q.busy = "talk" return true end
  if round(obs, go) then q.busy = "deliver" return true end
  return false
end

-- Start afresh from a town: the places we turned back from and the crowds we
-- met are forgotten.
function M.fresh(obs)
  local q = store()
  q.been, q.crowds, q.graze, q.graze_off, q.no_way = {}, {}, nil, nil, nil
end

-- How far a hunting ground is by the way. The straight line until a way there, or to one beside it, is known: then by that
-- way, and on from there. Beside: nearer to that one than we were to it, for it lies behind the same mountain.
local function by_the_way(obs, ways, p)
  local far = apart(p, obs)
  for _, w in ipairs(ways) do
    local on = apart(p, w)
    if on < w.line then far = math.max(far, w.way + on + math.sqrt((w.fx - obs.x) ^ 2 + (w.fy - obs.y) ^ 2)) end
  end
  return far
end

-- What became of the grounds we chose, for the log once an hour: 86 of 100 are left without experience (all newcomers,
-- 28 Dec, 01:00 to 03:00), and nothing said why. For each reason how many, the minutes spent walking to them, and the
-- minutes until the next was chosen. A ground is judged when the next one is chosen: experience may come after the arrival.
local function close_ground(obs, q)
  local last = q.graze_open
  q.graze_open = nil
  if type(last) ~= "table" or type(last.since) ~= "number" or obs.tick < last.since then return end
  local stats = memory.stats or {}
  local why = (stats.xp or 0) > last.xp and "experience" or (stats.deaths or 0) > last.deaths and "killed" or last.why or "other work"
  if type(q.grounds) ~= "table" then q.grounds = { since = last.since, why = {} } end
  local g = q.grounds.why[why] or { 0, 0, 0 }
  q.grounds.why[why] = g
  g[1], g[2], g[3] = g[1] + 1, g[2] + last.spent, g[3] + obs.tick - last.since
  if obs.tick >= q.grounds.since and obs.tick - q.grounds.since < 14400 then return end
  local all = {}
  for reason, n in pairs(q.grounds.why) do all[#all + 1] = string.format("%s %d %.1f/%.1f", reason, n[1], n[2] / 240, n[3] / 240) end
  table.sort(all)
  wb.log("grounds left, number and minutes walking/in all: " .. table.concat(all, "; "))
  q.grounds = nil
end
local function open_ground(obs, q)
  close_ground(obs, q)
  local stats = memory.stats or {}
  q.graze_open = { since = obs.tick, spent = 0, xp = stats.xp or 0, deaths = stats.deaths or 0 }
end
local function why_left(obs, goal, state, still)
  if state == "there" then
    for _, u in ipairs(obs.units) do if u.entry == goal.kind and not u.dead then return "there, some in sight" end end
    return "there, nobody in sight"
  end
  if state == "crowd" then return "crowd" end
  if state == "going" then return "too long" end
  local hot = type(memory.travel) == "table" and memory.travel.too_hot
  if type(hot) == "table" and hot.map == obs.map and math.abs(hot.x - goal.x) < 40 and math.abs(hot.y - goal.y) < 40 and obs.tick - hot.at < 40 then return "way too strong" end
  return still and "no step made" or "no way"
end

-- No quest to work on just now: to where creatures of about our level live, of
-- all those we have seen, the nearest place first. With `easy`, to weaker ones.
function M.graze(obs, go, easy)
  local q = store()
  local goal = q.graze
  if goal and (goal.map ~= obs.map or goal.easy ~= (easy or false)) then goal = nil end
  if q.graze_off and obs.tick < q.graze_off then return false end
  local low, high = obs.level - 3, math.min(obs.level + 1, M.reach(obs))
  if easy then low, high = obs.level - 4, obs.level - 2 end
  -- "deep": down to one above the grey line (level - 5 - level/10 is grey).
  if easy == "deep" then low, high = obs.level - 4 - math.floor(obs.level / 10), obs.level - 2 end
  -- The nearest by the way there, not by the line. Its length is known once we walk (move_remaining): is another then
  -- nearer, to that one, else on to this. A way over 2.5 times the line and 150 yards more was a refusal (21 Dec, no
  -- source), and the ground closed for four minutes: the residents turned from one to the next every 1.7 seconds,
  -- 8,742 times from noon to 20:10 on 26 Dec, and of 6,545 grounds over 800 yd off came to 465 (Tirion's count).
  local ways = type(q.graze_ways) == "table" and q.graze_ways.map == obs.map and q.graze_ways.easy == (easy or false) and q.graze_ways or { map = obs.map, easy = easy or false }
  local held = goal
  if goal and not goal.way and obs.moving and obs.tick - goal.since >= 6 and (obs.move_remaining or 0) > 0 then
    goal.way = obs.move_remaining
    ways[#ways + 1] = { key = goal.key, x = goal.x, y = goal.y, fx = obs.x, fy = obs.y, line = apart(goal, obs), way = goal.way }
    q.graze_ways, goal = ways, nil
    if type(q.graze_open) == "table" then q.graze_open.why = "a nearer one" end      -- unless we stay with it
  end
  if not goal then
    local least
    local side = include("travel").side(obs)
    for entry, spots in pairs(q.spots) do
      if spots.level and spots.level <= high and spots.level >= low then
        for _, p in ipairs(wb.spawns and wb.spawns(entry, 24) or {}) do
          local key = "g" .. math.floor(p.x / 40) .. ":" .. math.floor(p.y / 40)
          local far = by_the_way(obs, ways, p) + (obs.level - spots.level) * 60      -- Those of our level give the most.
          if (not least or far < least) and not (q.been and q.been[key] and obs.tick < q.been[key]) and
             not deadly(obs, p) and not crowded(obs, p) and not (side and include("guarded").at(obs.map, p.x, p.y, side)) then
            far = far + put_last(obs, p.x, p.y, LAST_GROUND)
            if not least or far < least then
              goal, least = { map = obs.map, x = p.x, y = p.y, z = p.z, key = key, kind = entry, since = obs.tick, easy = easy or false, fx = obs.x, fy = obs.y }, far
            end
          end
        end
      end
    end
    if held and held.way and (not goal or goal.key == held.key) then
      goal = held
      if type(q.graze_open) == "table" then q.graze_open.why = nil end
    end
    if not goal then return false end
    -- Come back to one whose way we know: that is the nearest.
    for _, w in ipairs(ways) do if w.key == goal.key then goal.way, q.graze_ways = w.way, nil end end
  end
  if q.graze ~= goal then wb.log(string.format("%s at %.0f %.0f", easy and "earning on weaker creatures" or "no quest to do: creatures of our level", goal.x, goal.y)) open_ground(obs, q) end
  if type(q.graze_open) == "table" then q.graze_open.spent = (q.graze_open.spent or 0) + 1 end
  q.graze, q.been = goal, q.been or {}
  local them = obs.moving and crowd(obs)
  if them then      -- Remember them, as quests do: Dunfay picked 22 places behind one camp in a minute.
    q.crowds = q.crowds or {}
    if #q.crowds >= 8 then table.remove(q.crowds, 1) end
    them.till = obs.tick + 720
    table.insert(q.crowds, them)
  end
  local state = them and "crowd" or go(obs, goal, 25)
  -- "Going" without a step for two seconds: there is no getting there from here.
  goal.still = state == "going" and not obs.moving and not include("lifts").waits(obs) and (goal.still or 0) + 1 or 0
  if goal.still > 8 then state = "far" end
  -- Five minutes, and more for one far off: 1,200 ticks are 2,000 yd on foot.
  -- Dunmir (29), none of its level nearer than that, turned from one ground to
  -- the next every five minutes and reached none: no experience in an hour (26
  -- Dec). The way there, or the line until it is known, at 7 yd a second, and as much again
  -- for bends, lifts and fights on the way.
  local time = 1200
  if goal.fx and goal.fy then time = time + math.max(goal.way or 0, math.sqrt((goal.x - goal.fx) ^ 2 + (goal.y - goal.fy) ^ 2)) * 8 / 7 end
  if state == "going" and obs.tick - goal.since < time then return true end
  if state == "crowd" or state == "far" then wb.stop() end
  local why = why_left(obs, goal, state, goal.still > 8)
  if type(q.graze_open) == "table" then q.graze_open.why = why end
  -- A level from before 28 Dec may be a pet's: with none of the kind met there, the way too long or among such as are over
  -- us, it is forgotten until one of the kind is seen in the wild. Not where there was no way at all: that says something
  -- of the place we stand on. Naxfay, on a ship's deck (28 Dec, 04:59), forgot the bears and owls of Ashenvale one by one.
  local kind = why ~= "crowd" and why ~= "no way" and why ~= "no step made" and goal.kind and q.spots[goal.kind]
  if kind and not kind.wild and kind.level then
    wb.log(string.format("level %d of %s not proven in the wild: no hunting ground until one is seen", kind.level, tostring(kind.name)))
    kind.level = nil
  end
  q.been[goal.key], q.graze, q.graze_ways = obs.tick + 960, nil, nil
  -- Refused at once, again and again: no way to any of them from here. Two minutes without.
  -- Refused too: given up where it was chosen, however long the asking took.
  -- With three ways round tried first it takes two seconds, and Barmir, in
  -- Stormwind with every way north closed, chose 450 grounds an hour (25 Dec).
  -- A crowd ahead before ten yards are walked is a refusal like these: between two camps each choice
  -- turned us round to the other (Zantok, 26 Dec, 16:40: four grounds in seven seconds).
  local here = state ~= "there" and state ~= "going" and goal.fx and (obs.x - goal.fx) ^ 2 + (obs.y - goal.fy) ^ 2 < 100
  q.graze_refused = (obs.tick - goal.since < 3 or here) and (q.graze_refused or 0) + 1 or 0
  q.graze_camps = q.graze_refused > 0 and (state == "crowd" or q.graze_camps) or nil
  if q.graze_refused >= 4 then
    q.graze_off, q.graze_refused = obs.tick + 480, 0
    if q.graze_camps then                   -- no wall: life.lua is not told of one
      q.graze_camps = nil
      wb.log("camps on the way to every ground near here: other work for two minutes")
      return false
    end
    wb.log("no way to creatures of our level from here")
    q.no_way = { prev = q.no_way and q.no_way.last, last = obs.tick }
    return false
  end
  return true
end

-- A hunter of ten without Tame Beast fights alone: to the trainer who starts
-- the chain that teaches it. The rest of the chain is ordinary questing.
local TAMING = { [2] = 6062, [8] = 6062, [6] = 6061, [3] = 6064, [4] = 6063, [11] = 9591, [10] = 9484 }
local function tames(obs)
  for _, s in ipairs(wb.spellbook() or {}) do
    if s.name == "Tame Beast" then return true end
  end
  return false
end
local function pet_lesson(obs, go)
  local q = store()
  local first = TAMING[obs.race]
  if obs.class ~= 3 or obs.level < 10 or not first or (q.lesson_off and obs.tick < q.lesson_off) then return false end
  if obs.tick % 40 == 0 then q.tamer = tames(obs) end
  if q.tamer ~= false then return false end
  for _, quest in ipairs(obs.quests) do                  -- Under way: the round does the rest.
    if TAMING_CHAIN[quest.id] then return false end
  end
  local who = (wb.quest_givers and wb.quest_givers(first) or {})[1]
  local spot = who and wb.spawns and (wb.spawns(who.entry, 1) or {})[1]
  if not spot or (spot.map and spot.map ~= obs.map) then q.lesson_off = obs.tick + 14400 return false end
  local state = go(obs, { map = obs.map, x = spot.x, y = spot.y, z = spot.z }, 5)
  if state == "going" then
    if not q.lesson_said then wb.log(string.format("to the trainer for Tame Beast at %.0f %.0f", spot.x, spot.y)) end
    q.lesson_said = true
    return true
  end
  q.lesson_said = nil
  if state == "stuck" then q.lesson_off = obs.tick + 2400 return false end
  -- There: talk() takes it when he offers; if he does not, an hour before asking again.
  q.lesson_tries = (q.lesson_tries or 0) + 1
  if q.lesson_tries > 40 then q.lesson_off, q.lesson_tries = obs.tick + 14400, 0 end
  return false
end

-- Every minute, what should outlive a restart. One kept table per character
-- is shared by all modules: each rewrites only its own part of it.
function M.save(obs)
  local q = store()
  if not wb.keep or obs.tick - (q.kept_at or -999) < 240 then return end
  q.kept_at = obs.tick
  local k = wb.kept() or {}
  -- At most four places a creature, rounded: the kept file holds 256 KB.
  local spots = {}
  for entry, list in pairs(q.spots) do
    -- Not what has gone grey for us: it is worth nothing now (the spots were
    -- most of each kept file).
    if (list.level or 0) > obs.level - 5 - math.floor(obs.level / 10) then
    local few = { name = list.name, level = list.level, wild = list.wild }
    for i = 1, math.min(4, #list) do
      local p = list[i]
      few[i] = { map = p.map, x = math.floor(p.x), y = math.floor(p.y), z = math.floor(p.z or 0) }
    end
    spots[entry] = few
    end
  end
  -- Falls as ours: travel.lua's old refused, refused_at and pass stay out.
  local falls = {}
  local function yards(v) return type(v) == "number" and math.floor(v + 0.5) or v end
  for i, f in ipairs(q.falls or {}) do
    falls[i] = { map = f.map, x = yards(f.x), y = yards(f.y), z = yards(f.z), level = f.level, times = f.times, quest = f.quest }
  end
  -- Givers in whole yards, and of those with nothing for us (108 of Zosdan's
  -- 126) only the sixty nearest on this map: they were half of every kept
  -- file (Thrall, 24 Dec: 41 MB of 84), each written to twelve decimals. One
  -- left out is known again when it is next in sight.
  local givers, idle = {}, {}
  for entry, g in pairs(q.givers) do
    if type(g) == "table" and type(g.x) == "number" and type(g.y) == "number" then
      local slim = { map = g.map, x = yards(g.x), y = yards(g.y), z = yards(g.z), mark = g.mark, name = g.name }
      if g.mark ~= "none" then givers[entry] = slim
      elseif g.map == obs.map and obs.x and obs.y then idle[#idle + 1] = { entry = entry, far = apart(g, obs), slim = slim } end
    end
  end
  table.sort(idle, function(a, b) return a.far < b.far end)
  for i = 1, math.min(#idle, 60) do givers[idle[i].entry] = idle[i].slim end
  k.quest = { spots = spots, givers = givers, drops = q.drops, falls = falls, fatal = q.fatal, finished = q.finished, beaten = q.beaten, dread = q.dread }
  wb.keep(k)
  -- What our siblings read, in the small shared file (8 KB at most; rally.lua
  -- has its own key there): only on builds that have it.
  if rawget(wb, "keep_shared") then
    local shared = (rawget(wb, "kept_shared") and wb.kept_shared()) or {}
    shared.quest = { fatal = q.fatal, dread = q.dread }
    local ok, err = pcall(wb.keep_shared, shared)
    if not ok and not q.shared_said then q.shared_said = true wb.log("shared kept file refused: " .. tostring(err)) end
  end
end

local ROOM = 6             -- offers are taken with fewer quests than this (M.step)
-- Whether the log has that room. Finished ones don't count: those whose taker
-- is out of reach (another continent, Thunder Bluff's top) are carried for
-- days, and with six of them each quest taken was dropped again (Dunnus held
-- seven, hw, 25 Dec). LOG_FULL still holds for all together: Dunnus, eleven held and
-- six of them finished, took nothing and dropped nothing (26 Dec).
local function has_room(obs)
  if #obs.quests >= LOG_FULL then return false end
  if #obs.quests < ROOM then return true end
  local n = 0
  for _, quest in ipairs(obs.quests) do if not quest.complete then n = n + 1 end end
  return n < ROOM
end

-- A log full of the other continent's work takes nothing here: after twenty
-- minutes on this map, one unfinished quest of another map is dropped every
-- minute, the lowest first, until there is room (Dunbel came to the
-- Crossroads with ten Silverpine quests of eleven and took none there in
-- forty minutes). Finished ones stay to be handed in.
local function make_room(obs, q)
  -- Before put_back both kinds of drop were one table, held against a quest for
  -- three levels: Dunfay (29) was told "nothing" by givers in Splintertree with
  -- eight quests open to it. That table is forgotten once.
  if type(q.put_back) ~= "table" then q.put_back, q.dropped = {}, nil end
  -- The open world only: a battleground or dungeon is no reason to drop the
  -- work outside (Tirion's residents share this file).
  if obs.map ~= 0 and obs.map ~= 1 and obs.map ~= 530 then return false end
  -- A failed quest is done with, whatever the room: it holds a place in the
  -- log and is never worked (Duntok, 28: escort 6544 failed and kept, 23 Dec).
  -- Once a minute at most, and after a minute failed (an escort may restart).
  if wb.quest_drop and not (q.failed_drop and obs.tick >= q.failed_drop and obs.tick - q.failed_drop < 240) then
    q.failed_seen = q.failed_seen or {}
    for _, quest in ipairs(obs.quests) do
      if quest.failed then
        local seen = q.failed_seen[quest.id]
        if not seen or obs.tick < seen then q.failed_seen[quest.id] = obs.tick
        elseif obs.tick - seen > 240 then
          q.failed_drop, q.failed_seen[quest.id] = obs.tick, nil
          wb.log("dropping failed quest " .. quest.id)
          wb.quest_drop(quest.id)
          return true
        end
      elseif not quest.complete and no_way(obs, quest.id) then
        q.failed_drop = obs.tick
        wb.log("dropping quest " .. quest.id .. ": no way leads to its work")
        wb.quest_drop(quest.id)
        return true
      end
    end
  end
  local on = q.on_map
  if not on or on.map ~= obs.map or obs.tick < on.since then q.on_map = { map = obs.map, since = obs.tick } return false end
  -- Down to the room M.step takes offers with (under six): dropping to ten
  -- of eleven left Dunbel taking nothing still.
  if has_room(obs) or not wb.quest_drop or obs.tick - on.since < 4800 then return false end
  if q.room_at and obs.tick >= q.room_at and obs.tick - q.room_at < 240 then return false end
  if q.room_none and obs.tick >= q.room_none and obs.tick - q.room_none < 240 then return false end
  local pick, low
  for _, quest in ipairs(obs.quests) do
    if not quest.complete and elsewhere(obs, quest) and not class_quest(quest.id) and not include("company").keeps(obs, quest.id) then
      local facts = wb.quest(quest.id)
      local level = facts and facts.level or 0
      if not low or level < low then pick, low = quest, level end
    end
  end
  -- None of another map: one that M.round never walks to, all its work over
  -- 1,500 yd off on this map, or grey (Dundan, 24, in the Barrens: eleven
  -- quests of Stonetalon, Ashenvale, Durotar and dungeons, and nothing taken
  -- in an hour). Not the one we last worked on.
  local why = "of another map"
  if not pick then
    for _, quest in ipairs(obs.quests) do
      local fresh = q.taken and q.taken[quest.id] and obs.tick >= q.taken[quest.id] and obs.tick - q.taken[quest.id] < 3600
      -- (Nor one a company may be called for: company.lua.)
      if not quest.complete and not quest.failed and not fresh and not class_quest(quest.id) and not include("company").keeps(obs, quest.id) and
         not (q.toil and q.toil.quest == quest.id and obs.tick - q.toil.tick < 2400) then
        local facts = wb.quest(quest.id)
        local level = facts and facts.level or 0
        local grey = level > 0 and level <= obs.level - 6
        local placed, near, reach = false, false, M.work_reach(obs, level)
        places(obs, quest, function(map, x, y)
          placed = true
          if map == obs.map and math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2) <= reach then near = true end
        end)
        local far = grey or (placed and not near) or (not placed and q.vain and q.vain[quest.id])
        if far and (not low or level < low) then pick, low = quest, level end
      end
    end
    why = "with no work within reach"
  end
  -- Nothing to drop: not looked for again for a minute. This look places
  -- every quest in the log (their spawns, the things about, every kind we
  -- know of), and with a full log and nothing far it ran on every tick: a
  -- quarter of Zosdan's and Goldan's samples, 40 to 49 wb.spawns and 480 to
  -- 700 wb.object calls a tick (Thrall's profile, 24 Dec).
  if not pick then q.room_none = obs.tick return false end
  q.room_at = obs.tick
  wb.log("dropping quest " .. pick.id .. " " .. why .. ": room for work here")
  wb.quest_drop(pick.id)
  q.put_back = q.put_back or {}
  q.put_back[pick.id] = obs.tick
  return true
end
M.make_room = make_room
M.round = round      -- for dev/brain-checks/round.lua

-- A search goes round the place a quest was taken, so only from near there.
-- From far off each 40-yard square of that ground was asked for on its own,
-- too far to plan a way to, and let go after nine ticks: Mergor stood eight
-- minutes over 109 squares 5,000 yd away (Tirion, 25 Dec). On hw at
-- least 81 searches of 162 began over 1,000 yd off.
local SEARCH_FROM = 1000
local function search_near(obs, q, id)
  local from = q.from[id]
  if not from or apart(from, obs) <= SEARCH_FROM then return true end       -- another map: elsewhere()
  q.far_search = type(q.far_search) == "table" and q.far_search or {}
  if not q.far_search[id] then
    q.far_search[id] = true
    wb.log(string.format("not searching for quest %d from here: taken %.0f yd off", id, apart(from, obs)))
  end
  return false
end

-- Inside a dungeon, for one of a party of five (dungeon/chance.lua, chance.inside): a
-- plant or a chest of a quest of ours, or who takes one, close by. The other four wait
-- meanwhile, so only what is near on foot, on our level, and with nothing hostile about
-- it or beside the way to it (as dungeon/on_way.lua measures it for the tank). True while at it; asked between fights only, a minute at a time.
local ASIDE, ASIDE_WALK, ASIDE_HIGH, ASIDE_CLEAR = 30, 45, 8, 20      -- yards: in a line, on foot, up or down, and from it to the nearest foe
local ASIDE_SIDE, ASIDE_FLOOR = 12, 6      -- yards from a foe to any piece of the way, and over or under it: another floor
local function beside_way(obs, points)
  local last, near = 1, nil
  for i = 2, #points do                    -- (what is walked already is behind us)
    local a, b = points[i - 1], points[i]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and math.max(0, math.min(1, ((obs.x - a[1]) * dx + (obs.y - a[2]) * dy) / l2)) or 0
    local d = (obs.x - a[1] - t * dx) ^ 2 + (obs.y - a[2] - t * dy) ^ 2
    if not near or d < near then near, last = d, i end
  end
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and u.x then
      local px, py, pz = obs.x, obs.y, obs.z
      for i = last, #points do
        local b = points[i]
        local dx, dy = b[1] - px, b[2] - py
        local l2 = dx * dx + dy * dy
        local t = l2 > 0 and math.max(0, math.min(1, ((u.x - px) * dx + (u.y - py) * dy) / l2)) or 0
        if math.abs((u.z or pz) - pz - t * (b[3] - pz)) <= ASIDE_FLOOR and
           (u.x - px - t * dx) ^ 2 + (u.y - py - t * dy) ^ 2 <= ASIDE_SIDE ^ 2 then return true end
        px, py, pz = b[1], b[2], b[3]
      end
    end
  end
  return false
end
local function aside(obs, q, thing)
  if not thing.x or not thing.y or (thing.distance or 99) > ASIDE or math.abs((thing.z or obs.z) - obs.z) > ASIDE_HIGH then return false end
  local off = q.aside_off[thing.guid]
  if off and obs.tick < off and off - obs.tick <= 2400 then return false end
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and u.guid ~= thing.guid and u.x and apart(u, thing) < ASIDE_CLEAR then return false end
  end
  if (thing.distance or 99) <= 4 then return true end
  local known = q.aside_way
  if q.aside_to == thing.guid and known and known.guid == thing.guid then return not beside_way(obs, known.points) end
  local way, no = wb.path(thing.x, thing.y, thing.z or obs.z)
  if not way then
    if not (no and string.find(no, "planning", 1, true)) then q.aside_off[thing.guid] = obs.tick + 2400 end
    return false
  end
  if way.partial or (way.length or 0) > ASIDE_WALK then q.aside_off[thing.guid] = obs.tick + 2400 return false end
  local points = { { obs.x, obs.y, obs.z } }      -- (the way's own points need not begin where we stand)
  for _, p in ipairs(way.points or {}) do points[#points + 1] = p end
  if #points < 2 or beside_way(obs, points) then return false end
  q.aside_way = { guid = thing.guid, points = points }
  return true
end
function M.inside(obs)
  local q = store()
  settle(obs, q)
  q.aside_off = type(q.aside_off) == "table" and q.aside_off or {}
  local near = setmetatable({ objects = {}, units = {} }, { __index = obs })
  for _, o in ipairs(obs.objects or {}) do
    if (o.type == 2 or o.marked and o.ready) and aside(obs, q, o) then near.objects[#near.objects + 1] = o end
  end
  for _, u in ipairs(obs.units or {}) do
    if (u.quest == "reward" or u.quest == "offer") and not u.hostile and aside(obs, q, u) then near.units[#near.units + 1] = u end
  end
  local at = (#near.objects > 0 or #near.units > 0) and (talk(near) or gather(near)) or false
  if at then
    local thing = near.objects[1] or near.units[1]
    if q.aside_said ~= thing.guid then q.aside_said = thing.guid wb.log("aside for " .. (thing.name or "a quest's thing") .. string.format(", %.0f yd", thing.distance or 0)) end
  end
  if not at and q.aside_to and obs.moving then wb.stop() end      -- something came by: not on toward it
  q.aside_to = at and q.toward or nil
  return at and true or false
end

-- A quest begun by a thing we carry, as a player does by using it: the server takes the item for the giver (tried by
-- hand, 27 Dec: Hoof of Lakota'mani, quest 883, complete at once). That morning 561 of 738 newcomers of the Horde held
-- 962 such quests worth taking, 842 with all they ask for. Only one taken on this map. Asked once a level: a no is for
-- something we have not done. Looked through when the number
-- of things or of quests, our level or the map is another than last time, and once a minute for a thing changed for another.
local function begin_held(obs, q)
  if obs.in_combat or obs.dead or obs.ghost or pending(obs, "quest_accept") then return false end
  local held = holdings(obs)
  local sign = #held .. " " .. #obs.quests .. " " .. obs.level .. " " .. obs.map
  local seen = type(q.held_seen) == "table" and q.held_seen or {}
  if seen.sign == sign and type(seen.at) == "number" and obs.tick >= seen.at and obs.tick - seen.at < 240 or #obs.quests >= LOG_FULL then return false end
  local starts, asked = begun_by()[include("travel").side(obs)] or {}, type(q.held_asked) == "table" and q.held_asked or {}
  q.held_asked = asked
  for _, item in ipairs(held) do
    local id = starts[item.entry]
    if id and asked[id] ~= obs.level and not in_log(obs, id) and not (q.finished and q.finished[id]) then
      local facts = wb.quest(id)
      if facts and (facts.min_level or 0) <= obs.level and not taken_across(obs, id) then
        local all = true
        for _, need in ipairs(facts.needs or {}) do
          local n = 0
          for _, i in ipairs(held) do if need.kind == "item" and i.entry == need.target then n = n + (i.count or 1) end end
          if n < (need.count or 1) then all = false end
        end
        if (all or has_room(obs)) and acceptable(obs, id, facts.level, nil, all) then
          asked[id] = obs.level
          wb.log(string.format("quest %d begins with %s, which we carry%s", id, item.name or item.entry, all and ": all it asks for is here" or ""))
          accept(obs, item.guid, id)
          return true
        end
      end
    end
  end
  q.held_seen = { sign = sign, at = obs.tick }
  return false
end

function M.step(obs, go)
  local q = store()
  settle(obs, q)
  make_room(obs, q)
  if begin_held(obs, q) then q.busy = "held" return true end
  -- What this tick went to is kept for M.explain.
  if talk(obs) then q.busy = "talk" return true end
  if obs.tick % 4 == 0 and not obs.in_combat and M.sip(obs) then q.busy = "sip" return true end
  if gather(obs) then q.busy = "gather" return true end
  if use_tools(obs) then q.busy = "tools" return true end
  if use_rod(obs, go) then q.busy = "rod" return true end
  if use_tricks(obs) then q.busy = "tricks" return true end
  if pet_lesson(obs, go) then q.busy = "lesson" return true end
  -- With no room it is what is left when no work can be reached and there is nowhere to search (the end
  -- of this function). Once set out it is seen through all the same: else each tick with somewhere to go
  -- took us back. Hisbel and Nusdan, six and more quests to do, turned so between Councilman Millstipe and
  -- a place 340 yd the other way, up to 23 about-turns in ten seconds (26 Dec, 16:47).
  local out = q.offer_out
  local on_way = type(out) == "table" and type(out.tick) == "number" and obs.tick >= out.tick and obs.tick - out.tick <= 240
  if (on_way or has_room(obs)) and offered(obs, go) then q.busy = "offered" return true end
  if round(obs, go) then q.busy = "round" return true end
  for _, quest in ipairs(obs.quests) do       -- Nowhere marked or known: search outward from the giver.
    if not quest.failed and not (q.placed and q.placed[quest.id]) and not elsewhere(obs, quest) and not shelved(obs, quest) and
       search_near(obs, q, quest.id) then
      -- Five minutes of searching for one quest, then an hour without: there is better to do.
      q.sought = q.sought or {}
      local hunt = q.sought[quest.id]
      if not hunt or hunt.till and obs.tick >= hunt.till then
        hunt = { spent = 0 }
        q.sought[quest.id] = hunt
        wb.log("searching for quest " .. quest.id)
      end
      if hunt.spent >= 1200 and not hunt.till then
        hunt.till, q.look = obs.tick + 14400, nil
        wb.log("search for quest " .. quest.id .. " in vain")
      end
      -- All searches together get five minutes in twenty: eight unplaced quests
      -- had Dunnus searching 85% of a window for nothing.
      local sb = q.search_budget
      if not sb or obs.tick - sb.start > 4800 then sb = { start = obs.tick, used = 0 } q.search_budget = sb end
      if sb.used >= 1200 then break end
      if not hunt.till and M.explore(obs, go, q.from[quest.id] or here(obs), 220 + 160 * (q.rounds or 0)) then
        sb.used = sb.used + 1
        hunt.spent = hunt.spent + 1
        if (q.refusals or 0) >= 4 then hunt.spent, q.refusals = hunt.spent + 400, 0 end
        q.searching, q.busy = obs.tick, "search"
        return true
      end
    end
  end
  q.busy = "offered"
  return offered(obs, go)
end

return M
