-- Group invites in a crowd (world/band.lua): one at a time, half a minute for
-- an answer, the same name again only after ten minutes.
function include(n) return assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
local band = assert(loadfile(BRAINS .. "/world/band.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

memory = {}
local sent = {}
local names = {}
local declined = 0
wb = { decline_invite = function() declined = declined + 1 end, log = function() end, tell = function() end, invite = function(n) sent[#sent + 1] = n end,
       player_name = function(guid) return names[guid] end }
local units = {}
for i = 1, 40 do
  names[100 + i] = "Mate" .. i
  units[i] = { guid = 100 + i, is_player = true, hostile = false, in_party = false, dead = false, distance = 10, level = 5 }
  memory.band = memory.band or { asked = {} }
end
band.heard("x", "nothing")
memory.band.ours = {}
for i = 1, 40 do memory.band.ours["mate" .. i] = true end
local function obs(tick) return { tick = tick, dead = false, ghost = false, party = {}, guid = 1, level = 5, units = units, is_leader = false } end

for t = 0, 4 * 60 * 5, 8 do band.step(obs(t)) end      -- Five minutes nobody answers.
expect(#sent <= 11 and #sent >= 9, "about two invites a minute while none is taken", #sent)
local seen, twice = {}, false
for _, n in ipairs(sent) do if seen[n] then twice = true end seen[n] = true end
expect(not twice, "no name asked twice in five minutes")

expect(declined == 1, "in no group at the first look: what the server may hold is declined, once", declined)
do
  local other = assert(loadfile(BRAINS .. "/world/band.lua"))()
  local o = obs(3)
  o.party, declined = { { level = 5, online = true, in_view = true } }, 0
  other.step(o)
  expect(declined == 0, "in a group: nothing declined", declined)
end

sent = {}
for t = 4 * 60 * 5 + 8, 4 * 60 * 25, 8 do band.step(obs(t)) end
local again = false
for _, n in ipairs(sent) do if n == "Mate1" then again = true end end
expect(again, "the first one asked again after ten minutes")

sent, memory.band.last = {}, 999999      -- A restart: ticks from zero again.
band.step(obs(16))
expect(#sent == 1, "after a restart the pace starts over", #sent)

if bad > 0 then error(bad .. " wrong") end
