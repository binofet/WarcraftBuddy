-- Razorgore's egg room. He may not die while an egg is whole: he bursts and
-- everybody is dead. One of us takes the Orb of Domination, and with it him,
-- for 90 seconds; he then walks from egg to egg and breaks them (Destroy Egg:
-- 10 yards, three seconds, once in seven). A minute later the same hand may
-- take the orb again, so two take turns and the rest stand in for the dead.
-- The leader says whose turn it is and which eggs are gone; the hand tells it
-- what came of it. All the others fight what comes in meanwhile.
--
-- He wakes with the guards at the orb, not with the orb (15:46, 23 Dec 2026: it
-- was only to be taken once all was quiet, so nobody had him and 40 died).
-- So a tank keeps him from the first moment and between two turns.
--
--   leader -> all   ro on <hand | none> <one digit an egg, 1 broken> <tank | none> <1: a hand has him> | ro over | ro off
--   hand -> leader  rg took | rg lost | rg egg <n>
local M = {}
local ORB, EGG, BREAK = 177808, 177807, 19873
local CAST, COOL = 18, 30            -- ticks: three seconds and what blows add to it; seven and a half
local TAKE = 60                      -- fifteen seconds to walk up and take it
local TIRED = 62 * 4                 -- Mind Exhaustion

local function digits(broken, n)
  local t = {}
  for i = 1, n do t[i] = broken[i] and "1" or "0" end
  return table.concat(t)
end
local function count(broken) local n = 0 for _ in pairs(broken) do n = n + 1 end return n end

-- ------------------------------------------------------------- the leader

function M.begin(obs, say)
  if memory.orb then return end
  memory.orb = { broken = {}, rest = {}, misses = 0 }
  say(obs, "the orb: eggs to be broken first, and he is not touched")
end
function M.on() local o = memory.orb return o ~= nil and not o.over end

-- Every tick, fight or not. `alive(name)`: here and on their feet.
-- `guarded`: they who stand at the orb are still up, nobody is sent to it.
function M.lead(obs, orb, alive, tell, say, guarded)
  local o = memory.orb
  if not o then return end
  if o.over then
    if obs.tick % 8 == 0 then tell("ro over") end
    return
  end
  local all = #orb.eggs
  local h = o.hand
  if h and not alive(h) then say(obs, h .. " had the orb and is down") o.hand, h, o.took = nil, nil, nil end
  if h and not o.took and (obs.tick - o.since > TAKE or obs.tick < o.since) then
    o.misses = o.misses + 1
    say(obs, string.format("%s could not take the orb", h))
    o.rest[h], o.hand, h = obs.tick + 80, nil, nil
    -- The last egg gone, it answers nobody.
    if count(o.broken) >= all - 5 then o.over = true say(obs, "the orb answers nobody: he is fought now") return end
  end
  if not (o.keeper and alive(o.keeper)) then
    o.keeper = nil
    for _, name in ipairs(orb.keepers or {}) do if alive(name) then o.keeper = name break end end
    o.told = nil
    say(obs, (o.keeper or "nobody") .. " keeps him while no hand does")
  end
  if not h and not guarded then
    for _, name in ipairs(orb.hands) do
      local free = o.rest[name]
      if alive(name) and not (free and obs.tick < free and free - obs.tick <= TIRED) then h = name break end
    end
    if h then
      o.hand, o.since, o.took, o.none = h, obs.tick, nil, nil
      say(obs, string.format("the orb is %s's, %d of %d eggs broken", h, count(o.broken), all))
      o.told = nil
    elseif not o.none then o.none = true say(obs, "nobody is fit to take the orb") end
  end
  if not o.told or obs.tick - o.told >= 8 or obs.tick < o.told then
    o.told = obs.tick
    tell(string.format("ro on %s %s %s %d", o.hand or "none", digits(o.broken, all), o.keeper or "none", o.took and 1 or 0))
  end
end

-- Three hands refused, not an egg broken, and he is nowhere to be seen: he is
-- dead already (killed while the leader lay dead, 16:10; we stood 15 minutes).
function M.vain(obs, orb, boss)
  local o = memory.orb
  if not o or o.over or o.took or o.misses < 3 or count(o.broken) > 0 then return false end
  if (obs.x - orb.at.x) ^ 2 + (obs.y - orb.at.y) ^ 2 > 400 then return false end
  for _, u in ipairs(obs.units) do if u.entry == boss and not u.dead then return false end end
  for _, g in ipairs(obs.objects or {}) do if g.entry == EGG and g.ready ~= false then return false end end
  return true
