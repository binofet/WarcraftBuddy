-- Who only puts things up at the auction house now and then (mine.lua) fetches what they brought, or what came back, from the box.
local inc, bad = {}, 0
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local clock, said, took, inbox, answers, kept = 1000, {}, {}, {}, {}, {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, kept = function() return kept end, keep = function(k) kept = k end, item_name = function() return "Copper Ore" end,
  mail_waiting = function() return true end, mail = function() return inbox end,
  mail_list = function() answers[#answers + 1] = { id = #answers + 1, stage = "done", code = 0 } return true, #answers end,
  mail_take = function(_, id) took[#took + 1] = id for i, m in ipairs(inbox) do if m.id == id then table.remove(inbox, i) break end end
    answers[#answers + 1] = { id = #answers + 1, stage = "done", code = 0 } return true, #answers end }, { __index = function() return function() end end })
local function obs()
  clock = clock + 5
  return { tick = clock * 4, time = clock, guid = "1", race = 1, level = 20, map = 0, x = 0, y = 0, z = 0, free_slots = 3, money = 500, objects = { { guid = "box", type = 19, distance = 2 } }, units = {}, errands = answers }
end
local supply
local function run(selling, told)
  kept, said, took, answers, inc = {}, {}, {}, {}, {}
  inbox = { { id = 1, type = 0, cod = 0, money = 0, sender = "friend", subject = "hello", items = {} },
            { id = 2, type = 2, cod = 0, money = 380, subject = "2770:0:2:77:20", items = {} },
            { id = 3, type = 2, cod = 0, money = 0, subject = "2770:0:3:78:20", items = { { entry = 2770, count = 20 } } } }
  memory = { supply = { orders = {}, jobs = {}, sent = {}, bought = {}, selling = selling,
    lots = { { id = 77, entry = 2770, count = 20, price = 400, at = 100, told = told }, { id = 78, entry = 2770, count = 20, price = 400, at = 100, told = told } } } }
  supply = include("supply")
  for _ = 1, 20 do supply.collect(obs()) end
end
run(nil, true)
expect(table.concat(took, " ") == "2 3" and #memory.supply.lots == 0, "the money and what came back are taken, a friend's letter is not", table.concat(took, " ") .. " " .. table.concat(said, "; "))
expect(kept.supply and #kept.supply.lots == 0, "and both lots are over, over a restart too", "")
run(nil, nil)
expect(#took == 0, "nothing told of yet: no walk to the box", #took)
run(true, true)
expect(#took == 0, "an artisan fetches its own on its round", #took)
if bad > 0 then error(bad .. " wrong") end
