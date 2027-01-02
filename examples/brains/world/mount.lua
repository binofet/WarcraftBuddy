-- Riding and a mount of our own: saved for from level 20, bought at our race's
-- riding trainer and the mount seller beside them, learned, and from 40 the
-- next step of both (Thrall, 25 Dec; the owner asked whether they do: of ten
-- questers of 20 and over on each side, nine had no Riding).
--
--   local mount = include("mount")
--   mount.put_by(obs)          -- copper kept back from other buying (errands.lua, purse)
--   mount.step(obs, walk)      -- true while on the errand
--   mount.nearly(obs)          -- on it and nearly there: asked before errands
--
-- The ride itself is class.lua's (mount_up): on any long run out of doors.
-- Prices are the published ones (trainer_spell, item_template) until the
-- trainer or the seller has told theirs, which may be lower for our name.
-- A warlock's and a paladin's own summon lesson brings the skill with it, and
-- is errands.lua's as any class lesson.

local M = {}
local ride
do  -- (From a dungeon party the folder has to be named.)
  local ok, r = pcall(include, "ride")
  ride = ok and r or include("world/ride")
end

-- By race: the trainer, the seller, where they stand, and what the seller has
-- for each step (published creature, npc_vendor and item tables).
M.PLACES = {
  [1] = { trainer = 4732, seller = 384, map = 0, x = -9441, y = -1391, z = 47, at = "Eastvale", [1] = { 2414, 5655, 5656 }, [2] = { 18776, 18777, 18778 } },
  [2] = { trainer = 4752, seller = 3362, map = 1, x = 2151, y = -4654, z = 50, at = "Orgrimmar", [1] = { 1132, 5665, 5668, 46099 }, [2] = { 18796, 18797, 18798 } },
  [3] = { trainer = 4772, seller = 1261, map = 0, x = -5522, y = -1347, z = 399, at = "Amberstill Ranch", [1] = { 5864, 5872, 5873 }, [2] = { 18785, 18786, 18787 } },
  [4] = { trainer = 4753, seller = 4730, map = 1, x = 10126, y = 2529, z = 1324, at = "Darnassus",
          by = { map = 1, x = 6440, y = 500, z = 7 },     -- from another land: to Auberdine, and up by its flight and the portal (travel.lua)
           [1] = { 8629, 8631, 8632, 47100 }, [2] = { 18766, 18767, 18902 } },
  [5] = { trainer = 4773, seller = 4731, map = 0, x = 2254, y = 318, z = 35, at = "Brill", [1] = { 13331, 13332, 13333, 46308 }, [2] = { 13334, 18791, 47101 } },
  [6] = { trainer = 3690, seller = 3685, map = 1, x = -2276, y = -400, z = -9, at = "Bloodhoof Village",
          -- Up on Thunder Bluff there is no way down but the lifts; where those do not carry us, by a flight (down_from).
          master = { map = 1, x = -1197, y = 29, z = 177, at = "the flight master of Thunder Bluff" }, [1] = { 15277, 15290, 46100 }, [2] = { 18793, 18794, 18795 } },
  [7] = { trainer = 7954, seller = 7955, map = 0, x = -5457, y = -618, z = 394, at = "Kharanos", [1] = { 8563, 8595, 13321, 13322 }, [2] = { 18772, 18773, 18774 } },
  [8] = { trainer = 7953, seller = 7952, map = 1, x = -853, y = -4885, z = 22, at = "Sen'jin Village", [1] = { 8588, 8591, 8592 }, [2] = { 18788, 18789, 18790 } },
  [10] = { trainer = 16280, seller = 16264, map = 530, x = 9269, y = -7510, z = 38, at = "Thuron's Livery",
           -- Its land is reached by the orb in the ruins above the Undercity, which leads to Silvermoon (published
           -- gameobject and spell_target_position tables): walked to on that map, by the zeppelin from the other.
           by = { map = 0, x = 1805.9, y = 346, z = 70.9 }, orb = 184503, [1] = { 28927, 29220, 29221, 29222 }, [2] = { 28936, 29223, 29224 } },
  [11] = { trainer = 20914, seller = 17584, map = 530, x = -3980, y = -11926, z = 0, at = "the Exodar", [1] = { 28481, 29743, 29744 }, [2] = { 29745, 29746, 29747 } },
}
-- The two steps: from what level, the lesson, the skill it gives, prices.
M.STEPS = { { level = 20, spell = 33388, skill = 75, lesson = 40000, mount = 10000, speed = 1, name = "Apprentice Riding" },
            { level = 40, spell = 33391, skill = 150, lesson = 500000, mount = 100000, speed = 99, name = "Journeyman Riding" } }
