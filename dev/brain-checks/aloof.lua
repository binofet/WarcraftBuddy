-- dungeon/aloof.lua: healer and shooters beyond the reach of a boss that
-- strikes all round him (Broggok, the Blood Furnace, 2026-12-26 02:42).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/aloof.lua"))()
local said, dest, partial = {}, nil, nil
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local me = { x = 456, y = 62, z = 9.6 }
wb = { path = function(x, y) return { partial = partial and partial(x, y), length = gap(me, { x = x, y = y }) } end, sight = function() return true end }
local function say(_, t) said[#said + 1] = t end
local function go(_, p) dest = p end
local HERE = { keep_off = { [17380] = 30 } }
-- `ticks` of it, we at seven yards a second; `short`: our range, if it draws us in.
local function run(o)
  memory, said, dest = { aloof = o.old }, {}, nil
  me.x, me.y = o.x or 456, o.y or 62
  local lead = { guid = "tank", x = 456, y = 56, z = 9.6 }
  local boss = { guid = "b", entry = o.entry or 17380, name = "Broggok", x = 456, y = 52, z = 9.6, target = o.on or "tank", targeting_me = false, health = o.hp or 90, max_health = 100 }
  local last, moves = nil, 0
  for t = 1, o.ticks or 200 do
    last = M.step({ tick = t, x = me.x, y = me.y, z = 9.6, moving = false, units = { boss } }, HERE, { boss }, lead, go, say)
    local to = last == "go" and dest or last ~= "go" and o.short and gap(me, boss) > o.short and boss
    if to and gap(me, to) > 0 then
      local s = math.min(1.75, gap(me, to)) / gap(me, to)
      me.x, me.y, moves = me.x + (to.x - me.x) * s, me.y + (to.y - me.y) * s, moves + 1
    end
  end
  return last, gap(me, boss), gap(me, lead), moves
end
local last, off, tank, moves = run({})
expect(last == "out" and off >= 31 and off < 33.2, "from beside the tank to beyond his 30 yards", tostring(last) .. " " .. off)
expect(tank <= 38, "within a heal of the tank", tank)
expect(moves <= 30 and #said == 1, "there in eight seconds, said once, and stays", moves .. " " .. table.concat(said, " | "))
expect(math.abs(math.deg(math.atan2(me.y - 52, me.x - 456)) - 90) >= 44, "not behind the tank, where he spews", me.x .. " " .. me.y)
last = run({ entry = 1 })
expect(last == nil and #said == 0, "another boss: nothing", last)
last, off, tank, moves = run({ short = 28 })
expect(last == nil and off <= 32 and moves < 60 and string.find(said[#said], "cannot reach", 1, true), "a range of 28: three tries, then as before", moves .. " " .. table.concat(said, " | "))
partial = function() return true end
last = run({})
expect(last == nil and #said == 1 and string.find(said[1], "no place beyond it", 1, true), "no way out there: said once, as before", table.concat(said, " | "))
partial = function(_, y) return y < 60 end      -- only the tank's own side is open
last, off = run({})
expect(last == "out" and off >= 31, "only the ground behind the tank: there", tostring(last) .. " " .. off)
partial = nil
last = run({ on = "other", hp = 100 })
expect(last == "wait", "on his way, not yet on the tank: out there, and waiting", last)
last = run({ on = "other", hp = 60 })
expect(last == "out", "begun already: no waiting", last)
expect(pcall(run, { old = "x" }) and pcall(run, { old = { guid = "b", back = 0, at = 5, spot = "y", tick = "z" } }), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
