-- world/raider.lua: the raid policy and the life policy as two halves of one
-- Lua state. Against stand-ins for both policies and for the harness's include:
-- what is checked is raider.lua's own keeping apart and handing over.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local used, worn, gold, invites = {}, {}, {}, {}
local log, sold, sent, inputs, heard = {}, {}, {}, { raid = {}, life = {} }, { raid = {}, life = {} }
wb = {
  log = function(t) log[#log + 1] = t end,
  sell = function(g) sold[#sold + 1] = g return true end,
  auction_sell = function() sold[#sold + 1] = "auction" return true end,
  trade_put = function() sold[#sold + 1] = "trade" return true end,
  destroy = function() sold[#sold + 1] = "destroy" return true end,
  mail_send = function(box, to, s, b, money, items) sent[#sent + 1] = items and #items or 0 return true end,
  use_item = function(g) used[#used + 1] = g return "harness" end,
  equip = function(g) worn[#worn + 1] = g return true end,
  trade_gold = function(c) gold[#gold + 1] = c return true end,
  mail_return = function() gold[#gold + 1] = "return" return true end,
  mail_delete = function() gold[#gold + 1] = "delete" return true end,
  item = function(entry) return ({ [100] = { class = 0, subclass = 5 }, [101] = { class = 0, subclass = 1 }, [102] = { class = 0, subclass = 7 },
                                  [6948] = { class = 15, subclass = 0 }, [103] = { class = 0, subclass = 2 } })[entry] end,
  accept_invite = function() invites[#invites + 1] = "raid accepts" end,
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
files["raid/data"] = function() return { role = { leader = "tank" } } end
files["brains/raid/raid"] = function()
  memory.run = memory.run or { n = 0 }             -- Written at load, as raid.lua does.
  memory.raid = "forty"                            -- Which raid we belong to: set for good, no sign of a call.
  memory.free = FREE_AT_LOAD                       -- Released between raids (Uther's "free"); nil when called.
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
    if text == "raid mc" then memory.free = nil elseif text == "free" then memory.free = true
    elseif text ~= "rest" and text ~= "go" and text ~= "wind down" then error("unknown input: " .. text) end
  end
  function on_invite(name) wb.accept_invite() end
  function on_message(peer, text) heard.raid[#heard.raid + 1] = text if text == "ro call mc" then memory.free = nil end end
end
files["resident"] = function()
  local combat = include("combat")
  wb.resident_use_item = wb.use_item               -- As resident.lua's hearthstone guard does.
  local under = wb.use_item
  wb.use_item = function(g) if g == "hearth" then return "guarded" end return under(g) end
  local function d(obs)
    if obs.fail then error("life fell over") end
    memory.ticks = (memory.ticks or 0) + 1
    memory.seen = combat.bump()
    memory.use = wb.use_item("hearth")
    if obs.sell then
      memory.sold = { wb.sell("l1") }
      memory.wear = { wb.equip("g1") }
      memory.uses = { food = wb.use_item("food"), potion = wb.use_item("potion"), bandage = wb.use_item("bandage"),
                      flask = wb.use_item("flask"), unknown = wb.use_item("nowhere") }
      memory.gold_out = { wb.trade_gold(5), wb.mail_return(1, 2), wb.mail_delete(1, 2), wb.mail_send(1, "X", "s", "", 10001, {}) }
      memory.goods = { wb.mail_send(1, "X", "s", "", 0, { "g1" }) }
      memory.gold = { wb.mail_send(1, "X", "s", "", 50, {}) }
      memory.other = { wb.auction_sell(), wb.trade_put(), wb.destroy() }
    end
    return "life"
  end
  decide, on_input, on_message = nil, nil, nil
  return { decide = d,
           on_input = function(text) inputs.life[#inputs.life + 1] = text if text == "raid mc" or text == "free" or text == "nonsense" then error("unknown input: " .. text) end end,
           on_invite = function(name) invites[#invites + 1] = "life hears " .. name end,
           on_message = function(peer, text) heard.life[#heard.life + 1] = text end }
end
inc = {}
function include(name)
  if inc[name] == nil then
    if not files[name] then error("include: cannot read " .. name .. ".lua", 0) end
    inc[name] = files[name]() or true
  end
  return inc[name]
end
local harness_include = include

-- A raid.lua that knows no "free" (before Uther's order): never released, the raid half has every tick.
memory, FREE_AT_LOAD = nil, nil
assert(loadfile(BRAINS .. "/world/raider.lua"))()
expect(decide({ tick = 1, map = 0, items = {} }) == "raid" and memory.life_side.ticks == nil, "a raid half that never says 'free': life never ticks")
inc, raider_base, inputs.life, inputs.raid = {}, nil, {}, {}
for k in pairs(wb) do if k == "resident_use_item" then wb[k] = nil end end
wb.use_item = harness_use

memory, FREE_AT_LOAD = nil, true
assert(loadfile(BRAINS .. "/world/raider.lua"))()
local root = memory
local function obs(tick, map, more)
  local o = { tick = tick, map = map or 0, in_combat = false,
              items = { { guid = "hearth", entry = 6948 }, { guid = "food", entry = 100 }, { guid = "potion", entry = 101 },
                        { guid = "bandage", entry = 102 }, { guid = "flask", entry = 103 } } }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end

-- Two halves, each with its own memory, modules and wb.
expect(type(root.raid_side.run) == "table" and root.life_side.run == nil, "what the raid half writes at load is in its own table", tostring(root.life_side.run))
expect(memory == root and include == harness_include, "after loading: memory and include are raider.lua's again")
local took = decide(obs(1))
expect(took == "life" and root.life_side.ticks == 1 and root.raid_side.run.n == 0 and root.raid_side.raid == "forty",
       "released (memory.free), on a continent: life has the tick, though memory.raid is set", tostring(took))
expect(root.life_side.use == "guarded" and wb.use_item == harness_use and rawget(wb, "resident_use_item") == nil,
       "life's hearthstone guard is in wb only while life runs", tostring(root.life_side.use))
expect(heard.life[1] == nil and inputs.life[1] == "wind down", "battlegrounds off: life is told 'wind down' once", tostring(inputs.life[1]))

-- Nothing leaves the bags while life ticks.
decide(obs(2, 0, { sell = true }))
local l = root.life_side
expect(#sold == 0 and l.sold[1] == nil and l.other[1] == nil, "life: selling, auction, trade and destroying refused", #sold)
expect(l.goods[1] == nil and l.gold[1] == true and #sent == 1 and sent[1] == 0, "life: a letter with goods refused, 50 copper alone sent", tostring(l.goods[1]) .. " " .. #sent)
expect(#worn == 0 and l.wear[1] == nil, "life: nothing worn changes (wb.equip refused)", #worn)
expect(l.uses.food == "harness" and l.uses.bandage == "harness" and l.uses.potion == nil and l.uses.flask == nil and l.uses.unknown == nil,
       "life: food and a bandage used; a potion, a flask and what is not in the bags refused", tostring(l.uses.potion) .. " " .. tostring(l.uses.flask))
expect(l.use == "guarded", "life's own hearthstone guard still wraps wb.use_item, over raider's", tostring(l.use))
expect(#gold == 0 and l.gold_out[1] == nil, "life: no gold into a trade, no letter returned or deleted, none over 1 gold sent", #gold .. " " .. #sent)

-- A call reaches the raid half while life ticks; life never sees the raid's lines.
on_message("Leader", "rh 409 1 2 3")
on_message("Friend", "hello")
expect(#heard.raid == 1 and #heard.life == 1 and heard.life[1] == "hello", "life has the tick: the raid's own lines to the raid half, any other to life only", #heard.raid .. " " .. #heard.life)
on_message("Leader", "ro call mc")
expect(root.raider.called == true and root.raid_side.free == nil and root.life_side.raid == nil, "the call is kept by raider.lua, outside both halves")

-- Life gives the tick up at a safe point, or after two minutes.
took = decide(obs(10, 0, { in_combat = true }))
expect(took == "life" and root.raider.owner == "life", "called while life fights: life keeps the tick", tostring(took))
took = decide(obs(11, 0))
expect(took == "raid" and root.raider.owner == "raid" and inputs.life[#inputs.life] == "wind down", "out of combat: the raid has the tick; life is told nothing", tostring(inputs.life[#inputs.life]))
expect(root.raid_side.use == "harness", "the raid half's wb is the harness's own, not life's guard", tostring(root.raid_side.use))
expect(root.raid_side.seen == 1 and root.life_side.seen == 3, "a module both include is held twice: file locals not shared",
       tostring(root.raid_side.seen) .. " " .. tostring(root.life_side.seen))
expect(root.raid_side.tanks[1] == 1 and root.raid_side.tanks[2] == 1, "the raid's 'tank' and 'raid/tank' stay two, as from raid/", table.concat(root.raid_side.tanks, " "))
decide(obs(12, 0, { sell = true }))
expect(#sold == 1 and sold[1] == "r1", "the raid half sells as ever", #sold)
on_message("Mage", "water ask")
expect(heard.raid[#heard.raid] == "water ask" and heard.life[#heard.life] == "hello", "the raid has the tick: another's line to the raid half only", tostring(heard.life[#heard.life]))

-- The raid over: life again, told 'go'.
on_input("free")
took = decide(obs(20, 0))
expect(took == "life" and #inputs.life == 1, "the raid over: life has the tick again, told nothing", tostring(took) .. " " .. #inputs.life)
expect(root.raid_side.run.n == 2 and root.life_side.ticks == 4, "each half's memory untouched by the other's ticks", root.raid_side.run.n .. " " .. root.life_side.ticks)

-- Inside an instance the raid half ticks always, dead too, call or not.
took = decide(obs(30, 409, { dead = true }))
expect(took == "raid", "inside an instance, dead, no call: the raid half", tostring(took))
took = decide(obs(31, 489))
expect(took == "life", "a battleground map is not an instance", tostring(took))
took = decide(obs(32, 369))
expect(took == "life", "nor is the Deeprun Tram", tostring(took))

-- With wb.map_kind (builds from 24 Dec 16:04) the kind decides; unknown maps fall back to the list.
-- (Put where the harness's own functions are, as on a build that has it at load.)
wb.map_kind = function(map) return ({ [409] = "raid", [36] = "dungeon", [723] = "world", [489] = "battleground", [559] = "arena" })[map] end
raider_base.wb.map_kind = wb.map_kind
local kinds = {}
for _, m in ipairs({ 409, 36, 723, 489, 559, 999, 0 }) do kinds[#kinds + 1] = decide(obs(33, m)) end
expect(table.concat(kinds, " ") == "raid raid life life life raid life",
       "by wb.map_kind: raid and dungeon are inside; world, battleground and arena are not; unknown by the list", table.concat(kinds, " "))
wb.map_kind, raider_base.wb.map_kind = nil, nil

-- Two minutes at most.
on_input("raid mc")
for t = 40, 40 + 479 do took = decide(obs(t, 0, { in_combat = true })) end
expect(took == "life", "called in a fight: life for two minutes", tostring(took))
took = decide(obs(40 + 480, 0, { in_combat = true }))
expect(took == "raid", "after two minutes the raid has the tick all the same", tostring(took))

-- The raid's orders reach the raid half only; life's words are "life ..." or its own.
on_input("free")
local raid_n, life_n = #inputs.raid, #inputs.life
on_input("rest") on_input("go")
expect(#inputs.raid == raid_n + 2 and #inputs.life == life_n, "'rest' and 'go' are the raid's: life hears neither", #inputs.life - life_n)
on_input("life rest")
expect(#inputs.raid == raid_n + 2 and inputs.life[#inputs.life] == "rest", "'life rest' is life's 'rest': the raid hears nothing", tostring(inputs.life[#inputs.life]))
on_input("artisan on")
expect(#inputs.raid == raid_n + 2 and inputs.life[#inputs.life] == "artisan on", "any other input is life's as it stands", tostring(inputs.life[#inputs.life]))
expect(not pcall(on_input, "nonsense"), "an input life does not know: an error")

-- Invitations: the raid's from its roster or while called; else life's.
on_invite("Stranger")
on_invite("Leader")
expect(invites[1] == "life hears Stranger" and invites[2] == "raid accepts", "an invitation from the roster is the raid's, another is life's", table.concat(invites, ", "))
on_input("raid mc") on_invite("Stranger") on_input("free")
expect(invites[3] == "raid accepts", "while a raid is called every invitation is the raid's", tostring(invites[3]))

-- A half that fails: the error goes on, and memory, include and wb are put back.
local ok = pcall(decide, obs(600, 0, { sell = true, fail = true }))
expect(not ok and memory == root and include == harness_include and wb.use_item == harness_use and select(1, wb.sell("x")) == true and wb.equip("x") == true,
       "a half that fails: the error goes on; memory, include and wb are the harness's again", tostring(ok))

if bad > 0 then error(bad .. " wrong") end