-- The second step is 60 gold, and nothing waits for it: all of it kept back
-- would leave them without new gear for many levels (94 residents of 40 and
-- over hold 1 g in the middle, Tirion, 25 Dec). A quarter of what comes in is
-- set aside in a count of its own (s.aside), the rest is spent as before, and
-- they go when the count has reached the sum (Thrall). Kept over a restart.
M.LATER_SHARE = 0.25
local RIDING = 762
local OWN = { [2] = 3500, [9] = 10000 }     -- paladin, warlock: the summon lesson's price (errands.lua buys it)

local LOOK, ANEW = 240, 2400                -- a minute between looks; the books read anew in ten
local REST, LONG = 14400, 9600              -- an hour after a failed trip; forty minutes' walking at most
local SAY = 7200                            -- half an hour between lines on the savings

local function state()
  if type(memory.mount) ~= "table" then memory.mount = {} end
  return memory.mount
end
local function coins(c) return string.format("%d g %d s", math.floor(c / 10000), math.floor(c / 100) % 100) end

-- No way there: a blood elf in Outland, which shares its map's number with
-- Eversong. They save nothing for it.
local function cut_off(obs)
  return obs.race == 10 and obs.map == 530 and obs.y > -4000
end

-- On top of Thunder Bluff (its lifts' feet lie at 60, its lowest edge at 125).
local function on_the_bluff(obs)
  return obs.map == 1 and obs.x > -1550 and obs.x < -880 and obs.y > -420 and obs.y < 420 and obs.z > 100
end

-- The flight point we know that lies nearest to the place and not up here; none
-- known, the master himself, who is asked on the way (travel.lua). What we know
-- of flights is gone after a restart: Dunhil, who had flown to Camp Taurajo
-- twice, walked along the edge of the bluff (25 Dec).
local function down_from(obs, place)
  local air = type(memory.travel) == "table" and memory.travel.air
  local best, least
  for _, n in pairs(type(air) == "table" and type(air.known) == "table" and air.known or {}) do
    if type(n) == "table" and n.map == obs.map and n.x and n.y and not on_the_bluff({ map = n.map, x = n.x, y = n.y, z = n.z or 0 }) then
      local d = (n.x - place.x) ^ 2 + (n.y - place.y) ^ 2
      if not least or d < least then best, least = n, d end
    end
  end
  return best and { map = best.map, x = best.x, y = best.y, z = best.z, at = best.name or "a flight" } or place.master
end

-- What we have: the skill, and the speed of our best mount.
local function look(obs, s)
  local skill, speed = 0, 0
  for _, k in ipairs(wb.skills() or {}) do if k.id == RIDING then skill = k.value or 0 end end
  if skill > 0 then
    for _, b in ipairs(wb.spellbook() or {}) do
      local f = not b.passive and wb.spell(b.id)
      if f and f.auras and f.auras[1] == 78 and f.auras[2] == 32 then speed = math.max(speed, f.points[2] or 0) end
    end
  end
  s.skill, s.speed, s.count, s.level, s.read = skill, speed, wb.spell_count(), obs.level, obs.tick
end

-- The step we are on: nil when nothing is wanted now.
local function wanted(obs, s)
  for i, step in ipairs(M.STEPS) do
    if obs.level < step.level then return nil end
    local lesson, mount = s.skill < step.skill, s.speed < step.speed
    if (lesson or mount) and i == 1 and OWN[obs.class] then return nil end        -- the class trainer's
    if (lesson or mount) and i == 2 and OWN[obs.class] and not lesson then return nil end
    if lesson or mount then
      local p = type(s.price) == "table" and type(s.price[i]) == "table" and s.price[i] or {}
      if OWN[obs.class] then mount = false end
      return { i = i, step = step, lesson = lesson and (p.lesson or step.lesson) or nil, mount = mount and (p.mount or step.mount) or nil }
    end
  end
end
local function sum(w) return (w.lesson or 0) + (w.mount or 0) end
local function told(s, i, what, price)
  if type(s.price) ~= "table" then s.price = {} end
  if type(s.price[i]) ~= "table" then s.price[i] = {} end
  s.price[i][what] = price
end

local function keep_aside(obs, s)
  s.kept_at = obs.tick
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.mount = { aside = s.aside }
  wb.keep(k)
end
-- Set aside for the second step. The first time: what the last run kept, else
-- a quarter of the purse, or the whole sum when it is all there already.
local function set_aside(obs, s, w)
  local need = sum(w)
  if type(s.aside) ~= "number" then
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.mount) == "table" and k.mount.aside
    s.aside = obs.money >= need + obs.level * obs.level and need or type(k) == "number" and k or math.floor(obs.money * M.LATER_SHARE)
  elseif type(s.purse) == "number" and obs.money > s.purse then
    s.aside = s.aside + (obs.money - s.purse) * M.LATER_SHARE
  end
  s.purse, s.aside = obs.money, math.min(s.aside, obs.money, need)
  if not s.kept_at or obs.tick < s.kept_at or obs.tick - s.kept_at >= ANEW then keep_aside(obs, s) end
