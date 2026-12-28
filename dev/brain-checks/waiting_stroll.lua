-- waiting_stroll.lua: the battleground policies while they wait. A fighter queued
-- or benched, and not called to a match, goes to hangout.step; the moment a match
-- calls ("invited") or begins, the hangout is left (hangout.leave) and the match is
-- taken as before; in the match, hangout is never asked again.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local calls, steps, leaves = {}, 0, 0
local none = function() return false end
wb = setmetatable({ name = "me", world_state = function() return 0 end, match_ended = none, mounted = none },
  { __index = function(_, k) return function(a) if k:find("^bg_") then calls[#calls + 1] = k .. " " .. tostring(a) end return true end end })
local combat = setmetatable({ pet_errand = none }, { __index = function() return none end })
local hangout = {
  step = function() steps = steps + 1 return false end,
  leave = function() leaves = leaves + 1 local s = memory.hangout if s then s.job, s.walk = nil, nil end end,
}
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if n == "class" then return {} end
  if n == "emotes" then return { tick = none } end
  if n == "world/hangout" then return hangout end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end

local function obs(t)
  local o = { tick = 8, time = 100, guid = "0000000000000101", race = 1, class = 1, map = 1, x = 700, y = 700, z = 0,
              health = 100, max_health = 100, in_combat = false, moving = false,
              units = {}, objects = {}, auras = {}, party = {}, battlefields = {} }
  for k, v in pairs(t) do o[k] = v end
  return o
end

-- One policy: its name, the field type of its battleground, and the map of its match.
local function stroll_of(name, kind, map)
  local function field(status, time) return { { status = status, type = kind, map = map, time = time or 1 } } end
  local function bg() return table.concat(calls, ",") end
  local function fresh() memory = {} steps, leaves, calls = 0, 0, {} end
  local function seated() memory.hangout = { job = { x = 0, y = 0, z = 0 } } end   -- a place chosen, as hangout keeps it
  assert(loadfile(BRAINS .. "/" .. name .. ".lua"))()

  fresh()
  decide(obs{ time = 100 })
  expect(steps == 1 and leaves == 0 and bg():find("bg_join"), name .. ": waiting joins the queue and hangs out",
         steps .. " " .. leaves .. " " .. bg())

  fresh(); seated()
  decide(obs{ time = 110, battlefields = field("invited") })
  expect(leaves == 1 and steps == 0 and bg():find("bg_enter"), name .. ": called, it is left and the match entered as before",
         leaves .. " " .. steps .. " " .. bg())

  fresh(); seated()
  decide(obs{ time = 120, map = map, battlefields = field("in_progress", 300) })
  local after = leaves
  decide(obs{ time = 121, map = map, battlefields = field("in_progress", 300) })
  expect(after == 1 and steps == 0 and leaves == 1, name .. ": in the match, left at the start and never asked again",
         after .. " " .. leaves .. " " .. steps)

  fresh()
  decide(obs{ time = 130, map = map, battlefields = field("in_progress", 300) })
  expect(steps == 0 and leaves == 0, name .. ": a match begun with no hangout about asks nothing of it",
         steps .. " " .. leaves)

  fresh()
  on_input("bench")
  decide(obs{ time = 200, battlefields = field("queued") })
  expect(steps == 1 and leaves == 0, name .. ": benched and waiting, still hangs out", steps .. " " .. leaves)

  fresh(); seated()
  on_input("bench")
  decide(obs{ time = 210, battlefields = field("invited") })
  expect(leaves == 1 and steps == 0, name .. ": benched and called, left and no stroll", leaves .. " " .. steps)
end

stroll_of("arathi", 3, 529)
stroll_of("warsong", 2, 489)

if bad > 0 then error(bad .. " wrong") end