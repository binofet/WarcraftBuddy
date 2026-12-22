-- A Horde character living in the world on its own: quests, trainers, bags,
-- enemy players. The behavior is life.lua's; this file is the Horde's map.
--
--   brain = lua:examples/brains/world/horde.lua
--   wb ctl <name> brain input rest | go | why | forget

memory = memory or {}
local life = include("life")
local quest = include("quest")
local travel = include("travel")

-- Towns with quests, and the levels they are for. Every one was checked to be
-- walkable from the starting zone on its map.
local side = {
  home = {
    [2] = { map = 1, x = -618, y = -4251, z = 38 }, [8] = { map = 1, x = -618, y = -4251, z = 38 },
    [6] = { map = 1, x = -2917, y = -257, z = 52 }, [5] = { map = 0, x = 1676, y = 1678, z = 121 },
    [10] = { map = 530, x = 10349, y = -6357, z = 33 },
  },
  hubs = {
    { name = "Razor Hill", map = 1, x = 340, y = -4686, z = 16, from = 5, to = 12 },
    { name = "Sen'jin Village", map = 1, x = -825, y = -4920, z = 19, from = 5, to = 10 },
    { name = "Bloodhoof Village", map = 1, x = -2321, y = -378, z = -9, from = 5, to = 12 },
    { name = "Brill", map = 0, x = 2267, y = 245, z = 34, from = 5, to = 12 },
    { name = "Falconwing Square", map = 530, x = 9490, y = -6830, z = 16, from = 5, to = 12 },
    { name = "Fairbreeze Village", map = 530, x = 8730, y = -6650, z = 70, from = 7, to = 14 },
    { name = "The Crossroads", map = 1, x = -440, y = -2640, z = 96, from = 10, to = 20 },
    { name = "The Sepulcher", map = 0, x = 500, y = 1610, z = 126, from = 10, to = 20 },
    { name = "Tranquillien", map = 530, x = 7580, y = -6800, z = 87, from = 10, to = 20 },
  },
}

function on_invite(name) include("band").invited(name) end
function on_message(peer, text) include("band").heard(peer, text) end

function decide(obs)
  if memory.resting then return end
  if include("class").taming(obs) then return end     -- A step or a press breaks Tame Beast's channel.
  -- The same for a Taming Rod's "Tame ..." channel, and the moment after using it.
  local rod = memory.quest and memory.quest.rod_at
  if rod and obs.tick - rod >= 0 and obs.tick - rod < 6 then return end
  local c = obs.casting_spell
  local f = c and c ~= 0 and wb.spell(c)
  if f and f.name and string.find(f.name, "^Tame ") then return end
  if travel.beware and obs.tick % 8 == 0 then travel.beware(obs, not obs.ghost and quest.shun(obs, memory.life and memory.life.foe) or nil) end
  life.decide(obs, side)
end

function on_input(text)
  if text == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif text == "go" then
    memory.resting = nil
  elseif text == "why" then
    life.why()
  elseif text == "forget" then            -- Start again with nothing remembered of the world.
    memory.quest, memory.life = nil, nil
  else
    error("unknown input: " .. text)
  end
end
