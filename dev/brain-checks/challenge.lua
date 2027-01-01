-- The Seven of the Summoners' Tomb (challenge.lua): everyone full, both of Doom'rel's menus gone
-- through, then held by him until the far door opens; asked again after a wipe or for nothing.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local DOOM = "F130002327000001"
local said, w
wb = setmetatable({
  name = "Ragdan", log = function(t) said[#said + 1] = t end,
  keep = function() return true end, kept = function() return nil end,
  spellbook = function() return {} end, spell_count = function() return 0 end, uses = function() return {} end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end, creature = function() return { type = 7 } end,
  friendly = function() return true end,
  attack = function(g) w.struck = w.struck + 1 return true end,
  move_to = function(x, y, z) w.x, w.y, w.z = x, y, z return true end,
  approach = function() w.x, w.y = 1280, -282.2 return true end,
  path = function(x, y, z) return { length = 5, partial = false, points = { { x, y, z } } } end,
  quest_hello = function(g)
    w.hello, w.id = w.hello + 1, w.id + 1
    w.sent = { id = w.id, kind = "quest_hello", stage = "sent", due = w.tick + 2, menu = not w.dumb and { npc = g, options = { { index = 0, text = "Your bondage is at an end" } } } or nil }
    return true, w.id
  end,
  dialog = function() return w.dialog end,
  gossip_select = function(g, i)
    w.picks[#w.picks + 1] = w.dialog.options[1].text
    w.id = w.id + 1
    local first = #w.picks % 2 == 1
    w.sent = { id = w.id, kind = "gossip_select", stage = "sent", due = w.tick + 2,
               menu = first and { npc = g, options = { { index = 0, text = "Continue..." } } } or { npc = g, closed = true, options = {} } }
    if not first then w.begun = w.begun or w.tick end
    return true, w.id
  end,
}, { __index = function() return none end })

local function scene(opt)
  said, w = {}, { x = 1275, y = -276, z = -78, hello = 0, picks = {}, id = 0, struck = 0, dumb = opt.dumb,
                  dialog = opt.stale and { npc = DOOM, options = { { index = 0, text = "of another copy" } } } or nil }
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance brd")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  local at
  for i, s in ipairs(include("instances").instances.brd.stops) do if s.opens == 170577 then at = i end end
  if not at then return nil end
  memory.stop, memory.since = at, 1000
  for tick = 1, opt.ticks or 400 do
    w.tick = tick
    if w.sent and tick >= w.sent.due then w.sent.stage, w.dialog = "done", w.sent.menu or w.dialog end
    for _, f in ipairs(opt.came or {}) do if f == tick then memory.run.pulls = memory.run.pulls + 1 end end   -- one of them came, and it is over
    local gone = opt.gone and tick < opt.gone
    if opt.wipe == tick then memory.run.wipes = 1 end
    local t = tick + 4000
    local o = { tick = t, time = t / 4, guid = "0000000000000342", map = 230, x = w.x, y = w.y, z = w.z, facing = 0,
                health = 5000, max_health = 5000, power = 0, max_power = 1000, power_type = 1, level = 58, class = 1,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = w.sent and { w.sent } or {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    if not opt.absent then
      o.units[1] = { guid = DOOM, entry = 9039, name = "Doom'rel", hostile = false, dead = false, is_player = false, faction = 35, level = 56,
                     health = 9000, max_health = 9000, x = 1281.1, y = -282.2, z = -78.1, unit_flags = 0,
                     distance = math.sqrt((1281.1 - w.x) ^ 2 + (-282.2 - w.y) ^ 2) }
    end
    o.objects[1] = { guid = "F110000000004F31", entry = 170577, name = "Doodad_BlackRockDoors03", type = 0, x = 1262.8, y = -293.8, z = -78.2,
                     distance = 20, ready = not (opt.opens and w.begun and tick - w.begun >= opt.opens) }
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      local c = ({ 5, 8, 3, 4 })[i]
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = not (gone and i == 3), online = true, distance = gone and i == 3 and 0 or 3,
                     x = o.x - 3, y = o.y, z = o.z, health = 3000, max_health = 3000, power = i == 1 and opt.dry and tick < opt.dry and 900 or 3000,
                     max_power = 3000, power_type = c == 4 and 3 or 0, level = 58, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi %d %s 0 0 0 %d 0 0 - 0", gone and i == 3 and 0 or 230, n == "Ragmir" and "healer" or "dps", gone and i == 3 and 0 or 1))
    end
    decide(o)
    if opt.dry and tick == opt.dry - 1 or opt.gone and tick == opt.gone - 1 then w.early = w.hello end
    if memory.stop ~= at and not opt.on then return tick, at end
  end
  return nil, at
end
local function told(text) return table.concat(said, "|"):find(text, 1, true) ~= nil end
local function all() return table.concat(w.picks, ",") .. " | " .. table.concat(said, " | ") end

local done, at = scene({ opens = 100 })
expect(at ~= nil, "Blackrock Depths has the stop that opens the tomb's far door", at)
if not at then error("failed: " .. bad) end
expect(done and w.hello == 1 and #w.picks == 2 and w.picks[2] == "Continue...", "one hello, both menus gone through, and on when the door is open", all())
expect(told("done: the challenge to the Seven, "), "and said, with the seconds", all())
scene({ opens = 100, dry = 60 })
expect(w.early == 0 and #w.picks == 2, "the healer low: not a word before the mana is back", tostring(w.early) .. " " .. all())
scene({ opens = 100, stale = true })
expect(w.picks[1] == "Your bondage is at an end", "a menu of another copy is not taken for his", all())
done = scene({ ticks = 1300 })
expect(done and w.hello == 2 and told("nobody has come for two minutes, and the door is shut"), "nobody comes: asked once more, then on without", w.hello .. " " .. all())
scene({ ticks = 300, wipe = 150 })
expect(w.hello == 2 and #w.picks == 4, "after a wipe he is challenged again", w.hello .. " " .. all())
-- They came each time, and one of us lived to raise the rest: no wipe counted, and still not "nobody came". (Uther's.)
done = scene({ ticks = 1900, came = { 200, 800, 1400 } })
expect(not done and w.hello >= 3 and not told("and the door is shut") and not told("PLACE US"), "they came each time: challenged again, never left", w.hello .. " " .. all())
-- A damage dealer still outside, who says so himself, is waited for. (Uther's.)
scene({ opens = 100, gone = 200 })
expect(w.early == 0 and #w.picks == 2 and told("not without Ragsyn"), "one still outside: not a word before he is here", tostring(w.early) .. " " .. all())
scene({ ticks = 2400, gone = 9999 })
expect(#w.picks == 2 and told("has not come in eight minutes") and not told("PLACE US"), "he never comes: begun after eight minutes, and nobody asks to be placed", all())
done = scene({ dumb = true })
expect(done and w.hello == 3 and told("he has nothing to say to us"), "no menu: three hellos, then on without", w.hello .. " " .. all())
done = scene({ absent = true })
expect(done and told("he is not here"), "nobody there: on without", all())
scene({ dumb = true, on = true, ticks = 900 })
expect(w.struck == 0 and told("Doom'rel left in peace") and not told("back for Doom'rel"), "it came to nothing: he is not struck, sought or gone back for", w.struck .. " " .. all())
if bad > 0 then error("failed: " .. bad) end
