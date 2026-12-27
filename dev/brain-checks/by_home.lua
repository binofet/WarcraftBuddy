-- The next dungeon over the sea, and our home there too: by the hearthstone and
-- on foot, not placed (Ragdan's five, 2026-12-26 22:12:17, Uldaman to Razorfen Downs).
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local NAMES = { "Ragdan", "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }
local said, told, stones
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function all() return table.concat(said, " | ") end
local function n_told(t, who) local n = 0 for _, m in ipairs(told) do if string.find(m[2], t, 1, true) == 1 and (not who or m[1] == who) then n = n + 1 end end return n end

-- o.home[i]: { map, x, y, cd } of member i (nil: says nothing); o.behind: that one stays on the old map.
local HOME = { 1, -618, -4252, 0 }
local function load_as(who, o)
  said, told, stones = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  local mine = (o.home or {})[1] or HOME
  wb = setmetatable({ name = who, log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    tell = function(n, t) told[#told + 1] = { string.lower(n), t } return true end, home = function() return mine[1], mine[2], mine[3] end,
    items = function() return o.no_stone and {} or { { guid = "stone", entry = 6948, count = 1 } } end,
    cooldown = function(id) return id == 8690 and mine[4] or 0 end, use_item = function() stones = stones + 1 end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, combo_points = function() return 0 end, mounted = function() return false end,
    auras = function() return {} end, move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
end
local function run(o)
  load_as("Ragdan", o)
  on_input("instance rfd")
  local door = include("instances").instances.rfd.outside.door
  memory.woke, memory.inside, memory.phase = "used", false, "travel"
  memory.shop = o.shop or false
  memory.run = { n = 4, at = 0, done = true }
  memory.unreachable = string.format("%d:%d", math.floor(door.x), math.floor(door.y))
  local map, x, y = 0, -6066, -2955
  for tick = 1, o.ticks or 120 do
    local t = 40000 + tick
    memory.now = t / 4
    if o.lands and stones > 0 and tick >= o.lands and map == 0 then map, x, y = 1, -618, -4252 end
    local ob = { tick = t, time = t / 4, guid = "0000000000000156", race = 2, map = map, x = x, y = y, z = 209, facing = 0, health = 2135, max_health = 2135, power = 0, max_power = 1000,
                 power_type = 1, base_mana = 0, level = 37, class = 1, money = 10000, free_slots = 20, items = { { guid = "stone", entry = 6948, count = 1 } }, units = {}, party = {}, errands = {},
                 presses = {}, auras = {}, objects = {}, in_combat = o.fight and tick < o.fight or false, moving = false, move_remaining = 0, dead = false, ghost = false }
    local asked = n_told("homes") > 0
    for i = 2, 5 do
      local n = string.lower(NAMES[i])
      local far = o.behind == i
      ob.party[i - 1] = { name = NAMES[i], guid = string.format("%016x", 0x155 + i), unit = 100 + i, in_view = not (far and map == 1), online = true, distance = 3, x = x, y = y, z = 209, health = 1200,
                          max_health = 1200, power = 2000, max_power = 2000, power_type = i == 5 and 3 or 0, level = 37, dead = false }
      on_message(NAMES[i], string.format("hi %d %s 0 0 0 1 0 0 - 0", (far or o.elsewhere == i) and (o.elsewhere and 530 or 0) or map, i == 2 and "healer" or "dps"))
      local h = o.home and o.home[i]
      if h == nil then h = HOME end
      if asked and h then on_message(NAMES[i], string.format("home %d %d %d %d", h[1], h[2], h[3], h[4])) end
    end
    decide(ob)
    if o.unshop and tick == o.unshop then memory.shop = false end
  end
end

run({})
expect(has("all five there by the hearthstone") and stones > 0 and not has("PLACE US"), "all bound over there, stones ready: by the stone, and nobody asks to be placed", stones .. " " .. all())
expect(n_told("homes") >= 4 and n_told("hs", "ragmir") > 0 and n_told("hs", "ragbol") > 0, "the others are asked, and told to go", n_told("homes") .. " " .. n_told("hs"))
run({ lands = 60, ticks = 100 })
expect(not has("PLACE US") and memory.by_home == nil and memory.home_by == nil, "there: over with it", tostring(memory.by_home) .. " " .. tostring(memory.home_by) .. " " .. all())
run({ lands = 60, ticks = 140, behind = 3 })
local late = n_told("hs", "ragtok")
expect(memory.by_home ~= nil and late > n_told("hs", "ragmir"), "there, and one is not: that one alone is told again", late .. " " .. n_told("hs", "ragmir"))
run({ home = { HOME, HOME, { 1, 1633, -4439, 0 } } })
expect(stones == 0 and has("PLACE US") and has("the hearthstones lead apart: ragtok"), "one bound elsewhere: said, and asked as before", all())
run({ home = { HOME, HOME, HOME, { 1, -618, -4252, 900 } } })
expect(stones == 0 and has("PLACE US") and has("ragsyn's hearthstone is ready in 15 minutes"), "one stone not ready: the same", all())
run({ home = { HOME, HOME, HOME, { 1, -618, -4252, -1 } } })
expect(stones == 0 and has("PLACE US") and has("ragsyn has no hearthstone"), "one without: the same", all())
run({ home = { HOME, HOME, HOME, HOME, false } })
expect(stones == 0 and has("PLACE US") and has("no word of where ragbol is bound"), "one on the version before, silent: the same", all())
run({ home = { { 0, 1, 1, 0 } } })
expect(stones == 0 and has("PLACE US"), "our home on this side too: asked", all())
run({ elsewhere = 4 })
expect(stones == 0 and has("PLACE US") and has("ragsyn is not with us"), "one of us on another map: nobody goes without that one", all())
run({ fight = 60, ticks = 59 })
expect(stones == 0 and not has("PLACE US"), "in a fight: neither yet", all())

-- A member's answer.
load_as("Ragtok", { home = { { 1, -618, -4252, 12.2 } } })
memory.now = 5
on_message("Ragdan", "homes")
expect(#told == 1 and told[1][1] == "ragdan" and told[1][2] == "home 1 -618 -4252 13", "a member says where it is bound and when its stone is ready", #told .. " " .. tostring(told[1] and told[1][2]))
load_as("Ragtok", { no_stone = true })
on_message("Ragdan", "homes") on_message("Ragbol", "homes")
expect(#told == 1 and told[1][2] == "home 1 -618 -4252 -1", "without a stone: that; and only to the leader", #told .. " " .. tostring(told[1] and told[1][2]))
if bad > 0 then error("failed: " .. bad) end
