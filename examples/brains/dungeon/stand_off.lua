-- They are awake, they do not come, and we do not get at them: what then, when the wait is over.
-- To them, as before, where few stand by; never into a crowd, nor after one nobody can reach.
-- Out by the portal and in again ends such a fight, all five together, if the way is whole and
-- free. While it is not we stand where we are, and look again every ten seconds; not for ever
-- (Thrall): as long again as the wait before, with no blow, and all five go home by the hearthstone
-- and walk back in. It can be used in combat (Spell.dbc, 8690: no "not in combat" among its
-- attributes). Where the stones cannot do it, out by the way though somebody stands by it.
-- (Nordan's five, Scholomance, 28 Dec 2026, 21:25:51 to 21:29:15: thirteen by the nearest, on the
-- floor below; after three minutes the tank went down to them: 47 at once, two dead. Paxdan's
-- five, Lower Spire, the same day, 16:12:02: Quartermaster Zigris in a wall, 8.2 yards from the
-- nearest ground and out of sight, twelve minutes without a blow. Led out by hand on a way that
-- was not whole, all five died to the guards by the entrance.)
local field = include("field")
local M = {}
-- MOST: the fights of our logs to 28 Dec 2026, 21:30, that went on for 160 seconds and more after
-- "to it after three minutes", by how many others stood by the nearest. Three to six: 47 and Zigris;
-- in the 47 nobody died, and never more than five were on us at once. Nine and more: three, with 8, 33 and 47.
M.MOST = 6
local REACH = 5     -- yards: a blow's own reach
local DOOR = 8      -- yards from the exit's middle the way may end: as kept_in.lua, an exit lies in a wall
local MOVED = 3     -- yards: then the way is asked anew (kept_in.lua)
local STEP = 5      -- yards between two places of the way that are asked about: less than any notice (far_body.lua)
local VAIN = 720     -- ticks: three minutes, the wait before it (party.lua, leash)
local ANSWER, SAY = 40, 12   -- ticks for the answers about the stones, and between two askings (homes.lua)
local AGAIN = 40    -- ticks between two looks: as the other words of ours (far_body.lua)

local function planning(w, why) return not w and type(why) == "string" and string.find(why, "planning", 1, true) ~= nil end

