-- The trip to a class's own quest giver (Thrall, 24 Dec): residents train in
-- Undercity, and the chains that teach Defensive Stance, the totems, Bear
-- Form, Tame Beast, Redemption and the demons begin at givers they never
-- meet (23:50 snapshot: warriors 0/18 stances, shamans 0/18 totems, druids
-- 0/18 Bear, paladins 0/18 Redemption, hunters 10/18 Tame Beast). Once per
-- chain, at a quiet moment: to the nearest giver of our side on our map,
-- capped like a hand-in trip, one line for each step.
local M = {}
local quest = include("quest")
local travel = include("travel")
local CHAINS = include("class_chains")
local sunk
local function sunken()
  if not sunk then
    local ok, found = pcall(include, "sunken")
    sunk = ok and type(found) == "table" and found or include("world/sunken")      -- (as quest.lua: loaded from other folders too)
  end
  return sunk
end

local CLASS = { [1] = "warrior", [2] = "paladin", [3] = "hunter", [7] = "shaman", [9] = "warlock", [11] = "druid" }
-- The spells worth a trip, by worth, per class (the spell the chain's last quest
-- gives or casts on us). Everything else in class_chains.lua is left alone.
M.WANT = {
  warrior = { 8121 },                -- Defensive Stance
  shaman = { 8073, 2075, 5396 },     -- earth, fire, water totems
  druid = { 19179 },                 -- Bear Form
  hunter = { 1579, 5300 },           -- Tame Beast, Beast Training
  paladin = { 7329 },                -- Redemption
  warlock = { 11520, 11519, 1373 },  -- Voidwalker, Succubus, Felhunter
}
-- The other side's capitals and what only a lift reaches (Undercity): one
-- copy in travel.lua, shared with errands' training trip.
local enemy_town, lifted = travel.enemy_town, travel.lifted