end

function M.heard_by_leader(peer, w, orb, tick, say)
  local o = memory.orb
  if not o or o.over then return end
  if w[2] == "egg" then
    local n = tonumber(w[3] or "")
    if n and n >= 1 and n <= #orb.eggs and not o.broken[n] then
      o.broken[n] = true
      say(string.format("egg %d of %d broken by %s", count(o.broken), #orb.eggs, peer))
    end
  elseif w[2] == "whole" then
    o.broken[tonumber(w[3] or "") or 0] = nil
  elseif w[2] == "took" and peer == o.hand then
    o.took, o.misses = tick, 0
    say(peer .. " has him")
  elseif w[2] == "lost" and peer == o.hand then
    say(string.format("%s lost him after %.0f s, %d of %d eggs broken", peer, (tick - (o.took or tick)) / 4, count(o.broken), #orb.eggs))
    o.rest[peer], o.hand, o.took = tick + TIRED, nil, nil
    -- Taken from a living hand before its ninety seconds are up: the last egg is gone.
    -- Told broken, but he ran his time: one of them is whole.
    local held = tonumber(w[3] or "") or tick - (o.took or tick)
    if count(o.broken) >= #orb.eggs * 0.93 and held < 350 then o.over = true say("all eggs broken: he is fought now")
    elseif count(o.broken) >= #orb.eggs then say("all told broken, but one is whole still: once more round") end
  end
end

-- ------------------------------------------------------------- everybody

function M.heard(w, tick)
  if w[2] == "off" then memory.orb_word = nil return end
  local word = { at = tick, over = w[2] == "over", hand = w[3], broken = {}, keeper = w[5], had = w[6] == "1" }
  for i = 1, #(w[4] or "") do if string.sub(w[4], i, i) == "1" then word.broken[i] = true end end
  memory.orb_word = word
end
-- He is let be: eggs are still whole.
function M.spared(obs, leading)
  if leading then return M.on() end
  local w = memory.orb_word
  return w ~= nil and not w.over and obs.tick >= w.at and obs.tick - w.at < 60
end

-- Is he ours to hold just now? Only the keeper's, and only while no hand has him.
function M.keeps(obs, me)
  local w = memory.orb_word
  return w ~= nil and not w.over and w.keeper == me and not w.had and obs.tick >= w.at and obs.tick - w.at < 60
end

-- The eggs are gone: he is fought, whatever he looks like.
function M.free(obs, leading)
  if leading then return memory.orb ~= nil and memory.orb.over == true end
  local w = memory.orb_word
  return w ~= nil and w.over and obs.tick >= w.at and obs.tick - w.at < 60
end

local function drive(obs, orb, at, tell)
  local s = memory.driving
  local word = memory.orb_word or { broken = {} }
  if s.cast then
    if obs.tick - s.cast < CAST and obs.tick >= s.cast then return end      -- three seconds, standing
  end
  -- What is to be seen of them from where our own body stands: the sixteen
  -- nearest things within 80 yards. One not seen there is gone; of those
  -- farther off we know nothing (one was counted broken and was not, 15:58).
  local seen, edge, things = {}, 78, obs.objects or {}
  if #things >= 16 then edge = math.min(edge, (things[#things].distance or 0) - 1) end
  for _, g in ipairs(things) do
    if g.entry == EGG and g.ready ~= false then
      for i, e in ipairs(orb.eggs) do if (g.x - e[1]) ^ 2 + (g.y - e[2]) ^ 2 < 9 then seen[i] = true end end
    end
  end
  local function known(i) local e = orb.eggs[i] return (e[1] - obs.x) ^ 2 + (e[2] - obs.y) ^ 2 < edge * edge end
  if s.cast then
    s.tries[s.egg] = (s.tries[s.egg] or 0) + 1
    if seen[s.egg] and s.tries[s.egg] < 4 then
      wb.log(string.format("ORB egg %d is still whole after try %d", s.egg, s.tries[s.egg]))
    else
      s.broken[s.egg] = true
      tell("rg egg " .. s.egg)
    end
    s.cast = nil
  end
  local best, how
  for pass = 1, 2 do
    for i, e in ipairs(orb.eggs) do
      -- Second pass: all told broken and he is still ours: what is still to be
      -- seen, and what is too far off to be, once more.
      local open = pass == 1 and not s.broken[i] and not word.broken[i] or
                   pass == 2 and (seen[i] or not known(i)) and (s.again[i] or 0) < 2
      if open and not (s.shut[i] and obs.tick < s.shut[i]) then
        local d = math.sqrt((e[1] - at.x) ^ 2 + (e[2] - at.y) ^ 2 + ((e[3] - at.z) * 2) ^ 2)
        if not best or d < how then best, how = i, d end
      end
    end
    if best then break end
  end
  if not best then
    if at.moving then wb.puppet_stop() end
    return
  end
  local e = orb.eggs[best]
  -- Close up to it: the nearest egg to him is the one that breaks. As near as he gets, if within reach.
  if how > 3.5 and not (how < 8 and s.to == best and s.asked and obs.tick - s.asked >= 8 and not at.moving) then
    if s.to ~= best or not at.moving and (not s.asked or obs.tick - s.asked >= 4 or obs.tick < s.asked) then
      local ok, why = wb.puppet_move(e[1], e[2], e[3])
      s.to, s.asked = best, obs.tick
      if not ok then
        s.shut[best] = obs.tick + 80
        wb.log(string.format("ORB no way for him to egg %d: %s", best, tostring(why)))
      end
    end
    return
  end
  if at.moving then wb.puppet_stop() return end
  if s.last and obs.tick >= s.last and obs.tick - s.last < COOL then return end
  local ok, why = wb.pet_cast(BREAK)
  if ok == false then
    if obs.tick % 8 == 0 then wb.log("ORB Destroy Egg not sent: " .. tostring(why)) end
    return
  end
  if s.broken[best] or word.broken[best] then s.again[best] = (s.again[best] or 0) + 1 end
  s.cast, s.last, s.egg, s.to = obs.tick, obs.tick, best, nil
end

-- The one whose turn it is. True when it used the tick.
function M.hand(obs, me, orb, go, tell)
  if not wb.puppet then return false end
  local guid, x, y, z, moving = wb.puppet()
  if guid then
    if not memory.driving then
      memory.driving = { broken = {}, tries = {}, again = {}, shut = {}, at = obs.tick }
      tell("rg took")
      local bar = {}                                         -- what he can do, for the log (a heal?)
      for _, b in ipairs(wb.pet_spells and wb.pet_spells() or {}) do
        local id = type(b) == "table" and (b.id or b.spell) or b
        local f = tonumber(id) and wb.spell and wb.spell(id)
        bar[#bar + 1] = tostring(id) .. " " .. tostring(f and f.name or "?")
      end
      wb.log("ORB in control of him; his bar: " .. (#bar > 0 and table.concat(bar, ", ") or "nothing"))
    end
    drive(obs, orb, { x = x, y = y, z = z, moving = moving }, tell)
    return true
  end
  if memory.driving then
    -- The last egg takes him from us as it breaks: that one counts.
    local s = memory.driving
    if s.cast and obs.tick - s.cast >= 11 then tell("rg egg " .. s.egg) end
    memory.driving = nil
    tell("rg lost " .. obs.tick - s.at)
    memory.clicked = obs.tick
  end
  local w = memory.orb_word
  if not w or w.over or w.hand ~= me or obs.tick - w.at > 60 or obs.tick < w.at or obs.dead or obs.ghost then return false end
  local at
  for _, g in ipairs(obs.objects or {}) do if g.entry == ORB then at = g end end
  if not at or (at.distance or 99) > 4 then
    if at then if not obs.moving then wb.approach(at.guid, 3) end else go(obs, orb.at) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if obs.casting_spell and obs.casting_spell ~= 0 then wb.cancel(obs.casting_spell) end
  if not memory.clicked or obs.tick < memory.clicked or obs.tick - memory.clicked >= 12 then
    memory.clicked = obs.tick
    wb.use_object(at.guid)
  end
  return true
end
return M
