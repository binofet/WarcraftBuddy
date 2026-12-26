-- world/life.lua's word to honor.lua: when a resident may set off for an honor seller, and
-- when it may not: on the riding trip, on a hand-in trip, in a group, sick, on a leave from its town.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
wb = setmetatable({ log = function() end, name = "Dunbel" }, { __index = function() return function() end end })
local life = include("life")
local bad = 0
local function expect(got, want, what) print(got == want and "ok   " or "WRONG", what) if got ~= want then bad = bad + 1 end end
local seller = { map = 0, x = -846, y = -3508, z = 74 }
local function may(set, more)
  memory = {}
  local obs = { tick = 100, time = 25, map = 0, x = -1210, y = -2734, z = 50, level = 49, race = 8, class = 5, guid = "me", party = {}, auras = {}, units = {}, battlefields = {} }
  life.honor.free(obs)
  for k, v in pairs(set or {}) do memory[k] = v end
  for k, v in pairs(more or {}) do obs[k] = v end
  return life.honor.free(obs) and not life.honor.shut(obs, seller) or false
end
expect(may(), true, "an ordinary hour: may go")
expect(may({ mount = { trip = { of = 1 } } }), false, "on the way to the riding trainer: not")
expect(may({ mount = {} }), true, "no such trip: may go")
expect(may({ life = { leave = { from = "Hammerfall", map = 0, till = 900, to = { name = "x", x = 1, y = 1 } } } }), false, "on a leave from its town: not")
expect(may({ life = { leave = { from = "Hammerfall", map = 0, till = 90, to = { name = "x", x = 1, y = 1 } } } }), true, "the leave is over: may go")
expect(may(nil, { party = { {} } }), false, "in a group: not")
expect(may(nil, { auras = { { spell = 15007 } } }), false, "sick from rising: not")
if bad > 0 then error(bad .. " wrong") end
