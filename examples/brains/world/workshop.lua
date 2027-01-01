-- The crafts, all by one code: what a craftsman makes of what it holds, what it lacks for more, and which craft one takes
-- up. (The owner, 27 Dec: "the entire profession set covered"; only alchemists existed.) No list of recipes or names:
-- wb.recipes() says what we can make, of what, and whether it still teaches us anything; the server says what else a
-- recipe wants (an anvil, a tool), and that is remembered, where the client does not say it (wb.recipe: place, tools).
--
--   local workshop = include("workshop")
--   workshop.step(obs)          -- true while something is made (trades.lua calls it, with no errand on)
--   workshop.lacks(obs)         -- { item, count } a vendor sells and the next piece wants, or nil
--   workshop.idle(line)         -- true when nothing we know of that craft teaches us much any more: back to a teacher
--   workshop.choose(obs, crafts, place_of)   -- the craft to take up, or nil. place_of(craft, far): a teacher, his distance
--   workshop.materials(obs, sells)   -- { [item] = true }: what our recipes go through; not for sale. sells: we offer what we
--                                  do not need, so cloth for bandages we have plenty of is left out
--
-- memory.workshop holds only plain values.
local M = {}

local ok, travel = pcall(include, "travel")                  -- by the full name from a policy outside world/ (stuff.lua)
if not ok or type(travel) ~= "table" then travel = include("world/travel") end
local protect = include("keep")
local found, prize = pcall(include, "prize")
if not found or type(prize) ~= "table" then prize = include("world/prize") end

-- The game's skill lines that make things. Primary ones take one of two places.
M.CRAFTS = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [197] = "Tailoring", [202] = "Engineering",
             [333] = "Enchanting", [755] = "Jewelcrafting", [773] = "Inscription", [129] = "First Aid" }
