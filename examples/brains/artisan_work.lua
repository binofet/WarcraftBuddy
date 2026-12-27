-- The artisan's work besides gathering: what to make, making it, and the
-- errands in town that keep it going (training, vials, room in the bags).
--
--   local work = include("artisan_work")
--   work.lacking(obs, s)   -- { [herb name] = how many the wanted potions still need }
--   work.scarce(obs, s)    -- { [herb name] = true }: it alone holds up a potion
--   work.craft(obs, s, left)   -- true while a potion is brewed: ten in a row, a camera called first (left: seconds of working time)
--   work.town(obs, s)      -- true while on an errand in town
--   work.go(obs, s, place, within)   -- a walk, mounted when it is long: "there" | "going" | "stuck"
--
-- `s` is artisan.lua's own store. Nothing here is about one character: what
-- each can make comes from its own recipes, what it lacks from its own bags.
--
-- What is ours to sell: only what we made ourselves, counted in s.made. The
-- potions a companion carries for its party are neither sold nor counted as stock.
local M = {}

local travel = include("world/travel")
local supply = include("supply")
local protect = include("keep")

M.FLOOR = 50000              -- copper never spent on trade: a companion's purse for its party ("artisan purse N" sets another)
-- What the purse must keep; a tool may take it below the floor.
function M.floor(tool)
  local own = memory.artisan and tonumber(memory.artisan.purse)
  return tool and 0 or own or M.FLOOR
