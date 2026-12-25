-- The hunter's level 10 quests, from any policy: three beasts tamed with a
-- Taming Rod for the trainer, then a word with one in the capital. They teach
-- Tame Beast, Call Pet and Dismiss Pet (the third), Feed Pet and Revive Pet
-- (the last): Ardtok, 37, with the last not done, knows the first three only
-- (25 Dec). No trainer sells these. The residents do them through
-- world/class_trip.lua and world/quest.lua, which a policy in dungeon/ cannot
-- include; this stands by itself.
--
--   local lesson = include("tame_lesson")
--   local how, why = lesson.step(obs)      -- outside an instance, once a tick, alive
--     "going"   the tick is used: walking, talking, taming, resting, fighting
--     "done"    all five spells are in the book
--     "no"      not now, and why; asked again within the hour it says the same
--   lesson.needs(obs)   a hunter of level 10 or more that lacks one of them
--
-- The whole tick is its own: the caller presses nothing and walks nowhere on
-- "going". State is in memory.tame_lesson.
local M = {}
local class = include("class")
local combat = include("combat")

-- By race, in order. Checked against world/class_chains.lua and quest.lua's
-- own list by dev/brain-checks/tame_lesson.lua.
M.CHAINS = {
  [2] = { 6062, 6083, 6082, 6081 }, [8] = { 6062, 6083, 6082, 6081 },     -- Orc, Troll
  [6] = { 6061, 6087, 6088, 6089 }, [3] = { 6064, 6084, 6085, 6086 },     -- Tauren, Dwarf
  [4] = { 6063, 6101, 6102, 6103 }, [10] = { 9484, 9486, 9485, 9673 },    -- Night Elf, Blood Elf
  [11] = { 9591, 9592, 9593, 9675 },                                      -- Draenei
}
-- The beast by the name in the rod's spell ("Tame Surf Crawler").
M.TAMED = {
  ["Dire Mottled Boar"] = 3099, ["Surf Crawler"] = 3107, ["Armored Scorpid"] = 3126,
  ["Adult Plainstrider"] = 2956, ["Prairie Stalker"] = 2959, ["Swoop"] = 2970,
  ["Large Crag Boar"] = 1126, ["Snow Leopard"] = 1201, ["Ice Claw Bear"] = 1196,
  ["Webwood Lurker"] = 1998, ["Nightsaber Stalker"] = 2043, ["Strigid Screecher"] = 1996,
  ["Crazed Dragonhawk"] = 15650, ["Elder Springpaw"] = 15652, ["Mistbat"] = 16353,
  ["Barbed Crawler"] = 17217, ["Greater Timberstrider"] = 17374, ["Nightstalker"] = 17203,
}
local SPELLS = { "Tame Beast", "Call Pet", "Dismiss Pet", "Feed Pet", "Revive Pet" }
local HOUR = 14400        -- ticks

local function state()
  local s = memory.tame_lesson
  if type(s) ~= "table" then s = {} memory.tame_lesson = s end
  for _, k in ipairs({ "tried", "used", "refused" }) do if type(s[k]) ~= "table" then s[k] = {} end end
  return s
end

-- The first of the five we lack, or nil. The book is read again only when its
-- count changes: a policy asks needs() every tick, and step() asks again.
local read_at, lacking
local function lacks()
  local n = wb.spell_count()
  if n == nil or n ~= read_at then
    local have = {}
    for _, sp in ipairs(wb.spellbook() or {}) do have[sp.name or ""] = true end
    read_at, lacking = n, nil
    for _, name in ipairs(SPELLS) do if not have[name] then lacking = name break end end
  end
  return lacking
end

function M.needs(obs)
  return obs.class == 3 and (obs.level or 0) >= 10 and M.CHAINS[obs.race or 0] ~= nil and lacks() ~= nil
end

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The nearest place of a creature on our map.
local function place_of(obs, entry)
  local best
  for _, p in ipairs(wb.spawns(entry, 8) or {}) do
    if (not p.map or p.map == obs.map) and (not best or gap(p, obs) < gap(best, obs)) then best = p end
  end
  return best and { map = obs.map, x = best.x, y = best.y, z = best.z }
end

local function no(obs, s, why)
  s.off, s.why, s.stuck, s.at_giver = obs.tick, why, nil, nil
  wb.log("tame lesson: not now: " .. why)
  return "no", why
end

local function walk(obs, s, place, within)
  local how = include("world/travel").to(obs, place, within)
  if how == "there" then s.stuck = nil return "there" end
  if how == "stuck" then
    s.stuck = (type(s.stuck) == "number" and s.stuck or 0) + 1
    if s.stuck >= 3 then return "stuck" end
  end
  return "going"
end

local function in_view(obs, entry)
  local best
  for _, u in ipairs(obs.units) do
    if u.entry == entry and not u.dead and not u.hostile and (not best or u.distance < best.distance) then best = u end
  end
  return best
