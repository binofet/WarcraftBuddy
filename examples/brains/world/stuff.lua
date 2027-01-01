-- Materials by post, from whoever holds them to whoever works them (Malfurion, 27 Dec): some fourteen hundred copper bars
-- lay in the newcomers' bags while four jewelers and thirty smiths could not make their first piece. Few come by an
-- auctioneer; a mailbox is in every town. The order, the parcel and the payment are supply.lua's.
--
--   local stuff = include("stuff")
--   stuff.step(obs, go, o)   -- true while on the way to, or at, a mailbox with parcels of ours
--       o.stock  = { [item] = true }  what we would part with, or nil
--       o.money  = copper that may go for materials now;  o.spent(copper) is told what a parcel cost, and what was in it
--
-- Each thing for sale has a board of its own, stuff<item><side>, so a buyer reads only the few it asks for.
local M = {}

local supply = include("supply")
-- By their full names where the policy is not one of world/: supply.lua asks for this file from there too (an artisan's
-- price list), and those who fish and pick for themselves out of a player's party stood on "cannot read workshop" (31 Dec).
local ok, workshop = pcall(include, "workshop")
if not ok or type(workshop) ~= "table" then workshop = include("world/workshop") end
local found, prize = pcall(include, "prize")
if not found or type(prize) ~= "table" then prize = include("world/prize") end
local own = supply.own
local LIST, FRESH, LOOK = 600, 1500, 120        -- seconds between two lists of ours; an older one is nobody's; between two looks
local OPEN = 2                                  -- orders of ours at a time
-- With a prize to make: of as many as hold some, at once. By twos, four bars or three cloths each and two hours on the
-- way, the best tailor stood at one skill for eight hours (28 Dec).
local MANY, SOON = 12, 10                       -- orders; seconds between two looks
local POSTAGE, HERB, STACK = 30, 9, 5           -- copper a parcel costs the sender; a trade good's subclass; plants milled at once
local WITHIN = 700                              -- yards to a mailbox: errands go no farther for goods
local a = { made = {}, stat = {}, within = WITHIN }

local function board(entry, side) return "stuff" .. entry .. side end
-- Half way between what a vendor gives and what he asks: both are better off.
function M.price(entry)
  local f = wb.item(entry)
  local low, high = f and f.sell_price or 0, f and f.buy_price or 0
  if low <= 0 or high <= low then return nil end
  local p = math.floor((low + high) / 2)
  return p > low and p or nil, p > low and math.floor(POSTAGE / (p - low)) + 1 or nil      -- and the least that pays the postage
end

-- What is left of a thing, on its board at once: in the first forty minutes 1,955 of 2,276 orders found it sold out,
-- for the board was only as new as the seller's last list (27 Dec).
function M.hang(s, g)
  if not s.stuff_side then return end
  if g.stock >= (g.lot or 1) then
    wb.post(board(g.entry, s.stuff_side), { at = math.floor((s.now or 0) / 300) * 300, price = g.price, stock = g.stock, lot = g.lot })
  else
    wb.post(board(g.entry, s.stuff_side), nil)
    if type(s.stuff_up) == "table" then s.stuff_up[tostring(g.entry)] = nil end
  end
end