-- And what is taken up like a craft but only gathers (mine.lua), for those who work it to buy: of 173 alchemists and 165
-- scribes none but the artisans picked a plant (28 Dec).
M.FIELD = { [182] = "Herbalism" }
function M.title(line) return M.CRAFTS[line] or M.FIELD[line] end
-- The tool each wants in the bags from the first piece on. (Which recipe wants which the client does not say yet.)
M.TOOLS = { [164] = 5956, [202] = 5956, [755] = 20815, [773] = 39505 }
-- Tools a craftsman makes for itself, an enchanter's rods and an engineer's spanner: one is enough.
local SPANNER = 6219
M.ONCE = { [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true, [6219] = true }
local FITS = { [393] = { [165] = true }, [186] = { [164] = true, [202] = true, [755] = true }, [182] = { [171] = true, [773] = true } }     -- what one gathers, and who works it
local CREATE, ENCHANT, DISENCHANT, PROSPECT, MILL, FOCUS = 24, 53, 99, 127, 158, 8
local NO_FOCUS, NO_REAGENT = 102, 100                       -- the server's reasons (SpellCastResult)
local WAIT, MINUTE = 48, 240                                -- ticks a piece may take beyond its cast; ticks
local LOOK = 120                                            -- ticks between two looks at the bags with nothing to do
local NEAR = 300                                            -- yards to an anvil we have seen

local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local function store()
  local w = type(memory.workshop) == "table" and memory.workshop or {}
  memory.workshop = w
  for _, k in ipairs({ "no", "needs", "places", "put", "made", "refused", "bits" }) do w[k] = type(w[k]) == "table" and w[k] or {} end
  return w
end
local function name_of(entry) return wb.item_name and wb.item_name(entry) or "item " .. entry end
local function blocked(obs, list, key)
  local till = list[key]
  if till and (obs.tick >= till or till - obs.tick > 61 * MINUTE) then list[key] = nil return false end
  return till ~= nil
end

-- Our crafts by skill line: { value =, max = }. An alchemist at work (artisan.lua) brews by its own list.
local function skills()
  local out = {}
  local brewer = type(memory.artisan) == "table" and memory.artisan.on
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if M.CRAFTS[s.id] and not (brewer and s.id == 171) then out[s.id] = { value = s.value or 0, max = s.max or 0 } end
  end
  return out
end
M.skills = skills
-- What we have of any line, a gathering one too: { value =, max = } or nil.
function M.skill(line)
  for _, s in ipairs(wb.skills and wb.skills() or {}) do if s.id == line then return { value = s.value or 0, max = s.max or 0 } end end
end

local effects = {}
local function effect(spell)
  if effects[spell] == nil then
    local f = wb.spell and wb.spell(spell)
    effects[spell] = f and f.effects and f.effects[1] or false
  end
  return effects[spell]
end

-- What we know: the recipes of our crafts, by what they make too; and the spells that break things up.
local book, book_at, book_day
local function known(obs)
  local n = wb.spell_count and wb.spell_count() or 0
  if book and book_at == n and obs.tick >= book_day and obs.tick - book_day < LOOK then return book end
  book, book_at, book_day = { list = {}, by = {}, breaks = {}, places = {}, skills = skills() }, n, obs.tick
  if next(book.skills) == nil then return book end
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    local kind = book.skills[r.skill] and effect(r.spell)
    if kind == CREATE and r.makes or kind == ENCHANT then
      local one = { spell = r.spell, skill = r.skill, colour = r.colour, name = r.name, reagents = r.reagents or {}, makes = kind == CREATE and r.makes or nil,
                    told = r.tools ~= nil, place = r.place and r.place.id, tools = r.tools or {} }
      if one.told then book.told = true end
      if one.place then book.places[one.place] = true end
      book.list[#book.list + 1] = one
      local p = prize.order()
      if p and p.spell == one.spell then book.prize = one end
      if one.makes and not book.by[one.makes] then book.by[one.makes] = one end
    end
  end
  for _, s in ipairs((book.skills[333] or book.skills[755] or book.skills[773]) and wb.spellbook and wb.spellbook() or {}) do
    local kind = effect(s.id)
    if kind == DISENCHANT or kind == PROSPECT or kind == MILL then book.breaks[kind] = s.id end
  end
  return book
end

local function all(obs) if not obs.held then obs.held = wb.items and wb.items() or obs.items or {} end return obs.held end
local function asked_for(obs)
  local need = {}
  for _, q in ipairs(obs.quests or {}) do
    for _, o in ipairs(q.objectives or {}) do if o.kind == "item" then need[o.id] = true end end
  end
  return need
end
-- What may be used up: nothing worn, kept for a reason of its own (keep.lua) or asked for by a quest.
local function counts(obs)
  local n, need = {}, asked_for(obs)
  for _, i in ipairs(all(obs)) do
    if not i.worn and not need[i.entry] and not protect.keep(obs, i) then n[i.entry] = (n[i.entry] or 0) + (i.count or 1) end
  end
  return n
end

-- ---------------------------------------------------------------- what to make next

-- The worn piece an enchant goes on, by the word in its name: one that is bare, or that we put one on ourselves.
local TYPES = { Bracer = { [9] = true }, Chest = { [5] = true, [20] = true }, Cloak = { [16] = true }, Boots = { [8] = true }, Gloves = { [10] = true },
                Shield = { [14] = true }, Weapon = { [13] = true, [17] = true, [21] = true }, ["2H Weapon"] = { [17] = true } }
local function piece(obs, w, r)
  local word = string.match(r.name or "", "^Enchant (.-) %- ")
  local types = word and TYPES[word]
  for _, i in ipairs(types and all(obs) or {}) do
    if i.worn and types[i.inventory_type or 0] and ((i.enchant or 0) == 0 or w.put[i.guid]) then return i.guid end
  end
end

-- How many pieces a craft can still learn from before its next rank: a piece teaches one point at most.
function M.room(line)
  local s = skills()[line]
  return s and math.max(s.max - s.value, 0) or 0
end
local RANK = { orange = 1, yellow = 2, green = 3 }
-- What it costs us: what a vendor gives for the reagents, less what he gives for the piece.
local function loss(r)
  local sum = 0
  for _, g in ipairs(r.reagents) do local f = wb.item(g.item) sum = sum + (f and f.sell_price or 0) * g.count end
  local f = r.makes and wb.item(r.makes)
  return sum - (f and f.sell_price or 0)
end
-- One of its kind that sold for more than it costs, and of which none is left: made though it teaches nothing.
local function sells(r, have)
  local asks = type(memory.supply) == "table" and memory.supply.asks
  local was = r.makes and type(asks) == "table" and asks[tostring(r.makes)]
  local f = type(was) == "table" and not was.back and type(was.p) == "number" and wb.item(r.makes)
  return f and (have[r.makes] or 0) == 0 and was.p * 0.95 > loss(r) + (f.sell_price or 0) or false
end
-- Is the prize ordered of us made and with us? nil: none is ordered.
local function prize_made(obs)
  local p = prize.order()
  if not p then return nil end
  for _, i in ipairs(all(obs)) do if prize.mine(i) then return true end end
  return false
end
M.prized = prize_made
-- What is left for all else once the prize has its share: its reagents, or what those that are lacking are made of.
local function rest(obs, b, have)
  local p = prize.order()
  if not p or prize_made(obs) then return have end
  local left = {}
  for item, n in pairs(have) do left[item] = n end
  local function take(r, times, depth)
    for _, g in ipairs(r.reagents) do
      local n = g.count * times
      local got = math.min(left[g.item] or 0, n)
      if got > 0 then left[g.item] = left[g.item] - got end
      if n > got and depth > 0 and b.by[g.item] and b.by[g.item] ~= r then take(b.by[g.item], n - got, depth - 1) end
    end
  end
  if b.prize then take(b.prize, 1, 3)
  else for item, n in pairs(p.also) do if left[item] then left[item] = math.max(left[item] - n, 0) end end end
  return left
end
-- A bandage is for ourselves alone: whoever has begun a second stack of a kind has plenty, and winds more once they are used.
-- (29 Dec: some 33,000 linen wound since the 27th, two and three full stacks in many bags, and 154 linen left in the world
-- for 186 tailors.) The client does not tell how high a thing stacks; a second stack says that the first is full.
local FIRST_AID = 129
local function plenty(obs, r)
  if r.skill ~= FIRST_AID or not r.makes then return false end
  local stacks = 0
  for _, i in ipairs(all(obs)) do if i.entry == r.makes then stacks = stacks + 1 end end
  return stacks >= 2
end
local function goals(obs, b, have, made)
  local list = {}
  for _, r in ipairs(b.list) do
    local rank = not plenty(obs, r) and (r == b.prize and made == false and 0.5 or
                  M.ONCE[r.makes or 0] and 0 or      -- a tool before all that waits for it
                  RANK[r.colour or ""] or sells(r, have) and 4) or nil
    if rank and not (M.ONCE[r.makes or 0] and (have[r.makes] or 0) > 0) then list[#list + 1] = { r = r, rank = rank, loss = loss(r), prize = rank == 0.5 or nil } end
  end
  table.sort(list, function(x, y)
    if x.rank ~= y.rank then return x.rank < y.rank end
    if x.loss ~= y.loss then return x.loss < y.loss end
    return x.r.spell < y.r.spell
  end)
  return list
end
-- What is to be made first for r: itself, or a part of it we can make. nil: something is lacking.
local function first(r, have, by, depth)
  local part
  for _, g in ipairs(r.reagents) do
    if (have[g.item] or 0) < g.count then
      local p = depth > 0 and by[g.item]
      local q = p and p ~= r and first(p, have, by, depth - 1)
      if not q then return nil end
      part = part or q
    end
  end
  return part or r
end

-- A workplace: one in sight, by what the game says it is (wb.object: place) or its name, else where we saw one.
local ANVIL = 1
local function note(obs, w, b)
  for _, o in ipairs(obs.objects or {}) do
    if o.type == FOCUS and o.x then
      -- An older client knows the object but not that it is a workplace: only one that tells it of recipes is believed.
      local f = b.told and wb.object and o.entry and wb.object(o.entry)
      local id = f and f.place or not b.told and string.find(string.lower(o.name or ""), "anvil", 1, true) and ANVIL or nil
      if id and (b.places[id] or id == ANVIL and b.skills[164]) then
        local new = true
        for _, p in ipairs(w.places) do
          if type(p) == "table" and p.map == obs.map and (p.x - o.x) ^ 2 + (p.y - o.y) ^ 2 < 25 and (p.id or ANVIL) == id then new = false end
        end
        if new then
          table.insert(w.places, 1, { map = obs.map, x = o.x, y = o.y, z = o.z, id = id })
          if #w.places > 12 then table.remove(w.places) end
        end
      end
    end
  end
end
local function wanted_place(w, r)
  if r.told then return r.place end
  local n = w.needs[tostring(r.spell)]
  return (n == true or r.skill == 164 and n == nil) and ANVIL or nil
end
local function place_for(obs, w, id)
  local best, least
  for _, p in ipairs(w.places) do
    local d = type(p) == "table" and p.map == obs.map and (p.id or ANVIL) == id and travel.distance(obs, p)
    if d and d <= NEAR and not blocked(obs, w.refused, "at " .. math.floor(p.x) .. " " .. math.floor(p.y)) and (not least or d < least) then best, least = p, d end
  end
  return best
end
-- Its tools are in the bags, as far as the client says which.
local function tooled(obs, r)
  -- An older client does not say what a recipe needs; every enchantment needs a rod (24 of 24 tries refused in an hour, 27 Dec).
  if not r.told and not r.makes then
    local rod = false
    for _, i in ipairs(all(obs)) do rod = rod or i.entry ~= SPANNER and M.ONCE[i.entry] or false end
    if not rod then return false end
  end
  for _, t in ipairs(r.tools) do
    local has = false
    for _, i in ipairs(all(obs)) do
      local f = t.kind and wb.item(i.entry)
      if t.item == i.entry or f and f.tool_for and f.tool_for[t.kind] then has = true break end
    end
    if not has then return false end
  end
  return true
end

-- The skill a plant asks of who mills it, by its item level: the game's own steps. The client does not tell the skill, and
-- a beginner's first order was twenty Swiftthistle, which ask for 25 (27 Dec).
local STEPS = { { 42, 175 }, { 32, 125 }, { 22, 75 }, { 15, 25 }, { 0, 1 } }
function M.mills(entry)
  local f, s = wb.item(entry), skills()[773]
  if not f or not s then return false end
  for _, x in ipairs(STEPS) do if (f.item_level or 0) >= x[1] then return s.value >= x[2] end end
  return false
end

-- The grade of a plant, 1 the lowest, and of a pigment, which is that of the plants it is in: a common one is ten levels
-- above the grade below, a rare one comes of the same plants as the common one ten levels lower.
function M.grade(entry)
  local f = wb.item(entry)
  if not f then return nil end
  local level = f.item_level or 0
  if string.find(f.name or "", " Pigment$") then return math.floor(math.max(level - ((f.quality or 1) >= 2 and 10 or 0), 0) / 10) + 1 end
  for i, x in ipairs(STEPS) do if level >= x[1] then return #STEPS - i + 1 end end
end

-- And the skill to disenchant a piece, by its item level: the same for all 2,900 green ones of the published item table.
local PARTS = { { 130, 325 }, { 102, 275 }, { 61, 225 }, { 56, 200 }, { 51, 175 }, { 46, 150 }, { 41, 125 }, { 36, 100 }, { 31, 75 }, { 26, 50 }, { 21, 25 }, { 0, 1 } }
local function parts(f)
  local s = skills()[333]
  for _, x in ipairs(PARTS) do if (f.item_level or 0) >= x[1] then return s ~= nil and s.value >= x[2] end end
end

-- Something to break up for what is in it: gear nobody of us wears, five of a plant or an ore.
local function rubble(obs, w, b)
  local errands, need = include("errands"), asked_for(obs)
  for _, i in ipairs(all(obs)) do
    local f = not i.worn and not need[i.entry] and not protect.keep(obs, i) and not blocked(obs, w.refused, i.entry) and wb.item(i.entry)
    if f then
      if b.breaks[DISENCHANT] and i.quality == 2 and (f.class == 2 or f.class == 4) and parts(f) and errands.junk(obs, i) then return b.breaks[DISENCHANT], i, 1 end
      if b.breaks[MILL] and f.class == 7 and f.subclass == 9 and (i.count or 1) >= 5 and M.mills(i.entry) then return b.breaks[MILL], i, 5 end
      if b.breaks[PROSPECT] and f.class == 7 and f.subclass == 7 and (i.count or 1) >= 5 and string.find(f.name or "", " Ore$") then return b.breaks[PROSPECT], i, 5 end
    end
  end
end

-- The next piece: { r, target, place }, or what to break: { spell, item }. nil: nothing to be made of what we hold.
local function next_piece(obs, w, b, have)
  local made, left = prize_made(obs), rest(obs, b, have)
  for _, g in ipairs(goals(obs, b, have, made)) do
    local r = first(g.r, g.prize and have or left, b.by, 3)
    if r and not blocked(obs, w.no, tostring(r.spell)) and tooled(obs, r) then
      local target = not r.makes and piece(obs, w, r) or nil
      local id = wanted_place(w, r)
      local place = id and place_for(obs, w, id) or nil
      if (r.makes or target) and (place or not id) then return { r = r, target = target, place = place, prize = g.prize and r == g.r } end
    end
  end
  if next(b.breaks) then
    local spell, item = rubble(obs, w, b)
    if spell then return { spell = spell, item = item } end
  end
end

-- What a vendor sells and the next piece wants, all else being in the bags or his too: { item, count }.
-- For no more than `money` in all: whole pieces, so that the first of its parts does not take what the others cost.
function M.lacks(obs, money)
  local w, b = store(), known(obs)
  if #b.list == 0 or not wb.sellers then return nil end
  local all_we_have = counts(obs)
  local left = rest(obs, b, all_we_have)
  for _, g in ipairs(goals(obs, b, all_we_have, prize_made(obs))) do
    local r, item, count = g.r, nil, nil
    local have = g.prize and all_we_have or left
    if g.rank <= 2 and not blocked(obs, w.no, tostring(r.spell)) and (r.makes or piece(obs, w, r)) and tooled(obs, r) then
      -- For as many as the rest of it is there for.
      local pieces = (g.prize or M.ONCE[r.makes or 0]) and 1 or math.max(M.room(r.skill), 1)
      for _, x in ipairs(r.reagents) do
        if (have[x.item] or 0) >= x.count then pieces = math.min(pieces, math.floor(have[x.item] / x.count)) end
      end
      local cost = 0
      for _, x in ipairs(r.reagents) do
        if (have[x.item] or 0) < x.count then cost = cost + (wb.item(x.item) and wb.item(x.item).buy_price or 0) * x.count end
      end
      if cost > 0 then pieces = math.min(pieces, math.floor(money / cost)) end
      if pieces > 0 then for _, x in ipairs(r.reagents) do
        if (have[x.item] or 0) < x.count then
          if #(wb.sellers(x.item, 1) or {}) == 0 then item = nil break end
          item, count = item or x.item, count or x.count * pieces - (have[x.item] or 0)
        end
      end end
      if item and count > 0 then return { item = item, count = count } end
    end
  end
end

function M.barred(obs, entry) return blocked(obs, store().refused, entry) end
-- What the pieces that teach us still want and no vendor sells: { { item =, each = for one piece, count = to the next rank } },
-- the best piece first, prize = true for the one ordered of us (prize.lua) and learnt; { herb = grade, count = } for a scribe that lacks pigment (M.grade).
function M.missing(obs)
  local b, out, seen = known(obs), {}, {}
  local all_we_have = counts(obs)
  local left, made = rest(obs, b, all_we_have), prize_made(obs)
  for _, g in ipairs(goals(obs, b, all_we_have, made)) do
    local r = g.r
    local have = g.prize and all_we_have or left
    if g.rank <= 2 and (r.makes or piece(obs, store(), r)) and tooled(obs, r) then
      local pieces = (g.prize or M.ONCE[r.makes or 0]) and 1 or math.max(M.room(r.skill), 1)
      local mine = {}                                     -- of one thing for the piece and for its parts: both together
      local function add(x, times, depth)
        for _, q in ipairs(x.reagents) do
          local n = q.count * times
          local part = b.by[q.item]
          mine[q.item] = (mine[q.item] or 0) + n
          local row = seen[q.item]
          if type(row) == "table" and row.of == r then
            row.each, row.count = row.each + n, row.count + n * pieces
          elseif (have[q.item] or 0) < mine[q.item] and not seen[q.item] and #(wb.sellers and wb.sellers(q.item, 1) or {}) == 0 then
            if part and part ~= r and depth > 0 then add(part, n, depth - 1)
            else
              local all_of = mine[q.item]
              out[#out + 1] = { item = q.item, each = all_of, count = all_of * pieces - (have[q.item] or 0), of = r, prize = g.prize }
              seen[q.item] = out[#out]
            end
          end
        end
      end
      add(r, 1, 2)
    end
  end
  -- Which plants: those the lacking pigment is in. By the lowest kind alone a scribe past 75 bought nothing but Peacebloom.
  if b.breaks[MILL] then
    local grades, any = {}, #out > 0
    for i = 1, #out do
      local f = wb.item(out[i].item)
      local grade = f and string.find(f.name or "", " Pigment$") and M.grade(out[i].item)
      if grade and not grades[grade] then grades[grade] = true out[#out + 1] = { herb = grade, count = 20 } end
    end
    if any and next(grades) == nil then out[#out + 1] = { herb = true, count = 20 } end
  end
  -- For a prize not learnt yet: what it will take, laid by meanwhile.
  local p = prize.order()
  for item, n in pairs(p and not b.prize and not made and p.also or {}) do
    if (all_we_have[item] or 0) < n and not seen[item] then out[#out + 1] = { item = item, each = 1, count = n - (all_we_have[item] or 0) } end
  end
  return out
end

-- What our recipes go through, their parts too: kept from the vendor and the auction house while it teaches us.
function M.materials(obs, sells_rest)
  local b, out = known(obs), {}
  local function add(r, depth)
    for _, g in ipairs(r.reagents) do
      if not out[g.item] then
        out[g.item] = true
        if depth > 0 and b.by[g.item] then add(b.by[g.item], depth - 1) end
      end
    end
  end
  for _, r in ipairs(b.list) do if RANK[r.colour or ""] and not (sells_rest and plenty(obs, r)) then add(r, 2) end end
  -- What a prize not learnt yet will take was laid by for it: not for the next buyer.
  local p = prize.order()
  if p and not prize_made(obs) then for item in pairs(p.also or {}) do out[item] = true end end
  -- A scribe's plants are in no recipe: they were sold on to the next scribe the minute they came (27 Dec).
  if b.breaks[MILL] then
    for _, i in ipairs(all(obs)) do
      local f = not i.worn and not out[i.entry] and wb.item(i.entry)
      if f and f.class == 7 and f.subclass == 9 and M.mills(i.entry) then out[i.entry] = true end
    end
  end
  return out
end
-- { ["entry"] = true }: what came of things we broke up.
function M.bits() return store().bits end

-- At its ceiling: nothing teaches us more before the next rank.
function M.full(line) local f = M.skill(line) return f ~= nil and f.max > 0 and f.value >= f.max end
-- Nothing left of a craft that is sure to teach us (orange).
function M.slow(line)
  if not book or not book.skills[line] then return false end
  for _, r in ipairs(book.list) do if r.skill == line and r.colour == "orange" then return false end end
  return true
end
-- The prize ordered of us is all that is lacking: skilled enough for it, and not learnt. A jeweler with 42 of the 30 it
-- asks for, and both its stones, never went to the teacher: an old pattern still taught something (29 Dec).
function M.owes(line)
  local p = prize.order()
  if not p or p.line ~= line or not p.asks or not book or not book.skills[line] or book.prize then return nil end
  return book.skills[line].value >= p.asks and p.spell or nil
end
function M.knows(spell)
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do if r.spell == spell then return true end end      -- (the book is older than the lesson)
  return false
end
-- Within the first rank of it, whose ceiling is 75, and not yet at that.
function M.novice(line)
  local f = M.skill(line)
  return f ~= nil and f.max > 0 and f.max <= 75 and f.value < f.max
end
function M.idle(line)
  if M.FIELD[line] then return M.full(line) end
  local b = book
  local s = b and b.skills[line]
  if not s then return false end
  if s.value >= s.max then return true end
  for _, r in ipairs(b.list) do if r.skill == line and (r.colour == "orange" or r.colour == "yellow") then return false end end
  return true
end

-- ---------------------------------------------------------------- making it

local function fit(obs)
  if obs.in_combat or obs.dead or obs.ghost or #(obs.party or {}) > 0 or (obs.free_slots or 0) < 1 then return false end
  if wb.map_kind and (wb.map_kind(obs.map) or "world") ~= "world" then return false end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and ((u.distance or 99) < 20 or u.targeting_me) then return false end
  end
  return true
end

-- The stream's camera is told of a row long enough for it to come (wb.show, for a client that has it).
local COMES, EACH = 10, 3                                   -- pieces; seconds one takes
local function show(w, r, have)
  local n = 600 / EACH
  for _, g in ipairs(r.reagents) do n = math.min(n, math.floor((have[g.item] or 0) / math.max(g.count, 1))) end
  if n >= COMES and not w.shown and rawget(wb, "show") then w.shown = true wb.show("crafting", n * EACH) end
end

local function told(obs, w)
  local row = w.row
  if w.shown then w.shown = nil if rawget(wb, "show") then wb.show() end end
  if row and row.n > 0 then
    local s = skills()[row.skill]
    wb.log(string.format("craft: made %d %s, %s %d of %d", row.n, row.name, M.CRAFTS[row.skill] or "?", s and s.value or 0, s and s.max or 0))
  end
  w.row = nil
end

-- What became of the piece under way: true while it is waited for.
local function waited(obs, w)
  local at = w.at
  if not at then return false end
  local n = 0
  for _, i in ipairs(all(obs)) do if (at.guid and i.guid == at.guid or not at.guid and i.entry == at.watch) and not i.worn then n = n + (i.count or 1) end end
  local done = at.up and n > at.had or not at.up and n < at.had
  local l = obs.loot
  if at.breaks and done and l and (l.stage == "opening" or l.stage == "taking") and obs.tick - at.tick < 60 then return true end
  if done then
    if at.breaks and type(at.before) == "table" then         -- what came of it is ours to work, however full the bags
      local now = {}
      for _, i in ipairs(all(obs)) do now[i.entry] = (now[i.entry] or 0) + (i.count or 1) end
      for entry, c in pairs(now) do if c > (at.before[entry] or 0) then w.bits[tostring(entry)] = true end end
    end
    w.at, w.fails = nil, 0
    if not w.row or w.row.name ~= at.name then local on = w.shown w.shown = nil told(obs, w) w.shown = on w.row = { name = at.name, skill = at.skill, n = 0 } end
    w.row.n = w.row.n + (at.up and n - at.had or 1)
    if M.ONCE[at.watch or 0] and at.up then w.no = {} end      -- a new tool: what waited for it is tried again
    if at.on then w.put[at.on] = true end
    if at.prize then w.prize_at = nil prize.tell(obs, (skills()[at.skill] or {}).value or 0, true) wb.log("prize: " .. (wb.name or "we") .. " has made it: " .. at.name) end
    if not w.made[tostring(at.skill)] then
      w.made[tostring(at.skill)] = true
      wb.log(string.format("craft: the first piece in %s: %s", M.CRAFTS[at.skill] or "?", at.name))
    end
    return false
  end
  local p = (obs.presses or {})[1]
  local failed = p and p.spell == at.spell and p.id ~= at.press and p.stage == "failed" and p
  if not failed then
    if obs.casting_spell == at.spell or obs.tick >= at.tick and obs.tick - at.tick < WAIT then return true end
  end
  w.at, w.fails = nil, (w.fails or 0) + 1
  local why = failed and failed.reason or 0
  if at.breaks then w.refused[at.entry] = obs.tick + 60 * MINUTE
  elseif why == NO_FOCUS then
    if at.where then w.refused[at.where] = obs.tick + 60 * MINUTE end      -- not there, whatever its name says
    w.needs[at.key], w.fails = true, 0
  elseif failed and why ~= NO_REAGENT and not failed.interrupted or w.fails >= 3 then w.no[at.key], w.fails = obs.tick + 30 * MINUTE, 0 end
  wb.log(string.format("craft: no %s: %s", at.name, failed and "the server's reason " .. why or "no answer"))
  return false
end

function M.step(obs)
  local w = store()
  local busy = w.at ~= nil or w.row ~= nil
  if not busy and w.looked and obs.tick >= w.looked and obs.tick - w.looked < LOOK then return false end
  local b = known(obs)
  if next(b.skills) == nil then w.looked = obs.tick return false end
  note(obs, w, b)
  if not fit(obs) then told(obs, w) w.at = nil return false end
  if waited(obs, w) then return true end
  w.looked = obs.tick
  local have = counts(obs)
  local p = prize.order()
  if p then prize.tell(obs, b.skills[p.line] and b.skills[p.line].value or 0, prize_made(obs)) end
  local job = next_piece(obs, w, b, have)
  if not job then told(obs, w) return false end
  if job.place and travel.distance(obs, job.place) > 5 then
    local key = "at " .. math.floor(job.place.x) .. " " .. math.floor(job.place.y)
    local how = travel.to(obs, job.place, 4)
    if how == "stuck" then w.refused[key] = obs.tick + 60 * MINUTE return false end
    if how ~= "there" then w.row = w.row or { name = "", skill = job.r.skill, n = 0 } return true end
  end
  if obs.moving then wb.stop() w.row = w.row or { name = "", skill = job.r and job.r.skill or 0, n = 0 } return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if include("artisan_work").in_form(obs, w) then return true end
  local press = (obs.presses or {})[1]
  local at = { tick = obs.tick, press = press and press.id or nil }
  -- The making of a prize is worth seeing: the cameras are told, and have a minute to come (Thrall, 28 Dec).
  if job.prize then
    if not w.prize_at or obs.tick < w.prize_at or obs.tick - w.prize_at > 10 * MINUTE then
      w.prize_at, w.shown = obs.tick, true
      if rawget(wb, "show") then wb.show("crafting", 120) end
      wb.log("prize: all is ready for " .. (job.r.name or name_of(job.r.makes)) .. ": made in a minute")
    end
    if obs.tick - w.prize_at < MINUTE then w.row = w.row or { name = "", skill = job.r.skill, n = 0 } return true end
  end
  if job.item then
    local i = job.item
    at.spell, at.guid, at.entry, at.had, at.breaks, at.name = job.spell, i.guid, i.entry, i.count or 1, true, "bits of " .. name_of(i.entry)
    at.skill = effect(job.spell) == DISENCHANT and 333 or effect(job.spell) == MILL and 773 or 755
    w.at = at
    at.before = {}
    for _, x in ipairs(all(obs)) do at.before[x.entry] = (at.before[x.entry] or 0) + (x.count or 1) end
    wb.cast(job.spell, i.guid)
    -- The bits come unasked, and the client takes them only while it waits for that very thing: said with the cast, for
    -- errands.lua asks nobody while we cast. Said after it, it was too late: the window stayed open, and the next corpse
    -- we looted closed it, five plants and their pigment gone (27 Dec: 34 of 35 tries).
    wb.loot(i.guid)
    return true
  end
  local r = job.r
  at.spell, at.key, at.skill, at.name, at.on = r.spell, tostring(r.spell), r.skill, r.name or name_of(r.makes or 0), job.target
  at.prize = job.prize or nil
  at.up, at.watch = r.makes ~= nil, r.makes or r.reagents[1] and r.reagents[1].item
  at.where = job.place and "at " .. math.floor(job.place.x) .. " " .. math.floor(job.place.y) or nil
  at.had = 0
  for _, i in ipairs(all(obs)) do if i.entry == at.watch and not i.worn then at.had = at.had + (i.count or 1) end end
  w.at = at
  show(w, r, have)
  if job.target then wb.cast(r.spell, job.target) else wb.cast(r.spell) end
  return true
end

-- ---------------------------------------------------------------- which craft to take up

local function side(obs) return ALLIANCE[obs.race or 0] and "alliance" or "horde" end
local function board(line, obs) return "trade" .. line .. side(obs) end
-- Each who has a craft stands on its board; how many do is all that is read of it.
local hung
function M.sign(obs)
  if hung or not wb.post then return end
  hung = true
  for line in pairs(skills()) do wb.post(board(line, obs), { skill = line }) end
  for line in pairs(M.FIELD) do if M.skill(line) then wb.post(board(line, obs), { skill = line }) end end
end
local function few(obs, line) return #(wb.posters and wb.posters(board(line, obs)) or {}) end
function M.signed(obs, line) if wb.post then wb.post(board(line, obs), { skill = line }) end end

-- What our class wears, by what it has learnt to wear.
local function wears(knows)
  if knows("Plate Mail") or knows("Mail") then return 164 end
  return knows("Leather") and 165 or 197
end
-- The craft that fits what we gather and wear, and that few of our side have: each of the two counts as much as the craft
-- itself, and all of it is shared by those who have it already. One that has no more than its even share of our craftsmen
-- is worth the whole way to a teacher; another only one near by.
function M.choose(obs, crafts, place_of, knows, far)
  local gathers, best = {}, nil
  for _, s in ipairs(wb.skills and wb.skills() or {}) do for line in pairs(FITS[s.id] or {}) do gathers[line] = true end end
  local worn = wears(knows)
  local n_of, all_of, kinds = {}, 0, 0
  for line in pairs(M.CRAFTS) do
    if line ~= 129 then n_of[line] = few(obs, line) all_of, kinds = all_of + n_of[line], kinds + 1 end
  end
  for line in pairs(M.FIELD) do n_of[line] = few(obs, line) all_of, kinds = all_of + n_of[line], kinds + 1 end
  for _, craft in ipairs(crafts) do
    local n = n_of[craft.line]
    local d = place_of(craft, n <= all_of / kinds and far or nil)
    local good = d and (1 + (gathers[craft.line] and 1 or 0) + (worn == craft.line and 1 or 0)) / (1 + n)
    if good and (not best or good > best.good or good == best.good and d < best.d) then best = { craft = craft, good = good, d = d, n = n } end
  end
  if best then wb.log(string.format("trade: %s it shall be: %d of our side have it, a teacher %.0f yd off", M.title(best.craft.line), best.n, best.d)) end
  return best and best.craft
end

return M
