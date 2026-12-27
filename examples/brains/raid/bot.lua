-- A repair bot in the raid: put down between two fights, all go to it, mend and sell what is needless.
--
-- When (the leader's, all gathered and nobody fighting), the first of these that holds:
--   somebody's gear is as good as gone (raid.lua, `worn_out`);
--   one more wipe like the last would bring somebody there: what a wipe costs each is read from the last one;
--   somebody has no free place in the bags, and something to sell.
-- By whom: whoever carries one, most of them first; nobody is named anywhere. Asked once for each stop and each
-- run, so a bot that does not come (skill, a refusal) holds nobody up.
-- The leader waits until all have been to it, but no longer than a visit can last (spare.lua, VISIT) from when it stood,
-- nor when it is gone; who was missing is named, and called off.
-- What is sold: spare.lua's rule, and nothing blue or better here.
-- Off until the leader is told "bots on": it is to be seen in a five before a raid leans on it (Thrall, 27 Dec).
--
--   bot.order(text)       "bots on", "bots off": true when it was one of these
--   bot.lead(obs, s)      the leader's: true while the raid waits for it
--   bot.wiped(gear)       the leader's, at a lost fight: what each had left when it set out is what the cost is read against
--   bot.heard(name, words, tick, leading)   "rv ...", the word for all of this
--   bot.run(obs, tell)    everybody's, out of a fight, every tick: true while it puts one down
local camp = include("camp")
local spare = include("raid/spare")
local M = {}
local BOT = { item = 18232, creature = 14337 }      -- Field Repair Bot 74A (item_template, creature_template)
local HEARD = 40                                    -- ticks a word holds: the ten seconds raid.lua gives any word (FRESH)

local function state()
  local r = memory.bot
  if type(r) ~= "table" then r = { cost = {}, had = {} } memory.bot = r end
  return r
end
local function carried(obs)
  local n, guid = 0, nil
  for _, item in ipairs(camp.holdings(obs)) do if item.entry == BOT.item then n, guid = n + (item.count or 1), item.guid end end
  return n, guid
end

-- s: key (this stop of this run), me, worn (percent below which gear is as good as gone), gear { [name] = percent }
-- of all who are here and up, tell(name, text), log(text)
local function why(r, s)
  local names = {}
  for name in pairs(s.gear) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do if s.gear[name] < s.worn then return string.format("%s has %.0f%% left", name, s.gear[name]) end end
  for _, name in ipairs(names) do
    local cost = r.cost[name]
    if cost and s.gear[name] - cost < s.worn then return string.format("%s has %.0f%% left and the last wipe cost %.0f", name, s.gear[name], cost) end
  end
  for _, name in ipairs(names) do if r.full and r.full[name] then return name .. " has no free place" end end
end

function M.order(text)
  if text ~= "bots on" and text ~= "bots off" then return false end
  memory.bots = text == "bots on"
  wb.log("BOT " .. (memory.bots and "used from now on" or "not used"))
  return true
end

function M.lead(obs, s)
  if not memory.bots then return false end
  local r = state()
  if r.key ~= s.key then r.key, r.asked, r.put, r.at, r.over = s.key, nil, nil, nil, nil end
  if r.over then return false end
  if r.at then
    -- Gone: the client knew it once and no longer does. In a crowd it is not among the units listed, so it is asked for by guid.
    local known = wb.sight(r.at.guid) ~= nil
    for _, u in ipairs(obs.units or {}) do known = known or u.guid == r.at.guid end
    r.at.known = r.at.known or known
    local late = obs.tick - r.at.tick >= spare.VISIT and "a visit's time is up" or r.at.known and not known and "it is gone"
    local missing = {}
    for name in pairs(s.gear) do
      if not r.done[name] then
        missing[#missing + 1] = name
        local told = r.told[name]
        if not late and (not told or obs.tick - told >= HEARD) then
          r.told[name] = obs.tick
          if name == s.me then memory.bot_at = memory.bot_at or r.at else s.tell(name, string.format("rv at %s %.1f %.1f %.1f", r.at.guid, r.at.x, r.at.y, r.at.z)) end
        end
      end
    end
    if #missing > 0 and not late then return true end
    local after = (obs.tick - r.at.tick) / 4
    if #missing == 0 then s.log(string.format("BOT all have been to it, %.0f s after it stood", after))
    else
      table.sort(missing)
      s.log(string.format("BOT %s, %.0f s after it stood: on without %s", late, after, table.concat(missing, " ")))
      for _, name in ipairs(missing) do if name == s.me then M.off() else s.tell(name, "rv off") end end
    end
    r.over, r.full = true, nil
    return false
  end
  local cause = why(r, s)
  if not cause then r.asked = nil return false end
  if not r.asked then
    r.asked, r.have, r.no = obs.tick, {}, {}
    s.log("BOT wanted: " .. cause)
    for name in pairs(s.gear) do if name ~= s.me then s.tell(name, "rv who") end end
    r.have[s.me] = carried(obs)
    return true
  end
  if obs.tick - (r.put and r.put.tick or r.asked) < HEARD then
    if r.put then return true end
    for one in pairs(s.gear) do if not r.have[one] then return true end end      -- all have answered: no longer
  end
  local name
  for one, n in pairs(r.have) do
    if n > 0 and s.gear[one] and not r.no[one] and (not name or n > r.have[name] or n == r.have[name] and one < name) then name = one end
  end
  if not name then
    r.over = true
    s.log("BOT none comes: " .. (next(r.no) and "no carrier could put one down" or "nobody carries one"))
    return false
  end
  r.no[name], r.put = "no word", { name = name, tick = obs.tick }
  s.log(string.format("BOT order: %s puts one down, %d carried", name, r.have[name]))
  if name == s.me then memory.bot_put = { tick = obs.tick } else s.tell(name, "rv put") end
  return true
end

-- What a wipe costs: what each had when the fight was begun, less what is left when all are up again.
function M.set_out(gear) state().had = gear end
function M.wiped(gear)
  local r = state()
  for name, left in pairs(gear) do
    local had = r.had[name]
    if had and had > left then r.cost[name] = had - left end
  end
  r.had = gear
end

-- Called off: who has not been there does not set out for it later.
function M.off()
  if type(memory.spare) == "table" and memory.spare.to and memory.spare.to == memory.bot_at then memory.spare = nil end
  memory.bot_at = nil
end

function M.heard(name, w, tick, leading, from_leader)
  local r = state()
  if leading then
    if w[2] == "have" and r.have then r.have[name] = tonumber(w[3])
    elseif w[2] == "full" then r.full = r.full or {} r.full[name] = true
    elseif w[2] == "no" and r.no then
      r.no[name] = true
      if r.put and r.put.name == name then r.put.tick = tick - HEARD end
      wb.log(string.format("BOT %s cannot: %s", name, table.concat(w, " ", 3)))
    elseif w[2] == "at" and tonumber(w[4]) and tonumber(w[5]) and tonumber(w[6]) and r.put and not r.at then
      r.at, r.done, r.told = { guid = w[3], x = tonumber(w[4]), y = tonumber(w[5]), z = tonumber(w[6]), tick = tick }, {}, {}
      wb.log(string.format("BOT stands at %s %s, put down by %s", w[4], w[5], name))
    elseif w[2] == "wait" and r.put and r.put.name == name then r.put.tick = tick      -- it is at it
    elseif w[2] == "ok" and r.done then r.done[name] = true end
  elseif from_leader then
    if w[2] == "who" then memory.bot_who = true
    elseif w[2] == "off" then M.off()
    elseif w[2] == "put" then memory.bot_put = memory.bot_put or { tick = tick }
    elseif w[2] == "at" and tonumber(w[4]) and tonumber(w[5]) and tonumber(w[6]) then
      if memory.bot_at and memory.bot_at.guid == w[3] then return end
      memory.bot_at = { guid = w[3], x = tonumber(w[4]), y = tonumber(w[5]), z = tonumber(w[6]) }
    end
  end
end

function M.run(obs, tell)
  if obs.in_combat or obs.dead or obs.ghost then memory.bot_put = nil return false end
  if memory.bot_who then
    memory.bot_who = nil
    tell("rv have " .. (carried(obs)))
  end
  -- Full, and with something to sell: else a bot would be spent at each stop for nothing.
  if obs.free_slots == 0 then
    if not memory.bot_full then
      memory.bot_full = true
      for _, item in ipairs(camp.holdings(obs)) do
        if spare.sells(obs, item) and ((wb.item(item.entry) or {}).quality or 9) <= 2 then tell("rv full") break end
      end
    end
  elseif obs.free_slots then memory.bot_full = nil end
  local p = memory.bot_put
  if p then
    for _, u in ipairs(obs.units or {}) do
      if u.entry == BOT.creature and not u.dead then
        memory.bot_put = nil
        tell(string.format("rv at %s %.1f %.1f %.1f", u.guid, u.x, u.y, u.z or obs.z))
        return true
      end
    end
    if obs.moving then wb.stop() return true end
    if not p.used then
      local _, guid = carried(obs)
      if not guid then memory.bot_put = nil tell("rv no none carried") return false end
      p.used = obs.tick
      wb.use_item(guid)
      return true
    end
    if obs.casting_spell then
      p.used = obs.tick
      if not p.said or obs.tick - p.said >= HEARD / 2 then p.said = obs.tick tell("rv wait") end
      return true
    end
    if obs.tick - p.used >= HEARD then
      memory.bot_put = nil
      local last = (obs.presses or {})[1]
      tell("rv no it did not come, last refusal " .. tostring(last and last.reason))
      return false
    end
    return true
  end
  local at = memory.bot_at
  if at then
    if not at.begun then
      at.begun = true
      memory.spare = { sold = 0, money = 0, plain = true, to = at }      -- spare.lua walks there, sells and mends
    elseif not memory.spare then
      memory.bot_at = nil
      tell("rv ok")
    end
  end
  return false
end

return M
