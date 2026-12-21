-- Run from the repository root with lua5.1 tests/warsong.lua.
-- Use the real Warsong and combat policies, recording only their requested actions.
function include(name) return dofile("examples/brains/" .. name .. ".lua") end

local actions
wb = { spell_count = function() return 0 end, spellbook = function() return {} end, auras = function() return {} end, match_ended = function() return nil end }
for _, name in ipairs({ "attack", "approach", "move_to", "use_object", "stop", "stop_attack" }) do
  wb[name] = function(...)
    actions[#actions + 1] = table.concat({ name, ... }, " ")
  end
end

local function fight(unit)
  return "attack " .. unit.guid .. ", approach " .. unit.guid .. " 2.5"
end

local function matchup(race, other, own_flag, their_flag, home, away, reversed)
  memory = nil
  include("warsong")
  local near = { guid = "02", race = other, is_player = true, health = 100, max_health = 100, distance = 8,
                 targeting_me = true, auras = {} }
  local far = { guid = "03", race = other, is_player = true, health = 100, max_health = 100, distance = 22,
                targeting_me = false, auras = { { spell = own_flag } } }
  local obs = {
    tick = 0, guid = "01", class = 1, power = 0, race = race, health = 100, max_health = 100,
    map = 489, x = 1220, y = 1450, battlefields = { { type = 2, map = 489, status = "in_progress" } },
    units = reversed and { far, near } or { near, far },
    moving = false, in_combat = false, objects = {}, items = {}, bar = {}, presses = {}, auras = {},
  }
  local function check(label, expected)
    obs.tick = obs.tick + 1
    actions = {}
    decide(obs)
    local actual = table.concat(actions, ", ")
    assert(actual == expected, string.format("race %d, reversed %s, %s: expected [%s], got [%s]",
        race, tostring(reversed), label, expected, actual))
  end

  check("visible carrier over attacker", fight(far))
  -- The v8 binding exposes at most four auras. A flag behind them is unobservable.
  far.auras = { { spell = 325 }, { spell = 643 }, { spell = 706 }, { spell = 782 } }
  check("flag hidden on next tick", fight(near))
  far.auras[4].spell = own_flag
  check("last visible slot", fight(far))
  obs.moving, obs.in_combat = true, true
  check("already moving", "attack " .. far.guid)
  obs.moving, obs.in_combat = false, false
  far.auras = {}
  check("flag disappeared", fight(near))

  near.targeting_me, far.targeting_me = false, true
  check("near focus over distant attacker", fight(near))
  far.targeting_me = false
  check("neither attacking", fight(near))
  far.distance = near.distance
  check("exact tie keeps focus", fight(near))
  far.distance = 22
  far.auras = { { spell = own_flag } }
  check("carrier over distance", fight(far))
  near.auras = { { spell = own_flag } }
  check("equal evidence uses distance", fight(near))
  far.targeting_me = true
  check("equal evidence uses targeting", fight(far))
  near.auras, near.targeting_me, far.targeting_me = {}, true, false

  far.distance = 35
  check("range boundary", fight(near))
  far.distance, far.race = 22, race
  check("teammate", fight(near))
  far.race, far.is_player = other, false
  check("non-player", fight(near))
  far.is_player, far.health, far.dead = true, 0, true
  check("dead", fight(near))
  far.health, far.dead = 1, false
  check("one health", fight(near))
  far.health = 100

  obs.objects = { { guid = "04", entry = 179785, distance = 10, x = 1230, y = 1450 } }
  check("approach dropped flag", "approach 04 1.5")
  obs.objects[1].distance = 2
  obs.tick = obs.tick + (3 - obs.tick % 4)  -- Touch on the next multiple of four.
  check("touch dropped flag", "use_object 04")
  obs.objects = {}
  obs.auras = { { spell = their_flag } }
  check("carrying at midfield", "move_to " .. table.concat(home, " "))
  obs.x, obs.y = home[1], home[2]
  check("carrying at home", fight(near))

  obs.auras = {}
  on_input("rest")
  check("rest", "")
  on_input("go")
  check("resume", fight(far))
  obs.units = {}
  check("no enemies", "move_to " .. table.concat(away, " "))
end

local alliance = { 1539.9, 1481.4, 352.7 }
local horde = { 918.5, 1434.0, 346.1 }
for _, reversed in ipairs({ false, true }) do
  matchup(1, 2, 23335, 23333, alliance, horde, reversed)
  matchup(2, 1, 23333, 23335, horde, alliance, reversed)
end
