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
--   arrows, bullets, quivers and ammo pouches      (item classes 6 and 11)
--   flasks, and potions and elixirs from level 45  (the raid's own)
--   the reagents of our class                      (REAGENTS, by class id)
--   conjured food, water, gems and stones          (they cannot be sold or mailed anyway)
--   raid tokens                                    (Hearts of Hakkar, Bijous, Coins, Primal Hakkari pieces)
--   anything epic or better
-- A thing the client knows nothing about is kept too: what cannot be judged is not given away.
--
-- It holds no memory, includes nothing and presses nothing.
local M = {}

-- function(obs, item) -> true for a piece of a second gear set. Set by the policy that knows the set.
M.set = nil

-- By class id. Other files may read it (raid/buffs.lua and classes/warlock.lua hold parts of it today).
M.REAGENTS = {
  [2] = { 21177, 17033 },                                   -- paladin: Symbol of Kings, Symbol of Divinity
  [4] = { 5140, 5530 },                                     -- rogue: Flash Powder, Blinding Powder
  [5] = { 17028, 17029 },                                   -- priest: Holy Candle, Sacred Candle
  [7] = { 17030 },                                          -- shaman: Ankh
  [8] = { 17020, 17031, 17032 },                            -- mage: Arcane Powder, Rune of Teleportation, Rune of Portals
  [9] = { 6265 },                                           -- warlock: Soul Shard
  [11] = { 17021, 17026, 17034, 17035, 17036, 17037, 17038 },   -- druid: Wild Berries, Wild Thornroot, the seeds
}
local reagent = {}
for class, list in pairs(M.REAGENTS) do reagent[class] = {} for _, e in ipairs(list) do reagent[class][e] = true end end

-- Conjured water (the makes of water.lua's CONJURE table), food, mana gems and Healthstones.
local CONJURED = {}
for _, e in ipairs({ 5350, 2288, 2136, 3772, 8077, 8078, 8079, 30703, 22018,
                    5349, 1113, 1114, 1487, 8075, 8076, 22895, 5514, 5513, 8007, 8008, 5512, 5511, 5509, 5510, 9421, 22103 }) do CONJURED[e] = true end

-- Zul'Gurub: Heart of Hakkar; Coins 19698-19706; Bijous 19707-19715; Primal Hakkari pieces 19716-19724.
local function token(entry) return entry == 19802 or entry >= 19698 and entry <= 19724 end

local CONSUMABLE, PROJECTILE, QUIVER = 0, 6, 11
local FLASK, POTION, ELIXIR = 3, 1, 2
local RAID_LEVEL = 45

function M.keep(obs, item)
  if type(item) == "number" then item = { entry = item } end
  if not item or not item.entry then return true, "unknown" end
  if item.worn then return true, "worn" end
  if M.set and M.set(obs, item) then return true, "gear set" end
  local entry = item.entry
  if token(entry) then return true, "raid token" end
  if CONJURED[entry] then return true, "conjured" end
  local mine = obs and obs.class and reagent[obs.class]
  if mine and mine[entry] then return true, "reagent" end
  -- The client's facts; where it has none, those the held thing carries itself.
  local f = wb.item and wb.item(entry) or item.quality ~= nil and item
  if not f then return true, "unknown" end
  if f.class == PROJECTILE or f.class == QUIVER then return true, "ammunition" end
  if f.class == CONSUMABLE and (f.subclass == FLASK or (f.subclass == POTION or f.subclass == ELIXIR) and (f.required_level or 0) >= RAID_LEVEL) then
    return true, "raid consumable"
  end
  if (f.quality or 0) >= 4 then return true, "epic" end
  return false
end

return M
