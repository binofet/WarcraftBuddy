-- One who sends waves from two doors, and comes himself when enough of them have fallen: Nefarian.
--
--   throne.of(stops)             his row (data.lua, `waves`), or nil
--   throne.lead(obs, stop, foes, act)   the leader, once he is spoken to: where all stand now; true while there is
--                                nobody to fight and it is waited for
--   throne.hide(obs, stop, act)  who wears no cloak: behind the throne from the leader's word, or from when he is first
--                                seen, until his landing's flame is out; true while there
--   throne.aside(obs, stop, foes, act)   no tank: out from before him, to our place at his back; act.tank(guid) -> is it one
--                                he looks at me, and a tank lives (act.tanks()): I lead him to where the tanks hold him;
--                                at another who is no tank: out to his side
--   throne.stay(row)   do warriors and rogues stay on him, however many others are up
--   throne.bones(obs, stop, boss, act)   a tank he does not need: to where the fallen rise, before they do, and a shout
--                                that turns them all to it; act: go, stand, near, tanks (names in order), living(name) -> guid,
--                                known, press
--   throne.clear(stop, foes, orders)     near a fifth of his health the place of all but the tanks is another: in the orders too
--   throne.save(obs, stop, foes, act)    a priest: Pain Suppression on his tank; act: tank(guid), priests, me, known, press
--   throne.calm(obs, stop, boss, act)    a warrior: Berserker Rage before his next roar is due
--   throne.home(obs, stop, post, act)    no tank, his waves: back to our place from beyond where the tanks go
--   throne.reach(obs, stop, foes, act)   a healer: to his side, when the tank he looks at is nearly out of reach
--   throne.under(obs, boss)      a tank he does not look at: true while its threat is so near his tank's that it strikes no more
--   throne.hush(obs, known)      a priest he has called: no direct heal is pressed while that is on
--
-- act: go, stand, near, say; lead: set_phase, kills = how many we have killed; hide: cloaked() -> is the cloak worn,
--      behind = where the leader wants all but the tanks, mend() -> a healer's part, for a healer
-- His landing's flame (Spell.dbc 22992) lasts eleven seconds and goes from place to place by leaps of 25 yards; whoever
-- wears no Onyxia Scale Cloak takes 20,000 of it (22993). The guides know one place it does not reach: behind his
-- throne. To go when he is seen is too late: he can be struck, and so is shown to us, only as he lands, the raid was at
-- the doors 37 to 81 yards from the place, and the flame took all 32 without a cloak in seven seconds (31 Dec 06:03:34).
-- He came fourteen seconds after the leader had counted the 42nd of the fallen (06:03:14), the number the guides give:
-- at that one they go, and the tanks, who wear cloaks, end what is left. Whether the place holds is NOT YET SEEN.
local breath = include("raid/breath")
local M = {}
local FLAME, LASTS = 22992, 44                -- ticks: eleven seconds (SpellDuration.dbc)
local CALLED = 23401                          -- Corrupted Healing: direct heals harm whom they are laid on
local DIRECT = { "Flash Heal", "Greater Heal", "Heal", "Lesser Heal", "Prayer of Healing", "Binding Heal", "Circle of Healing" }

function M.of(stops)
  for _, s in ipairs(stops or {}) do if s.waves then return s end end
end

local function seen(obs, entry)
  for _, u in ipairs(obs.units or {}) do if u.entry == entry and not u.dead then return u end end
  for _, u in ipairs(rawget(wb, "foes") and wb.foes(200) or {}) do if u.entry == entry and not u.dead then return u end end
end

