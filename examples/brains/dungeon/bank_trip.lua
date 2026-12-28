-- Before a run: what may go into the bank goes there, where a banker stands in the same town, all of
-- it while it takes it. For a raid's five, which sells nothing (camp.keep_all); the others
-- sell. A wish, not a bar (Thrall, 2026-12-28): nothing allowed, no room, no way to the
-- banker: a line, and on. All, and not only as many places as the dungeon has bosses: fives
-- that set out with 14 to 46 came home with 1 to 9 (Uther, the same night).
-- The bank full, and still fewer free places than bosses: one more bag for it (bank_bag.lua,
-- Uther's), and on with it.
-- WHAT may go says raid/to_bank.lua (Uther's): allows(obs, item, tank) -> true, or false
-- and why. Not asked: what a quest in the log collects.
-- One stack at a time, each by its own receipt; one without a sure answer ends it: a
-- stack is never sent twice.
local M = {}

local BANKER = 0x20000
local AT = 3            -- yards: where the bank was opened by hand, 27 and 28 December 2026
local FULL = 51         -- the server's code for a full bank
local SECOND = 4        -- ticks
-- Item classes, in the order Uther put them away by hand: weapons and armour, then recipes, then the rest.
local FIRST = { [2] = 1, [4] = 1, [9] = 2 }
local LATER = "not known in full yet"   -- to_bank's word for gear whose facts are still on their way

local function banker(obs, not_him)
  local best
  for _, u in ipairs(obs.units or {}) do
    if not u.is_player and not u.dead and not u.hostile and math.floor((tonumber(u.npc_flags) or 0) / BANKER) % 2 == 1 and not not_him[u.guid] and
       type(u.distance) == "number" and (not best or u.distance < best.distance) then best = u end
  end
  return best
end

-- None in view: where the nearest of this town stands, by the client's own list. (Maldan's
-- five, Ironforge, 2026-12-28 05:22:39: two stood at the bank, the three 45 to 50 yards
-- farther saw no banker and set out for the dungeon; two were 700 yards off at 05:24:20.)
local TOWN = 300   -- yards: what counts as one town for the shops (party.lua, "a smith within 300")
local function known(obs)
  local best
  for _, p in ipairs(rawget(wb, "services") and wb.services(BANKER, 0) or {}) do
    if type(p.x) == "number" and type(p.y) == "number" then
      local d = math.sqrt((p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2)
      if d <= TOWN and (not best or d < best.d) then best = { x = p.x, y = p.y, z = p.z, d = d } end
    end
  end
  return best
end

local function newest(obs, kind)
  local e
  for _, x in ipairs(obs.errands or {}) do if x.kind == kind and type(x.id) == "number" and (not e or x.id > e.id) then e = x end end
  return e
end

local function fresh(b, run)
  return type(b) == "table" and b.run == run and type(b.put) == "number" and type(b.no_way) == "table" and type(b.not_it) == "table"
end

-- One of us. `run`: the number of the last run, one visit after each. `places`: how many
-- free places a run wants, nil inside or with no dungeon named. `more(obs)`: at one more bag
-- for the full bank, true while it lasts. `walk(obs, place, within)`: M.walk's. True while at it.
function M.step(obs, places, run, items, allows, tank, more, walk)
  if not rawget(wb, "bank") or not rawget(wb, "deposit") or type(places) ~= "number" or type(obs.free_slots) ~= "number" or
     obs.in_combat or obs.dead or obs.ghost then return false end
  local b = memory.bank_trip
  if not fresh(b, run) then b = { run = run, put = 0, no_way = {}, not_it = {} } memory.bank_trip = b end
  if b.over then return false end
  local function over(why)
    b.over = true
    wb.log(string.format("bank: %d stacks put in, %d free places for %d bosses%s", b.put, obs.free_slots, places, why and ": " .. why or ""))
    return false
  end

  if b.full then   -- the vendor of the bag may stand where no banker is in view
    -- A bag more only for one who still has fewer free places than the dungeon has bosses;
    -- one begun is seen through. (Nordan's five, Ironforge, 2026-12-28 05:07 to 05:10, with 12
    -- to 28 places for ten bosses: each bought two all the same, about thirty gold a head.)
    if more and (b.buying or obs.free_slots < places) then
      b.buying = more(obs) or nil
      if b.buying then return true end
    end
    local _, free = wb.bank_items()
    if (tonumber(free) or 0) <= 0 then return over("the bank is full") end
    b.full, b.open = nil, nil
  end
  local him = banker(obs, b.no_way)
  local at = not him and not b.asked and walk and known(obs) or nil
  if not him and not at then
    if b.put > 0 and not b.asked then return over("the banker is out of view") end
    return false   -- none in view yet: we may pass one
  end
  if b.asked then   -- a receipt first
    local e = newest(obs, b.asked.kind)
    if not e or type(b.asked.after) == "number" and e.id <= b.asked.after then
      b.asked.waits = (tonumber(b.asked.waits) or 0) + 1
      if b.asked.waits > 2 then return over("no receipt for what we asked") end   -- it stands in the list from the next look on
      return true
    end
    if e.stage == "sent" then return true end   -- the client itself ends it as unknown
    local a = b.asked
    b.asked = nil
    if e.stage ~= "done" and e.stage ~= "failed" then return over("no sure answer to a " .. a.kind) end
    if a.kind == "bank" then
      if e.stage == "failed" then return over("it was not opened to us") end
      b.open = him.guid
    elseif e.stage == "done" then b.put = b.put + 1
    elseif e.code == FULL then b.full = true
    else b.not_it[a.item or 0] = true end
    return true
  end

  local item, best, later
  local wanted = include("wanted").by_quests(obs)
  for _, it in ipairs(items) do
    if not it.worn and it.guid and not b.not_it[it.guid] and it.inventory_type ~= 18 and not wanted[it.entry] then
      local ok, no = allows(obs, it, tank)
      if ok == true then
        local f = wb.item and wb.item(it.entry)
        local rank = f and FIRST[f.class] or 3
        if not best or rank < best then item, best = it, rank end
      elseif no == LATER then later = true end
    end
  end
  if not item and later then return false end   -- looked at again at the next tick; nobody is held for it
  if not item then return over(b.put == 0 and "nothing that may go there" or nil) end

  if not him then
    local how = walk(obs, at, AT)
    if how == "going" then return true end
    return over(how == "there" and "no banker where one should stand" or "no way to the banker")
  end
  if him.distance > AT then
    -- No nearer than before, standing, for as long as a smith is given (camp.lua, trade).
    if b.to ~= him.guid or type(b.best) ~= "number" or him.distance < b.best - 2 then b.to, b.best, b.stood = him.guid, him.distance, 0 end
    if obs.moving then return true end
    b.stood = (tonumber(b.stood) or 0) + 1
    if b.stood > 160 then
      b.no_way[him.guid] = true
      wb.log(string.format("bank: no way to %s, %.0f yards off", him.name or "the banker", him.distance))
      return false
    end
    wb.approach(him.guid, 2)
    return true
  end
  if obs.moving then wb.stop() return true end
  if rawget(wb, "mounted") and wb.mounted() then wb.dismount() return true end
  local kind = b.open == him.guid and "deposit" or "bank"
  local last = newest(obs, kind)
  b.asked = { kind = kind, after = last and last.id or nil, item = kind == "deposit" and item.guid or nil }
  if kind == "bank" then wb.bank(him.guid) else wb.deposit(item.guid) end
  return true
end

-- A walk in bank_bag.lua's own words: "there", "going", or nothing for no way, which is
-- said after as long without a step nearer as a smith is given (camp.lua, trade).
function M.walk(go, why)
  local at
  return function(o, p, within)
    local d = math.sqrt((p.x - o.x) ^ 2 + (p.y - o.y) ^ 2)
    if d <= within then return "there" end
    if not at or at.x ~= p.x or at.y ~= p.y or d < at.best - 2 then at = { x = p.x, y = p.y, best = d, stood = 0 } end
    if not o.moving then at.stood = at.stood + 1 end
    if at.stood > 160 then return nil end
    go(o, p, why)
    return "going"
  end
end
function M.more(go)
  local ok, bag = pcall(include, "bank_bag")
  if not ok or type(bag) ~= "table" then return nil end   -- not there yet: as if none were to be had
  local walk = M.walk(go, "to the bank's new bag")
  return function(obs) return bag.step(obs, { spend = obs.money or 0, near = TOWN }, walk) end
end

-- The others wait: whoever is at it tells the leader each second, who stands meanwhile.
local told, sent = {}, nil
function M.tell(obs, leader)
  if sent and obs.tick >= sent and obs.tick - sent < SECOND then return end
  sent = obs.tick
  wb.tell(leader, "atbank")
end
function M.heard(peer, word, now)
  if word ~= "atbank" then return false end
  told[peer] = now or 0
  return true
end
function M.others(now)   -- by a word no older than two of them
  for _, at in pairs(told) do if (now or 0) >= at and (now or 0) - at <= 2 then return true end end
  return false
end

-- Uther's list, once there is one.
local list
function M.allows()
  if list == nil then
    local ok, m = pcall(include, "raid/to_bank")
    list = ok and type(m) == "table" and type(m.allows) == "function" and m.allows or false
  end
  return list or nil
end

return M
