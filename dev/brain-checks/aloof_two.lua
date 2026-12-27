-- Two that strike all round them (the Vault Warders, Uldaman, 2026-12-26
-- 19:31 to 19:35): healer and casters beyond the reach of both, and Archaedas
-- is still shot while they come. (dungeon/aloof.lua)
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/aloof.lua"))()
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local me, said, dest = {}, {}, nil
wb = { path = function(x, y) return { length = gap(me, { x = x, y = y }) } end, sight = function() return true end }
local HERE = { keep_off = { [10120] = 10 } }
local function run(o)
  memory, said, dest = { aloof = o.old }, {}, nil
  me.x, me.y = o.x or 1, o.y or 1
  local lead = { guid = "tank", x = 0, y = 0, z = 0 }
  local function w(guid, x, y, on) return { guid = guid, entry = 10120, name = "Vault Warder", x = x, y = y, z = 0, target = on or "tank", health = 100, max_health = 100, hostile = true } end
  local foes = { { guid = "a", entry = 2748, name = "Archaedas", x = 3, y = 0, z = 0, target = "tank", health = 40, max_health = 100, hostile = true },
                 w("w1", -4, 0), w("w2", o.bx or 9, o.by or 0, o.on) }
  local units = {}
  for _, u in ipairs(foes) do units[#units + 1] = u end
  for k = 0, (o.ring or 0) - 1 do      -- figures round the hall, `ring` of them, 22 yards out
    local a = k * 2 * math.pi / o.ring
    units[#units + 1] = { guid = "f" .. k, entry = 7309, name = "Earthen Custodian", x = 22 * math.cos(a), y = 22 * math.sin(a), z = 0, hostile = true, health = 349, max_health = 349, unit_flags = 0 }
  end
  wb.auras = function(g) return string.sub(g, 1, 1) == "f" and not o.awake and { { spell = 10255 } } or {} end
  local last, moves = nil, 0
  for t = 1, 160 do
    last = M.step({ tick = t, x = me.x, y = me.y, z = 0, moving = false, units = units }, HERE, foes, lead, function(_, p) dest = p end, function(_, s) said[#said + 1] = s end)
    if last == "go" and dest and gap(me, dest) > 0 then
      local s = math.min(1.75, gap(me, dest)) / gap(me, dest)
      me.x, me.y, moves = me.x + (dest.x - me.x) * s, me.y + (dest.y - me.y) * s, moves + 1
    end
  end
  return last, gap(me, foes[2]), gap(me, o.on and lead or foes[3]), gap(me, lead), moves
end
local last, one, two, tank, moves = run({})
expect(last == "out" and one >= 11 and two >= 11, "beyond both", string.format("%s %.1f %.1f", tostring(last), one, two))
expect(tank <= 38 and moves < 40, "within a heal of the tank, and stays", tank .. " " .. moves)
last, one, two = run({ x = 9, y = 1 })
expect(last == "out" and one >= 11 and two >= 11, "from beside the second", string.format("%s %.1f %.1f", tostring(last), one, two))
last = run({ bx = 25, by = 10, on = "other" })
expect(last == "out", "one still on its way, the tank has two on it: no waiting", last)
last, one, two = run({ ring = 12 })
expect(last == "out" and one >= 11 and two >= 11, "figures of stone all round: a place all the same", string.format("%s %.1f %.1f %s", tostring(last), one, two, table.concat(said, " | ")))
last = run({ ring = 12, awake = true })
expect(last == nil and string.find(table.concat(said), "no place beyond", 1, true), "the same ones living: not among them", last)
expect(pcall(run, { old = { guid = 5, entry = "x", back = 0, spot = 1 } }), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
