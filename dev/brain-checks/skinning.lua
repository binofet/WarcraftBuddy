-- Skinning (world/gather.lua): the rank that is known is pressed, and a press the server never answered is no hide.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local known, cast, looted, said = {}, {}, 0, 0
wb = { spellbook = function() return known end, cast = function(id) cast[#cast + 1] = id return true end, stop = function() end, approach = function() end,
       loot = function() looted = looted + 1 end, log = function() said = said + 1 end }
local gather = assert(loadfile(BRAINS .. "/world/gather.lua"))()
local function step(tick, presses)
  return gather.step({ tick = tick, presses = presses or {}, free_slots = 9, moving = false, units = { { guid = "wolf", dead = true, distance = 2, unit_flags = 0x04000000 } } })
end
local function begin(...) memory, cast, looted, said, known = { trades = { want = { [393] = true } } }, {}, 0, 0, {} for _, id in ipairs({ 1752, ... }) do known[#known + 1] = { id = id } end end

begin(8613) step(1)
expect(cast[1] == 8613, "an apprentice presses the first rank", cast[1])
begin(8617) step(1)
expect(cast[1] == 8617, "a journeyman the second, which took its place", cast[1])
step(5, { { id = 7, spell = 8617, stage = "started" } })
expect(#cast == 1 and looted == 0, "waits while it is cast", #cast)
step(12, { { id = 7, spell = 8617, stage = "launched" } })
expect(looted == 1 and said == 1, "then takes the hide", looted)
begin(8617) step(1)
step(12, { { id = 8, spell = 8617, stage = "unknown" } })
expect(looted == 0 and said == 0, "no answer: no hide is counted", looted)
if bad > 0 then error(bad .. " wrong") end
