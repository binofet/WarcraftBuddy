-- What a character does to keep going: bags, what to keep, sell or wear,
-- vendors, repair, class trainers, food, drink, ammunition and bags to buy.
--
--   local errands = include("errands")
--   errands.see(obs)          -- every tick: remembers who sells, mends and teaches where
--   errands.rest(obs)         -- between fights: eats and drinks; true while it does
--   errands.step(obs, keep, reach)  -- true while on an errand; keep = set of item entries not to
--                                   sell; reach caps the walk in yards, except for urgent needs
--   errands.score(entry, obs) -- worth of an item to us; above its sell price means an upgrade
--
-- NPCs are known by having been seen, never by a list. What an errand needs
-- is judged from the bags and the purse; a need the purse cannot meet, or
-- that failed, is left alone for a while.

local travel = include("travel")
local class = include("class")
local water = include("water")         -- how much drink is enough, conjuring, buying within 40 yd
local petfood = include("petfood")     -- what each kind of pet eats (Thrall, 24 Dec)
local trades = include("trades")
local away = include("lessons_away")   -- lessons over the sea
local bags = include("dungeon/bags")   -- how big each bag is, and which to change
local protect = include("keep")        -- what is never sold (Malfurion)
local trip_trainer                      -- a training trip's trainer (below)
local lacking                           -- the cheapest role lesson we lack (below)
local drink_marks                       -- how many drinks are low and how many enough (below)
local order = include("training_order")  -- what to buy first, and the money kept back
local M = {}

