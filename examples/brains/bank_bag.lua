-- A full bank gets one more bag: the place for it is bought from the banker, the bag from a vendor of the town.
--
--   local bank_bag = include("bank_bag")
--   if bank_bag.step(obs, { spend = copper, near = yards }, go) then return end
--     true only while it walks, or waits for an answer it asked for; else false: the bank has room, nothing to
--     be had, too dear, a fight, dead. Then it is safe to go on.
--     spend   the most that place and bag may cost together; how much one can spare is for the caller to say
--     near    yards from where we stand to the banker and to the vendor; how far a town's round goes, too
--     go      function(obs, place, within) -> "there" | "going" | anything else for no way
--
-- One bag at a time, and only with no free place left in the bank. A bag held already is hung
-- before one is bought. Each purchase is sent once and waited for; one without a clear receipt ends it with
-- a line in the log, and it is not begun again on this map while as many places are bought. By hand this
-- was done for thirty characters on 28 December 2026, in Ironforge: most of the new bags were full at once.
local M = {}

-- Huge Brown Sack: 12 places; it cost 95,000 copper at each of the thirty purchases (28 December 2026).
M.SACK = 4499
local BANKER = 0x20000               -- npc flag
local REPLY = 12                     -- ticks a vendor's list, or a count after its receipt, is waited for: as long as stock_up.lua waits
local BESIDE = 4                     -- yards: stock_up.lua's, for a vendor; a banker is spoken to from as near

local function apart(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end

-- A bag we hold for the bank: among our goods, not hanging in a place on us (slots 19 to 22 of 255). A sack first,
-- else the largest plain bag; that only with all four places on us taken and none of them by a smaller plain bag,
-- where it would do more good. (28 December 2026: two raiders with full banks and 0 and 2 free places before a
-- dungeon carried three backpacks of 16, and one of the two could not pay for a place and a new sack.)
local function spare_bag()
  local best, hung, least
  for _, i in ipairs(wb.items() or {}) do
    local f = wb.item(i.entry)
    local size = f and f.class == 1 and f.subclass == 0 and f.slots or nil
    if i.bag == 255 and i.slot and i.slot >= 19 and i.slot <= 22 then
      hung = (hung or 0) + 1
      if size and size < (least or size + 1) then least = size end
    elseif not i.worn then
      if i.entry == M.SACK then return i end
      if size and size > (best and best.size or 0) then best = { size = size, item = i } end
    end
  end
  if best and hung == 4 and best.size <= (least or best.size) then return best.item end
end

-- Beside whoever `is` names: the unit, once we stand there; else nil and whether there is still a way.
local function beside(obs, is, at, go)
  local him
  for _, u in ipairs(obs.units or {}) do
    if not u.dead and not u.is_player and u.hostile ~= true and is(u) and (not him or u.distance < him.distance) then him = u end
  end
  if him and him.distance <= BESIDE then
    if obs.moving then wb.stop() return nil, true end
    return him
  end
  local how = go(obs, him or at, BESIDE - 1)
  return nil, how == "going" or how == "there" and him ~= nil
end

local function nearest(rows, obs, near)
  local best
  for _, p in ipairs(rows or {}) do
    local d = apart(p, obs)
    if d <= near and (not best or d < best.d) then best = { entry = p.entry, x = p.x, y = p.y, z = p.z, d = d } end
  end
  return best
end

function M.step(obs, may, go)
  if not (wb.bank_items and wb.bank and wb.buy_bank_slot and wb.bank_bag and wb.sellers and wb.services) then return false end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  local s = memory.bank_bag
  if type(s) ~= "table" or type(s.last) ~= "number" or obs.tick < s.last or s.map ~= obs.map then s = nil end
  local _, free, places, price = wb.bank_items()
  local function over(why)
    wb.log("BANK BAG over: " .. why)
    memory.bank_bag = { over = true, map = obs.map, places = places, last = obs.tick }
    return false
  end
  if s and s.over then
    if s.places == places then return false end
    s = nil
  end
  if not s then
    if (free or 1) > 0 or not places or not price then return false end
    local bank = nearest(wb.services(BANKER, 0), obs, may.near)
    if not bank then return false end
    local held, shop = spare_bag(), nil
    if not held then
      if (obs.free_slots or 0) == 0 then return false end
      shop = nearest(wb.sellers(M.SACK), obs, may.near)
      if not shop then return false end
    end
    local f = wb.item(M.SACK)
    local cost = price + (held and 0 or f and f.buy_price or 0)
    if cost > may.spend or cost > (obs.money or 0) then return false end
    s = { map = obs.map, places = places, price = price, bank = bank, shop = shop, last = obs.tick }
    memory.bank_bag = s
    wb.log(string.format("BANK BAG: the bank is full; place %s costs %d, the bag about %d", tostring(places + 1), price, cost - price))
  end
  s.last = obs.tick
  if rawget(wb, "mounted") and wb.mounted() and wb.dismount then wb.dismount() return true end
  -- What was asked for last, by its receipt. The counts follow it a moment later, so each step below looks at what
  -- we hold, not at the receipt alone.
  local p = s.sent
  if p then
    local stage, code
    for _, e in ipairs(obs.errands or {}) do if e.id == p.id then stage, code = e.stage, e.code end end
    if stage == "sent" then return true end
    s.sent = nil
    if stage ~= "done" then return over(string.format("%s: %s %s", p.what, tostring(stage or "no receipt"), tostring(code or ""))) end
    s[p.what], s.done_at = true, obs.tick
    return true
  end
  -- Done by its receipt, and what we hold or have there does not show it yet.
  local function follows(what)
    if obs.tick - (s.done_at or obs.tick) <= REPLY then return true end
    return over(what .. " done by its receipt, and nothing to be seen of it")
  end
  local function send(what, ok, id)
    if not ok then return over(what .. " refused here: " .. tostring(id)) end
    s.sent = { what = what, id = id }
    return true
  end
  local bag = spare_bag()
  if not bag and not s.hung then
    if s.bought then return follows("bought") end
    if not s.shop then return over("the bag is gone from our bags") end
    local him, way = beside(obs, function(u) return u.entry == s.shop.entry end, s.shop, go)
    if not him then if way then return true end return over("no way to the vendor") end
    local list = wb.vendor_items and wb.vendor_items()
    if not list or list.npc ~= him.guid then
      if not s.asked then s.asked = obs.tick wb.vendor(him.guid) return true end
      if obs.tick - s.asked <= REPLY then return true end
      return over("the vendor showed nothing")
    end
    for _, row in ipairs(list.items or {}) do
      if row.entry == M.SACK then
        if row.available == 0 then return over("sold out") end
        if (row.price or 0) + s.price > math.min(may.spend, obs.money or 0) then return over(string.format("%d for the bag and %d for the place, more than the purse bears", row.price or 0, s.price)) end
        return send("bought", wb.buy(M.SACK, 1))
      end
    end
    return over("not on the vendor's list")
  end
  if s.hung then
    if free == 0 then return follows("hung") end
    over(string.format("done: %d places free in the bank, %d bags there", free, places))
    memory.bank_bag = nil                               -- full again, another may follow
    return false
  end
  local him, way = beside(obs, function(u) return math.floor((u.npc_flags or 0) / BANKER) % 2 == 1 end, s.bank, go)
  if not him then if way then return true end return over("no way to the banker") end
  if not s.opened then return send("opened", wb.bank(him.guid)) end
  if not s.place then return send("place", wb.buy_bank_slot()) end
  if places == s.places then return follows("place") end
  return send("hung", wb.bank_bag(bag.guid))
end

return M
