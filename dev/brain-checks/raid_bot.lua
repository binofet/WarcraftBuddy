-- A repair bot in the raid: when it is wanted, who puts it down, that all go to it, and what is sold there.
local me
local loaded = {}      -- one copy of the files for each raider, as each is a client of its own
function include(n)
  loaded[me] = loaded[me] or {}
  local inc = loaded[me]
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local FACTS = { [18232] = { name = "Field Repair Bot 74A", quality = 1, class = 0, sell_price = 10000 }, [22526] = { name = "Bone Fragments", quality = 1, class = 12, sell_price = 200 },
                [16723] = { name = "Lightforge Belt", quality = 3, class = 4, inventory_type = 6, item_level = 58, sell_price = 15180 },
                [14046] = { name = "Runecloth Bag", quality = 1, class = 1, sell_price = 5000 }, [100] = { name = "Plate", quality = 4, class = 4, inventory_type = 5, item_level = 76, sell_price = 1 } }
local all, bot, down, saidlog, tick, comes, goes
local bad = false
local function expect(ok, what, got) bad = bad or not ok print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) end
memory = {}
wb = setmetatable({
  items = function() local l = {} for _, i in ipairs(all[me].bag) do l[#l + 1] = i end return l end,
  item = function(e) return FACTS[e] end,
  log = function(t) saidlog[#saidlog + 1] = t end,
  stop = function() all[me].moving = false end,
  move_to = function(x, y) local a = all[me] a.x, a.y, a.moving = x, y, false return true end,
  use_item = function() down = down + 1 all[me].used = true if comes[me] then bot = { entry = 14337, guid = "b1", x = 3, y = 0, z = 0, npc_flags = 0x1080 } end return true end,
  vendor = function() end, vendor_items = function() return bot and { npc = bot.guid } end,
  sell = function(g) local a = all[me] for k, i in ipairs(a.bag) do if i.guid == g then a.sold[#a.sold + 1] = i.entry table.remove(a.bag, k) return end end end,
  sight = function(g) if bot and bot.guid == g then return true end end,
  repair = function() all[me].gear = 100 end,
  spellbook = function() return {} end,
}, { __index = function() return function() end end })

local ORDER = { "lead", "one", "two", "three" }
local function play(change)
  all, bot, down, saidlog, loaded, comes, goes = {}, nil, 0, {}, {}, { two = true, three = true }, nil
  for k, name in ipairs(ORDER) do
    all[name] = { gear = 90, x = 20 * k, y = 0, moving = false, free = 5, sold = {}, memory = {},
      bag = { { entry = 22526, guid = name .. "f", count = 5, bag = 255, slot = 25 }, { entry = 16723, guid = name .. "b", count = 1, bag = 255, slot = 26 },
              { entry = 14046, guid = name .. "w", count = 1, bag = 255, slot = 20 }, { entry = 14046, guid = name .. "o", count = 1, bag = 255, slot = 30 } } }
  end
  for _, name in ipairs({ "two", "three" }) do table.insert(all[name].bag, { entry = 18232, guid = name .. "r", count = name == "three" and 5 or 4, bag = 255, slot = 31 }) end
  all.lead.memory.bots = true
  if change then change(all) end
  local waited = 0
  for t = 1, 1200 do
    tick = t
    local post = {}
    if goes and bot then goes = goes - 1 if goes < 0 then bot = nil end end
    for _, name in ipairs(ORDER) do
      local a = all[name]
      me, memory = name, a.memory
      local obs = { tick = t, x = a.x, y = a.y, z = 0, moving = false, in_combat = false, dead = a.dead, ghost = false, free_slots = a.free, presses = {}, units = bot and { { entry = bot.entry, guid = bot.guid, x = bot.x, y = bot.y, z = 0, npc_flags = bot.npc_flags, distance = 3 } } or {}, class = 1 }
      local b = include("raid/bot")
      local function tell(text) post[#post + 1] = { "lead", name, text } end
      if not a.busy or a.busy < t then b.run(obs, tell) end      -- busy: a foe in sight, raid.lua does not come to it
      if memory.spare then include("raid/spare").run(obs) end
      if name == "lead" then
        local gear = {}
        for one, o in pairs(all) do if not o.dead then gear[one] = o.gear end end
        if a.set_out then b.set_out(a.set_out) a.set_out = nil end
        if a.wiped then a.wiped = nil b.wiped(gear) end
        if b.lead(obs, { key = "1/5", me = "lead", worn = 20, gear = gear, tell = function(to, text) post[#post + 1] = { to, "lead", text } end, log = wb.log }) then waited = waited + 1 end
      end
    end
    for _, p in ipairs(post) do
      local w = {}
      for one in string.gmatch(p[3], "%S+") do w[#w + 1] = one end
      me, memory = p[1], all[p[1]].memory
      include("raid/bot").heard(p[2], w, t, p[1] == "lead", p[2] == "lead")
    end
  end
  return waited, table.concat(saidlog, " | ")
end
local function has(text, part) return string.find(text, part, 1, true) ~= nil end

local waited, said = play()
expect(waited == 0 and down == 0, "gear at 90, no wipe, places free: no bot, and nobody waits", said)

waited, said = play(function(a) a.one.gear = 12 end)
expect(down == 1 and all.three.used and not all.two.used, "gear as good as gone: one bot, from him who carries most", said)
expect(all.lead.gear == 100 and all.one.gear == 100 and all.two.gear == 100 and all.three.gear == 100, "all four are mended, the leader too", said)
expect(has(said, "all have been to it") and waited < 400, "and the raid goes on when the last has been there", waited .. " " .. said)
local ok = true
for _, name in ipairs(ORDER) do
  local s = table.concat(all[name].sold, " ")
  ok = ok and has(s, "22526") and has(s, "14046") and not has(s, "16723") and not has(s, "18232") and #all[name].sold == 2
end
expect(ok, "sold: common goods and the bag not worn; the blue belt, the worn bag and the bots stay", table.concat(all.three.sold, " "))

waited, said = play(function(a) a.one.gear = 12 a.lead.memory.bots = nil end)
expect(down == 0 and waited == 0, "not told \"bots on\": none, and nobody waits", said)

waited, said = play(function(a) for _, o in pairs(a) do o.gear = 45 end a.lead.set_out = { lead = 80, one = 80, two = 80, three = 80 } a.lead.wiped = true end)
expect(down == 1 and has(said, "the last wipe cost 35"), "one more wipe like the last would break it: a bot", said)
waited, said = play(function(a) for _, o in pairs(a) do o.gear = 70 end a.lead.set_out = { lead = 80, one = 80, two = 80, three = 80 } a.lead.wiped = true end)
expect(down == 0, "a wipe that cost ten, and seventy left: none", said)

waited, said = play(function(a) a.one.free = 0 end)
expect(down == 1 and has(said, "one has no free place"), "no free place and something to sell: a bot", said)
waited, said = play(function(a) a.one.free = 0 a.one.bag = { a.one.bag[2], a.one.bag[3] } end)
expect(down == 0, "no free place, and nothing but blue: none is spent", said)

waited, said = play(function(a) a.one.gear = 12 comes = { two = true } end)
expect(down == 2 and all.one.gear == 100, "his does not come: the next one puts his down", said)
waited, said = play(function(a) a.one.gear = 12 comes = {} end)
expect(down == 2 and has(said, "none comes") and waited < 300, "neither comes: said so, and nobody waits for ever", waited .. " " .. said)
waited, said = play(function(a) a.one.gear = 12 a.two.dead, a.three.dead = true, true end)
expect(down == 0 and has(said, "none comes"), "the carriers are dead: none, and it is said", said)

local visit = include("raid/spare").VISIT
waited, said = play(function(a) a.one.gear = 12 a.one.busy = 700 end)
expect(down == 1 and has(said, "a visit's time is up") and has(said, "on without one") and waited > visit and waited < visit + 100, "one never answers: named, and the raid goes on after a visit's time", waited .. " " .. said)
expect(all.one.gear == 12 and #all.one.sold == 0 and not all.one.memory.bot_at and not all.one.memory.spare, "and he does not set out for it later", all.one.gear)
expect(all.two.gear == 100 and all.three.gear == 100 and all.lead.gear == 100, "the others are mended", said)
waited, said = play(function(a) a.one.gear = 12 a.one.busy = 1200 goes = 100 end)
expect(has(said, "it is gone") and has(said, "on without one") and waited < 200, "it goes before he comes: no longer waited for", waited .. " " .. said)
if bad then error("wrong") end