local function list(obs, s, stock)
  if s.listed and obs.time >= s.listed and obs.time - s.listed < LIST then return end
  s.listed, s.stuff, s.me = obs.time, true, obs.guid
  local side, n, goods, up = supply.side(obs), {}, {}, {}
  s.stuff_side = side
  for _, i in ipairs(own.holdings(obs)) do if stock[i.entry] and not i.worn then n[i.entry] = (n[i.entry] or 0) + (i.count or 1) end end
  for entry, have in pairs(n) do
    local price, lot = M.price(entry)
    local free = have - supply.promised(entry)
    if price and free >= lot then
      goods[#goods + 1] = { entry = entry, price = price, stock = free, lot = lot }
      up[tostring(entry)] = true
      wb.post(board(entry, side), { at = math.floor(obs.time / 300) * 300, price = price, stock = free, lot = lot })
    end
  end
  for entry in pairs(type(s.stuff_up) == "table" and s.stuff_up or {}) do if not up[entry] then wb.post(board(entry, side), nil) end end
  -- A scribe asks for plants of any kind: which there are to be had stands on a board of its own.
  local herbs = {}
  for _, g in ipairs(goods) do
    local f = wb.item(g.entry)
    if f and f.class == 7 and f.subclass == HERB then herbs[#herbs + 1] = g.entry end
  end
  if #herbs > 0 or s.stuff_herbs then wb.post("stuffherbs" .. side, #herbs > 0 and { at = math.floor(obs.time / 300) * 300, kinds = herbs } or nil) end
  s.stuff_herbs = #herbs > 0 or nil
  s.goods, s.stuff_up = goods, up
end

-- The cheapest of a thing on our side: { seller, entry, price, stock, lot }.
local function offer(obs, s, entry, most, not_of)
  local best, same = nil, 0                                 -- of several as cheap any one, so that not all go to the first
  local function see(name, g, at)
    if math.abs(obs.time - (at or 0)) < FRESH and string.lower(name) ~= string.lower(wb.name or "") and (g.price or math.huge) <= most and
       not (not_of and not_of[string.lower(name) .. entry]) and (g.stock or 0) >= (g.lot or 1) and not (s.refused[string.lower(name) .. entry] and obs.time < s.refused[string.lower(name) .. entry]) and
       (not best or g.price <= best.price) then
      same = best and g.price == best.price and same + 1 or 1
      if same > 1 and math.random(same) > 1 then return end
      best = { seller = string.lower(name), entry = entry, price = g.price, stock = g.stock, lot = g.lot or 1 } end
  end
  for _, name in ipairs(wb.posters(board(entry, supply.side(obs)))) do
    local g = wb.posted(board(entry, supply.side(obs)), name)
    if type(g) == "table" then see(name, g, g.at) end
  end
  for _, one in ipairs(supply.sellers(obs)) do
    for _, g in ipairs(one.shop.goods or {}) do if g.entry == entry then see(one.name, g, one.shop.at) end end
  end
  return best
end
-- Plants for a scribe: the lowest kind an artisan has too many of, or one of us who gathers them offers.
local function herb(obs, s, grade)
  local best, low
  local seen = {}
  local function see(entry)
    if seen[entry] then return end
    seen[entry] = true
    local f = wb.item(entry)
    if f and f.class == 7 and f.subclass == HERB and workshop.mills(entry) and (grade == true or workshop.grade(entry) == grade) and not workshop.barred(obs, entry) and (not low or (f.item_level or f.level or 0) < low) then
      local o = offer(obs, s, entry, M.worth(entry))
      if o and o.stock >= STACK then best, low = o, f.item_level or f.level or 0 end
    end
  end
  for _, one in ipairs(supply.sellers(obs)) do
    for _, g in ipairs(one.shop.goods or {}) do if g.stock >= STACK then see(g.entry) end end
  end
  local name = "stuffherbs" .. supply.side(obs)
  for _, who in ipairs(wb.posters(name)) do
    local g = wb.posted(name, who)
    if type(g) == "table" and type(g.kinds) == "table" and math.abs(obs.time - (g.at or 0)) < FRESH then for _, entry in ipairs(g.kinds) do see(entry) end end
  end
  return best
end
function M.worth(entry) local f = wb.item(entry) return f and math.max(f.buy_price or 0, (f.sell_price or 0) * 4) or 0 end

-- What a prize ordered and learnt still lacks is its maker's first: those who only practise leave it lying. A jeweler lacked
-- four copper bars for one necklace, and in two hours all eleven lots went to others before it looked (30 Dec).
-- On the board prizewant<side>: { at =, want = { [item] = count } }.
local wanted
local function first_for(obs, lacks, coming)
  local want = {}
  for _, m in ipairs(lacks) do
    local n = m.prize and m.item and m.count - (coming[m.item] or 0) or 0
    if n > 0 then want[m.item] = n end
  end
  local name = "prizewant" .. supply.side(obs)
  if next(want) then wanted = true wb.post(name, { at = obs.time, want = want }) elseif wanted ~= false then wanted = false wb.post(name, nil) end
end
local function left_for(obs)
  local name, out = "prizewant" .. supply.side(obs), {}
  for _, who in ipairs(wb.posters(name) or {}) do
    local g = string.lower(who) ~= string.lower(wb.name or "") and wb.posted(name, who)
    if type(g) == "table" and type(g.want) == "table" and type(g.at) == "number" and math.abs(obs.time - g.at) < FRESH then for item in pairs(g.want) do out[tonumber(item) or item] = true end end
  end
  return out
end

local function buy(obs, s, o)
  local ordered = prize.order() ~= nil
  if s.stuff_look and obs.time >= s.stuff_look and obs.time - s.stuff_look < (ordered and SOON or LOOK) then return end
  s.stuff_look = obs.time
  -- An order costs when its parcel is paid for: what is open is set aside, what was refused is free again.
  local open, asked, money, coming, of = 0, {}, o.money or 0, {}, {}
  for _, x in ipairs(s.orders) do
    if x.kind == "stuff" then
      open, asked[x.entry], money = open + 1, true, money - x.count * x.price
      coming[x.entry], of[x.seller .. x.entry] = (coming[x.entry] or 0) + x.count, true
    end
  end
  if ordered then asked = {} end
  local lacks = ordered and workshop.missing(obs)
  if lacks then first_for(obs, lacks, coming) end
  if open >= (ordered and math.min(MANY, obs.free_slots or 0) or OPEN) or (obs.free_slots or 0) < 2 then return end
  local others = not (lacks and lacks[1] and lacks[1].prize) and left_for(obs) or {}
  for _, m in ipairs(lacks or workshop.missing(obs)) do
    local g
    if m.item and not asked[m.item] and not others[m.item] then g = offer(obs, s, m.item, M.worth(m.item), of) elseif m.herb then g = herb(obs, s, m.herb) end
    if g and not asked[g.entry] and not of[g.seller .. g.entry] then
      local each = m.herb and STACK or ordered and 1 or m.each or STACK      -- of no use in smaller numbers, from one alone
      local n = math.min(m.count - (coming[g.entry] or 0), g.stock, math.floor(money / g.price))
      n = math.floor(n / each) * each
      -- Fewer wanting than the least that pays the postage: that least is bought. A jeweler who lacked two copper bars, of
      -- which nobody posts fewer than three, asked every ten seconds for three hours and ordered none (29 Dec).
      if n > 0 and n < g.lot and g.stock >= g.lot and money >= g.lot * g.price then n = g.lot end
      if n >= each and n >= g.lot then
        s.orders[#s.orders + 1] = { kind = "stuff", entry = g.entry, count = n, price = g.price, seller = g.seller, at = obs.time, stage = "asked" }
        own.keep(s)
        wb.tell(g.seller, string.format("supply:order %d %d %d %s", g.entry, n, g.price, obs.guid or ""))
        wb.log(string.format("stuff: ordered %d %s of %s at %dc each", n, own.name_of(g.entry), g.seller, g.price))
        return
      end
    end
  end
end

function M.step(obs, go, o)
  if not (wb.post and wb.posters and wb.posted and wb.tell and obs.time and obs.race) or obs.dead or obs.ghost or obs.in_combat then return false end
  local s = own.store()
  s.now = obs.time
  if s.stuff_paid then if o.spent then o.spent(s.stuff_paid, s.stuff_got) end s.stuff_paid, s.stuff_got = nil, nil end
  if s.selling then return false end                           -- an artisan at work has its own post
  if o.stock and (next(o.stock) or s.stuff_up and next(s.stuff_up)) then list(obs, s, o.stock) end
  if next(workshop.skills()) and (o.money or 0) > 0 then buy(obs, s, o) end
  if #s.jobs + #s.sent > 0 and (s.round or not s.pending) then return supply.deliver(obs, a, go) == true end
  return false
end

return M
