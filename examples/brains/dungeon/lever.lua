-- A stop that is a lever (instances.lua, `click` the object, `opens` a door):
-- pressed once with everybody rested, and held at until the door is open.
-- What it lets loose comes to us and is fought like any others. (Broggok's
-- cells, the Blood Furnace: four waves, then his door.)
-- Or it brings a boss (`brings`, his entry; the gong of Razorfen Downs): rung
-- again and again, rested each time, until he stands there or is down. While
-- what it called still lives the server marks it not to be clicked.
-- Or it is a fire that stays lit (`lit`; Aku'mai's four, Blackfathom): each a
-- stop of its own, done once it burns and what it called is dead. The last
-- has `opens` too: Aku'mai's door opens when all four burn and every wave is
-- dead, whichever was lit last. One passed over before is lit from there
-- (`use.fires`, all of the row): Guxdan's five, 2026-12-26 12:03:45, lit the
-- last alone, the other three given up two hours before, and stood at the door.
-- Or it frees one held in chains (`wakes`, his entry; Emberseer's altar, the
-- upper Spire): pressed once, those who hold him come, and he after them. He
-- stands there before and after, and the altar shows nothing of it: done when he
-- is dead. Pressed again only if nothing at all has come.
-- Or it makes them come for ever (`stills`; the Larva Spewer, Maraudon): struck
-- until it is gone or can be struck no more, and on. It opens nothing.
-- Or it stays pressed (`stays`; the six statues of the Temple of Atal'Hakkar, in
-- their order): done once the server marks it so that no hand can press it again.
-- Pressed out of its turn it is not so marked, and we do not go on as if it were.
local M = {}

local WAIT = 2400     -- ticks from the press: ten minutes, and on without it
local AGAIN = 40      -- ticks: a lever that can be pressed again was reset
local REST = 480      -- ticks at the lever before the press, at most
local WALK = 120      -- ticks to reach it from the stop
local TRIES = 5
local BY = 30         -- yards from the lever: a patrol that passes there joins what it lets loose
local AWAY = 480      -- ticks not at it: we fell and came back, a new try
local PATROL = 480    -- ticks at the lever for that patrol to come, at most

local QUIET = 60      -- ticks a fire burns with no fight, and its wave is taken for dead: they run fifty yards to us

-- From the press to the first of his guards on us: seven seconds (Vendan's five,
-- 2026-12-27 22:52:01 to 22:52:08, by the recording); twice that, and it did nothing.
local WOKE = 56       -- ticks

local NO_CLICK = 16   -- the flag of an object that cannot be selected now
local NO_USE = 4      -- the flag of one that cannot be used now
local function shown(obs, entry)
  if memory.run and memory.run.down and memory.run.down[entry] then return true end
  for _, u in ipairs(obs.units or {}) do
    if u.entry == entry and not u.dead then return true end
  end
  return false
end

-- What one that brings a boss called, and a wipe left alive: it goes back to where it
-- came from, and while it lives there the thing cannot be pressed. Sought there.
-- (Ragdan's five, Razorfen Downs, 2026-12-26 23:14:04: a wipe in the gong's second
-- wave; two of its four Tomb Reavers stood 90 yards off in full health, and from
-- 23:19 the five stood in full health by the gong, waiting for them.)
-- Kept with the run: what is known of the lever itself is begun anew after a wipe.
local function own(stop)
  local run = memory.run
  if type(stop) ~= "table" or not stop.brings or type(run) ~= "table" then return nil end
  if type(run.called) ~= "table" then run.called = {} end
  local t = run.called[stop.name]
  if type(t) ~= "table" then t = {} run.called[stop.name] = t end
  if type(t.called) ~= "table" then t.called = {} end
  return t
end
-- Each we fight from the press on.
function M.fight(foes, stop)
  local t, c = own(stop), memory.chore
  if not t or type(c) ~= "table" or c.name ~= stop.name or type(c.at) ~= "number" then return end
  for _, u in ipairs(foes) do
    if u.guid and not u.is_player then t.called[u.guid] = u.name or tostring(u.entry) end
  end
end
-- The nearest of them alive, where it stands; "wait" while the way is worked out; nil: none.
function M.left(obs, stop, say)
  local t = own(stop)
  if not t or obs.in_combat or not next(t.called) or not rawget(wb, "foes") then return nil end
  for _, o in ipairs(obs.objects or {}) do   -- it can be pressed again: none of them is left
    if o.entry == stop.click and o.ready and math.floor((o.flags or 0) / NO_CLICK) % 2 == 0 then t.called = {} return nil end
  end
  local ok, all = pcall(wb.foes, 200)
  local best
  for _, u in ipairs(ok and type(all) == "table" and all or {}) do
    if t.called[u.guid] and not u.dead and (u.health or 1) > 0 and type(u.x) == "number" and type(u.z) == "number" and
       (not best or (u.distance or 0) < (best.distance or 0)) then best = u end
  end
  if not best then return nil end
  local name = t.called[best.guid]
  local way, why = wb.path(best.x, best.y, best.z)
  if way == nil and why == "planning" then return "wait" end
  if type(way) ~= "table" or way.partial then
    t.called[best.guid] = nil
    say(obs, string.format("%s, called by %s: alive %.0f yards off, and no way to it", tostring(name), stop.name, best.distance or 0))
    return nil
  end
  if t.sought ~= best.guid then
    t.sought = best.guid
    say(obs, string.format("%s, called by %s, is left alive, %.0f yards off at %.0f %.0f: there first", tostring(name), stop.name, best.distance or 0, best.x, best.y))
  end
  return { x = best.x, y = best.y, z = best.z }
