-- The rogue's Sap, as a good player does it: unseen all the way in, the pack
-- turned away first where no way is unseen (Distract), pressed from its own
-- reach, still when one turns, and gone (Vanish) by the way it came when it is
-- seen after all. (The owner, 2026-12-27: "being good at sapping as a rogue is
-- actually quite an art"; without Distract "their chance of successfully
-- sapping is closer to 0", and they "should be prepared to vanish". The rules
-- were gathered from public rogue guides and the published detection rule by
-- the lead. Before: 67 of 264 held, in Stratholme 10 of 118; a way made once at
-- the start and walked blind; pressed from three yards; a rogue that was seen
-- ran to the tank with the pack on it.)
local camp = include("camp")
local M = {}

local FLASH = 5140         -- Flash Powder, what each Vanish takes (Spell.dbc, 1856)
local AT = 4.5             -- where we press from: half a yard within Sap's five
local TURN = 10            -- yards round the point in which Distract turns them, and the seconds it lasts (Spell.dbc, 1725)
local ALERT = 5            -- seconds one that half noticed us stands turned to us (the server's CreatureAI::TriggerAlert)
-- Round the back of it: straight behind, then to each side, well short of the front half.
local BACKS = { 0, 0.5, -0.5, 1, -1, 1.2, -1.2 }

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function name(u) return tostring(u.name or u.entry) end
local function hidden(obs) return camp.aura(obs.guid, "Stealth") ~= nil or camp.aura(obs.guid, "Vanish") ~= nil end
local function cools(id) return (tonumber(wb.cooldown(id)) or 0) > 0 end

-- What a rogue says of itself in its "hi": 0 no Sap from it now; 1 it can; 2 it
-- can throw Distract as well. None without a way out: Vanish known and ready,
-- and the powder for it in the bags.
function M.word(obs)
  local vanish = camp.known("Vanish")
  if not camp.known("Sap") or not vanish or cools(vanish) then return 0 end
  local powder = false
  for _, i in ipairs(obs.items or {}) do if i.entry == FLASH then powder = true end end
  if not powder then return 0 end
  local distract = camp.known("Distract")
  return distract and not cools(distract) and 2 or 1
end

-- Those who could see us: every living enemy in view.
function M.foes(obs)
  local list = {}
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and type(u.x) == "number" then list[#list + 1] = u end
  end
  return list
end

local function spot(unit, turn, off)
  local f = (unit.facing or 0) + math.pi + turn
  return { x = unit.x + off * math.cos(f), y = unit.y + off * math.sin(f), z = unit.z }
end

-- A way from `from` to where `unit` can be sapped, unseen by all of `list`:
-- straight to one of the places round its back; unless `short`, else round by
-- its side. The points, or nil with who would see it and where.
function M.lane(unit, from, level, list, short)
  local sight = include("stealth_sight")
  local who, at
  for _, turn in ipairs(BACKS) do
    local p = spot(unit, turn, AT)
    local w, a = sight.seen(list, from, { p }, level)
    if not w then return { p } end
    if not who then who, at = w, a end
  end
  if not short then
    local way = sight.way(unit, from, spot(unit, 0, AT), level, 3, list)
    if way then return way end
  end
  return nil, who, at
end

-- Where a Distract would open a way: a point beyond them, the nearest to
-- straight behind first. It turns all within ten yards of it to face it. The
-- point, the way there is then, and where it is thrown from (its reach is 30 yards).
function M.throw(unit, from, level, list)
  local base = math.atan2(unit.y - from.y, unit.x - from.x)
  for _, turn in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do
    for _, off in ipairs({ 5, 8 }) do
      local p = { x = unit.x + off * math.cos(base + turn), y = unit.y + off * math.sin(base + turn), z = unit.z }
      local turned, target = {}, nil
      for _, u in ipairs(list) do
        local v = u
        if gap(u, p) <= TURN then v = setmetatable({ facing = math.atan2(p.y - u.y, p.x - u.x) }, { __index = u }) end
        if u.guid == unit.guid then target = v end
        turned[#turned + 1] = v
      end
      local start, d = from, gap(from, p)
      if d > 29 then start = { x = p.x + (from.x - p.x) * 29 / d, y = p.y + (from.y - p.y) * 29 / d, z = from.z } end
      if start == from or not include("stealth_sight").seen(list, from, { start }, level) then
        local way = M.lane(target or unit, start, level, turned, true)
        if way then return p, way, start end
      end
    end
  end
end

-- What became of a press of Sap, and who took notice: for the log, once each.
local function tell(obs, try, say, unit, foes)
  if type(try.told) ~= "table" then try.told = {} end
  for _, p in ipairs(obs.presses or {}) do
    local f = p.spell and wb.spell(p.spell)
    if f and f.name == "Sap" and p.id and not try.told[p.id] and (p.stage == "launched" or p.stage == "failed") and (p.age or 99) < 3 then
      try.told[p.id] = true
      say(obs, string.format("sap pressed: %s, %.1f yards off", p.stage == "launched" and (p.miss and "it was " .. p.miss or "it went") or
                             "refused, reason " .. tostring(p.reason), unit and unit.distance or -1))
      if p.reason == 97 then try.nearer = true end
    end
  end
  local react = rawget(wb, "reaction")
  for _, u in ipairs(react and foes or {}) do
    local what, ago = react(u.guid)
    if what and type(ago) == "number" and ago < 1 and not (type(try.told[u.guid]) == "number" and obs.tick >= try.told[u.guid] and obs.tick - try.told[u.guid] < 8) then
      try.told[u.guid] = obs.tick
      say(obs, string.format("sap: %s from %s, %.1f yards from us, turned %.0f degrees from us", tostring(what), name(u), gap(u, obs),
                             math.abs(math.deg((math.atan2(obs.y - u.y, obs.x - u.x) - (u.facing or 0) + math.pi) % (2 * math.pi) - math.pi))))
    end
  end
end

-- The rogue's step while the leader waits for the Sap. "press": within reach,
-- the class's own press is next; true: the tick is ours; nil: not hidden yet,
-- the class hides first; or given up, with the reason, once: try.no.
function M.step(obs, unit, try, say, go)
  local foes = M.foes(obs)
  tell(obs, try, say, unit, foes)
  if not hidden(obs) or try.no then return nil end
  local sight, level = include("stealth_sight"), obs.level or 1
  if type(try.trail) ~= "table" then try.trail = { { x = obs.x, y = obs.y, z = obs.z } } end
  if gap(try.trail[#try.trail], obs) >= 3 then try.trail[#try.trail + 1] = { x = obs.x, y = obs.y, z = obs.z } end
  if unit.distance <= 5 and not try.nearer then
    if obs.moving then wb.stop() end
    return "press"
  end
  if unit.distance <= 5 then return "press" end
  local function halt() if obs.moving then wb.stop() end return true end
  local function give_up(why)
    try.no = why
    say(obs, "sap given up: " .. why)
    halt()
    return nil
  end
  -- One turned to us: out of its sight the short way, and still till it has turned back.
  local who
  for _, u in ipairs(foes) do if sight.sees(u, obs, level) and (not who or gap(u, obs) < gap(who, obs)) then who = u end end
  if who then
    if try.eyes ~= who.guid then
      try.turns = (tonumber(try.turns) or 0) + 1
      if try.turns > 1 and try.eyes_done then return give_up("a second one turned to us, " .. name(who)) end
      try.eyes, try.eyes_done, try.way = who.guid, nil, nil
      say(obs, string.format("sap: before the eyes of %s, %.1f yards off: out of them", name(who), gap(who, obs)))
    end
    local d, off = gap(who, obs), sight.notice(who, level) + 1
    if d < 0.1 then return halt() end
    go(obs, { x = who.x + (obs.x - who.x) * off / d, y = who.y + (obs.y - who.y) * off / d, z = obs.z }, "sap: out of its eyes")
    return true
  end
  if try.eyes then
    local react = rawget(wb, "reaction")
    local what, ago
    if react then what, ago = react(try.eyes) end
    if what == "alert" and type(ago) == "number" and ago < ALERT then return halt() end
    try.eyes_done, try.eyes, try.wait = true, nil, nil
  end
  -- The way, looked at anew each tick from how they stand now.
  if type(try.way) == "table" and type(try.leg) == "number" then
    local rest = {}
    for i = try.leg, #try.way do rest[#rest + 1] = try.way[i] end
    if #rest == 0 or sight.seen(foes, obs, rest, level) then try.way = nil end
  else
    try.way = nil
  end
  if not try.way then
    if try.thrown and obs.tick >= try.thrown and obs.tick - try.thrown < 4 then return halt() end   -- they are turning
    local way, seer = M.lane(unit, obs, level, foes, try.wait ~= nil and obs.tick % 4 ~= 0)   -- waiting: the long search once a second
    if way then
      try.way, try.leg, try.wait = way, 1, nil
      local at = { string.format("%.1f %.1f", obs.x, obs.y) }
      for _, p in ipairs(way) do at[#at + 1] = string.format("%.1f %.1f", p.x, p.y) end
      say(obs, string.format("sap: %s %s", #way > 1 and "round behind" or "straight behind", name(unit)))
      say(obs, string.format("sap way: %s; it stands at %.1f %.1f, facing %.2f", table.concat(at, ", "), unit.x, unit.y, unit.facing or 0))
    else
      local id = not try.thrown and camp.known("Distract")
      if id and not cools(id) then
        local p, _, start = M.throw(unit, obs, level, foes)
        if p then
          if gap(obs, p) > 29.5 then go(obs, start, "sap: near enough for Distract") return true end
          local f, s = wb.spell(id), wb.spell(camp.known("Sap"))
          if (obs.power or 0) < ((f and f.cost or 0) + (s and s.cost or 0)) then return halt() end   -- both have to be paid
          if obs.moving then return halt() end
          wb.cast_at(id, p.x, p.y, p.z)
          try.thrown = obs.tick
          say(obs, string.format("sap: Distract at %.0f %.0f, %s would see us", p.x, p.y, seer and name(seer) or "one of them"))
          return true
        end
      end
      -- None: as long as one that was turned takes to turn back, then no more of it.
      if type(try.wait) ~= "number" or obs.tick < try.wait then try.wait = obs.tick end
      if obs.tick - try.wait > ALERT * 4 then return give_up("no way in unseen, " .. (seer and name(seer) or "one of them") .. " would see us") end
      return halt()
    end
  end
  local leg = try.way[try.leg]
  if gap(obs, leg) <= (try.leg < #try.way and 3 or 1) and try.leg < #try.way then try.leg = try.leg + 1 leg = try.way[try.leg] end
  if gap(obs, leg) <= 0.5 then try.way = nil return true end
  go(obs, leg, "sap: round behind")
  return true
end

-- After it: the Sap holds, was given up, or the pack is on us. Seen: Vanish.
-- Hidden: out by the way we came. True while that is our tick.
function M.after(obs, try, phase, say, go)
  if type(try) ~= "table" or type(try.trail) ~= "table" or type(try.tick) ~= "number" or obs.tick < try.tick then return false end
  if try.guid and camp.aura(try.guid, "Sap") then try.held = true end
  if phase == "sap" and not try.held and not try.no then return false end
  local unit
  for _, u in ipairs(obs.units) do if u.guid == try.guid then unit = u end end
  tell(obs, try, say, unit, M.foes(obs))
  if not hidden(obs) then
    if type(try.vanished) == "number" and obs.tick - try.vanished < 4 then return true end   -- not told yet
    local on
    for _, u in ipairs(M.foes(obs)) do if u.target == obs.guid then on = on or u end end
    local id = camp.known("Vanish")
    if on and id and not cools(id) and not try.vanished and obs.tick - try.tick < 80 and camp.press(obs, "Vanish") then
      try.vanished = obs.tick
      say(obs, string.format("sap: %s is on us: Vanish, and out by the way we came", name(on)))
      return true
    end
    if not on and obs.tick - try.tick >= 80 or try.vanished then try.trail = nil end
    return false
  end
  local p = try.trail[#try.trail]
  while p and gap(p, obs) <= 2 do try.trail[#try.trail] = nil p = try.trail[#try.trail] end
  if not p then
    say(obs, "sap: out again, unseen")
    try.trail = nil
    return false
  end
  go(obs, p, "sap: out by the way we came")
  return true
end

return M