-- The spell a teach spell grants, where its name differs (hand table: the
-- data has the quest's teaching spell, not what it leaves in the book). On
-- hw both warriors knew Defensive Stance (71) from the trainer while 8121,
-- "Path of Defense", was looked for: a trip to Sorek for nothing.
M.GIVES = {
  [8121] = { 71 },     -- Path of Defense: Defensive Stance
  [11520] = { 697 },   -- Teach Summon Voidwalker
  [11519] = { 712 },   -- Teach Summon Succubus
  [1373] = { 691 },    -- Teach Summon Felhunter
  -- Beast Training itself is no longer in 3.3.5's book: what the chain's last
  -- quest leaves there is Revive Pet and Feed Pet. A hunter with Tame Beast was
  -- counted as having them (Fentok pressed the rod 164 times for a chain he had
  -- done, 24 Dec), and Ardtok (37) lost each pet that died, with neither. Such
  -- a one is sent for the last quest only: no rod in that (LAST, below).
  [1579] = { 1515 },   -- Tame Beast
  [5300] = { 982, 6991 },
}
-- Taught by the chain's last quest alone, once the chain's other spell is known.
local LAST = { [5300] = 1579 }
local FAR = 6000          -- yd on our own map; further, or on another map: not walked
local WAIT = 120          -- ticks at the giver for its offer
local LONG = 9600         -- forty minutes on the way: given up

local function state()
  memory.class_trip = type(memory.class_trip) == "table" and memory.class_trip or {}
  local s = memory.class_trip
  for _, k in ipairs({ "done", "tried", "blocked", "taken", "noway", "handin_off" }) do
    if type(s[k]) ~= "table" then s[k] = {} end
  end
  return s
end

local function in_log(obs, id)
  for _, q in ipairs(obs.quests or {}) do if q.id == id then return q end end
end

-- Spells we know, by id and by name; read at most every ten minutes.
local function known(obs, s)
  if not s.book or obs.tick - (s.book_at or -99999) > 2400 then
    s.book_at, s.book = obs.tick, { ids = {}, names = {} }
    for _, sp in ipairs(wb.spellbook and wb.spellbook() or {}) do
      s.book.ids[sp.id] = true
      if sp.name then s.book.names[sp.name] = true end
    end
  end
  return s.book
end
local function knows(obs, s, teach)
  local book = known(obs, s)
  if book.ids[teach] then return true end
  for _, id in ipairs(M.GIVES[teach] or {}) do
    if book.ids[id] then return true end
  end
  local sp = wb.spell and wb.spell(teach)
  return sp ~= nil and sp.name ~= nil and book.names[sp.name] == true
end

-- The quests of a chain, head to end, by each quest's `next` (cached).
local STEPS = {}
local function steps(c)
  local key = c.head .. ":" .. c.ends
  if not STEPS[key] then
    local set, id = { [c.head] = true, [c.ends] = true }, c.head
    for _ = 1, 12 do
      local q = wb.quest and wb.quest(id)
      id = q and q.next
      if not id or id == 0 or id == c.ends then break end
      set[id] = true
    end
    STEPS[key] = set
  end
  return STEPS[key]
end

-- A class chain under way in our log, at any of its steps: let quest.lua
-- carry it on. Mertok, Wyntok and Fustok (Dwarf hunters) held 6084, the
-- second step: 6064 was done, its giver "offered nothing", and two such
-- posts closed the chain for every Dwarf (Tirion, 24 Dec).
-- Only one that teaches what we want and do not know: Gordan (49) held 1718, done, of the chain to a stance it had, and
-- was never sent for Defensive Stance (29 Dec 2026).
local function underway(obs, s, chains, cls)
  local want = {}
  for _, teach in ipairs(M.WANT[cls] or {}) do want[teach] = not s.done[teach] and not knows(obs, s, teach) end
  for _, c in ipairs(chains) do
    for _, q in ipairs(want[c.teach] and obs.quests or {}) do
      if steps(c)[q.id] then return true end
    end
  end
  return false
end

-- The nearest giver of the chains teaching `teach`, on our map and not in
-- ground far above us for our side (an enemy town). Also says whether any
-- giver stands on another map only.
-- The other side's starting lands, where its class givers stand: the table
-- names givers of both sides, and these lands are low ground, so neither the
-- ground index nor the capitals keep us out (residents 03:47-04:50: Horde
-- hunters set out 5,400 yd for a Dwarf's lodge in Dun Morogh). Map and box,
-- rough; the one more hand table.
local HOMES = {
  alliance = { { 0, -6500, -4700, -2000, 1000 },      -- Dun Morogh, Ironforge
               { 0, -9900, -8300, -1300, 1300 },      -- Elwynn, Stormwind
               { 1, 8800, 11200, -500, 2900 },        -- Teldrassil, Darnassus
               { 530, -5500, -1500, -14000, -10500 } }, -- Azuremyst, Bloodmyst
  horde = { { 1, -1100, 2100, -5600, -3700 },         -- Durotar, Orgrimmar
            { 1, -3300, -600, -1200, 900 },           -- Mulgore, Thunder Bluff
            { 0, 1300, 3200, -600, 1900 },            -- Tirisfal, Undercity
            { 530, 6000, 10500, -8000, -5000 } },     -- Eversong, Ghostlands
}
local function enemy_home(side, map, x, y)
  for _, b in ipairs(HOMES[side == "alliance" and "horde" or "alliance"]) do
    if b[1] == map and x >= b[2] and x <= b[3] and y >= b[4] and y <= b[5] then return true end
  end
  return false
end
M.enemy_home = enemy_home

-- Chains a race was offered nothing for, shared: one Dwarf hunter's "nothing
-- offered" spares every other Dwarf hunter the walk (Thrall, 24 Dec). The
-- board holds each poster's { closed = { ["head:race"] = true } }; it lasts
-- across restarts, as a race's chains do. Read every ten minutes.
local BOARD = "classchainclosed"
local function shared_closed(obs, s)
  if not (wb.posters and wb.posted) then return {} end
  if type(s.shared) ~= "table" or type(s.shared.set) ~= "table" or obs.tick - (s.shared.at or -1e9) > 2400 then
    local set = {}
    for _, name in ipairs(wb.posters(BOARD) or {}) do
      local entry = wb.posted(BOARD, name)
      if type(entry) == "table" and type(entry.closed) == "table" then
        for k in pairs(entry.closed) do set[k] = (set[k] or 0) + 1 end
      end
    end
    -- Closed for a race once two of it were offered nothing: one alone may
    -- have done the chain, or stood where it was not given (Wyntok's single
    -- "nothing offered" for 6064 closed the Dwarves' Tame Beast chain to
    -- every Dwarf hunter, Mertok among them, 24 Dec).
    local two = {}
    for k, n in pairs(set) do if n >= 2 then two[k] = true end end
    s.shared = { at = obs.tick, set = two }
  end
  return s.shared.set
end
local function close_for_race(obs, s, head)
  if not wb.post then return end
  if type(s.mine) ~= "table" then
    local had = wb.posted and wb.posted(BOARD, string.lower(wb.name or "")) or nil
    s.mine = type(had) == "table" and type(had.closed) == "table" and had.closed or {}
  end
  s.mine[head .. ":" .. (obs.race or 0)] = true
  wb.post(BOARD, { closed = s.mine })

end
M.close_for_race = close_for_race

-- Our own post taken back for a chain we hold a step of: we were offered
-- nothing because we had done its head, not because of our race.
local function retract(obs, s, chains)
  if not (wb.post and wb.posted) then return end
  if type(s.mine) ~= "table" then
    local had = wb.posted(BOARD, string.lower(wb.name or ""))
    s.mine = type(had) == "table" and type(had.closed) == "table" and had.closed or {}
  end
  local changed = false
  for _, c in ipairs(chains) do
    local key = c.head .. ":" .. (obs.race or 0)
    if s.mine[key] then
      for _, q in ipairs(obs.quests or {}) do
        if steps(c)[q.id] and q.id ~= c.head then s.mine[key], changed = nil, true break end
      end
    end
  end
  if changed then
    wb.post(BOARD, { closed = s.mine })
    s.shared = nil
    wb.log("class trip: took back our post for a chain we are already on")
  end
end

-- The chain's races (class_chains.lua, from quest_template's masks, the
-- strictest along the chain): bit 1 << (race - 1), 0 or none any race.
local function race_ok(c, race)
  local mask = c.races or 0
  if mask == 0 or not race or race < 1 then return true end
  return math.floor(mask / 2 ^ (race - 1)) % 2 == 1
end
M.race_ok = race_ok

-- A spawn's distance if a trip may go there (our map, no lift, not the other
-- side's town or starting land, not hot ground); else nil, and why in `n`.
local function reach(obs, side, p, n)
  n.spawns = n.spawns + 1
  -- wb.spawns lists our own map's spawns only, without a map field.
  if p.map and p.map ~= obs.map then return nil, p.map end
  if lifted(obs.map, p.x, p.y) then n.lift = (n.lift or 0) + 1 return nil end
  local d = math.sqrt((p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2)
  local top
  if wb.ground_levels then top = select(2, wb.ground_levels(obs.map, p.x, p.y, side)) end
  if enemy_town(side, obs.map, p.x, p.y) or enemy_home(side, obs.map, p.x, p.y) then top = 99 end
  if d >= FAR then n.far = n.far + 1 return nil end
  if top and top > obs.level + 4 then n.hot = n.hot + 1 return nil end
  return d
end


-- A finished step of one of our class chains still in the log: a trip to its
-- ender by the same road as to a giver (Ardtok held 6085, done, 5,550 yd
-- from Grif Wildheart; quest.lua hands in only nearby. Thrall, 24 Dec).
local function to_ender(obs, s, chains)
  local side = travel.side and travel.side(obs) or "horde"
  local best
  for _, q in ipairs(obs.quests or {}) do
    if q.complete and not (s.handin_off[q.id] and obs.tick < s.handin_off[q.id]) then
      local ours = false
      for _, c in ipairs(chains) do if steps(c)[q.id] then ours = true break end end
      if ours then
        for _, who in ipairs(wb.quest_givers and wb.quest_givers(q.id) or {}) do
          if who.ender and not (s.noway[who.entry] and obs.tick < s.noway[who.entry]) then
            local list = (who.kind == "object" and wb.object_spawns or wb.spawns)
            for _, p in ipairs(list and list(who.entry, 8) or {}) do
              local d = reach(obs, side, p, { spawns = 0, far = 0, hot = 0 })
              if d and (not best or d < best.d) then
                best = { head = q.id, handin = q.id, teach = 0, entry = who.entry, map = obs.map, x = p.x, y = p.y, z = p.z, d = d }
              end
            end
          end
        end
      end
    end
  end
  return best
end

-- An unfinished step of such a chain whose creature comes only when a thing is used (quest.callers): a trip to that
-- thing. Eight Horde warriors of 45 to 61 held 1819, Ulag the Cleaver, and searched for one who stands nowhere, five
-- minutes in every hour; Zuldan got him on 29 Dec 2026 by rising from the dead beside the mausoleum.
local function to_work(obs, s, chains, cls)
  local side = travel.side and travel.side(obs) or "horde"
  local best
  for _, q in ipairs(obs.quests or {}) do
    if not q.complete and not q.failed and not (s.handin_off[q.id] and obs.tick < s.handin_off[q.id]) and underway({ tick = obs.tick, quests = { q } }, s, chains, cls) then
      for _, p in ipairs(quest.callers(q.id) or {}) do
        local d = reach(obs, side, p, { spawns = 0, far = 0, hot = 0 })
        if d and (not best or d < best.d) then
          best = { head = q.id, work = q.id, teach = 0, entry = p.entry, map = obs.map, x = p.x, y = p.y, z = p.z, d = d }
        end
      end
    end
  end
  return best
end

-- The quest to ask for in a chain and who gives it: its head; or its last quest
-- when we have done all before it, whose head's giver has nothing for us.
local function asks(obs, s, c)
  if not (LAST[c.teach] and knows(obs, s, LAST[c.teach])) then return c.head, c.by end
  local by = {}
  for _, who in ipairs(wb.quest_givers and wb.quest_givers(c.ends) or {}) do
    if not who.ender then by[#by + 1] = who end
  end
  return c.ends, #by > 0 and by or c.by
end

local function nearest(obs, s, chains, teach)
  local best, elsewhere
  local n = { spawns = 0, far = 0, hot = 0, heads = 0 }
  local side = travel.side and travel.side(obs) or "horde"
  local closed = shared_closed(obs, s)
  for _, c in ipairs(chains) do
    local head, by = c.head, c.by
    if c.teach == teach then head, by = asks(obs, s, c) end
    if c.teach == teach and c.min <= obs.level and not s.tried[head] and not closed[head .. ":" .. (obs.race or 0)]
       and race_ok(c, obs.race) then
      n.heads = n.heads + 1
      for _, who in ipairs(by) do
        local list = (who.kind == "object" and wb.object_spawns or wb.spawns)
        if s.noway[who.entry] and obs.tick < s.noway[who.entry] then list = nil end
        for _, p in ipairs(list and list(who.entry, 8) or {}) do
          local d, other = reach(obs, side, p, n)
          elsewhere = elsewhere or other
          if d and (not best or d < best.d) then
            best = { head = head, ends = c.ends, teach = teach, entry = who.entry, map = obs.map, x = p.x, y = p.y, z = p.z, d = d }
          end
        end
      end
    end
  end
  -- Givers there are, but none on this map: across the sea.
  if not best and not elsewhere and n.heads > 0 and n.spawns == 0 then elsewhere = "another" end
  if not best and not elsewhere and (n.lift or 0) > 0 then elsewhere = "a lift's (Undercity)" end
  return best, elsewhere, n
end

local function give_up(obs, s, why)
  local t = s.trip
  if t.handin or t.work then s.handin_off[t.handin or t.work] = obs.tick + 14400 else s.tried[t.head] = true end
  wb.log(string.format("class trip for quest %d gave up: %s", t.head, why))
  s.trip = nil
end

-- True while on a class trip. `go(obs, place, within)` walks ("there",
-- "going", "stuck", ...). Only when there is nothing pressing: called by
-- life after rest and errands.
function M.step(obs, go)
  local cls = CLASS[obs.class or 0]
  local chains = cls and CHAINS[cls]
  if not chains then return false end
  local s = state()
  -- Taken earlier: said once when its spell is ours.
  for teach, head in pairs(s.taken) do
    if knows(obs, s, teach) then
      wb.log(string.format("class trip: learned spell %d (quest %d)", teach, head))
      s.done[teach], s.taken[teach] = true, nil
    end
  end
  local t = s.trip
  if t then
    if obs.dead or obs.ghost then
      if not t.dead then t.dead, t.deaths = true, t.deaths + 1 end
      if t.deaths >= 2 then give_up(obs, s, "died twice on the way") end
      return false
    end
    t.dead = nil
    if t.handin then
      if not in_log(obs, t.handin) then
        wb.log(string.format("class trip: quest %d handed in", t.handin))
        s.trip = nil
        return false
      end
    elseif t.work then
      local q = in_log(obs, t.work)
      if not q or q.complete then
        wb.log(string.format("class trip: quest %d %s", t.work, q and "done" or "gone"))
        s.trip = nil
        return false
      end
    elseif in_log(obs, t.head) then
      wb.log(string.format("class trip: quest %d taken", t.head))
      s.tried[t.head], s.taken[t.teach], s.trip = true, t.head, nil
      return false
    end
    if obs.in_combat then return false end
    -- A giver that offered nothing or was not reached in forty minutes is
    -- closed by every chain for four hours, as one with no way to it
    -- (residents 05:35-06:35: Bartok, a Dwarf hunter, asked five chains at
    -- three trainers that offer Dwarves nothing; 13 forty-minute walks).
    -- The clock counts walking only, not deaths, fights, rest or pauses, and
    -- holds while we are on another map (a battleground): Zagdan arrived
    -- after 33 minutes, Ardtok after 36 with two deaths on the way.
    if (t.walked or 0) > LONG then
      s.noway[t.entry] = obs.tick + 14400
      give_up(obs, s, "forty minutes on the way")
      return false
    end
    if t.again and obs.tick < t.again then return false end
    if t.map ~= obs.map then return false end
    -- At the giver, the half minute for an offer ends it whatever talking
    -- says (Zagdan, Orc, at Brill's Undead chain: held 34 minutes by a talk
    -- that never ended, then "forty minutes").
    if t.work and t.there then                         -- used, and whom it brings is fought before we are asked (life.lua)
      if obs.tick - t.there > WAIT then give_up(obs, s, "used, and nobody to fight came") return false end
      quest.gather(obs)
      return true
    end
    if t.there and obs.tick - t.there > WAIT then
      s.noway[t.entry] = obs.tick + 14400
      if not t.handin then close_for_race(obs, s, t.head) end
      give_up(obs, s, t.handin and "not taken at the ender" or "nothing offered at the giver")
      return false
    end
    -- A taker under water: down to it once we are over it (sunken.lua). 9501's, Aqueous, stands 77 yd under the sea by the
    -- Draenei's isles: Galgor (31) swam to the spot over it, was "stuck" there and gave up, five times on 27 Dec.
    -- obs.units ends at 60 yd (contract.h, kViewYards), so from the surface it is not seen: down by its place (t.under) till
    -- it is. Puxgor, 28 Dec, 05:39: the client had it at 88 yd, marked, and we never went down.
    local places, seen = {}, false
    for _, u in ipairs(t.handin and obs.units or {}) do
      if u.entry == t.entry then
        seen = true
        if not u.dead and not u.hostile and u.quest == "reward" and sunken().depth(u) then places[#places + 1] = u end
      end
    end
    if t.handin and not seen and t.x and t.z then
      local place = { guid = "place:" .. t.entry, entry = t.entry, name = wb.creature_name and wb.creature_name(t.entry), x = t.x, y = t.y, z = t.z }
      if sunken().depth(place) then places[1] = place end
    end
    for _, u in ipairs(places) do
      local none = type(memory.quest) == "table" and type(memory.quest.no_take) == "table" and memory.quest.no_take or {}
      local no = none[u.guid] or t.under and none[t.under]
      local how = type(no) == "number" and obs.tick < no and "no" or sunken().down(obs, u)      -- (up for want of breath: no)
      if how == "there" and not seen then how = "no" end                                        -- its place, and it is not there
      if how == "going" and seen then t.under = u.guid end
      if how == "going" then return true end
      if how == "there" then return quest.talk_to(obs, u) and true or false end
      if how == "no" then
        s.noway[t.entry] = obs.tick + 14400
        give_up(obs, s, "no way down to the ender")
        return false
      end
    end
    if not t.there then t.walked = (t.walked or 0) + 1 end
    local where = go(obs, { map = t.map, x = t.x, y = t.y, z = t.z }, 20)
    if where == "there" then
      if not t.there then
        t.there = obs.tick
        wb.log(string.format("class trip arrived at %.0f %.0f after %.0f min", t.x, t.y, (obs.tick - t.at) / 240))
      end
      for _, u in ipairs(obs.units) do
        if u.entry == t.entry and not u.dead and not u.hostile then
          if quest.talk_to(obs, u) then return true end
        end
      end
      if t.handin and quest.sip then quest.sip(obs) end          -- a taker seen only by who has drunk its sapta
      return true
    elseif where == "going" or where == "planning" or where == "bend" then
      return true
    end
    -- travel's "stuck" is for now, not for good: something else for a minute,
    -- then on again; the third time ends it (residents 03:47-04:50: 76 of 89
    -- trips ended on a first "stuck", some four seconds out).
    if where == "stuck" then
      t.stuck = (t.stuck or 0) + 1
      if t.stuck < 3 then
        t.again = obs.tick + 240
        wb.log(string.format("class trip for quest %d: no way on just now (stuck %d): on again in a minute", t.head, t.stuck))
        return false
      end
    end
    s.noway[t.entry] = obs.tick + 14400       -- that giver, by any chain, not for four hours
    give_up(obs, s, "no way on (" .. tostring(where) .. (t.stuck and t.stuck >= 3 and " three times" or "") .. ")")
    return false
  end
  -- A new one: at most every minute, and only at a quiet moment.
  if obs.tick - (s.looked or -9999) < 240 then return false end
  s.looked = obs.tick
  if obs.in_combat or obs.dead or obs.ghost or (memory.quest and memory.quest.trip) then return false end
  if obs.health < 0.8 * math.max(obs.max_health or 1, 1) then return false end
  -- Why no trip, once an hour: each wanted spell known, done, tried, blocked or
  -- with no giver in reach; or a chain under way, or the log too full.
  local why = {}
  local function say()
    if obs.tick - (s.why_said or -99999) > 14400 then
      s.why_said = obs.tick
      wb.log(string.format("class trip: none for the %s now: %s", cls, table.concat(why, ", ")))
    end
  end
  if #(obs.quests or {}) >= 20 then why[1] = "the log full" say() return false end
  -- Marked done while Tame Beast counted for it (kept across a reload).
  for teach in pairs(LAST) do
    if s.done[teach] and not knows(obs, s, teach) then s.done[teach] = nil end
  end
  retract(obs, s, chains)
  local back = to_ender(obs, s, chains)
  if back then
    back.at, back.deaths = obs.tick, 0
    s.trip = back
    quest.class_giver_add(back.entry)
    wb.log(string.format("class trip set out to hand in quest %d: ender %d at %.0f %.0f, %.0f yd",
      back.handin, back.entry, back.x, back.y, back.d))
    return true
  end
  local work = to_work(obs, s, chains, cls)
  if work then
    work.at, work.deaths = obs.tick, 0
    s.trip = work
    wb.log(string.format("class trip set out for the work of quest %d: thing %d at %.0f %.0f, %.0f yd", work.work, work.entry, work.x, work.y, work.d))
    return true
  end
  if underway(obs, s, chains, cls) then why[1] = "a class chain under way" say() return false end
  for _, teach in ipairs(M.WANT[cls] or {}) do
    if s.done[teach] then why[#why + 1] = teach .. " done"
    elseif s.taken[teach] then why[#why + 1] = teach .. " taken"
    elseif s.blocked[teach] and obs.tick < s.blocked[teach] then why[#why + 1] = teach .. " waits on transport"
    end
    if not s.done[teach] and not s.taken[teach] and not (s.blocked[teach] and obs.tick < s.blocked[teach]) then
      if knows(obs, s, teach) then
        s.done[teach] = true
        why[#why + 1] = teach .. " known"
      else
        local best, elsewhere, n = nearest(obs, s, chains, teach)
        if best then
          best.at, best.deaths = obs.tick, 0
          s.trip = best
          quest.class_giver_add(best.entry)
          wb.log(string.format("class trip set out for quest %d (spell %d): giver %d at %.0f %.0f, %.0f yd",
            best.head, teach, best.entry, best.x, best.y, best.d))
          return true
        elseif elsewhere then
          s.blocked[teach] = obs.tick + 14400
          wb.log(string.format("class trip for spell %d: givers only on %s map: not walked (transport)", teach, tostring(elsewhere)))
        else
          why[#why + 1] = string.format("%d no giver in reach (%d chains, %d spawns, %d far, %d in hot ground)", teach, n.heads, n.spawns, n.far, n.hot)
        end
      end
    end
  end
  if #why > 0 then say() end
  return false
end

return M