end
local TICKS = 4               -- a second
local CRAFTS = {              -- professions, by skill line
  [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering", [182] = "Herbalism",
  [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring",
}
local RANKS = { "Journeyman", "Expert", "Artisan" }
local PROFESSION_TRAINER, VENDOR = 0x40, 0x80
local PICKS = { [2901] = true, [40772] = true, [40892] = true, [40893] = true, [20723] = true }
local PICK = 2901
local KNIVES = { [7005] = true, [12709] = true, [19901] = true, [40772] = true, [40893] = true }
local KNIFE = 7005

-- Potions for those who level: the spell that makes each and how many to keep.
-- Healing and mana in turn, lowest first; a rank we don't know is passed over.
M.ROW = 10                             -- potions brewed one after the other (see begin)
M.WANTED = {
  { spell = 2330, stock = 10 }, { spell = 2331, stock = 10 },     -- Minor Healing, Minor Mana (level 1, 5)
  { spell = 3173, stock = 40 }, { spell = 2337, stock = 40 },     -- Lesser Mana (14), Lesser Healing (3)
  { spell = 3447, stock = 40 }, { spell = 3452, stock = 40 },     -- Healing (12), Mana (22)
  { spell = 7181, stock = 20 }, { spell = 11448, stock = 20 },    -- Greater Healing (21), Greater Mana (31)
  -- Superior Healing (35), which also raises the skill from 225 to the next, Superior Mana (41). alone: only for who plays
  -- for itself; the owner's companions wait for the owner's word (27 Dec).
  { spell = 11457, stock = 20, alone = true }, { spell = 17553, stock = 20, alone = true, leave = true },
  -- leave: also for a companion given leave by the owner ("artisan superior on"), while the owner is away.
  { spell = 3757, stock = 4 }, { spell = 3755, stock = 4 },       -- Woolen Bag, Linen Bag
  -- Gear for those who start out: leather bracers, cloak, boots, belt, pants; linen cloak, pants, woolen boots, gloves.
  { spell = 9059, stock = 3 }, { spell = 9058, stock = 3 }, { spell = 2149, stock = 3 }, { spell = 3763, stock = 3 }, { spell = 9068, stock = 3 },
  { spell = 2387, stock = 2 }, { spell = 12044, stock = 2 }, { spell = 2401, stock = 2 }, { spell = 3843, stock = 2 },
  { spell = 2152, stock = 10 },                                   -- Light Armor Kit
}
-- Made on the way to something wanted: bolts from cloth, leather from scraps.
local PARTS = { [2996] = 2963, [2997] = 2964, [2318] = 2881 }
-- What a trainer teaches of the above, by skill line.
local LESSONS = { [171] = { 2330, 2331, 2337, 3173, 3447, 3452, 7181, 11448, 11457, 17553 }, [197] = { 2963, 3755, 2964, 3757, 2387, 12044, 2401, 3843 },
  [165] = { 2152, 2881, 9059, 9058, 2149, 3763, 9068 },
  [333] = { 7788, 7745 } }                                        -- Minor Striking, Minor Impact (enchants.lua)

-- The skill at which a trainer teaches each (the realm's public trainer table); none: with the craft itself.
local TAUGHT_AT = { [2331] = 25, [2337] = 55, [3447] = 110, [3173] = 120, [7181] = 155, [3452] = 160, [11448] = 205, [11457] = 215, [17553] = 260,
  [3755] = 45, [2964] = 75, [3757] = 80, [3843] = 85, [2401] = 95, [3763] = 80, [9068] = 95, [7788] = 90, [7745] = 100 }
-- What they cost, and the next rank of any craft by the cap it lifts (the same table; the good name of a trainer's
-- people takes a little off). Looked at before the way there: Gorfay, with 730c, rode to a trainer twelve times
-- for a rank of 5,000c, some of it 2,000 yards, and picked nothing in one whole half hour (25 Dec).
local PRICE = { [2331] = 100, [2337] = 1000, [3173] = 1500, [3447] = 4000, [7181] = 5000, [3452] = 5000, [11448] = 9000, [11457] = 10000, [17553] = 15000, [3755] = 100, [2964] = 100,
  [3757] = 200, [2401] = 300, [3843] = 400, [3763] = 300, [9068] = 400, [7788] = 500, [7745] = 500 }
-- The herbalism its plants ask (Sungrass, Blindweed): with less the lesson waits, and the purse is for the next rank.
local ASKS = { [11457] = 230, [17553] = 235 }
local ALONE = {}
for _, w in ipairs(M.WANTED) do if w.alone then ALONE[w.spell] = true end end
local RANK_PRICE = { [75] = 500, [150] = 5000, [225] = 50000 }

-- Everything held: obs.items stops at 64, and an artisan holds well over a
-- hundred (Nixwick bought three mining picks and saw none of them, 23 Dec).
local held_obs, held_list
function M.holdings(obs)
  if held_obs ~= obs then held_obs, held_list = obs, wb.items and wb.items() or obs.items or {} end
  return held_list
end

function M.counts(obs)
  local n = {}
  for _, item in ipairs(M.holdings(obs)) do
    if not item.worn then n[item.entry] = (n[item.entry] or 0) + (item.count or 1) end
  end
  return n
end

function M.has_pick(obs)
  for _, item in ipairs(M.holdings(obs)) do if PICKS[item.entry] then return true end end
  return false
end

local function skill_of(line)
  for _, k in ipairs(wb.skills and wb.skills() or {}) do if k.id == line then return k.value, k.max end end
end
M.skill = skill_of

function M.has_knife(obs)
  for _, item in ipairs(M.holdings(obs)) do if KNIVES[item.entry] then return true end end
  return false
end

-- ---------------------------------------------------------------- walking

local function our_mount()
  local best, speed
  for _, sp in ipairs(wb.spellbook and wb.spellbook() or {}) do
    local f = not sp.passive and wb.spell(sp.id)
    if f and f.auras and f.auras[1] == 78 and f.auras[2] == 32 and (not speed or f.points[2] > speed) then best, speed = sp.id, f.points[2] end
  end
  return best
end

-- What may be used up in making something else: not what is promised to a customer
-- (four orders for Minor Healing were broken in an hour: brewed into Lesser, 24 Dec).
local function to_use(have, item) return math.max((have[item] or 0) - supply.promised(item), 0) end

-- Out of an animal's form: in one the server refuses a brew and the saddle alike (reason 68). The three druids among
-- our alchemists were the only ones whose tries "made nothing", 53 times in the logs: Sornus came to work as a cat
-- and brewed nothing for whole half hours, all plants in the bag (25 Dec). True while it is being left; two seconds at most.
local SHAPE, DRUID, SHAMAN = 36, 11, 7
local function in_form(obs, s)
  if (obs.class ~= DRUID and obs.class ~= SHAMAN) or not wb.cancel_aura then return false end
  for _, a in ipairs(obs.auras or {}) do
    local f = a.spell and wb.spell and wb.spell(a.spell)
    for _, kind in ipairs(f and f.auras or {}) do
      if kind == SHAPE then
        if not s.unshaped or obs.tick < s.unshaped or obs.tick - s.unshaped > 40 then s.unshaped = obs.tick end
        if obs.tick - s.unshaped >= 8 then return false end
        wb.cancel_aura(a.spell)
        return true
      end
    end
  end
  return false
end
M.in_form = in_form

function M.go(obs, s, place, within)
  local far = travel.distance(obs, place)
  if far > 120 and not obs.in_combat and not (wb.mounted and wb.mounted()) and wb.outdoors and wb.outdoors() and
     not (s.saddled and obs.tick >= s.saddled and obs.tick - s.saddled < 30 * TICKS) then
    if s.mount == nil then s.mount = our_mount() or false end
    if s.mount then
      if obs.moving then wb.stop() return "going" end
      if in_form(obs, s) then return "going" end
      s.saddled = obs.tick
      wb.cast(s.mount)
      return "going"
    end
  end
  -- The mount takes three seconds of standing still.
  if s.saddled and obs.tick >= s.saddled and obs.tick - s.saddled < 4 * TICKS and not (wb.mounted and wb.mounted()) then return "going" end
  return travel.to(obs, place, within)
end

-- ---------------------------------------------------------------- what to make

-- The wanted potions we know, each with the recipe and how many are missing.
-- Only our own make counts as stock.
function M.plan(obs, s)
  local list, known = {}, {}
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do known[r.spell] = r end
  local have = M.counts(obs)
  local can, first = {}, {}
  local function ours_to_make(w) return s.alone or not w.alone or w.leave and s.superior == true end
  for _, w in ipairs(M.WANTED) do if known[w.spell] and known[w.spell].makes and ours_to_make(w) then can[known[w.spell].makes] = true end end
  local wished = supply.wished and supply.wished(obs, can) or {}
  for _, w in ipairs(M.WANTED) do
    local r = known[w.spell]
    if r and r.makes and ours_to_make(w) then
      local ours = math.min(s.made[r.makes] or 0, have[r.makes] or 0)
      -- Its parts first, as many as are lacking.
      for _, g in ipairs(r.reagents) do
        local part = known[PARTS[g.item] or 0]
        local lack = math.max(w.stock - ours, 0) * g.count - (have[g.item] or 0)
        if part and lack > 0 then
          list[#list + 1] = { recipe = part, spell = part.spell, makes = g.item, stock = 0, missing = lack }
        end
      end
      -- A row of them at the most, then our own list again: 51 of the Horde wished for 247 at once (26 Dec, 19:05).
      local asked = math.min(wished[r.makes] or 0, M.ROW) - to_use({ [r.makes] = ours }, r.makes)     -- what customers looked for and nobody had
      local p = { recipe = r, spell = w.spell, makes = r.makes, stock = w.stock, missing = math.max(w.stock - ours, asked, 0), asked = asked > 0 and asked or nil }
      if p.asked then first[#first + 1] = p else list[#list + 1] = p end
    end
  end
  -- Those before all else, the strongest first: they get the plants, and they are brewed first.
  for i = 1, #first do table.insert(list, 1, first[i]) end
  return list, have, known
end
-- The plants still lacking for what the owner gave leave to go far for: { [name] = true }, empty without leave.
function M.far_plants(obs, s)
  local out = {}
  if s.superior ~= true then return out end
  local leave = {}
  for _, w in ipairs(M.WANTED) do if w.leave then leave[w.spell] = true end end
  local list, have = M.plan(obs, s)
  for _, p in ipairs(list) do
    for _, g in ipairs(leave[p.spell] and p.missing > 0 and p.recipe.reagents or {}) do
      local name = to_use(have, g.item) < p.missing * g.count and wb.item_name and wb.item_name(g.item)
      if name and s.grows and s.grows[name] then out[name] = true end
    end
  end
  return out
end

-- The plants a potion asked for in vain still lacks: { [name] = true }.
function M.asked_for(obs, s)
  local out, rows = {}, {}
  local list, have = M.plan(obs, s)
  for _, p in ipairs(list) do
    local lacks = {}
    for _, g in ipairs(p.asked and p.recipe.reagents or {}) do
      local name = to_use(have, g.item) < p.asked * g.count and wb.item_name and wb.item_name(g.item)
      if name and s.grows and s.grows[name] then out[name], lacks[name] = true, true end
    end
    if next(lacks) then rows[#rows + 1] = { lacks = lacks, level = (supply.GOODS[p.makes] or {})[2] or 0, n = #rows } end
  end
  table.sort(rows, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.n < b.n end)
  return out, rows
end

-- Reagents the missing potions still need, by item: herbs already held are
-- given to the first on the list, then to the next.
function M.short(obs, s)
  local list, have = M.plan(obs, s)
  local left, short, blocked, whole = {}, {}, {}, {}
  for item in pairs(have) do left[item] = to_use(have, item) end
  for _, p in ipairs(list) do
    for _, g in ipairs(p.recipe.reagents) do
      local need = p.missing * g.count
      local take = math.min(need, left[g.item] or 0)
      left[g.item] = (left[g.item] or 0) - take
      if need > take then short[g.item] = (short[g.item] or 0) + need - take end
    end
    -- Held up by one thing alone? Then that is worth an errand of its own.
    if p.missing > 0 then
      local lacks, most = {}, p.missing
      for _, g in ipairs(p.recipe.reagents) do
        local can = math.floor(to_use(have, g.item) / g.count)
        if can < 1 then lacks[#lacks + 1] = g else most = math.min(most, can) end
      end
      if #lacks == 1 and most == p.missing then whole[lacks[1].item] = true end      -- it alone would finish the stock
      if #lacks == 1 then blocked[lacks[1].item] = math.max(blocked[lacks[1].item] or 0, most * lacks[1].count) end
    end
  end
  return short, blocked, whole
end

-- The same by name: a herb and the plant it is picked from share their name.
function M.lacking(obs, s)
  local out = {}
  for item, n in pairs((M.short(obs, s))) do
    local name = wb.item_name and wb.item_name(item)
    if name then out[name] = n end
  end
  return out
end

-- The one plant that holds up a wanted potion whose other plants we have, for a lot of five: { [name] = true }.
-- A part we make ourselves counts by its own plants; what no plant gives is bought. (25 Dec: four alchemists with
-- 48 to 86 Mageroyal, 41 to 72 Briarthorn and next to no Silverleaf picked 65 plants in an hour and brewed nothing.)
local LOT = 5
function M.scarce(obs, s)
  local out, by = {}, {}
  local list, have, known = M.plan(obs, s)
  for _, r in pairs(known) do if r.makes then by[r.makes] = r end end
  local function sort_out(r, n, low, held, depth)
    for _, g in ipairs(r.reagents) do
      local need, own = n * g.count, to_use(have, g.item)
      local name = wb.item_name and wb.item_name(g.item)
      if s.grows and name and s.grows[name] then
        if own < need then low[name] = true else held[name] = true end
      elseif own < need and by[g.item] and depth < 3 then
        sort_out(by[g.item], math.ceil((need - own) / g.count), low, held, depth + 1)
      end
    end
  end
  for _, p in ipairs(list) do
    if p.missing > 0 then
      local low, held = {}, {}
      sort_out(p.recipe, math.min(p.missing, LOT), low, held, 1)
      local one = next(low)
      if one and next(low, one) == nil and next(held) then out[one] = true end
    end
  end
  return out
end

-- ---------------------------------------------------------------- making it

local function makeable(p, have)
  for _, g in ipairs(p.recipe.reagents) do if to_use(have, g.item) < g.count then return false end end
  return true
end

-- How many could be made now, one after the other, each reagent used once.
local function in_a_row(list, have)
  local left, n = {}, 0
  for item in pairs(have) do left[item] = to_use(have, item) end
  for _, p in ipairs(list) do
    local most = p.missing
    for _, g in ipairs(p.recipe.reagents) do most = math.min(most, math.floor((left[g.item] or 0) / g.count)) end
    if most > 0 then
      n = n + most
      for _, g in ipairs(p.recipe.reagents) do left[g.item] = left[g.item] - most * g.count end
    end
  end
  return n
end

-- Not each potion as soon as its herbs are in the bag, but ROW of them in a row, for whoever watches (the owner, 26 Dec:
-- "we should see people ... crafting too"): of 416 rows in three hours 360 were of one to three pieces, 3 s each, over
-- before a camera could come. It is called first (CAMERA: 95 in 100 are there within 62 s), and we pick on until it
-- looks. Fewer are made when they have waited for HOLD, when the bags fill, or when the time for it ends (left).
-- And at once when nobody on our side has that kind for sale: 39 of 55 of the Horde who looked for a potion in an hour
-- found no seller while the herbs for some lay waiting for a row of ten; 17 of 45 before (26 Dec).
local ROW, HOLD, CAMERA = M.ROW, 1800, 62
local function begin(obs, s, list, have, left)
  local show, watched = rawget(wb, "show"), rawget(wb, "watched")
  if not (show and watched) then return true end          -- a client that cannot call one: each as it comes
  local n = in_a_row(list, have)
  if n < 1 then s.hold, s.called = nil, nil return false end
  if not s.hold or obs.tick < s.hold then s.hold = obs.tick end
  local pressed = obs.tick - s.hold >= HOLD * TICKS or obs.free_slots <= 4 or left ~= nil and left < 120
  if n < ROW and not pressed then
    local bare = false
    for _, p in ipairs(list) do
      -- Asked for in vain: as soon as there is enough for all of it, or for a lot.
      if p.asked and not bare then
        bare = true
        for _, g in ipairs(p.recipe.reagents) do if to_use(have, g.item) < math.min(p.asked, LOT) * g.count then bare = false end end
      end
      local good = p.missing > 0 and supply.GOODS[p.makes]
      if good and not bare and makeable(p, have) then bare = not supply.offers(obs, good[1]) end
    end
    if not bare then return false end
  end
  if n >= ROW and not pressed then
    if not s.called or obs.tick < s.called then
      s.called = obs.tick
      show("crafting", CAMERA + math.min(n * 4, 120))
    end
    if watched() == nil and obs.tick - s.called < CAMERA * TICKS then return false end
  end
  s.hold, s.called, s.row = nil, nil, true
  wb.log(string.format("artisan: %d to make in a row%s", n, watched() ~= nil and ", a camera is here" or ""))
  return true
end

-- left: seconds of working time left, where that is known.
function M.craft(obs, s, left)
  if obs.in_combat or not wb.recipes then return false end
  local b = s.brew
  if b then
    local have = M.counts(obs)[b.makes] or 0
    if have > b.had then
      local n = have - b.had
      s.made[b.makes] = math.min((s.made[b.makes] or 0) + n, have)      -- never more than the bags hold
      -- A potion brewed from a lesser one of our own uses that one up.
      for _, g in ipairs(b.from or {}) do if s.made[g.item] then s.made[g.item] = math.max(s.made[g.item] - g.count * n, 0) end end
      s.stat.crafted = (s.stat.crafted or 0) + n
      s.dirty = true
      s.failed[b.spell] = nil
      -- Each one: dev/economy.py counts what was made from these lines.
      wb.log(string.format("artisan: made %d %s, %d of our own in stock", n, b.name or wb.item_name(b.makes) or b.makes, s.made[b.makes]))
      s.brew = nil
    elseif obs.tick < b.tick or obs.tick - b.tick > 10 * TICKS then
      -- Nothing came of it: three times, and that potion rests ten minutes.
      local f = s.failed[b.spell] or { n = 0 }
      f.n, f.at = f.n + 1, obs.tick
      s.failed[b.spell], s.brew = f, nil
      if f.n == 3 then wb.log(string.format("artisan: three tries at %s made nothing: left for ten minutes", wb.item_name(b.makes) or b.makes)) end
    else
      return true
    end
  end
  if s.crafted_at and obs.tick >= s.crafted_at and obs.tick < s.crafted_at + 2 then return true end
  if obs.free_slots < 1 then return false end
  local list, have = M.plan(obs, s)
  if not s.row and not begin(obs, s, list, have, left) then return false end
  for _, p in ipairs(list) do
    local f = s.failed[p.spell]
    if f and f.n >= 3 and (obs.tick < f.at or obs.tick - f.at > 600 * TICKS) then s.failed[p.spell], f = nil, nil end
    if p.missing > 0 and not (f and f.n >= 3) and makeable(p, have) then
      s.doing = "crafting"
      if obs.moving then wb.stop() return true end
      if wb.mounted and wb.mounted() then wb.dismount() return true end
      if in_form(obs, s) then return true end
      s.brew = { spell = p.spell, makes = p.makes, had = have[p.makes] or 0, tick = obs.tick, run = s.made[p.makes] or 0,
                  name = p.recipe.name, from = p.recipe.reagents }
      s.crafted_at = obs.tick
      -- Ten and more in a row are worth a camera, which needs most of a minute to come; fewer are over before it is there.
      local show = rawget(wb, "show")
      if show and not (s.shown_brew and obs.tick >= s.shown_brew and obs.tick - s.shown_brew < 160) then
        local n = p.missing
        for _, g in ipairs(p.recipe.reagents) do n = math.min(n, math.floor(to_use(have, g.item) / g.count)) end
        if n >= 10 then s.shown_brew, s.shown_at = obs.tick, nil show("crafting", math.min(n * 4, 120)) end   -- in the place of a plant's call
      end
      wb.cast(p.spell)
      return true
    end
  end
  s.row = nil
  return false
end

-- ---------------------------------------------------------------- errands in town

local function later(s, obs, key, minutes, why)
  s.later[key] = obs.tick + minutes * 60 * TICKS
  if why then wb.log("artisan: " .. key .. " put off: " .. why) end
end
local function waits(s, obs, key)
  local at = s.later[key]
  -- Ticks start over with a restart: a date far ahead of any we set is not ours.
  if at and at - obs.tick > 241 * 60 * TICKS then s.later[key], at = nil, nil end
  return at ~= nil and obs.tick < at
end

-- A trainer of a profession, by the title under the name; the reference data
-- says only that somebody teaches some craft. Titles arrive as the server
-- answers, so nil, true means some are still unknown.
-- None is walked further for, as residents' other teachers are not: with no way to the one 2,000 yd off, Gorfay
-- set out from Tirisfal for Stranglethorn, 14,000 yd, again and again for its whole half hour (25 Dec).
local TRAIN_FAR = 6000
local function trainer_of(craft, s, obs)
  local unknown = false
  for _, p in ipairs(wb.services and wb.services(PROFESSION_TRAINER, 0, 64) or {}) do
    local c = wb.creature and wb.creature(p.entry)
    if not c then unknown = true
    elseif string.find(c.subname or "", craft, 1, true) and not waits(s, obs, "trainer " .. p.entry) and
           travel.distance(obs, p) <= TRAIN_FAR then return p end
  end
  return nil, unknown
end

-- A profession at its cap, below the highest rank a trainer in the old world gives.
local function capped()
  for _, k in ipairs(wb.skills and wb.skills() or {}) do
    if CRAFTS[k.id] and k.max < 300 and k.value >= k.max then return CRAFTS[k.id], k end
  end
end

-- What a vendor may have of us: poor (grey) things, never worn, nothing else.
-- White weapons and armour: nobody pays more for them than a vendor. Not tools, shirts or what is worn round the neck.
local function plain(item)
  local info = item.quality == 1 and not PICKS[item.entry] and not KNIVES[item.entry] and (item.inventory_type or 0) > 0 and wb.item and wb.item(item.entry)
  if not info then return false end
  return info.class == 2 and info.subclass ~= 14 and info.subclass ~= 20 or info.class == 4 and (info.subclass or 0) >= 1 and info.subclass <= 6
end
-- Trade goods of no use to our own crafts and of little worth (meat, stones, stray herbs): sold once
-- the bags are nearly full. Mira stood idle with 181 things in the bags and nothing grey (24 Dec).
local CHEAP = 250             -- copper a piece: dearer ones are kept, for the auction house
local CRAFT_GOODS = { [5] = { 197 }, [6] = { 165 }, [7] = { 186, 164, 202 }, [9] = { 171, 182 }, [12] = { 333 } }     -- cloth, leather, metal, herbs, enchanting
local PLENTY = 100            -- of one thing held: more of it is sold too, even what our own craft uses
local function stray(item, uses, counts)
  local info = item.quality == 1 and (item.sell_price or 0) <= CHEAP and wb.item and wb.item(item.entry)
  if not info or info.class ~= 7 then return false end
  if (counts[item.entry] or 0) - (item.count or 1) >= PLENTY then return true end
  if uses[item.entry] then return false end
  for _, line in ipairs(CRAFT_GOODS[info.subclass] or {}) do if skill_of(line) then return false end end
  return true
end
-- A plain bag that is not carried as one, while all four places for bags are taken: sold too once we are full.
-- (Rook held 24 small pouches from its picking of pockets and ran to a vendor every fifty seconds, 25 Dec.)
local function equipped(item) return item.bag == 255 and (item.slot or 0) >= 19 and item.slot <= 22 end
local function spare_bag(item, four)
  local info = four and not equipped(item) and item.quality == 1 and (item.sell_price or 0) <= CHEAP and wb.item and wb.item(item.entry)
  return info and info.class == 1 or false
end
-- The first thing to sell, and how many there are. all: stray goods and spare bags too.
local function junk(obs, all)
  local uses, first, n = {}, nil, 0
  local made, counts = memory.artisan and memory.artisan.made or {}, all and M.counts(obs)
  if all then for _, r in ipairs(wb.recipes and wb.recipes() or {}) do for _, g in ipairs(r.reagents or {}) do uses[g.item] = true end end end
  local bags = 0
  if all then for _, item in ipairs(M.holdings(obs)) do if equipped(item) then bags = bags + 1 end end end
  for _, item in ipairs(M.holdings(obs)) do
    if not item.worn and not protect.keep(obs, item) and (item.sell_price or 0) > 0 and (item.quality == 0 or (made[item.entry] or 0) == 0 and (plain(item) or all and (stray(item, uses, counts) or spare_bag(item, bags >= 4)))) then first, n = first or item, n + 1 end
  end
  return first, n
end
M.junk = junk          -- for dev/brain-checks/keep.lua
local FULL, TRIP = 3, 4       -- free slots at which anything goes; else so many grey stacks are worth the way

-- Gear that wants a smith. low: a weapon under a quarter, or a piece at nothing. down: not fit to fight, a weapon at
-- nothing (a wand is one, for who shoots it) or three pieces. (Arlen fought one troll for an hour with every piece
-- at nothing: the server broke off each shot of the wand; Nixwick died again and again so, 25 Dec.)
local REPAIRS = 0x1000
local function wear(obs)
  local low, down, gone = false, false, 0
  for _, i in ipairs(M.holdings(obs)) do
    if i.worn and (i.max_durability or 0) > 0 then
      local part = (i.durability or 0) / i.max_durability
      local arm = i.slot == 15 or i.slot == 17
      if part <= 0 then gone = gone + 1 end
      if arm and part < 0.25 or part <= 0 then low = true end
      if arm and part <= 0 then down = true end
    end
  end
  return low, down or gone >= 3
end

local function at_npc(p, kind, extra)
  local job = { kind = kind, at = { x = p.x, y = p.y, z = p.z }, entry = p.entry }
  for k, v in pairs(extra or {}) do job[k] = v end
  return job
end

-- The nearest of a list of traders not lately found missing.
local function trader(obs, s, list)
  for _, p in ipairs(list or {}) do if not waits(s, obs, "trader " .. p.entry) then return p end end
end

-- Wanted recipes a trainer teaches that we do not know yet: the skill line, and { [name] = true }.
local function unlearned(s, obs)
  local known = {}
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do known[r.spell] = true end
  for line, spells in pairs(LESSONS) do
    if skill_of(line) and not waits(s, obs, "recipes of " .. CRAFTS[line]) then
      local names = {}
      for _, id in ipairs(spells) do
        -- Not before the trainer would teach it: the way there is long, and found nothing (eight of ten
        -- alchemists spent a half hour on it after a restart, 25 Dec).
        local sp = not known[id] and (s.alone or not ALONE[id]) and (ASKS[id] or 0) <= (skill_of(182) or 0) and (TAUGHT_AT[id] or 0) <= (skill_of(line) or 0) and (PRICE[id] or 0) <= (obs.money or 0) - M.floor() and wb.spell(id)
        if sp and sp.name then names[sp.name] = true end
      end
      if next(names) then return line, names end
    end
  end
end

local LEAST_MEND = 100         -- copper: with less no smith is gone to

-- The next errand, or nil. Whole gear first, then room, then tools, training and vials.
local function choose(obs, s)
  if (obs.money or 0) >= LEAST_MEND and not waits(s, obs, "mending") and wear(obs) then
    local p = trader(obs, s, wb.services(REPAIRS, 0, 8))
    if p then return at_npc(p, "mend", { key = "mending", tried = {} }) end
  end
  if obs.free_slots < 10 and not waits(s, obs, "selling") then
    local full = obs.free_slots <= FULL
    local item, n = junk(obs, full)
    local p = item and (full or n >= TRIP) and trader(obs, s, wb.services(VENDOR, 0, 8))
    if p then return at_npc(p, "sell", { all = full }) end
  end
  if skill_of(186) and not waits(s, obs, "a mining pick") then
    if not M.has_pick(obs) and (obs.money or 0) >= M.floor(true) + 100 then
      local p = trader(obs, s, wb.sellers(PICK, 4))
      if p then return at_npc(p, "buy", { item = PICK, count = 1, key = "a mining pick" }) end
      later(s, obs, "a mining pick", 60, "no vendor of one on this map")
    end
  end
  if skill_of(393) and not M.has_knife(obs) and not waits(s, obs, "a skinning knife") and (obs.money or 0) >= M.floor(true) + 200 then
    local p = trader(obs, s, wb.sellers(KNIFE, 4))
    if p then return at_npc(p, "buy", { item = KNIFE, count = 1, key = "a skinning knife" }) end
    later(s, obs, "a skinning knife", 60, "no vendor of one on this map")
  end
  local line, names = unlearned(s, obs)
  if line and (obs.money or 0) > M.floor() then
    local key = "recipes of " .. CRAFTS[line]
    local p, unknown = trainer_of(CRAFTS[line], s, obs)
    if p then return at_npc(p, "train", { craft = CRAFTS[line], recipes = names, tried = {}, key = key }) end
    if not unknown then later(s, obs, key, 60, "no trainer of it within reach on this map") end
  end
  local craft, k = capped()
  if craft and not waits(s, obs, craft) and (RANK_PRICE[k.max] or 0) > (obs.money or 0) - M.floor() then
    later(s, obs, craft, 20, string.format("the next rank is %dc, and we may spend %dc", RANK_PRICE[k.max], math.max((obs.money or 0) - M.floor(), 0)))
  elseif craft and not waits(s, obs, craft) then
    local p, unknown = trainer_of(craft, s, obs)
    if p then return at_npc(p, "train", { craft = craft, line = k.id, max = k.max, key = craft }) end
    if not unknown then later(s, obs, craft, 60, "no trainer of it within reach on this map") end
  end
  local _, blocked, whole = M.short(obs, s)
  for item, n in pairs(blocked) do
    local key = "buying " .. item
    -- What grows is picked, not bought (Arlen rode 2862 yd for Silverleaf, 24 Dec).
    local grows = s.grows and s.grows[wb.item_name(item) or ""]
    -- A stack at a time: five vials a trip was five trips in an hour.
    if (n >= 3 or whole[item]) and not grows and not waits(s, obs, key) then
      local p = trader(obs, s, wb.sellers(item, 4))
      if p then return at_npc(p, "buy", { item = item, count = 20, key = key }) end
    end
  end
end

local function rank_up(list, craft, budget)
  for _, sp in ipairs(list) do
    if sp.state == "available" and sp.cost <= budget then
      for _, r in ipairs(RANKS) do
        if string.find(sp.name or "", "^" .. r) or sp.name == craft then return sp end
      end
    end
  end
end

-- At the one we came to see: true while it takes the tick, false when over.
-- Whether a thing at `each` copper goes into something that brings more than it costs. The floor does not hold
-- such a purchase back: Gorfay with 271c bought no vials at 4c under a floor of 1500 (24 Dec). A parcel's postage stays.
local POSTAGE = 30
function M.pays(s, item, each)
  local wanted = {}
  for _, w in ipairs(M.WANTED) do wanted[w.spell] = true end
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    if wanted[r.spell] and r.makes then
      -- All that is bought for one of it, together; what grows is picked and costs nothing.
      local cost, uses = 0, false
      for _, g in ipairs(r.reagents or {}) do
        if g.item == item then cost, uses = cost + each * g.count, true
        elseif not (s.grows and s.grows[wb.item_name and wb.item_name(g.item) or ""]) and wb.sellers and #(wb.sellers(g.item, 1) or {}) > 0 then
          local f = wb.item and wb.item(g.item)
          cost = cost + (f and f.buy_price or 0) * g.count
        end
      end
      local price = uses and supply.price(r.makes, r, s.grows)
      if price and price > cost then return true end
    end
  end
  return false
end

local function serve(obs, s, job, unit)
  if job.kind == "train" then
    local _, max = skill_of(job.line)
    if job.max and max and max > job.max then
      wb.log(string.format("artisan: %s trained, now to %d", job.craft, max))
      return false
    end
    if job.learned then
      if obs.tick - job.learned < 5 * TICKS then return true end
      later(s, obs, job.key, 60, "the lesson did not take")
      return false
    end
    local list = wb.trainer_spells()
    if not list or list.npc ~= unit.guid then
      if not job.asked or obs.tick - job.asked > 8 * TICKS then
        job.asks = (job.asks or 0) + 1
        if job.asks > 3 then later(s, obs, "trainer " .. job.entry, 240, "no lessons shown") return false end
        job.asked = obs.tick
        wb.trainer(unit.guid)
      end
      return true
    end
    if job.recipes then
      if job.took and obs.tick - job.took < 2 * TICKS then return true end
      for _, sp in ipairs(list.spells) do
        if sp.state == "available" and job.recipes[sp.name or ""] and not job.tried[sp.spell] and sp.cost <= (obs.money or 0) - M.floor() then
          job.tried[sp.spell], job.took = true, obs.tick
          wb.log(string.format("artisan: learning %s for %d", sp.name, sp.cost))
          wb.learn(sp.spell)
          return true
        end
      end
      later(s, obs, job.key, 240)                  -- what is left asks more skill, or is not taught here
      return false
    end
    local sp = rank_up(list.spells, job.craft, (obs.money or 0) - M.floor())
    if not sp then
      later(s, obs, "trainer " .. job.entry, 240, "no next rank of " .. job.craft .. " that we may learn or can pay")
      return false
    end
    wb.log(string.format("artisan: learning %s for %d", sp.name, sp.cost))
    wb.learn(sp.spell)
    job.learned = obs.tick
    return true
  end
  if job.kind == "mend" then
    if job.at_it and obs.tick - job.at_it < 4 then return true end
    -- The weapons first, then what is at nothing, then the rest: a thin purse goes where it counts.
    local pick, rank, left = nil, nil, 0
    for _, i in ipairs(M.holdings(obs)) do
      if i.worn and (i.max_durability or 0) > 0 and (i.durability or 0) < i.max_durability then
        left = left + 1
        local n = (i.slot == 15 or i.slot == 17) and 0 or (i.durability or 0) <= 0 and 1 or 2
        if not job.tried[i.guid] and (not pick or n < rank) then pick, rank = i, n end
      end
    end
    if pick then
      job.tried[pick.guid], job.at_it = true, obs.tick
      wb.repair(unit.guid, pick.guid)
      return true
    end
    -- All asked for: what is still worn the purse did not bear, or the smith would not.
    if left > 0 and obs.tick - job.at_it < 5 * TICKS then return true end
    wb.log(string.format("artisan: gear mended, %d pieces still worn, money %d", left, obs.money or 0))
    if left > 0 then later(s, obs, "mending", 30) end
    return false
  end
  -- A vendor: its list first.
  local list = wb.vendor_items()
  if not job.asked or not list or list.npc ~= unit.guid then
    if not job.asked or obs.tick - job.asked > 6 * TICKS then
      job.asks = (job.asks or 0) + 1
      if job.asks > 3 then later(s, obs, job.key or "selling", 30, "the vendor showed nothing") return false end
      job.asked = obs.tick
      wb.vendor(unit.guid)
    end
    return true
  end
  if job.kind == "sell" then
    if job.sold and obs.tick - job.sold < 2 then return true end
    local item = junk(obs, job.all)
    if not item or item.guid == job.last then
      if item then
        job.again = (job.again or 0) + 1
        if job.again < 8 then return true end
        later(s, obs, "selling", 30, "the vendor would not take " .. tostring(item.name))
      end
      wb.log(string.format("artisan: sold %d stacks, %d slots free", job.n or 0, obs.free_slots))
      return false
    end
    job.last, job.sold, job.n, job.again = item.guid, obs.tick, (job.n or 0) + 1, 0
    wb.sell(item.guid)
    return true
  end
  local have = M.counts(obs)[job.item] or 0
  if job.bought then
    if obs.tick - job.bought < 8 * TICKS then return true end
    later(s, obs, job.key, 30, "bought, and it did not come")
    return false
  end
  for _, row in ipairs(list.items or {}) do
    if row.entry == job.item then
      local stack = math.max(row.stack or 1, 1)
      local lots = math.ceil(job.count / stack)
      if (row.available or 0) > 0 and row.available < 1000 then lots = math.min(lots, row.available) end
      local spare = (obs.money or 0) - M.floor(job.item == PICK or job.item == KNIFE)
      if M.pays(s, job.item, row.price / stack) then spare = math.max(spare, (obs.money or 0) - POSTAGE) end
      if row.price > 0 then lots = math.min(lots, math.floor(spare / row.price)) end
      if lots < 1 then later(s, obs, job.key, 10, "more than the purse bears") return false end
      job.had, job.bought = have, obs.tick
      wb.buy(job.item, lots)
      return true
    end
  end
  later(s, obs, job.key, 60, "not sold here")
  return false
end

-- Something is on us and our gear is not fit to fight it: away, to the nearest smith. False when there is none to
-- go to, or nothing to run from: then it is fought as before.
function M.away(obs, s)
  if (obs.money or 0) < LEAST_MEND then return false end
  local _, down = wear(obs)
  if not down then return false end
  if not (s.job and s.job.kind == "mend") then
    if waits(s, obs, "mending") then return false end
    local p = trader(obs, s, wb.services(REPAIRS, 0, 8))
    if not p then return false end
    s.job = at_npc(p, "mend", { key = "mending", tried = {}, since = obs.tick })
    s.job.at.map = obs.map
    wb.log(string.format("artisan: gear broken, away from the fight to a smith, %.0f yd", travel.distance(obs, s.job.at)))
  end
  if s.job.at.map ~= obs.map then return false end
  return M.go(obs, s, s.job.at, 6) == "going"
end

function M.town(obs, s)
  if obs.in_combat then return false end
  local job = s.job
  if not job then
    if obs.tick % 20 ~= 0 then return false end
    job = choose(obs, s)
    if not job then return false end
    job.since, job.at.map = obs.tick, obs.map
    s.job = job
    -- For which of the two a trainer is sought: the log could not tell them apart (25 Dec).
    wb.log(string.format("artisan: off to %s%s, %.0f yd%s", job.kind, job.craft and (" " .. job.craft) or
                         job.item and (" " .. (wb.item_name(job.item) or job.item)) or "", travel.distance(obs, job.at),
                         job.kind == "train" and (job.recipes and ": recipes" or ": the next rank") or ""))
  end
  if job.at.map ~= obs.map or obs.tick < job.since then s.job = nil return false end
  s.doing = "errand: " .. job.kind
  if job.bought then                               -- In the bags: done, wherever we stand.
    local gained = (M.counts(obs)[job.item] or 0) - job.had
    if gained > 0 then
      wb.log(string.format("artisan: bought %d %s", gained, wb.item_name and wb.item_name(job.item) or job.item))
      s.job = nil
      return false
    end
  end
  if obs.tick - job.since > 1200 * TICKS then
    later(s, obs, job.key or "selling", 60, "twenty minutes and not done")
    s.job = nil
    return false
  end
  local unit
  for _, u in ipairs(obs.units or {}) do
    if u.entry == job.entry and not u.dead and (not unit or u.distance < unit.distance) then unit = u end
  end
  if not unit or unit.distance > 4.5 then
    if unit and unit.distance < 25 then
      if not obs.moving then wb.approach(unit.guid, 3) end
      return true
    end
    local how = M.go(obs, s, job.at, 6)
    if how == "going" then return true end
    -- This one is not to be had: another may be, so only it is put off.
    later(s, obs, (job.kind == "train" and "trainer " or "trader ") .. job.entry, 60, how == "there" and "nobody there" or "no way there")
    s.job = nil
    return false
  end
  if obs.moving then wb.stop() return true end
  if serve(obs, s, job, unit) then return true end
  s.job = nil
  return false
end

return M
