-- A door opened by standing somebody a drink (a stop with `ale`): the back door of the
-- Grim Guzzler, Blackrock Depths. Its lock takes only a key picked from the barkeeper's
-- pocket, and that turns the whole bar on us. The quiet way, by the public guides
-- (warcraft.wiki.gg, Grim Guzzler and Private Rocknot): mugs bought from the barkeeper,
-- given to Private Rocknot two at a time; he goes to the kegs, breaks a tap, and what
-- runs out bursts the door. Never a mug from a table, never a blow in there.
-- (Gardan's five and Maldan's, 28 December 2026, 17:56 and 18:10: eight bosses each,
-- nobody dead after it, and both ended before this door.)
--
--   stop.ale = { item, need, each, quest, to, seller = { entry, x, y, z }, wait = { x, y, z } }
--   stop.x .. z is where the drinker stands (`to`, his entry), stop.opens the door.
local M = {}

local REACH = 4       -- yards: the server answers a word within five
local PATIENCE = 360  -- ticks for the door to open after the last mug: a `talk` stop's own (party.lua, talk)
local VAIN = 6        -- buys that add nothing: the seller refuses us (camp.lua, the same)

local function holds(list, entry)
  local n = 0
  for _, item in ipairs(list or {}) do if item.entry == entry then n = n + (item.count or 1) end end
  return n
end
local function seen(obs, entry)
  for _, u in ipairs(obs.units or {}) do if u.entry == entry and not u.dead and not u.hostile then return u end end
end
local function under_way(obs)
  for _, e in ipairs(obs.errands or {}) do if e.stage == "sent" then return true end end
  return false
end

-- Are we at it: begun, and wherever in the bar it has led us?
function M.begun(stop)
  local t = memory.chore
  return stop.ale ~= nil and type(t) == "table" and t.name == stop.name and type(t.ale) == "string"
end

-- To them, and still. True while on the way. The place first: the bar is full, and only
-- the nearest twenty-four are in view.
local function to(obs, who, place, use)
  if not who then
    if (obs.x - place.x) ^ 2 + (obs.y - place.y) ^ 2 > 9 then use.go(obs, place, "through the bar") return true end
    return false
  end
  if (who.distance or 99) > REACH then
    if not obs.moving then wb.approach(who.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  return false
end

-- The leader's, out of a fight. True while at it; false when the door stands open or it
-- came to nothing (said).
function M.step(obs, stop, use)
  local a = stop.ale
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == stop.opens and not o.ready then
      local t = memory.chore
      use.say(obs, string.format("done: %s%s", stop.name, M.begun(stop) and type(t.gave) == "number" and
                                 string.format(", %.0f seconds after the last mug", (obs.tick - t.gave) / 4) or ""))
      return false
    end
  end
  if not M.begun(stop) then memory.chore = { name = stop.name, ale = "buy", vain = 0, asked = 0, walk = 0 } end
  local t = memory.chore
  local function fail(why) use.say(obs, string.format("cannot do %s: %s", stop.name, why)) return false end
  memory.waited = obs.tick
  use.phase(obs, "walk")
  local n = holds(use.holdings(obs), a.item)
  if t.ale == "buy" and n >= a.need then t.ale, t.vain, t.left = "give", 0, nil end
  if t.ale == "give" and n < a.each then
    t.ale, t.gave = "wait", obs.tick
    use.say(obs, stop.name .. ": all given, to the door")
  end

  if t.ale == "wait" then
    if type(t.gave) ~= "number" or obs.tick < t.gave then t.gave = obs.tick end
    if obs.tick - t.gave > PATIENCE then
      if t.again then return fail("the door stays shut after two rounds") end
      memory.chore = { name = stop.name, ale = "buy", vain = 0, asked = 0, walk = 0, again = true }
      use.say(obs, stop.name .. ": the door is still shut, another round")
      return true
    end
    if (obs.x - a.wait.x) ^ 2 + (obs.y - a.wait.y) ^ 2 > 9 then use.go(obs, a.wait, "to the door he opens") return true end
    use.phase(obs, "ready")
    if obs.moving then wb.stop() end
    return true
  end

  local buying = t.ale == "buy"
  local place = buying and a.seller or stop
  local who = seen(obs, buying and a.seller.entry or a.to)
  t.walk = (tonumber(t.walk) or 0) + 1
  if t.walk > PATIENCE then return fail(buying and "the seller is not reached" or "he is not reached") end
  if to(obs, who, place, use) then return true end
  if not who then return fail(buying and "nobody there to sell" or "nobody there to drink it") end
  t.walk = 0
  if under_way(obs) then return true end
  if type(t.at) == "number" and obs.tick >= t.at and obs.tick - t.at < 4 then return true end
  t.at = obs.tick
  if buying then
    local list = wb.vendor_items()
    if type(list) ~= "table" or list.npc ~= who.guid then
      t.asked = (tonumber(t.asked) or 0) + 1
      if t.asked > 3 then return fail("he shows us nothing for sale") end
      wb.vendor(who.guid)
      return true
    end
    local price
    for _, item in ipairs(list.items or {}) do if item.entry == a.item then price = item.price or 0 end end
    if not price then return fail("he does not sell it") end
    if (obs.money or 0) < price * (a.need - n) then return fail(string.format("%d copper wanted, we have %d", price * (a.need - n), obs.money or 0)) end
    if n == 0 and obs.free_slots == 0 then return fail("no free place in our bags for it") end
  end
  if t.left == n then t.vain = (tonumber(t.vain) or 0) + 1 else t.left, t.vain = n, 0 end
  if t.vain > VAIN then return fail(buying and "he does not sell us any" or "he does not take it") end
  if buying then wb.buy(a.item, 1) else wb.quest_turn_in(who.guid, a.quest, 0) end
  return true
end

-- The door a stop lies `behind`: seen open in this run?
local function burst(obs, door, run)
  if type(run) ~= "table" then return false end
  if type(run.burst) ~= "table" then run.burst = {} end
  for _, o in ipairs(obs.objects or {}) do if o.entry == door and not o.ready then run.burst[door] = true end end
  return run.burst[door] == true
end

-- Is this stop's boss to be left in peace? One who stands quiet among the guests until the
-- door bursts (the stop's `behind`): not sought, not struck in passing, not gone back for
-- while it has not been seen open. (Found by Uther before it was ever loaded: the round
-- come to nothing, the leader two yards from Phalanx struck him in the middle of the bar.)
function M.left(obs, stop, run)
  return type(stop) == "table" and stop.behind ~= nil and not burst(obs, stop.behind, run)
end

-- Where one that turns on us is to be fought, when its stop names a place (`fight_at`):
-- Phalanx, by the bar's back door, goes for us among forty guests who mind their own
-- business until one of our spells strikes them. Halfway down the ramp behind the door
-- they are behind its wall. (The same guides.) No such place while the door is shut.
function M.ground(obs, foes, stops, run)
  for _, u in ipairs(foes or {}) do
    for _, s in ipairs(stops or {}) do
      if s.fight_at and s.boss == u.entry and not M.left(obs, s, run) then return s.fight_at end
    end
  end
end

return M
