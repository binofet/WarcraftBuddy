-- What is won at the arena (world/party.lua): for each round, by the class of the winner, a piece it can use.
--
--   prizes.mine(class)       -- { steel = item, fire = item, all = item }: ours, by our class and what we know to hold
--   prizes.place(item)       -- the slot it is worn in, for wb.equip
--   prizes.name(item)
--
-- The pieces and their numbers are from AzerothCore's published item list; 28 December 2026, held against what each of the 36 fighters
-- wears and knows. Whoever wins a short round may win the last one too, so what the last one brings is the better piece.
local M = {}

local AXES, SWORDS, BOWS, GUNS = 172, 55, 45, 46          -- skill lines: two-handed axes and swords, bows, guns (the client's SkillLine)
local NAMES = {
  [50730] = "Glorenzelg", [50621] = "Lungbreaker", [50648] = "Nibelung", [49623] = "Shadowmourne", [50736] = "Heaven's Fall",
  [50731] = "Archus", [50734] = "the Royal Scepter of Terenas", [50638] = "Zod's Repeating Longbow", [51450] = "the Wrathful Shotgun",
}
-- By class; where there is more than one, the first whose skill we have.
local PRIZES = {
  steel = { [1] = { { 50730, SWORDS } }, [4] = { { 50621 } } },
  fire = { [8] = { { 50648 } }, [9] = { { 50648 } } },
  all = {
    [1] = { { 49623, AXES } }, [2] = { { 49623, AXES }, { 50730, SWORDS } }, [3] = { { 50638, BOWS }, { 51450, GUNS } }, [4] = { { 50736 } },
    [5] = { { 50731 } }, [7] = { { 50734 } }, [8] = { { 50731 } }, [9] = { { 50731 } }, [11] = { { 50731 } },
  },
}
local MAIN_HAND, RANGED = 15, 17
local SHOT = { [50638] = true, [51450] = true }

M.INVINCIBLE = { item = 50818, spell = 72286 }            -- the reins teach the spell; all 36 have the riding skill for it

function M.mine(class)
  local has, mine = {}, {}
  for _, s in ipairs(wb.skills and wb.skills() or {}) do has[s.id] = true end
  for round, by in pairs(PRIZES) do
    for _, p in ipairs(by[class] or {}) do
      if not mine[round] and (not p[2] or has[p[2]]) then mine[round] = p[1] end
    end
  end
  return mine
end

function M.place(item) return SHOT[item] and RANGED or MAIN_HAND end
function M.name(item) return NAMES[item] or "the prize" end

return M