function M.lead(obs, stop, foes, act)
  local c = memory.call
  if not stop or not stop.waves or type(c) ~= "table" or c.boss ~= stop.boss or not c.chosen or obs.tick < c.chosen then return false end
  local he = seen(obs, stop.boss)
  local t = memory.throne
  if type(t) ~= "table" or t.of ~= c.chosen then
    t = { of = c.chosen, quiet = obs.tick, from = act.kills or 0 } memory.throne = t
    act.say(obs, stop.name .. ": his waves are met beside the throne")
  end
  local fallen = (act.kills or 0) - t.from
  if not t.last and fallen >= (stop.waves.all or math.huge) then
    -- Our first tank out where he is to be met: it stood among us, seventy yards from where he came down, first struck him
    -- six seconds after, and he was at three healers by then; the breath he drew at a fourth killed seventeen (31 Dec 06:36:13).
    t.last = { stand = stop.stand, wait = stop.aside }
    act.say(obs, string.format("%s: %d have fallen, he comes next: who has no cloak goes behind the throne", stop.name, fallen))
  end
  local at = he and stop or t.last or stop.waves
  if t.at ~= at then
    t.at = at
    memory.anchor, memory.behind, memory.changed, memory.stepped = at.stand, at.wait, true, nil
    if he then act.say(obs, string.format("%s himself is here, %.0f s after the talk, at %.0f %.0f %.0f", stop.name, (obs.tick - c.chosen) / 4, he.x or 0, he.y or 0, he.z or 0)) end
  end
  if #foes > 0 then
    t.quiet = obs.tick
    if t.last and not he and not act.near(obs, at.stand, 3) then act.go(obs, at.stand) return true end      -- what is left of them is the other tanks'
    return false
  end
  -- He sits there and talks to us again: the waves are over and lost, or never began.
  if not he and obs.tick - t.quiet > 480 then
    for _, u in ipairs(obs.units or {}) do
      if u.entry == stop.talk and not u.dead and not u.hostile then
        act.say(obs, stop.name .. ": nobody has come for two minutes and he can be spoken to: once more")
        memory.call, memory.throne = nil, nil
        return false
      end
    end
  end
  if (obs.tick - t.quiet) % 240 == 239 then act.say(obs, string.format("%s: nobody to fight for %.0f s", stop.name, (obs.tick - t.quiet) / 4)) end
  if memory.phase ~= "fight" and memory.phase ~= "pull" then act.set_phase(obs, "pull") end
  if not act.near(obs, at.stand, 3) then act.go(obs, at.stand) elseif obs.moving then act.stand(obs) end
  return true
end

function M.hide(obs, stop, act)
  if not stop or not stop.aside or obs.dead or obs.ghost then return false end
  local he = seen(obs, stop.boss)
  if not he then
    memory.his_landing = nil
    if not act.behind or not act.near(act.behind, stop.aside, 1) or act.cloaked() then return false end
    return M.sit(obs, stop, act)
  end
  local l = memory.his_landing
  if type(l) ~= "table" or l.guid ~= he.guid or obs.tick < l.since then
    l = { guid = he.guid, since = obs.tick, burns = nil } memory.his_landing = l
    act.say(obs, string.format("%s seen at height %.0f: %s", stop.name, he.z or 0, act.cloaked() and "my cloak is on, I stay" or "behind the throne"))
  end
  if l.over then return false end
  if act.shadow then act.shadow() end      -- his flame and his breath are of shadow; one potion a fight, and this is it
  for _, a in ipairs(he.guid and wb.auras(he.guid) or {}) do
    if a.spell == FLAME then
      if not l.lit then act.say(obs, string.format("%s: the landing's flame, %.0f s after he was seen", stop.name, (obs.tick - l.since) / 4)) end
      l.lit = obs.tick
    end
  end
  -- Down on our ground and at one of us, he has landed: from then the flame's own time, and from its last sight again.
  local down = he.target and string.find(he.target, "[1-9a-f]") and math.abs((he.z or 999) - stop.stand.z) < 8
  if down and not l.down then l.down = obs.tick end
  local from = l.lit or l.down
  if from and obs.tick - from > LASTS then
    l.over = true
    act.say(obs, string.format("%s: the flame is out, %.0f s after he landed", stop.name, (obs.tick - (l.down or from)) / 4))
    return false
  end
  if act.cloaked() then return false end
  return M.sit(obs, stop, act)
