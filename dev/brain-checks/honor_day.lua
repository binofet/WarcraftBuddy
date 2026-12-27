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
-- Near: the inn nearest to the seller is the one nearest to us, or a flight goes there.
local travel, flies = include("travel"), false
local land = { x = -917, y = -3496 }      -- Hammerfall's flight master
travel.by_air = function() return flies, land end
local HAMMERFALL, TARREN, UNDERCITY = { entry = 1, x = -916, y = -3524 }, { entry = 2, x = -5, y = -942 }, { entry = 3, x = 1639, y = 223 }
local inns = { HAMMERFALL, TARREN, UNDERCITY }
wb.services = function() return inns end
expect(life.honor.near({}, seller), true, "at Hammerfall: its seller is near")
inns = { UNDERCITY, TARREN, HAMMERFALL }
expect(life.honor.near({}, seller), false, "at the Undercity: not")
flies = true
expect(life.honor.near({}, seller), true, "a flight we can pay leads there: near")
land = { x = -2, y = -860 }
expect(life.honor.near({}, seller), false, "a flight only as far as Tarren Mill: not")
flies, inns = false, {}
expect(life.honor.near({}, seller), false, "no inn known: not")
-- Stormwind's seller from north of the tunnel: only where its door at Ironforge is near, or flown to.
local IRONFORGE, REFUGE, STORMWIND = { entry = 4, x = -4840, y = -860 }, { entry = 5, x = -1240, y = -2530 }, { entry = 6, x = -8860, y = 670 }
local counter, tunnels, hot = { map = 0, x = -8770, y = 390, z = 100 }, travel.tunnels, travel.hot
travel.tunnels, travel.hot = true, function() return false end
local function at(inn, ...) inns = { inn, ... } return life.honor.near({ map = 0, x = inn.x, y = inn.y, tick = 0 }, counter) end
expect(at(IRONFORGE, REFUGE, STORMWIND), true, "at Ironforge: through the tunnel to Stormwind")
expect(at(REFUGE, IRONFORGE, STORMWIND), false, "in Arathi: not on foot to the tunnel")
travel.by_air = function(_, to) return to.x > -5000, { x = -4821, y = -1155 } end
expect(at(REFUGE, IRONFORGE, STORMWIND), true, "a flight to Ironforge: then through the tunnel")
travel.by_air, travel.hot = function() return false end, function() return true end
expect(at(IRONFORGE, REFUGE, STORMWIND), false, "ground that kills us beyond: not")
travel.tunnels, travel.hot = tunnels, hot
-- A mender in sight, and something worn to nothing.
local MENDER, whole, broken = { npc_flags = 0x1000 + 0x80 }, { worn = true, durability = 5, max_durability = 50 }, { worn = true, durability = 0, max_durability = 50 }
expect(life.mender_here({ items = { whole, broken }, units = { MENDER } }), true, "worn to nothing by a mender: stops there")
expect(life.mender_here({ items = { whole }, units = { MENDER } }), false, "whole gear: goes on")
expect(life.mender_here({ items = { broken }, units = { { npc_flags = 0x80 } } }), false, "no mender in sight: goes on")
expect(life.mender_here({ items = { { durability = 0, max_durability = 50 } }, units = { MENDER } }), false, "a broken piece in the bags: goes on")
if bad > 0 then error(bad .. " wrong") end
