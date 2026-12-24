-- world/raider.lua: the raid policy and the life policy as two halves of one
-- Lua state. Against stand-ins for both policies and for the harness's include:
-- what is checked is raider.lua's own keeping apart and handing over.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local log, sold, sent, inputs, heard = {}, {}, {}, { raid = {}, life = {} }, { raid = {}, life = {} }
wb = {
  log = function(t) log[#log + 1] = t end,
  sell = function(g) sold[#sold + 1] = g return true end,
  auction_sell = function() sold[#sold + 1] = "auction" return true end,
  trade_put = function() sold[#sold + 1] = "trade" return true end,
  destroy = function() sold[#sold + 1] = "destroy" return true end,
  mail_send = function(box, to, s, b, money, items) sent[#sent + 1] = items and #items or 0 return true end,
  use_item = function() return "harness" end,
}
local harness_use = wb.use_item

-- The files, by the name the harness would find them under.
local loads = {}
local files = {}
local function shared(name)        -- A module both trees include: a file local that must not be shared.
  return function() loads[#loads + 1] = name local n = 0 return { bump = function() n = n + 1 return n end } end
end
files["combat"] = shared("combat")                 -- As life finds it, from world/.
files["brains/combat"] = shared("brains/combat")   -- As the raid half is given it.
files["raid/tank"] = shared("raid/tank")
files["brains/raid/tank"] = shared("brains/raid/tank")
files["raid/raid"] = nil
files["brains/raid/raid"] = function()
  memory.run = memory.run or { n = 0 }             -- Written at load, as raid.lua does.
  local combat, tank, tank2 = include("combat"), include("tank"), include("raid/tank")
  function decide(obs)
    memory.run.n = memory.run.n + 1
    memory.seen = combat.bump()
    memory.tanks = { tank.bump(), tank2.bump() }
    if obs.sell then memory.sold = { wb.sell("r1") } end
    memory.use = wb.use_item()
    return "raid"
  end
  function on_input(text)
    inputs.raid[#inputs.raid + 1] = text
    if text == "raid mc" then memory.raid = "mc" elseif text == "raid over" then memory.raid = nil
    elseif text ~= "rest" and text ~= "go" and text ~= "wind down" then error("unknown input: " .. text) end
  end
  function on_message(peer, text) heard.raid[#heard.raid + 1] = text if text == "ro call mc" then memory.raid = "mc" end end
end
files["resident"] = function()
  local combat = include("combat")
  wb.resident_use_item = wb.use_item               -- As resident.lua's hearthstone guard does.
  wb.use_item = function() return "guarded" end
  local function d(obs)
    if obs.fail then error("life fell over") end
    memory.ticks = (memory.ticks or 0) + 1
    memory.seen = combat.bump()
    memory.use = wb.use_item()
    if obs.sell then
      memory.sold = { wb.sell("l1") }
      memory.goods = { wb.mail_send(1, "X", "s", "", 0, { "g1" }) }
      memory.gold = { wb.mail_send(1, "X", "s", "", 50, {}) }
      memory.other = { wb.auction_sell(), wb.trade_put(), wb.destroy() }
    end
    return "life"
  end
  decide, on_input, on_message = nil, nil, nil
  return { decide = d,
           on_input = function(text) inputs.life[#inputs.life + 1] = text if text == "raid mc" or text == "raid over" or text == "nonsense" then error("unknown input: " .. text) end end,
           on_message = function(peer, text) heard.life[#heard.life + 1] = text end }
end
local inc = {}
function include(name)
  if inc[name] == nil then
    if not files[name] then error("include: cannot read " .. name .. ".lua", 0) end
    inc[name] = files[name]() or true
  end
  return inc[name]
end
local harness_include = include

memory = nil
assert(loadfile(BRAINS .. "/world/raider.lua"))()
local root = memory
local function obs(tick, map, more)
  local o = { tick = tick, map = map or 0, in_combat = false }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end

-- Two halves, each with its own memory, modules and wb.
expect(type(root.raid_side.run) == "table" and root.life_side.run == nil, "what the raid half writes at load is in its own table", tostring(root.life_side.run))
expect(memory == root and include == harness_include, "after loading: memory and include are raider.lua's again")
local took = decide(obs(1))
expect(took == "life" and root.life_side.ticks == 1 and root.raid_side.run.n == 0, "no raid called, on a continent: life has the tick", tostring(took))
expect(root.life_side.use == "guarded" and wb.use_item == harness_use and rawget(wb, "resident_use_item") == nil,
       "life's hearthstone guard is in wb only while life runs", tostring(root.life_side.use))
expect(heard.life[1] == nil and inputs.life[1] == "wind down", "battlegrounds off: life is told 'wind down' once", tostring(inputs.life[1]))

-- Nothing leaves the bags while life ticks.
decide(obs(2, 0, { sell = true }))
local l = root.life_side
expect(#sold == 0 and l.sold[1] == nil and l.other[1] == nil, "life: selling, auction, trade and destroying refused", #sold)
expect(l.goods[1] == nil and l.gold[1] == true and #sent == 1 and sent[1] == 0, "life: a letter with goods refused, gold alone sent", tostring(l.goods[1]) .. " " .. #sent)

-- A call reaches the raid half while life ticks; life never sees the raid's lines.
on_message("Leader", "rh 409 1 2 3")
on_message("Friend", "hello")
expect(#heard.raid == 2 and #heard.life == 1 and heard.life[1] == "hello", "messages to both halves, the raid's own lines to the raid half only", #heard.raid .. " " .. #heard.life)
on_message("Leader", "ro call mc")
expect(root.raider.called == true and root.raid_side.raid == "mc" and root.life_side.raid == nil, "the call is kept by raider.lua, outside both halves")

-- Life gives the tick up at a safe point, or after two minutes.
took = decide(obs(10, 0, { in_combat = true }))
expect(took == "life" and root.raider.owner == "life", "called while life fights: life keeps the tick", tostring(took))
took = decide(obs(11, 0))
expect(took == "raid" and root.raider.owner == "raid" and inputs.life[#inputs.life] == "rest", "out of combat: the raid has the tick, life told 'rest'", tostring(took))
expect(root.raid_side.use == "harness", "the raid half's wb is the harness's own, not life's guard", tostring(root.raid_side.use))
expect(root.raid_side.seen == 1 and root.life_side.seen == 3, "a module both include is held twice: file locals not shared",
       tostring(root.raid_side.seen) .. " " .. tostring(root.life_side.seen))
expect(root.raid_side.tanks[1] == 1 and root.raid_side.tanks[2] == 1, "the raid's 'tank' and 'raid/tank' stay two, as from raid/", table.concat(root.raid_side.tanks, " "))
decide(obs(12, 0, { sell = true }))
expect(#sold == 1 and sold[1] == "r1", "the raid half sells as ever", #sold)

-- The raid over: life again, told 'go'.
on_input("raid over")
took = decide(obs(20, 0))
expect(took == "life" and inputs.life[#inputs.life] == "go", "the raid over: life has the tick, told 'go'", tostring(took) .. " " .. tostring(inputs.life[#inputs.life]))
expect(root.raid_side.run.n == 2 and root.life_side.ticks == 4, "each half's memory untouched by the other's ticks", root.raid_side.run.n .. " " .. root.life_side.ticks)

-- Inside an instance the raid half ticks always, dead too, call or not.
took = decide(obs(30, 409, { dead = true }))
expect(took == "raid", "inside an instance, dead, no call: the raid half", tostring(took))
took = decide(obs(31, 489))
expect(took == "life", "a battleground map is not an instance", tostring(took))

-- Two minutes at most.
on_input("raid mc")
for t = 40, 40 + 479 do took = decide(obs(t, 0, { in_combat = true })) end
expect(took == "life", "called in a fight: life for two minutes", tostring(took))
took = decide(obs(40 + 480, 0, { in_combat = true }))
expect(took == "raid", "after two minutes the raid has the tick all the same", tostring(took))

-- An input neither half takes is an error; one that either takes is not.
expect(not pcall(on_input, "nonsense"), "an input neither half knows: an error")
expect(pcall(on_input, "rest"), "an input one half knows: none")

-- A half that fails: the error goes on, and memory, include and wb are put back.
on_input("raid over")
local ok = pcall(decide, obs(600, 0, { sell = true, fail = true }))
expect(not ok and memory == root and include == harness_include and wb.use_item == harness_use and select(1, wb.sell("x")) == true,
       "a half that fails: the error goes on; memory, include and wb are the harness's again", tostring(ok))

if bad > 0 then error(bad .. " wrong") end
