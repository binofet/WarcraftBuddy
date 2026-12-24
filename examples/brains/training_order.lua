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
          "Kick", "Sap", "Garrote", "Ambush", "Dismantle" },                                                             -- rogue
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

return M
