-- What a character never gives away, whatever rule asks: the one list every
-- rule that sells, mails, trades, auctions, uses up or destroys a thing asks first
-- (Thrall, 24 Dec; for the raiders who gather and craft between raids).
--
--   local keep = include("keep")
--   if keep.keep(obs, item) then ... leave it ... end      -- item: a held thing, or { entry = n }
--   local kept, why = keep.keep(obs, item)                 -- why: a word for the log
--
-- Kept:
--   what is worn                                   (item.worn)
--   a second gear set                              (keep.set, a hook: the raid policy knows its pieces)
--   a piece made to order as a prize               (keep.prize, a hook: world/prize.lua)
--   arrows, bullets, quivers and ammo pouches      (item classes 6 and 11)
--   flasks, and potions and elixirs from level 45  (the raid's own)
--   the reagents of our class                      (REAGENTS, by class id)
--   conjured food, water, gems and stones          (they cannot be sold or mailed anyway)
--   raid tokens                                    (Hearts of Hakkar, Bijous, Coins, Primal Hakkari pieces)
--   quest items and keys                           (item classes 12 and 13: attunements, instance keys)
--   bandages                                       (the raid's own)
--   what only some classes may use, ours among them  (poisons, class tokens)
--   the formula for Minor Beastslayer              (wanted by our enchanters)
--   anything epic or better
--   a fishing pole, and the weapon it took the place of  (fishing.lua)
--   what opens a way though it can be worn         (OPENS: the Seal of Ascension; and nobody wears it as a ring)
-- A thing the client knows nothing about is kept too: what cannot be judged is not given away.
--
-- It holds no memory of its own (it reads which weapon the fishing pole took the place of), includes nothing and presses nothing.
local M = {}

-- function(obs, item) -> true for a piece of a second gear set. Set by the policy that knows the set.
M.set = nil
-- function(item) -> true for a piece made to order as a prize. Set by world/prize.lua; it is not worn either.
M.prize = nil

-- A ring by its kind, a key by its use: the Seal of Ascension, for the way up in Blackrock Spire. By the gear
-- score it beats a ring for resistance alone, so seven of eight tanks would have worn it (27 Dec).
M.OPENS = { [12344] = true }

-- By class id. Other files may read it (raid/buffs.lua and classes/warlock.lua hold parts of it today).
M.REAGENTS = {
  [2] = { 21177, 17033 },                                   -- paladin: Symbol of Kings, Symbol of Divinity
  [4] = { 5140, 5530 },                                     -- rogue: Flash Powder, Blinding Powder
  [5] = { 17028, 17029, 44615, 17056 },                     -- priest: Holy, Sacred and Devout Candle, Light Feather
  [7] = { 17030 },                                          -- shaman: Ankh
  [8] = { 17020, 17031, 17032, 17056 },                     -- mage: Arcane Powder, Rune of Teleportation, Rune of Portals, Light Feather
  [9] = { 6265, 5565, 16583 },                              -- warlock: Soul Shard, Infernal Stone, Demonic Figurine
  [11] = { 17021, 17026, 17034, 17035, 17036, 17037, 17038, 22147, 44614 },   -- druid: Wild Berries, Wild Thornroot, the seeds
}
local reagent = {}
for class, list in pairs(M.REAGENTS) do reagent[class] = {} for _, e in ipairs(list) do reagent[class][e] = true end end

-- Conjured water (the makes of water.lua's CONJURE table), food, mana gems, Healthstones, and a warlock's
-- Soulstones, Firestones and Spellstones (checked by Jaina against the item table, 24 Dec).
local CONJURED = {}
for _, e in ipairs({ 5350, 2288, 2136, 3772, 8077, 8078, 8079, 30703, 22018,
                    5349, 1113, 1114, 1487, 8075, 8076, 22895, 22019, 34062, 43518, 43523,
                    5514, 5513, 8007, 8008, 22044, 33312,
                    5512, 5511, 5509, 5510, 9421, 22103, 22104, 22105,
                    5232, 16892, 16893, 16895, 16896, 22116, 36895, 40773 }) do CONJURED[e] = true end
for _, range in ipairs({ { 19004, 19013 }, { 36889, 36894 }, { 41169, 41174 }, { 41191, 41196 } }) do
  for e = range[1], range[2] do CONJURED[e] = true end
end

-- Zul'Gurub: Heart of Hakkar; Coins 19698-19706; Bijous 19707-19715; Primal Hakkari pieces 19716-19724.
local function token(entry) return entry == 19802 or entry >= 19698 and entry <= 19724 end

local CONSUMABLE, PROJECTILE, QUIVER, QUEST, KEY = 0, 6, 11, 12, 13
local FLASK, POTION, ELIXIR, BANDAGE = 3, 1, 2, 7
local ALL_CLASSES = 1535                 -- the mask of every class; -1 and 0 mean no limit too

-- Bit (class - 1) of a thing's `classes`, where that is a real limit.
local function ours_only(f, class)
  local mask = f.classes or 0
  if not class or mask <= 0 or mask >= ALL_CLASSES then return false end
  return math.floor(mask / 2 ^ (class - 1)) % 2 == 1
end
local RAID_LEVEL = 45

-- A fishing pole, or the weapon that waits in the bags while the pole is in hand. Merbel and Barmir sold the pole they
-- had just bought to the same trader and bought it again, 60 and 68 times (26 Dec).
function M.fishing(item, facts)
  if facts and facts.class == 2 and facts.subclass == 20 then return true end
  local s = memory and memory.fishing
  return type(s) == "table" and item.guid ~= nil and (item.guid == s.hand or item.guid == s.off)
end

function M.keep(obs, item)
  if type(item) == "number" then item = { entry = item } end
  if not item or not item.entry then return true, "unknown" end
  if item.worn then return true, "worn" end
  if M.set and M.set(obs, item) then return true, "gear set" end
  if M.prize and M.prize(item) then return true, "a prize" end
  local entry = item.entry
  if token(entry) then return true, "raid token" end
  if M.OPENS[entry] then return true, "opens a way" end
  if CONJURED[entry] then return true, "conjured" end
  if entry == 6348 then return true, "wanted by our enchanters" end      -- Formula: Enchant Weapon - Minor Beastslayer (the owner named it)
  local mine = obs and obs.class and reagent[obs.class]
  if mine and mine[entry] then return true, "reagent" end
  -- The client's facts; where it has none, those the held thing carries itself.
  local f = wb.item and wb.item(entry) or item.quality ~= nil and item
  if not f then return true, "unknown" end
  if M.fishing(item, f) then return true, "fishing" end
  if f.class == PROJECTILE or f.class == QUIVER then return true, "ammunition" end
  if f.class == QUEST or f.class == KEY then return true, "quest item or key" end
  if f.class == CONSUMABLE and f.subclass == BANDAGE then return true, "bandage" end
  if ours_only(f, obs and obs.class) then return true, "our class's own" end
  -- A rogue's poisons, should the item table not limit them to rogues: a consumable of the "other" kind
  -- (subclass 8) named a poison. Not by the name alone: quest items carry it too (Jaina).
  if obs and obs.class == 4 and f.class == CONSUMABLE and f.subclass == 8 and string.find(f.name or "", "Poison", 1, true) then return true, "poison" end
  if f.class == CONSUMABLE and (f.subclass == FLASK or (f.subclass == POTION or f.subclass == ELIXIR) and (f.required_level or 0) >= RAID_LEVEL) then
    return true, "raid consumable"
  end
  if (f.quality or 0) >= 4 then return true, "epic" end
  return false
end

return M
