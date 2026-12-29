-- The arena's prizes for the cards on the screen, as JSON on standard output, from examples/brains/world/prize_list.lua:
--   runner dev/prize_cards.lua examples/brains > prizes.json        (runner: the one dev/brain-checks/run.sh compiles)
local list = assert(loadfile(BRAINS .. "/world/prize_list.lua"))()
local CLASS = { "Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Death Knight", "Shaman", "Mage", "Warlock", [11] = "Druid" }
local rounds = {}
for _, r in ipairs({ { "steel", "STEEL" }, { "fire", "FIRE" }, { "all", "THE LAST FIGHT" } }) do
  local round, prizes = list[r[1]], {}
  local function put(item, side, class, more)
    prizes[#prizes + 1] = string.format('{"item": %d%s%s%s}', item, class and ', "classes": ["' .. CLASS[class] .. '"]' or "", side and ', "side": "' .. side .. '"' or "", more or "")
  end
  for class = 1, 11 do
    for _, p in ipairs(round[class] or {}) do
      if type(p) == "number" then put(p, nil, class) elseif p.skill then put(p[1], nil, class, p.not_for and ', "not_for": ["' .. table.concat(p.not_for, '", "') .. '"]') else put(p[1], "Alliance", class) put(p[2], "Horde", class) end
    end
  end
  if r[1] == "all" then put(list.horse[1].item, "Alliance") put(list.horse[2].item, "Horde") put(list.crown) end
  rounds[#rounds + 1] = string.format('{"round": "%s", "key": "%s", "who": "%s", "prizes": [\n  %s]}', r[2], r[1], round.who, table.concat(prizes, ",\n  "))
end
print('{"title": "THE GRAND TOURNEY", "rounds": [\n ' .. table.concat(rounds, ",\n ") .. "]}")
