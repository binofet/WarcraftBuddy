-- One who must be fought alone: the raid goes off to where none of his kind is near, and stays until he is alone.
local s = assert(loadfile(BRAINS .. "/raid/standoff.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function back(y) if y <= 200 then return { x = -y, y = 0, z = 0 } end end
local function at(tick, x) return { tick = tick, x = x, y = 0, z = 0 } end
local one, two = { guid = 1, entry = 9, x = 55, y = 0 }, { guid = 2, entry = 9, x = 80, y = 30 }
local m = {}
expect(s.step(m, at(1, 0), { one, two }, back) == nil, "nobody waited for: nothing")
s.begin(m, at(1, 0), one)
local what, p = s.step(m, at(2, 0), { one, two }, back)
expect(what == "go" and p.x == -60, "55 yards from one of them: sixty back", p and p.x)
what, p = s.step(m, at(3, -30), { one, two }, back)
expect(what == "go" and p.x == -60, "half way there: on to the same place", p and p.x)
expect(s.step(m, at(4, -60), { one, two }, back) == "stay", "there: we stay")
expect(s.step(m, at(4000, -60), { one, two }, back) == "stay", "and stay, however long they are together")
local near = { guid = 3, entry = 9, x = -100, y = 40 }
what, p = s.step(m, at(4001, -60), { one, two, near }, back)
expect(what == "go", "one comes near our place: to another", what)
m = {} s.begin(m, at(1, 0), one)
two.x = 200
expect(s.step(m, at(2, 0), { one, two }, back) == nil and m.standoff == nil, "they have parted: the wait is over")
m = {} s.begin(m, at(9, 0), one)
expect(s.step(m, at(2, 0), { one }, back) == nil and m.standoff == nil, "a wait from before a new start is dropped")
m = {} s.begin(m, at(1, 0), one) two.x = 80
expect(s.step(m, at(2, 0), { one, two }, function() return nil end) == "stay", "no way back known: we stay")
assert(bad == 0, "raid_standoff failed")