end

-- To the one who starts (or ends) `quest` and speaks to it. "going", "no" and
-- why, or "nothing": greeted twice, and it had nothing of the chain for us.
local function speak(obs, s, chain, quest, ending)
  local entry
  for _, who in ipairs(wb.quest_givers(quest) or {}) do
    if who.kind == "creature" and (who.ender or false) == ending and place_of(obs, who.entry) then entry = who.entry break end
  end
  if not entry then return "no", string.format("no one on this map %s quest %d", ending and "ends" or "gives", quest) end
  local unit = in_view(obs, entry)
  if not unit or unit.distance > 5 then
    if unit and unit.distance < 30 then
      if not obs.moving then wb.approach(unit.guid, 3) end
      return "going"
    end
    local how = walk(obs, s, place_of(obs, entry), 8)
    if how == "stuck" then return "no", string.format("no way to creature %d", entry) end
    if how == "there" and not unit then
      s.at_giver = s.at_giver or obs.tick
      if obs.tick - s.at_giver > 480 then return "no", string.format("creature %d is not at its place", entry) end
    end
    return "going"
  end
  s.at_giver = nil
  if obs.moving then wb.stop() return "going" end
  if wb.mounted() then wb.dismount() return "going" end
  for _, e in ipairs(obs.errands or {}) do if e.stage == "sent" and (e.age or 0) < 6 then return "going" end end
  if type(s.spoke) == "number" and obs.tick >= s.spoke and obs.tick - s.spoke < 4 then return "going" end
  s.spoke = obs.tick
  local ours = {}
  for _, id in ipairs(chain) do ours[id] = true end
  local mine = {}
  for _, q in ipairs(obs.quests) do mine[q.id] = q end
  local d = wb.dialog()
  if s.greeted == unit.guid and d and d.npc == unit.guid then
    s.greeted = nil
    local offered = d.offered and ours[d.offered] and not mine[d.offered] and d.offered
    for _, row in ipairs(d.quests or {}) do if ours[row.id] and row.on_offer and not mine[row.id] then offered = offered or row.id end end
    if ending and (d.reward == quest or mine[quest]) then
      s.handed = (type(s.handed) == "number" and s.handed or 0) + 1
      if s.handed > 5 then s.handed = nil return "no", string.format("quest %d is not taken", quest) end
      wb.log("tame lesson: handing in quest " .. quest)
      wb.quest_turn_in(unit.guid, quest, 0)
      return "going"
    end
    if offered then
      s.asked = type(s.asked) == "table" and s.asked.id == offered and s.asked or { id = offered, n = 0 }
      s.asked.n = s.asked.n + 1
      if s.asked.n > 5 then s.asked = nil return "no", string.format("quest %d is not given", offered) end
      wb.log("tame lesson: taking quest " .. offered)
      wb.quest_accept(unit.guid, offered)
      return "going"
    end
    s.hellos = 0
    return "nothing"
  end
  s.hellos = (type(s.hellos) == "number" and s.hellos or 0) + 1
  if s.hellos > 6 then s.hellos = 0 return "nothing" end
  wb.quest_hello(unit.guid)
  s.greeted = unit.guid
  return "going"
end

