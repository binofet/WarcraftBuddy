-- What a repair will cost is measured on our own repairs, piece by piece (world/errands.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, obs, id, answer = {}, nil, nil, 0, nil
local LEVEL = { [901] = 49, [902] = 19, [903] = 29 }
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end
-- The smith asks 2 copper a point of durability and item level (plus one). `answer` can spoil it.
wb = setmetatable({ name = "Ann", log = function(t) said[#said + 1] = t end, kept = function() return copy(kept) end, keep = function(t) kept = copy(t) return true end,
  item = function(e) return LEVEL[e] and { item_level = LEVEL[e], class = 4 } or nil end,
  repair = function(_, guid)
    id = id + 1
    for _, i in ipairs(obs.items) do
      if i.guid == guid then
        local price = (i.max_durability - i.durability) * ((LEVEL[i.entry] or 9) + 1) * 2
        if price > obs.money then obs.errands = { { id = id, kind = "repair", stage = "failed", age = 9 } } return id end
        i.durability = i.max_durability
        if answer ~= "late purse" then obs.money = obs.money - price end
        obs.errands = { { id = id, kind = "repair", stage = answer == "no word" and "unknown" or "done", age = 1 } }
      end
    end
    return id
  end }, { __index = function() return function() end end })
local function piece(guid, entry, slot, have) return { guid = guid, entry = entry, slot = slot, worn = true, durability = have, max_durability = 50 } end
local function wearing(money, ...) obs = { tick = 1000, class = 1, level = 44, money = money, errands = {}, items = { ... } } return obs end
local errands
local function start(k) inc, memory, said, kept, answer = {}, {}, {}, k, nil errands = include("errands") end
local function visit() local job = {} for _ = 1, 20 do if not errands.mend(obs, job, { guid = "smith" }) then return end end expect(false, "the visit ends") end
local function last() return said[#said] end

start()
wearing(10000, piece("a", 901, 4, 40), piece("b", 902, 6, 0))
expect(errands.repair_estimate(obs) == 0 and #said == 0, "before the first repair: nothing known, 0")
visit()
-- 10 points at 50, 50 points at 20, by 2: 1000 and 2000 copper.
expect(obs.money == 7000 and last() == "mended 2 pieces for 3000 copper, guessed nothing yet", "the first visit: paid, and no guess", last())
expect(errands.repair_estimate(obs) == 0, "all whole: 0")
obs.items[1].durability = 25
expect(errands.repair_estimate(obs) == 2500, "damaged again: what the smith will ask", errands.repair_estimate(obs))
obs.items[3] = { guid = "bag", entry = 903, slot = 24, worn = false, durability = 0, max_durability = 50 }
expect(errands.repair_estimate(obs) == 2500, "a piece in the bags is not counted")
visit()
expect(last() == "mended 1 pieces for 2500 copper, guessed 2500", "the second visit: paid beside guessed", last())
local again = copy(kept)
start(again)
wearing(500, piece("a", 901, 4, 40))
expect(errands.repair_estimate(obs) == 1000, "over a restart: known", errands.repair_estimate(obs))
visit()
expect(#said == 0 and obs.money == 500 and errands.repair_estimate(obs) == 1000, "too dear: refused, nothing learned and nothing said", last())

start()
wearing(10000, piece("a", 901, 4, 40), piece("b", 999, 6, 40))
visit()
expect(last() == "mended 1 pieces for 1000 copper, guessed nothing yet; 1 more whose cost was not seen", "an item of unknown level is no measure", last())
start()
wearing(10000, piece("a", 901, 4, 40)) answer = "late purse"
visit()
expect(last() == "mended 0 pieces for 0 copper, guessed nothing yet; 1 more whose cost was not seen" and errands.repair_estimate(obs) == 0 and not (kept or {}).errands, "the purse did not move: left out", last())
start()
wearing(10000, piece("a", 901, 4, 40)) answer = "no word"
visit()
expect(last() == "mended 0 pieces for 0 copper, guessed nothing yet; 1 more whose cost was not seen" and errands.repair_estimate(obs) == 0, "no word from the server: nothing learned", last())
-- The purse moves a piece late: the next piece seems to cost both, and is left out as well.
start()
wearing(10000, piece("a", 901, 4, 40), piece("b", 902, 6, 40), piece("c", 903, 8, 40))
local plain, owed = wb.repair, 0
wb.repair = function(npc, guid)
  local had, n = obs.money, id
  local r = plain(npc, guid)
  if n == 0 or owed == 0 and guid == "b" then owed, obs.money = had - obs.money, had else obs.money, owed = obs.money - owed, 0 end
  return r
end
id = 0
visit()
wb.repair = plain
obs.items[1].durability = 40
expect(obs.money == 8000 and last():find("mended 1 pieces", 1, true) and last():find("2 more", 1, true) and errands.repair_estimate(obs) == 1000, "a purse that moves a piece late: both left out, the rate stays right", last() .. " " .. errands.repair_estimate(obs))

-- What else is in the kept file stays, and other shapes do no harm.
start({ errands = { mailboxes = { x = 1 } }, quest = { spots = 1 } })
wearing(10000, piece("a", 901, 4, 40))
visit()
expect(kept.errands.mailboxes.x == 1 and kept.quest.spots == 1 and kept.errands.mending.paid == 1000, "the kept file's other parts stay")
for i, old in ipairs({ 5, "x", {}, { paid = "1", points = 2 }, { paid = 3 }, { paid = 0, points = 0 }, { paid = -4, points = 2 } }) do
  start({ errands = { mending = old } })
  wearing(10000, piece("a", 901, 4, 40))
  local ok, got = pcall(errands.repair_estimate, obs)
  memory.errands.mending_paid = old
  local ok2, got2 = pcall(errands.repair_estimate, obs)
  local ok3 = pcall(visit)
  expect(ok and got == 0 and ok2 and got2 == 0 and ok3 and errands.repair_estimate(obs) == 0 and kept.errands.mending.paid == 1000, "another shape " .. i .. ": as none, and learned anew", tostring(got) .. " " .. tostring(got2))
end
start({ errands = "x" })
wearing(10000, piece("a", 901, 4, 40))
expect(pcall(visit) and kept.errands.mending.paid == 1000, "a kept part of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
