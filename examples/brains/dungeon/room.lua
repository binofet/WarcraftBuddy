-- Room for a blue drop in the bags of a raid's five (camp.keep_all): nothing
-- of theirs is sold or thrown away on a run, so their bags fill, and full
-- bags passed on every drop. (Hoxdan's five, Stratholme, 2026-12-26 00:09 to
-- 00:47: the Righteous Orb and Balnazzar's two blues passed on by those with
-- one and two slots free, 200 drinks in the hunter's bags.)
--
-- Thrown away for a blue or better, one a second, until three slots are free
-- (Thrall, 2026-12-26): grey things, then drink beyond sixty, then white
-- things of little worth. Never what is worn, never what keep.lua keeps
-- (tokens, reagents, raid potions, quest things, keys), nor what a quest in
-- the log collects, nothing green or better.
local keep = include("keep")
local M = {}

local FREE = 3           -- slots a run goes on with
local DRINK = 60         -- drinks a raider keeps
local WORTH = 10000      -- a white stack that sells for more stays
local AFTER = 480        -- two minutes after the last such drop
local HOLD = 80          -- a roll waits twenty seconds for its facts or for room
-- White things by item class: weapons, armor, trade goods, odds and ends.
-- No food, no bag, no recipe, no other class's reagent.
local WHITE = { [2] = true, [4] = true, [7] = true, [15] = true }

-- The piece to go next and why, or nil. `drink(item)`: it restores mana.
function M.junk(obs, items, drink)
  local grey, spare, white, drinks
  local wanted = include("wanted").by_quests(obs)
  drinks = 0
  for _, item in ipairs(items) do
    if not item.worn and drink(item) then
      drinks = drinks + (item.count or 1)
      if not spare or (item.count or 1) < (spare.count or 1) then spare = item end
    end
  end
  local function worth(item) return (item.sell_price or 0) * (item.count or 1) end
  for _, item in ipairs(items) do
    if not item.worn and not drink(item) and not wanted[item.entry] and not keep.keep(obs, item) then
      local f = wb.item and wb.item(item.entry)
      if f and f.quality == 0 and f.class ~= 1 then
        if not grey or worth(item) < worth(grey) then grey = item end
      elseif f and f.quality == 1 and WHITE[f.class] and not item.use_spell and worth(item) > 0 and worth(item) <= WORTH then
        if not white or worth(item) < worth(white) then white = item end
      end
    end
  end
  if grey then return grey, "grey" end
  if spare and drinks - (spare.count or 1) >= DRINK then return spare, "drink beyond sixty" end
  if white then return white, "white, of little worth" end
  return nil
end

-- Each tick with three slots free or fewer: which rolls are passed on. A blue
-- or better is rolled for while a slot is free and waits for one while there
-- is none; what waits is out of memory.rolls until the next tick.
-- What we need ourselves (`needs(item)`, combat.wants) is rolled for whatever its colour
-- and however full the bags: won, it lies on the body until there is room, and that
-- is made. The last slot free is for such a piece: another blue waits for a second one.
-- (Uther, Stratholme, 2026-12-27 05:15: 29 of 35 with four slots free or fewer.)
function M.rolls(obs, items, drink, pass, needs)
  local list = memory.rolls or {}
  if type(memory.rolls_held) == "table" then
    for _, r in ipairs(memory.rolls_held) do list[#list + 1] = r end
  end
  memory.rolls_held = nil
  local go, held, free = {}, {}, obs.free_slots or 0
  for _, r in ipairs(list) do
    if type(r.at) ~= "number" or obs.tick < r.at then r.at = obs.tick end
    local f = wb.item and wb.item(r.item)
    local late = obs.tick - r.at > HOLD
    if f and needs and math.floor((tonumber(r.mask) or 0) / 2) % 2 == 1 and needs(obs, r.item) then   -- 2: need is on offer
      memory.loot_room_at = obs.tick
      free = free - 1 go[#go + 1] = r
    elseif f and (f.quality or 0) >= 3 then
      memory.loot_room_at = obs.tick
      if free > 1 then free = free - 1 go[#go + 1] = r
      elseif late then pass(r)
      else held[#held + 1] = r end
    elseif free >= FREE then go[#go + 1] = r
    elseif not f and not late then held[#held + 1] = r
    else pass(r) end
  end
  memory.rolls = go
  if #held > 0 then memory.rolls_held = held end
  local at = memory.loot_room_at
  if type(at) == "number" and (obs.tick < at or obs.tick - at > AFTER) then memory.loot_room_at = nil at = nil end
  if not at or (obs.free_slots or 0) >= FREE or not wb.destroy or obs.in_combat or obs.dead or obs.ghost or obs.tick % 4 ~= 0 or
     (wb.trade and wb.trade()) then return end
  local item, why = M.junk(obs, items, drink)
  if not item then return end
  wb.log(string.format("bags: %d %s thrown away for a better drop (%s)", item.count or 1, item.name or tostring(item.entry), why))
  wb.destroy(item.guid)
end

-- A dungeon's five, whose bags fill as well: with fewer than three slots free
-- they passed on every roll (Degzan 319 times, Ragtok 287, counted in both logs
-- on 2026-12-26 at 07:48), with a hundred of old conjured water in the bags.
-- Now a roll is passed on only when no slot is free for it, and while one
-- waits for its answer (ponder.lua), room is made, one stack a second:
-- conjured drink of a lower rank than a run's worth (`run`) of better we hold,
-- then a grey or white stack of what goes to the vendor anyway (WHITE), that
-- sells for less than what is offered.
function M.old(obs, items, drink, run, offered)
  local drinks, low, grey = {}, nil, nil
  local wanted = include("wanted").by_quests(obs)
  local function rank(item) return tonumber(item.required_level) or 0 end
  local function worth(item) return (item.sell_price or 0) * (item.count or 1) end
  for _, item in ipairs(items) do
    if not item.worn and drink(item) then drinks[#drinks + 1] = item end
  end
  for _, item in ipairs(drinks) do
    if item.sell_price == 0 and not wanted[item.entry] and not keep.keep(obs, item) then   -- conjured: known to sell for nothing
      local better = 0
      for _, d in ipairs(drinks) do
        if rank(d) > rank(item) and rank(d) <= (obs.level or 0) then better = better + (d.count or 1) end
      end
      if better >= run and (not low or rank(item) < rank(low) or (rank(item) == rank(low) and (item.count or 1) < (low.count or 1))) then low = item end
    end
  end
  if low then return low, "old water" end
  for _, item in ipairs(items) do
    if not item.worn and (item.quality or 9) <= 1 and not drink(item) and not wanted[item.entry] and not keep.keep(obs, item) and
       worth(item) < offered and (not grey or worth(item) < worth(grey)) then
      local f = item.quality == 1 and wb.item and wb.item(item.entry)
      if item.quality == 0 or f and WHITE[f.class] and not item.use_spell and item.inventory_type ~= 18 and worth(item) > 0 then grey = item end
    end
  end
  return grey, grey and "for the vendor, worth less" or nil
end

function M.five(obs, items, drink, run, pass)
  local due, later = memory.rolls or {}, type(memory.rolls_later) == "table" and memory.rolls_later or {}
  local waiting = #due + #later
  if waiting == 0 then return end
  local free, go = obs.free_slots or 0, {}
  for _, r in ipairs(due) do
    if free > 0 then free = free - 1 go[#go + 1] = r else pass(r) end
  end
  memory.rolls = go
  if (obs.free_slots or 0) >= waiting or not wb.destroy or obs.in_combat or obs.dead or obs.ghost or obs.tick % 4 ~= 0 or
     (wb.trade and wb.trade()) then return end
  local offered = 0
  for _, list in ipairs({ go, later }) do
    for _, r in ipairs(list) do
      local f = wb.item and wb.item(r.item)
      if f then offered = math.max(offered, f.sell_price or 0) end
    end
  end
  local item, why = M.old(obs, items, drink, run, offered)
  if not item then return end
  wb.log(string.format("bags: %d %s thrown away for what is rolled for (%s)", item.count or 1, item.name or tostring(item.entry), why))
  wb.destroy(item.guid)
end

-- A boss's body is ours to open and no slot is free: it stays closed, for good
-- (Azshir, dg4a, 2026-12-26 07:55:14, by two of the five). One slot is made;
-- what lies on him is not known yet, so the cheapest goes, whatever it sells for.
-- A raid's five gives one grey piece, the cheapest, and nothing else: what is white may be
-- cloth, food or a reagent of the raid's (Thrall, the owner's word, 2026-12-28).
function M.grey(obs, items, drink)
  local item, why = M.junk(obs, items, drink)
  if why == "grey" then return item, why end
end

function M.body(obs, items, drink, run, boss, raid)
  if obs.free_slots ~= 0 or not wb.destroy or obs.in_combat or obs.dead or obs.ghost or obs.tick % 4 ~= 0 or (wb.trade and wb.trade()) then return end
  for _, u in ipairs(obs.units or {}) do
    if u.dead and u.lootable and boss(u) then
      local item, why
      if raid then item, why = M.grey(obs, items, drink) else item, why = M.old(obs, items, drink, run, math.huge) end
      if item then
        wb.log(string.format("bags: %d %s thrown away to open %s (%s)", item.count or 1, item.name or tostring(item.entry), u.name or "a boss", why))
        wb.destroy(item.guid)
      end
      return
    end
  end
end

return M
