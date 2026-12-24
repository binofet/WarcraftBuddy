-- The gold that goes back to its owners' mailboxes (mailed.lua): two people, a
-- post that takes an hour, answers that are lost, restarts at the worst time.
function include(n) return assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
local mailed = include("mailed")
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end

local clock, post, serial, people, log
local function person(name, money)
  local p = { name = name, money = money, memory = {}, file = {}, errands = {}, inbox = nil, sends = 0, takes = 0 }
  p.wb = {
    name = name, log = function(t) log[#log + 1] = name .. ": " .. t end,
    kept = function() return copy(p.unsaved or p.file) end,
    keep = function(k) if p.unwritable then return false end p.unsaved, p.saved_at = copy(k), p.saved_at or clock + 10 return true end,
    mail_check = function() end,
    mail_waiting = function()
      for _, m in ipairs(post) do if m.to == name and m.at <= clock and not m.seen then return true end end
      return false
    end,
    mail_list = function()
      p.inbox = {}
      for _, m in ipairs(post) do
        if m.to == name and m.at <= clock then m.seen = true p.inbox[#p.inbox + 1] = { id = m.id, type = 0, subject = m.subject, money = m.money, cod = m.cod or 0, items = {} } end
      end
      serial = serial + 1
      p.errands[#p.errands + 1] = { id = serial, stage = "done" }
      return true, serial
    end,
    mail = function() return p.inbox end,
    mail_send = function(_, to, subject, _, copper)
      serial = serial + 1
      p.sends = p.sends + 1
      if p.deaf then p.deaf = nil return true, serial end                   -- the server never heard it
      p.money = p.money - copper - 30
      post[#post + 1] = { id = serial, to = to, subject = subject, money = copper, at = clock + 3600 }
      if not p.mute then p.errands[#p.errands + 1] = { id = serial, stage = "done" } end
      return true, serial
    end,
    mail_take = function(_, id)
      serial = serial + 1
      p.takes = p.takes + 1
      for i, m in ipairs(post) do if m.id == id then p.money = p.money + m.money table.remove(post, i) break end end
      if not p.mute then p.errands[#p.errands + 1] = { id = serial, stage = "done" } end
      return true, serial
    end,
  }
  return p
end
local function tick(p)
  wb, memory = p.wb, p.memory
  if p.saved_at and clock >= p.saved_at then p.file, p.unsaved, p.saved_at = p.unsaved, nil, nil end    -- the client writes it within ten seconds
  local money = p.fresh and 0 or p.money
  p.fresh = nil
  local used = mailed.step({ time = clock, map = 0, money = money, errands = p.errands }, {}, function() return p.away and nil or "box" end)
  return used
end
local function restart(p) p.unsaved, p.saved_at = nil, nil p.memory, p.errands, p.inbox, p.fresh = {}, {}, nil, true end
local function hold(p) wb, memory = p.wb, p.memory return mailed.copper() end
local function begin(a, m)
  clock, post, serial, log = 1000, {}, 0, {}
  people = { person("Arlen", a or 1463500), person("Mira", m or 1604000) }
  return people[1], people[2]
end
local function run(hours, each)
  for _ = 1, hours * 3600 / 5 do
    clock = clock + 5
    for _, p in ipairs(people) do tick(p) if each then each(p) end end
  end
end
local A, M = 1212778, 1168471
local function home(name, copper)
  local n, sum = 0, 0
  for _, m in ipairs(post) do if m.to == name then n = n + 1 if m.subject == "Sold bag clutter" and m.money == copper then sum = sum + 1 end end end
  return n == 1 and sum == 1
end

-- The plain way.
local a, m = begin()
expect(hold(a) == A, "at first our own sum is held", hold(a))
tick(a) clock = clock + 5 tick(a)
expect(a.sends == 0 and hold(a) == A, "nothing is sent before it is written down", a.sends)
for _ = 1, 4 do clock = clock + 5 tick(a) end
expect(a.sends == 1 and post[1].to == "Mira" and post[1].money == A, "the exact sum to the partner", post[1] and post[1].money)
expect(hold(a) == 0, "gone out: nothing of it held", hold(a))
local least = math.huge
run(1.5, function(p) if not (p.memory.mailed and p.memory.mailed.move) then least = math.min(least, p.money - hold(p)) end end)
expect(least >= 0, "never more held than is in the purse", least)
run(4)
expect(home("Arlen", A) and home("Mira", M) and #post == 2, "both sums lie in their owners' boxes, under the old name", #post)
expect(a.money == 1463500 - A - 60 and m.money == 1604000 - M - 60, "and each purse is short of its sum and two stamps, no more", a.money)
expect(a.sends == 2 and m.sends == 2 and a.takes == 1 and m.takes == 1, "two letters and one opened each: our own stays shut", a.takes)
expect(a.file.mailed.mine == "home" and a.file.mailed.theirs == "back", "written down as done", a.file.mailed.mine)
expect(tick(a) == false and hold(a) == 0, "and it is over", hold(a))
local said = table.concat(log, "\n")
expect(said:find("Arlen: gold back: our 1212778c is in our mailbox again, unopened", 1, true) ~= nil, "said in the log", log[#log])

-- The partner's gold is held from the taking to the posting.
a, m = begin()
m.away = false
local held
run(3, function(p) if p == m and p.memory.mailed and p.memory.mailed.theirs == "here" then held = hold(p) end end)
expect(held and held >= A, "the partner's sum is not for spending meanwhile", held)

-- No answer ever comes: the purse says that it went, and nothing goes twice.
a, m = begin()
a.mute, m.mute = true, true
run(6)
expect(a.sends == 2 and m.sends == 2 and home("Arlen", A) and home("Mira", M), "every answer lost: still once each", a.sends .. " " .. m.sends)

-- The server did not hear it: tried again, ten minutes later.
a, m = begin()
a.deaf = true
run(0.1)
expect(a.sends == 1 and hold(a) == A, "never heard: the sum is still held", hold(a))
run(6)
expect(a.sends == 3 and home("Arlen", A) and home("Mira", M), "and sent again later", a.sends)

-- Restarted right after every letter and every taking, before any answer was seen.
a, m = begin()
do
  local sends, takes = { [a] = 0, [m] = 0 }, { [a] = 0, [m] = 0 }
  run(6, function(p) if p.sends ~= sends[p] or p.takes ~= takes[p] then sends[p], takes[p] = p.sends, p.takes restart(p) end end)
end
expect(a.sends == 2 and m.sends == 2 and home("Arlen", A) and home("Mira", M), "restarts in between: still once each", a.sends .. " " .. m.sends)

-- What cannot be written down is not done; a letter that only looks like it is left alone.
a, m = begin()
a.unwritable = true
run(1)
expect(a.sends == 0, "not written down, not sent", a.sends)
a, m = begin()
post = { { id = 900, to = "Arlen", subject = "Held for you", money = 500, at = 0 }, { id = 901, to = "Arlen", subject = "Travel storage", money = M, at = 0 } }
run(0.5)
expect(a.takes == 0, "other letters stay shut, whatever they hold", a.takes)

-- Too little in the purse: nothing is sent, and it is said.
a, m = begin(900000)
run(0.5)
expect(a.sends == 0 and table.concat(log, "\n"):find("is short of", 1, true) ~= nil, "a purse that is short sends nothing", a.sends)

-- Nobody else is touched.
local other = person("Brewer", 5000000)
expect(tick(other) == false and hold(other) == 0, "nobody but the four", other.sends)

if bad > 0 then error(bad .. " wrong") end