end

-- There a healer goes on healing whom it sees, and does not walk after the others.
function M.sit(obs, stop, act)
  if not act.near(obs, stop.aside, 1.5) then act.go(obs, stop.aside) return true end
  if obs.moving then act.stand(obs) return true end
  if act.mend then
    memory.seeking, memory.mending = nil, nil
    act.mend()
  end
  return true
end

-- After a roar two healers stood beyond his tank and stayed: before him, 25 and 29 yards off, and his tank left its
-- place again and again to turn him from them (31 Dec 06:20:24). His breath reaches 45 yards (Spell.dbc 22539); how wide
-- it is: raid/swap.lua, as for the drakes. Not when our place itself lies before him: that is for his tank to mend.
local REACH, WIDE, CLEAR = 45, 50, 60
local function place(stop, he)
  local b = stop.bones
  return b and b.leave and stop.off_bones and (he.max_health or 0) > 0 and he.health / he.max_health <= b.leave and stop.off_bones or stop.wait
end
function M.clear(stop, foes, orders)
  if not stop.off_bones or not orders or not orders.behind then return end
  for _, u in ipairs(foes) do
    if u.entry == stop.boss and not u.dead and place(stop, u) == stop.off_bones and (orders.behind.x - stop.wait.x) ^ 2 + (orders.behind.y - stop.wait.y) ^ 2 < 1 then orders.behind = stop.off_bones end
  end
end
function M.aside(obs, stop, foes, act)
  -- A tank half raised is worth more than two seconds aside: one was broken off by this walk (31 Dec 09:41:07).
  local f = obs.casting_spell and wb.spell and wb.spell(obs.casting_spell)
  if f and f.name == "Rebirth" then return false end
  local he
  for _, u in ipairs(foes) do if u.entry == stop.boss and not u.dead then he = u end end
  if he and he.x and he.target and string.find(he.target, "[1-9a-f]") and not act.tank(he.target) and not obs.dead and not obs.ghost and act.tanks and act.tanks() then
    return M.astray(obs, stop, he, act)
  end
  memory.astray = nil
  if not he or not he.x or not he.target or not act.tank(he.target) or obs.dead or obs.ghost then memory.before_him_now = nil return false end
  local off, far = breath.off(obs, he, obs.x, obs.y), math.sqrt((he.x - obs.x) ^ 2 + (he.y - obs.y) ^ 2)
  local back = place(stop, he)
  local ours = breath.off(obs, he, back.x, back.y)
  if not off or not ours then return false end
  if ours < CLEAR or off > CLEAR or far > REACH + 5 then memory.before_him_now = nil return false end
  if off < WIDE and far < REACH and not memory.before_him_now then
    memory.before_him_now = true
    wb.log(string.format("BEFORE HIM: %.0f degrees off, %.0f yards: to our place at his back", off, far))
  end
  if not memory.before_him_now then return false end
  act.go(obs, back)
  return true
end

