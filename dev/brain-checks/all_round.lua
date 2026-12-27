-- dungeon/aloof.lua: who strikes all round himself is learned from the blows (Arcanist Doan's
-- Arcane Explosion, the Library, 2026-12-27 03:20:20: the healer 5 to 7 yards from him all fight).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/aloof.lua"))()
local said, dest, partial = {}, nil, nil
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local me = { x = 456, y = 62, z = 9.6 }
wb = { path = function(x, y) return { partial = partial and partial(x, y), length = gap(me, { x = x, y = y }) } end, sight = function() return true end }
local function say(_, t) said[#said + 1] = t end
local function go(_, p) dest = p end
local FACTS = { [9433] = { name = "Arcane Explosion", range = 0, radius = 10 }, [9435] = { name = "Detonation", range = 30, radius = 30 }, [2] = { name = "Bomb", range = 0, radius = 10 } }
wb.spell = function(id) return FACTS[id] end
-- We stand 5 yards from him, the tank 3 on the other side; every 16 ticks he strikes `spell` on `to`.
local function run(o)
  memory, said, dest = { all_round = o.old }, {}, nil
  me.x, me.y = 456, 57
  local lead = { guid = "tank", x = 456, y = 49, z = 9.6 }
  local boss = { guid = "b", entry = 6487, name = "Doan", x = 456, y = 52, z = 9.6, target = o.on or "tank", targeting_me = false, health = 90, max_health = 100 }
  local mate = { guid = "mage", x = 456, y = o.mate or 58, z = 9.6, in_view = true }
  local hits, last = 0, nil
  for t = 1, 120 do
    local list = {}
    wb.blows = function() return list end
    if t % 16 == 0 then
      list[1] = { by = "b", to = o.to or "me", kind = "spell", spell = o.spell or 9433, amount = 193, landed = true, age = 0.1 }
      if gap(me, boss) <= 10 then hits = hits + 1 elseif list[1].to == "me" then list = {} end
    end
    last = M.step({ guid = "me", tick = t, time = t / 4, x = me.x, y = me.y, z = 9.6, moving = false, units = { boss }, party = { lead, mate } }, o.here or {}, { boss }, lead, go, say)
    if last == "go" and dest and gap(me, dest) > 0 then
      local s = math.min(1.75, gap(me, dest)) / gap(me, dest)
      me.x, me.y = me.x + (dest.x - me.x) * s, me.y + (dest.y - me.y) * s
    end
  end
  return hits, gap(me, boss), last
end
local hits, off, last = run({})
expect(hits == 1 and off >= 11 and last == "out", "struck once, then beyond his ten yards", hits .. " " .. off .. " " .. tostring(last) .. " " .. table.concat(said, " | "))
hits, off = run({ to = "mage" })
expect(off >= 11, "seen on another of ours: we go as well", off)
hits, off = run({ spell = 9435 })
expect(off < 6, "a spell with a range of its own: not learned", off)
hits, off = run({ to = "tank" })
expect(off < 6, "only his own target struck: not learned", off)
hits, off = run({ spell = 2, to = "mage", mate = 80 })
expect(off < 6 and memory.all_round.of[6487] == false, "one struck 28 yards from him: a thrown thing, not round him", off)
hits, off = run({ here = { keep_off = { [6487] = 20 } } })
expect(off >= 21, "the row's own yards go before it", off)
-- A stun without damage: in no list of blows, but worn by us and among his casts.
-- (Archaedas's Ground Tremor, 20 yards, dgh-ulda-pk3, 2026-12-27 04:21:48 to 04:24:10.)
FACTS[6524] = { name = "Ground Tremor", range = 0, radius = 20, duration = 2, effects = { 6, 0, 0 }, auras = { 12, 0, 0 } }
FACTS[3] = { name = "Hammer", range = 10, radius = 0, duration = 2, effects = { 6, 0, 0 }, auras = { 12, 0, 0 } }
FACTS[4] = { name = "Chill", range = 0, radius = 20, duration = 2, effects = { 6, 0, 0 }, auras = { 33, 0, 0 } }
local function stunned(spell, who, cast)
  wb.auras = function(g) return g == who and { { spell = spell, remaining = 1, harmful = true } } or {} end
  wb.casts = function(g) return g == "b" and { { spell = cast or spell, went = true, ago = 1 } } or {} end
  local _, off = run({ to = "tank" })
  wb.auras, wb.casts = nil, nil
  return off
end
off = stunned(6524, "me")
expect(off >= 21, "stunned by one who strikes all round: beyond his twenty yards", off .. " " .. table.concat(said, " | "))
expect(stunned(6524, "mage") >= 21, "seen on another of ours: we go as well")
off = stunned(6524, "tank")
expect(off < 6, "only his own target stunned: not learned", off)
off = stunned(6524, "me", 9433)
expect(off < 6, "a stun he did not cast: not his", off)
off = stunned(3, "me")
expect(off < 6, "a stun with a range, on one: not learned", off)
off = stunned(4, "me")
expect(off < 6, "all round, but no stun: not learned", off)
-- Across a restart: memory gone, the kept file read again, its other keys untouched.
local file = { cleared = { smlib = true } }
wb.kept, wb.keep = function() return file end, function(t) file = t return true end
run({})
expect(file.all_round and file.all_round["6487"] == 10 and file.cleared.smlib, "kept, beside what was kept before")
hits, off = run({})
expect(hits == 0 and off >= 11, "after a restart: out before his first strike", hits .. " " .. off)
file = { all_round = { ["6487"] = "x", y = 3 } }
expect(pcall(run, {}), "a kept file of another shape: no error")
file = { all_round = 5 }
expect(pcall(run, {}), "and another: no error")
wb.kept, wb.keep = nil, nil
for _, old in ipairs({ 5, { of = 3 }, { of = {}, time = "x" }, { of = { [6487] = "y" }, time = 0 } }) do
  local ok, err = pcall(run, { old = old })
  expect(ok, "memory of another shape: no error", err)
end
if bad > 0 then error("failed: " .. bad) end