-- The rod on its beast. "going", or "no" and why.
local function tame(obs, s, quest)
  local rod, beast
  for _, item in ipairs(wb.items() or {}) do
    local f = item.use_spell and item.use_spell > 0 and item.name and string.find(item.name, "Taming Rod", 1, true) and wb.spell(item.use_spell)
    if f and f.name then rod, beast = item, string.match(f.name, "^Tame (.+)$") end
    if beast then break end
  end
  local function again(why)
    if type(s.dropped) == "number" and obs.tick >= s.dropped and obs.tick - s.dropped < 40 then return "going" end
    s.dropped = obs.tick
    s.drops = (type(s.drops) == "number" and s.drops or 0) + 1
    if s.drops > 3 then s.drops = nil return "no", "three rods lost or spent" end
    wb.log(string.format("tame lesson: %s: dropping quest %d to take it again", why, quest))
    wb.quest_drop(quest)
    return "going"
  end
  if not rod then
    -- Just taken: the rod may be a moment behind the quest.
    s.no_rod = type(s.no_rod) == "number" and obs.tick >= s.no_rod and s.no_rod or obs.tick
    if obs.tick - s.no_rod < 40 then return "going" end
    s.no_rod = nil
    return again("no rod in the bags")
  end
  s.no_rod = nil
  -- What the last use came to: spent (76) or refused; three refusals of one
  -- reason end it (64 on a mount, 7 a pet out).
  for _, p in ipairs(obs.presses) do
    if p.spell == rod.use_spell and p.stage == "failed" and p.id > (type(s.seen) == "number" and s.seen or 0) then
      s.seen = p.id
      if p.reason == 76 then return again("the rod is spent") end
      local r = tostring(p.reason)
      s.refused[r] = (s.refused[r] or 0) + 1
      wb.log("tame lesson: the rod refused on " .. beast .. ": reason " .. r)
      if s.refused[r] >= 3 then s.refused = {} return "no", "the rod refused three times, reason " .. r end
    end
  end
  local best
  for _, u in ipairs(obs.units) do
    if u.name == beast and not u.dead and not u.is_player and u.health == u.max_health and
       not (s.used[u.guid] and obs.tick >= s.used[u.guid] and obs.tick - s.used[u.guid] < 240) and (not best or u.distance < best.distance) then best = u end
  end
  if best then
    s.spot_at = nil
    if best.distance > 20 then
      if type(s.toward) ~= "table" or s.toward.guid ~= best.guid then s.toward = { guid = best.guid, at = obs.tick } end
      if obs.tick - s.toward.at > 160 or obs.tick < s.toward.at then s.used[best.guid], s.toward = obs.tick, nil end   -- not reached in forty seconds: another
      if not obs.moving then wb.approach(best.guid, 18) end
      return "going"
    end
    if obs.moving then wb.stop() return "going" end
    if wb.mounted() then wb.dismount() return "going" end
    if math.abs(best.bearing or 0) > 1 then wb.face_unit(best.guid) end
    wb.log("tame lesson: the rod on " .. beast)
    wb.use_item(rod.guid, best.guid)
    s.used[best.guid] = obs.tick
    return "going"
  end
  local entry = M.TAMED[beast]
  local spots = entry and wb.spawns(entry, 8) or {}
  local list = {}
  for _, p in ipairs(spots) do if not p.map or p.map == obs.map then list[#list + 1] = p end end
  if #list == 0 then return "no", "no " .. beast .. " on this map" end
  -- The nearest first; ten seconds there with none in sight, then the next.
  if s.spots_of ~= beast then s.spots_of, s.spot, s.spot_at = beast, 1, nil end
  local p = list[(s.spot - 1) % #list + 1]
  local how = walk(obs, s, { map = obs.map, x = p.x, y = p.y, z = p.z }, 12)
  if how == "going" then return "going" end
  s.spot_at = s.spot_at or obs.tick
  if how == "stuck" or obs.tick - s.spot_at > 40 then
    s.spot, s.spot_at, s.stuck = s.spot + 1, nil, nil
    if s.spot > 16 then s.spots_of = nil return "no", "no " .. beast .. " to be found at its places" end
  end
  return "going"
end

function M.step(obs)
  local s = state()
  if obs.dead or obs.ghost then return "no", "dead" end
  if obs.class ~= 3 then return "no", "not a hunter" end
  if (obs.level or 0) < 10 then return "no", "under level 10" end
  local chain = M.CHAINS[obs.race or 0]
  if not chain then return "no", "no such quests for this race" end
  if not lacks() then
    if not s.said_done then s.said_done = true wb.log("tame lesson: done, all five pet spells known") end
    return "done"
  end
  if class.taming(obs) then return "going" end      -- a step or a press breaks the channel
  if type(s.off) == "number" and obs.tick >= s.off and obs.tick - s.off < HOUR then return "no", s.why or "asked within the hour" end
  s.off = nil
  -- What is on us is fought where we stand; the rest is not ours.
  local foe
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and u.targeting_me and (not foe or u.distance < foe.distance) then foe = u end
  end
  if foe and (obs.in_combat or foe.distance < 30) then combat.fight(obs, foe) return "going" end
  if not obs.in_combat and not obs.moving and combat.upkeep(obs) then return "going" end
  -- An hour of it in all, counted in ticks used, is enough.
  s.spent = (type(s.spent) == "number" and s.spent or 0) + 1
  if s.spent > HOUR then s.spent = 0 return no(obs, s, "an hour spent on it") end
  local how, why
  for i, id in ipairs(chain) do
    for _, q in ipairs(obs.quests) do
      if q.id == id then
        for j = 1, i - 1 do s.tried[chain[j]] = true end      -- what comes before it is behind us
        if q.complete or i == #chain then                     -- the last is a talk, nothing to do first
          how, why = speak(obs, s, chain, id, true)
          if how == "nothing" then how, why = "going", nil end
        else
          s.handed = nil
          how, why = tame(obs, s, id)
        end
        if how == "no" then return no(obs, s, why) end
        return "going"
      end
    end
  end
  -- None in the log: the next from whoever gives it. All that is offered of
  -- the chain is taken, so one done before a restart is only passed over.
  for _, id in ipairs(chain) do
    if not s.tried[id] then
      how, why = speak(obs, s, chain, id, false)
      if how == "no" then return no(obs, s, why) end
      if how == "nothing" then s.tried[id] = true end
      return "going"
    end
  end
  s.tried = {}
  return no(obs, s, "no quest of the chain is offered")
end

return M