end

-- The name of the first boss after this stop, when it is down; else nil.
function M.beyond(stops, at, down)
  for i = (tonumber(at) or #stops) + 1, #stops do
    if stops[i].boss then return type(down) == "table" and down[stops[i].boss] and (stops[i].name or tostring(stops[i].boss)) or nil end
  end
end

-- True while at it; false when the door is open, or it came to nothing.
function M.pull(obs, stop, use)
  local lever, open
  local kept = memory.chore
  local click = type(kept) == "table" and kept.name == stop.name and type(kept.click) == "number" and kept.click or stop.click
  local like = type(stop.like) == "table" and stop.like or nil   -- any of these will do (Zul'Farrak's cages)
  local held = like and type(kept) == "table" and kept.name == stop.name and kept.guid or nil
  local walled
  for _, o in ipairs(obs.objects or {}) do
    if like and like[o.entry] then   -- the one we are at; else the nearest that no other's door stands before
      if not o.ready then open = true end
      local w = include("shut_doors").between(o) and true or false
      local nearer = not lever or (w ~= walled and walled) or (w == walled and (o.distance or 99) < (lever.distance or 99))
      if o.guid == held or lever == nil or (lever.guid ~= held and nearer) then lever, walled = o, w end
    elseif o.entry == click and (not lever or (o.distance or 99) < (lever.distance or 99)) then lever = o end
    if o.entry == stop.opens and not o.ready then open = true end
  end
  local t = memory.chore
  if type(t) ~= "table" or t.name ~= stop.name or type(t.begun) ~= "number" or type(t.tries) ~= "number" or type(t.walk) ~= "number" or obs.tick < t.begun then
    t = { name = stop.name, begun = obs.tick, tries = 0, walk = 0 }
    memory.chore = t
  end
  -- Back at a lever that can be pressed, after two minutes elsewhere: a new
  -- try with a clock of its own. (The Alliance 61s, 2026-12-25 18:10:18: all
  -- dead at 17:46, the cells shut again, and "ten minutes since" the press
  -- before that; Broggok left behind his bars.)
  local last = type(t.last) == "number" and t.last or t.at
  if t.first and lever and (lever.ready or stop.wakes) and not open and type(last) == "number" and (obs.tick - last > AWAY or obs.tick < last) then
    t = { name = stop.name, begun = obs.tick, tries = 0, walk = 0, click = t.click }
    memory.chore = t
  end
  -- He holds his place again after a wipe, however soon one of us stood up and
  -- raised the rest there: a new try, not the ten minutes from the old press.
  local wipes = memory.run and tonumber(memory.run.wipes) or 0
  if stop.wakes and t.first and wipes > (tonumber(t.wipes) or 0) then
    t = { name = stop.name, begun = obs.tick, tries = 0, walk = 0, click = t.click }
    memory.chore = t
  end
  t.last = obs.tick
  if like and lever and not walled then t.guid = lever.guid end
  local ready = lever and lever.ready
  if stop.brings then
    open = shown(obs, stop.brings)
    ready = ready and math.floor((lever.flags or 0) / NO_CLICK) % 2 == 0
  end
  if stop.stays and lever then
    local flags = lever.flags or 0
    open = math.floor(flags / NO_CLICK) % 2 == 1 or math.floor(flags / NO_USE) % 2 == 1
  end
  if stop.wakes then
    local down = memory.run and memory.run.down
    open = type(down) == "table" and down[stop.wakes] and true or false
    if t.first and obs.in_combat then t.came = true end
    ready = lever and not (t.first and (t.came or obs.tick - (t.at or 0) < WOKE))
  end
  -- The boss behind the door is dead: it was open, seen or not. (Degdan, Uldaman,
  -- 2026-12-27 01:32:01 to 01:40: Ironaya came out through the Seal and died by the
  -- keystone; the opened Seal was in no list from there, and we stood on for it.)
  if stop.opens and not open and t.first and use.beyond and use.beyond() then
    use.say(obs, string.format("done: %s (%s, who stood behind it, is dead)", stop.name, use.beyond()))
    return false
  end
  if open then use.say(obs, "done: " .. stop.name) return false end
  if stop.stills and t.first and not ready then use.say(obs, "done: " .. stop.name) return false end
  if stop.lit and lever and not ready then
    if type(t.burns) ~= "number" or obs.tick < t.burns or obs.in_combat then t.burns = obs.tick end
    if not stop.opens and obs.tick - t.burns >= QUIET then use.say(obs, "done: " .. stop.name) return false end
    t.first = t.first or obs.tick   -- lit before we came: the same wait for its wave, and for the door
    if stop.opens and obs.tick - t.burns >= QUIET and type(use.fires) == "table" then
      for _, o in ipairs(obs.objects or {}) do
        if use.fires[o.entry] and o.entry ~= click and o.ready then
          use.say(obs, string.format("%s burns and the way is shut: another beside it does not burn yet, that next, %.0f yards", stop.name, o.distance or 0))
          memory.chore = { name = stop.name, begun = obs.tick, tries = 0, walk = 0, last = obs.tick, click = o.entry }
          return true
        end
      end
    end
  end
  -- One that brings a boss is pressed more than once: ten minutes from each.
  -- Not to be clicked before our own first press: somebody's wave, the same.
  local since = t.first
  if stop.brings then since = t.at or lever and not ready and t.begun or nil end
  if type(since) == "number" and obs.tick - since > WAIT then
    use.say(obs, string.format("ten minutes since %s and %s: on without it", stop.name, (stop.brings or stop.wakes) and "he has not come" or "the way is not open"))
    return false
  end
  if stop.brings and lever and not ready and not t.first then
    memory.waited = obs.tick
    if obs.moving then wb.stop() end
    return true
  end
  if t.first and (not lever or not ready or obs.in_combat or obs.tick - (t.at or 0) < AGAIN) then   -- what it let loose is still to come
    memory.waited = obs.tick
    if obs.moving then wb.stop() end
    return true
  end
  if not lever or t.tries >= TRIES or t.walk > WALK then
    use.say(obs, string.format("cannot do %s: %s", stop.name, not lever and "not there" or t.tries >= TRIES and "no effect" or "no way to it"))
    return false
  end
  if not t.rested then
    memory.waited = obs.tick
    if obs.tick - t.begun < REST and (use.unready(obs, 30, nil, true) or use.consume(obs, true)) then
      if obs.moving then wb.stop() end
      return true
    end
    t.rested = true
  end
  if (lever.distance or 99) > 4 then
    t.walk = t.walk + 1
    if not obs.moving then wb.approach(lever.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  -- The patrol that passes the lever first, by itself: we stand here and it
  -- comes. (The Alliance 61s, 2026-12-25 17:45:40, by the film: three guards
  -- walk by fourteen yards from Broggok's lever every 62 seconds. The party
  -- rested thirty yards off, pressed it 44 seconds after they had passed, and
  -- had them and four Fel Orcs at once; all five dead.)
  local walker = use.passes and use.passes(obs, lever, BY)
  local waited = type(t.patrol) == "number" and t.patrol or 0
  if walker and not t.first and waited < PATROL then
    if waited == 0 then use.say(obs, string.format("%s walks past %s: that first, two minutes at most", walker.name or "a patrol", stop.name)) end
    t.patrol, t.rested = waited + 1, nil   -- rested again after that fight
    t.begun = obs.tick
    memory.waited = obs.tick
    return true
  end
  local may, wants = use.may_use(obs, lever)
  -- Its key in another's bag, or still in the body it came from: whoever has it opens it (key_holder.lua),
  -- asked for as long as we rest at a lever at most. (Zul'Farrak's cages: the Executioner's Key goes to
  -- whom the loot falls to.) Not a thing the row names (`with`): that one is made and carried by the leader (pieces.lua).
  if not may and not stop.with and type(wants) == "string" and not string.find(wants, "a script", 1, true) then
    if type(t.asked) ~= "number" or obs.tick < t.asked then t.asked = obs.tick end
    if obs.tick - t.asked < REST then
      memory.waited = obs.tick
      include("key_holder").call(obs, lever, wants, function(text) use.say(obs, text) end)
      return true
    end
  end
  if not may then
    use.say(obs, string.format("cannot do %s: it is locked, it wants %s", stop.name, tostring(wants)))
    return false
  end
  t.tries, t.at, t.first = t.tries + 1, obs.tick, t.first or obs.tick
  t.wipes = wipes
  if stop.brings then t.rested, t.begun = nil, obs.tick end   -- rested again before the next
  use.say(obs, "pressing " .. stop.name)
  -- One that wants a thing used on it (`with`, its key): by that thing, as a player's click does.
  local key
  if stop.with then for _, item in ipairs(use.held and use.held(obs) or {}) do if item.entry == stop.with then key = item end end end
  if key then wb.use_item(key.guid, lever.guid) else wb.use_object(lever.guid) end
  return true
end

-- The fires of a row, by entry.
function M.fires(stops)
  local all = {}
  for _, s in ipairs(type(stops) == "table" and stops or {}) do if s.lit and s.click then all[s.click] = true end end
  return all
end

-- The stop to begin at for stop `i`: the lever before it, when it has one.
-- (Gone back to for Broggok, 2026-12-25 18:11 and 18:15, the Alliance 61s
-- stood at his bars, waited for him, and left; the lever was a stop earlier.)
function M.first(stops, i)
  local before = type(stops) == "table" and type(i) == "number" and stops[i - 1]
  return type(before) == "table" and before.click and i - 1 or i
end

return M
