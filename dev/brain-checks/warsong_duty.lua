-- warsong_play.lua against a stand-in for the harness: the duty is written to
-- the log at each change and only then, with the two flags and the teammates
-- known; a match's end forgets it, so the next match begins with a line.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local none = function() return false end
local lines, flags, ended = {}, {}, false
wb = setmetatable({ world_state = function(id) return flags[id] or 1 end, match_ended = function() return ended end,
                    mounted = none, auras = function() return {} end, move_to = function() return true end,
                    log = function(text) lines[#lines + 1] = text end },
  { __index = function() return function() return true end end })
local combat = setmetatable({ pick = function() end, spot = function(_, place) return place end },
                            { __index = function() return none end })
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if n == "class" then return {} end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local warsong = include("warsong_play")

-- An Alliance warrior in the middle of the field; 2338 is its own flag's state, 2339 the Horde's.
local auras, units = {}, {}
local function tick(time)
  warsong.play({ tick = 1, time = time, guid = "0000000000000101", race = 1, class = 1, map = 489,
                 x = 1230, y = 1470, z = 310, health = 100, max_health = 100, in_combat = false, moving = false,
                 units = units, objects = {}, auras = auras, party = {},
                 battlefields = { { status = "in_progress", type = 2, map = 489, time = 300 } } })
end
local function duties()
  local out = {}
  for _, text in ipairs(lines) do if string.sub(text, 1, 5) == "duty " then out[#out + 1] = text end end
  return out
end

memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false } }
tick(100)
local d = duties()
expect(#d == 1 and d[1] == "duty attack, was nil: ours home, theirs home, 0 known", "the first duty of a match is written down", d[1])
for i = 1, 40 do tick(100 + i / 4) end
expect(#duties() == 1, "ten seconds on the same duty: no second line", #duties())

warsong.heard("m1", "at 0000000000000201 5 1200.0 1470.0 310.0 0.90 0")
auras, flags = { { spell = 23333 } }, { [2339] = 2 }
tick(111)
d = duties()
expect(#d == 2 and d[2] == "duty carry, was attack: ours home, theirs carried, 1 known", "a change is written with the flags and who is known", d[2])
flags = { [2339] = 2, [2338] = 3 }
tick(112)
expect(#duties() == 2, "the flags change, the duty does not: no line", #duties())

ended = "horde"
tick(113)
expect(lines[#lines] == "match over: horde won" and #duties() == 2, "the end of the match is no duty", lines[#lines])
ended, auras, flags = false, {}, {}
tick(400)
d = duties()
-- The teammate was last heard from five minutes ago: no longer counted.
expect(#d == 3 and d[3] == "duty attack, was nil: ours home, theirs home, 0 known", "the next match begins with a line", d[3])

-- Our flag is out and its thief comes within reach: a hunt duty_of did not
-- choose. The line says so; the duty itself is plain "hunt".
flags, lines = { [2338] = 2 }, {}
units = { { guid = "0000000000000901", is_player = true, race = 2, class = 1, health = 100, max_health = 100, distance = 30,
            x = 1230, y = 1500, z = 310, auras = { { spell = 23335 } } } }
tick(401)
d = duties()
expect(#d == 1 and d[1] == "duty hunt (in sight), was attack: ours carried, theirs home, 0 known", "the thief within reach is a hunt in sight", d[1])
expect(memory.warsong.duty == "hunt", "the duty itself stays hunt", memory.warsong.duty)
tick(402)
expect(#duties() == 1, "still in sight: no second line", #duties())
units = {}
tick(403)
d = duties()
expect(#d == 2 and string.find(d[2], "was hunt (in sight)", 1, true) and not string.find(d[2], "duty hunt (in sight)", 1, true),
       "out of sight again: duty_of's own choice is written", d[2])

-- Memory kept from before this change has no duty_told: one line, no error.
lines = {}
memory = { warsong = { now = 100, queued_at = -100, deaths = 0, told_end = false, duty = "guard", peers = {}, team = {} } }
tick(100)
expect(#duties() == 1, "memory from before the change: one line", #duties())

if bad > 0 then error(bad .. " wrong") end
