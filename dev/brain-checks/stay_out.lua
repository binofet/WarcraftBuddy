-- "stay_out N" (world/company.lua): for N minutes no board takes our name and no
-- call is answered; a company that is on goes on, and quests, trade and all else
-- go on as before. The end is a wall time in memory.company.out, and in the
-- character's store (wb.keep) too, so it outlives a reload and a restart.

local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end

local bad, t, clock = 0, 1000, 5000
local boards, disk, mails, posts, said = {}, { other = 7 }, {}, {}, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end
local ME = "ann"
local kept_fn = function() return copy(disk) end
local keep_fn = function(k) disk = copy(k) return true end
wb = setmetatable({ name = "Ann",
  log = function(s) said[#said + 1] = s end,
  post = function(b, e) boards[b] = boards[b] or {} boards[b][ME] = e and copy(e) or nil posts[#posts + 1] = { b, e } end,
  posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end return l end,
  posted = function(b, n) return (boards[b] or {})[n] or {} end,
  tell = function(n, text) mails[#mails + 1] = { ME, n, text } end,
  kept = kept_fn, keep = keep_fn,
}, { __index = function() return function() end end })
memory = {}

-- One tick: Chok'sul's meeting place (Loch Modan), holding quest 256, level 20,
-- a Human (Alliance), a free 5. clock goes on over a restart; t begins again.
local function tick(n)
  for _ = 1, n or 1 do
    t, clock = t + 1, clock + 0.25
    include("company").look({ guid = "g-ann", tick = t, time = clock, map = 0, x = -4804, y = -3711, z = 315,
      level = 20, class = 4, race = 1, health = 100, max_health = 100, power_type = 0,
      dead = false, ghost = false, in_combat = false, moving = false, free_slots = 5,
      quests = { { id = 256 } }, party = {}, units = {}, errands = {} })
  end
end
local function until_signed(limit) for _ = 1, limit or 1000 do tick() if boards.company256 and boards.company256[ME] then return true end end return false end
local function signs() local n = 0 for _, p in ipairs(posts) do if p[1] == "company256" and p[2] then n = n + 1 end end return n end
local function restart() memory, inc = {}, {} return include("company") end
local function last_said() return said[#said] or "" end

-- Signs before: our name stands on the board of the quest we hold.
local co = restart()
expect(type(co.input) == "function", "the word's handling, written once in company.lua")
expect(until_signed(), "signs before: our name on the board of the quest we hold")
local s0 = signs()

-- "stay_out 10": the end is a wall time, in memory and in the store.
local at = clock
expect(co.input("stay_out 10", { time = at }), "the word, handled")
expect(memory.company.out == at + 600 and disk.stay_out == at + 600, "the end, kept in memory and in the store", memory.company.out)
expect(last_said():find("10 min", 1, true), "said: out of companies for 10 min", last_said())

-- While it lasts: no sign, the post that stood comes down, and a call is not answered.
tick(600)
expect(signs() == s0 and not (boards.company256 and boards.company256[ME]), "does not sign during, and the post that stood comes down", signs() - s0)
co.heard("Other", "company call CALL1 256 30")
tick()
expect(#mails == 0 and not memory.company.co, "a call that comes during is not answered", #mails)

-- A company that is on goes on: nobody leaves a party over it.
memory.company.co = { id = "CALL1", quest = 256, caller = "other", phase = "meet", at = t, till = t + 1000, heard = t,
                      members = { [ME] = { class = 4, level = 20, role = "other", yes = true } } }
local lines = #said
tick(100)
expect(memory.company.co and memory.company.co.id == "CALL1" and #said == lines, "a company that is on goes on", tostring(memory.company.co))
memory.company.co, disk.company = nil, nil

-- After the time: it signs again.
while clock <= disk.stay_out do tick() end
expect(until_signed() and signs() == s0 + 1, "signs again after", signs() - s0)

-- The time survives an export and import: a restart, and the store says it again.
co = restart()
at = clock
co.input("stay_out 20", { time = at })
expect(disk.stay_out == at + 1200, "the end, exported", disk.stay_out)
co = restart()
tick(700)
expect(memory.company and memory.company.out == disk.stay_out, "the end, imported after a restart", memory.company and memory.company.out)
expect(signs() == s0 + 1, "still out after a restart: no sign", signs() - s0)
local found = false
for _, s in ipairs(said) do if s:find("as before the restart", 1, true) then found = true end end
expect(found, "said that it is out, as before the restart")

-- "stay_out 0" ends it, and the store too.
expect(co.input("stay_out 0", { time = clock }), "the word 0, handled")
expect(memory.company.out == nil and disk.stay_out == nil, "the end, taken out of memory and store")
expect(until_signed(), "and it signs again at once")

-- The wrong word: a clear answer in the log, and nothing stored.
co = restart()
local n = #said
expect(co.input("stay_out abc", { time = clock }) and #said == n + 1, "a word that is not a number: answered in the log", said[#said])
expect(said[#said]:find("stay_out", 1, true) and not (memory.company and memory.company.out), "what was wrong and what is right", said[#said])
expect(co.input("stay_out 200", { time = clock }) and memory.company.out == clock + 7200, "at most 120 minutes, whatever number comes", memory.company.out)
expect(co.input("stay_out -5", { time = clock }) and memory.company.out == nil, "and nothing under it: it ends", memory.company.out)
expect(not co.input("go away", { time = clock }), "another word: not the company's (the policy says unknown input)")

-- An older store has no stay_out: nothing is filled in, and the character is not out.
wb.kept, wb.keep = kept_fn, keep_fn
disk = { other = 7 }
co = restart()
expect(until_signed(), "an older store has none: not out, and it signs")

-- The clock set back 38 hours between two starts (Quasar, 30 Dec): the end lies further off than the word can put it: over.
do
  co = restart()
  co.input("stay_out 20", { time = clock })
  local was = clock
  clock = clock - 38 * 3600
  co = restart()
  if boards.company256 then boards.company256[ME] = nil end
  expect(until_signed(), "set back 38 hours: not out for 38 hours and 20 minutes, it signs", memory.company and memory.company.out)
  clock = was
  co.input("stay_out 0", { time = clock })
end
-- A client without a store: the word lives in memory, until its restart.
wb.kept, wb.keep = nil, nil
co = restart()
expect(co.input("stay_out 5", { time = clock }) and memory.company.out == clock + 300, "handled, stored in memory alone")
tick(700)
expect(not (boards.company256 and boards.company256[ME]), "out, with no store to read from")
co = restart()
tick(700)
expect(boards.company256 and boards.company256[ME], "until its restart: after one, it signs")

if bad > 0 then error(bad .. " wrong") end
print("ok: stay_out, over a reload and a restart")