-- The server shows the trainer flag only on a trainer who will teach us;
-- the class trainer flag it shows on every class trainer.
local TRAINER, CLASS_TRAINER, REPAIRS, VENDOR = 0x10, 0x20, 0x1000, 0x80
local USES_MANA = { [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }
local CASTER = { [5] = true, [8] = true, [9] = true }

local WEAPON_SKILL = { [0] = "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces",
  "Polearms", "One-Handed Swords", "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers",
  [16] = "Thrown", [18] = "Crossbows", [19] = "Wands" }
local ARMOR_SKILL = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate Mail", [6] = "Shield" }
-- Worn slots by inventory type.
local SLOTS = { [1] = { 0 }, [2] = { 1 }, [3] = { 2 }, [5] = { 4 }, [20] = { 4 }, [6] = { 5 }, [7] = { 6 }, [8] = { 7 },
  [9] = { 8 }, [10] = { 9 }, [16] = { 14 }, [11] = { 10, 11 }, [12] = { 12, 13 }, [13] = { 15, 16 }, [17] = { 15 },
  [21] = { 15 }, [14] = { 16 }, [22] = { 16 }, [23] = { 16 }, [15] = { 17 }, [25] = { 17 }, [26] = { 17 } }

local function state()
  local m = memory.errands or {}
  memory.errands = m
  m.npcs, m.cool, m.bad, m.tried = m.npcs or {}, m.cool or {}, m.bad or {}, m.tried or {}
  -- Trainers struck off by one slow reply, before silences were counted: ask again.
  if not m.mute then
    m.mute = {}
    for entry, n in pairs(m.npcs) do if n.teaches then m.bad[entry] = nil end end
  end
  -- "Trained" by a teacher with nothing left for us, before that was told apart: ask again.
  if not m.outgrown then m.outgrown, m.trained, m.next_level, m.next_cost = true, nil, nil, nil end
  -- Once: everyone never met is struck from the list, which refills from the
  -- reference, enemies filtered out. A look before our own faction was known
  -- let the other side's trainers in for good (Thrall, 24 Dec: Gildan and
  -- Calsyn, Alliance, set out for Brill's Austil de Mon and Marion Call).
  if m.npcs_v ~= 1 then
    for entry, n in pairs(m.npcs) do
      if type(n) ~= "table" or not n.met then m.npcs[entry] = nil end
    end
    m.npcs_v, m.looked = 1, nil
  end
  return m
end

local function bit(value, mask) return math.floor((value or 0) / mask) % 2 == 1 end

-- An item's facts, asked of the client once: wb.item builds a table of a
-- dozen fields and three lists on every call, and the scans here asked it for
-- every piece held on every tick (Thrall's profile, 24 Dec: wb.item 155 calls
-- a tick, a third of what a quiet character costs). The facts of an entry do
-- not change once the server has described it in full (sell_price is there
-- then); before that it is asked again. Nobody writes to the table.
local facts_of, facts_known = {}, 0
local function item_facts(entry)
  local f = facts_of[entry]
  if f then return f end
  f = wb.item(entry)
  if f and f.sell_price and entry then
    if facts_known >= 2000 then facts_of, facts_known = {}, 0 end
    facts_of[entry], facts_known = f, facts_known + 1
  end
  return f
end

local function cooling(obs, key)
  local till = state().cool[key]
  return till ~= nil and obs.tick < till
end

-- An errand the server has not answered: wait rather than ask twice.
local function waiting(obs)
  local e = obs.errands[1]
  return e ~= nil and e.stage == "sent" and e.age < 6
end

-- ---------------------------------------------------------------- items

local skills, skill_count = {}, -1
local function skilled(name)
  if wb.spell_count() ~= skill_count then
    skill_count, skills = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do skills[s.name] = true end
  end
  return skills[name] or false
end

-- "food", "drink" or nil, from what using the item does.
local eats = {}
-- What one of a food or drink restores per tick (its aura's points), or nil.
local function restores(entry)
  local f = item_facts(entry)
  local s = f and f.use_spell and wb.spell(f.use_spell)
  if not s then return nil end
  -- A drink's mana aura (85) may carry 0 and its amount sit on another
  -- effect of the same spell (a periodic dummy): residents' drinks showed no
  -- points, so every drink tier fell to "the best" (Tirion, 23 Dec). The
  -- largest points of a spell that has the food or drink aura.
  local found, best = false, nil
  for i = 1, 3 do
    local a = s.auras and s.auras[i]
    if a == 84 or a == 85 then found = true end
    local p = s.points and s.points[i]
    if p and p > 0 and (not best or p > best) then best = p end
  end
  return found and best or nil
end

-- Food held between towns.
local FOOD_HELD = 6
-- Health and mana below which a rest eats or drinks. Eating only below 60%
-- and drinking below 50% made aw's rests longer (15% to 25% of the time,
-- 23 Dec): held until resting by the inn (#356) shows it safe.
local REST_EAT_BELOW, REST_DRINK_BELOW = 0.95, 0.9

local function provision(entry)
  local known = eats[entry]
  if known ~= nil then return known or nil end
  local facts = item_facts(entry)
  if not facts or not facts.sell_price then return nil end
  local kind = false
  if facts.class == 0 and facts.use_spell then
    local spell = wb.spell(facts.use_spell)
    for _, aura in ipairs(spell and spell.auras or {}) do
      if aura == 84 then kind = "food" elseif aura == 85 and not kind then kind = "drink" end
    end
  end
  eats[entry] = kind
  return kind or nil
end

-- Equip refusals that speak of the piece or our right to wear it (AzerothCore's
-- InventoryResult): level 1, skill 2, slot 3, proficiency 8, never usable 10 and
-- 11, cannot be equipped 20, rank 63, reputation 64, unique 67, arena rating 80,
-- scaling level 86, a talent 88. Others are passing (stunned 37, dead 38, ...).
local PIECE_REFUSAL = { [1] = true, [2] = true, [3] = true, [8] = true, [10] = true, [11] = true, [20] = true,
                  [63] = true, [64] = true, [67] = true, [80] = true, [86] = true, [88] = true }
local NEVER_USABLE = { [10] = true, [11] = true }

-- The worn piece of each slot, counted once for each list of items: improves asks
-- worn_in for every piece held on every tick, and each ask walked all of them
-- (210,017 samples on the wear loop and 52,301 here in the 28 Dec profiles --
-- the most of any lines in the brains). The engine leaves the list the same table
-- until something held changes (the C++ side compares what is held and reuses the
-- table), so the count stands from tick to tick, the way bag_room counts bag room.
local worn_of, worn_whole_of, worn_list
local function worn_scan(obs)
  if worn_list == obs.items then return end
  worn_of, worn_whole_of, worn_list = {}, {}, obs.items
  for _, item in ipairs(obs.items) do
    if item.worn then
      local slot = item.slot
      if worn_of[slot] == nil then worn_of[slot] = item end
      if not class.broken(item) and worn_whole_of[slot] == nil then worn_whole_of[slot] = item end
    end
  end
end
local function worn_in(obs, slot, even_broken)
  worn_scan(obs)
  return (even_broken and worn_of or worn_whole_of)[slot]
end

-- Can this character use it at all, now?
local function usable(obs, facts)
  if (facts.required_level or 0) > obs.level then return false end
  local need
  if facts.class == 2 then need = WEAPON_SKILL[facts.subclass] or "-"
  elseif facts.class == 4 then need = ARMOR_SKILL[facts.subclass] end
  return need == nil or skilled(need)
end

-- The slot a piece would improve and by how much, or nil.
-- Weapons of the kind "miscellaneous" (subclass 14): skinning knives, picks, hammers of the trades.
function M.tool(entry)
  local f = item_facts(entry)
  return f ~= nil and f.class == 2 and f.subclass == 14
end

-- as_new: measured against what is worn as if whole, not a broken piece as none.
local function improves(obs, entry, as_new)
  local facts = item_facts(entry)
  local slots = facts and SLOTS[facts.inventory_type or 0]
  if not slots or (facts.class ~= 2 and facts.class ~= 4) or not usable(obs, facts) then return nil end
  -- One rule for what is better, everywhere: class.gain (the stat score
  -- where known, else item level, quality and armour).
  local best, gain = nil, 0.5
  local main_gain
  local main = worn_in(obs, 15, as_new)
  local two_handed = main and main.inventory_type == 17
  -- A tool in the main hand is no weapon, and the shield beside it no reason against a two-hander: tanks of 21 to 24
  -- came out of the Wailing Caverns with a Skinning Knife (1.2 damage a second) and a shield, which outweighed any
  -- axe by its armour; they sold the axe and went on with the knife (26 Dec).
  local tool = main and facts.class == 2 and M.tool(main.entry)
  for _, slot in ipairs(slots) do
    local allowed = true
    if slot == 16 then
      allowed = not two_handed and (facts.class == 4 or skilled("Dual Wield"))
    end
    if allowed then
      local other = not (tool and slot == 15) and worn_in(obs, slot, as_new)
      local off = not tool and facts.inventory_type == 17 and worn_in(obs, 16, as_new)
      local g = class.gain(obs, entry, other and other.entry, off and off.entry) or -1
      if slot == 15 then main_gain = g end
      if g > gain then best, gain = slot, g end
    end
  end
  -- A weapon better than the main hand goes there, not to an empty off hand,
  -- which outbids it every time; the old one then takes the off hand. (Dunsyn
  -- passed vendor daggers by: each counted as an off hand, never a main hand.)
  if best == 16 and main_gain and main_gain > 0.5 then best, gain = 15, main_gain end
  return best, gain
end

function M.score(entry, obs)
  local facts = item_facts(entry)
  if not facts then return 0 end
  local slot, gain = improves(obs, entry)
  local price = facts.sell_price or 0
  return slot and price + 100000 + gain * 100 or price
end

-- The backpack reports bag 255 too: below slot 23 it is on the character.
local function carried(item) return not item.worn and not (item.bag == 255 and item.slot < 23) end

-- Both are asked for each stack and each thing for sale, and what we hold does not change within one look at the
-- world: counted once for each list of items. (28 Dec: a seventh of all our residents' thinking went into these two.)
local room_of, room_n, least_of, least_n
local function bag_room(obs)
  if room_of == obs.items then return room_n end
  local n = 4
  for _, item in ipairs(obs.items) do
    if item.bag == 255 and item.slot >= 19 and item.slot <= 22 then n = n - 1 end
  end
  room_of, room_n = obs.items, n
  return n
end

-- Room for a bag still to be bought: free bag slots less the bags already
-- carried, waiting to be hung up (Raktok, with four Small Silk Packs just
-- given, bought two Brown Leather Satchels it had nowhere to put).
-- With all four places taken: a bigger one than the smallest that is on. A loose bag was sold then
-- whatever its size, and none was bought: four of Rexxar's, 24 to 37, went about with pouches of six and
-- set out to sell 58 times in an hour (hw, 26 Dec).
local function least_bag(obs)              -- the size of the smallest worn, with four on; nil otherwise
  if bag_room(obs) > 0 then return nil end
  if least_of == obs.items then return least_n end
  local least
  for _, item in ipairs(obs.items) do
    local n = item.bag == 255 and item.slot >= 19 and item.slot <= 22 and bags.size(item.entry)
    if n and (not least or n < least) then least = n end
  end
  least_of, least_n = obs.items, least
  return least
end
local function bigger(obs, entry)
  local least, n = least_bag(obs), bags.size(entry)
  return least ~= nil and n ~= nil and n > least
end
local function bag_wanted(obs)
  local n = bag_room(obs)
  if n == 0 then
    if not least_bag(obs) then return false end
    for _, item in ipairs(obs.items) do if carried(item) and bigger(obs, item.entry) then return false end end      -- to be put on first
    return true
  end
  for _, item in ipairs(obs.items) do
    if carried(item) then
      local f = item_facts(item.entry)
      if f and f.class == 1 and f.subclass == 0 then n = n - 1 end
    end
  end
  return n > 0
end

-- What the worn bow or gun shoots: the subclass of its ammunition.
local function ammunition(obs)
  local w = worn_in(obs, 17, true)   -- a broken bow still shoots these once mended
  local f = obs.class == 3 and w and item_facts(w.entry)
  if not f then return nil end
  return f.subclass == 3 and 3 or (f.subclass == 2 or f.subclass == 18) and 2 or nil
end

-- Everything held: obs.items stops at 64 and hides the rest (wb.items, where
-- the binary has it), read once a tick.
local held_tick, held
local function all_items(obs)
  if not wb.items then return obs.items end
  -- One wb.items() a tick for every file: the list is left on the
  -- observation (obs.held) for the next to ask, and taken from there.
  if obs.held then return obs.held end
  if held_tick ~= obs.tick then held_tick, held = obs.tick, wb.items() or obs.items end
  if type(held) == "table" then obs.held = held end
  return held
end

-- What a piece for sale would do for us: the slot and gain by the rule that
-- dresses us (improves), and nothing where the bags already hold one for the
-- same place that is as good. (Four with a Deviate Scale Belt in the bag
-- ordered a plainer one, 24 Dec.)
local BODY = { [20] = 5 }              -- a robe goes where a chest piece does
-- held: the piece is one of ours, waiting in the bags to be put on; it does not stand in its own way.
function M.betters(obs, entry, held)
  local slot, gain = improves(obs, entry)
  if not slot then return nil end
  local facts = item_facts(entry)
  local kind = BODY[facts.inventory_type] or facts.inventory_type
  for _, item in ipairs(all_items(obs)) do
    local f = carried(item) and not (held and item.entry == entry) and not class.broken(item) and item_facts(item.entry)
    -- One in the bags as good stops the order; one made for others or broken does not.
    if f and f.class == facts.class and (BODY[f.inventory_type] or f.inventory_type) == kind and usable(obs, f) and
       (class.gain(obs, entry, item.entry) or 1) <= 0 then return nil end
  end
  return slot, gain
end

-- Drink below our level by more than this restores too little to count as
-- stock (Ice Cold Milk at 21): it is drunk, but not counted on.
local DRINK_BELOW = 15

-- What we hold of a kind, counted once for each list of items and level, the way
-- bag_room counts bag room: the questions come every tick (needs, the counter,
-- what to buy) and each one walked every piece held (73,989 samples on this line
-- in the 28 Dec profiles). The engine leaves the list the same table until
-- something held changes, and obs.level is ours to watch, so the count stands.
local stock_of, stock_level, stock_kind, stock_n
local function stock(obs, kind)
  if kind == "drink" and water.stock then return water.stock(obs) end
  if stock_of == obs.items and stock_level == obs.level and stock_kind == kind then return stock_n end
  local n = 0
  for _, item in ipairs(all_items(obs)) do
    if carried(item) and provision(item.entry) == kind and (item.required_level or 0) <= obs.level then
      local f = kind == "drink" and item_facts(item.entry)
      if not f or (f.item_level or obs.level) >= obs.level - DRINK_BELOW then n = n + item.count end
    end
  end
  stock_of, stock_level, stock_kind, stock_n = obs.items, obs.level, kind, n
  return n
end

-- A hunter's pet: its family and level, from the pet in sight, else as last
-- seen (k.errands.pet, kept across restarts: a mounted hunter has no pet in
-- sight). 105 of 200 pets out stood at the lowest happiness, a quarter of
-- their damage gone: nobody bought what they eat (Thrall, 24 Dec).
local PET_LOW, PET_HIGH = 10, 20
local diet_obs, diet_was
local function pet_diet_now(obs)
  if obs.class ~= 3 then return nil end
  local m = state()
  local guid = wb.pet and wb.pet()
  for _, u in ipairs(guid and obs.units or {}) do
    if u.guid == guid and u.entry then
      local k = wb.creature and wb.creature(u.entry)
      local family = k and k.family
      if type(family) == "number" and family > 0 then
        if not (type(m.pet) == "table" and m.pet.family == family and m.pet.level == u.level) then
          m.pet = { family = family, level = u.level }
          if wb.keep and wb.kept then
            local kept = wb.kept() or {}
            kept.errands = type(kept.errands) == "table" and kept.errands or {}
            kept.errands.pet = { family = family, level = u.level }
            wb.keep(kept)
          end
        end
        return m.pet
      end
    end
  end
  if type(m.pet) == "table" and type(m.pet.family) == "number" then return m.pet end
  local kept = wb.kept and wb.kept()
  local p = type(kept) == "table" and type(kept.errands) == "table" and kept.errands.pet
  if type(p) == "table" and type(p.family) == "number" then
    m.pet = { family = p.family, level = p.level }
    return m.pet
  end
  return nil
end
-- Once a tick: junk() asks for each stack (Muradin, #553 review).
local function pet_diet(obs)
  if diet_obs ~= obs then diet_obs, diet_was = obs, pet_diet_now(obs) end
  return diet_was
end
local function pet_eats(obs, entry)
  local p = pet_diet(obs)
  if not p then return false end
  local f = item_facts(entry)
  return petfood.eats(p.family, p.level, entry, f and f.item_level) == true
end
-- What a food gives this pet a tick of its meal (petfood.benefit), 0 for
-- what it does not eat.
local function pet_gain(obs, entry)
  if not pet_eats(obs, entry) then return 0 end
  local p, f = pet_diet(obs), item_facts(entry)
  return petfood.benefit(p.level, f and f.item_level)
end
-- Counted in whole meals: a food that gives half a meal counts half, a
-- quarter a quarter. Rexhil (11) held Tough Jerky (item level 5), fed it
-- twice and its pet stood at 138,000 of a million (24 Dec).
local stock_obs, stock_was
local function pet_stock(obs)
  if stock_obs == obs then return stock_was end
  local n = 0
  for _, item in ipairs(all_items(obs)) do
    if carried(item) then n = n + item.count * pet_gain(obs, item.entry) / 35000 end
  end
  n = math.floor(n)
  stock_obs, stock_was = obs, n
  return n
end
-- Only the pet short (our own food enough): a purchase must be what the pet
-- eats, else none (Thrall: a wolf's hunter with twenty bread at a bread
-- seller bought bread three times a visit, every visit). A vendor that
-- proved to have nothing for the pet rests the pet's need half an hour.
local PET_REST = 7200
-- Whether a vendor whose wares we know sells something the pet eats, and the
-- nearest such vendor we know on our map.
local function has_pet_food(obs, npc)
  for _, it in ipairs(npc.tiers and npc.tiers.food or {}) do
    if pet_eats(obs, it.entry) then return true end
  end
  return false
end
-- Once a tick: choose() asks serves() for every trader, and serves() asks
-- this, which walks every trader's food tiers (Muradin, #601 review:
-- traders squared). Forgotten when a trader or its stock changes.
local seller_obs, seller_was, seller_far
local function pet_seller(obs)
  if seller_obs == obs then return seller_was, seller_far end
  local best, least
  for entry, npc in pairs(state().npcs or {}) do
    if npc.map == obs.map and npc.sells and has_pet_food(obs, npc) and not (state().bad and state().bad[entry]) then
      local d = travel.distance(obs, npc)
      -- Not one in ground closed to us (M.closed, below): serves() refuses
      -- every baker while a seller is known within 200 yd, so a hunter whose
      -- butcher stood in a closed town got no food at all (Muradin, #623).
      local shut = M.closed and d > 60 and M.closed(obs, npc)
      if not shut and (not least or d < least) then best, least = npc, d end
    end
  end
  seller_obs, seller_was, seller_far = obs, best, least
  return best, least
end
local function seller_changed() seller_obs = nil end
M.pet_seller = pet_seller   -- for dev/brain-checks/pet_food_bought.lua
M.pet_diet, M.pet_stock = pet_diet, pet_stock   -- for dev/brain-checks/pet_food_bought.lua

local function shots(obs)
  local sub, n = ammunition(obs), 0
  if not sub then return nil end
  for _, item in ipairs(obs.items) do
    local f = carried(item) and item_facts(item.entry)
    if f and f.class == 6 and f.subclass == sub then n = n + item.count end
  end
  return n
end

-- A quest item no quest in our log asks for, that a trader buys: Small Furry
-- Paw and Blood Shard drop for anyone. Dunfay (priest 23) carried 40 paws and
-- 90 shards, 17 of 24 slots, and walked to a trader every minute or two to sell
-- one new grey; the caller's keep holds every quest item, so it is passed over.
local function spare_quest_item(obs, item, f)
  if f.class ~= 12 or (f.sell_price or 0) == 0 then return false end
  for _, q in ipairs(obs.quests or {}) do
    for _, o in ipairs(q.objectives or {}) do
      if o.kind == "item" and o.id == item.entry then return false end
    end
  end
  return true
end

-- The one-hander a tank carries for its shield (company.lua keeps the shield), and its damage: nil and 0 without
-- one, a tool counting for none; false when we are no such tank.
local spare_obs, spare_was, spare_dps
local function spare_arm(obs)
  if spare_obs == obs then return spare_was, spare_dps end
  local best, most, shield = nil, 0, false
  local wanted = obs.class == 1 and type(memory.company) == "table" and memory.company.shield
  for _, item in ipairs(wanted and all_items(obs) or {}) do
    local f = item_facts(item.entry)
    if item.entry == wanted then shield = true
    elseif f and f.class == 2 and (f.inventory_type == 13 or f.inventory_type == 21) and not M.tool(item.entry) and usable(obs, f) and
           (f.dps or 0) > most then best, most = item, f.dps end
  end
  if not shield then best, most = false, 0 end
  spare_obs, spare_was, spare_dps = obs, best, most
  return best, most
end

-- Something we wear is broken and the purse does not mend all that is worn down: then what lies unused in the bags is
-- money. On 27 Dec 9 of 212 wore a broken piece, 8 of them could not pay, and all 8 carried gear no rule let them sell;
-- for 6 it was enough. Rakfay went three hours with 3 silver, six pieces broken and 73 silver's worth in the bags.
local needy_obs, needy_was
local function needy(obs)
  if needy_obs == obs then return needy_was end
  local gone = false
  for _, item in ipairs(obs.items or {}) do if item.worn and class.broken(item) then gone = true break end end
  needy_obs, needy_was = obs, gone and (obs.money or 0) < M.repair_estimate(obs)
  return needy_was
end

local function junk(obs, item, keep)
  if not carried(item) or (item.sell_price or 0) == 0 or protect.prize and protect.prize(item) then return false end
  local spare = spare_arm(obs)
  if spare and spare.entry == item.entry then return false end
  if memory.trades and memory.trades.keep and memory.trades.keep[item.entry] then return false end
  -- An artisan's herbs and vials (artisan.keeps), unless the bags are all but full.
  local ours = memory.artisan and memory.artisan.on and memory.artisan.keep
  if ours and ours[item.entry] and (obs.free_slots or 0) > 2 then return false end
  local f = item_facts(item.entry)
  if protect.fishing(item, f) then return false end
  if not f or not f.sell_price or f.class == 13 then return false end
  if item.quality >= 3 and not (item.quality == 3 and (f.class == 2 or f.class == 4) and (f.required_level or 0) <= obs.level and needy(obs)) then return false end
  if f.class == 12 then return spare_quest_item(obs, item, f) end
  if keep and keep[item.entry] then return false end
  -- Shirts and tabards are for looks and may be a present: never money for us.
  if f.inventory_type == 4 or f.inventory_type == 19 then return false end
  if item.quality == 0 then return true end
  if f.class == 0 then
    local kind = provision(item.entry)
    if not kind then return false end
    -- What is left must still be enough: for drink, the mark it is bought to
    -- (40 before a battleground). Above 20 alone, Gorfay bought 20 waters and
    -- sold them back three times in four seconds (Malfurion, 24 Dec).
    local enough = kind == "drink" and math.max(20, (select(2, drink_marks(obs)))) or 20
    -- What the pet eats is not sold below its twenty.
    if kind == "food" and pet_eats(obs, item.entry) and pet_stock(obs) - item.count < PET_HIGH then return false end
    return (kind == "drink" and not USES_MANA[obs.class]) or stock(obs, kind) - item.count >= enough
  elseif f.class == 1 then return bag_room(obs) == 0 and not bigger(obs, item.entry)
  elseif f.class == 6 then return f.subclass ~= ammunition(obs)
  elseif f.class == 2 or f.class == 4 then
    -- Kept while we will grow into it within a couple of levels.
    if (f.required_level or 0) > obs.level and (f.required_level or 0) <= obs.level + 2 then return false end
    -- A broken one is no better than the broken one worn in its place only because that counts as none.
    return improves(obs, item.entry, class.broken(item)) == nil
  end
  return true
end

-- The first thing to sell, and how many there are. Spare quest items go only
-- when the bags are nearly full (two slots or fewer), and then only until six
-- are free, the cheapest stack first: Okra and Rethban Ore drop before their
-- quests are taken (Elndan sold nine ore and Okra for Westfall Stew, 23 Dec),
-- and a character merely short of room keeps the dearest of them.
M.junk = junk                    -- for market.lua's lots (resident.lua), and dev/brain-checks/drink_not_sold.lua
M.provision = provision          -- food or drink

-- A scroll, which none of our brains reads (dungeon/surplus.lua): sold only when the bags are nearly full, as
-- spare quest items are. On 27 Dec 87 newcomers had no free place; 81 of them held scrolls, in the middle five stacks.
local function spare_scroll(item, f, keep)
  local ours = memory.artisan and memory.artisan.on and memory.artisan.keep
  return f ~= nil and f.class == 0 and f.subclass == 4 and carried(item) and (item.sell_price or 0) > 0 and (item.quality or 1) < 3 and
         not (keep and keep[item.entry]) and not (ours and ours[item.entry]) and not (memory.trades and memory.trades.keep and memory.trades.keep[item.entry])
end

-- Room is being made just now, for a dungeon (M.sell).
local function making_room(obs, m)
  return type(m.room) == "number" and obs.tick >= m.room and obs.tick - m.room < 8
end

local function junk_item(obs, keep)
  local m = state()
  local free = obs.free_slots or 0
  local making = making_room(obs, m)
  local want = making and type(m.places) == "number" and math.max(m.places, 6) or 6     -- (M.sell)
  if free <= 2 or free < want and making then m.clearing = true elseif free >= want then m.clearing = nil end
  local first, n, spare, worth, blue = nil, 0, nil, math.huge, nil      -- blue pieces last: gone for good (needy)
  local clearing = m.clearing or needy(obs)
  for _, item in ipairs(obs.items) do
    local f = item_facts(item.entry)
    local scroll = clearing and spare_scroll(item, f, keep)
    if scroll or junk(obs, item, keep) then
      if scroll or f and f.class == 12 then
        if clearing then
          n = n + 1
          local w = (item.sell_price or 0) * (item.count or 1)
          if w < worth then spare, worth = item, w end
        end
      elseif item.quality >= 3 then blue, n = blue or item, n + 1
      else first, n = first or item, n + 1 end
    end
  end
  return first or spare or blue, n
end

-- Puts on what is better and hangs up spare bags, one piece a call.
local function wear(obs)
  local m = state()
  -- Refused with 39, "can't do that right now" (mid-cast): again in five
  -- seconds, not after the usual five minutes.
  for _, e in ipairs(obs.errands or {}) do
    if e.kind == "equip" and e.stage == "failed" and e.id > (m.retried or 0) then
      m.retried = e.id
      if e.code == 39 then
        if m.tried[e.guid] then m.tried[e.guid] = obs.tick - 1180 end
      elseif PIECE_REFUSAL[e.code] then
        -- The piece itself, or our right to it: not again for an hour.
        -- (24 Dec, 14:00-15:00: a Sergeant's Cloak, code 10, was put on every
        -- five minutes by 11 characters, 64 times.) "Can never use that":
        -- never better for us anywhere (class.gain), so it is sold, not bought.
        m.refused = m.refused or {}
        m.refused[e.guid] = obs.tick
        local entry
        for _, item in ipairs(obs.items) do if item.guid == e.guid then entry = item.entry end end
        if NEVER_USABLE[e.code] and entry then memory.never_wear = memory.never_wear or {} memory.never_wear[entry] = true end
        wb.log("wearing refused by the server (" .. e.code .. "): not again for an hour")
      else
        -- A passing state (stunned, dead, in combat, bags full): the usual
        -- five minutes. Each new code said once, to learn of it.
        m.codes = m.codes or {}
        if not m.codes[e.code] then
          m.codes[e.code] = true
          wb.log("wearing refused by the server (" .. tostring(e.code) .. "): again in five minutes")
        end
      end
    end
  end
  -- A bigger bag in the place of the smallest: what is in that one the server moves over. Refused: not for an hour.
  local on, off = nil, nil
  if least_bag(obs) then on, off = bags.swap(all_items(obs)) end
  if on then
    if type(memory.rebagged) ~= "table" then memory.rebagged = {} end      -- (camp.lua's own mark for the same)
    local at = memory.rebagged[on.guid]
    if not (type(at) == "number" and obs.tick >= at and obs.tick - at < 14400) then
      memory.rebagged[on.guid] = obs.tick
      wb.log(string.format("a bigger bag: %s in the place of %s", on.name or on.entry, off.name or off.entry))
      wb.equip(on.guid, off.slot)
      return true
    end
  end
  for _, item in ipairs(obs.items) do
    local at, no = m.tried[item.guid], m.refused and m.refused[item.guid]
    if no and (obs.tick < no or obs.tick - no >= 14400) then m.refused[item.guid], no = nil, nil end
    if carried(item) and not (protect.prize and protect.prize(item)) and not class.broken(item) and not no and not (at and obs.tick >= at and obs.tick - at < 1200) then
      local f = item_facts(item.entry)
      local slot
      if f and f.class == 1 and f.subclass == 0 and bag_room(obs) > 0 then slot = -1
      else slot = improves(obs, item.entry) end
      if slot then
        m.tried[item.guid] = obs.tick
        wb.log("wearing " .. (item.name or item.entry))
        if slot < 0 then wb.equip(item.guid) else wb.equip(item.guid, slot) end
        return true
      end
    end
  end
  return false
end

-- ---------------------------------------------------------------- who is where

-- Of what a vendor has, the best this character can use of each kind.
local function take_stock(obs, npc, list)
  seller_changed()
  local sub, s, unknown, arms, cheap, tiers, sacks = ammunition(obs), {}, false, {}, {}, {}, {}
  for _, item in ipairs(list.items) do
    local f = item_facts(item.entry)
    if not f or not f.sell_price then unknown = true end
    if f and (f.required_level or 0) <= obs.level then
      local kind = provision(item.entry)
      if f.class == 2 and usable(obs, f) then arms[#arms + 1] = { entry = item.entry, price = item.price or f.buy_price or 0 } end
      if f.class == 6 and f.subclass == sub then kind = "ammo" end
      if f.class == 1 and f.subclass == 0 then kind = "bag" end
      -- The best we can use; of bags, the cheapest.
      if kind then
        local have = s[kind]
        local better = not have or (kind == "bag" and (item.price or f.buy_price or 0) < have.price)
                       or (kind ~= "bag" and (f.item_level or 0) > have.level)
        local this = { entry = item.entry, price = item.price or f.buy_price or 0, level = f.item_level or 0, name = f.name, stack = item.stack or 1 }
        if better then s[kind] = this end
        if kind == "bag" and bags.size(item.entry) then sacks[#sacks + 1] = this end
        if not cheap[kind] or this.price < cheap[kind].price then cheap[kind] = this end
        if kind == "food" or kind == "drink" then
          tiers[kind] = tiers[kind] or {}
          table.insert(tiers[kind], this)
        end
      end
    end
  end
  for _, list in pairs(tiers) do table.sort(list, function(a, b) return a.level > b.level end) end
  npc.stock, npc.arms, npc.cheap, npc.tiers, npc.bags = s, arms, cheap, tiers, #sacks > 0 and sacks or nil
  return not unknown
end

-- Everyone within reach who offers a service, met or not, from the harness's
-- reference table: asked again each minute as we move. It is a hint, not a
-- promise: whoever is not there when we come is struck off.
-- Holiday vendors the reference lists all year: never there when we came.
-- Beyond this, a planned way that ends short only ran out of search.
local FAR_PLAN = 400

-- In rags: three pieces of armour gone, or the weapon, and not mended since; and the purse pays for all of it.
-- Looked at on the gear itself: m.ragged is only as new as the errands' last turn.
local rags_obs, rags_was
local function in_rags(obs, m)
  if rags_obs == obs then return rags_was end
  local gone, arm = 0, false
  for _, item in ipairs(obs.items or {}) do
    if item.worn and (item.max_durability or 0) > 0 and item.durability <= 0 then
      if item.slot < 15 then gone = gone + 1 elseif item.slot == (obs.class == 3 and 17 or 15) then arm = true end
    end
  end
  local ragged = gone >= 3 or gone > 0 and m.ragged or arm
  rags_obs, rags_was = obs, ragged and not m.unpaid and (obs.money or 0) > 0 and obs.money >= M.repair_estimate(obs) or false
  return rags_was
end

local ABSENT = { [14846] = true, [14847] = true, [32836] = true }

local function look_up(obs, m)
  if not wb.services or (m.looked and obs.tick >= m.looked and obs.tick - m.looked < 240) then return end
  m.looked = obs.tick
  local function add(rows, teaches)
    for _, r in ipairs(rows or {}) do
      -- Faction 35 is mostly event stalls that are not out there.
      if r.faction ~= 35 and not ABSENT[r.entry] and not m.npcs[r.entry] and not m.bad[r.entry] then
        seller_changed()
        m.npcs[r.entry] = { entry = r.entry, map = obs.map, x = r.x, y = r.y, z = r.z, teaches = teaches,
                            sells = bit(r.npc_flags, VENDOR), mends = bit(r.npc_flags, REPAIRS),
                            grocer = bit(r.npc_flags, 0x100) or bit(r.npc_flags, 0x200) }
      end
    end
  end
  -- What the vendors carry, from the same reference; the open window corrects it.
  for entry, n in pairs(m.npcs) do
    if n.sells and n.map == obs.map and n.shelf ~= obs.level and wb.vendor_stock and travel.distance(obs, n) < 900 then
      local goods = {}
      for _, id in ipairs(wb.vendor_stock(entry) or {}) do goods[#goods + 1] = { entry = id } end
      -- Item facts arrive a moment after they are first asked for: look again next minute.
      if #goods == 0 or take_stock(obs, n, { items = goods }) then n.shelf = obs.level end
      if #goods == 0 then n.stock = nil end
    end
  end
  add(wb.services(CLASS_TRAINER, obs.class, 4), true)
  add(wb.services(VENDOR + REPAIRS, 0, 8), false)
  if in_rags(obs, m) then add(wb.services(REPAIRS, 0, 8), false) end     -- the eight nearest traders may all be bakers
  -- A hunter short of pet food with no seller of it among those: the eight
  -- nearest traders of a town can all be smiths and bakers, the butcher the
  -- ninth. Five hunters bought fruit, a mushroom and fish for themselves
  -- where nothing was sold for their meat-eating pets, and fed nothing in
  -- two hours (Thrall, 24 Dec). Of the 24 nearest vendors within 900 yd,
  -- those whose stock (reference data) holds something the pet eats.
  if wb.vendor_stock and pet_diet(obs) and pet_stock(obs) < PET_LOW and not pet_seller(obs) then
    local found = {}
    for _, r in ipairs(wb.services(VENDOR, 0, 24) or {}) do
      if (r.distance or 0) < 900 and not m.npcs[r.entry] then
        for _, id in ipairs(wb.vendor_stock(r.entry) or {}) do
          if pet_eats(obs, id) then found[#found + 1] = r break end
        end
      end
    end
    add(found, false)
  end
end

M.look_up, M.serves_for = look_up, function(obs, npc, need) return M._serves(obs, npc, need) end   -- for dev/brain-checks/pet_food_bought.lua

-- The family purse's own memory (see M.heard and post below).
local MAILBOX = 19                     -- a game object's type
local function post_state(m)
  if not m.post then
    -- Mailboxes seen before a restart (wb.kept, where the binary has it):
    -- places only, no ticks, which start over.
    local boxes = {}
    local k = wb.kept and wb.kept() or {}
    local kept = type(k.errands) == "table" and type(k.errands.mailboxes) == "table" and k.errands.mailboxes or {}
    for key, b in pairs(kept) do
      if type(b) == "table" and b.map and b.x and b.y and b.z then
        boxes[key] = { key = key, map = b.map, x = b.x, y = b.y, z = b.z }
      end
    end
    m.post = { boxes = boxes, owed = {} }
  end
  return m.post
end

-- Writes the known mailboxes under k.errands, leaving the other files' keys
-- (k.quest and so on) as they are: there is one kept table per character.
local function keep_boxes(p)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  k.errands = type(k.errands) == "table" and k.errands or {}
  k.errands.mailboxes = {}
  for key, b in pairs(p.boxes) do k.errands.mailboxes[key] = { map = b.map, x = b.x, y = b.y, z = b.z } end
  wb.keep(k)
end

-- Ticks unseen (five minutes) after which an open training trip is dropped; see M.see.
-- One minute dropped trips on a rally call or a flee (Thrall, 24 Dec).
local TRIP_AWAY = 1200

-- Training's own memory over a restart under k.errands.training, beside the
-- mailboxes; the other files' keys are left as they are. After the 11:10
-- restart on 24 Dec, trips went from 8 to 47 in the hour: the hour's marks
-- and the savings had gone with memory (Tirion). Kept as obs.time, which
-- carries on over a restart, where obs.tick starts over: 4 ticks a second.
local TRIP_AGAIN = 14400                -- an hour, in ticks: no trip again after one that failed
local KEEP_COOL = 2400                  -- only "not this one" marks with ten minutes or more to run
local function keep_training(obs, m)
  if not (wb.keep and wb.kept) or type(obs.time) ~= "number" or type(obs.tick) ~= "number" then return end
  local function at(tick) return type(tick) == "number" and obs.time + (tick - obs.tick) / 4 or nil end
  local quick, cool, ahead = {}, {}, {}
  for _, t in ipairs(type(m.trip_quick) == "table" and m.trip_quick or {}) do quick[#quick + 1] = at(t) end
  for entry, till in pairs(m.cool) do
    if type(entry) == "number" and type(till) == "number" and till - obs.tick >= KEEP_COOL then
      cool[#cool + 1] = { entry = entry, till = at(till) }
    end
  end
  for _, a in ipairs(type(m.ahead) == "table" and m.ahead or {}) do
    -- (A list from before the six-level bound is cut to it here.)
    if type(a) == "table" and (type(a.level) ~= "number" or type(obs.level) ~= "number" or a.level <= obs.level + 6) then
      ahead[#ahead + 1] = { spell = a.spell, level = a.level, cost = a.cost }
    end
  end
  local k = wb.kept() or {}
  k.errands = type(k.errands) == "table" and k.errands or {}
  k.errands.training = { trip_failed = at(m.trip_failed), trip_quick = quick, trip_level = m.trip_level, trip_for = m.trip_for, cool = cool,
                         trained = m.trained, owed = m.owed, next_level = m.next_level, next_cost = m.next_cost,
                         ahead = m.ahead and ahead or nil, far = m.far }
  if type(m.bills) == "table" and type(m.pressed) == "table" then k.errands.habits = { bills = m.bills, pressed = m.pressed } end
  wb.keep(k)
end
M.keep_training = keep_training         -- for dev/brain-checks/errands_kept.lua

-- Once a process, into fresh memory: what keep_training wrote, each value
-- checked, as ticks of this process again. Then written back at once, so a
-- character with nothing new since (no trip ended, no visit) is kept too:
-- at 12:50 on 24 Dec only 15 kept files had it (Tirion).
local function num(v) return type(v) == "number" and v == v and v or nil end
local read_training
local function restore_training(obs, m)
  if type(obs.time) ~= "number" or type(obs.tick) ~= "number" then return end
  if not m.kept_read then m.kept_read = true read_training(obs, m) end
  -- Its own mark: memory read before this change loaded has kept_read set.
  if not m.kept_written then m.kept_written = true keep_training(obs, m) end
end
read_training = function(obs, m)
  local k = wb.kept and wb.kept()
  local t = type(k) == "table" and type(k.errands) == "table" and k.errands.training
  if type(t) ~= "table" then return end
  local function tick(time) return num(time) and math.floor(obs.tick + (time - obs.time) * 4) or nil end
  -- What has been cannot lie ahead: such a mark is from before our clock was set back (Quasar, 38 hours, 30 Dec) and says
  -- nothing any more. Kept, it would count as fresh when that hour comes round again.
  local function past(time) return num(time) and time <= obs.time and tick(time) or nil end
  m.trip_reset = 1                      -- The once-only clearing in trip_due is not for kept marks.
  m.trip_failed, m.trip_level = past(t.trip_failed), num(t.trip_level)
  m.trip_for = type(t.trip_for) == "table" and t.trip_for or nil
  m.trip_quick = {}
  for _, time in ipairs(type(t.trip_quick) == "table" and t.trip_quick or {}) do m.trip_quick[#m.trip_quick + 1] = past(time) end
  for _, c in ipairs(type(t.cool) == "table" and t.cool or {}) do
    local till = type(c) == "table" and num(c.entry) and tick(c.till)
    if till and till > obs.tick and till - obs.tick <= TRIP_AGAIN then      -- an hour is the longest ever given (finish): more is another clock's
      m.cool[c.entry] = math.max(m.cool[c.entry] or 0, till)
    end
  end
  m.trained, m.owed, m.next_level, m.next_cost = num(t.trained), num(t.owed), num(t.next_level), num(t.next_cost)
  m.far = m.far or away.kept(t.far)
  for _, k in ipairs({ "since", "leg" }) do                      -- under way over the sea: its forty minutes run from now
    if m.far and num(m.far[k]) and m.far[k] > obs.time then m.far[k] = obs.time end
  end
  if type(t.ahead) == "table" then
    m.ahead = {}
    for _, a in ipairs(t.ahead) do
      if type(a) == "table" and num(a.spell) and num(a.level) and num(a.cost) then
        m.ahead[#m.ahead + 1] = { spell = a.spell, level = a.level, cost = a.cost }
      end
    end
  end
end

local away_with                          -- what lessons_away.lua borrows (below)
local count_presses                      -- (below)
function M.see(obs)
  local m = state()
  restore_training(obs, m)
  away.see(obs, m, away_with)
  count_presses(obs)
  -- A training trip whose walk stopped for over a minute: away in a battleground
  -- (the resident does not walk errands there) or on other work. It ends as
  -- dropped, not failed, and the level goes back so it may set out again.
  -- Before this, eight residents kept a trip open through 5-20 deaths in
  -- Warsong Gulch and Arathi Basin and came back to "timed out (40 minutes)"
  -- (Thrall, 24 Dec: counted as deaths on a training trip).
  local job = m.job
  if type(job) == "table" and type(job.trip) == "table" and type(m.tick) == "number" and
     obs.tick >= m.tick and obs.tick - m.tick > TRIP_AWAY then
    wb.log(string.format("training trip ended: dropped (away %.0f min); it may set out again", (obs.tick - m.tick) / 240))
    m.trip_level, m.trip_for = job.trip.level, job.trip.role
    m.job = nil
    keep_training(obs, m)
  end
  m.tick = obs.tick
  if m.job and type(m.job.trip) == "table" and wb.flying and wb.flying() == true then m.job.trip.flew = true end      -- (judged where it lands: M.step; by ship: lessons_away.lua)
  -- When an enemy player was last about: one in sight, or a rally run call
  -- going on near us. errands.rest walks to the inn only then.
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead then m.players_seen = obs.tick break end
  end
  if memory.rally and memory.rally.run then m.players_seen = obs.tick end
  -- Killed on the way to a trader, well short of him: not chosen from afar
  -- again at this level (Dunbel, 16, died twice walking 900 yd to one).
  if (obs.dead or obs.ghost) and m.job and not m.job.fell then
    m.job.fell = true
    -- Where an errand walk ended in death: no errand's way passes within 150 yd
    -- of it for half an hour, whichever the trader (Dunbel, 18, died four times in the
    -- Sludge Fen in twenty minutes, each walk to a different trader, the deaths
    -- 60-130 yd apart: none was a place of two deaths to quest.lua).
    m.way_deaths = type(m.way_deaths) == "table" and m.way_deaths or {}
    table.insert(m.way_deaths, { map = obs.map, x = obs.x, y = obs.y, tick = obs.tick })
    if #m.way_deaths > 8 then table.remove(m.way_deaths, 1) end
    local npc = m.npcs[m.job.entry]
    if npc and npc.map == obs.map and travel.distance(obs, npc) > 60 then
      npc.killed_on_way = obs.level
      wb.log(string.format("died on the way to %s, %.0f yd short: not from afar again at this level", m.job.name or m.job.entry, travel.distance(obs, npc)))
      m.cool[m.job.entry] = obs.tick + 2400                  -- As finish() does, which is further down.
      -- A training trip ended by an enemy player says little about the road: the level goes back, and the next
      -- nearest trainer may be tried (trip_trainer passes this one). Desfay (25), killed 582 yd short of Ratchet
      -- by one of 24, would have waited for level 27 (Tirion, 26 Dec). life.lua's record of the fight, of the tick before.
      local trip, fight = m.job.trip, type(memory.life) == "table" and memory.life.fight
      if type(trip) == "table" and type(fight) == "table" and fight.players then
        m.trip_level, m.trip_for = trip.level, trip.role
        wb.log("training trip ended: killed by a player on the way; another trainer may be tried")
        keep_training(obs, m)
      end
      m.job = nil
    end
  end
  -- A far way to a first lesson (trades.lua) ends so too: trades.step is not asked while we are dead.
  local far = type(memory.trades) == "table" and memory.trades.job
  if (obs.dead or obs.ghost) and type(far) == "table" and far.far and far.at.map == obs.map and travel.distance(obs, far.at) > 60 then
    m.way_deaths = type(m.way_deaths) == "table" and m.way_deaths or {}
    table.insert(m.way_deaths, { map = obs.map, x = obs.x, y = obs.y, tick = obs.tick })
    if #m.way_deaths > 8 then table.remove(m.way_deaths, 1) end
    trades.fell(obs)
  end
  look_up(obs, m)
  if obs.tick % 8 == 0 then
    local p = post_state(m)
    for _, o in ipairs(obs.objects) do
      if o.type == MAILBOX then
        local key = obs.map .. ":" .. math.floor(o.x / 20) .. ":" .. math.floor(o.y / 20)
        if not p.boxes[key] then
          p.boxes[key] = { key = key, map = obs.map, x = o.x, y = o.y, z = o.z }
          keep_boxes(p)
        end
      end
    end
  end
  -- Every tick, over every unit in view: kept cheap. No trader flag is under
  -- 16, so most units are passed on one test; the enemies a trader may stand
  -- among are gathered once, and only when a trader is looked at (before, each
  -- trader walked every unit: 57 traders among 284 units were 110,000
  -- instructions a tick; Thrall, 24 Dec, the newcomers' processes over a core).
  local foes
  for _, u in ipairs(obs.units) do
    if (u.npc_flags or 0) >= 16 and u.entry ~= 0 and not u.hostile and not u.dead and not u.is_player then
      local teaches, mends, sells = bit(u.npc_flags, CLASS_TRAINER) and bit(u.npc_flags, TRAINER), bit(u.npc_flags, REPAIRS), bit(u.npc_flags, VENDOR)
      if teaches or mends or sells then
        local n = m.npcs[u.entry]
        if not n or not n.met then
          n = n or { entry = u.entry }
          m.npcs[u.entry], n.met = n, true
          wb.log(string.format("seen %d %d %d %.1f %.1f %.1f %s", u.entry, u.npc_flags, obs.map, u.x, u.y, u.z, u.name or "?"))
        end
        n.map, n.x, n.y, n.z = obs.map, u.x, u.y, u.z
        n.teaches, n.mends, n.sells = teaches, mends, sells
        -- A trader in an enemy camp (Defias Profiteer among twenty Defias in
        -- Westfall: Elnbel died twice going to him) is no trader of ours.
        if not n.camp then
          if not foes then
            foes = {}
            for _, o in ipairs(obs.units) do
              if o.hostile and not o.dead and not o.is_player and o.x then foes[#foes + 1] = o end
            end
          end
          local around = 0
          for _, o in ipairs(foes) do
            if (o.x - u.x) ^ 2 + (o.y - u.y) ^ 2 < 900 then around = around + 1 end
          end
          if around >= 3 then
            n.camp = true
            wb.log(string.format("%s stands among %d enemies: not for errands", u.name or u.entry, around))
          end
        end
        n.grocer = bit(u.npc_flags, 0x100) or bit(u.npc_flags, 0x200)
      end
    end
  end
end

-- ---------------------------------------------------------------- what is needed

-- When to see the trainer: when the level of the next lesson on the last
-- list is reached and it can be paid, or a lesson then too dear now can be.
-- Before the first visit, as soon as there is money for a cheap one.
-- Money kept back from lessons: one full repair of what we wear now, from broken to whole, at the price our own repairs
-- were (Thrall, 27 Dec: broken gear costs more fights than a lesson brings). By the bills, as before, 195
-- of 212 kept less than that: at 40 to 49 4,455 c in the middle, a full repair being 7,428.
-- Until the price is known, or an item's level: the largest of our own last eight bills, and never under level^2.
-- (Zulgor, 41, came home from its lessons with 5,176 c, 1,681 of them kept back; its bills that night were 2,093 to 4,444.
-- Of the residents' 1,615 bills to 27 Dec level^2 covers 60 in 100. The largest of the last one, four and eight covers the
-- next in 51, 76 and 84. A small bill says little of the next: Targor, 42, paid 14 c and went to its lessons, came home with
-- 331, and paid 647 next. With level^2 as the least, 77 of 100 bills are covered while fewer than eight are known, not 72,
-- and 85 later, not 84: 2,044 bills of 179 residents, 27 Dec.)
local BILLS = 8
local function habits()                    -- what we paid and what we press: m.bills, m.pressed, kept (k.errands.habits)
  local m = state()
  if type(m.bills) ~= "table" or type(m.pressed) ~= "table" then
    local k = wb.kept and wb.kept()
    local h = type(k) == "table" and type(k.errands) == "table" and type(k.errands.habits) == "table" and k.errands.habits or {}
    m.bills, m.pressed = {}, {}
    for _, paid in ipairs(type(h.bills) == "table" and h.bills or {}) do
      if type(paid) == "number" and #m.bills < BILLS then m.bills[#m.bills + 1] = paid end
    end
    for name, n in pairs(type(h.pressed) == "table" and h.pressed or {}) do
      if type(name) == "string" and type(n) == "number" and n > 0 then m.pressed[name] = n end
    end
  end
  return m
end
local function by_bills(obs)
  local most = obs.level * obs.level
  for _, paid in ipairs(habits().bills) do if type(paid) == "number" and paid > most then most = paid end end
  return most
end
local function floor_money(obs)
  local full = M.full_repair(obs)
  return full or by_bills(obs)
end
-- Each press of a spell on our class's list, by name: what we fight with. Once a press, by its id; ids begin anew with a client.
function count_presses(obs)
  local list = obs.presses
  local last = list and list[1] and list[1].id
  if type(last) ~= "number" then return end
  local m = habits()
  local seen = type(m.press_seen) == "number" and m.press_seen <= last and m.press_seen or 0
  if seen == last then return end
  m.press_seen = last
  for _, p in ipairs(list) do
    if type(p.id) ~= "number" or p.id <= seen then break end
    local name = p.spell and (wb.spell(p.spell) or {}).name
    if name and order.rank(obs.class, name) then m.pressed[name] = (m.pressed[name] or 0) + 1 end
  end
end

local function lessons_due(obs, m)
  -- Every class has lessons every other level: a gap this wide came from the wrong teacher.
  if m.next_level and m.next_level > obs.level + 6 then m.trained, m.owed, m.next_level, m.next_cost, m.ahead = nil, nil, nil, nil, nil end
  if not m.trained then return obs.money >= (obs.level < 4 and 10 or 95) end
  -- A role lesson we lack, once the purse covers it.
  local role, need = lacking(obs, m)
  if role and obs.money >= need then return true end
  -- A lesson that hurts, heals, guards or gets us away, seen at the last visit:
  -- due as soon as our level and purse reach it, not only every other level.
  if not m.ahead then return obs.money >= floor_money(obs) + 100 end   -- trained before the list was kept: look once
  for _, a in ipairs(m.ahead) do
    if a.level <= obs.level and a.cost <= obs.money - floor_money(obs) then return true end
  end
  if m.owed and obs.money >= m.owed + floor_money(obs) then return true end
  if m.next_level then return obs.level >= m.next_level and obs.money >= (m.next_cost or 0) end
  return obs.level >= m.trained + 2 and obs.money >= obs.level * obs.level * 5
end

M.lessons_due = lessons_due          -- for dev/brain-checks/training.lua

-- Money put by for lessons that are due or nearly so; food comes after.
-- `now`: without the next level's lessons.
local function purse(obs, m, now)
  local put_by = m.owed or (not m.trained and obs.level >= 4 and 95) or 0
  if not now and m.next_level and m.next_level <= obs.level + 1 then put_by = put_by + (m.next_cost or 0) end
  if m.unpaid then put_by = put_by + m.unpaid end      -- broken gear before bread
  -- The lesson we cross the sea for (lessons_away.lua), till it is learnt: one trainer on a way took all but 33 silver of 35
  -- gold (Tirion, 27 Dec).
  put_by = put_by + away.price(m)
  if M.put_by then                                      -- riding and a mount (life.lua sets it: mount.lua)
    local rides = M.put_by(obs)
    -- A warlock's or paladin's mount is a class lesson: once a trainer has named
    -- it, it is in m.owed already, and counts once (Muradin).
    -- (What is owed may be another lesson, plate for one: that is no part of the ride's money.)
    local ride = obs.class == 2 and "Summon Warhorse" or obs.class == 9 and "Summon Felsteed"
    local named = ride and type(m.prices) == "table" and m.prices[ride]
    if m.owed and ride and (not named or named == m.owed) and lacking(obs, m) then rides = math.max(rides - m.owed, 0) end
    put_by = put_by + rides
  end
  return math.max(obs.money - put_by, 0)
end
M.purse = purse                      -- for dev/brain-checks/riding.lua

-- For those who live by their weapon: the best one a vendor has that hits a
-- quarter harder than ours and leaves money over, or nil.
local FIGHTER = { [1] = true, [2] = true, [3] = true, [4] = true }
-- What the weapon we live by may cost: all but what is kept back for riding, a repair and the one lesson we save for, and
-- what a lesson itself leaves in the purse (floor_money). Not the next level's lessons: with those, and 60% of the rest,
-- Dunsyn (rogue 24) had 24 of its 121 silver to spend and passed a Kris of 10.9 damage a second for 68 at every
-- repair, a dagger of 7.1 in hand (Rexxar, 26 Dec).
local function arm_purse(obs, m)
  return math.max(purse(obs, m) * 0.6, purse(obs, m, true) - math.max(M.repair_estimate(obs) + by_bills(obs), floor_money(obs)))
end

local function better_arm(obs, m, npc)
  if not (FIGHTER[obs.class] or CASTER[obs.class]) or not npc.arms then return nil end
  local best, most
  local spare, spare_dps = spare_arm(obs)
  local spares, spares_dps
  -- A hunter lives by the bow, a priest, mage or warlock out of mana by the
  -- wand, the others by what is in the main hand.
  local lives_by = (obs.class == 3 or CASTER[obs.class]) and 17 or 15
  for _, arm in ipairs(npc.arms) do
    local f = item_facts(arm.entry)
    local slot = f and arm.price > 0 and arm.price <= obs.money * 0.9 and improves(obs, arm.entry)
    -- A tank's one-hander to go with its shield, worse though it is than the two-hander in hand: bought when it does
    -- twice the damage of the one it has, as for the weapon we live by (below). Ten tanks held a knife (Bolvar, 26 Dec).
    if spare ~= false and f and arm.price > 0 and arm.price <= obs.money * 0.9 and slot ~= lives_by and
       (f.inventory_type == 13 or f.inventory_type == 21) and (f.dps or 0) > 0 and f.dps >= spare_dps * 2 and
       (not spares or f.dps > spares_dps) then spares, spares_dps = arm, f.dps end
    if slot == lives_by and (not CASTER[obs.class] or f.subclass == 19) then
      local held = worn_in(obs, slot)
      local ours = held and item_facts(held.entry)
      local dps = f.dps or 0
      -- Within arm_purse; twice the damage is worth the savings and most of the purse (Dunsyn, 6 silver after its lessons,
      -- fought on with a 1.9 dps dagger and died to single wolves).
      local twice = dps >= (ours and ours.dps or 0) * 2
      if arm.price > (twice and obs.money * 0.9 or arm_purse(obs, m)) then dps = 0 end
      -- Our own dps counts as it is; a hunter's new weapon must take the ammunition in the bags.
      local same = obs.class ~= 3 or not ours or ours.subclass == f.subclass
      if same and dps > (ours and ours.dps or 0) * 1.25 and (not best or dps > most) then best, most = arm, dps end
    end
  end
  return best or spares
end
M.better_arm = better_arm            -- for dev/brain-checks/tank_arm.lua

-- How whole our gear is, from 0 to 1: the weapon we live by, and the worst piece.
local function condition(obs)
  local arm, least = 1, 1
  for _, item in ipairs(obs.items) do
    if item.worn and (item.max_durability or 0) > 0 then
      local part = item.durability / item.max_durability
      if part < least then least = part end
      if item.slot == (obs.class == 3 and 17 or 15) then arm = part end
    end
  end
  return arm, least
end

-- How many drinks are low and how many are enough. "Enough" is water.lua's
-- need; errands raises it through memory.water_ahead, a number, when the
-- nearest seller we know is over 400 yd away (30) or life.lua's drink_floor
-- (Rexxar's, from how far the next goal is from a town) asks more. A name
-- set there by others (a battleground, a dungeon) is left alone.
drink_marks = function(obs)
  local m, near = state(), math.huge
  for _, npc in pairs(m.npcs or {}) do
    if npc.map == obs.map and npc.stock and npc.stock.drink then near = math.min(near, travel.distance(obs, npc)) end
  end
  local ahead = near > 400 and 30 or nil
  local floor = tonumber(M.drink_floor) or 0
  if floor > 0 and floor + 10 > (ahead or 0) then ahead = floor + 10 end
  if type(memory.water_ahead) ~= "string" then memory.water_ahead = ahead end
  -- water.lua counts no need for a hunter, nor for a druid in a form (power
  -- not mana): ours still drink, so 20 here, or the floor asked for. Without
  -- this, needs() said "urgent" and the counter said "enough": Duntok (hunter
  -- 22) walked to Innkeeper Wiley every few minutes and bought no drink.
  local full = water.need and water.need(obs) or 0
  if full == 0 and USES_MANA[obs.class] then full = math.max(20, ahead or 0) end
  return math.max(1, math.floor(full / 2)), full, near
end

local function needs(obs, keep)
  local m, n = state(), {}
  local _, spoils = junk_item(obs, keep)
  local arm, least = condition(obs)
  -- A quiver's slots count as free but take only arrows: life.lua sets
  -- memory.bags_full when the bags refuse loot.
  local full = obs.free_slots <= 2 or memory.bags_full
  if spoils > 0 and full then n.sell = "urgent"
  elseif spoils > 0 and (arm < 0.2 or needy(obs)) or m.unpaid and spoils >= 3 then n.sell = "strong"
  elseif spoils >= 4 then n.sell = "weak" end
  -- Three pieces of armour gone: one creature of our own level is too much now,
  -- until every piece is whole again. Set beside `broken`, which is the weapon.
  local gone = 0
  for _, item in ipairs(obs.items) do
    if item.worn and item.slot < 15 and (item.max_durability or 0) > 0 and item.durability <= 0 then gone = gone + 1 end
  end
  if gone >= 3 then
    if not m.ragged then wb.log("in rags: " .. gone .. " pieces broken, money " .. obs.money) end
    m.ragged = true
  elseif gone == 0 then m.ragged = nil end
  m.broken = arm <= 0 or nil                       -- life.lua keeps a ghost with a broken weapon out of the fight
  -- Refused for money: armour waits until there is a good deal more, but the
  -- weapon, cheap at these levels, is asked for again after a few coppers.
  -- Forgotten after five minutes, but only with more money than was refused.
  if m.unpaid and (obs.money > m.unpaid * 1.5 + 20 or obs.money > m.unpaid and obs.tick - (m.unpaid_at or 0) > 1200) then m.unpaid = nil end
  if m.unpaid_arm and (arm >= 0.9 or obs.money >= m.unpaid_arm + 5) then m.unpaid_arm = nil end
  local weapon_first = arm < 0.4 and not m.unpaid_arm
  if least < 0.9 and obs.money > 0 and (not m.unpaid or weapon_first) then
    n.repair = (arm < 0.2 or least < 0.1) and "urgent" or least < 0.4 and "strong"
               or purse(obs, m) >= obs.level * 10 and "weak" or nil
  end
  if lessons_due(obs, m) then
    n.train = m.next_level and obs.level >= m.next_level + 2 and "urgent" or "strong"
  end
  local spare = purse(obs, m)
  if spare >= 30 then
    if stock(obs, "food") < 4 then n.food = "weak" end
    if spare >= 150 then n.food = n.food and "strong" end
    -- None at all: every rest waits on the slow mending of sitting still
    -- (Elnbel, a priest with 65 silver and nothing to drink, rested 60% of a
    -- window two fields from Sentinel Hill). Worth a walk to town.
  end
  if obs.money >= 60 and stock(obs, "food") == 0 then n.food = "urgent" end   -- before any reserve, as drink
  -- A hunter keeps at least ten of what its pet eats.
  local rested = state().pet_rest
  if obs.money >= 30 and pet_diet(obs) and pet_stock(obs) < PET_LOW
     and (not (type(rested) == "number" and obs.tick < rested and obs.tick >= rested - PET_REST) or pet_seller(obs)) then
    n.food = n.food or (pet_stock(obs) == 0 and "strong" or "weak")
  end
  -- Casters are never without water (Joel's rule): bought like food, but from
  -- any purse that can pay for it, topped up near a vendor, sought out when
  -- low and urgently when gone. Further from the nearest seller, more is kept.
  if USES_MANA[obs.class] and obs.money >= 20 then
    local low, full, near = drink_marks(obs)
    local have = stock(obs, "drink")
    n.drink = have == 0 and "urgent" or have < low and "strong" or have < full and "weak" or nil
    if near <= 40 then n.drink = nil end              -- water.lua buys from a seller this near.
  end
  local left = shots(obs)
  if left and left < 300 and obs.money >= 10 then n.ammo = left < 30 and "urgent" or left < 100 and "strong" or "weak" end
  if bag_wanted(obs) and spare >= 700 then n.bag = "weak" end
  if FIGHTER[obs.class] and (spare >= 100 or obs.money >= 200) and not cooling(obs, "arms") then
    for _, npc in pairs(m.npcs) do
      if npc.map == obs.map and better_arm(obs, m, npc) then n.arms = "strong" break end
    end
  end
  -- Before a dungeon: what sells, and a mender while we are there. No lesson, no trip.
  if making_room(obs, m) then n = { sell = spoils > 0 and "strong" or nil, repair = n.repair and "strong" } end
  -- No place free and nothing to sell for one: the counter gives us nothing (buy). On 27 Dec, 05:25 to 06:25, 82
  -- newcomers came away with nothing 504 times, set out again two minutes later, and earned nothing (Rexxar).
  if (obs.free_slots or 0) < 1 and spoils == 0 and (n.food or n.drink or n.ammo or n.bag or n.arms) then
    n.food, n.drink, n.ammo, n.bag, n.arms = nil, nil, nil, nil, nil
    local at = m.no_room
    if type(at) ~= "number" or obs.tick < at or obs.tick - at >= 14400 then          -- said once an hour
      m.no_room = obs.tick
      wb.log("errands: no free place and nothing a trader would take: nothing is bought")
    end
  end
  for key in pairs(n) do if cooling(obs, key) then n[key] = nil end end
  return n
end
M.needs = needs                  -- for dev/brain-checks/pet_food_bought.lua

-- What to buy of a kind from this vendor: the best we can use, or else the
-- cheapest, if the purse allows. Food and drink may take a third of the purse,
-- ammunition most of it.
local SHARE = { ammo = 0.9, bag = 0.7, food = 0.34, drink = 0.34 }

-- How many of a drink to buy, `short` of enough: up to enough in one go, as
-- the purse allows (one at a time, three buys a visit, left Elnbel with six
-- and Elnmir with three).
local function drink_count(obs, item, short)
  local afford = math.floor(obs.money * 0.5 / math.max(item.price, 1))
  return math.max(1, math.min(math.ceil(short / (item.stack or 1)), afford, obs.free_slots))
end

-- Of a vendor's tiers (best first), what to buy within `money`.
local function tier(obs, list, money)
  local cheapest
  for _, it in ipairs(list) do
    local p = restores(it.entry)
    it.per = p and p > 0 and it.price / p or nil
    if it.per and (not cheapest or it.per < cheapest) then cheapest = it.per end
  end
  local thin = obs.money < obs.level * obs.level * 5
  local pick
  for _, it in ipairs(list) do
    if it.price <= money then
      if not cheapest or not it.per then
        if not pick then pick = it end                               -- facts not here: the best, as before
        if thin and it.price < pick.price then pick = it end         -- a thin purse: the cheapest
      elseif thin then
        if it.per == cheapest then return it end
      elseif it.per <= cheapest * 2 then
        return it
      end
    end
  end
  if thin then
    for _, it in ipairs(list) do if it.price <= money and it.per then return it end end
  end
  if pick and thin then                    -- no facts: the cheapest affordable
    for _, it in ipairs(list) do if it.price <= money and it.price < pick.price then pick = it end end
  end
  if pick then return pick end
  -- Never none when something is affordable: no caster without water (Joel).
  local low
  for _, it in ipairs(list) do if it.price <= money and (not low or it.price < low.price) then low = it end end
  return low
end
local function offer(obs, npc, kind)
  local m = state()
  -- Water asked of a mage (Joel, 23 Dec): no drink bought while the ask is
  -- out or the trade under way; water.asking ends within 20 s, never dry.
  if kind == "drink" and water.asking and water.asking(obs) then return nil end
  -- Drink comes before any reserve (Joel's rule), and food when there is
  -- none: Dunbel (priest 17, 12 silver, all of it put by for training) had
  -- a purse of 0, so no trader served it, and rested 70% of twenty minutes.
  local whole = kind == "ammo" or kind == "drink" or (kind == "food" and stock(obs, "food") == 0)
  local money = (whole and obs.money or purse(obs, m)) * SHARE[kind]
  -- Food and drink by price per point restored: the best tier costs several
  -- times the cheapest per point (Sweet Nectar 950 c against Refreshing
  -- Spring Water's 25), and food and water emptied the residents' purses
  -- (Thrall, 23 Dec). The highest tier within twice the cheapest's price per
  -- point; the cheapest per point when the purse is under level^2 x 5.
  local list = (kind == "food" or kind == "drink") and npc.tiers and npc.tiers[kind]
  -- A hunter short of pet food buys what the pet eats, one kind for both:
  -- of those, the tier as for ourselves, else the cheapest the pet eats.
  if list and kind == "food" and pet_diet(obs) and pet_stock(obs) < PET_HIGH then
    -- Of what the pet eats, only what gives it the most a tick: bought by
    -- the food's item level against the pet's level, not by its price alone.
    local theirs, most = {}, 0
    for _, it in ipairs(list) do most = math.max(most, pet_gain(obs, it.entry)) end
    for _, it in ipairs(list) do if most > 0 and pet_gain(obs, it.entry) == most then theirs[#theirs + 1] = it end end
    if #theirs > 0 then list = theirs
    elseif stock(obs, "food") >= FOOD_HELD then
      return nil
    end
  end
  if list then
    local item = tier(obs, list, money)
    -- No caster without water (Joel): cheaper stock, never smaller. A tier
    -- the purse cannot buy enough of steps down until one it can.
    if item and kind == "drink" then
      local short = select(2, drink_marks(obs)) - stock(obs, "drink")
      local i = 0
      for k, it in ipairs(list) do if it == item then i = k end end
      while short > 0 and drink_count(obs, item, short) * (item.stack or 1) < short and list[i + 1] do
        i = i + 1
        if list[i].price <= money then item = list[i] end
      end
    end
    return item
  end
  -- In the place of one that is on: the biggest we can pay, the cheapest of that size.
  if kind == "bag" and bag_room(obs) == 0 then
    local best
    for _, item in ipairs(type(npc.bags) == "table" and npc.bags or {}) do
      if item.price <= money and bigger(obs, item.entry) and
         (not best or bags.size(item.entry) > bags.size(best.entry) or bags.size(item.entry) == bags.size(best.entry) and item.price < best.price) then best = item end
    end
    return best
  end
  for _, item in ipairs({ npc.stock and npc.stock[kind] or false, npc.cheap and npc.cheap[kind] or false }) do
    if item and item.price <= money then return item end
  end
  return nil
end
M.offer, M.take_stock, M.drink_count = offer, take_stock, drink_count   -- for dev/brain-checks/upkeep.lua

-- What we would buy of a vendor now, for the auction house (uses.lua): the same needs, each worth what the vendors we
-- have met ask for as much. One whose price we have not seen is no measure, and nothing is bought by it.
function M.uses(obs)
  local out, npcs = {}, state().npcs or {}
  for kind, marks in pairs({ food = FOOD_HELD, drink = USES_MANA[obs.class] and select(2, drink_marks(obs)) or 0 }) do
    local short = marks - stock(obs, kind)
    local rate                                             -- the least asked for a point restored
    for _, npc in pairs(short > 0 and npcs or {}) do
      for _, it in ipairs(type(npc) == "table" and type(npc.tiers) == "table" and npc.tiers[kind] or {}) do
        local p = restores(it.entry)
        local r = p and p > 0 and (it.price or 0) > 0 and it.price / (it.stack or 1) / p
        if r and (not rate or r < rate) then rate = r end
      end
    end
    if rate then
      out[#out + 1] = { key = kind, class = 0, subclass = 5, usable = true, worth = function(entry)
        local f = provision(entry) == kind and item_facts(entry)
        if not f or (f.required_level or 0) > obs.level or kind == "drink" and (f.item_level or 0) < obs.level - DRINK_BELOW then return nil end
        local p = restores(entry)
        if p then return p * rate, short end
      end }
    end
  end
  local sub, held = ammunition(obs), shots(obs)
  if sub and held and held < 600 then
    local rate                                             -- the least asked for a shot, by its damage
    local function per(entry) local f = item_facts(entry) return f and f.class == 6 and f.subclass == sub and math.max(f.item_level or 1, 1) or nil end
    for _, npc in pairs(npcs) do
      local it = type(npc) == "table" and type(npc.stock) == "table" and npc.stock.ammo
      local p = it and per(it.entry)
      local r = p and (it.price or 0) > 0 and it.price / (it.stack or 1) / p
      if r and (not rate or r < rate) then rate = r end
    end
    if rate then
      out[#out + 1] = { key = "ammo", class = 6, subclass = sub, usable = true, worth = function(entry)
        local p = per(entry)
        if p and (item_facts(entry).required_level or 0) <= obs.level then return p * rate, 600 - held end
      end }
    end
  end
  if bag_wanted(obs) then
    out[#out + 1] = { key = "bag", class = 1, subclass = 0, worth = function(entry)
      local f = bags.size(entry) and item_facts(entry)
      if f and (f.buy_price or 0) > 0 and (bag_room(obs) > 0 or bigger(obs, entry)) then return f.buy_price, 1 end
    end }
  end
  return out
end

local REACH_FOOD = 200    -- as REACH.food below
local function serves(obs, npc, need)
  if need == "train" then return npc.teaches end
  if need == "repair" then return npc.mends end
  if need == "sell" then return npc.sells or npc.mends end
  if not npc.sells then return false end
  if need == "arms" then return better_arm(obs, state(), npc) ~= nil end
  -- Not looked at yet: smiths sell no food; anyone else might have anything.
  if not npc.stock then return not (npc.mends and (need == "food" or need == "drink") or need == "bag" and bag_room(obs) == 0) end
  -- A hunter short of pet food goes to one who sells it, when one we know is
  -- within the ordinary food reach: not to a baker nearer by.
  if need == "food" and pet_diet(obs) and pet_stock(obs) < PET_LOW and not has_pet_food(obs, npc) then
    local seller, d = pet_seller(obs)
    if seller and d <= REACH_FOOD then return false end
  end
  return offer(obs, npc, need) ~= nil
end

-- How far a need is worth walking for. A weak one only when it is on the way;
-- a vendor whose goods we have not seen is not worth a real walk.
local REACH = { train = 900, sell = 900, repair = 1500, ammo = 700, bag = 200, arms = 500, food = 200, drink = 200 }
local NEARBY = 45

-- Up where we cannot walk: Thunder Bluff's mesas, reached only by lift
-- (the same box as quest.lua's).
local OUT_OF_REACH = { { map = 1, x1 = -1500, x2 = -950, y1 = -350, y2 = 350, z = 80 } }
local function out_of_reach(npc)
  if travel.lifts_carry and travel.lifts_carry() then return false end
  for _, b in ipairs(OUT_OF_REACH) do
    if npc.map == b.map and npc.x > b.x1 and npc.x < b.x2 and npc.y > b.y1 and npc.y < b.y2 and (npc.z or 0) > b.z then return true end
  end
  return false
end

-- A training trip (Thrall, 24 Dec): 138 of 180 residents had never trained,
-- no trainer within 900 yd of where they live (Caldan, warrior 39, 66 gold,
-- never at a trainer). Lessons overdue (never trained from level 10, or four
-- levels since the last visit) and money for many: the nearest trainer of our
-- class on our map, past the usual reach. Not into an enemy capital, ground
-- far over our level, or what only a lift reaches (Undercity: the next
-- nearest; Brill has trainers). One trip per two levels; a failed one not
-- again for an hour; forty minutes at most. Back by the usual rules after.
local TRIP_FAR, TRIP_LONG = 6000, 9600
-- Yards a tick on a long way, stops and fights and all: 4.78 a second, the newcomers' walks to the piers (27 Dec).
local TRIP_PACE = 4.78 / 4
-- Buttons that make the class what it is in a fight, bought before anything
-- else and from the same floor as a heal (Thrall, 24 Dec: resident warriors
-- 0 of 18 with a stance or Taunt). Escapes and heals already lead the lists.
-- Lessons others live on come first of all and from any purse: a mage's water,
-- then food (Thrall, 24 Dec: 13 of 16 resident mages without Conjure Water,
-- their purses about 9 s). The value is the order bought in; "shared" ones
-- keep no floor back.
local ROLE = {
  -- The armor of level 40, plate and mail: 62 of the 74 residents of 40 and over who may wear it were
  -- without, 34 of them with the money (Tirion, 26 Dec). On no list and neither heal nor guard, it came
  -- after every other lesson, kept back five times as much, and was no reason to set out.
  [1] = { ["Defensive Stance"] = 3, ["Berserker Stance"] = 3, ["Taunt"] = 3, ["Plate Mail"] = 3 },
  [3] = { ["Mail"] = 3 },
  [8] = { ["Conjure Water"] = 1, ["Conjure Food"] = 2 },
  -- To raise the dead, worth a trip of its own: 55 of 139 druids from level 14 on, 21 of 143
  -- priests and 12 of 142 shamans were without, most with money for it, and waited for a visit
  -- that is due after four levels (26 Dec). A paladin's comes of a quest, not of a trainer.
  [5] = { ["Resurrection"] = 2 },
  [7] = { ["Ancestral Spirit"] = 2, ["Mail"] = 3 },
  [11] = { ["Dire Bear Form"] = 3, ["Revive"] = 2 },
  -- A mount of their own, and Riding with it (1 g; 35 s): after every other lesson.
  [9] = { ["Summon Felsteed"] = 1e6 },
  [2] = { ["Summon Warhorse"] = 1e6, ["Plate Mail"] = 3 },
}
-- What the lesson is called in the book once learned, when not by its own name.
local TEACHES = { ["Summon Felsteed"] = "Felsteed", ["Summon Warhorse"] = "Warhorse" }
local FIRST_PRICE = { ["Summon Felsteed"] = 10000, ["Summon Warhorse"] = 3500,
                      ["Resurrection"] = 300, ["Ancestral Spirit"] = 800, ["Revive"] = 800 }      -- (published trainer lists)
local ARMOR_PRICE = { [1] = 22000, [2] = 20000, [3] = 18000, [7] = 12000 }      -- Plate Mail and Mail, by class (the same lists)
local SHARED = { ["Conjure Water"] = true, ["Conjure Food"] = true, ["Resurrection"] = true, ["Ancestral Spirit"] = true, ["Revive"] = true }
-- The level each is first taught at, and its price where no trainer has said
-- it yet: level^2 x 10, about what trainers ask (Tardan, 37: 16,000 c a lesson).
local ROLE_LEVEL = { ["Defensive Stance"] = 10, ["Taunt"] = 10, ["Berserker Stance"] = 30,
                     ["Dire Bear Form"] = 40, ["Conjure Water"] = 4, ["Conjure Food"] = 6,
                     ["Summon Felsteed"] = 20, ["Summon Warhorse"] = 20,
                     ["Resurrection"] = 10, ["Ancestral Spirit"] = 12, ["Revive"] = 12, ["Plate Mail"] = 40, ["Mail"] = 40 }
-- The cheapest role lesson we lack and may learn at our level: its name and
-- what the purse must hold for it (its price, and the floor kept back).
-- For a trip over the sea (far) the raise is no reason of its own, but its price is asked for with the others', as it is
-- bought first: it is pressed only in a five or a raid, and twice on 27 Dec it was all that was brought home, for 760 c:
-- Rakgor (51) with 4,709 c, 23 min, and Gorgor (47) with 14,021 c, 16 min, both to go again for Mail.
local RAISE = { ["Resurrection"] = true, ["Ancestral Spirit"] = true, ["Revive"] = true }
lacking = function(obs, m, paid_for, far)        -- paid_for: a table to be filled with every one the purse covers
  local best, need
  local wanted, raise = {}, 0
  for name in pairs(ROLE[obs.class] or {}) do
    local at = ROLE_LEVEL[name] or 1
    local untaught = type(m.untaught) == "table" and m.untaught[name]
    if obs.level >= at and not untaught and not (water.known and (water.known(name) or TEACHES[name] and water.known(TEACHES[name]))) and
       not skilled(name) then                      -- (an armor is passive in the book: water.known passes it over)
      local paid = type(m.prices) == "table" and type(m.prices[name]) == "number" and m.prices[name] or FIRST_PRICE[name] or
                   (name == "Mail" or name == "Plate Mail") and ARMOR_PRICE[obs.class] or at * at * 10
      if far and RAISE[name] then raise = raise + paid
      else wanted[name] = paid + (SHARED[name] and 0 or floor_money(obs)) end
    end
  end
  for name, n in pairs(wanted) do
    n = n + raise
    if paid_for and obs.money >= n then paid_for[name] = true end
    if not need or n < need then best, need = name, n end
  end
  return best, need
end
M.lacking = lacking-- A trip given up at once ("cannot get there" within two minutes) is no trip:
-- that trainer is passed for an hour and the next nearest tried, up to three
-- an hour. Of the residents' first 22 trips, 12 ended so in 0-1 min, mostly
-- Ironforge's from Hillsbrad, and each held trips for an hour and two levels.
local TRIP_QUICK, TRIP_QUICKS = 480, 3
local BATTLEGROUND = { [30] = true, [489] = true, [529] = true, [566] = true, [607] = true, [628] = true }
M.trip_gate = nil                -- resident.lua may set function(obs) -> false to hold trips
-- life.lua sets function(obs, place) -> true for ground closed to us for an
-- hour after players killed us twice there (quest.contested). No trader in
-- it is gone to: we buy elsewhere or go short for the hour (Thrall, 24 Dec;
-- Dunnus bought food in Tarren Mill half an hour into its closed hour). One
-- we already stand beside (60 yd) is used.
M.closed = nil
-- Free for a long walk of our own: alive, well, in no party, battleground or
-- rally. For the training trip, and trades.lua's way to a first lesson. Second, what keeps us (lessons_away.lua says it).
function trades.free(obs)
  if obs.dead or obs.ghost or BATTLEGROUND[obs.map] then return false, "dead or in a battleground" end
  if #(obs.party or {}) > 0 then return false, "in a group" end
  for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return false, "resurrection sickness" end end
  -- A rally call open for us: its "coming" must arrive (Tirion).
  local r = memory.rally
  if type(r) == "table" and (r.call or r.answer or r.offer or r.defending or r.run) then return false, "a rally call" end
  if M.trip_gate and not M.trip_gate(obs) then return false, "on watch, or in a battleground's queue" end
  if type(memory.errands) == "table" and memory.errands.far then return false end          -- on one already, over the sea
  return true
end
-- A teacher's place we may walk far to: not up a lift, too strong for us, the
-- enemy's, or closed to us for its players.
function trades.open(obs, npc)
  return not out_of_reach(npc) and not travel.lifted(npc.map, npc.x, npc.y) and not travel.hot(obs, npc.map, npc.x, npc.y) and
         not (M.closed and M.closed(obs, npc))
end
local function trip_due(obs, m, far)      -- far: over the sea (lessons_away.lua)
  -- Once: the trips failed before 04:50 on 24 Dec were the client's planner
  -- refusing any goal past 6 tiles (Thrall, 44ce4e6); their hour's block and
  -- spent two levels are cleared so they set out again.
  if m.trip_reset ~= 1 then
    m.trip_reset = 1
    if m.trip_failed then m.trip_failed, m.trip_level = nil, nil end
  end
  -- A role lesson we lack: a trip once the purse covers it. Otherwise lessons
  -- overdue and level^2 x 10 in the purse.
  local role, need = lacking(obs, m, nil, far)
  -- A mount's lesson comes after all others: short of it, the ordinary trip.
  if role and ROLE[obs.class][role] >= 1e6 and obs.money < need then role = nil end
  if role then
    if obs.money < need then return false, string.format("%s wants %d copper", role, need) end
  else
    if not (m.trained and obs.level >= m.trained + 4 or not m.trained and obs.level >= 10) then return false, "no lesson due" end
    if obs.money < obs.level * obs.level * 10 then return false, "too little money for the lessons" end
  end
  -- One trip per two levels, and one of its own for a role lesson: a trip for other lessons says nothing of it.
  -- Six who could pay for Plate Mail or Mail waited so, Calmir (50) with 11 gold (the residents, 26 Dec).
  if m.trip_level and obs.level < m.trip_level + 2 then
    local had, now, new = type(m.trip_for) == "table" and m.trip_for or {}, {}, false
    lacking(obs, m, now, far)
    for name in pairs(now) do new = new or not had[name] end
    if not new then return false, "a trip had at level " .. m.trip_level end
  end
  if m.trip_failed and obs.tick >= m.trip_failed and obs.tick - m.trip_failed < TRIP_AGAIN then return false, "a trip failed within the hour" end
  local quick = 0
  for _, at in ipairs(type(m.trip_quick) == "table" and m.trip_quick or {}) do
    if type(at) == "number" and obs.tick >= at and obs.tick - at < TRIP_AGAIN then quick = quick + 1 end
  end
  if quick >= TRIP_QUICKS then return false, "three trips given up within the hour" end
  return trades.free(obs)
end
M.trip_due = trip_due                -- for dev/brain-checks/riding.lua
trip_trainer = function(obs, m, landed)      -- landed: come over the sea for it, nothing more to be weighed
  if not landed and not trip_due(obs, m) then return nil end
  local side = travel.side and travel.side(obs) or "horde"
  local best, bd
  for entry, npc in pairs(m.npcs) do
    if npc.teaches and npc.map == obs.map and not m.bad[entry] and not out_of_reach(npc) and not cooling(obs, entry) then
      local d = travel.distance(obs, npc)
      local deadly_way = npc.killed_on_way and obs.level <= npc.killed_on_way and d > 150       -- as choose() has it
      if d <= TRIP_FAR and not deadly_way and (not bd or d < bd) then
        if travel.lifted(npc.map, npc.x, npc.y) then
          if not (m.lift_said and m.lift_said[entry]) then
            m.lift_said = m.lift_said or {}
            m.lift_said[entry] = true
            wb.log(string.format("training trip: %s waits on transport (a lift); the next nearest", wb.creature_name(entry) or entry))
          end
        elseif not travel.hot(obs, npc.map, npc.x, npc.y, side) and not (M.closed and d > 60 and M.closed(obs, npc)) then
          best, bd = npc, d       -- nor into ground closed to us for its players (Muradin, #623)
        end
      end
    end
  end
  return best, bd
end

-- Lessons over the sea (lessons_away.lua): off until a policy sets M.far_gate = function(obs) -> true.
M.far_gate = nil
away_with = { long = TRIP_LONG, far = TRIP_FAR, due = function(obs, m) return trip_due(obs, m, true) end, keep = keep_training, lacking = function(...) return lacking(...) end,
  gated = function() return M.far_gate ~= nil end, gate = function(obs) return M.far_gate(obs) end,
  home = function(obs, why) return travel.home(obs, why) end,
  side = function(obs) return travel.side and travel.side(obs) or "horde" end,
  open = function(obs, place) return trades.open(obs, place) end,
  teacher = function(obs, m) return (trip_trainer(obs, m, true)) end,
  -- A craft's first lesson over the sea (trades.lua).
  craft = function(obs) return trades.abroad(obs) end, visit = function(...) return trades.visit(...) end,
  onward = function(obs) return trades.onward(obs) end, nobody = function(...) return trades.nobody(...) end, affords = function(...) return trades.affords(...) end, free = function(obs) return trades.free(obs) end,
  again = TRIP_AGAIN,
  -- One of ours on this map that a trip may reach, now or later: then nobody sails.
  near = function(obs, m)
    for entry, npc in pairs(m.npcs) do
      if npc.teaches and npc.map == obs.map and not m.bad[entry] and travel.distance(obs, npc) <= TRIP_FAR and trades.open(obs, npc) then return npc end
    end
  end }

M._serves = serves

-- A policy that would rather keep away from some ground sets this: function(obs, npc) -> true.
-- A trader there is taken only when no other in reach serves; an urgent repair goes where it always did.
M.last = nil
local LAST = 10000

-- In rags and able to pay: the nearest one who mends, however far, and closed ground or not. Of 2,131 characters 18 wore
-- three broken pieces or more (29 Dec, 09:53); 6 of the 7 of them who could pay and were in no dungeon party had no mender
-- to go to: the nearest further than REACH, or their own town closed for the hour, and that hour begun anew for as long as
-- one of ours saw an enemy player there. They fought on: Lalhil (35), with 6 gold, died 5 times from 09:07 to 09:47. A death to
-- a player costs no durability; one to a creature does. One that we were killed on the way to comes after the others.
local function choose(obs, wanted, cap)
  local m, best, score = state(), nil, nil
  local rags = wanted.repair == "urgent" and in_rags(obs, m)
  -- An urgent repair is not shut out by closed ground we stand in ourselves: the danger is here already. Zagbel, in rags, taken by
  -- the stone to Tarren Mill, closed to it since 12 minutes, passed the smith 170 yd off and died six times more (Tirion, 27 Dec).
  local inside = wanted.repair == "urgent" and M.closed and M.closed(obs, obs)
  for entry, npc in pairs(m.npcs) do
    -- One that killed us on the way at this level is for when we are near (see M.step).
    local deadly_way = npc.killed_on_way and obs.level <= npc.killed_on_way and travel.distance(obs, npc) > 150
    local mender = rags and npc.mends
    local shut = M.closed and npc.map == obs.map and travel.distance(obs, npc) > 60 and not ((inside or mender) and npc.mends) and M.closed(obs, npc)
    if npc.map == obs.map and not shut and not npc.camp and (mender or not deadly_way) and (mender or not rags) and not out_of_reach(npc) and not cooling(obs, entry) and not (m.bad[entry] and npc.teaches and not npc.sells) then
      local far, use = travel.distance(obs, npc), 0
      for need, how in pairs(wanted) do
        -- Urgent supplies walk as far as an urgent repair: Elngor (shaman 21),
        -- bags full, no food or drink, questing 924-1028 yd from every trader it
        -- knew, went on for half an hour at 900.
        local reach = how == "weak" and NEARBY or (how == "urgent" and (need == "food" or need == "drink" or need == "sell") and 1500) or REACH[need]
        if cap and how ~= "urgent" then reach = math.min(reach, cap) end
        if not npc.stock and not npc.grocer and need ~= "train" and need ~= "sell" and need ~= "repair" then reach = math.min(reach, 80) end
        if mender and need == "repair" then reach = math.huge end
        if serves(obs, npc, need) and far <= reach and not (need == "train" and m.bad[entry]) then
          use = use + (how == "weak" and 10 or 100)
        end
      end
      if use > 0 then
        local s = far - (mender and 0 or use) + (mender and deadly_way and LAST or 0) + (M.last and wanted.repair ~= "urgent" and M.last(obs, npc) and LAST or 0)
        if not best or s < score then best, score = npc, s end
      end
    end
  end
  return best
end

-- True while in rags with somewhere to have it mended: life.lua begins nothing else meanwhile.
local mending_obs, mending_was
function M.mending(obs)
  local m = state()
  if obs.dead or obs.ghost or not in_rags(obs, m) then return false end
  if m.job then return m.job.rags == true end
  if mending_obs ~= obs then mending_obs, mending_was = obs, not cooling(obs, "repair") and choose(obs, { repair = "urgent" }) ~= nil end
  return mending_was
end

M.choose, M.trip_trainer = choose, function(obs, m) return trip_trainer(obs, m) end   -- for dev/brain-checks/pet_food_bought.lua

-- ---------------------------------------------------------------- at the counter

local function finish(obs, job, rest_ticks)
  local m = state()
  m.cool[job.entry] = obs.tick + (rest_ticks or 480)
  m.job = nil
  away.ended(obs, m, job)
  local t = job.trip
  if t then
    local mins = (obs.tick - t.at) / 240
    if job.learned_n and job.learned_n > 0 then
      wb.log(string.format("training trip ended: trained %d for %d c, %.0f min; walking back", job.learned_n, job.spent or 0, mins))
    elseif (t.why == "cannot get there" or not t.why) and obs.tick >= t.at and obs.tick - t.at < TRIP_QUICK then
      local q = {}
      for _, at in ipairs(type(m.trip_quick) == "table" and m.trip_quick or {}) do
        if type(at) == "number" and obs.tick >= at and obs.tick - at < TRIP_AGAIN then q[#q + 1] = at end
      end
      q[#q + 1] = obs.tick
      m.trip_quick, m.trip_level, m.trip_for = q, t.level, t.role
      m.cool[job.entry] = obs.tick + TRIP_AGAIN
      wb.log(string.format("training trip ended: failed (%s), %.0f min; %s", t.why or "dropped on the way", mins,
                           #q >= TRIP_QUICKS and "no more trips for an hour" or "the next nearest, not this one for an hour"))
    else
      m.trip_failed = obs.tick
      wb.log(string.format("training trip ended: failed (%s), %.0f min; not again for an hour", t.why or "dropped on the way", mins))
    end
    keep_training(obs, m)
  end
  return true
end

-- Gear broken and the mender out of reach on foot: home by hearthstone, where
-- the inn's town has one (Elntok, everything at 0, died five times in twenty
-- minutes beside Frostmane camps with 25 silver and both Kharanos menders refused).
-- Dropped for the length of the way: those who stand beside it at the same height are no nearer, by more than
-- the yards between them. Freewind Post's six traders were tried one after the other, a second each, every
-- quarter of an hour (Dungor, 26 Dec). One worth a longer way for something else keeps its own judgment.
local function beside_too(obs, npc, way, worth)
  local m = state()
  for entry, n in pairs(m.npcs) do
    if n ~= npc and n.map == npc.map and n.x and n.z and npc.z and math.abs(n.z - npc.z) < 12 then
      local apart = math.sqrt((n.x - npc.x) ^ 2 + (n.y - npc.y) ^ 2)
      local most = math.max(travel.distance(obs, n) * 2.5 + 150, worth, n.mends and REACH.repair or 0, n.teaches and TRIP_FAR or 0)
      if way - apart > most and not (m.cool[entry] and m.cool[entry] > obs.tick + 2400) then m.cool[entry] = obs.tick + 2400 end
    end
  end
end
local function homeward(obs, job)
  if job.wanted.repair ~= "urgent" then return false end
  local gone = travel.home(obs, "no way to a mender from " .. string.format("%.0f %.0f", obs.x, obs.y))
  if gone then state().stoned = { map = obs.map, x = obs.x, y = obs.y } end
  return gone
end
-- Home by it (nearer home than where it was pressed): the need given up out there (give_up) is asked for at once. Of 49 who
-- took the stone 14 stood by the smith and set out for him three minutes later, as long as that rests (Tirion, 27 Dec).
local function landed(obs, m)
  local from, map, x, y = m.stoned, nil, nil, nil
  if type(from) ~= "table" or type(from.x) ~= "number" or not wb.home then m.stoned = nil return end
  map, x, y = wb.home()
  if map ~= obs.map or not x then return end
  local function off(p) return (obs.x - p.x) ^ 2 + (obs.y - p.y) ^ 2 end
  if from.map == map and off(from) <= off({ x = x, y = y }) then return end
  m.stoned, m.cool.repair = nil, nil
end

local function give_up(obs, job, why)
  wb.log("errand to " .. (job.name or job.entry) .. " given up: " .. why)
  if job.trip then job.trip.why = why end
  for need in pairs(job.wanted) do
    if not (job.rags and need == "repair") then state().cool[need] = obs.tick + 720 end      -- in rags the next mender is tried at once
  end
  finish(obs, job, 2400)
  return homeward(obs, job)
end

-- What to buy first and what to keep back: training_order.lua, one rule with
-- the dungeon parties (Bolvar, #337): the class's escapes first, then its list
-- (Jaina's and Varian's orders), then by merit (heal or guard, the rest,
-- damage last), the cheapest first; the next repair kept back (floor_money), five times that
-- for an unlisted lesson that neither hurts, heals nor guards.
--
-- Within the list, by our own fights (Thrall, 27 Dec: what one presses most before what one never presses): an escape we
-- have not yet; what we press, the most pressed first; what is new to us, in the list's order; and last what we know and
-- never pressed. The list alone before the first press is counted.
local function lesson_key(obs, s, known)
  local key = order.key(obs.class, s, true)
  local place = order.rank(obs.class, s.name)
  if not place or key == 0 then return key end
  local pressed, all = habits().pressed, 0
  for _, n in pairs(pressed) do all = all + n end
  if all == 0 then return key end
  local n = pressed[s.name] or 0
  if n > 0 then return 2 - n / all end
  if known[s.name] then return 900 + place end
  return key < 1 and key or 2 + place
end
-- A rank under one we know, or may learn now: a hole nobody presses, the class files take the highest rank (class.lua,
-- refresh). A rank opens only when the one before it is known, so both mean the same. Zulgor paid 2,755 c for three ranks
-- of Healing Wave under the one it had (27 Dec; Tirion found it in the trainers' lists: 106 names at two prices at once).
local function top_ranks(spells)
  local top = {}
  for _, s in ipairs(spells) do
    local name = s.name or (wb.spell(s.spell) or {}).name
    if name and s.state ~= "unavailable" and type(s.level) == "number" and s.level > (top[name] or 0) then top[name] = s.level end
  end
  return top
end
M.merit = order.merit

-- A totem is cast from its element's totem in the bags: Earthbind is no use
-- before the Earth Totem from the level-4 quest (Jaina, 23 Dec).
local NEEDS_ITEM = { ["Earthbind Totem"] = 5175 }
local function lesson_usable(obs, name)
  local need = NEEDS_ITEM[name or ""]
  if not need then return true end
  for _, it in ipairs(obs.items or {}) do if it.entry == need then return true end end
  return false
end

-- The lesson to learn now, or the one to save for. In order, the first we can
-- pay; a role lesson we cannot pay yet is saved for, but any other dear one is
-- passed over for the cheaper ones after it (Zuldan and Vokdan, warriors of
-- 33, saved for Heroic Strike at 14,000 c with everything behind it waiting).
local function next_lesson(obs, open)
  local passed
  for _, o in ipairs(open) do
    if o.cost <= obs.money - o.floor then return o end
    if o.role then return o end
    passed = passed or o
  end
  return passed
end
M.next_lesson = next_lesson     -- for dev/brain-checks/lesson_order.lua

local function take_lesson(obs, job, unit)
  local m = state()
  local list = wb.trainer_spells()
  if not job.asked then
    job.asked = obs.tick
    wb.trainer(unit.guid)
    return true
  end
  if not list or list.npc ~= unit.guid or #list.spells == 0 then
    if obs.tick - job.asked < 40 then return true end
    -- No answer in ten seconds. Trainers are found by our own class, so this
    -- is lag more often than a stranger: three silences before striking him
    -- off (Dunsyn's one trainer near Silverpine was struck off for good by a
    -- slow reply, and it went untrained from level 6 to 11).
    m.mute[job.entry] = (m.mute[job.entry] or 0) + 1
    wb.log(string.format("no answer from %s (%d)", job.name or job.entry, m.mute[job.entry]))
    if m.mute[job.entry] >= 3 then m.bad[job.entry] = true end
    job.wanted.train = nil
    return true
  end
  -- A pet trainer wears the class trainer's flag and answers with one lesson
  -- for level 20. Ours has something we know or could learn by now, and more than one:
  -- at 20 and over the pet trainer's "Charm" looked like ours, and we were noted as
  -- trained (Dulmir, druid 21, at Karrina Mekenda, 25 Dec 19:08).
  local ours = false
  for _, s in ipairs(#list.spells > 1 and list.spells or {}) do
    if s.state ~= "unavailable" or s.level <= obs.level then ours = true break end
  end
  if not ours then
    wb.log((job.name or job.entry) .. " does not teach us")
    m.bad[job.entry] = true
    job.wanted.train = nil
    return true
  end
  local owed, next_level, next_cost, open, later, ahead = nil, nil, nil, {}, false, {}
  local known = {}
  -- Named from the spell book where the list gives no name, as below.
  for _, s in ipairs(list.spells) do
    local name = s.name or (wb.spell(s.spell) or {}).name
    if s.state == "known" and name then known[name] = true end
  end
  -- What a role lesson costs, kept for the next trip; one the trainer does not
  -- teach at all (a quest's reward) is not looked for at trainers again.
  -- (Asked only of one who teaches up to that level: a starting zone's teacher ends at 6.)
  local listed, top = {}, 0
  for _, s in ipairs(list.spells) do
    top = math.max(top, s.level or 0)
    local name = s.name or (wb.spell(s.spell) or {}).name
    if name then listed[name] = true end
    if name and ROLE_LEVEL[name] and type(s.cost) == "number" and s.state ~= "known" then
      if type(m.prices) ~= "table" then m.prices = {} end
      if not m.prices[name] or s.cost < m.prices[name] then m.prices[name] = s.cost end
    end
  end
  for name in pairs(ROLE[obs.class] or {}) do
    if not listed[name] and obs.level >= (ROLE_LEVEL[name] or 1) and top >= (ROLE_LEVEL[name] or 1) then
      if type(m.untaught) ~= "table" then m.untaught = {} end
      m.untaught[name] = true
    end
  end
  local function knows(name) return known[name] end
  local top_rank, reserve = top_ranks(list.spells), floor_money(obs)
  for _, s in ipairs(list.spells) do
    if not s.name then local f = wb.spell(s.spell) s.name = f and f.name end
    local skip = order.skip(obs.class, s.name, knows) or not lesson_usable(obs, s.name) or
                 s.name and type(s.level) == "number" and s.level < (top_rank[s.name] or 0)
    local role = ROLE[obs.class] and s.name and ROLE[obs.class][s.name]
    -- A later rank of a role lesson already known is an ordinary lesson: it
    -- neither comes first nor is saved for (Calzin, mage 36, 138 c, knew
    -- Conjure Water: saved for its 1,900 c rank instead of buying Conjure
    -- Food at 95, and walked to four more trainers in six seconds, 24 Dec).
    if role and known[s.name] then role = nil end
    local worthy = role or order.rank(obs.class, s.name) or order.merit(s.spell) < 2
    if s.state == "unavailable" and s.level > obs.level and (not next_level or s.level < next_level) then
      next_level, next_cost = s.level, s.cost
    end
    -- Kept for the next trip: what we may learn now or at a later level. One
    -- still closed at our level waits on something else (an earlier rank).
    -- Not what lies more than six levels on: the next visit lists it anew, and
    -- the whole list to level 80 (96 lessons for Zosdan at 17) was a tenth of
    -- every kept file (Thrall, 24 Dec: 8.7 MB of 84).
    if (s.state == "available" or (s.state == "unavailable" and s.level > obs.level)) and s.level <= obs.level + 6 and
       not (job.learned and job.learned[s.spell]) and worthy and not skip then
      ahead[#ahead + 1] = { spell = s.spell, level = s.level, cost = s.cost }
    end
    if s.state == "available" and not (job.learned and job.learned[s.spell]) and not skip then
      -- Lessons that neither hurt, heal nor guard (a taunt, a stance for a
      -- tank) only from money to spare: Dunnus paid 54 silver for Righteous
      -- Fury and Hand of Reckoning and was left with 45 copper for repairs.
      local floor = role and (SHARED[s.name] and 0 or reserve) or order.floor(obs.class, s, obs.level) / (obs.level * obs.level) * by_bills(obs)
      if floor > 0 then floor = math.max(floor, reserve) end
      if worthy or s.cost <= obs.money - floor then
        open[#open + 1] = { spell = s.spell, name = s.name, cost = s.cost, merit = order.merit(s.spell),
                            key = role and role - 10 or lesson_key(obs, s, known), floor = floor, role = role }
      else
        later = true
      end
    end
  end
  -- All of it known and nothing for later levels: a starting-zone teacher we
  -- have outgrown (David Trias teaches to level 6; Dunsyn, rogue 12, took that
  -- for "trained" and never looked for another). Strike him off and keep looking.
  if #open == 0 and not next_level and not later then
    if job.learned_n then
      wb.log(string.format("training visit: spent %d c on %d lessons, %d c left; unbought: none", job.spent or 0, job.learned_n, obs.money))
    end
    wb.log((job.name or job.entry) .. " has nothing more for us")
    m.bad[job.entry] = true
    job.wanted.train = nil
    return true
  end
  if not job.offered then
    job.offered = true
    local said = {}
    for _, s in ipairs(list.spells) do
      if s.state == "available" then said[#said + 1] = string.format("%s %d", s.name or s.spell, s.cost) end
    end
    wb.log("trainer offers: " .. (#said > 0 and table.concat(said, ", ") or "nothing now"))
  end
  table.sort(open, function(a, b)
    if a.key ~= b.key then return a.key < b.key end
    if a.cost ~= b.cost then return a.cost < b.cost end
    return a.spell < b.spell
  end)
  local s = next_lesson(obs, open)
  if s and s.cost <= obs.money - s.floor then
    job.learned = job.learned or {}
    job.learned[s.spell] = true
    wb.log(string.format("learning %s for %d (merit %d)", s.name or s.spell, s.cost, s.merit))
    job.learned_n, job.spent = (job.learned_n or 0) + 1, (job.spent or 0) + s.cost
    wb.learn(s.spell)
    job.asked = nil             -- One lesson may open the next: look again.
    return true
  end
  if s then owed = s.cost wb.log(string.format("saving for %s, %d", s.name or s.spell, s.cost)) end
  local left = {}
  for _, o in ipairs(open) do left[#left + 1] = string.format("%s %d", o.name or o.spell, o.cost) end
  wb.log(string.format("training visit: spent %d c on %d lessons, %d c left; unbought: %s", job.spent or 0,
                       job.learned_n or 0, obs.money, #left > 0 and table.concat(left, ", ") or "none"))
  m.trained, m.owed, m.next_level, m.next_cost, m.ahead = obs.level, owed, next_level, next_cost, ahead
  keep_training(obs, m)
  job.wanted.train = nil
  return true
end

local house                              -- below
local function buy(obs, job, npc)
  local m = state()
  local arm = not job.armed and obs.free_slots > 0 and better_arm(obs, m, npc)
  if arm then
    job.armed = true
    wb.log("buying " .. (wb.item_name(arm.entry) or arm.entry) .. " for " .. arm.price)
    wb.buy(arm.entry, 1)
    return true
  end
  local want = { ammo = function() return (shots(obs) or 9999) < 600 end,
                 food = function() return stock(obs, "food") < FOOD_HELD or (pet_diet(obs) ~= nil and pet_stock(obs) < PET_HIGH) end,
                 drink = function()
                   local shop = memory.water_shop             -- water.lua's purchase under way: its own
                   return USES_MANA[obs.class] and not (type(shop) == "table" and shop.buying) and
                          stock(obs, "drink") < select(2, drink_marks(obs))
                 end,
                 bag = function() return bag_wanted(obs) end }
  for _, kind in ipairs({ "ammo", "food", "drink", "bag" }) do
    local item = offer(obs, npc, kind)
    job.bought = job.bought or {}
    local times = job.bought[kind] or 0
    -- Two seconds between buys of a kind, for the bags to show the last:
    -- Gorfay bought the same water three times in one second (24 Dec).
    job.bought_at = job.bought_at or {}
    local settled = not job.bought_at[kind] or obs.tick - job.bought_at[kind] >= 8 or obs.tick < job.bought_at[kind]
    if item and times < (kind == "bag" and 1 or 3) and obs.free_slots > 0 and want[kind]() then
      if not settled then return true end                  -- still at the counter, waiting on the bags
      job.bought[kind], job.bought_at[kind] = times + 1, obs.tick
      local count = 1
      if kind == "drink" then
        count = drink_count(obs, item, select(2, drink_marks(obs)) - stock(obs, "drink"))
      elseif kind == "food" and pet_eats(obs, item.entry) then
        count = drink_count(obs, item, PET_HIGH - pet_stock(obs))     -- up to twenty, as the purse allows
        job.pet_bought = true
      end
      local per = restores(item.entry)
      wb.log(string.format("buying %s x%d for %d%s", item.name, count, item.price * count,
                           per and string.format(" (%.1f a tick per 10 c)", per * 10 / math.max(item.price, 1)) or ""))
      wb.buy(item.entry, count)
      return true
    end
  end
  -- At the counter with nothing here for the pet: its need rests half an hour.
  -- Only a visit made for food, at a vendor whose wares we know (not a smith
  -- seen for a repair: Muradin, #553 review).
  -- Said whether or not our own food was enough, so the count is honest
  -- (Thrall): five hunters bought their own food where nothing was sold for
  -- the pet and no line said so.
  if job.wanted and job.wanted.food and npc.tiers and pet_diet(obs) and pet_stock(obs) < PET_HIGH
     and not job.pet_bought and not has_pet_food(obs, npc) then
    local m2 = state()
    if not (type(m2.pet_rest) == "number" and obs.tick < m2.pet_rest) then
      m2.pet_rest = obs.tick + PET_REST
      wb.log("errands: nothing here the pet eats: its food waits half an hour")
    end
  end
  return false
end
M.buy_goods = buy                 -- for dev/brain-checks/one_drink_buyer.lua

-- Mends one piece at a time, the weapons first, so that a thin purse goes
-- where it counts. A refusal means the money ran out.
-- About what a piece costs to mend, to put the cheap ones first: the server
-- asks more for higher and better items, by the point of durability lost.
local function mending_price(item)
  local f = item_facts(item.entry)
  return (item.max_durability - item.durability) * ((f and f.item_level or 1) + 1), f and f.item_level
end

-- What that is in copper: measured on our own repairs, piece by piece, the purse before
-- against the purse once it is mended. Kept over a restart (k.errands.mending).
local function sound_rate(r)
  return type(r) == "table" and type(r.paid) == "number" and type(r.points) == "number" and r.paid > 0 and r.points > 0
end
local function mending_rate()
  local m = state()
  if not sound_rate(m.mending_paid) then
    m.mending_paid = nil
    if not m.mending_looked then
      m.mending_looked = true
      local k = wb.kept and wb.kept()
      local r = type(k) == "table" and type(k.errands) == "table" and k.errands.mending
      if sound_rate(r) then m.mending_paid = { paid = r.paid, points = r.points } end
    end
  end
  local r = m.mending_paid
  return r and r.paid / r.points
end
-- Copper it would cost to have all we wear mended now; 0 before our first repair.
function M.repair_estimate(obs)
  local rate, points = mending_rate(), 0
  if not rate then return 0 end
  for _, item in ipairs(obs.items or {}) do
    if item.worn and (item.max_durability or 0) > 0 and item.durability < item.max_durability then points = points + mending_price(item) end
  end
  return math.ceil(points * rate)
end
-- Copper for one full repair of all we wear, broken to whole; nil while our price or an item's level is not known.
function M.full_repair(obs)
  local rate, points = mending_rate(), 0
  if not rate then return nil end
  for _, item in ipairs(obs.items or {}) do
    if item.worn and (item.max_durability or 0) > 0 then
      local f = item_facts(item.entry)
      if not (f and f.item_level) then return nil end
      points = points + item.max_durability * (f.item_level + 1)
    end
  end
  return math.ceil(points * rate)
end
-- The piece asked for last is mended: what it cost, and what we would have guessed.
local function mending_paid(obs, job)
  local last, asked = obs.errands[1], job.mending
  if not (asked and asked.purse and last and last.kind == "repair" and (last.stage == "done" or last.stage == "unknown")) then return end
  local cost = asked.purse - obs.money
  local rate = mending_rate()
  local b = job.bill or { pieces = 0, paid = 0, guess = 0, unread = 0 }
  job.bill, asked.purse = b, nil
  -- The purse has not moved, no word came, or an item's level was not known: no measure of
  -- anything. Nor is the next one then, whose purse may pay for both (Muradin).
  local late, unseen = job.purse_late, last.stage ~= "done" or cost <= 0
  job.purse_late = unseen or nil
  if unseen or late or not asked.known then b.unread = b.unread + 1 return end
  b.pieces, b.paid = b.pieces + 1, b.paid + cost
  if rate and b.guess then b.guess = b.guess + asked.price * rate else b.guess = nil end
  local m = state()
  local r = m.mending_paid or { paid = 0, points = 0 }
  r.paid, r.points = r.paid + cost, r.points + asked.price
  m.mending_paid = r
end
-- One line for each visit to the smith.
local function mending_told(job)
  local b = job.bill
  if not b then return end
  job.bill = nil
  wb.log(string.format("mended %d pieces for %d copper, guessed %s%s", b.pieces, b.paid, b.pieces > 0 and b.guess and string.format("%.0f", b.guess) or "nothing yet",
                       b.unread > 0 and string.format("; %d more whose cost was not seen", b.unread) or ""))
  local m = habits()
  if b.paid > 0 then
    table.insert(m.bills, 1, b.paid)
    while #m.bills > BILLS do table.remove(m.bills) end
  end
  local r = m.mending_paid
  if not (r and wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.errands = type(k.errands) == "table" and k.errands or {}
  k.errands.mending = { paid = r.paid, points = r.points }
  k.errands.habits = { bills = m.bills, pressed = m.pressed }
  wb.keep(k)
end

M.told_for_check = mending_told      -- for dev/brain-checks/lesson_habits.lua

-- The weapon first, then what is broken, then what is worn, cheap before dear.
-- One piece too dear leaves the cheaper ones to be tried.
local function mend(obs, job, unit)
  local m = state()
  job.mended = job.mended or {}
  local last = obs.errands[1]
  mending_paid(obs, job)
  if job.mending and last and last.kind == "repair" and last.stage == "failed" and last.id ~= job.refused then
    job.refused = last.id
    if job.mending.arm then m.unpaid_arm = obs.money end
    job.too_dear = math.min(job.too_dear or math.huge, job.mending.price)
    m.unpaid, m.unpaid_at = obs.money, obs.tick
    job.mending = nil
  end
  local pick, rank, cost, known
  for _, item in ipairs(obs.items) do
    if item.worn and (item.max_durability or 0) > 0 and item.durability < item.max_durability and not job.mended[item.guid] then
      local price, level = mending_price(item)
      local arm = item.slot == (obs.class == 3 and 17 or 15)
      local r = (arm and 0 or item.durability <= 0 and 100000 or 200000) + price
      if price < (job.too_dear or math.huge) and (not pick or r < rank) then pick, rank, cost, known = item, r, price, level end
    end
  end
  if not pick then mending_told(job) return false end
  job.mended[pick.guid] = true
  job.mending = { price = cost, known = known ~= nil, purse = obs.money, arm = pick.slot == (obs.class == 3 and 17 or 15) }
  m.deaths = 0
  wb.repair(unit.guid, pick.guid)
  return true
end

M.mend = mend                       -- for dev/brain-checks/repair_estimate.lua

local function trade(obs, job, npc, unit, keep)
  local list = wb.vendor_items()
  if not list or list.npc ~= unit.guid or not job.listed then
    if not job.listed then
      job.listed = obs.tick
      local ok, why = wb.vendor(unit.guid)
      if not ok then wb.log(string.format("%s will not show his wares: %s", job.name or job.entry, why or "?")) end
    elseif obs.tick - job.listed > 24 then
      -- Once more before going: Dunhil, just home by hearthstone, stood by
      -- Bronk Steelrage in broken gear and left without a word or a repair.
      if not job.relisted then job.relisted, job.listed = true, nil return true end
      wb.log(string.format("no wares from %s", job.name or job.entry))
      npc.stock = {}
      return false
    end
    return true
  end
  -- The names and facts of the goods arrive a moment after the list.
  if obs.tick - job.listed < 6 then return true end
  local item = junk_item(obs, keep)
  if item and (job.sold or 0) < 60 then
    if job.selling == item.guid then
      job.again = (job.again or 0) + 1
      if job.again > 8 then return false end
      if job.again % 4 ~= 0 then return true end
    else job.again = 0 end
    job.selling, job.sold = item.guid, (job.sold or 0) + 1
    -- Said, so a sale just before taking the quest that wants it shows in the log.
    local f = item_facts(item.entry)
    if f and f.class == 12 then
      wb.log(string.format("selling quest item %s x%d (item %d): no quest in the log asks for it",
                           f.name or "?", item.count or 1, item.entry))
    end
    wb.sell(item.guid)
    return true
  end
  if npc.mends and not job.whole then
    if mend(obs, job, unit) then return true end
    job.whole = true
  end
  take_stock(obs, npc, list)
  return buy(obs, job, npc)
end


-- The family purse. A character too poor to mend its gear asks the others
-- (M.family, names of our own characters); one with plenty mails it money at
-- the next mailbox it knows, and says so; the poor one takes it at its own.
-- Elndan (warrior 17) and Elnbel (priest 16) had under a silver each, every
-- piece broken, and died again for it, while Elnhil carried 170 silver.
M.family = M.family or {}
local ASK, SENT, PAID = "purse:ask ", "purse:sent", "purse:paid "


local function now() return state().tick or 0 end

function M.heard(peer, text)
  local m = state()
  local p = post_state(m)
  if string.sub(text, 1, #ASK) == ASK then
    if p.asking then return end                       -- Poor ourselves (or our own ask).
    local copper = tonumber(string.sub(text, #ASK + 1))
    if copper and copper > 0 then p.owed[string.lower(peer)] = { copper = copper, at = now() } end
  elseif text == SENT then
    p.expect = now()
  elseif string.sub(text, 1, #PAID) == PAID then
    p.owed[string.lower(string.sub(text, #PAID + 1))] = nil     -- Another of us has paid it.
  end
end

local function nearest_box(obs, p, within)
  local best, least
  for _, b in pairs(p.boxes) do
    if b.map == obs.map then
      local d = travel.distance(obs, b)
      if d <= within and (not least or d < least) then best, least = b, d end
    end
  end
  return best
end

local function box_here(obs)
  for _, o in ipairs(obs.objects) do
    if o.type == MAILBOX and o.distance < 4 then return o end     -- The post answers within about 3 yd.
  end
end

-- Walk to the nearest known mailbox; true while going, the box when there.
local function to_box(obs, p, within)
  local b = nearest_box(obs, p, within)
  if not b then return nil end
  local here = box_here(obs)
  if here then if obs.moving then wb.stop() end return here end
  local near = false
  for _, o in ipairs(obs.objects) do
    if o.type == MAILBOX and o.distance < 25 then near = o break end
  end
  if near then if not obs.moving then wb.approach(near.guid, 2) end return true end
  local how = travel.to(obs, b, 3)
  if how == "stuck" or how == "there" then
    p.boxes[b.key] = nil                               -- Not there, or no way: forget it.
    keep_boxes(p)
    return nil
  end
  return true
end

-- True while busy with the post.
local function post(obs, m)
  if not (wb.mail_send and wb.mail_list and wb.mail and wb.mail_take) then return false end
  local p = post_state(m)
  -- Poor: every piece worn down and too little to mend it, or a repair refused.
  local arm, least = condition(obs)
  local poor = (m.unpaid or least < 0.3) and obs.money < obs.level * obs.level * 5
  p.asking = poor or nil
  if poor and #M.family > 0 and obs.tick - (p.asked or -1e9) > 6000 then
    p.asked = obs.tick
    local copper = obs.level * obs.level * 10
    for _, name in ipairs(M.family) do wb.tell(string.lower(name), ASK .. copper) end
    wb.log(string.format("asking the family for %d copper", copper))
  end
  if wb.mail_waiting and wb.mail_waiting() and poor then p.expect = p.expect or obs.tick end
  -- Owed to a poor one: send when a mailbox is near.
  for name, debt in pairs(p.owed) do
    if obs.tick - debt.at > 14400 or obs.tick < debt.at then p.owed[name] = nil
    -- One gift an hour from each giver: a long spiral cannot drain the rich one.
    elseif obs.money >= debt.copper + 30 + obs.level * obs.level * 20 + (M.put_by and M.put_by(obs) or 0) and obs.tick - (p.gave or -1e9) > 14400 then
      local box = to_box(obs, p, 300)
      if box == true then return true end
      if box then
        local ok, why = wb.mail_send(box.guid, name:sub(1, 1):upper() .. name:sub(2), "For repairs", "", debt.copper)
        wb.log(ok and string.format("sent %s %d copper", name, debt.copper) or ("cannot send: " .. tostring(why)))
        if ok then
          wb.tell(name, SENT)
          p.gave = obs.tick
          -- Everyone else drops the same debt, or the poor one is paid three times.
          for _, other in ipairs(M.family) do
            local key = string.lower(other)
            if key ~= name then wb.tell(key, PAID .. name) end
          end
        end
        p.owed[name] = nil
        return true
      end
    end
  end
  -- Money waiting for us: take it at a mailbox.
  if p.expect then
    if obs.tick - p.expect > 4800 or obs.tick < p.expect then p.expect, p.listed = nil, nil return false end
    local box = to_box(obs, p, 900)
    if box == true then return true end
    if not box then return false end
    if not p.listed then p.listed = obs.tick wb.mail_list(box.guid) return true end
    if obs.tick - p.listed < 12 then return true end
    for _, mail in ipairs(wb.mail() or {}) do
      if mail.type == 0 and (mail.money or 0) > 0 and (mail.cod or 0) == 0 and not (p.taken and p.taken[mail.id]) then
        p.taken = p.taken or {}
        p.taken[mail.id] = true
        wb.mail_take(box.guid, mail.id)
        wb.log(string.format("taking %d copper from the post", mail.money))
        -- Paid: no asking again for a day. Anything above the need, when two
        -- gifts crossed, is kept for the next repair.
        p.asked = obs.tick + 345600 - 6000
        p.listed = obs.tick - 8                        -- The next one after a moment.
        return true
      end
    end
    p.expect, p.listed = nil, nil
  end
  return false
end

-- Thrall's rule (24 Dec): after a death on an errand walk, no errand's way
-- passes within 150 yd of the place for 30 minutes, whichever the trader.
local ERRAND_DEATH_FOR, ERRAND_DEATH_NEAR = 7200, 150  -- half an hour of ticks; yards from the way

-- The place of an errand walk's death that a way (route points from here)
-- passes near, within the half hour; or nil.
function M.way_past_death(obs, points)
  for _, d in ipairs(state().way_deaths or {}) do
    if d.map == obs.map and obs.tick - d.tick < ERRAND_DEATH_FOR and travel.passes(obs, points, d.x, d.y, ERRAND_DEATH_NEAR) then
      return d
    end
  end
end

-- Sells what can go at a trader near by, and mends there: nothing else is
-- begun, and an errand under way is dropped for it (company.lua, before a
-- dungeon). True while at it. `places`: so many are to be free, where six are
-- too few for what is to go into the bags; spare quest items go until then.
function M.sell(obs, keep, reach, places)
  local m = state()
  if not making_room(obs, m) and m.job then
    wb.log("errand to " .. tostring(m.job.name or m.job.entry) .. " left for later: room for a dungeon first")
    m.job = nil
  end
  m.room, m.places = obs.tick, places
  return M.step(obs, keep, reach)
end

-- What a craft's lessons and goods may cost: the purse, less the repair.
-- (At the teacher we came over the sea for, what was put by for that lesson too.)
function trades.spare(obs)
  local m, job = state(), type(memory.trades) == "table" and memory.trades.job
  local come = type(job) == "table" and job.need == "learn" and type(m.far) == "table" and job.line == m.far.craft and math.min(away.price(m), obs.money) or 0
  return purse(obs, m) + come - M.repair_estimate(obs)
end
function trades.mending(obs) return M.repair_estimate(obs) end

-- The auction house for who has no policy of its own for it (trades.markets): what our recipes, quests and errands ask for
-- is bought, what we have no use for put up. Of 1,483 newcomers none had ever put up a thing; they held 2,225 copper bars,
-- which no vendor sells and no smith could buy (27 Dec).
function house(obs, m, keep)
  if not trades.markets or not obs.time or #(obs.party or {}) > 0 or obs.dead or obs.ghost then return false end
  if not m.housing and obs.tick % 40 ~= 0 then return false end
  local market, supply = include("market"), include("supply")
  local function go(o, place, within) local how = travel.to(o, place, within) return how == "planning" and "going" or how end
  local kept = obs.money - trades.spare(obs)
  local mats = type(memory.trades) == "table" and type(memory.trades.mats) == "table" and memory.trades.mats or {}
  market.news(obs)
  supply.want(obs, {})                                     -- orders that came to nothing are given up
  local stock = type(memory.trades) == "table" and type(memory.trades.stock) == "table" and memory.trades.stock or nil
  m.housing = include("stuff").step(obs, go, { stock = stock, money = trades.allowance(obs), spent = function(c, got) trades.spend(obs, c, got) end }) or
    supply.collect(obs, nil, go) or
    market.buy(obs, { mana = 0, heal = 0, keep = kept, share = 0.2, uses = function() return include("uses").list(obs, M.uses(obs)) end }, go) or
    market.stand(obs, { keep = kept, food = provision, better = function(entry) return M.betters(obs, entry, true) ~= nil end,
      junk = function(item)
        local f = item_facts(item.entry)
        -- Materials: ours only while a recipe of ours goes through them; ore is kept from vendors, not from here (mine.lua).
        if f and f.class == 7 and not trades.tool(item.entry) and not mats[item.entry] and supply.promised(item.entry) == 0 and not (keep and keep[item.entry]) then return true end
        return junk(obs, item, keep)
      end }, go) or nil
  return m.housing == true
end

-- In rags: by the hearthstone, where a mender stands nearer to our inn than the nearest one does to us; and where none is to
-- be had on foot. True when it was pressed.
local function stone_to_mender(obs, m, npc)
  local map, x, y
  if wb.home then map, x, y = wb.home() end
  if npc and not (map == obs.map and x) then return false end
  if npc then
    local here, there = travel.distance(obs, npc), math.huge
    for entry, n in pairs(m.npcs) do
      if n.mends and n.map == map and not n.camp and not out_of_reach(n) and not cooling(obs, entry) then
        there = math.min(there, math.sqrt((n.x - x) ^ 2 + (n.y - y) ^ 2))
      end
    end
    if there >= here then return false end
  end
  return travel.home(obs, "in rags, " .. (npc and "a mender by our inn" or "and no mender to walk to"))
end

local function run(obs, keep, reach)
  local m = state()
  restore_training(obs, m)
  if m.stoned then landed(obs, m) end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if travel.homing(obs) then return true end
  if waiting(obs) then return m.job ~= nil end
  if wear(obs) then return true end
  local job, room = m.job, making_room(obs, m)
  if job then away.waits(m, away_with) elseif (m.far or not in_rags(obs, m)) and away.step(obs, m, away_with, not room) then return true end
  if not job and not room and post(obs, m) then return true end
  if not job and not room and not in_rags(obs, m) and house(obs, m, keep) then return true end
  if not job then
    local rags = not room and in_rags(obs, m)
    if memory.trades and (memory.trades.job or memory.trades.making) and not room and not rags then return trades.step(obs, reach) end
    if obs.tick % 4 ~= 0 and not rags then return false end
    local wanted = needs(obs, keep)
    local npc = next(wanted) and choose(obs, wanted, reach)
    rags = rags and wanted.repair == "urgent"
    if rags and stone_to_mender(obs, m, npc) then return true end
    if rags and not npc then
      if not m.no_mender then m.no_mender = true wb.log("in rags: no mender to go to from here, and no hearthstone") end
      npc = choose(obs, (function() local w = {} for k, v in pairs(wanted) do if k ~= "repair" then w[k] = v end end return w end)(), reach)
      rags = false
    end
    -- Lessons overdue and no trainer near: a training trip (below).
    local trip
    if wanted.train and not (npc and npc.teaches) then
      local far, d = trip_trainer(obs, m)
      if far then npc, wanted, trip = far, { train = "trip" }, d end
    end
    if not npc then return not room and trades.step(obs, reach) end
    local why = {}
    for need, how in pairs(wanted) do
      if serves(obs, npc, need) then why[#why + 1] = need else wanted[need] = nil end
    end
    job = { entry = npc.entry, since = obs.tick, wanted = wanted, name = wb.creature_name(npc.entry), rags = rags and npc.mends or nil }
    if job.rags then
      m.no_mender = nil
      wb.log(string.format("in rags: to %s, %.0f yd", job.name or npc.entry, travel.distance(obs, npc)))
    end
    m.job = job
    if trip then
      job.trip = { at = obs.tick, level = m.trip_level, role = m.trip_for }
      m.trip_level, m.trip_for = obs.level, {}
      lacking(obs, m, m.trip_for)
      wb.log(string.format("training trip set out: %s, %.0f yd, level %d, money %d", job.name or npc.entry, trip, obs.level, obs.money))
    end
    wb.log("errand: " .. table.concat(why, ", ") .. " at " .. (job.name or npc.entry))
  end
  local npc = m.npcs[job.entry]
  if not npc or npc.map ~= obs.map then
    wb.log(string.format("errand to %s ended: %s", job.name or job.entry, npc and "another map" or "forgotten"))
    m.job = nil
    return false
  end
  -- Found in an enemy camp on the way: not a step further (Elnfay died twice
  -- more walking on to Defias Profiteer after seeing his camp).
  if npc.camp then return give_up(obs, job, "he stands in an enemy camp") end
  -- Sick or under half health: the trip waits, rest first (Thrall, 24 Dec:
  -- one in three trips met death on the way).
  if job.trip then
    if obs.health / math.max(obs.max_health or 1, 1) < 0.5 then return false end
    for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return false end end
  end
  if job.trip and obs.tick - job.since > TRIP_LONG then return give_up(obs, job, "timed out (40 minutes)") end
  -- (In rags as long as it takes: travel.to says when it gets no nearer.)
  if not job.trip and not job.rags and obs.tick - job.since > 1600 then return give_up(obs, job, "took too long") end
  local unit
  for _, u in ipairs(obs.units) do
    if u.entry == job.entry and not u.dead then unit = u break end
  end
  if not unit or unit.distance > 4.5 then
    -- Near as the crow flies may be a long way round, or up a lift: the route
    -- is looked at before setting out, and one that does not get there, or is
    -- far longer than it looked, is not worth it.
    -- A trip that flies is not judged by the ground between: Toltok's, Menethil to Ironforge, was dropped at once
    -- for "7370 yards on foot"; 19 of the residents' trips ended by that rule (to 26 Dec). Looked at again where it lands.
    if job.trip and not unit and not job.measured and travel.flies and travel.flies(obs, npc) then job.far_at = obs.tick end
    if not unit and not job.measured and wb.path and npc.z and
       not (job.far_at and obs.tick >= job.far_at and obs.tick - job.far_at < 120) then
      local route, why = wb.path(npc.x, npc.y, npc.z)
      if not route and why and string.find(why, "planning", 1, true) then return true end
      -- A route worked out before a flight is handed over after it, and starts
      -- where we took off: Mertok's trainer was dropped as "1927 yards short"
      -- as it landed in Ironforge (25 Dec). Asked once more.
      local first = route and #route.points > 1 and route.points[1]
      if first and not job.asked_anew and math.sqrt((first[1] - obs.x) ^ 2 + (first[2] - obs.y) ^ 2) > 100 then
        job.asked_anew = true
        return true
      end
      job.measured, job.asked_anew = true, nil
      local last = route and route.points[#route.points]
      local short = last and math.sqrt((last[1] - npc.x) ^ 2 + (last[2] - npc.y) ^ 2 + (last[3] - npc.z) ^ 2) or 0
      -- Far off, a way that ends short is the planner's search running out,
      -- not a wall: Elnsyn's rogue trainers, 3,300 yd off, "ended 430 yards
      -- short" (Thrall, 23 Dec). Walked on, and looked at again every half
      -- minute; judged once the trader is within FAR_PLAN yards.
      -- A trader above a lift, or below it: travel.to rides there. What follows
      -- judges the way on foot, which ends at the cliff. Three on the ground
      -- under Thunder Bluff dropped every trader up there and used their
      -- hearthstones (hw, 25 Dec).
      local lifted = route and route.partial and short > 10 and travel.distance(obs, npc) <= FAR_PLAN and travel.lift_leads and travel.lift_leads(obs, npc)
      if lifted then                                          -- nothing dropped, nothing judged
      elseif route and route.partial and short > 10 and travel.distance(obs, npc) > FAR_PLAN then
        job.measured, job.far_at = nil, obs.tick
      elseif route and route.partial and short > 10 then
        wb.log(string.format("errand to %s dropped: the way ends %.0f yards short", job.name or job.entry, short))
        finish(obs, job, 14400)                               -- An hour: a mountain does not move.
        if travel.cut_off(obs, npc) then return true end      -- Or we stand where no way leads anywhere.
        return homeward(obs, job)
      end
      if job.measured and not lifted then
      -- A lesson or a repair is worth as long a walk as it would be on a straight road.
      local worth = 0
      for need, how in pairs(job.wanted) do
        -- A training trip is worth its own reach: Elnzin's, 1,477 yd off, was
        -- dropped at "2386 yards on foot" by the usual 900 (aw, 24 Dec).
        if how == "trip" then worth = math.max(worth, TRIP_FAR)
        elseif how ~= "weak" then worth = math.max(worth, REACH[need]) end
      end
      -- A way past where we died at this level is not taken for an errand.
      -- An urgent errand goes past a place of one death all the same: dropping
      -- the near trader sent Elnbel (18, no food, bags full) to a farther one,
      -- and it died on the way there.
      local urgent = false
      for _, how in pairs(job.wanted) do if how == "urgent" then urgent = true end end
      local d = route and M.way_past_death(obs, route.points)
      -- In rags, and that place is where we stand: every way passes it, and none is safer (as travel.past_falls has it). Fixnus
      -- (35, 18 gold), risen where it had died, dropped eleven smiths in three seconds and stayed in rags (29 Dec, 10:42).
      if d and job.rags and (obs.x - d.x) ^ 2 + (obs.y - d.y) ^ 2 < ERRAND_DEATH_NEAR ^ 2 then
        wb.log(string.format("in rags, and an errand walk died here %.0f min ago: to %s all the same", (obs.tick - d.tick) / 240, job.name or job.entry))
        d = nil
      end
      if d then
        wb.log(string.format("errand to %s dropped: the way passes where an errand walk died %.0f min ago, %.0f %.0f",
                             job.name or job.entry, (obs.tick - d.tick) / 240, d.x, d.y))
        finish(obs, job, 2400)
        -- The next trader is tried; the errand waits once a second is refused
        -- the same way. An urgent one then goes home by hearthstone, to the
        -- town it is bound to.
        d.refused = (d.refused or 0) + 1
        if urgent and d.refused >= 2 and
           travel.home(obs, "no safe way to a trader from " .. string.format("%.0f %.0f", obs.x, obs.y)) then return true end
        return homeward(obs, job)
      end
      local fall = route and travel.past_falls and travel.past_falls(obs, route.points, urgent and 2 or 1)
      if fall then
        wb.log(string.format("errand to %s dropped: the way passes where we died, %.0f %.0f", job.name or job.entry, fall.x, fall.y))
        finish(obs, job, 2400)
        return homeward(obs, job)
      end
      -- Set down on the way, a trip is worth what can still be walked in its time: Menethil to Ironforge is 7,410 yd,
      -- and five of the residents' trips by there ended as they landed (Tirion, 27 Dec: Wyndan, for Plate Mail).
      if job.rags then worth = math.huge end
      if job.trip and job.trip.flew then worth = math.max(worth, (TRIP_LONG - (obs.tick - job.since)) * TRIP_PACE) end
      if route and route.length > math.max(travel.distance(obs, npc) * 2.5 + 150, worth) then
        wb.log(string.format("errand to %s dropped: %.0f yards on foot", job.name or job.entry, route.length))
        finish(obs, job, 2400)
        beside_too(obs, npc, route.length, worth)
        return homeward(obs, job)
      end
      end
    elseif not unit and not job.measured and not job.far_at then
      job.steps = obs.moving and (job.steps or 0) + 1 or 0
      if job.steps >= 4 then
        job.measured = true
        if not job.rags and (obs.move_remaining or 0) > travel.distance(obs, npc) * 2.5 + 150 then
          wb.log(string.format("errand to %s dropped: %.0f yards on foot", job.name or job.entry, obs.move_remaining))
          return not finish(obs, job, 2400)
        end
      end
    end
    local how = travel.to(obs, unit or npc, unit and 4 or 6)
    if how == "stuck" then return give_up(obs, job, "cannot get there") end
    if how == "there" and not unit then
      if not npc.met then m.npcs[job.entry], m.bad[job.entry] = nil, true end
      return give_up(obs, job, "nobody there")
    end
    if how == "there" then wb.approach(unit.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if npc.teaches and job.wanted.train then return take_lesson(obs, job, unit) end
  if (npc.sells or npc.mends) and trade(obs, job, npc, unit, keep) then return true end
  -- Done here. What this one could not give is not asked for again at once.
  local left = {}
  for need in pairs(job.wanted) do
    if need ~= "sell" and need ~= "repair" then
      m.cool[need] = obs.tick + 480
      -- Only when nothing of it was bought: three buys a visit may still leave
      -- a character a few short of enough.
      local got = job.bought and job.bought[need]
      if need == "drink" and not got and stock(obs, "drink") < select(2, drink_marks(obs)) then left[#left + 1] = "drink" end
      if need == "food" and not got and stock(obs, "food") < 4 then left[#left + 1] = "food" end
    end
  end
  if #left > 0 then wb.log(string.format("errand at %s done without %s", job.name or job.entry, table.concat(left, ", "))) end
  return finish(obs, job)
end

-- With nothing of all that on: what a prize ordered of us still wants is hunted, where we may walk far.
function M.step(obs, keep, reach)
  if run(obs, keep, reach) then return true end
  if not include("prize").order() or not trades.free(obs) then return false end
  return include("prize_hunt").step(obs, function(o, place, within) local how = travel.to(o, place, within) return how == "planning" and "going" or how end, trades.open)
end

-- ---------------------------------------------------------------- eating and drinking

local INN_NEAR, INN_WALK = 100, 400   -- rest by the inn when it is this near, walk there from this far
local PLAYERS_FOR = 1200              -- an enemy player seen this long ago (5 min) still counts

local function consuming(obs, wanted)
  for _, a in ipairs(obs.auras) do
    local s = not a.harmful and wb.spell(a.spell)
    for _, aura in ipairs(s and s.auras or {}) do
      if aura == wanted and (a.remaining or 0) > 0 and a.remaining <= 40 then return true end
    end
  end
  return false
end

-- How near a creature notices us, by the server's own rule (AzerothCore,
-- Creature::GetAggroRange): 20 yards at our level, one less for each level it
-- is below us, never under 5.
local function notice(obs, u) return math.max(5, 20 - (obs.level - u.level)) end

function M.rest(obs)
  local m = state()
  if obs.in_combat or obs.dead or obs.ghost then m.resting = nil return false end
  if class.slip and class.slip(obs) then return true end   -- hidden a moment ago: away first, then the meal
  local hp = obs.health / math.max(obs.max_health, 1)
  local mana = USES_MANA[obs.class] and obs.power_type == 0 and obs.power / math.max(obs.max_power, 1) or 1
  local r = m.resting
  local own = memory.genes or {}                     -- an heir's own numbers (genes.lua)
  if not r then
    -- One creature of our own level takes most of a bar: begin nothing on less.
    if hp >= (own.rest_hp or 0.8) and mana >= (own.rest_mana or 0.6) then return false end
    r = { since = obs.tick }
    m.resting = r
  end
  -- Rest by our inn when it is near and enemy players are about: residents
  -- killed by players while resting (53 in 17:51-20:15, 23 Dec) all ate where
  -- the fight ended, none within 100 yd of an inn (Tirion, between Southshore
  -- and Tarren Mill). Walked to (100-400 yd, two minutes at most) only with an
  -- enemy player seen in the last five minutes: on aw, with none about, every
  -- rest walked, 55 walks of 400 yd in two hours (Elnnus every 3-4 minutes).
  -- The rest's clock starts at the inn. One line per rest says which.
  if r.inn == nil then
    r.inn = false
    local hm, hx, hy, hz
    if wb.home then hm, hx, hy, hz = wb.home() end
    local d = hm == obs.map and hx and math.sqrt((obs.x - hx) ^ 2 + (obs.y - hy) ^ 2)
    local seen = m.players_seen and obs.tick >= m.players_seen and obs.tick - m.players_seen < PLAYERS_FOR and
                 (obs.tick - m.players_seen) / 4
    local failed = m.inn_failed and obs.tick >= m.inn_failed and obs.tick - m.inn_failed < 2400
    if d and d <= INN_NEAR then
      wb.log("rest: at inn")
    elseif d and d <= INN_WALK and seen and not failed then
      r.inn = { map = hm, x = hx, y = hy, z = hz or obs.z, until_tick = obs.tick + 480 }
      wb.log(string.format("rest: walk %.0f yd (players seen %.0f s ago)", d, seen))
    elseif seen then
      wb.log(string.format("rest: here (players seen %.0f s ago; inn %s)", seen,
                           failed and "not reached lately" or d and string.format("%.0f yd", d) or "not on this map"))
    else
      wb.log("rest: here (no players)")
    end
  end
  if r.inn then
    local how = obs.tick < r.inn.until_tick and travel.to(obs, r.inn, INN_NEAR - 40) or "late"
    if how == "going" or how == "planning" or how == "bend" then return true end
    if how ~= "there" then
      wb.log("resting where we stand: the inn " .. how)
      m.inn_failed = obs.tick                    -- not tried again for ten minutes
    end
    r.inn, r.since = false, obs.tick
  end
  -- Never ended below where the next would begin: an heir may rest later than we do.
  local full, filled = math.max(0.95, own.rest_hp or 0), math.max(0.9, own.rest_mana or 0)
  if (hp >= full and mana >= filled) or obs.tick - r.since > 240 then m.resting = nil return false end
  -- Not within reach of an enemy that could come or cast at us: Westfall's
  -- Defias Pillagers killed Elnbel and Elnfay resting at 71% and 76% health.
  -- Away from the nearest, three times at most; then rest where we stand.
  -- One further below us only from where it notices us: a level 42 ate two
  -- yards from a Shadowforge Digger of 35 and was dead in 17 s (26 Dec).
  -- Before the meal only: once eating, a low one close by would hide a strong
  -- one coming from further off (Muradin).
  if r.away and obs.tick < r.away then return true end
  local near
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and u.x and u.distance < (u.level >= obs.level - 4 and 35 or r.ate and 0 or notice(obs, u)) and
       (not near or u.distance < near.distance) then near = u end
  end
  -- Once eating, only for one that comes close: walking off spoils the meal
  -- (Elnmir rested 64% of a window among the Gnarlpine), but a wanderer
  -- arriving mid-meal kills (Dunnus died twice resting at 63-76% to Arcane
  -- Reavers on their rounds). The rest keeps its one clock.
  if near and r.ate and not (near.distance < 25 and near.level >= obs.level - 2) then near = nil end
  if near and (r.moves or 0) < 3 then
    r.moves = (r.moves or 0) + 1
    local dx, dy = obs.x - near.x, obs.y - near.y
    local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
    local go = 45 - d
    wb.move_to(obs.x + dx / d * go, obs.y + dy / d * go, obs.z)
    r.away = obs.tick + 24
    wb.log(string.format("%s away from %s (%.0f yd)", r.ate and "standing up and" or "resting", near.name or near.entry, near.distance))
    return true
  end
  if obs.moving then wb.stop() return true end
  if hp < 0.7 and mana > 0.4 and class.rest(obs) then return true end   -- a healer mends itself
  if obs.casting_spell then return true end
  local eat = hp < REST_EAT_BELOW or (r.food and hp < 0.95)
  local drink = mana < REST_DRINK_BELOW or (r.drink and mana < 0.9)
  for _, want in ipairs({ { "food", 84, eat }, { "drink", 85, drink } }) do
    local kind, aura, wanted = want[1], want[2], want[3]
    if wanted and not consuming(obs, aura) and not (r[kind] and obs.tick - r[kind] < 12) then
      for _, item in ipairs(obs.items) do
        if carried(item) and provision(item.entry) == kind and (item.required_level or 0) <= obs.level then
          r[kind], r.ate = obs.tick, true
          wb.use_item(item.guid)
          return true
        end
      end
    end
  end
  -- Nothing to eat: sit out only what makes the next fight unsafe.
  if not r.ate and hp >= math.max(0.85, own.rest_hp or 0) and mana >= math.max(0.7, own.rest_mana or 0) then m.resting = nil return false end
  return true
end

-- Brain input "errands" (alliance.lua): what is needed, and for each trader
-- within 1500 yd what he would serve and why not.
function M.explain(obs)
  local m = state()
  local wanted = needs(obs, {})
  local list = {}
  for need, how in pairs(wanted) do list[#list + 1] = need .. "=" .. how end
  wb.log(string.format("errands: money %d purse %d free %d drink %d food %d needs {%s} job %s",
    obs.money, purse(obs, m), obs.free_slots, stock(obs, "drink"), stock(obs, "food"),
    table.concat(list, " "), m.job and (m.job.name or m.job.entry) or "none"))
  for entry, npc in pairs(m.npcs) do
    if npc.map == obs.map and travel.distance(obs, npc) < 1500 then
      local serve = {}
      for need in pairs(wanted) do if serves(obs, npc, need) then serve[#serve + 1] = need end end
      local why = {}
      if npc.camp then why[#why + 1] = "camp" end
      if cooling(obs, entry) then why[#why + 1] = "cooling" end
      if out_of_reach(npc) then why[#why + 1] = "out of reach" end
      if M.closed and M.closed(obs, npc) then why[#why + 1] = "closed ground" end
      if npc.killed_on_way then why[#why + 1] = "killed on way " .. npc.killed_on_way end
      wb.log(string.format("errands: %s %.0f yd serves {%s}%s%s", wb.creature_name(entry) or entry,
        travel.distance(obs, npc), table.concat(serve, " "), #why > 0 and " not: " or "", table.concat(why, " ")))
    end
  end
end

return M
