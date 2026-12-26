-- A resident with time on its hands at an inn (the owner, 26 Dec: "drinking and telling jokes"): a drink from the innkeeper
-- with its own coppers, a chair by the others, a toast, a joke. Where it sits and what it does there is hangout.lua's
-- (Saurfang); who hears a joke laughs by emotes.lua. Here: the drink, the count, and word to the camera.
--
--   tavern.step(obs, at, keep)   -- each tick with nothing better to do; at = the inn, keep = copper not for drink
--   tavern.pause(obs)            -- something else has us for a moment (an errand, a fight): it is still the same visit
--   tavern.leave(obs)            -- the time is over
--
-- For now the sick wait after a spirit healer (resident.lua): about nine and a half minutes, 17 of them between 12:14
-- and 14:00 on 26 Dec, spent alone on the floor.
local hangout = include("world/hangout")
local M = {}

local INNKEEPER = 0x10000
local INEBRIATE, MANA = 100, 85        -- the effect of strong drink, the aura of any other (the client's own spell data)

-- What it is to drink: 2 strong, 1 other, false neither, nil not known yet.
local kinds = {}
local function kind(entry, level)
  if kinds[entry] == nil then
    local f = wb.item(entry)
    if not f then return nil end
    local s = f.class == 0 and f.use_spell and wb.spell(f.use_spell)
    local k = false
    for _, a in ipairs(s and s.auras or {}) do if a == MANA then k = 1 end end
    for _, e in ipairs(s and s.effects or {}) do if e == INEBRIATE then k = 2 end end
    kinds[entry] = k and { k = k, level = f.required_level or 0 }
  end
  local d = kinds[entry]
  return d and d.level <= level and d.k
end

local function store()
  if type(memory.tavern) ~= "table" then memory.tavern = {} end
  return memory.tavern
end

-- One drink a visit, the cheapest strong one, else the cheapest other. True when it used the tick.
local function order(obs, t, at, keep)
  if t.served or obs.free_slots == 0 or not (wb.vendor and wb.vendor_items) then return false end
  if t.asked_for then
    -- Paid when the purse says so.
    if obs.money < t.purse then
      t.paid = t.purse - obs.money
      t.served = true
      wb.log(string.format("tavern: %s for %d c", t.asked_for, t.paid))
    elseif obs.tick - t.bought > 24 then t.served = true wb.log("tavern: no " .. t.asked_for .. " came") end
    return not t.served
  end
  local keeper
  for _, u in ipairs(obs.units or {}) do
    if u.vendor and u.hostile == false and not u.is_player and not u.dead and t.keepers[u.entry or 0] and (not keeper or u.distance < keeper.distance) then keeper = u end
  end
  if not keeper then return false end
  t.since = t.since or obs.tick
  if keeper.distance > 4 then
    if obs.tick - t.since > 60 then t.served = true return false end      -- water.lua's fifteen seconds to a vendor
    if not obs.moving then wb.approach(keeper.guid, 2.5) end
    return true
  end
  local list = wb.vendor_items()
  if not list or list.npc ~= keeper.guid then
    if not t.listed then
      if obs.moving then wb.stop() end
      t.listed = obs.tick
      wb.vendor(keeper.guid)
    elseif obs.tick - t.listed > 24 then t.served = true end               -- as long as water.lua waits for the wares
    return not t.served
  end
  local best, strong, unknown
  for _, item in ipairs(list.items or {}) do
    local k = item.available ~= 0 and kind(item.entry, obs.level)
    if k == nil then unknown = true end
    if k and obs.money - item.price >= keep and (not best or k > strong or k == strong and item.price < best.price) then best, strong = item, k end
  end
  if unknown and obs.tick - (t.listed or t.since) <= 24 then return true end
  if not best then t.served = true wb.log("tavern: nothing to drink here for our purse") return false end
  t.asked_for, t.purse, t.bought, t.drink = best.name or tostring(best.entry), obs.money, obs.tick, best.entry
  wb.buy(best.entry, 1)
  return true
end

-- At the table or the bar: emptied once there.
local function drink(obs, t)
  local job = memory.hangout and memory.hangout.job
  if not t.paid or t.drunk or not (job and job.here) or (obs.casting_spell or 0) ~= 0 then return end
  for _, item in ipairs(obs.items or {}) do
    if item.entry == t.drink and not item.worn then
      t.drunk = true
      wb.use_item(item.guid)
      return
    end
  end
end

function M.step(obs, at, keep)
  local t = store()
  if t.till_now and (obs.tick < t.till_now or t.x ~= at.x or t.y ~= at.y) then M.leave(obs) t = store() end
  if not t.at then
    t.at, t.x, t.y, t.sat, t.with, t.most, t.here, t.house = obs.tick, at.x, at.y, 0, 0, 0, 0, 0
    t.keepers = {}
    for _, n in ipairs(wb.services and wb.services(INNKEEPER, 0, 8) or {}) do t.keepers[n.entry] = true end
  end
  t.till_now, t.paused = obs.tick, nil
  if order(obs, t, at, keep) then return true end
  local busy = hangout.step(obs, { inn = at })
  if obs.tick % 8 == 0 then
    if memory.hangout and memory.hangout.sits then t.sat = t.sat + 8 end
    local n, till, house = hangout.company(obs)
    t.here = (t.here or 0) + 8
    if (house or 0) > 0 then t.house = (t.house or 0) + 8 end
    if n > 0 then
      t.with, t.most = t.with + 8, math.max(t.most, n)
      if not (t.shown and obs.time < t.shown) and till > obs.time and rawget(wb, "show") then
        t.shown = till
        wb.show("tavern", till - obs.time)
        wb.log(string.format("tavern: %d of us at a table for %d s", n + 1, till - obs.time))
      end
    elseif t.shown then
      if obs.time < t.shown and rawget(wb, "show") then wb.show() end
      t.shown = nil
    end
  end
  drink(obs, t)
  return busy
end

-- Up from the table, but the drink is had and the count goes on. (Gilnus, 26 Dec: a loaf bought in between, and the same
-- drink paid for twice.)
function M.pause(obs)
  local t = memory.tavern
  if type(t) ~= "table" or not t.at or not t.till_now or t.paused then return end
  t.paused, t.listed, t.since = true, nil, nil
  if t.shown and obs.time < t.shown and rawget(wb, "show") then wb.show() end
  if memory.hangout and memory.hangout.sits and wb.stand then wb.stand() end
  hangout.leave()
  if type(memory.hangout) == "table" then memory.hangout.sits = nil end
  t.shown = nil
end

function M.leave(obs)
  local t = memory.tavern
  if type(t) ~= "table" or not t.at then return end
  M.pause(obs)
  memory.tavern = nil
  wb.log(string.format("tavern: left after %d s, %d of them there, %d seated, %d with others of ours at the inn, %d at one table with them (%d at most), %d c for drink",
                       ((t.till_now or t.at) - t.at) / 4, (t.here or 0) / 4, t.sat / 4, (t.house or 0) / 4, t.with / 4, t.most, t.paid or 0))
end

return M
