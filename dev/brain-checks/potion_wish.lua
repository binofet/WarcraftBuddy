-- A healer with money and no mana potion on offer says it and posts it for the alchemists
-- (Ourmir, 2026-12-27 01:50:48: 82 gold, none ordered, no word of it). The real supply.lua.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none, said, board, told = function() end, {}, {}, {}
local function count(t) local n = 0 for _, s in ipairs(said) do if string.find(s, t, 1, true) then n = n + 1 end end return n end
local function all() return table.concat(said, " | ") end
local function base(goods)
  said, board, told = {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Ourmir", log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    tell = function(n, t) told[#told + 1] = n .. " " .. t return true end,
    post = function(b, e) board[b] = e == nil and "gone" or e board.posts = (board.posts or 0) + 1 return true end,
    posters = function(b) return goods and b ~= "wishes" and { "muggor" } or {} end,
    posted = function(b) return goods and b ~= "wishes" and { side = "horde", at = (memory.now or 0), goods = goods } or nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end, path = function() return { length = 10, points = 2 } end, sight = function() return true end,
    spell = function() return nil end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.on_map, memory.arrived = 530, 0
end
local function run(from, to, o)
  o = o or {}
  for t = from, to, 4 do
    local ob = { tick = t, time = t / 4, guid = "00000000000008B1", map = 530, x = 10, y = 10, z = 0, facing = 0, health = 5200, max_health = 5200, power = 9000, max_power = 9000,
                 power_type = o.power or 0, base_mana = 300, level = 65, class = 5, race = 5, money = o.money or 827194, free_slots = 16, items = o.items or {}, units = {}, party = {}, errands = {}, presses = {},
                 auras = {}, objects = {}, in_combat = o.fight or false, moving = true, move_remaining = 0, dead = false, ghost = false }
    memory.now = ob.time
    decide(ob)
  end
end
local LINE = "mana potions wanted"

base() run(4000, 6400)
expect(count(LINE) == 1 and count("9 mana potions wanted") == 1, "none on offer, 82 gold: said, once", all())
local w = board.wishes
expect(type(w) == "table" and w.kind == "mana" and w.n == 9 and #w.ranks == 4, "and posted for the alchemists, four kinds deep", type(w) == "table" and tostring(w.n) or tostring(w))
expect((board.posts or 0) <= 4, "not written each time it looks", board.posts)
run(6404, 4000 + 4 * 3600 + 3000)
expect(count(LINE) == 2, "an hour later: once more", count(LINE))
run(22000, 22200, { items = { { guid = "p", entry = 6149, count = 9 } } })
expect(board.wishes == "gone", "nine in the bags: taken off the board", tostring(board.wishes))
base() run(4000, 6400, { money = 2000 })
expect(count(LINE) == 0, "no money: not said", all())
base() run(4000, 6400, { items = { { guid = "p", entry = 6149, count = 9 } } })
expect(count(LINE) == 0 and board.wishes == nil, "nine carried: not said", all())
base() run(4000, 6400, { fight = true })
expect(count(LINE) == 0, "in a fight: not said", all())
base({ { entry = 6149, stock = 9, price = 610, lot = 1 } }) run(4000, 4800)
expect(count("supply: ordered 9") == 1 and count(LINE) == 0 and board.wishes == nil, "nine on offer: ordered, nothing wished for", all())
base() memory.potion_wish = "x" run(4000, 6400)
expect(count(LINE) == 1 and count("failed") == 0, "a kept thing of another shape: no error", all())
base() memory.potion_wish = { said = 9000000, posted = "x", n = {} } run(4000, 6400)
expect(count(LINE) == 1 and count("failed") == 0, "a time from before a restart: said again, no error", all())
if bad > 0 then error("failed: " .. bad) end
