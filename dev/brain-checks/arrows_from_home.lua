-- Arrows that nobody sells where we would shop, and that our home does: home by the
-- hearthstone for them (ammo_home.lua). Guxdan's five at the Razorfen Kraul, 2026-12-27.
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
local SMITH, HOME = { x = -4650, y = -2210, z = 89, entry = 1 }, { 1, -1047, -3665 }
local AT = { x = -4475, y = -1705, z = 84 }
-- `opt`: arrows = who sells them; lack = the hunter's letters; cd = the stone's; home; ticks.
local function round(opt)
  base("Ragdan", function(x, y, z) return { points = { { x, y, z } }, length = 600, partial = false } end)
  wb.services = function() return { SMITH } end
  wb.home = function() local h = opt.home or HOME return h[1], h[2], h[3] end
  wb.cooldown = function(id) return id == 8690 and (opt.cd or 0) or 0 end
  wb.sellers = function(item)
    local out = {}
    for _, p in ipairs(item == 2512 and opt.arrows or item == 2516 and opt.shot or {}) do out[#out + 1] = { x = p[1], y = p[2], z = 20, entry = 2 } end
    return out
  end
  wb.items = function() return opt.no_stone and {} or { { entry = 6948, guid = "s", count = 1 } } end
  if opt.memory then opt.memory() end
  on_input("instance rfk")
  memory.woke = "used"
  for tick = 1, opt.ticks or 60 do
    local o = { tick = 40000 + tick, time = (40000 + tick) / 4, guid = "0000000000000156", map = 1, x = AT.x, y = AT.y, z = AT.z, facing = 0,
                health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, base_mana = 0, level = 33, class = 1, race = 1, money = 100000,
                free_slots = 20, items = opt.no_stone and {} or { { entry = 6948, guid = "s", count = 1 } }, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.heard = memory.heard or {}
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = AT.x + 2, y = AT.y, z = AT.z, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 33, dead = false }
      memory.heard[string.lower(n)] = { map = 1, z = AT.z, time = o.time, role = ({ "healer", "mage", "hunter", "rogue" })[i], needs = i == 3 and "vendor" or nil,
                                        short = i == 3 and (opt.lack or "a") or "-", start = "-", close = true }
    end
    if opt.each then opt.each(tick) end
    if opt.word and tick % 4 == 1 then memory.now = o.time on_message("Ragsyn", opt.word) end
    decide(o)
  end
end
local WORD = "nobody sells ammunition by the nearest smith or near us: home by the hearthstone"
local function all() return table.concat(said, " | ") end

round({ arrows = { { -1009, -3652 } } })
expect(has(WORD) and not has("off to the smith"), "nobody near sells arrows, our home does: home by the stone", all())
round({ arrows = { { -1009, -3652 }, { -4600, -2300 } } })
expect(not has(WORD) and has("off to the smith") and not has("brings none"), "the smith's town sells them: there", all())
round({ arrows = { { -1009, -3652 }, { -5200, -1705 } } })
expect(not has(WORD) and not has("brings none"), "a seller 725 yards from us: there", all())
round({ arrows = { { -1009, -3652 } }, shot = { { -4600, -2300 } }, word = "ammo 2" })
expect(has(WORD), "arrows lacked, bullets sold by the smith: home for the arrows", all())
round({ arrows = { { -4600, -2300 } }, shot = { { -1009, -3652 } }, word = "ammo 2" })
expect(not has(WORD) and has("off to the smith"), "arrows lacked and sold by the smith: there", all())
round({ arrows = { { -4600, -2300 } }, shot = { { -1009, -3652 } }, word = "ammo 3" })
expect(has(WORD), "bullets lacked, arrows sold by the smith: home for the bullets", all())
round({ shot = { { -1009, -3652 } }, word = "ammo 2" })
expect(not has(WORD) and has("off to the smith"), "arrows lacked, our home sells bullets only: to the smith", all())
round({ arrows = { { -1009, -3652 } }, lack = "b" })
expect(not has(WORD) and has("off to the smith"), "a broken piece only: to the smith, as before", all())
round({ arrows = {} })
expect(not has(WORD) and has("off to the smith") and has("this round brings none"), "sold nowhere we know: to the smith, and said", all())
round({ arrows = { { -1009, -3652 } }, cd = 900 })
expect(not has(WORD) and has("off to the smith") and has("this round brings none"), "the stone's hour not over: to the smith, and said", all())
round({ arrows = { { -1009, -3652 } }, no_stone = true })
expect(not has(WORD) and has("off to the smith"), "no stone: to the smith", all())
round({ arrows = { { -1009, -3652 } }, home = { 0, -1047, -3665 } })
expect(not has(WORD) and has("off to the smith"), "our home over the sea: to the smith", all())
round({ arrows = { { -1009, -3652 } }, each = function() if type(memory.home_by) == "table" and memory.home_by.since then memory.home_by.failed = true end end })
expect(has(WORD) and has("off to the smith"), "the stone does not take us: to the smith after all", all())
round({ arrows = { { -1009, -3652 } }, memory = function() memory.home_by, memory.shop_far = { failed = true, since = "x" }, "x" end })
expect(has(WORD), "memory of another shape: no error", all())
-- The hunter's own word, and what is bought: two runs' worth.
local camp, sent
local function hunter(sub, left)
  sent = {}
  base("Ragdan", nil)
  wb.item = function(e) return ({ [1] = { class = 2, subclass = sub }, [2] = { class = 6, subclass = sub == 3 and 3 or 2 } })[e] end
  wb.items = function() return { { entry = 1, worn = true, slot = 17, count = 1 }, { entry = 2, count = left } } end
  camp = include("camp")
  local o = { tick = 40, time = 10, class = 3, level = 33, money = 100000, power_type = 0, free_slots = 10, items = wb.items(), x = 0, y = 0, z = 0, map = 1, presses = {}, auras = {}, party = {} }
  include("ammo_home").tell(o, "ragdan", function(to, t) sent[#sent + 1] = to .. ":" .. t end)
  o.tick = 41 include("ammo_home").tell(o, "ragdan", function(to, t) sent[#sent + 1] = to .. ":" .. t end)
  for _, n in ipairs(camp.short(o)) do if n.kind == "a" then return n.want end end
end
local want = hunter(2, 0)
expect(#sent == 1 and sent[1] == "ragdan:ammo 2" and want == 3400, "a bow and no arrow: told once a second, 3,400 wanted", table.concat(sent, ",") .. " " .. tostring(want))
hunter(3, 0)
expect(sent[1] == "ragdan:ammo 3", "a gun: bullets", table.concat(sent, ","))
want = hunter(2, 2500)
expect(#sent == 0 and want == nil, "2,500 arrows: nothing said, nothing bought", table.concat(sent, ",") .. " " .. tostring(want))
if bad > 0 then error("failed: " .. bad) end