-- Nobody gets at it: the way to it ends out of a blow's reach, and it is out of sight.
-- Nil while the way is not known yet.
function M.out_of_reach(obs, u)
  if type(u.x) ~= "number" or type(u.z) ~= "number" or u.moving then return false end
  if not rawget(wb, "path") or not rawget(wb, "sight") or wb.sight(u.guid) ~= false then return false end
  local ok, w, why = pcall(wb.path, u.x, u.y, u.z)
  if not ok then return false end
  if planning(w, why) then return nil end
  local last = type(w) == "table" and type(w.points) == "table" and w.points[#w.points]
  if type(last) ~= "table" or type(last[3]) ~= "number" then return false end   -- no answer is no proof
  return math.sqrt((last[1] - u.x) ^ 2 + (last[2] - u.y) ^ 2 + (last[3] - u.z) ^ 2) > REACH
end

-- Whether `m` has a whole way to the exit with nobody's notice on it; nil while it is not known.
local function free_for(obs, here, m, ways, others)
  local k = ways[m.guid]
  if type(k) ~= "table" or type(k.x) ~= "number" or field.gap(k, m) > MOVED then k = { x = m.x, y = m.y } ways[m.guid] = k end
  if k.way == nil then
    local ok, w, why
    if m.guid == obs.guid then ok, w, why = pcall(wb.path, here.exit.x, here.exit.y, here.exit.z)
    else ok, w, why = pcall(wb.path_from, m.x, m.y, m.z, here.exit.x, here.exit.y, here.exit.z) end
    if ok and planning(w, why) then return nil end
    local last = ok and type(w) == "table" and type(w.points) == "table" and w.points[#w.points]
    k.way = type(last) == "table" and field.gap({ x = last[1], y = last[2] }, here.exit) <= DOOR and w.points or false
  end
  if not k.way then return false, "no whole way there on foot" end
  local p = { m.x, m.y, m.z }
  for _, q in ipairs(k.way) do
    local n = math.max(1, math.ceil(math.sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2) / STEP))
    for i = 1, n do
      local spot = { x = p[1] + (q[1] - p[1]) * i / n, y = p[2] + (q[2] - p[2]) * i / n, z = p[3] + (q[3] - p[3]) * i / n }
      if field.to_spare(obs, others, spot) <= 0 then
        for _, u in ipairs(others) do
          if field.to_spare(obs, { u }, spot) <= 0 then return false, string.format("%s stands by the way", u.name or tostring(u.entry)) end
        end
        return false, "somebody stands by the way"
      end
    end
    p = q
  end
  return true
end

-- The way out for every living one of us. Those in the fight count as well, but not `stuck`, whom
-- nobody gets at; once we are on it they do not: whoever comes after us then is left behind.
-- `blind`: whoever stands by it.
local function free(obs, here, ways, stuck, walking, blind)
  if not here.exit or here.hearth_out or not rawget(wb, "path_from") then return false, "no way out on foot" end
  local others = {}
  for _, u in ipairs(field.others(obs, walking and field.engaged(obs, field.ours(obs)) or {})) do if u.guid ~= stuck and not blind then others[#others + 1] = u end end
  local known = true
  local ok, why = free_for(obs, here, obs, ways, others)
  if ok == false then return false, why elseif ok == nil then known = false end
  for _, m in ipairs(obs.party or {}) do
    if not m.dead and m.online ~= false and (m.health or 2) > 1 then
      if m.in_view == false or type(m.x) ~= "number" or type(m.z) ~= "number" then return false, (m.name or "one of us") .. " is out of our sight" end
      ok, why = free_for(obs, here, m, ways, others)
      if ok == false then return false, why elseif ok == nil then known = false end
    end
  end
  if not known then return nil end
  return true
end

-- Outside. The second time from the same stop it is left for now: no going in and out without end (Thrall).
local function outside(obs, here, say)
  local run = type(memory.run) == "table" and memory.run or {}
  if type(run.stood_off) ~= "table" then run.stood_off = {} end
  local at = tostring(memory.stop or 0)
  run.stood_off[at] = (tonumber(run.stood_off[at]) or 0) + 1
  local stop = type(memory.stop) == "number" and (here.stops or {})[memory.stop]
  if run.stood_off[at] >= 2 and stop then
    say(obs, string.format("out for the second time from stop %d (%s): on past it", memory.stop, stop.name or "?"))
    memory.stop = memory.stop + 1
  end
end

-- Whoever of the five is alive in here with us.
local function with_us(obs, u)
  local list, dead = {}, {}
  for _, n in ipairs(u.party) do
    local said = type(memory.heard) == "table" and memory.heard[n]
    local m
    for _, p in ipairs(obs.party or {}) do if string.lower(p.name or "") == n then m = p end end
    if n == u.me then list[#list + 1] = n
    elseif m and m.dead or type(said) == "table" and said.dead then dead[#dead + 1] = n
    elseif m and m.online ~= false and type(said) == "table" and said.map == obs.map then list[#list + 1] = n end
  end
  return list, dead
end

-- Why not by the stone; the second value: that passes by itself.
local function against(obs, u, list)
  local homes = include("homes")
  local mine = include("by_home").mine(u.holdings(obs))
  if not mine or mine.cd < 0 then return "no hearthstone of our own" end
  if not u.raid and not u.back(mine) then return "our home is not where we walk back from" end
  local waits = mine.cd > 1.5 and string.format("our own hearthstone is ready in %.0f minutes", mine.cd / 60) or nil
  for _, n in ipairs(list) do
    if n ~= u.me then
      local h = homes.of(n, u.now)
      if not h or type(h.cd) ~= "number" then waits = waits or "no word of " .. n .. "'s stone"
      elseif not homes.one(h, mine) then return "the hearthstones lead apart: " .. n
      elseif h.cd < 0 then return n .. " has no hearthstone"
      elseif h.cd > 1.5 then waits = waits or string.format("%s's hearthstone is ready in %.0f minutes", n, h.cd / 60) end
    end
  end
  return waits, waits ~= nil
end

-- No free way out, and no blow for as long as the wait before: home by the stone, all of us here.
-- "stone": the tick is the stone's. "no": it cannot be. Else we wait.
local function home(obs, here, s, near, u, say)
  local after = include("home_after")
  local t = s.home
  if type(t) == "table" and type(t.at) == "number" and type(t.with) == "table" then
    if t.way ~= "foot" then
      local on = after.going(obs, { party = t.with, me = u.me, word = "hs fight", stone = u.stone, begin = u.begin, over = u.over, tell_all = u.tell_all, say = say }, t)
      if t.begun and not t.counted then t.counted = true outside(obs, here, say) end
      if on then return "stone" end
    end
    return t.way == "foot" and "no" or nil
  end
  local health = (obs.health or 0) + (near.health or 0)
  for _, m in ipairs(obs.party or {}) do health = health + (m.health or 0) end
  if type(s.vain) ~= "number" or obs.tick < s.vain or type(s.health) ~= "number" or health < s.health then s.vain = obs.tick end
  s.health = health
  if obs.tick - s.vain < VAIN then return nil end
  local list, dead = with_us(obs, u)
  local no, passes = against(obs, u, list)
  if no and passes then
    if obs.tick % SAY == 0 then u.tell_all("homes") end
    if obs.tick - s.vain >= VAIN + ANSWER and s.waits ~= true then
      s.waits = true
      say(obs, "no free way out and no blow: home by the hearthstone as soon as we can, now " .. no)
    end
    return nil
  end
  if no then
    if s.no ~= no then s.no = no say(obs, "no free way out and no blow, and not home by the hearthstone: " .. no) end
    return "no"
  end
  for _, n in ipairs(dead) do wb.tell(n, "release") end
  s.home = { at = obs.tick, seen = {}, with = list }
  say(obs, string.format("no free way out and no blow in %.0f s: home by the hearthstone, the %d of us here, and in again on foot%s", (obs.tick - s.vain) / 4, #list,
                         #dead > 0 and "; told to release: " .. table.concat(dead, ", ") or ""))
  return "stone"
end

-- The leader, when the wait is over and none has come. `by`: the most others seen by one of them.
-- True: not to them, we go on waiting where we are. "stone": and nothing else this tick.
-- `u`: what the way home needs (home_after.lua).
function M.step(obs, here, foes, leash, by, say, u)
  local near
  for _, u in ipairs(foes) do
    if not u.dead and type(u.x) == "number" and (not near or (u.distance or 0) < (near.distance or 0)) then near = u end
  end
  if not near or not here then return false end
  local s = leash.stand_off
  if type(s) ~= "table" or type(s.ways) ~= "table" then s = { ways = {} } leash.stand_off = s end
  local crowd = by > M.MOST
  if not crowd then
    if s.guid ~= near.guid or type(s.asked) ~= "number" or obs.tick < s.asked or obs.tick - s.asked >= AGAIN then
      local no = M.out_of_reach(obs, near)
      if no ~= nil then s.guid, s.asked, s.stuck = near.guid, obs.tick, no end
    end
    if s.guid ~= near.guid or not s.stuck then return false end
  end
  local way = type(u) == "table" and type(s.why) == "string" and home(obs, here, s, near, u, say) or nil
  if way == "stone" then return way end
  if type(s.looked) == "number" and obs.tick >= s.looked and obs.tick - s.looked < AGAIN then return true end
  local stuck = not crowd and near.guid or nil
  local ok, why = free(obs, here, s.ways, stuck)
  if ok == nil then return true end
  local blind = ok == false and way == "no"   -- nothing else is left
  if blind then
    if free(obs, here, s.ways, stuck, false, true) ~= true then
      if not s.to_them then s.to_them = true say(obs, "no way out at all: to them after all") end
      return false
    end
    ok = true
  end
  s.looked = obs.tick
  local what = crowd and string.format("%d others by %s", by, near.name or "?") or string.format("%s is out of our reach and sight, %.0f yards off", near.name or "?", near.distance or 0)
  if ok then
    say(obs, "waited in vain, " .. what .. ": not to them, all of us out by the portal and in again" .. (blind and ", though " .. tostring(why) or ""))
    local ways = {}
    include("outrun").begin(function(o) local yes, no = free(o, here, ways, stuck, true, blind) return yes ~= false, no end,
                            function(o, speak) outside(o, here, speak) end)
  elseif s.why ~= why then
    s.why = why
    say(obs, "waited in vain, " .. what .. ": not to them, and no free way out (" .. tostring(why) .. "): we stand here and look again")
  end
  return true
end

return M
