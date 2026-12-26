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
-- The camera is told once it is a pile: the fourth hide in three minutes, not the fourth of the day.
do
  local shown = {}
  wb.show = function(what, n) shown[#shown + 1] = what .. n end
  local function hides(n, apart, free)
    for i = 1, n do
      local t = 1000 + i * apart
      gather.step({ tick = t, presses = {}, free_slots = free or 9, moving = false, units = { { guid = "w" .. i, dead = true, distance = 2, unit_flags = 0x04000000 } } })
      gather.step({ tick = t + 10, presses = { { id = t, spell = 8613, stage = "launched" } }, free_slots = free or 9, moving = false, units = {} })
    end
  end
  begin(8613) hides(3, 100)
  expect(#shown == 0, "three hides: nobody is called", table.concat(shown, " "))
  begin(8613) hides(5, 100)
  expect(#shown == 2 and shown[1] == "skinning120", "from the fourth on, each time", table.concat(shown, " "))
  shown = {} begin(8613) hides(8, 400)
  expect(#shown == 0, "one now and then: nobody", table.concat(shown, " "))
  begin(8613) memory.gather = { tried = {}, skinned = 50 } hides(4, 100)
  expect(#shown == 1, "a store from before: the same", table.concat(shown, " "))
  shown, wb.show = {}, nil
  begin(8613) hides(5, 100)
  expect(said == 5, "a client without the call: no error", said)
end
if bad > 0 then error(bad .. " wrong") end
