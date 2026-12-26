-- Aku'mai's four fires, three passed over before: lit from the last one, each
-- when the wave before is dead; then the door opens (Guxdan's five, Blackfathom,
-- 2026-12-26 12:03:45 to 12:08:15). And a stop is not given up from inside a
-- combat that is none of ours.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local L = assert(loadfile(BRAINS .. "/dungeon/lever.lua"))()
local function row() return assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances end
local stops
for _, r in pairs(row()) do for _, s in ipairs(r.stops or {}) do if s.name == "the last fire of Aku'mai" then stops = r.stops end end end
local last
for _, s in ipairs(stops) do if s.name == "the last fire of Aku'mai" then last = s end end
local function play(burning, ticks)
  local burns, pressed, said, wave, at = {}, {}, {}, 0, { [21118] = 2, [21119] = 9, [21120] = 15, [21121] = 12 }
  for _, e in ipairs(burning) do burns[e] = true end
  memory = {}
  wb = { stop = function() end, approach = function(g) local e = tonumber(g) local d = at[e] for k in pairs(at) do at[k] = at[k] == d and 2 or 9 end end,
         use_object = function(g) burns[tonumber(g)] = true pressed[#pressed + 1] = tonumber(g) wave = 40 end }
  local use = { say = function(_, t) said[#said + 1] = t end, unready = function() return false end, consume = function() return false end,
                may_use = function() return true end, fires = L.fires and L.fires(stops) or nil }
  local during
  for t = 1, ticks do
    wave = math.max(0, wave - 1)
    local all, objects = true, {}
    for _, e in ipairs({ 21118, 21119, 21120, 21121 }) do
      if not burns[e] then all = false end
      objects[#objects + 1] = { entry = e, guid = tostring(e), ready = not burns[e], distance = at[e], type = 1 }
    end
    objects[#objects + 1] = { entry = 21117, guid = "21117", ready = not (all and wave == 0), distance = 42, type = 0 }
    local n = #pressed
    local fighting = wave > 0
    local on = L.pull({ tick = t, objects = objects, units = {}, in_combat = fighting, moving = false }, last, use)
    if #pressed > n and fighting then during = true end
    if not on then return t, pressed, said, during end
  end
  return nil, pressed, said, during
end
local done, pressed, said, during = play({}, 2000)
expect(done and #pressed == 4 and not during, "none burns: all four, one after another, no press in a fight; the door open", tostring(done) .. " " .. table.concat(pressed, ","))
done, pressed = play({ 21118 }, 2000)
expect(done and #pressed == 3, "the last burns when we come: the other three", tostring(done) .. " " .. table.concat(pressed, ","))
done, pressed = play({ 21119, 21120, 21121 }, 2000)
expect(done and #pressed == 1 and pressed[1] == 21118, "the three burn: the last alone, as before", tostring(done) .. " " .. table.concat(pressed, ","))
-- A chore kept from before this file knew of the others.
memory = { chore = { name = last.name, begun = 1, tries = 1, walk = 0, first = 2, at = 2, last = 9, burns = 2, click = "x" } }
wb = { stop = function() end, approach = function() end, use_object = function() end }
local ok, why = pcall(L.pull, { tick = 100, objects = { { entry = 21118, guid = "a", ready = false, distance = 2 } }, units = {}, in_combat = false }, last,
                      { say = function() end, fires = "x" })
expect(ok, "a chore of another shape: no error", why)
if bad > 0 then error("failed: " .. bad) end