-- His tank dead, he went to a warlock who stood among us and stayed there, then to two more, and one breath took nine and
-- the next five (31 Dec 08:09:43 to 08:10:07). So who has him brings him to the tanks, and nobody else stays before him.
function M.astray(obs, stop, he, act)
  if memory.astray ~= he.target then
    memory.astray = he.target
    if he.target == obs.guid then wb.log("ASTRAY: he looks at me, who am no tank: I lead him to where the tanks hold him") end
  end
  if he.target == obs.guid then
    if act.near(obs, stop.stand, 3) then if obs.moving then act.stand(obs) end return false end
    act.go(obs, stop.stand)
    return true
  end
  local off, far = breath.off(obs, he, obs.x, obs.y), math.sqrt((he.x - obs.x) ^ 2 + (he.y - obs.y) ^ 2)
  if not off or off > CLEAR or far > REACH + 5 then memory.before_him_now = nil return false end
  if off >= WIDE and not memory.before_him_now then return false end
  if not memory.before_him_now then
    memory.before_him_now = true
    wb.log(string.format("BEFORE HIM: %.0f degrees off, %.0f yards, he looks at one who is no tank: out to his side", off, far))
  end
  local his = breath.toward(obs, he)
  local spot, best = nil, nil
  for way = -1, 1, 2 do
    local dir = his + way * math.rad(90)
    local p = { x = he.x + 15 * math.cos(dir), y = he.y + 15 * math.sin(dir), z = he.z }
    local d = (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2
    if not best or d < best then spot, best = p, d end
  end
  act.go(obs, spot)
  return true
end

-- Two stay with him: the one he looks at and the first other who lives. Of the rest only the warriors gather his fallen,
-- one after the other, each behind his Shield Wall. Fifty who rise go for whoever stands nearest and swing at once, 230 a
-- blow: one without a wall was dead a second after they rose, three within three seconds of their shout (31 Dec 10:26:21,
-- 10:05:39). In one heap they lost 115,000 in five seconds, spread out 35,000. So the first has his wall up before
-- they rise (`wall`: he loses 0.25 to 0.4 in a hundred a second there, the wall stands twelve), and the next stays away
-- until the first one's six seconds (Spell.dbc 1161) are over.
local SHOUT, WALL, SHOUTS = "Challenging Shout", "Shield Wall", 24
local function walled(guid)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.name == WALL then return true end
  end
  return false
end
-- The blades (not his spare tanks) stay on him while his fallen are up; mages, warlocks and hunters burn those (the owner,
-- 31 Dec). The common rule keeps warriors and rogues away from eight foes and more, and so from him as well: in the forty
-- seconds after they rose seven of them did 1,000 to 6,000 to him, 33,000 in the one try they stayed, which killed him.
function M.stay(row) return row ~= nil and row.bones ~= nil end

function M.bones(obs, stop, boss, act)
  local b = stop.bones
  if not b or obs.dead or obs.ghost or boss.target == obs.guid or (boss.max_health or 0) <= 0 then return false end
  local part = boss.health / boss.max_health
  if part > b.at then memory.bones = nil return false end
  if obs.class ~= 1 then return false end
  local class = { [obs.guid] = 1 }
  for _, m in ipairs(breath.allies(obs)) do class[m.guid or 0] = m.class end
  local next_one, turn, n = nil, 0, 0
  for _, name in ipairs(act.tanks) do
    local guid = act.living(name)
    if guid and guid ~= boss.target then
      if not next_one then next_one = guid elseif class[guid] == 1 then n = n + 1 if guid == obs.guid then turn = n end end
    end
  end
  if turn == 0 then return false end
  local s = type(memory.bones) == "table" and memory.bones or { since = obs.tick }
  memory.bones = s
  local id = act.known(WALL)
  local ready = id and (wb.cooldown and type(id) == "number" and wb.cooldown(id) or 0) <= 0
  local on = walled(obs.guid)
  local up, close, nearest = 0, 0, nil
  for _, u in ipairs(obs.units or {}) do
    if u.entry == b.entry and not u.dead then
      up = up + 1
      if not nearest or u.distance < nearest.distance then nearest = u end
      if u.distance < 10 and u.target ~= obs.guid then close = close + 1 end      -- ten yards: the shout's own (Spell.dbc 1161)
    end
  end
  if up > 0 then
    s.risen = s.risen or obs.tick
    if s.shouted then
      if s.stood then return false end
      s.stood = true
      return act.known("Last Stand") and act.press(obs, "Last Stand") or false
    end
    if obs.tick - s.risen < (turn - 1) * SHOUTS or not act.known(SHOUT) or not on and not ready then return false end
    if close < 3 then
      if turn == 1 or up < 5 or not nearest.x then return false end
      act.go(obs, nearest)
      return true
    end
    if not on then return act.press(obs, WALL) or false end
    if act.press(obs, SHOUT) then
      s.shouted = true
      wb.log(string.format("BONES: %s behind my wall, %d of them by me at others", SHOUT, close))
      return true
    end
    return false      -- they are up: whom I hold is the leader's word
  end
  if s.risen or turn > 1 or not on and not ready then return false end
  if not s.said then s.said = true wb.log("BONES: he is nearly at a fifth, I wait where his fallen rise") end
  if part <= b.wall and not on and act.near(obs, b, 8) and act.press(obs, WALL) then
    wb.log("BONES: my wall is up before they rise")
    return true
  end
  if not act.near(obs, b, 4) then act.go(obs, b) elseif obs.moving then act.stand(obs) end
  return true
end

-- Thirteen of us rain 20,000 a second on them in one heap, and they have about 290,000 in all (31 Dec 09:39:45). Their rain began
-- five seconds after they rose, or not for twenty (10:26:20: the common rule waits until most are on a tank). So it falls
-- on the place before they rise (`rain`: three to five seconds before), and then wherever most of them stand.
local RAIN = { [3] = "Volley", [8] = "Blizzard", [9] = "Rain of Fire" }
local FAR, HEAP = 29.5, 5      -- 30 yards: the three spells' own (Spell.dbc 27618, 19474); a heap: raid.lua's crowd
function M.rain(obs, stop, foes, act)
  local b, name = stop.bones, RAIN[obs.class or 0]
  if not b or not b.rain or not name or obs.dead or obs.ghost or not act.cast_at then return false end
  local he, bones = nil, {}
  for _, u in ipairs(foes) do
    if u.entry == stop.boss and not u.dead then he = u elseif u.entry == b.entry and not u.dead and u.x then bones[#bones + 1] = u end
  end
  if not he or (he.max_health or 0) <= 0 or he.health / he.max_health > b.rain then memory.rain = nil return false end
  local s = type(memory.rain) == "table" and memory.rain or {}
  memory.rain = s
  if #bones > 0 then s.risen = true end
  local at, most = nil, 0
  if #bones == 0 then
    if s.risen then return false end
    at = b
  else
    for _, u in ipairs(bones) do
      local n = 0
      for _, v in ipairs(bones) do if (u.x - v.x) ^ 2 + (u.y - v.y) ^ 2 < 64 then n = n + 1 end end
      if n > most then at, most = u, n end
    end
    if most < HEAP then return false end
  end
  local id = act.known(name)
  if not id then return false end
  -- Whatever mana is left goes into this: at 20% five mages stood with their wands in hand (31 Dec 11:00:21). The server
  -- says when it is too little.
  for _, p in ipairs(obs.presses or {}) do if p.spell == id and p.stage == "failed" and (p.age or 9) < 3 then return false end end
  if obs.casting_spell or act.channeling and act.channeling() then return true end
  if s.at and obs.tick >= s.at and obs.tick - s.at < 6 then return true end
  if obs.moving then act.stand(obs) return true end
  local d = math.sqrt((at.x - obs.x) ^ 2 + (at.y - obs.y) ^ 2)
  if d > FAR + 8 then return false end
  local k = d > FAR and FAR / d or 1
  s.at = obs.tick
  if not s.said then
    s.said = true
    wb.log(string.format("RAIN: %s where they rise, %s", name, #bones == 0 and "before they do" or #bones .. " are up"))
  end
  return act.cast_at(id, obs.x + (at.x - obs.x) * k, obs.y + (at.y - obs.y) * k, at.z) and true or false
end

-- Four priests know it and in three tries nobody pressed it once. It takes two fifths off for eight seconds (Spell.dbc
-- 33206). For the warriors' call, under which his tank takes three tenths more, and for a breath with a blow behind it:
-- 6,084 and 2,330 within two seconds (31 Dec 08:09:43), more than a tank has who is not nearly whole. One at a time, the
-- priests in turn half a second apart; when it is ready again the client knows, or three minutes.
local CALL, SAVE, WAIT = 23397, "Pain Suppression", 720
function M.save(obs, stop, foes, act)
  if obs.class ~= 5 or obs.dead or obs.ghost then return false end
  local he, his
  for _, u in ipairs(foes) do if u.entry == stop.boss and not u.dead then he = u end end
  if not he or not he.target or not act.tank(he.target) then memory.his_need = nil return false end
  for _, a in ipairs(breath.allies(obs)) do if a.guid == he.target and not a.dead then his = a end end
  -- Whoever gathers his fallen behind his wall needs it more than his tank does.
  local b, gathers = stop.bones, false
  if b and b.wall and (he.max_health or 0) > 0 and he.health / he.max_health <= b.wall then
    for _, a in ipairs(breath.allies(obs)) do
      if not gathers and not a.dead and a.guid ~= he.target and act.tank(a.guid) and a.x and (a.max_health or 0) > 0 and a.health / a.max_health < 0.7 and
         (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < 225 and walled(a.guid) then his, gathers = a, true end
    end
  end
  if not his or (his.max_health or 0) <= 0 then memory.his_need = nil return false end
  local on, called = false, false
  for _, a in ipairs(wb.auras(his.guid) or {}) do
    local f = wb.spell(a.spell)
    on = on or f and (f.name == SAVE or f.name == WALL and not gathers)
    called = called or a.spell == CALL
  end
  local part = his.health / his.max_health
  if on or not (called or gathers or part < 0.5 or part < 0.75 and he.casting_spell == stop.breath) then memory.his_need = nil return false end
  local since = type(memory.his_need) == "number" and memory.his_need <= obs.tick and memory.his_need or obs.tick
  memory.his_need = since
  local id, last, turn = act.known(SAVE), memory.suppressed, 1
  if not id or last and obs.tick >= last and obs.tick - last < WAIT then return false end
  for i, name in ipairs(act.priests) do if name == act.me then turn = i end end
  if obs.tick - since < (turn - 1) * 2 or not act.press(obs, SAVE, his.guid) then return false end
  memory.suppressed = obs.tick
  wb.log(string.format("SAVE: Pain Suppression on %s at %.0f%%%s", gathers and "who gathers the bones" or "his tank", part * 100, called and ", called" or ""))
  return true
end

-- Pressed as the roar began it came too late whenever another press held the second and a half they share: nobody had it on
-- at 08:28:08, his tank ran in among us, and seven seconds later one breath killed eleven (31 Dec). From one roar to the
-- next are 25 to 34 seconds (21 of them, in two tries); it lasts ten.
local DUE = 25 * 4
function M.calm(obs, stop, boss, act)
  if not stop.roar or obs.class ~= 1 then return false end
  local r = type(memory.his_roar) == "table" and memory.his_roar or {}
  if r.of ~= boss.guid or r.at and obs.tick < r.at then r = { of = boss.guid } end
  memory.his_roar = r
  local now = boss.casting_spell == stop.roar
  if now then r.at = obs.tick end
  if not now and not (r.at and obs.tick - r.at >= DUE) then return false end
  return act.known("Berserker Rage") and act.press(obs, "Berserker Rage") or false
end

-- The tanks go no farther from our place than eighteen yards (raid.lua, `strays`). Seven who deal damage went on to the
-- doors, thirty to seventy yards, and died there alone (31 Dec 07:10:01 to 07:11:32). Who comes back brings it along.
local OUT = 18
function M.home(obs, stop, post, act)
  local w = stop.waves
  local function far(p, yards) return (obs.x - p.x) ^ 2 + (obs.y - p.y) ^ 2 > yards ^ 2 end
  if obs.dead or obs.ghost or not w or not post or (post.x - w.stand.x) ^ 2 + (post.y - w.stand.y) ^ 2 > 1 then memory.to_us = nil return false end
  if far(w.stand, OUT) and far(w.wait, OUT) then
    if not memory.to_us then wb.log(string.format("HOME: %.0f yards from our place: back, and what I fight comes along", math.sqrt((obs.x - w.stand.x) ^ 2 + (obs.y - w.stand.y) ^ 2))) end
    memory.to_us = true
  elseif not far(w.stand, OUT - 6) or not far(w.wait, OUT - 6) then memory.to_us = nil end
  if not memory.to_us then return false end
  act.go(obs, w.wait)
  return true
end

-- A heal reaches forty yards. His tank was driven off by his roar, he after it, and one of eight had it in reach: five
-- tanks were dead in thirty-seven seconds (31 Dec 07:12:24). To his flank, not his front and not his tail.
local FAR, NEAR, SIDE = 34, 26, 100
function M.reach(obs, stop, foes, act)
  local he, his
  for _, u in ipairs(foes) do if u.entry == stop.boss and not u.dead then he = u end end
  if he and he.x and he.target and act.tank(he.target) then
    for _, a in ipairs(breath.allies(obs)) do if a.guid == he.target and not a.dead then his = a end end
  end
  if not his or not his.x or obs.dead or obs.ghost or obs.casting_spell and obs.casting_spell ~= 0 then memory.to_flank_of = nil return false end
  local far = math.sqrt((his.x - obs.x) ^ 2 + (his.y - obs.y) ^ 2)
  if far > FAR and not memory.to_flank_of then
    memory.to_flank_of = true
    wb.log(string.format("REACH: his tank is %.0f yards from me: to his side", far))
  elseif far < NEAR and memory.to_flank_of then memory.to_flank_of = nil act.stand(obs) end
  if not memory.to_flank_of then return false end
  local gaze, spot, best = math.atan2(his.y - he.y, his.x - he.x), nil, nil
  for way = -1, 1, 2 do
    local dir = gaze + way * math.rad(SIDE)
    local p = { x = he.x + 15 * math.cos(dir), y = he.y + 15 * math.sin(dir), z = he.z }
    local d = (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2
    if not best or d < best then spot, best = p, d end
  end
  act.go(obs, spot)
  return true
end

-- No taunt brings him back, so he is not drawn away in the first place. He leaves his tank for one beside him at 110% of
-- its threat, the game's own rule; a list a second old and a blow in the air are the rest.
function M.under(obs, boss)
  local list = rawget(wb, "threat") and wb.threat(boss.guid)
  if not list or not list.holder or list.holder == obs.guid or (list.age or 0) >= 3 then memory.near_his = nil return false end
  local his, mine
  for _, e in ipairs(list) do
    if e.guid == list.holder then his = e.threat end
    if e.guid == obs.guid then mine = e.threat end
  end
  if not his or not mine or mine <= his * 0.9 then memory.near_his = nil return false end
  if not memory.near_his then
    memory.near_his = true
    wb.log(string.format("UNDER: my threat is %.0f%% of his tank's: I strike no more till it is under 90%%", mine / math.max(his, 1) * 100))
    if rawget(wb, "stop_attack") then wb.stop_attack() end
  end
  return true
end

function M.hush(obs, known)
  if obs.class ~= 5 then return false end
  local on = false
  for _, a in ipairs(wb.auras(obs.guid) or {}) do on = on or a.spell == CALLED end
  if on ~= (memory.hushed or false) then
    memory.hushed = on or nil
    wb.log(on and "CALLED: direct heals harm, Renew and Shield alone" or "CALLED: over, all heals again")
  end
  if not on then return false end
  memory.camp_at = memory.camp_at or {}
  for _, name in ipairs(DIRECT) do
    local id = known(name)
    if id then
      memory.camp_at[id] = obs.tick
      if obs.casting_spell == id and rawget(wb, "cancel") then wb.cancel(id) end
    end
  end
  return true
end

return M
