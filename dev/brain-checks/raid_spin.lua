-- raid/spin.lua: who goes out of the way of one who spins, and who waits for it to end.
local bad, inc = 0, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local marks = {}
wb = { auras = function(guid) return marks[guid] or {} end, log = function() end }
memory = {}
local spin = include("raid/spin")
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function guard(guid, x, target) return { guid = guid, entry = 15984, x = x, y = 0, target = target } end
local me = { guid = "me", x = 0, y = 0, health = 6000, max_health = 6000 }

local a, b = guard("a", 6, "other"), guard("b", 9, "me")
expect(spin.from(me, { a, b }) == nil, "nobody spins: nobody goes")
marks.a = { { spell = 26038 } }
local from, yards = spin.from(me, { a, b })
expect(from == a and yards == 15, "out of the way of the one that spins", yards)
expect(spin.from(me, { a, b }, true) == a, "a tank too, it looks at another")
marks.b, marks.a = { { spell = 26038 } }, nil
expect(spin.from(me, { a, b }, true) == nil, "the tank it looks at stays")
me.health = 2500
expect(spin.from(me, { a, b }, true) == b, "but not with less than half its health")
expect(spin.from(me, { guard("b", 13, "me") }) == nil, "thirteen yards off is out of reach")
expect(spin.wait(me, { a, b }, "b") and not spin.wait(me, { a, b }, "a"), "blades wait while the one we strike spins")
marks.c = { { spell = 26083 } }
expect(spin.on({ guid = "c", entry = 15516 }) and not spin.on({ guid = "c", entry = 1 }), "Sartura's own spin; nobody else's")
if bad > 0 then error("failed: " .. bad) end