end

-- Kept back from other buying; drink, repairs and class lessons do not ask.
function M.put_by(obs)
  local s = memory.mount
  return type(s) == "table" and type(s.hold) == "number" and s.hold or 0
end

-- Where a trip is bound for, or nil: for who would send us elsewhere meanwhile
-- (alliance.lua: off Teldrassil by the boat; resident.lua reads memory.mount.trip).
function M.bound(obs)
  local s = memory.mount
  return type(s) == "table" and type(s.trip) == "table" and M.PLACES[obs.race or 0] or nil
end

-- On a trip and within a walk of its end: this before errands (life.lua). Class
-- lessons do not ask what is put by, and a class trainer may stand beside ours:
-- Dunzin, with 6 g and 40 yards to go, spent 3 g 51 s on six lessons in Sen'jin
-- Village, and went without (25 Dec).
local LAST = 1500
function M.nearly(obs)
  local place = M.bound(obs)
  return place ~= nil and place.map == obs.map and (place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2 < LAST ^ 2
end

local function give_up(obs, s, why, rest)
  wb.log("riding: trip given up: " .. why)
  s.trip, s.rest = nil, obs.tick + (rest or REST)
  return false
end

local function carried(obs, list)
  for _, item in ipairs(obs.items or {}) do
    for _, entry in ipairs(list) do if item.entry == entry and not item.worn then return item end end
  end
end

-- A mount in the bags is learned where we stand.
local function learn_it(obs, s, w, place)
  local item = w and not w.lesson and carried(obs, place[w.i])
  if not item then return false end
  if s.used and obs.tick >= s.used and obs.tick - s.used < 40 then return true end
  if (s.uses or 0) >= 3 then return false end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if obs.moving then wb.stop() return true end
  s.used, s.uses, s.read = obs.tick, (s.uses or 0) + 1, nil
  wb.log("riding: learning " .. (wb.item_name and wb.item_name(item.entry) or item.entry))
  wb.use_item(item.guid)
  return true
end

-- Before the trainer or the seller: true while there is something to wait for.
local function deal(obs, s, t, w, place, go)
  local teach = w.lesson ~= nil
  local entry = teach and place.trainer or place.seller
  if t.of ~= entry then t.of, t.paid, t.asked, t.fails, t.mute = entry, nil, nil, nil, nil end    -- the next of the two
  local unit
  for _, u in ipairs(obs.units or {}) do if u.entry == entry and not u.dead then unit = u break end end
  if not unit then
    t.unseen = t.unseen or obs.tick
    if obs.tick - t.unseen > 240 then return give_up(obs, s, (teach and "the trainer" or "the seller") .. " is not here") end
    return true
  end
  t.unseen = nil
  if unit.distance > 4.5 then
    if go(obs, { map = obs.map, x = unit.x, y = unit.y, z = unit.z }, 3) == "stuck" then
      t.near = (t.near or 0) + 1
      if t.near > 40 then return give_up(obs, s, "no way up to them") end
    end
    return true
  end
  if obs.moving then wb.stop() return true end
  if t.paid then                                          -- learned or bought: till it shows
    if obs.tick - t.paid < 40 then return true end
    t.paid, t.asked, t.fails = nil, nil, (t.fails or 0) + 1
    if t.fails >= 3 then return give_up(obs, s, teach and "the lesson did not come" or "the mount did not come") end
    s.read = nil                                          -- the books first: it may have come unseen
    return true
  end
  if not t.asked or t.asked.of ~= entry or obs.tick - t.asked.at > 40 then
    if t.asked and t.asked.of == entry then
      t.mute = (t.mute or 0) + 1
      if t.mute >= 3 then return give_up(obs, s, "no answer") end
    end
    t.asked = { of = entry, at = obs.tick }
    if teach then wb.trainer(unit.guid) else wb.vendor(unit.guid) end
    return true
  end
  if obs.tick - t.asked.at < 4 then return true end       -- the list shown may be an earlier one
  local list
  if teach then list = wb.trainer_spells() else list = wb.vendor_items() end
  if not list or list.npc ~= unit.guid then return true end
  if teach then
    for _, l in ipairs(list.spells) do
      if l.spell == w.step.spell then
        told(s, w.i, "lesson", l.cost)
        if l.state == "known" then s.read = nil return true end
        if l.state ~= "available" then return give_up(obs, s, "the lesson is not open to us") end
        if l.cost > obs.money then return give_up(obs, s, "short: the lesson is " .. coins(l.cost)) end
        t.paid = obs.tick
        wb.log(string.format("riding: learning %s for %s", w.step.name, coins(l.cost)))
        wb.learn(l.spell)
        return true
      end
    end
    return give_up(obs, s, "the trainer does not teach it")
  end
  if obs.free_slots == 0 then return give_up(obs, s, "no room for the mount", LOOK * 5) end
  local open = {}
  for _, item in ipairs(list.items) do
    for _, e in ipairs(place[w.i]) do if item.entry == e then open[#open + 1] = item end end
  end
  if #open == 0 then return give_up(obs, s, "the seller has none for us") end
  -- Each their own colour (the owner: they should not all match), by our own
  -- number, so it stays the same however often and in whatever order it is
  -- offered, and those made one after another differ.
  table.sort(open, function(a, b) return a.entry < b.entry end)
  local pick = open[(tonumber(string.sub(tostring(obs.guid or "0"), -4), 16) or 0) % #open + 1]
  told(s, w.i, "mount", pick.price)
  if pick.price > obs.money then return give_up(obs, s, "short: the mount is " .. coins(pick.price)) end
  t.paid = obs.tick
  wb.log(string.format("riding: buying %s for %s", pick.name or pick.entry, coins(pick.price)))
  wb.buy(pick.entry, 1)
  return true
end

-- To the orb and through it. Used once a trip: nothing within twenty seconds, and the trip is given up.
local function by_orb(obs, s, t, place, go)
  local d = math.sqrt((place.by.x - obs.x) ^ 2 + (place.by.y - obs.y) ^ 2)
  if d > 6 then
    t.walked = t.walked + 1
    if go(obs, place.by, 3) ~= "stuck" then return true end
    t.stuck = (t.stuck or 0) + 1
    if t.stuck >= 3 then return give_up(obs, s, "no way to the orb") end
    t.again = obs.tick + LOOK
    return false
  end
  if obs.moving then wb.stop() return true end
  if t.orb_at then
    if obs.tick - t.orb_at > 80 then return give_up(obs, s, "the orb did nothing") end
    return true
  end
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == place.orb then
      t.orb_at = obs.tick
      wb.log("riding: by the orb to Silvermoon")
      wb.use_object(o.guid)
      return true
    end
  end
  t.no_orb = (t.no_orb or 0) + 1
  if t.no_orb > 40 then return give_up(obs, s, "no orb here") end
  return true
end

-- For one of a party that walks together (dungeon/saddle.lua): no trip of our own, no leaving the group.
-- The books are read as in step(). The step wanted, when it can be paid or its mount lies in the bags.
local function open_to(obs)
  local place = M.PLACES[obs.race or 0]
  if not place or (obs.level or 0) < M.STEPS[1].level or not (wb.skills and wb.spellbook and wb.spell_count) or cut_off(obs) then return nil end
  local s = state()
  local t = type(s.stand) == "table" and s.stand or nil
  if not s.read or obs.tick < s.read or s.level ~= obs.level or obs.tick - s.read > ANEW or wb.spell_count() ~= s.count or t and t.paid and obs.tick % 8 == 0 then
    local before = s.speed
    look(obs, s)
    if before and before < s.speed then wb.log(string.format("riding: a mount of our own, %d%% faster", s.speed)) s.uses = nil end
  end
  local w = wanted(obs, s)
  if not w then return nil end
  if not w.lesson and carried(obs, place[w.i]) then return place, s, w end
  if type(s.rest) == "number" and obs.tick < s.rest and s.rest - obs.tick <= REST or obs.money < sum(w) + obs.level * obs.level then return nil end
  return place, s, w
end
function M.owed(obs) return (open_to(obs)) end
-- At the trainer's and the seller's: true while it uses the tick.
function M.at(obs, go)
  local place, s, w = open_to(obs)
  if not place or place.map ~= obs.map or (place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2 > 40 ^ 2 then
    if type(memory.mount) == "table" then memory.mount.stand = nil end
    return false
  end
  if learn_it(obs, s, w, place) then return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  local t = type(s.stand) == "table" and s.stand or {}
  s.stand = t
  if t.paid and not w.lesson and t.of == place.trainer then t.paid = nil end    -- the lesson shows
  if deal(obs, s, t, w, place, go) then return true end
  s.stand = nil
  return false
end

function M.step(obs, go)
  local place = M.PLACES[obs.race or 0]
  if obs.level < M.STEPS[1].level or not place or not (wb.skills and wb.spellbook and wb.spell_count) then return false end
  local s = state()
  if obs.dead or obs.ghost then
    local t = s.trip
    if t and not t.dead then t.dead, t.deaths = true, (t.deaths or 0) + 1 end
    return false
  end
  local t = s.trip
  if t then t.dead = nil end
  -- What came in since the last tick, a quarter of it (second step only).
  if s.hold and s.on == 2 and type(s.purse) == "number" and type(s.aside) == "number" and obs.money ~= s.purse then
    if obs.money > s.purse then s.aside = s.aside + (obs.money - s.purse) * M.LATER_SHARE end
    s.purse = obs.money
  end
  if obs.in_combat then return false end
  if not s.read or obs.tick < s.read or s.level ~= obs.level or obs.tick - s.read > ANEW or
     (t and obs.tick % 8 == 0 and (t.paid or wb.spell_count() ~= s.count)) then
     -- (Paid: whatever the count says. A new rank takes the old one's place in the book and leaves the
     -- count as it was: Fendan had its 47 g lesson, was judged short of the money for it, and went
     -- home without the mount, 25 Dec.)
    local before = s.speed
    look(obs, s)
    if before and before < s.speed then wb.log(string.format("riding: a mount of our own, %d%% faster", s.speed)) s.uses = nil end
  elseif not t and s.looked and obs.tick >= s.looked and obs.tick - s.looked < LOOK then return false end
  s.looked = obs.tick
  local w = wanted(obs, s)
  if w and learn_it(obs, s, w, place) then return true end
  if t and t.paid and not (w and w.lesson) and t.of == place.trainer then t.paid = nil end    -- the lesson shows
  if not w then
    if t then wb.log("riding: trip done") end
    s.trip, s.hold, s.on = nil, OWN[obs.class] and s.speed < 1 and OWN[obs.class] or 0, nil
    return false
  end
  s.on = w.i
  if w.i == 2 then set_aside(obs, s, w) end
  local cut = cut_off(obs)
  s.hold = cut and 0 or w.i == 1 and sum(w) or math.floor(s.aside)
  if not t then
    local have = w.i == 2 and s.aside or obs.money
    local short = math.max(sum(w) - have, sum(w) + (w.i == 2 and 0 or obs.level * obs.level) - obs.money)       -- a little left for repairs
    if (short > 0 or cut) and not (s.said and obs.tick >= s.said and obs.tick - s.said < SAY) then
      s.said = obs.tick
      wb.log(cut and string.format("riding: no way to %s from here yet: not saved for", place.at) or
             string.format("riding: saving for %s%s: %s of %s, %s short", w.lesson and w.step.name or "a mount", w.lesson and w.mount and " and a mount" or "",
                           coins(have), coins(sum(w)), coins(short)))
    end
    if short > 0 or cut or (s.rest and obs.tick < s.rest) then return false end
    local life = memory.life or {}
    local no_ride = place.map ~= obs.map and not (place.orb and place.by.map == obs.map) and not (ride.allowed() and not ride.resting(obs) and ride.route(obs, place.by or place))
    local wait = (life.ride and "a ride under way") or (life.leave and "away from players for the hour") or (life.retreat and "walled in") or
                 (memory.quest and memory.quest.trip and "a hand-in trip under way") or (obs.health < 0.8 * math.max(obs.max_health or 1, 1) and "hurt") or
                 (#(obs.party or {}) > 0 and (include("company").on() and "in a company" or "in a group")) or (not include("trades").free(obs) and "not free for a long way")
    -- A group of those who happened to meet is left for it: twenty had the money
    -- and waited, nearly all for this (25 Dec). A company is seen through.
    -- Only if nothing else is in the way, or it would be left for nothing, and again.
    if wait == "in a group" and not obs.in_combat and include("trades").free(obs) and not no_ride then
      wb.log("riding: the money is there: leaving the group for it")
      wb.leave_party()
    end
    if wait then
      s.looked = obs.tick - LOOK + 20                     -- for the moment only: again in five seconds
      if not (s.wait_said and obs.tick >= s.wait_said and obs.tick - s.wait_said < SAY) then
        s.wait_said = obs.tick
        wb.log("riding: the money is there, first: " .. wait)
      end
      return false
    end
    if no_ride then
      if not (s.no_ride and obs.tick >= s.no_ride and obs.tick - s.no_ride < SAY) then
        s.no_ride = obs.tick
        wb.log("riding: the money is there, but no ride to " .. place.at .. " from here")
      end
      return false
    end
    t = { at = obs.tick, walked = 0, deaths = 0 }
    s.trip = t
    wb.log(string.format("riding: to %s for %s, %s in the purse", place.at, w.lesson and w.step.name or "a mount", coins(obs.money)))
  end
  if t.deaths >= 2 then return give_up(obs, s, "died twice on the way") end
  if not t.paid and obs.money < sum(w) then return give_up(obs, s, "the money went elsewhere") end
  if t.again and obs.tick < t.again then return false end
  if t.walked > LONG then return give_up(obs, s, "forty minutes on the way") end
  local life = memory.life or {}
  if place.map ~= obs.map then
    if life.ride then return false end                    -- under way: life.lua, ride_away
    if place.orb and place.by.map == obs.map then
      life.landed, life.landed_said, life.landed_stuck = nil, nil, nil
      return by_orb(obs, s, t, place, go)
    end
    t.rides = (t.rides or 0) + 1
    local route = t.rides <= 2 and ride.allowed() and not ride.resting(obs) and ride.route(obs, place.by or place)
    if not route then return give_up(obs, s, "no ride") end
    life.ride = route
    wb.log("riding: by the " .. route.name)
    return true
  end
  life.landed, life.landed_said, life.landed_stuck = nil, nil, nil     -- off the ride: here first, not to a town
  local d = math.sqrt((place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2)
  if d < 40 then return deal(obs, s, t, w, place, go) end
  t.walked = t.walked + 1
  local by = place.master and on_the_bluff(obs) and not include("lifts").ride_them() and down_from(obs, place) or place
  if by ~= place and t.down_said ~= by.at then t.down_said = by.at wb.log("riding: down from here by " .. by.at) end
  local where = go(obs, { map = by.map, x = by.x, y = by.y, z = by.z }, 15)
  if where == "there" and by == place.master then       -- beside him: his answer takes a moment
    t.stood = (t.stood or 0) + 1
    if t.stood > 240 then return give_up(obs, s, "no flight down from Thunder Bluff") end
  end
  if where ~= "stuck" then return true end
  t.stuck = (t.stuck or 0) + 1
  -- Within a zone's walk of the trainer it is worth more tries and a shorter
  -- rest: Fendan, flown to Stormwind with 60 g, stuck fast three times inside
  -- the city, gave up 2,400 yd short and flew off again (25 Dec).
  local near = d < 3000
  if t.stuck >= (near and 6 or 3) then return give_up(obs, s, "no way on", near and ANEW or nil) end
  t.again = obs.tick + LOOK
  return false
end

return M
