-- What a character has a use for that somebody may sell, and what one is worth to it: for market.lua's customer.
-- (The owner, 27 Dec: "the economy does what it wants". Of 2,762 lots put up, 2,019 found no buyer: we looked only for
-- potions and gear.) No list of names: each use comes from what we know, carry and are asked for.
--
--   local uses = include("uses")
--   uses.list(obs, extra)   -- { { key =, name = | class =, subclass =, usable =, worth = function(entry) }, ... }: what to look
--                           -- for at the auction house. worth: copper for one and how many we can use, or nil: of no use.
--                           -- extra: more of the same from who knows them (errands.uses: food, drink, ammunition, bags)
local M = {}

local supply = include("supply")
local own = supply.own
local CUT = 0.95                    -- what the auction house leaves of a price (AzerothCore: 5 in 100)

local VENDOR = 4                    -- vendors ask four times what they give

local function name_of(entry) return wb.item_name and wb.item_name(entry) end
local function sold(entry) return wb.sellers and #(wb.sellers(entry, 1) or {}) > 0 end

-- What one of a thing brings us: what one of our own last sold for, and never less than a vendor gives.
local function brings(s, entry, asked)
  local f = wb.item(entry)
  if not f or not f.sell_price then return nil end
  local was = type(s.asks) == "table" and s.asks[tostring(entry)]
  local p = type(was) == "table" and type(was.p) == "number" and not was.back and was.p or asked
  return math.max(f.sell_price, p and p * CUT or 0)
end

-- What our recipes ask for: worth what the thing made brings, less the other things that go into it. Those we hold count
-- for what a vendor gives, those a vendor sells for what he asks.
local function reagents(obs, s, out)
  local a = memory.artisan
  local working = type(a) == "table" and a.on and type(a.made) == "table"
  local short, wanted = {}, {}
  if working then
    local work = include("artisan_work")
    short = work.short(obs, a)
    for _, w in ipairs(work.WANTED or {}) do wanted[w.spell] = true end
  end
  local best = {}
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    local price = r.makes and working and wanted[r.spell] and supply.GOODS[r.makes] and supply.price(r.makes, r, a.grows) or nil
    local value = r.makes and brings(s, r.makes, price)
    local costs, all = {}, value ~= nil
    for i, g in ipairs(r.reagents or {}) do
      local f = wb.item(g.item)
      if not f or not f.sell_price then all = false break end
      costs[i] = g.count * (own.count_of(obs, g.item) < g.count and sold(g.item) and (f.buy_price or 0) or f.sell_price)
      value = value and value - costs[i]
    end
    for i, g in ipairs(all and r.reagents or {}) do
      local each = (value + costs[i]) / g.count
      -- One of our list is bought for what the stock still lacks; any other as long as making it pays.
      local n = not wanted[r.spell] and math.huge or short[g.item] or 0
      local was = best[g.item]
      if each > 0 and n > 0 and (not was or each > was.each) then best[g.item] = { each = each, n = n } end
    end
  end
  -- What teaches us our craft: worth what a vendor would ask for as much, for the pieces to the next rank.
  local workshop = include("workshop")
  local ours = workshop.skills()
  for _, r in ipairs(next(ours) and wb.recipes and wb.recipes() or {}) do
    if ours[r.skill] and (r.colour == "orange" or r.colour == "yellow") then
      for _, g in ipairs(r.reagents or {}) do
        local f = wb.item(g.item)
        local each = f and f.sell_price and math.max(f.buy_price or 0, f.sell_price * VENDOR)
        local n = workshop.room(r.skill) * g.count - own.count_of(obs, g.item)
        local was = best[g.item]
        if each and each > 0 and n > 0 and (not was or each > was.each) then best[g.item] = { each = each, n = math.max(n, was and was.n or 0) } end
      end
    end
  end
  for item, b in pairs(best) do
    local f = wb.item(item)
    if sold(item) and (f.buy_price or 0) > 0 then b.each = math.min(b.each, f.buy_price) end
    out[#out + 1] = { key = "make " .. item, item = item, name = name_of(item), each = b.each, n = b.n }
  end
end

-- What the quests in our log still ask for. What that saves us we cannot reckon: as much as may be spent at all.
local function asked_for(obs, out)
  local need = {}
  for _, q in ipairs(obs.quests or {}) do
    for _, o in ipairs(not q.complete and not q.failed and q.objectives or {}) do
      local n = o.kind == "item" and (o.need or 0) - (o.have or 0) or 0
      if n > 0 then need[o.id] = (need[o.id] or 0) + n end
    end
  end
  for item, n in pairs(need) do out[#out + 1] = { key = "quest " .. item, item = item, name = name_of(item), each = math.huge, n = n } end
end

function M.list(obs, extra)
  local all, out = {}, {}
  asked_for(obs, all)
  reagents(obs, own.store(), all)
  -- One search for a thing, whatever wants it: the use that pays the most for it.
  local by = {}
  for _, u in ipairs(all) do
    local was = by[u.item]
    if u.name and (not was or u.each > was.each) then by[u.item] = u end        -- a name the server has not told yet: next time
  end
  for item, u in pairs(by) do
    u.worth = function(entry) if entry == item then return u.each, u.n end end
    out[#out + 1] = u
  end
  table.sort(out, function(x, y) return x.key < y.key end)
  for _, u in ipairs(extra or {}) do out[#out + 1] = u end
  return out
end

return M
