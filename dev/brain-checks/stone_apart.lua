-- No shopping by the hearthstone where it takes the five over the sea or apart (stone_shop.lua): to the nearest smith on
-- foot instead. Toldan's five of residents before Maraudon, 29 Dec 2026, 03:33:57.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moved = {}, 0
local none = function() end
local function base(name, path)
  said, moved = {}, 0
  local t = {
    name = name, log = function(s) said[#said + 1] = s end,
    keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    items = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() moved = moved + 1 return true end, approach = function() return true end,
    path = path,
  }
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function all() return table.concat(said, " | ") end
local AT, SMITH = { x = -1471, y = 2618, z = 76 }, { x = 200, y = 1180, z = 160, entry = 1 }   -- 2,206 yards
-- `opt`: home; homes = the four others' (false: no word); whole; ground = the level on the way; near = the smith's place.
local told
local function round(opt)
  base("Ragdan", function(x, y, z) return { points = { { AT.x, AT.y, AT.z }, { x, y, z } }, length = 2300, partial = opt.whole == false } end)
  told = {}
  wb.tell = function(to, t) told[#told + 1] = to .. ":" .. t end
  wb.services = function() return { opt.near or SMITH } end
  wb.home = function() local h = opt.home return h[1], h[2], h[3] end
  include("field").way_top = function() return opt.ground end
  on_input("instance mara")
  memory.woke = "used"
  if opt.memory then opt.memory() end
  for tick = 1, opt.ticks or 80 do
    local o = { tick = 40000 + tick, time = (40000 + tick) / 4, guid = "0000000000000156", map = 1, x = AT.x, y = AT.y, z = AT.z, facing = 0,
                health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, base_mana = 0, level = 46, class = 1, race = 1, money = 100000,
                free_slots = 20, items = { { entry = 6948, guid = "s", count = 1 } }, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    wb.items = function() return o.items end
    memory.heard, memory.now = memory.heard or {}, o.time
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = AT.x + 2, y = AT.y, z = AT.z, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 46, dead = false }
      memory.heard[string.lower(n)] = { map = 1, z = AT.z, time = o.time, role = ({ "healer", "mage", "hunter", "rogue" })[i], needs = true,
                                        short = i == 3 and "b" or "-", start = "-", close = true }
    end
    decide(o)
    for _, t in ipairs(told) do
      if string.find(t, ":homes", 1, true) and opt.homes then
        for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
          local h = opt.homes[i] or opt.homes[1]
          on_message(n, string.format("home %d %d %d 0", h[1], h[2], h[3]))
        end
        told = {}
        break
      end
    end
  end
end
local HOME = "home by the hearthstone to shop, all five"
local NIJEL, GADGET, SOUTH, MENE = { 1, 200, 1200 }, { 1, -7100, -3700 }, { 0, -857, -567 }, { 0, -3828, -832 }
round({ home = SOUTH, homes = { MENE } })
expect(not has(HOME) and has("off to the smith, 2206 yards") , "our home over the sea: to the smith on foot, 2,206 yards", all())
round({ home = GADGET, homes = { GADGET, GADGET, SOUTH, GADGET } })
expect(not has(HOME) and has("off to the smith, 2206 yards"), "one of us bound elsewhere: the same", all())
round({ home = GADGET, homes = { GADGET } })
expect(has(HOME) and not has("off to the smith"), "all bound in one place on this land: home by the stone, as before", all())
round({ home = GADGET, homes = nil })
expect(has(HOME), "no word of the others' homes: as before", all())
round({ home = SOUTH, homes = { MENE }, ground = 54 })
expect(not has(HOME) and not has("off to the smith") and has("not home by the hearthstone: our home lies over the sea"), "ground of 54 on the way: neither, and why", all())
round({ home = SOUTH, homes = { MENE }, whole = false, ticks = 400 })
expect(not has(HOME) and has("on as we are, the shopping given up"), "no way to the smith: a minute, then on as we are", all())
round({ home = SOUTH, homes = { MENE }, near = { x = -1400, y = 2500, z = 76, entry = 1 } })
expect(not has(HOME) and has("off to the smith"), "a smith near by: there, as before", all())
round({ home = SOUTH, homes = { MENE }, memory = function() memory.shop_home = { map = 1, x = AT.x, y = AT.y } end })
expect(not has(HOME) and has("off to the smith"), "\"once more in our own town\", over the sea: not", all())
round({ home = GADGET, homes = { GADGET }, memory = function() memory.stone_shop = "x" end })
expect(has(HOME), "memory of another shape: no error", all())
if bad > 0 then error("failed: " .. bad) end
