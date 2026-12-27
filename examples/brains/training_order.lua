-- Data, not behavior: what each class buys from its trainer, in order, by
-- spell name (the trainer's list has names; buy every rank it offers). One
-- list for the dungeon parties (dungeon/camp.lua) and the residents
-- (world errands): Jaina's caster and healer order and Varian's melee order,
-- 2026-12-23 (jaina-caster-training-order.md, varian-melee-training-order.md
-- in the leads' notes). Only names the class files press; talents are never
-- sold. Levels in those notes are hints; the trainer's list decides.
--
--   local order = include("training_order")
--   order.rank(class_id, name)       -> its place in the list, or nil
--   order.skip(class_id, name, known) -> true when not worth buying now;
--                                        known(name) says whether we know a spell
--   order.merit(spell_id)            -> 0 hurts, 1 heals/guards/escapes, 2 the rest
--   order.key(class_id, s[, escapes_first]) -> sort key for a trainer list entry {spell, name, cost};
--                                        escapes_first for the residents
--   order.floor(class_id, s, level)  -> copper to keep back when buying it
--   order.ESCAPES                    -> names the class files flee with
local M = {}

M.lists = {
  [1] = { "Taunt", "Sunder Armor", "Revenge", "Shield Block", "Demoralizing Shout", "Challenging Shout", "Shield Wall", "Shield Slam",
          "Hamstring", "Intimidating Shout", "Charge", "Intercept", "Rend", "Heroic Strike", "Execute", "Cleave", "Thunder Clap",
          "Battle Shout", "Bloodrage", "Berserker Rage", "Retaliation", "Pummel", "Overpower" },                       -- warrior
  [2] = { "Divine Shield", "Hand of Freedom", "Hammer of Justice", "Divine Protection", "Holy Light", "Flash of Light", "Lay on Hands",
          "Judgement of Light", "Judgement of Wisdom", "Seal of Righteousness", "Exorcism", "Consecration", "Blessing of Might",
          "Retribution Aura", "Devotion Aura", "Purify", "Cleanse", "Hand of Protection", "Righteous Fury", "Hammer of Wrath" }, -- paladin
  [3] = { "Concussive Shot", "Wing Clip", "Frost Trap", "Aspect of the Cheetah", "Mend Pet", "Serpent Sting", "Arcane Shot", "Multi-Shot",
          "Raptor Strike", "Mongoose Bite", "Hunter's Mark", "Aspect of the Hawk", "Aspect of the Viper", "Rapid Fire", "Freezing Trap",
          "Immolation Trap", "Distracting Shot" },                                                                       -- hunter
  [4] = { "Sprint", "Vanish", "Evasion", "Kidney Shot", "Gouge", "Cheap Shot", "Blind", "Sinister Strike", "Eviscerate", "Slice and Dice",
          "Kick", "Sap", "Distract", "Garrote", "Ambush", "Dismantle" },                                                             -- rogue
  [5] = { "Renew", "Heal", "Flash Heal", "Psychic Scream", "Power Word: Shield", "Greater Heal", "Power Word: Fortitude", "Inner Fire",
          "Mind Blast", "Shadow Word: Pain", "Smite", "Holy Fire" },                                                     -- priest
  [7] = { "Earthbind Totem", "Ghost Wolf", "Healing Wave", "Lesser Healing Wave", "Chain Heal", "Frost Shock", "Wind Shear", "Earth Shock",
          "Lightning Bolt", "Lightning Shield", "Water Shield", "Flame Shock", "Flametongue Weapon", "Chain Lightning" }, -- shaman
  [8] = { "Blink", "Frost Nova", "Conjure Water", "Frostbolt", "Polymorph", "Counterspell", "Cone of Cold", "Fire Blast", "Frost Armor",
          "Ice Armor", "Arcane Intellect", "Evocation", "Arcane Explosion" },                                            -- mage
  [9] = { "Fear", "Corruption", "Curse of Agony", "Shadow Bolt", "Create Healthstone", "Drain Life", "Life Tap", "Demon Skin",
          "Demon Armor", "Immolate", "Health Funnel", "Drain Soul" },                                                    -- warlock
  [11] = { "Rejuvenation", "Regrowth", "Healing Touch", "Cat Form", "Travel Form", "Dash", "Entangling Roots", "Mark of the Wild",
           "Thorns", "Moonfire", "Wrath", "Starfire", "Innervate", "Barkskin", "Prowl" },                                -- druid
}

-- Not worth a rank once the better spell is known (Jaina: no Lesser Heal once Heal is known).
M.replaced = { [5] = { ["Lesser Heal"] = "Heal" } }

-- Merit by what a spell does (Muradin, #338, for the residents' errands; one
-- rule for both): 0 hurts, 1 heals, guards or gets us away, 2 the rest. Used
-- for names not on the class's list. A spell id; wb.spell gives its name and
-- effects. dev/brain-checks/escapes.lua keeps ESCAPES in step with the class files.
local HURTS = { [2] = true, [9] = true, [17] = true, [31] = true, [58] = true, [121] = true }
M.ESCAPES = {
  ["Cat Form"] = true, ["Travel Form"] = true, ["Dash"] = true,
  ["Wing Clip"] = true, ["Frost Trap"] = true, ["Concussive Shot"] = true, ["Aspect of the Cheetah"] = true,
  ["Blink"] = true, ["Frost Nova"] = true,
  ["Divine Shield"] = true, ["Hammer of Justice"] = true, ["Hand of Freedom"] = true,
  ["Psychic Scream"] = true, ["Fade"] = true,
  ["Sprint"] = true, ["Vanish"] = true, ["Gouge"] = true, ["Kidney Shot"] = true, ["Evasion"] = true,
  ["Earthbind Totem"] = true, ["Frost Shock"] = true, ["Ghost Wolf"] = true,
  ["Fear"] = true, ["Howl of Terror"] = true, ["Death Coil"] = true,
  ["Hamstring"] = true, ["Intimidating Shout"] = true, ["Piercing Howl"] = true,
}
function M.merit(id)
  local f = wb.spell(id)
  if not f then return 2 end
  local best = M.ESCAPES[f.name or ""] and 1 or 2
  for i = 1, 3 do
    local effect, aura = f.effects and f.effects[i], f.auras and f.auras[i]
    if HURTS[effect] or aura == 3 or aura == 53 then return 0 end
    if effect == 10 or aura == 8 or aura == 22 or aura == 69 or aura == 99 or aura == 13 then best = 1 end
  end
  return best
end

-- The first rank of a spell that raises the dead (three silver a priest's):
-- before all else and with the last copper. (Nusbel, a priest of 27, without
-- it: on no list, so kept back below 36 silver, and one death ended the run;
-- Gnomeregan, 2026-12-26 01:48.) Higher ranks by the common rule.
-- The druid's too: Dulmir (21) had 760 for Revive or Regrowth, bought the second, and its
-- healer lay dead for 15 minutes (the Deadmines, 26 Dec 04:47).
M.RAISES = { [2006] = true, [7328] = true, [2008] = true, [50769] = true }

local index = {}
for cls, list in pairs(M.lists) do
  index[cls] = {}
  for i, name in ipairs(list) do index[cls][name] = i end
end

function M.rank(cls, name)
  return index[cls] and name and index[cls][name] or nil
end

function M.skip(cls, name, known)
  local by = M.replaced[cls] and name and M.replaced[cls][name]
  return by ~= nil and known ~= nil and known(by) and true or false
end

-- One order for a trainer's list (both callers): a name on the class's list
-- by its place; then merit 1 (escape, heal), then 2, then 0 (damage); ties the
-- cheapest. Smaller sorts first.
--
-- `escapes_first` (the residents): the class's escapes before everything, in
-- list order (Jaina, 23 Dec: a level-19 resident priest buys Psychic Scream
-- before Heal, a level-22 druid Cat Form and Travel Form before its heals).
-- A dungeon party leaves it off: its healer buys heal ranks first.
function M.key(cls, s, escapes_first)
  if M.RAISES[s.spell or 0] then return 0 end
  local place = M.rank(cls, s.name)
  if escapes_first and M.ESCAPES[s.name or ""] then return (place or 999) / 1000 end
  if place then return place end
  local m = M.merit(s.spell)
  return 1000 + (m == 1 and 0 or m == 2 and 1 or 2)
end

-- What may be spent on it (Muradin's floors): money above level^2 copper for a
-- name on the list or merit 0-1, above five times that for an unlisted merit 2.
function M.floor(cls, s, level)
  if M.RAISES[s.spell or 0] then return 0 end
  local base = level * level
  if M.rank(cls, s.name) then return base end
  return M.merit(s.spell) == 2 and base * 5 or base
end

return M
