-- Loot that fell to the wrong hands goes to who can use it, by an ordinary trade.
--
--   gift.order(text)   "give <item id> <name>" to who has it, "take <name>" to who gets it,
--                      up to six ids before the name go in one trade, the same one twice for two of it
--                      "item <item id>": its numbers in the log. True when it was one of these
--                      "junk": vendor junk out of full bags: grey things (quality 0), and wolf meat.
--                      Nothing white or better, nothing worn; each is named in the log
--                      By itself too, grey only, with fewer than five slots free (gift.full)
--                      "drop <item id> <guid>": that very copy, while another unworn one stays
--   gift.run(obs, group)   out of a fight, every tick; group: name -> guid. True when it used the tick
local M = {}
local LONG = 360      -- ticks: a minute and a half, then it is given up, and said

local function numbers(entry)
  local f = wb.item(entry)
  if not f then return wb.log("ITEM " .. entry .. " not described yet") end
  local list = {}
  for kind, n in pairs(f.stats or {}) do list[#list + 1] = string.format("%s=%s", tostring(kind), tostring(n)) end
  table.sort(list)
  for _, id in ipairs(f.worn_spells or {}) do
    local s = wb.spell(id)
    list[#list + 1] = string.format("wears:%d aura=%s points=%s", id, tostring(s and s.auras and s.auras[1]), tostring(s and s.points and s.points[1]))
  end
  for i, n in ipairs(f.resist or {}) do if n ~= 0 then list[#list + 1] = "resist" .. i .. "=" .. n end end
  wb.log(string.format("ITEM %d %s level=%s armor=%s classes=%s %s", entry, f.name or "?", tostring(f.item_level), tostring(f.armor), tostring(f.classes), table.concat(list, " ")))
end

-- What only some classes may use and nobody wears (a token for a quest, a book of a spell): those
-- of these classes roll need and the others pass, while one of them is with us. All rolled greed on
-- Ossirian's, a priest won the ring only others can hand in, and the server let no trade of it
-- through (25 Dec 16:46, 17:01). And a weapon or armour for some classes only (a set's piece): who cannot wear it passes while
-- one who can is with us; whether those need it stays their own question (the warlocks' Nemesis Spaulders went to a hunter by
-- greed, 2 Jan 2027 03:52). `others`: ours who are there. Everything else is left to combat.rolls.
function M.rolls(obs, others)
  local list = memory.rolls
  for i = #(list or {}), 1, -1 do
    local roll = list[i]
    local f = wb.item(roll.item)
    local worn = f and (f.class == 2 or f.class == 4)
    if f and (f.class == 12 or f.class == 9 or worn) and f.classes and f.classes > 0 then
      local function fits(class) return class and math.floor(f.classes / 2 ^ (class - 1)) % 2 == 1 end
      local some, all = false, true
      for _, class in ipairs({ 1, 2, 3, 4, 5, 7, 8, 9, 11 }) do if not fits(class) then all = false end end
      for _, o in ipairs(others or {}) do if fits(o.class) then some = true end end
      local vote = not all and (not worn and fits(obs.class) and math.floor(roll.mask / 2) % 2 == 1 and "need" or not fits(obs.class) and some and "pass")
      if vote then
        wb.roll(roll.source, roll.slot, vote)
        wb.log(string.format("roll: %s on %s, for some classes only", vote, f.name or tostring(roll.item)))
        table.remove(list, i)
      end
    end
  end
end

-- The last places in the bags are for what we need: with fewer than six free nothing is rolled
-- greed on. Six of forty stood with none free; the leader won his bracers by need and they stayed
-- on the body (25 Dec 21:10). Runs before combat.rolls, which reads the mask: 4 is greed.
M.SPARE = 6
function M.spare(obs)
  if (obs.free_slots or 99) >= M.SPARE then return end
  for _, roll in ipairs(memory.rolls or {}) do
    if math.floor((roll.mask or 0) / 4) % 2 == 1 then
      roll.mask = roll.mask - 4
      wb.log(string.format("BAGS %d free: no greed on item %s, only need", obs.free_slots, tostring(roll.item)))
    end
  end
end

function M.order(text)
  local entry, name = string.match(text, "^give (%d+) (%a+)$")
  if entry then memory.gift = { entry = tonumber(entry), name = string.lower(name) } return true end
  local ids, whom = string.match(text, "^give ([%d ]+) (%a+)$")
  if ids then
    local list = {}
    for id in string.gmatch(ids, "%d+") do if #list < 6 then list[#list + 1] = tonumber(id) end end      -- a trade has six places
    memory.gift = { entry = table.remove(list, 1), more = list, name = string.lower(whom) }
    return true
  end
  name = string.match(text, "^take (%a+)$")
  if name then memory.gift = { name = string.lower(name) } return true end
  entry = string.match(text, "^item (%d+)$")
  if entry then numbers(tonumber(entry)) return true end
  if text == "junk" then memory.junk = "all" return true end
  local id, guid = string.match(text, "^drop (%d+) (%x+)$")
  if id then
    memory.drops = memory.drops or {}
    memory.drops[#memory.drops + 1] = { entry = tonumber(id), guid = guid }
    return true
  end
  return false
end

local MEAT = { [12203] = true, [12208] = true }      -- white, and nobody cooks here
-- Bags nearly full: the grey things go, looked at every ten minutes at most.
function M.full(obs)
  local at = memory.junk_at
  if (obs.free_slots or 99) >= 5 or at and obs.tick >= at and obs.tick - at < 2400 then return end
  memory.junk_at = obs.tick
  memory.junk = memory.junk or "grey"
end
-- A copy too many of what the tanks were outfitted with, again and again.
function M.drop(held)
  local d = table.remove(memory.drops, 1)
  if #memory.drops == 0 then memory.drops = nil end
  if not d then return false end
  local it, others = nil, 0
  for _, item in ipairs(held) do
    if item.entry == d.entry and not item.worn then if item.guid == d.guid then it = item else others = others + 1 end end
  end
  local ok = it and others > 0 and wb.destroy(it.guid)
  local f = wb.item(d.entry)
  wb.log(string.format("DROP %s %s (item %d) %s, %d more in the bags", ok and "thrown away:" or "refused:", f and f.name or "?", d.entry, d.guid, others))
  return ok and true or false
end
-- What a class uses up is no junk though it be grey: a rogue with four places free threw away all twenty
-- of the Flash Powder, and had no Vanish for the night (29 Dec 21:39).
local function used_up(entry)
  for _, list in pairs(include("keep").REAGENTS) do
    for _, e in ipairs(list) do if e == entry then return true end end
  end
  return false
end
-- One thing a tick; `held`: what we carry (camp.holdings).
function M.junk(held)
  for _, item in ipairs(held) do
    local f = not item.worn and wb.item(item.entry)
    if f and (f.quality == 0 and not used_up(item.entry) or memory.junk == "all" and MEAT[item.entry]) then
      if not wb.destroy(item.guid) then break end
      wb.log(string.format("JUNK thrown away: %d %s (item %d)", item.count or 1, f.name or "?", item.entry))
      return true
    end
  end
  memory.junk = nil
  wb.log("JUNK done")
  return false
end

local function over(g, how)
  wb.log(string.format("GIFT %s %s: %s", g.entry and "of item " .. g.entry .. " to" or "from", g.name, how))
  memory.gift = nil
  return false
end

function M.run(obs, group)
  local g = memory.gift
  if not g or not wb.trade then return false end
  g.from = g.from and obs.tick >= g.from and g.from or obs.tick
  local t, with = wb.trade(), group[g.name]
  if obs.in_combat or obs.dead or obs.ghost then g.put, g.laid = nil, nil return false end
  if not with then return over(g, "not in our group") end
  if obs.tick - g.from > LONG then if t then wb.trade_cancel() end return over(g, "given up") end
  if not t then
    if g.open and wb.trade_last then
      local last = wb.trade_last()
      g.open, g.put, g.laid = nil, nil, nil
      if last == "complete" then return over(g, "done") end
      wb.log("GIFT the trade ended: " .. tostring(last))
    end
    if not g.entry then if obs.moving then wb.stop() end return true end      -- who gets it stands and waits
    local u
    for _, v in ipairs(obs.units) do if v.guid == with then u = v end end
    -- Of a crowd the units are the nearest twenty-four only: six yards off and not among them, a healthstone waited
    -- ninety seconds and was given up (1 Jan 2027, 07:41). The roster has us all.
    u = u or include("raid/allies").find(obs, with)
    if not u or not u.distance then return false end
    if u.distance > 7 then if not obs.moving then wb.approach(with, 3) end return true end
    if obs.moving then wb.stop() return true end
    if not g.asked or obs.tick - g.asked > 40 then g.asked = obs.tick wb.trade_ask(with) end
    return true
  end
  if t.with ~= with then return false end
  if obs.moving then wb.stop() end
  if t.stage == "asked" then wb.trade_agree() return true end
  if t.stage ~= "open" then return true end
  g.open = true
  if g.entry and not g.put then
    if not wb.trade_put(g.entry) then wb.trade_cancel() return over(g, "it would not go in") end
    g.put = obs.tick
    return true
  end
  -- One a tick. What would not go in stays here, and what lies there goes over all the same.
  local n = (g.laid or 0) + 1
  if g.put and g.more and g.more[n] then
    g.laid = n
    if not wb.trade_put(g.more[n]) then wb.log("GIFT " .. g.more[n] .. " would not go in") end
    g.put = obs.tick
    return true
  end
  local ready = g.entry and obs.tick - g.put > 6 or not g.entry and t.they_accepted
  if ready and not t.we_accepted and not (g.said and obs.tick - g.said < 8) then g.said = obs.tick wb.trade_accept() end
  return true
end

return M
